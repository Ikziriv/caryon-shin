extends CharacterBody3D
## Third-person player controller (Godot 4.3+, Compatibility renderer, web-safe).
##
## Expected scene layout (see res://scenes/player/Player.tscn):
##   Player (CharacterBody3D)            <- this script; the body itself never rotates
##   ├── CollisionShape3D
##   ├── Visual (Node3D)                 <- model root; rotated toward movement
##   │   └── <model>/AnimationPlayer     (optional)
##   ├── AnimationTree                   (optional; StateMachine root)
##   ├── CameraPivot (Node3D)            <- yaw (Y) + pitch (X)
##   │   └── SpringArm3D
##   │       └── Camera3D
##   └── InteractArea (Area3D)           (optional; detects interactables)
##
## Performance / determinism notes:
## * All gameplay runs in _physics_process with the fixed physics delta; no
##   randomness, no per-frame allocations, no threads.
## * Smoothing uses exp-decay factors (1 - exp(-k * dt)) so it behaves the same
##   at any tick rate.
## * Animation is only touched on state transitions, never every frame.
## * Missing input actions are registered at runtime with sensible defaults, so
##   the scene works even before the Input Map is configured in the editor.

const FETCH_BALL_SCENE := preload("res://scenes/interactables/FetchBall.tscn")

signal state_changed(new_state: State, old_state: State)
signal jumped
signal landed
signal dashed
signal interacted(target: Node)

enum State { IDLE, RUN, JUMP, FALL, DASH, INTERACT }

# ---------------------------------------------------------------- Movement
@export_group("Movement")
@export var walk_speed: float = 4.5
@export var sprint_speed: float = 7.5
## TOGGLE is friendlier for keyboard/touch; HOLD is classic.
@export var sprint_is_toggle: bool = true
@export var ground_accel: float = 40.0
@export var ground_decel: float = 50.0
@export var air_accel: float = 12.0
## Higher = snappier turning. Framerate-independent.
@export var turn_speed: float = 12.0
## Most glTF characters face +Z. Set false if your model faces -Z.
@export var model_faces_positive_z: bool = true

# ---------------------------------------------------------------- Jump / Gravity
@export_group("Jump & Gravity")
@export var jump_height: float = 1.3
## Gentle, floaty gravity (Godot default is 9.8 * multipliers; tuned for kids' game feel).
@export var gravity: float = 16.0
## Extra gravity while falling, for a less "moon-like" descent.
@export var fall_gravity_multiplier: float = 1.5
## Extra gravity when jump is released early -> variable jump height.
@export var low_jump_multiplier: float = 2.2
@export var max_fall_speed: float = 22.0
## Grace period after walking off a ledge where jump still works.
@export var coyote_time: float = 0.12
## Jump pressed slightly before landing is remembered for this long.
@export var jump_buffer_time: float = 0.12

# ---------------------------------------------------------------- Dash
@export_group("Dash")
@export var dash_enabled: bool = true
@export var dash_speed: float = 14.0
@export var dash_duration: float = 0.18
@export var dash_cooldown: float = 0.6
## Dashes allowed per airtime (refilled on landing).
@export var air_dashes: int = 1

# ---------------------------------------------------------------- Camera
@export_group("Camera")
@export var mouse_sensitivity: float = 0.0025
@export var gamepad_camera_speed: float = 2.8
@export var invert_y: bool = false
@export_range(-89.0, 0.0) var min_pitch_deg: float = -65.0
@export_range(-89.0, 89.0) var max_pitch_deg: float = 25.0
@export var default_pitch_deg: float = -18.0
@export var spring_length: float = 4.5

# ---------------------------------------------------------------- Interact
@export_group("Interact")
## Movement is locked for this long while the interact animation plays.
@export var interact_duration: float = 0.45

# ---------------------------------------------------------------- Animation
@export_group("Animation")
@export var anim_idle: StringName = &"idle"
@export var anim_run: StringName = &"run"
@export var anim_jump: StringName = &"jump"
@export var anim_fall: StringName = &"fall"  # Falls back to anim_jump if missing.
@export var anim_dash: StringName = &"dash"  # Falls back to anim_run if missing.
@export var anim_interact: StringName = &"interact"
@export var anim_blend_time: float = 0.15
## AnimationPlayer speed_scale while sprinting in the RUN state.
@export var sprint_anim_speed: float = 1.4

# ---------------------------------------------------------------- World
@export_group("World")
## Falling below this Y respawns the player and costs 1 health.
@export var kill_y: float = -25.0
@export var respawn_delay: float = 1.0

# ---------------------------------------------------------------- Nodes
@export_group("Nodes")
@export var visual_path: NodePath = ^"Visual"
@export var camera_pivot_path: NodePath = ^"CameraPivot"
@export var spring_arm_path: NodePath = ^"CameraPivot/SpringArm3D"
@export var animation_tree_path: NodePath = ^"AnimationTree"
## Leave empty to auto-find the first AnimationPlayer under Visual.
@export var animation_player_path: NodePath
@export var interact_area_path: NodePath = ^"InteractArea"

var input_enabled: bool = true
var state: State = State.IDLE

var _visual: Node3D
var _camera_pivot: Node3D
var _spring_arm: SpringArm3D
var _anim_tree: AnimationTree
var _anim_playback: AnimationNodeStateMachinePlayback
var _anim_player: AnimationPlayer
var _interact_area: Area3D

var _jump_velocity: float = 0.0
var _yaw: float = 0.0
var _pitch: float = 0.0
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _is_jumping: bool = false
var _was_on_floor: bool = true
var _sprinting: bool = false
var _dash_timer: float = 0.0
var _dash_cooldown_timer: float = 0.0
var _air_dashes_left: int = 0
var _dash_dir: Vector3 = Vector3.ZERO
var _interact_timer: float = 0.0
var _spawn_transform: Transform3D
var _respawning: bool = false
var _camera_tween: Tween


# ==========================================================================
# Lifecycle
# ==========================================================================

func _ready() -> void:
	add_to_group(&"player")
	_ensure_input_actions()

	_visual = get_node_or_null(visual_path) as Node3D
	_camera_pivot = get_node_or_null(camera_pivot_path) as Node3D
	_spring_arm = get_node_or_null(spring_arm_path) as SpringArm3D
	_interact_area = get_node_or_null(interact_area_path) as Area3D
	_setup_animation()

	if _spring_arm:
		_spring_arm.spring_length = spring_length
		_spring_arm.add_excluded_object(get_rid())  # Don't let the camera collide with us.

	_jump_velocity = sqrt(2.0 * gravity * jump_height)
	_pitch = deg_to_rad(default_pitch_deg)
	_yaw = _camera_pivot.global_rotation.y if _camera_pivot else 0.0
	_apply_camera_rotation()
	_air_dashes_left = air_dashes
	_spawn_transform = global_transform

	# Untyped on purpose: lets this scene run standalone without the autoload.
	var gm = get_node_or_null(^"/root/GameManager")
	if gm and gm.has_signal("player_died"):
		gm.player_died.connect(_on_player_died)

	_play_anim(State.IDLE)


func _unhandled_input(event: InputEvent) -> void:
	# Browsers only allow pointer lock in response to a user gesture (click).
	if event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	# Esc is handled natively by the browser for pointer lock; this covers desktop.
	if event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_yaw -= motion.relative.x * mouse_sensitivity
		_pitch -= motion.relative.y * mouse_sensitivity * (-1.0 if invert_y else 1.0)
		_apply_camera_rotation()


func _physics_process(delta: float) -> void:
	_update_gamepad_camera(delta)
	_tick_timers(delta)

	var on_floor := is_on_floor()
	if on_floor:
		_coyote_timer = coyote_time
		_air_dashes_left = air_dashes
		if not _was_on_floor:
			_is_jumping = false
			landed.emit()
			CozyVFX.spawn_dust(get_parent(), global_position, 5)

	var move_dir := _get_camera_relative_input()
	_handle_sprint(move_dir)
	_handle_actions(move_dir, on_floor)

	if _dash_timer > 0.0:
		_process_dash()
	else:
		_apply_gravity(delta, on_floor)
		_apply_horizontal_movement(move_dir, delta, on_floor)

	move_and_slide()

	_rotate_visual(move_dir, delta)
	_was_on_floor = is_on_floor()
	_update_state()

	if global_position.y < kill_y and not _respawning:
		_fell_out_of_world()


# ==========================================================================
# Movement
# ==========================================================================

func _get_camera_relative_input() -> Vector3:
	if not input_enabled or _interact_timer > 0.0:
		return Vector3.ZERO
	var input := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	if input == Vector2.ZERO:
		return Vector3.ZERO
	# Yaw-only basis: camera pitch must never tilt movement into the ground.
	var dir := Basis(Vector3.UP, _yaw) * Vector3(input.x, 0.0, input.y)
	# Keep analog magnitude (gentle stick = walk), clamp diagonal keyboard input.
	return dir.limit_length(1.0)


func _handle_sprint(move_dir: Vector3) -> void:
	if not input_enabled:
		_sprinting = false
		return
	if sprint_is_toggle:
		if Input.is_action_just_pressed(&"sprint"):
			_sprinting = not _sprinting
		if move_dir == Vector3.ZERO and is_on_floor():
			_sprinting = false  # Auto-cancel when the player stops.
	else:
		_sprinting = Input.is_action_pressed(&"sprint")


func _handle_actions(move_dir: Vector3, on_floor: bool) -> void:
	if not input_enabled or _interact_timer > 0.0:
		_jump_buffer_timer = 0.0
		return

	if Input.is_action_just_pressed(&"jump"):
		_jump_buffer_timer = jump_buffer_time

	# Coyote time + jump buffer.
	if _jump_buffer_timer > 0.0 and (on_floor or _coyote_timer > 0.0) and not _is_jumping:
		velocity.y = _jump_velocity
		_is_jumping = true
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		_dash_timer = 0.0
		jumped.emit()
		CozyVFX.spawn_dust(get_parent(), global_position, 4)
		var am = get_node_or_null(^"/root/AudioManager")
		if am:
			am.play_jump()

	if dash_enabled and Input.is_action_just_pressed(&"dash") and _dash_cooldown_timer <= 0.0 \
			and (on_floor or _air_dashes_left > 0):
		_start_dash(move_dir, on_floor)

	if Input.is_action_just_pressed(&"interact") and on_floor and _dash_timer <= 0.0:
		_try_interact()

	if Input.is_action_just_pressed(&"throw_ball") and on_floor and _dash_timer <= 0.0:
		throw_fetch_ball()


func _apply_gravity(delta: float, on_floor: bool) -> void:
	if on_floor and velocity.y <= 0.0:
		velocity.y = 0.0
		return
	var g := gravity
	if velocity.y < 0.0:
		g *= fall_gravity_multiplier
	elif _is_jumping and (not Input.is_action_pressed(&"jump") or not input_enabled):
		g *= low_jump_multiplier  # Short hop when jump is released early.
	velocity.y = maxf(velocity.y - g * delta, -max_fall_speed)


func _apply_horizontal_movement(move_dir: Vector3, delta: float, on_floor: bool) -> void:
	var speed := sprint_speed if _sprinting else walk_speed
	var target := move_dir * speed
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var rate: float
	if not on_floor:
		rate = air_accel
	elif move_dir == Vector3.ZERO:
		rate = ground_decel
	else:
		rate = ground_accel
	horizontal = horizontal.move_toward(target, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z


func _start_dash(move_dir: Vector3, on_floor: bool) -> void:
	_dash_dir = move_dir.normalized() if move_dir != Vector3.ZERO else _get_facing_dir()
	_dash_timer = dash_duration
	_dash_cooldown_timer = dash_cooldown
	if not on_floor:
		_air_dashes_left -= 1
	dashed.emit()
	CozyVFX.spawn_dust(get_parent(), global_position, 6)
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_dash()


func _process_dash() -> void:
	velocity.x = _dash_dir.x * dash_speed
	velocity.z = _dash_dir.z * dash_speed
	velocity.y = maxf(velocity.y, 0.0)  # Brief hang: no falling mid-dash.


func _rotate_visual(move_dir: Vector3, delta: float) -> void:
	if _visual == null:
		return
	var face_dir := _dash_dir if _dash_timer > 0.0 else move_dir
	if face_dir.length_squared() < 0.0001:
		return
	var target_yaw := atan2(face_dir.x, face_dir.z) if model_faces_positive_z \
			else atan2(-face_dir.x, -face_dir.z)
	var weight := 1.0 - exp(-turn_speed * delta)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, weight)


func get_camera_yaw() -> float:
	return _yaw


## Smoothly pulls the camera closer for cozy RPG conversation framing.
func set_dialogue_focus(active: bool) -> void:
	if _spring_arm == null:
		return
	var target_len := spring_length * 0.62 if active else spring_length
	if _camera_tween and _camera_tween.is_running():
		_camera_tween.kill()
	_camera_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_camera_tween.tween_property(_spring_arm, ^"spring_length", target_len, 0.32)


func get_facing_direction() -> Vector3:
	return _get_facing_dir()


func _get_facing_dir() -> Vector3:
	if _visual == null:
		return Basis(Vector3.UP, _yaw) * Vector3.FORWARD
	var fwd := _visual.global_basis.z if model_faces_positive_z else -_visual.global_basis.z
	fwd.y = 0.0
	return fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD


func _tick_timers(delta: float) -> void:
	_coyote_timer = maxf(_coyote_timer - delta, 0.0)
	_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)
	_dash_timer = maxf(_dash_timer - delta, 0.0)
	_dash_cooldown_timer = maxf(_dash_cooldown_timer - delta, 0.0)
	_interact_timer = maxf(_interact_timer - delta, 0.0)


# ==========================================================================
# Camera
# ==========================================================================

func _update_gamepad_camera(delta: float) -> void:
	if not input_enabled:
		return
	var look := Input.get_vector(&"camera_left", &"camera_right", &"camera_up", &"camera_down")
	if look == Vector2.ZERO:
		return
	_yaw -= look.x * gamepad_camera_speed * delta
	_pitch -= look.y * gamepad_camera_speed * delta * (-1.0 if invert_y else 1.0)
	_apply_camera_rotation()


func _apply_camera_rotation() -> void:
	_pitch = clampf(_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_yaw = wrapf(_yaw, -PI, PI)
	if _camera_pivot:
		# Default Euler order is YXZ: yaw first, then pitch. Body never rotates,
		# so local == world yaw.
		_camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)


# ==========================================================================
# Interaction
# ==========================================================================

## Calls `interact(player)` on the nearest overlapping node (or its parent)
## that implements it. Only runs on button press, so overlap queries are cheap.
## Tosses a bouncy FetchBall for Mochi to chase and return!
func throw_fetch_ball() -> Node3D:
	var dog = get_tree().get_first_node_in_group(&"pet_companion")
	if dog == null or not dog.has_method(&"is_following") or not dog.call(&"is_following"):
		var qm = get_node_or_null(^"/root/QuestManager")
		var pet_name: String = qm.PET_NAME if qm else "Mochi"
		CozyVFX.spawn_popup(get_parent(), global_position, "Find %s first to play Fetch!" % pet_name, Color("a8f0ff"))
		return null
	if dog.has_method(&"is_busy_fetching") and dog.call(&"is_busy_fetching"):
		return null

	var ball := FETCH_BALL_SCENE.instantiate() as Node3D
	get_parent().add_child(ball)
	var dir := _get_facing_dir()
	var origin := global_position + dir * 0.55 + Vector3(0.0, 0.95, 0.0)
	ball.call(&"launch", origin, dir, 10.5, 5.4)
	dog.call(&"start_fetch", ball)
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_jump()
	_interact_timer = 0.25
	return ball


func _try_interact() -> void:
	var target := _find_nearest_interactable()
	_interact_timer = interact_duration
	velocity.x = 0.0
	velocity.z = 0.0
	if target:
		# Face the target.
		var to_target: Vector3 = (target as Node3D).global_position - global_position \
				if target is Node3D else Vector3.ZERO
		to_target.y = 0.0
		if _visual and to_target.length_squared() > 0.0001:
			_visual.rotation.y = atan2(to_target.x, to_target.z) if model_faces_positive_z \
					else atan2(-to_target.x, -to_target.z)
		target.call(&"interact", self)
		interacted.emit(target)


func _find_nearest_interactable() -> Node:
	if _interact_area == null:
		return null
	var best: Node = null
	var best_dist := INF
	var candidates: Array = _interact_area.get_overlapping_areas()
	candidates.append_array(_interact_area.get_overlapping_bodies())
	for c in candidates:
		var node: Node = c
		if not node.has_method(&"interact"):
			node = node.get_parent()
			if node == null or not node.has_method(&"interact"):
				continue
		if node == self:
			continue
		var d := global_position.distance_squared_to((node as Node3D).global_position) \
				if node is Node3D else 0.0
		if d < best_dist:
			best_dist = d
			best = node
	return best


# ==========================================================================
# State & Animation
# ==========================================================================

func _update_state() -> void:
	var new_state: State
	if _interact_timer > 0.0:
		new_state = State.INTERACT
	elif _dash_timer > 0.0:
		new_state = State.DASH
	elif not is_on_floor() and (velocity.y > 0.0 or _coyote_timer <= 0.0):
		# Coyote window also hides 1-frame FALL flicker on slopes/steps.
		new_state = State.JUMP if velocity.y > 0.0 else State.FALL
	elif Vector2(velocity.x, velocity.z).length_squared() > 0.04:
		new_state = State.RUN
	else:
		new_state = State.IDLE

	if _anim_player and _anim_playback == null:
		_anim_player.speed_scale = sprint_anim_speed if (new_state == State.RUN and _sprinting) else 1.0

	if new_state == state:
		return
	var old := state
	state = new_state
	_play_anim(new_state)
	state_changed.emit(new_state, old)


func _setup_animation() -> void:
	_anim_tree = get_node_or_null(animation_tree_path) as AnimationTree
	if _anim_tree:
		_anim_tree.active = true
		_anim_playback = _anim_tree.get(&"parameters/playback") as AnimationNodeStateMachinePlayback
		if _anim_playback == null:
			push_warning("Player: AnimationTree root is not a StateMachine; falling back to AnimationPlayer.")

	if not animation_player_path.is_empty():
		_anim_player = get_node_or_null(animation_player_path) as AnimationPlayer
	elif _visual:
		var found := _visual.find_children("*", "AnimationPlayer", true, false)
		if not found.is_empty():
			_anim_player = found[0] as AnimationPlayer


func _play_anim(s: State) -> void:
	var anim := _anim_name_for(s)
	if _anim_playback:
		_anim_playback.travel(anim)
	elif _anim_player:
		if not _anim_player.has_animation(anim):
			anim = _fallback_anim(s)
		if _anim_player.has_animation(anim):
			_anim_player.play(anim, anim_blend_time)


func _anim_name_for(s: State) -> StringName:
	match s:
		State.RUN: return anim_run
		State.JUMP: return anim_jump
		State.FALL: return anim_fall
		State.DASH: return anim_dash
		State.INTERACT: return anim_interact
	return anim_idle


func _fallback_anim(s: State) -> StringName:
	match s:
		State.FALL: return anim_jump
		State.DASH: return anim_run
	return anim_idle


# ==========================================================================
# Death / Respawn
# ==========================================================================

func set_spawn_point(xform: Transform3D) -> void:
	_spawn_transform = xform


func respawn() -> void:
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	_dash_timer = 0.0
	_interact_timer = 0.0
	_is_jumping = false
	_sprinting = false
	_respawning = false
	input_enabled = true


func _fell_out_of_world() -> void:
	_respawning = true
	var gm = get_node_or_null(^"/root/GameManager")
	if gm:
		gm.damage(1)
	# If that damage killed us, _on_player_died handles the respawn.
	if gm == null or not gm.is_dead():
		respawn()


func _on_player_died() -> void:
	_respawning = true
	input_enabled = false
	velocity = Vector3.ZERO
	# Signal connection (not `await`) so nothing resumes if the player is freed
	# during a scene change. SceneTreeTimer runs on the main thread.
	get_tree().create_timer(respawn_delay, true).timeout.connect(_finish_death_respawn)


func _finish_death_respawn() -> void:
	var gm = get_node_or_null(^"/root/GameManager")
	if gm:
		gm.heal(gm.max_health)
	respawn()


# ==========================================================================
# Default input map (only fills in actions that don't exist yet)
# ==========================================================================

static func _ensure_input_actions() -> void:
	# Note: avoid Ctrl/Alt bindings in browsers (Ctrl+W closes the tab).
	_add_action(&"move_forward", [KEY_W, KEY_UP], [], [[JOY_AXIS_LEFT_Y, -1.0]])
	_add_action(&"move_back", [KEY_S, KEY_DOWN], [], [[JOY_AXIS_LEFT_Y, 1.0]])
	_add_action(&"move_left", [KEY_A, KEY_LEFT], [], [[JOY_AXIS_LEFT_X, -1.0]])
	_add_action(&"move_right", [KEY_D, KEY_RIGHT], [], [[JOY_AXIS_LEFT_X, 1.0]])
	_add_action(&"jump", [KEY_SPACE], [JOY_BUTTON_A], [])
	_add_action(&"sprint", [KEY_SHIFT], [JOY_BUTTON_LEFT_STICK], [])
	_add_action(&"dash", [KEY_Q], [JOY_BUTTON_B], [])
	_add_action(&"interact", [KEY_E], [JOY_BUTTON_X], [])
	_add_action(&"throw_ball", [KEY_F], [JOY_BUTTON_Y], [])
	_add_action(&"camera_left", [], [], [[JOY_AXIS_RIGHT_X, -1.0]])
	_add_action(&"camera_right", [], [], [[JOY_AXIS_RIGHT_X, 1.0]])
	_add_action(&"camera_up", [], [], [[JOY_AXIS_RIGHT_Y, -1.0]])
	_add_action(&"camera_down", [], [], [[JOY_AXIS_RIGHT_Y, 1.0]])


static func _add_action(action: StringName, keys: Array, buttons: Array, axes: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.2)
	for k in keys:
		var ev_key := InputEventKey.new()
		ev_key.physical_keycode = k  # Physical = same position on AZERTY etc.
		InputMap.action_add_event(action, ev_key)
	for b in buttons:
		var ev_btn := InputEventJoypadButton.new()
		ev_btn.button_index = b
		InputMap.action_add_event(action, ev_btn)
	for a in axes:
		var ev_axis := InputEventJoypadMotion.new()
		ev_axis.axis = a[0]
		ev_axis.axis_value = a[1]
		InputMap.action_add_event(action, ev_axis)

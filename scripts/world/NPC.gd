@tool
extends StaticBody3D
## Reusable stylized NPC (villager or fluffy white dog).
## Implements `interact(player)` for Player.gd's InteractArea (layer 3).

const VINYL_SHADER := preload("res://shaders/vinyl_toy.gdshader")
const SHADOW_SHADER := preload("res://shaders/contact_shadow.gdshader")

@export var npc_id: String = "mom"
@export var display_name: String = "Mom"
@export var role_title: String = "Front Yard"
@export_enum("person", "dog") var visual_kind: String = "person"
@export var primary_color: Color = Color("e88a68")
@export var secondary_color: Color = Color("5a7fa6")
@export var dialogue_lines: PackedStringArray = [
	"Kenta! Mochi ran out through the garden gate a few minutes ago.",
	"Follow the little paw prints down the lane toward the park!"
]
@export var quest_event_id: String = "talked_to_mom"
## Optional second quest event (e.g. Mom completing Chapter 2's return-to-yard step).
@export var secondary_quest_event_id: String = ""
@export var secondary_dialogue_lines: PackedStringArray = []
@export var follow_player_after_talk: bool = false
@export var follow_distance: float = 2.1
@export var follow_speed: float = 5.4
@export var clue_id: String = "clue_mom_yard"
@export var clue_title: String = "Mom's Tip at the Gate"
@export var clue_location: String = "Front Yard"
@export_multiline var clue_summary: String = "Mom saw Mochi slip past the wooden gate heading toward the neighborhood park."
@export var xp_reward: int = 25

var _prompt: Label3D
var _visual_root: Node3D
var _bob_t: float = 0.0
var _talked: bool = false
var _following: bool = false
var _fetch_ball: Node3D = null
var _fetch_phase: int = 0  # 0 = none, 1 = chasing ball, 2 = returning to Kenta


func _ready() -> void:
	collision_layer = 1 | 4  # World + Interactables
	add_to_group(&"minimap_poi")
	if visual_kind == "dog":
		add_to_group(&"pet_companion")
	set_meta(&"minimap_color", Color("72e088") if visual_kind == "dog" else Color("ffd23f"))
	_build_visual()
	if not Engine.is_editor_hint() and follow_player_after_talk:
		var qm = get_node_or_null(^"/root/QuestManager")
		if qm and qm.is_quest_completed("wheres_mochi"):
			_start_following()


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _visual_root == null:
		return

	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	var moving := false
	if _fetch_phase != 0:
		moving = _tick_fetch(delta, player)
	elif _following and player != null:
		var to_player := player.global_position - global_position
		to_player.y = 0.0
		var dist := to_player.length()
		if dist > 18.0:
			# Catch up gently if Kenta dashed far ahead.
			global_position = player.global_position - to_player.normalized() * follow_distance
			global_position.y = player.global_position.y
		elif dist > follow_distance:
			moving = true
			var step_dir := to_player / dist
			var speed := follow_speed * clampf((dist - follow_distance) * 0.9 + 0.65, 0.5, 1.5)
			global_position += step_dir * minf(speed * delta, dist - follow_distance)
			global_position.y = lerpf(global_position.y, player.global_position.y, 10.0 * delta)
			var target_yaw := atan2(step_dir.x, step_dir.z)
			rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-10.0 * delta))

	_bob_t += delta * (11.0 if moving else (3.8 if visual_kind == "dog" else 2.2))
	_visual_root.position.y = absf(sin(_bob_t)) * 0.10 if moving else sin(_bob_t) * (0.04 if visual_kind == "dog" else 0.015)

	# Show floating [E] prompt when player is nearby
	if _prompt:
		if player:
			var d := global_position.distance_to(player.global_position)
			_prompt.visible = d <= 3.2
		else:
			_prompt.visible = false


func is_following() -> bool:
	return _following


func is_busy_fetching() -> bool:
	return _fetch_phase != 0 and is_instance_valid(_fetch_ball)


func start_fetch(ball: Node3D) -> bool:
	if not _following or ball == null or is_busy_fetching():
		return false
	_fetch_ball = ball
	_fetch_phase = 1
	CozyVFX.spawn_hearts(get_parent(), global_position, 3)
	return true


func _tick_fetch(delta: float, player: Node3D) -> bool:
	if not is_instance_valid(_fetch_ball) or player == null:
		_fetch_phase = 0
		_fetch_ball = null
		return false

	if _fetch_phase == 1:
		# Sprint after the bouncing ball
		var target := _fetch_ball.global_position
		var to_ball := target - global_position
		to_ball.y = 0.0
		var dist := to_ball.length()
		if dist <= 0.75:
			_fetch_ball.call(&"attach_to_dog", self)
			_fetch_phase = 2
			var am = get_node_or_null(^"/root/AudioManager")
			if am:
				am.play_voice_blip(1.32)
			CozyVFX.spawn_sparkle(get_parent(), global_position, Color("ffd84a"), 5)
			return true
		var dir := to_ball / dist
		global_position += dir * minf((follow_speed * 1.65) * delta, dist)
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 1.0 - exp(-14.0 * delta))
		return true

	# Phase 2: Trot proudly back to Kenta and drop the ball!
	var to_p := player.global_position - global_position
	to_p.y = 0.0
	var pdist := to_p.length()
	if pdist <= 1.65:
		complete_fetch_now()
		return false
	var pdir := to_p / pdist
	global_position += pdir * minf((follow_speed * 1.35) * delta, pdist)
	rotation.y = lerp_angle(rotation.y, atan2(pdir.x, pdir.z), 1.0 - exp(-12.0 * delta))
	return true


func complete_fetch_now() -> void:
	if is_instance_valid(_fetch_ball):
		_fetch_ball.call(&"complete_return")
	_fetch_ball = null
	_fetch_phase = 0
	var gm = get_node_or_null(^"/root/GameManager")
	if gm:
		gm.record_fetch_catch(15, 1)
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_snack_pickup()
	CozyVFX.spawn_hearts(get_parent(), global_position, 5)
	CozyVFX.spawn_popup(get_parent(), global_position, "Nice Catch! +15 XP  +1 Snack", Color("fff3a6"))


func _start_following() -> void:
	_following = true
	# Keep interactable layer (4) so Kenta can pet Mochi, drop solid world layer (1) so Mochi never blocks Kenta.
	collision_layer = 4
	if _prompt:
		var qm = get_node_or_null(^"/root/QuestManager")
		var pet_name: String = qm.PET_NAME if qm else "Mochi"
		_prompt.text = "[E] Pet %s" % pet_name


func interact(_player: Node) -> void:
	var gm = get_node_or_null(^"/root/GameManager")
	var qm = get_node_or_null(^"/root/QuestManager")
	var pet_name: String = qm.PET_NAME if qm else "Mochi"

	var use_secondary := false
	if qm and not secondary_quest_event_id.is_empty():
		if qm.report_event(secondary_quest_event_id):
			use_secondary = true

	var raw_lines: PackedStringArray = secondary_dialogue_lines if (use_secondary and not secondary_dialogue_lines.is_empty()) else dialogue_lines
	var resolved_lines: Array[String] = []
	for line in raw_lines:
		resolved_lines.append(line.replace("{pet}", pet_name))

	if gm:
		gm.request_dialogue(display_name.replace("{pet}", pet_name), resolved_lines, role_title)
		if use_secondary:
			gm.add_xp(80)
		elif not clue_id.is_empty():
			gm.record_search_clue(
				clue_id,
				clue_title.replace("{pet}", pet_name),
				clue_location,
				clue_summary.replace("{pet}", pet_name),
				xp_reward if not _talked else 0
			)
		elif not _talked and xp_reward > 0:
			gm.add_xp(xp_reward)

	if qm and not use_secondary and not quest_event_id.is_empty():
		qm.report_event(quest_event_id)

	if follow_player_after_talk and not _following:
		_start_following()
	if visual_kind == "dog":
		CozyVFX.spawn_hearts(get_parent(), global_position, 5)

	_talked = true


func _build_visual() -> void:
	for c in get_children():
		if c.name == "GeneratedVisual" or c.name == "PromptLabel":
			c.queue_free()

	_visual_root = Node3D.new()
	_visual_root.name = "GeneratedVisual"
	add_child(_visual_root)

	# Grounded soft radial contact shadow
	var shadow := MeshInstance3D.new()
	var sq := PlaneMesh.new()
	sq.size = Vector2(0.85, 0.85) if visual_kind == "dog" else Vector2(1.05, 1.05)
	shadow.mesh = sq
	var smat := ShaderMaterial.new()
	smat.shader = SHADOW_SHADER
	shadow.material_override = smat
	shadow.position = Vector3(0.0, 0.015, 0.0)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(shadow)

	if visual_kind == "dog":
		_build_dog(_visual_root)
	else:
		_build_person(_visual_root)

	_prompt = Label3D.new()
	_prompt.name = "PromptLabel"
	_prompt.text = "[E] Talk to %s" % display_name
	_prompt.position = Vector3(0.0, 1.35 if visual_kind == "dog" else 2.15, 0.0)
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.font_size = 36
	_prompt.outline_size = 10
	_prompt.modulate = Color("fffdf5")
	_prompt.outline_modulate = Color("2e1d13")
	_prompt.visible = Engine.is_editor_hint()
	add_child(_prompt)


func _build_person(parent: Node3D) -> void:
	var m_skin := _mat(Color("ffd4b8"))
	var m_hair := _mat(Color("3b271c"))
	var m_top := _mat(primary_color)
	var m_bot := _mat(secondary_color)

	_add_capsule(parent, Vector3(0.0, 0.95, 0.0), 0.24, 0.65, m_top)
	_add_capsule(parent, Vector3(0.0, 0.42, 0.0), 0.23, 0.55, m_bot)
	_add_sphere(parent, Vector3(0.0, 1.48, 0.0), Vector3(0.24, 0.25, 0.24), m_skin)
	_add_sphere(parent, Vector3(0.0, 1.56, -0.04), Vector3(0.26, 0.22, 0.25), m_hair)
	_add_sphere(parent, Vector3(-0.07, 1.48, 0.22), Vector3(0.028, 0.032, 0.02), m_hair)
	_add_sphere(parent, Vector3(0.07, 1.48, 0.22), Vector3(0.028, 0.032, 0.02), m_hair)


func _build_dog(parent: Node3D) -> void:
	var m_fur := _mat(Color("fcfaf2"))
	var m_dark := _mat(Color("242024"))
	var m_collar := _mat(Color("45a3e5"))
	var m_blush := _mat(Color("f59b95"))

	# Fluffy cotton-ball body + head + floppy ears + wagging tail
	_add_sphere(parent, Vector3(0.0, 0.34, 0.0), Vector3(0.24, 0.22, 0.30), m_fur)
	_add_sphere(parent, Vector3(0.0, 0.56, 0.18), Vector3(0.22, 0.20, 0.21), m_fur)
	_add_sphere(parent, Vector3(-0.18, 0.55, 0.14), Vector3(0.08, 0.13, 0.09), m_fur)
	_add_sphere(parent, Vector3(0.18, 0.55, 0.14), Vector3(0.08, 0.13, 0.09), m_fur)
	# Collar
	_add_sphere(parent, Vector3(0.0, 0.44, 0.14), Vector3(0.16, 0.05, 0.16), m_collar)
	# Eyes + nose + blush
	_add_sphere(parent, Vector3(-0.07, 0.59, 0.36), Vector3(0.025, 0.028, 0.02), m_dark)
	_add_sphere(parent, Vector3(0.07, 0.59, 0.36), Vector3(0.025, 0.028, 0.02), m_dark)
	_add_sphere(parent, Vector3(0.0, 0.53, 0.39), Vector3(0.032, 0.024, 0.024), m_dark)
	_add_sphere(parent, Vector3(-0.12, 0.53, 0.33), Vector3(0.035, 0.02, 0.015), m_blush)
	_add_sphere(parent, Vector3(0.12, 0.53, 0.33), Vector3(0.035, 0.02, 0.015), m_blush)
	# Tail + paws
	_add_sphere(parent, Vector3(0.0, 0.44, -0.30), Vector3(0.09, 0.09, 0.11), m_fur)
	for px in [-0.11, 0.11]:
		for pz in [-0.15, 0.15]:
			_add_sphere(parent, Vector3(px, 0.12, pz), Vector3(0.065, 0.11, 0.075), m_fur)


func _mat(col: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = VINYL_SHADER
	m.set_shader_parameter(&"albedo_color", col)
	m.set_shader_parameter(&"use_vertex_color", false)
	m.set_shader_parameter(&"roughness", 0.56)
	m.set_shader_parameter(&"subsurface_strength", 0.20)
	m.set_shader_parameter(&"rim_strength", 0.25)
	return m


func _add_sphere(parent: Node3D, pos: Vector3, radii: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 14
	sp.rings = 8
	mi.mesh = sp
	mi.scale = radii
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)


func _add_capsule(parent: Node3D, pos: Vector3, r: float, h: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = r
	cap.height = h
	cap.radial_segments = 12
	cap.rings = 6
	mi.mesh = cap
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)

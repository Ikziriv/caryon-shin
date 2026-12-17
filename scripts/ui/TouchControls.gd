extends Control
## Lightweight mobile/tablet touch overlay for HTML5 browser builds.
## Auto-enables when DisplayServer.is_touchscreen_available() is true,
## and can also be toggled from the Pause menu. Feeds standard Input actions
## so Player.gd works identically across keyboard, gamepad, and touch.

const STICK_RADIUS := 52.0

var _stick_base: Control
var _stick_origin: Vector2 = Vector2.ZERO
var _stick_touch_idx: int = -1
var _stick_vec: Vector2 = Vector2.ZERO


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = DisplayServer.is_touchscreen_available()
	_build_controls()


func set_touch_visible(show_touch: bool) -> void:
	visible = show_touch
	if not visible:
		_release_stick()


func _build_controls() -> void:
	# Bottom-left virtual thumbstick pad
	_stick_base = Control.new()
	_stick_base.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_stick_base.offset_left = 24
	_stick_base.offset_top = -170
	_stick_base.offset_right = 170
	_stick_base.offset_bottom = -24
	_stick_base.mouse_filter = Control.MOUSE_FILTER_STOP
	_stick_base.draw.connect(_draw_stick)
	_stick_base.gui_input.connect(_on_stick_input)
	add_child(_stick_base)

	# Action buttons stacked cleanly on bottom-right (just left of the minimap)
	var actions := HBoxContainer.new()
	actions.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	actions.offset_left = -410
	actions.offset_right = -190
	actions.offset_top = -96
	actions.offset_bottom = -24
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override(&"separation", 10)
	add_child(actions)

	actions.add_child(_make_action_btn("Fetch", &"throw_ball"))
	actions.add_child(_make_action_btn("Talk", &"interact"))
	actions.add_child(_make_action_btn("Dash", &"dash"))
	actions.add_child(_make_action_btn("Jump", &"jump"))


func _make_action_btn(label: String, action: StringName) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(64, 64)
	b.focus_mode = Control.FOCUS_NONE
	b.button_down.connect(func(): Input.action_press(action))
	b.button_up.connect(func(): Input.action_release(action))
	return b


func _on_stick_input(event: InputEvent) -> void:
	var center := _stick_base.size * 0.5
	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		if ev.pressed and _stick_touch_idx == -1:
			_stick_touch_idx = ev.index
			_stick_origin = center
			_update_stick(ev.position - _stick_origin)
		elif not ev.pressed and ev.index == _stick_touch_idx:
			_release_stick()
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == _stick_touch_idx:
		_update_stick((event as InputEventScreenDrag).position - _stick_origin)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_stick_touch_idx = 0
				_stick_origin = center
				_update_stick(mb.position - _stick_origin)
			else:
				_release_stick()
	elif event is InputEventMouseMotion and _stick_touch_idx == 0:
		_update_stick((event as InputEventMouseMotion).position - _stick_origin)


func _update_stick(delta_vec: Vector2) -> void:
	_stick_vec = (delta_vec / STICK_RADIUS).limit_length(1.0)
	_apply_stick_actions(_stick_vec)
	_stick_base.queue_redraw()


func _release_stick() -> void:
	_stick_touch_idx = -1
	_stick_vec = Vector2.ZERO
	_apply_stick_actions(Vector2.ZERO)
	if is_instance_valid(_stick_base):
		_stick_base.queue_redraw()


func _apply_stick_actions(v: Vector2) -> void:
	_set_axis(&"move_right", maxf(v.x, 0.0))
	_set_axis(&"move_left", maxf(-v.x, 0.0))
	_set_axis(&"move_back", maxf(v.y, 0.0))
	_set_axis(&"move_forward", maxf(-v.y, 0.0))


func _set_axis(action: StringName, strength: float) -> void:
	if strength > 0.12:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)


func _draw_stick() -> void:
	var c := _stick_base.size * 0.5
	_stick_base.draw_circle(c, STICK_RADIUS + 8.0, Color(0.16, 0.11, 0.08, 0.32))
	_stick_base.draw_arc(c, STICK_RADIUS + 8.0, 0.0, TAU, 32, Color(1, 1, 1, 0.65), 3.0, true)
	var knob := c + _stick_vec * STICK_RADIUS
	_stick_base.draw_circle(knob, 22.0, Color(1.0, 0.96, 0.88, 0.88))
	_stick_base.draw_arc(knob, 22.0, 0.0, TAU, 24, Color("3e2618"), 3.0, true)

extends Control
## TitleScreen controller.
##
## Overlays a clean, floating cozy title card on top of a live, gently orbiting
## 3D view of the sunlit neighborhood (TitleScreen.tscn) with Continue /
## New Adventure / About & Controls (containing the creative-inspiration
## attribution required by AGENTS.md).

const COZY_THEME := preload("res://assets/ui/cozy_theme.tres")
const MAIN_SCENE := "res://scenes/main/Main.tscn"

@onready var _cam_pivot: Node3D = get_node_or_null(^"Backdrop3D/OrbitPivot")

var _continue_btn: Button
var _new_btn: Button
var _about_btn: Button
var _about_backdrop: ColorRect
var _about_close_btn: Button
var _storage_note: Label


func _ready() -> void:
	theme = COZY_THEME
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	_refresh_buttons()


func _process(delta: float) -> void:
	if _cam_pivot:
		_cam_pivot.rotation.y += delta * 0.085


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).physical_keycode == KEY_ESCAPE and _about_backdrop.visible:
			_close_about()
			get_viewport().set_input_as_handled()


func _refresh_buttons() -> void:
	var gm = get_node_or_null(^"/root/GameManager")
	var has_save: bool = gm != null and gm.has_save() and (not gm.search_history.is_empty() or gm.snacks > 0 or gm.level > 1)
	_continue_btn.visible = has_save
	if has_save:
		_continue_btn.grab_focus()
	else:
		_new_btn.grab_focus()
	if gm and not gm.is_storage_persistent():
		_storage_note.visible = true
		_storage_note.text = "Private browser mode detected: progress is session-only."


func _on_continue_pressed() -> void:
	_play_click()
	get_tree().change_scene_to_file(MAIN_SCENE)


func _on_new_game_pressed() -> void:
	_play_click()
	var gm = get_node_or_null(^"/root/GameManager")
	if gm:
		gm.delete_save()
		gm.new_game()
	get_tree().change_scene_to_file(MAIN_SCENE)


func _open_about() -> void:
	_play_click()
	_about_backdrop.visible = true
	_about_close_btn.grab_focus()


func _close_about() -> void:
	_play_click()
	_about_backdrop.visible = false
	_about_btn.grab_focus()


func _play_click() -> void:
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_ui_click()


func _make_card(bg: Color, border: Color, radius: int, pad: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.shadow_color = Color(0.14, 0.09, 0.06, 0.30)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0, 6)
	return sb


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	# Soft warm vignette so the floating card pops over the live 3D neighborhood
	var tint := ColorRect.new()
	tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.color = Color(0.10, 0.14, 0.18, 0.14)
	add_child(tint)

	# Center card
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(520, 0)
	card.add_theme_stylebox_override(&"panel", _make_card(Color(1.0, 0.97, 0.91, 0.94), Color("3e2618"), 26, 28))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 14)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "Kenta's Sunny Neighborhood"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override(&"font_color", Color("e04b38"))
	title.add_theme_color_override(&"font_outline_color", Color("3e2618"))
	title.add_theme_constant_override(&"outline_size", 5)
	title.add_theme_font_size_override(&"font_size", 34)
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "A Cozy 3D Pet-Search & Exploration Adventure"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_color_override(&"font_color", Color("5c4230"))
	subtitle.add_theme_font_size_override(&"font_size", 17)
	vbox.add_child(subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	vbox.add_child(spacer)

	_continue_btn = Button.new()
	_continue_btn.text = "Continue Adventure"
	_continue_btn.custom_minimum_size = Vector2(0, 48)
	_continue_btn.pressed.connect(_on_continue_pressed)
	vbox.add_child(_continue_btn)

	_new_btn = Button.new()
	_new_btn.text = "New Adventure"
	_new_btn.custom_minimum_size = Vector2(0, 48)
	_new_btn.pressed.connect(_on_new_game_pressed)
	vbox.add_child(_new_btn)

	_about_btn = Button.new()
	_about_btn.text = "About & Controls"
	_about_btn.custom_minimum_size = Vector2(0, 44)
	_about_btn.pressed.connect(_open_about)
	vbox.add_child(_about_btn)

	_storage_note = Label.new()
	_storage_note.visible = false
	_storage_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_storage_note.add_theme_color_override(&"font_color", Color("a8432b"))
	_storage_note.add_theme_font_size_override(&"font_size", 13)
	vbox.add_child(_storage_note)

	# About / Credits modal (creative inspiration credit lives strictly here per AGENTS.md)
	_about_backdrop = ColorRect.new()
	_about_backdrop.visible = false
	_about_backdrop.color = Color(0.08, 0.06, 0.04, 0.64)
	_about_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_about_backdrop)

	var about_center := CenterContainer.new()
	about_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_about_backdrop.add_child(about_center)

	var about_card := PanelContainer.new()
	about_card.custom_minimum_size = Vector2(560, 0)
	about_card.add_theme_stylebox_override(&"panel", _make_card(Color(1.0, 0.97, 0.91, 0.99), Color("3e2618"), 22, 24))
	about_center.add_child(about_card)

	var av := VBoxContainer.new()
	av.add_theme_constant_override(&"separation", 12)
	about_card.add_child(av)

	var ah := Label.new()
	ah.text = "About & Controls"
	ah.add_theme_color_override(&"font_color", Color("3e2618"))
	ah.add_theme_font_size_override(&"font_size", 24)
	av.add_child(ah)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_color_override(&"font_color", Color("4a3222"))
	body.add_theme_font_size_override(&"font_size", 15)
	body.text = (
		"Controls:\n"
		+ "• WASD / Arrow Keys: Move\n"
		+ "• Mouse / Right Stick: Look Around\n"
		+ "• Space: Jump   |   Shift: Sprint   |   Q: Dash\n"
		+ "• E: Talk to NPCs, Inspect Clues & Use Stands\n"
		+ "• F: Toss Fetch Ball for Mochi (after reunion!)\n"
		+ "• T: Switch Time of Day (Morning / Afternoon / Sunset)\n"
		+ "• M: Neighborhood Map & Landmark Fast-Travel\n"
		+ "• P / Tab: Explorer Profile & Pet Search History\n"
		+ "• Esc: Pause Menu, Sound & Touch Controls\n\n"
		+ "Creative Inspiration:\n"
		+ "Warmly inspired by the cozy Japanese suburban spirit of Crayon Shin-chan by Yoshito Usui. "
		+ "All characters, pets, props, and dialogue (Kenta, Mochi, Robo-Beetle) are original IP.\n\n"
		+ "Built with Godot 4 (GDScript, Compatibility / WebGL 2.0)."
	)
	av.add_child(body)

	_about_close_btn = Button.new()
	_about_close_btn.text = "Back"
	_about_close_btn.pressed.connect(_close_about)
	av.add_child(_about_close_btn)

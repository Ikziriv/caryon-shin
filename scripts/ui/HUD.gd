extends CanvasLayer
## Main HUD controller.
##
## Connects to GameManager and QuestManager signals for:
## - Top-left Health pill, Snack counter, and Explorer Level/XP pill
## - Top-right Star + dynamic quest objective
## - Bottom-center NPC Dialogue box (driven by GameManager.dialogue_requested)
## - Toggleable Profile & Historical Pet Search Journal modal ([P] or [Tab])
## - Level-Up toast notification & browser storage warning

const COZY_THEME := preload("res://assets/ui/cozy_theme.tres")
const TOUCH_CONTROLS_SCRIPT := preload("res://scripts/ui/TouchControls.gd")
const MAP_TEXTURE := preload("res://assets/textures/map/neighborhood_map.png")

const FAST_TRAVEL_POINTS := [
	{"name": "Front Yard Gate (Mom)", "pos": Vector3(-2.5, 0.2, -1.5)},
	{"name": "Sandy Lane Vending Machine", "pos": Vector3(-2.8, 0.2, -12.2)},
	{"name": "Park Playground & Swings", "pos": Vector3(11.5, 0.2, -8.5)},
	{"name": "Sunny Bakery (Crosswalk)", "pos": Vector3(3.5, 0.2, -26.5)},
]

@onready var _margin: MarginContainer = $Margin
@onready var _root: Control = $Margin/Root
@onready var _top_left: VBoxContainer = $Margin/Root/TopLeft
@onready var _health_bar: TextureProgressBar = %HealthBar
@onready var _health_label: Label = %HealthLabel
@onready var _snack_label: Label = %SnackLabel
@onready var _quest_label: Label = %QuestLabel
@onready var _storage_banner: PanelContainer = %StorageBanner
@onready var _storage_label: Label = %StorageLabel

var _health_tween: Tween
var _snack_tween: Tween
var _typewriter_tween: Tween
var _modal_tween: Tween
var _toast_tween: Tween
var _last_snacks: int = -1
var _last_history_count: int = 0
var _level_label: Label
var _xp_bar: ProgressBar
var _toast_panel: PanelContainer
var _toast_label: Label

# Dialogue state
var _dialogue_panel: PanelContainer
var _dialogue_speaker: Label
var _dialogue_role: Label
var _dialogue_body: Label
var _dialogue_next_btn: Button
var _dialogue_lines: Array[String] = []
var _dialogue_index: int = 0
var _dialogue_voice_pitch: float = 1.0

# Profile & Historical Pet Search modal
var _profile_backdrop: ColorRect
var _profile_card: PanelContainer
var _profile_stats_label: Label
var _profile_xp_bar: ProgressBar
var _profile_items_box: VBoxContainer
var _profile_history_box: VBoxContainer
var _profile_close_btn: Button

# Pause menu overlay
var _pause_backdrop: ColorRect
var _pause_resume_btn: Button
var _pause_sound_btn: Button
var _pause_time_btn: Button
var _touch_controls: Control
var _photo_mode: bool = false

# Neighborhood Map & Fast-Travel modal
var _map_backdrop: ColorRect
var _map_close_btn: Button


func _ready() -> void:
	_margin.theme = COZY_THEME
	_touch_controls = TOUCH_CONTROLS_SCRIPT.new()
	_touch_controls.name = "TouchControls"
	_root.add_child(_touch_controls)
	_build_level_pill()
	_build_dialogue_box()
	_build_profile_modal()
	_build_map_modal()
	_build_pause_menu()
	_build_toast()

	var am_start = get_node_or_null(^"/root/AudioManager")
	if am_start and am_start.has_method(&"start_neighborhood_music"):
		am_start.call(&"start_neighborhood_music")

	var gm = get_node_or_null(^"/root/GameManager")
	if gm:
		_health_bar.max_value = gm.max_health
		_health_bar.value = gm.health
		_update_health_label(gm.health, gm.max_health)
		_update_snacks(gm.snacks)
		_on_xp_changed(gm.xp, gm.get_xp_to_next_level(), gm.level)

		gm.health_changed.connect(_on_health_changed)
		gm.snacks_changed.connect(_update_snacks)
		gm.xp_changed.connect(_on_xp_changed)
		gm.level_up.connect(_on_level_up)
		gm.inventory_changed.connect(_on_profile_data_changed)
		gm.search_history_updated.connect(_on_profile_data_changed)
		gm.dialogue_requested.connect(_open_dialogue)
		gm.storage_status_changed.connect(_on_storage_status_changed)
		if not gm.is_storage_persistent():
			_on_storage_status_changed(false, "Progress won't persist in this browser window.")
	else:
		_update_health_label(3, 3)
		_update_snacks(42)

	var qm = get_node_or_null(^"/root/QuestManager")
	if qm:
		_update_objective(qm.get_objective_text())
		qm.objective_updated.connect(_update_objective)
		qm.quest_completed.connect(_on_quest_completed)
	else:
		_update_objective("Find Mochi!")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		if _dialogue_panel.visible and (k == KEY_SPACE or k == KEY_E or k == KEY_ENTER):
			_advance_dialogue()
			get_viewport().set_input_as_handled()
			return
		if k == KEY_F2:
			toggle_photo_mode()
			get_viewport().set_input_as_handled()
			return
		if k == KEY_T and not _dialogue_panel.visible and not _profile_backdrop.visible and not _pause_backdrop.visible and not _map_backdrop.visible:
			_cycle_time_of_day()
			get_viewport().set_input_as_handled()
			return
		if k == KEY_M and not _dialogue_panel.visible and not _profile_backdrop.visible and not _pause_backdrop.visible and not _photo_mode:
			toggle_map()
			get_viewport().set_input_as_handled()
			return
		if k == KEY_P or k == KEY_TAB:
			if not _dialogue_panel.visible and not _pause_backdrop.visible and not _map_backdrop.visible and not _photo_mode:
				toggle_profile()
				get_viewport().set_input_as_handled()
		elif k == KEY_ESCAPE:
			if _photo_mode:
				toggle_photo_mode()
				get_viewport().set_input_as_handled()
			elif _map_backdrop.visible:
				close_map()
				get_viewport().set_input_as_handled()
			elif _profile_backdrop.visible:
				close_profile()
				get_viewport().set_input_as_handled()
			elif not _dialogue_panel.visible:
				toggle_pause()
				get_viewport().set_input_as_handled()


# ==========================================================================
# HUD updates
# ==========================================================================

func _on_health_changed(value: int) -> void:
	var gm = get_node_or_null(^"/root/GameManager")
	var max_hp: int = gm.max_health if gm else 3
	_health_bar.max_value = max_hp
	_update_health_label(value, max_hp)

	if _health_tween and _health_tween.is_running():
		_health_tween.kill()
	_health_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_health_tween.tween_property(_health_bar, ^"value", float(value), 0.25)


func _update_health_label(current: int, maximum: int) -> void:
	_health_label.text = "%d/%d" % [current, maximum]


func _update_snacks(count: int) -> void:
	var increased := _last_snacks >= 0 and count > _last_snacks
	_last_snacks = count
	_snack_label.text = str(count)
	if increased:
		var am = get_node_or_null(^"/root/AudioManager")
		if am:
			am.play_snack_pickup()
		_snack_label.pivot_offset = _snack_label.size * 0.5
		if _snack_tween and _snack_tween.is_running():
			_snack_tween.kill()
		_snack_label.scale = Vector2(1.24, 1.24)
		_snack_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		_snack_tween.tween_property(_snack_label, ^"scale", Vector2.ONE, 0.24)


func _update_objective(text: String) -> void:
	_quest_label.text = text


func _on_xp_changed(current_xp: int, needed_xp: int, current_level: int) -> void:
	if _level_label:
		_level_label.text = "Lv.%d  %d/%d XP  [P]" % [current_level, current_xp, needed_xp]
	if _xp_bar:
		_xp_bar.max_value = maxf(float(needed_xp), 1.0)
		_xp_bar.value = float(current_xp)
	if _profile_backdrop and _profile_backdrop.visible:
		_refresh_profile()


func _on_level_up(new_level: int) -> void:
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_level_up()
	_show_toast("Level Up! Explorer Lv.%d" % new_level)


func _on_quest_completed(quest_id: String) -> void:
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_level_up()
	if quest_id == "bakery_delivery":
		_show_toast("All Chapters Complete! Grand Neighborhood Champion!")
	elif quest_id == "robo_beetle_hunt":
		_show_toast("Robo-Beetle Complete! Visit Sunny Bakery Across the Street!")
	elif quest_id == "wheres_mochi":
		var qm = get_node_or_null(^"/root/QuestManager")
		var pet_name: String = qm.PET_NAME if qm else "Mochi"
		_show_toast("Reunited with %s! New Chapter Started!" % pet_name)


func _on_profile_data_changed(_arg = null) -> void:
	var gm = get_node_or_null(^"/root/GameManager")
	if gm and gm.search_history.size() > _last_history_count:
		_last_history_count = gm.search_history.size()
		var am = get_node_or_null(^"/root/AudioManager")
		if am:
			am.play_clue_found()
	if _profile_backdrop and _profile_backdrop.visible:
		_refresh_profile()


func _on_storage_status_changed(persistent: bool, message: String) -> void:
	_storage_banner.visible = not persistent and not message.is_empty()
	_storage_label.text = message


# ==========================================================================
# Dialogue Overlay
# ==========================================================================

func _open_dialogue(speaker: String, lines: Array, role: String = "") -> void:
	_dialogue_lines.clear()
	for l in lines:
		_dialogue_lines.append(String(l))
	if _dialogue_lines.is_empty():
		return
	_dialogue_index = 0
	_dialogue_speaker.text = speaker
	_dialogue_role.text = role
	_dialogue_role.visible = not role.is_empty()
	_dialogue_voice_pitch = 1.28 if role == "Best Buddy" else (0.94 if speaker == "Mom" else 1.08)
	_dialogue_panel.visible = true
	_set_player_input(false)
	_set_camera_dialogue_focus(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_dialogue_line()
	_dialogue_next_btn.grab_focus()


func _show_dialogue_line() -> void:
	var line := _dialogue_lines[_dialogue_index]
	_dialogue_body.text = line
	_dialogue_body.visible_ratio = 0.0
	var is_last := _dialogue_index >= _dialogue_lines.size() - 1
	_dialogue_next_btn.text = "Close [E]" if is_last else "Next [E]"

	if _typewriter_tween and _typewriter_tween.is_running():
		_typewriter_tween.kill()
	var dur := clampf(float(line.length()) * 0.022, 0.25, 1.4)
	_typewriter_tween = create_tween()
	_typewriter_tween.tween_property(_dialogue_body, ^"visible_ratio", 1.0, dur)
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_voice_blip(_dialogue_voice_pitch)


func _advance_dialogue() -> void:
	# If typewriter is still revealing text, finish the current line first.
	if _dialogue_body.visible_ratio < 0.99:
		if _typewriter_tween and _typewriter_tween.is_running():
			_typewriter_tween.kill()
		_dialogue_body.visible_ratio = 1.0
		return
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_ui_click()
	_dialogue_index += 1
	if _dialogue_index >= _dialogue_lines.size():
		_dialogue_panel.visible = false
		_set_player_input(true)
		_set_camera_dialogue_focus(false)
		return
	_show_dialogue_line()


func _set_camera_dialogue_focus(active: bool) -> void:
	var player = get_tree().get_first_node_in_group(&"player")
	if player and player.has_method(&"set_dialogue_focus"):
		player.call(&"set_dialogue_focus", active)


# ==========================================================================
# Profile & Historical Pet Search Journal Modal
# ==========================================================================

func toggle_profile() -> void:
	if _profile_backdrop.visible:
		close_profile()
	else:
		open_profile()


func open_profile() -> void:
	_refresh_profile()
	_profile_backdrop.visible = true
	_profile_backdrop.modulate.a = 0.0
	if _profile_card:
		_profile_card.pivot_offset = _profile_card.size * 0.5
		_profile_card.scale = Vector2(0.94, 0.94)
	if _modal_tween and _modal_tween.is_running():
		_modal_tween.kill()
	_modal_tween = create_tween().set_parallel(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_modal_tween.tween_property(_profile_backdrop, ^"modulate:a", 1.0, 0.18)
	if _profile_card:
		_modal_tween.tween_property(_profile_card, ^"scale", Vector2.ONE, 0.22)
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_ui_click()
	_set_player_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_profile_close_btn.grab_focus()


func close_profile() -> void:
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_ui_click()
	_profile_backdrop.visible = false
	_set_player_input(true)


func _refresh_profile() -> void:
	var gm = get_node_or_null(^"/root/GameManager")
	var qm = get_node_or_null(^"/root/QuestManager")
	if gm == null:
		return

	var needed: int = gm.get_xp_to_next_level()
	var pet_name: String = qm.PET_NAME if qm else "Mochi"
	var objective: String = qm.get_objective_text() if qm else "Explore the neighborhood."

	var rank: String = gm.get_explorer_rank() if gm.has_method(&"get_explorer_rank") else gm.PLAYER_TITLE
	_profile_stats_label.text = "%s — %s\nExplorer Level: %d   |   XP: %d / %d\nHealth: %d / %d   |   Snacks: %d   |   Fetch Catches: %d\nCurrent Goal: %s" % [
		gm.PLAYER_NAME, rank, gm.level, gm.xp, needed,
		gm.health, gm.max_health, gm.snacks, gm.fetch_catches, objective
	]
	_profile_xp_bar.max_value = maxf(float(needed), 1.0)
	_profile_xp_bar.value = float(gm.xp)

	for c in _profile_items_box.get_children():
		c.queue_free()
	if gm.inventory.is_empty():
		_add_list_label(_profile_items_box, "No items collected yet. Pick up snacks around the lane!", Color("6e5a4b"))
	else:
		for item_id in gm.inventory.keys():
			var entry: Dictionary = gm.inventory[item_id]
			_add_list_label(
				_profile_items_box,
				"• %s  x%d  (%s)" % [entry.get("name", item_id), int(entry.get("count", 1)), entry.get("category", "Item")],
				Color("3e2618")
			)

	for c in _profile_history_box.get_children():
		c.queue_free()
	if gm.search_history.is_empty():
		_add_list_label(
			_profile_history_box,
			"No clues logged for %s yet. Talk to Mom in the front yard or inspect paw prints!" % pet_name,
			Color("6e5a4b")
		)
	else:
		for h in gm.search_history:
			var text := "#%d  %s  [%s]\n%s" % [
				int(h.get("step", 1)),
				String(h.get("title", "Clue")),
				String(h.get("location", "Neighborhood")),
				String(h.get("summary", "")),
			]
			_add_list_label(_profile_history_box, text, Color("3e2618"))


func _set_player_input(enabled: bool) -> void:
	var player = get_tree().get_first_node_in_group(&"player")
	if player and "input_enabled" in player:
		player.input_enabled = enabled


# ==========================================================================
# Procedural UI Builders (clean, anchored, zero-clutter styling)
# ==========================================================================

func _make_box(bg: Color, border: Color, radius: int, pad: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


func _build_level_pill() -> void:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pill.add_theme_stylebox_override(&"panel", _make_box(Color(0.20, 0.14, 0.10, 0.56), Color(1, 1, 1, 0.0), 14, 8))
	_top_left.add_child(pill)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override(&"separation", 4)
	pill.add_child(vbox)

	_level_label = Label.new()
	_level_label.text = "Lv.1  0/50 XP  [P]"
	_level_label.add_theme_color_override(&"font_color", Color.WHITE)
	_level_label.add_theme_color_override(&"font_outline_color", Color(0.16, 0.10, 0.06, 0.85))
	_level_label.add_theme_constant_override(&"outline_size", 3)
	_level_label.add_theme_font_size_override(&"font_size", 14)
	vbox.add_child(_level_label)

	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(170, 8)
	_xp_bar.show_percentage = false
	_xp_bar.max_value = 50.0
	_xp_bar.value = 0.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.12, 0.08, 0.06, 0.6)
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("ffd23f")
	fill.set_corner_radius_all(4)
	_xp_bar.add_theme_stylebox_override(&"background", bg)
	_xp_bar.add_theme_stylebox_override(&"fill", fill)
	vbox.add_child(_xp_bar)


func _build_dialogue_box() -> void:
	_dialogue_panel = PanelContainer.new()
	_dialogue_panel.visible = false
	_dialogue_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_dialogue_panel.offset_left = -340
	_dialogue_panel.offset_right = 340
	_dialogue_panel.offset_top = -175
	_dialogue_panel.offset_bottom = -16
	_dialogue_panel.add_theme_stylebox_override(
		&"panel", _make_box(Color(1.0, 0.97, 0.91, 0.97), Color("3e2618"), 20, 18)
	)
	_root.add_child(_dialogue_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 8)
	_dialogue_panel.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override(&"separation", 10)
	vbox.add_child(header)

	_dialogue_speaker = Label.new()
	_dialogue_speaker.add_theme_color_override(&"font_color", Color("d95238"))
	_dialogue_speaker.add_theme_font_size_override(&"font_size", 22)
	header.add_child(_dialogue_speaker)

	_dialogue_role = Label.new()
	_dialogue_role.add_theme_color_override(&"font_color", Color("7a6352"))
	_dialogue_role.add_theme_font_size_override(&"font_size", 15)
	header.add_child(_dialogue_role)

	_dialogue_body = Label.new()
	_dialogue_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_body.custom_minimum_size = Vector2(620, 56)
	_dialogue_body.add_theme_color_override(&"font_color", Color("332116"))
	_dialogue_body.add_theme_font_size_override(&"font_size", 18)
	vbox.add_child(_dialogue_body)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(footer)

	_dialogue_next_btn = Button.new()
	_dialogue_next_btn.text = "Next [E]"
	_dialogue_next_btn.pressed.connect(_advance_dialogue)
	footer.add_child(_dialogue_next_btn)


func _build_profile_modal() -> void:
	_profile_backdrop = ColorRect.new()
	_profile_backdrop.visible = false
	_profile_backdrop.color = Color(0.08, 0.06, 0.04, 0.58)
	_profile_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_profile_backdrop)

	var card := PanelContainer.new()
	_profile_card = card
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -410
	card.offset_right = 410
	card.offset_top = -255
	card.offset_bottom = 255
	card.add_theme_stylebox_override(
		&"panel", _make_box(Color(1.0, 0.97, 0.91, 0.99), Color("3e2618"), 22, 22)
	)
	_profile_backdrop.add_child(card)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override(&"separation", 14)
	card.add_child(outer)

	var top := HBoxContainer.new()
	outer.add_child(top)

	var title := Label.new()
	title.text = "Explorer Profile & Pet Search History"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override(&"font_color", Color("3e2618"))
	title.add_theme_font_size_override(&"font_size", 24)
	top.add_child(title)

	_profile_close_btn = Button.new()
	_profile_close_btn.text = "Close [P]"
	_profile_close_btn.pressed.connect(close_profile)
	top.add_child(_profile_close_btn)

	_profile_stats_label = Label.new()
	_profile_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_profile_stats_label.add_theme_color_override(&"font_color", Color("4a3222"))
	_profile_stats_label.add_theme_font_size_override(&"font_size", 16)
	outer.add_child(_profile_stats_label)

	_profile_xp_bar = ProgressBar.new()
	_profile_xp_bar.custom_minimum_size = Vector2(0, 14)
	_profile_xp_bar.show_percentage = false
	outer.add_child(_profile_xp_bar)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override(&"separation", 18)
	outer.add_child(cols)

	# Left: Collected Items
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	var items_h := Label.new()
	items_h.text = "Collected Items"
	items_h.add_theme_color_override(&"font_color", Color("d95238"))
	items_h.add_theme_font_size_override(&"font_size", 18)
	left.add_child(items_h)

	var items_scroll := ScrollContainer.new()
	items_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(items_scroll)
	_profile_items_box = VBoxContainer.new()
	_profile_items_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_profile_items_box.add_theme_constant_override(&"separation", 6)
	items_scroll.add_child(_profile_items_box)

	# Right: Historical Pet Search Log
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	var hist_h := Label.new()
	hist_h.text = "Pet Search History (Clues & Sightings)"
	hist_h.add_theme_color_override(&"font_color", Color("2d7ec4"))
	hist_h.add_theme_font_size_override(&"font_size", 18)
	right.add_child(hist_h)

	var hist_scroll := ScrollContainer.new()
	hist_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(hist_scroll)
	_profile_history_box = VBoxContainer.new()
	_profile_history_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_profile_history_box.add_theme_constant_override(&"separation", 10)
	hist_scroll.add_child(_profile_history_box)


func _add_list_label(parent: VBoxContainer, txt: String, col: Color) -> void:
	var l := Label.new()
	l.text = txt
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override(&"font_color", col)
	l.add_theme_font_size_override(&"font_size", 15)
	parent.add_child(l)


func _cycle_time_of_day() -> void:
	var tod = get_parent().get_node_or_null(^"TimeOfDayManager") if get_parent() else null
	if tod == null or not tod.has_method(&"cycle_period"):
		return
	var label: String = tod.call(&"cycle_period", false)
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_ui_click()
	if _pause_time_btn:
		_pause_time_btn.text = "Time: %s [T]" % label
	_show_toast("Time of Day: %s" % label)


func toggle_map() -> void:
	if _map_backdrop.visible:
		close_map()
	else:
		open_map()


func open_map() -> void:
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_ui_click()
	_map_backdrop.visible = true
	_set_player_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_map_close_btn.grab_focus()


func close_map() -> void:
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_ui_click()
	_map_backdrop.visible = false
	_set_player_input(true)


func fast_travel_to(landmark_name: String, dest: Vector3) -> bool:
	var player := get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	if player == null:
		return false
	player.global_position = dest
	player.velocity = Vector3.ZERO
	var dog := get_tree().get_first_node_in_group(&"pet_companion") as Node3D
	if dog and dog.has_method(&"is_following") and dog.call(&"is_following"):
		dog.global_position = dest + Vector3(1.5, 0.0, 1.2)
	CozyVFX.spawn_sparkle(player.get_parent(), dest, Color("a8f0ff"), 8)
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_clue_found()
	_map_backdrop.visible = false
	_set_player_input(true)
	_show_toast("Arrived: %s" % landmark_name)
	return true


func _build_map_modal() -> void:
	_map_backdrop = ColorRect.new()
	_map_backdrop.visible = false
	_map_backdrop.color = Color(0.08, 0.06, 0.04, 0.62)
	_map_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_map_backdrop)

	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -360
	card.offset_right = 360
	card.offset_top = -235
	card.offset_bottom = 235
	card.add_theme_stylebox_override(
		&"panel", _make_box(Color(1.0, 0.97, 0.91, 0.99), Color("3e2618"), 22, 22)
	)
	_map_backdrop.add_child(card)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override(&"separation", 14)
	card.add_child(outer)

	var top := HBoxContainer.new()
	outer.add_child(top)

	var title := Label.new()
	title.text = "Neighborhood Map & Fast-Travel"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override(&"font_color", Color("3e2618"))
	title.add_theme_font_size_override(&"font_size", 24)
	top.add_child(title)

	_map_close_btn = Button.new()
	_map_close_btn.text = "Close [M]"
	_map_close_btn.pressed.connect(close_map)
	top.add_child(_map_close_btn)

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override(&"separation", 18)
	outer.add_child(row)

	var map_img := TextureRect.new()
	map_img.texture = MAP_TEXTURE
	map_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	map_img.custom_minimum_size = Vector2(320, 320)
	row.add_child(map_img)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override(&"separation", 10)
	row.add_child(right)

	var hint := Label.new()
	hint.text = "Choose a Landmark to Fast-Travel:"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override(&"font_color", Color("5c4230"))
	hint.add_theme_font_size_override(&"font_size", 16)
	right.add_child(hint)

	for pt in FAST_TRAVEL_POINTS:
		var btn := Button.new()
		btn.text = String(pt["name"])
		btn.custom_minimum_size = Vector2(0, 44)
		btn.pressed.connect(fast_travel_to.bind(String(pt["name"]), pt["pos"]))
		right.add_child(btn)


func toggle_photo_mode() -> void:
	_photo_mode = not _photo_mode
	_margin.visible = not _photo_mode
	if _photo_mode:
		_pause_backdrop.visible = false
		_profile_backdrop.visible = false
		_set_player_input(true)
	else:
		var am = get_node_or_null(^"/root/AudioManager")
		if am:
			am.play_ui_click()


func toggle_pause() -> void:
	if _pause_backdrop.visible:
		close_pause()
	else:
		open_pause()


func open_pause() -> void:
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_ui_click()
		_pause_sound_btn.text = "Sound: ON" if am.sfx_enabled else "Sound: OFF"
	_pause_backdrop.visible = true
	_set_player_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_pause_resume_btn.grab_focus()


func close_pause() -> void:
	var am = get_node_or_null(^"/root/AudioManager")
	if am:
		am.play_ui_click()
	_pause_backdrop.visible = false
	_set_player_input(true)


func _build_pause_menu() -> void:
	_pause_backdrop = ColorRect.new()
	_pause_backdrop.visible = false
	_pause_backdrop.color = Color(0.08, 0.06, 0.04, 0.58)
	_pause_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_pause_backdrop)

	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -190
	card.offset_right = 190
	card.offset_top = -175
	card.offset_bottom = 175
	card.add_theme_stylebox_override(
		&"panel", _make_box(Color(1.0, 0.97, 0.91, 0.99), Color("3e2618"), 22, 22)
	)
	_pause_backdrop.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 10)
	card.add_child(vbox)

	var header := Label.new()
	header.text = "Paused"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_color_override(&"font_color", Color("3e2618"))
	header.add_theme_font_size_override(&"font_size", 26)
	vbox.add_child(header)

	_pause_resume_btn = Button.new()
	_pause_resume_btn.text = "Resume"
	_pause_resume_btn.pressed.connect(close_pause)
	vbox.add_child(_pause_resume_btn)

	var map_btn := Button.new()
	map_btn.text = "Neighborhood Map [M]"
	map_btn.pressed.connect(func():
		_pause_backdrop.visible = false
		open_map()
	)
	vbox.add_child(map_btn)

	var profile_btn := Button.new()
	profile_btn.text = "Explorer Profile [P]"
	profile_btn.pressed.connect(func():
		_pause_backdrop.visible = false
		open_profile()
	)
	vbox.add_child(profile_btn)

	var save_btn := Button.new()
	save_btn.text = "Save Game Now"
	save_btn.pressed.connect(func():
		var gm = get_node_or_null(^"/root/GameManager")
		if gm:
			var ok: bool = gm.save_game()
			_show_toast("Game Saved!" if ok else "Saved (Session Only)")
		close_pause()
	)
	vbox.add_child(save_btn)

	_pause_sound_btn = Button.new()
	_pause_sound_btn.text = "Sound: ON"
	_pause_sound_btn.pressed.connect(func():
		var am = get_node_or_null(^"/root/AudioManager")
		if am:
			am.sfx_enabled = not am.sfx_enabled
			am.music_enabled = am.sfx_enabled
			if not am.music_enabled:
				am.stop_music()
			_pause_sound_btn.text = "Sound: ON" if am.sfx_enabled else "Sound: OFF"
			am.play_ui_click()
	)
	vbox.add_child(_pause_sound_btn)

	var touch_btn := Button.new()
	touch_btn.text = "Toggle Touch Controls"
	touch_btn.pressed.connect(func():
		if _touch_controls:
			_touch_controls.call(&"set_touch_visible", not _touch_controls.visible)
		var am = get_node_or_null(^"/root/AudioManager")
		if am:
			am.play_ui_click()
	)
	vbox.add_child(touch_btn)

	_pause_time_btn = Button.new()
	_pause_time_btn.text = "Time: Sunny Afternoon [T]"
	_pause_time_btn.pressed.connect(_cycle_time_of_day)
	vbox.add_child(_pause_time_btn)

	var photo_btn := Button.new()
	photo_btn.text = "Photo Mode [F2]"
	photo_btn.pressed.connect(func():
		close_pause()
		toggle_photo_mode()
	)
	vbox.add_child(photo_btn)

	var title_btn := Button.new()
	title_btn.text = "Return to Title"
	title_btn.pressed.connect(func():
		var gm = get_node_or_null(^"/root/GameManager")
		if gm:
			gm.save_game()
		get_tree().change_scene_to_file("res://scenes/main/TitleScreen.tscn")
	)
	vbox.add_child(title_btn)


func _build_toast() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.offset_left = -180
	_toast_panel.offset_right = 180
	_toast_panel.offset_top = 18
	_toast_panel.offset_bottom = 64
	_toast_panel.add_theme_stylebox_override(
		&"panel", _make_box(Color("ffd23f"), Color("3e2618"), 18, 10)
	)
	_root.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_color_override(&"font_color", Color("3e2618"))
	_toast_label.add_theme_font_size_override(&"font_size", 18)
	_toast_panel.add_child(_toast_label)


func _show_toast(msg: String) -> void:
	_toast_label.text = msg
	_toast_panel.visible = true
	_toast_panel.modulate.a = 0.0
	if _toast_tween and _toast_tween.is_running():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_panel, ^"modulate:a", 1.0, 0.20)
	_toast_tween.tween_interval(2.2)
	_toast_tween.tween_property(_toast_panel, ^"modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(func():
		if is_instance_valid(_toast_panel):
			_toast_panel.visible = false
	)

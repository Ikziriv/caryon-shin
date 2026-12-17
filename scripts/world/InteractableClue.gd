@tool
extends Area3D
## Interactable pet-search clue (e.g. paw prints or dropped chew toy).
## Implements `interact(player)` for Player.gd's InteractArea (layer 3).

const VINYL_SHADER := preload("res://shaders/vinyl_toy.gdshader")

@export var clue_id: String = "paw_print_1"
@export var clue_title: String = "Fresh Paw Prints"
@export var clue_location: String = "Sandy Lane"
@export_multiline var clue_summary: String = "Small muddy paw prints heading north toward the park entrance."
@export var quest_event_id: String = "found_paw_print"
@export var xp_reward: int = 20

var _prompt: Label3D
var _discovered: bool = false


func _ready() -> void:
	collision_layer = 4
	collision_mask = 0
	add_to_group(&"minimap_poi")
	set_meta(&"minimap_color", Color("ff9e5e"))
	_build_visual()
	if not Engine.is_editor_hint():
		var gm = get_node_or_null(^"/root/GameManager")
		if gm and gm.is_collected(clue_id):
			_mark_discovered_visual()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or _prompt == null or _discovered:
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	_prompt.visible = player != null and global_position.distance_to(player.global_position) <= 2.8


func interact(_player: Node) -> void:
	if _discovered:
		return
	var gm = get_node_or_null(^"/root/GameManager")
	var qm = get_node_or_null(^"/root/QuestManager")
	var pet_name: String = qm.PET_NAME if qm else "Mochi"

	if gm:
		gm.mark_collected(clue_id)
		gm.record_search_clue(
			clue_id,
			clue_title.replace("{pet}", pet_name),
			clue_location,
			clue_summary.replace("{pet}", pet_name),
			xp_reward
		)
		gm.request_dialogue("Clue Found!", [
			"%s (%s)" % [clue_title.replace("{pet}", pet_name), clue_location],
			clue_summary.replace("{pet}", pet_name),
		], "Pet Search Journal")

	if qm and not quest_event_id.is_empty():
		qm.report_event(quest_event_id)

	CozyVFX.spawn_sparkle(get_parent(), global_position, Color("ffd84a"), 8)
	CozyVFX.spawn_popup(get_parent(), global_position, "Clue Logged! +%d XP" % xp_reward, Color("a8f0ff"))
	_mark_discovered_visual()


func _mark_discovered_visual() -> void:
	_discovered = true
	remove_from_group(&"minimap_poi")
	if _prompt:
		_prompt.visible = false


func _build_visual() -> void:
	for c in get_children():
		if c.name == "PawRoot" or c.name == "PromptLabel":
			c.queue_free()

	var root := Node3D.new()
	root.name = "PawRoot"
	add_child(root)

	var m_pad := ShaderMaterial.new()
	m_pad.shader = VINYL_SHADER
	m_pad.set_shader_parameter(&"albedo_color", Color("6e4a30"))
	m_pad.set_shader_parameter(&"use_vertex_color", false)
	m_pad.set_shader_parameter(&"roughness", 0.85)
	m_pad.set_shader_parameter(&"rim_strength", 0.3)

	# Stylized paw-print emblem slightly above dirt + golden sparkle ring
	var pad := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.18
	cm.bottom_radius = 0.18
	cm.height = 0.03
	pad.mesh = cm
	pad.material_override = m_pad
	pad.position = Vector3(0.0, 0.025, 0.0)
	root.add_child(pad)

	for toe in [Vector3(-0.15, 0.025, -0.18), Vector3(0.0, 0.025, -0.23), Vector3(0.15, 0.025, -0.18)]:
		var tm := MeshInstance3D.new()
		var tc := CylinderMesh.new()
		tc.top_radius = 0.065
		tc.bottom_radius = 0.065
		tc.height = 0.03
		tm.mesh = tc
		tm.material_override = m_pad
		tm.position = toe
		root.add_child(tm)

	_prompt = Label3D.new()
	_prompt.name = "PromptLabel"
	_prompt.text = "[E] Inspect Clue"
	_prompt.position = Vector3(0.0, 0.85, 0.0)
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.font_size = 34
	_prompt.outline_size = 9
	_prompt.modulate = Color("fff5c2")
	_prompt.outline_modulate = Color("2e1d13")
	_prompt.visible = Engine.is_editor_hint()
	add_child(_prompt)

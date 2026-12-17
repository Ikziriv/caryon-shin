@tool
extends StaticBody3D
## Cozy Japanese neighborhood vending machine!
## Lets Kenta spend collected snacks (`GameManager.spend_snacks`) to buy a
## refreshing Melon Soda that restores full health, adds to inventory, and
## grants bonus Explorer XP.

const VINYL_SHADER := preload("res://shaders/vinyl_toy.gdshader")
const SHADOW_SHADER := preload("res://shaders/contact_shadow.gdshader")

@export var snack_cost: int = 2
@export var xp_reward: int = 25
@export var item_id: String = "melon_soda_can"
@export var item_name: String = "Chilled Melon Soda"

var _prompt: Label3D


func _ready() -> void:
	collision_layer = 1 | 4
	add_to_group(&"minimap_poi")
	set_meta(&"minimap_color", Color("66d4a8"))
	_build_visual()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or _prompt == null:
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	_prompt.visible = player != null and global_position.distance_to(player.global_position) <= 3.0


func interact(_player: Node) -> void:
	var gm = get_node_or_null(^"/root/GameManager")
	var am = get_node_or_null(^"/root/AudioManager")
	if gm == null:
		return
	if gm.spend_snacks(snack_cost):
		gm.heal(gm.max_health)
		gm.add_item(item_id, item_name, 1, "Treat", xp_reward)
		if am:
			am.play_snack_pickup()
		CozyVFX.spawn_sparkle(get_parent(), global_position + Vector3(0.0, 0.8, 0.0), Color("72e8b0"), 8)
		CozyVFX.spawn_popup(get_parent(), global_position + Vector3(0.0, 0.8, 0.0),
			"Melon Soda! Full HP +%d XP" % xp_reward, Color("8ef5c8"))
	else:
		if am:
			am.play_ui_click()
		gm.request_dialogue("Vending Machine", [
			"Clunk! A chilled Melon Soda costs %d Snacks." % snack_cost,
			"Collect a few more snacks around the lane and park, then come back!"
		], "Neighborhood Treat")


func _build_visual() -> void:
	for c in get_children():
		if c.name == "MachineVisual" or c.name == "PromptLabel":
			c.queue_free()

	var root := Node3D.new()
	root.name = "MachineVisual"
	add_child(root)

	var m_body := _mat(Color("f5f1e6"), 0.50)
	var m_top := _mat(Color("e64e42"), 0.48)
	var m_glass := _mat(Color("85c5e0"), 0.25)
	var m_slot := _mat(Color("34383d"), 0.65)
	var m_can1 := _mat(Color("66d48e"), 0.35)
	var m_can2 := _mat(Color("f5b642"), 0.35)

	# Grounded contact shadow
	var sh := MeshInstance3D.new()
	var sq := PlaneMesh.new()
	sq.size = Vector2(1.4, 1.1)
	sh.mesh = sq
	var smat := ShaderMaterial.new()
	smat.shader = SHADOW_SHADER
	sh.material_override = smat
	sh.position = Vector3(0.0, 0.015, 0.0)
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sh)

	# Main vending machine cabinet + red header + display window + pickup tray
	_add_box(root, Vector3(0.0, 0.95, 0.0), Vector3(1.05, 1.9, 0.72), m_body)
	_add_box(root, Vector3(0.0, 1.72, 0.02), Vector3(1.07, 0.38, 0.74), m_top)
	_add_box(root, Vector3(0.0, 1.12, 0.35), Vector3(0.86, 0.68, 0.06), m_glass)
	_add_box(root, Vector3(0.0, 0.34, 0.35), Vector3(0.76, 0.28, 0.06), m_slot)
	# Colorful drink rows inside display
	for x in [-0.26, -0.09, 0.09, 0.26]:
		_add_box(root, Vector3(x, 1.24, 0.38), Vector3(0.11, 0.16, 0.05), m_can1)
		_add_box(root, Vector3(x, 0.98, 0.38), Vector3(0.11, 0.16, 0.05), m_can2)

	_prompt = Label3D.new()
	_prompt.name = "PromptLabel"
	_prompt.text = "[E] Melon Soda (%d Snacks)" % snack_cost
	_prompt.position = Vector3(0.0, 2.25, 0.0)
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.font_size = 34
	_prompt.outline_size = 9
	_prompt.modulate = Color("a6ffd8")
	_prompt.outline_modulate = Color("2e1d13")
	_prompt.visible = Engine.is_editor_hint()
	add_child(_prompt)


func _mat(col: Color, rough: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = VINYL_SHADER
	m.set_shader_parameter(&"albedo_color", col)
	m.set_shader_parameter(&"use_vertex_color", false)
	m.set_shader_parameter(&"roughness", rough)
	m.set_shader_parameter(&"rim_strength", 0.22)
	return m


func _add_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	mi.mesh = b
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)

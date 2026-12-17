@tool
extends Area3D
## Collectible snack/item pickup: bobs gently, auto-collects on player touch,
## grants snacks + inventory entry + XP, and persists via GameManager.collected_ids.

const VINYL_SHADER := preload("res://shaders/vinyl_toy.gdshader")

@export var pickup_id: String = "snack_01"
@export var item_id: String = "choco_star"
@export var item_name: String = "Choco Star Box"
@export var item_category: String = "Snack"
@export var snack_value: int = 1
@export var xp_reward: int = 15
@export var quest_event_id: String = ""
@export var box_color: Color = Color("7bc96f")

var _mesh: MeshInstance3D
var _t: float = 0.0


func _ready() -> void:
	collision_layer = 4
	collision_mask = 2  # Player layer
	_build_visual()
	if not Engine.is_editor_hint():
		var gm = get_node_or_null(^"/root/GameManager")
		if gm and gm.is_collected(pickup_id):
			queue_free()
			return
		body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _mesh == null:
		return
	_t += delta * 3.0
	_mesh.position.y = 0.55 + sin(_t) * 0.10
	_mesh.rotation.y += delta * 1.8


func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group(&"player"):
		return
	collect()


func collect() -> void:
	CozyVFX.spawn_sparkle(get_parent(), global_position, box_color, 7)
	var popup_txt := "+%d Snack  +%d XP" % [snack_value, xp_reward] if snack_value > 0 else "+1 %s  +%d XP" % [item_name, xp_reward]
	CozyVFX.spawn_popup(get_parent(), global_position, popup_txt, Color("fff3a6"))
	var gm = get_node_or_null(^"/root/GameManager")
	if gm:
		gm.mark_collected(pickup_id)
		if snack_value > 0:
			gm.add_snacks(snack_value)
		gm.add_item(item_id, item_name, 1, item_category, xp_reward)
	var qm = get_node_or_null(^"/root/QuestManager")
	if qm and not quest_event_id.is_empty():
		qm.report_event(quest_event_id)
	queue_free()


func _build_visual() -> void:
	for c in get_children():
		if c.name == "SnackMesh":
			c.queue_free()
	_mesh = MeshInstance3D.new()
	_mesh.name = "SnackMesh"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.32, 0.42, 0.22)
	_mesh.mesh = bm
	var m := ShaderMaterial.new()
	m.shader = VINYL_SHADER
	m.set_shader_parameter(&"albedo_color", box_color)
	m.set_shader_parameter(&"use_vertex_color", false)
	m.set_shader_parameter(&"roughness", 0.42)
	m.set_shader_parameter(&"rim_strength", 0.35)
	_mesh.material_override = m
	_mesh.position = Vector3(0.0, 0.55, 0.0)
	_mesh.rotation_degrees = Vector3(12.0, 0.0, 14.0)
	add_child(_mesh)

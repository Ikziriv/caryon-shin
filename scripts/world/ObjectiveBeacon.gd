extends Node3D
## Subtle diegetic 3D floating golden star/diamond beacon above the current
## active quest target (Mom -> unfound Paw Clues -> Mochi -> Robo-Beetle Parts
## -> Mom). Automatically hides once all chapters are complete.

const VINYL_SHADER := preload("res://shaders/vinyl_toy.gdshader")

@export var hover_height: float = 2.6

var _marker: MeshInstance3D
var _target_pos: Vector3 = Vector3.ZERO
var _has_target: bool = false
var _t: float = 0.0


func _ready() -> void:
	_build_marker()
	var qm = get_node_or_null(^"/root/QuestManager")
	if qm:
		qm.objective_updated.connect(_on_objective_changed)
	_refresh_target.call_deferred()


func _process(delta: float) -> void:
	visible = _has_target
	if not _has_target or _marker == null:
		return
	_t += delta * 2.8
	global_position = global_position.lerp(_target_pos + Vector3(0.0, hover_height, 0.0), minf(delta * 6.0, 1.0))
	_marker.position.y = sin(_t) * 0.22
	_marker.rotation.y += delta * 2.2


func _on_objective_changed(_text: String) -> void:
	_refresh_target()


func _refresh_target() -> void:
	var qm = get_node_or_null(^"/root/QuestManager")
	var gm = get_node_or_null(^"/root/GameManager")
	var parent := get_parent()
	if qm == null or parent == null:
		_has_target = false
		return

	var target_node: Node3D = null
	var qid: String = qm.active_quest_id
	var step: int = qm.step_index

	if qid == "wheres_mochi":
		if step == 0:
			target_node = parent.get_node_or_null(^"Interactables/MomNPC") as Node3D
		elif step == 1:
			for cname in ["PawClue1", "PawClue2", "PawClue3"]:
				var c := parent.get_node_or_null("Interactables/" + cname) as Node3D
				if c and (gm == null or not gm.is_collected(c.get("clue_id"))):
					target_node = c
					break
		elif step == 2:
			target_node = parent.get_node_or_null(^"Interactables/PetDogNPC") as Node3D
	elif qid == "robo_beetle_hunt":
		if step == 0:
			for pname in ["RoboPart1", "RoboPart2", "RoboPart3", "RoboPart4"]:
				var p := parent.get_node_or_null("Interactables/" + pname) as Node3D
				if is_instance_valid(p):
					target_node = p
					break
		elif step == 1:
			target_node = parent.get_node_or_null(^"Interactables/MomNPC") as Node3D
	elif qid == "bakery_delivery":
		if step == 0 or step == 2:
			target_node = parent.get_node_or_null(^"Interactables/BakerNPC") as Node3D
		elif step == 1:
			target_node = parent.get_node_or_null(^"Interactables/NeighborNPC") as Node3D

	if is_instance_valid(target_node):
		_target_pos = target_node.global_position
		_has_target = true
	else:
		_has_target = false


func _build_marker() -> void:
	_marker = MeshInstance3D.new()
	var mesh := PrismMesh.new()
	mesh.size = Vector3(0.45, 0.55, 0.45)
	_marker.mesh = mesh
	_marker.rotation_degrees = Vector3(180.0, 0.0, 0.0)  # Points downward toward target
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var m := ShaderMaterial.new()
	m.shader = VINYL_SHADER
	m.set_shader_parameter(&"albedo_color", Color("ffd84a"))
	m.set_shader_parameter(&"use_vertex_color", false)
	m.set_shader_parameter(&"roughness", 0.35)
	m.set_shader_parameter(&"shadow_lift", 0.30)
	m.set_shader_parameter(&"rim_strength", 0.45)
	_marker.material_override = m
	add_child(_marker)

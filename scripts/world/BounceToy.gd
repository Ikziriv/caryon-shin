@tool
extends Area3D
## Playful neighborhood park spring bounce pad!
## Launches Kenta upward with a squash-and-stretch spring tween, boing SFX,
## sparkle burst, and a tiny bonus XP reward on cooldown.

const VINYL_SHADER := preload("res://shaders/vinyl_toy.gdshader")

@export var bounce_velocity: float = 11.2
@export var xp_bonus: int = 5
@export var xp_cooldown: float = 4.0

var _top_pad: Node3D
var _cd: float = 0.0
var _bounce_tween: Tween


func _ready() -> void:
	collision_layer = 4
	collision_mask = 2
	_build_visual()
	if not Engine.is_editor_hint():
		body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if _cd > 0.0:
		_cd = maxf(_cd - delta, 0.0)


func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group(&"player") or not (body is CharacterBody3D):
		return
	trigger_bounce(body as CharacterBody3D)


func trigger_bounce(player: CharacterBody3D) -> void:
	player.velocity.y = bounce_velocity
	var am = get_node_or_null(^"/root/AudioManager")
	if am and am.has_method(&"play_boing"):
		am.play_boing()
	CozyVFX.spawn_dust(get_parent(), global_position, 5)
	CozyVFX.spawn_sparkle(get_parent(), global_position, Color("ffdb58"), 5)

	if _cd <= 0.0:
		_cd = xp_cooldown
		var gm = get_node_or_null(^"/root/GameManager")
		if gm and xp_bonus > 0:
			gm.add_xp(xp_bonus)
			CozyVFX.spawn_popup(get_parent(), global_position, "Boing! +%d XP" % xp_bonus, Color("ffe875"))

	if _top_pad:
		if _bounce_tween and _bounce_tween.is_running():
			_bounce_tween.kill()
		_top_pad.scale = Vector3(1.25, 0.65, 1.25)
		_bounce_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
		_bounce_tween.tween_property(_top_pad, ^"scale", Vector3.ONE, 0.45)


func _build_visual() -> void:
	for c in get_children():
		if c.name == "ToyVisual":
			c.queue_free()

	var root := Node3D.new()
	root.name = "ToyVisual"
	add_child(root)

	var m_spring := _mat(Color("5c626b"), 0.42)
	var m_pad := _mat(Color("ff7a45"), 0.48)
	var m_ring := _mat(Color("ffd23f"), 0.48)

	# Coiled spring base
	var cyl := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.22
	cm.bottom_radius = 0.28
	cm.height = 0.34
	cyl.mesh = cm
	cyl.material_override = m_spring
	cyl.position = Vector3(0.0, 0.17, 0.0)
	root.add_child(cyl)

	_top_pad = Node3D.new()
	_top_pad.position = Vector3(0.0, 0.36, 0.0)
	root.add_child(_top_pad)

	var pad := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.68
	pm.bottom_radius = 0.72
	pm.height = 0.14
	pad.mesh = pm
	pad.material_override = m_pad
	_top_pad.add_child(pad)

	var star_ring := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.40
	rm.bottom_radius = 0.40
	rm.height = 0.16
	star_ring.mesh = rm
	star_ring.material_override = m_ring
	_top_pad.add_child(star_ring)


func _mat(col: Color, rough: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = VINYL_SHADER
	m.set_shader_parameter(&"albedo_color", col)
	m.set_shader_parameter(&"use_vertex_color", false)
	m.set_shader_parameter(&"roughness", rough)
	m.set_shader_parameter(&"rim_strength", 0.25)
	return m

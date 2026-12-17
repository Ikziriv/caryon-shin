@tool
extends Node3D
## Stylized vinyl-toy character rig for Kenta (original IP) carrying a mini
## Robo-Beetle action figure. Uses vinyl_toy.gdshader for a soft matte finish
## and procedural idle/run/jump motion until replaced by a rigged .glb model.

const VINYL_SHADER := preload("res://shaders/vinyl_toy.gdshader")
const SHADOW_SHADER := preload("res://shaders/contact_shadow.gdshader")
## Drop a Blender-exported rigged hero mesh here to automatically replace the
## procedural stand-in while keeping the radial contact shadow intact.
const HERO_GLB_PATH := "res://assets/models/kenta.glb"

var _body_pivot: Node3D
var _head_pivot: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _contact_shadow: MeshInstance3D

var _run_phase: float = 0.0
var _idle_phase: float = 0.0


func _ready() -> void:
	_build_character()


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _body_pivot == null:
		return
	var player := get_parent() as CharacterBody3D
	if player == null:
		return

	var horiz_speed := Vector2(player.velocity.x, player.velocity.z).length()
	var on_floor := player.is_on_floor()

	if _contact_shadow:
		var target_s := 1.0 if on_floor else 0.55
		_contact_shadow.scale = _contact_shadow.scale.lerp(Vector3(target_s, 1.0, target_s), 10.0 * delta)

	if not on_floor:
		# Playful mid-air pose
		_body_pivot.position.y = lerpf(_body_pivot.position.y, 0.05, 10.0 * delta)
		_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, 0.14, 10.0 * delta)
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.55, 10.0 * delta)
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, -0.45, 10.0 * delta)
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -0.7, 10.0 * delta)
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, 0.25, 10.0 * delta)
	elif horiz_speed > 0.25:
		# Energetic cartoon run cycle
		_run_phase += delta * clampf(horiz_speed * 2.1, 6.0, 15.0)
		var swing := sin(_run_phase)
		var bounce := absf(cos(_run_phase))
		_body_pivot.position.y = bounce * 0.065
		_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, 0.12, 10.0 * delta)
		_body_pivot.rotation.z = swing * 0.05
		_head_pivot.rotation.z = -swing * 0.04
		_leg_l.rotation.x = swing * 0.85
		_leg_r.rotation.x = -swing * 0.85
		_arm_l.rotation.x = -swing * 0.75
		# Right arm holds Robo-Beetle tucked close, swings gently
		_arm_r.rotation.x = 0.28 + swing * 0.18
	else:
		# Gentle breathing idle
		_idle_phase += delta * 2.4
		var breath := sin(_idle_phase)
		_body_pivot.position.y = lerpf(_body_pivot.position.y, breath * 0.015, 8.0 * delta)
		_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, 0.0, 8.0 * delta)
		_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, 0.0, 8.0 * delta)
		_head_pivot.rotation.z = lerpf(_head_pivot.rotation.z, breath * 0.02, 6.0 * delta)
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, 10.0 * delta)
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, 10.0 * delta)
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, 0.05, 10.0 * delta)
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, 0.25, 10.0 * delta)


func _build_character() -> void:
	for c in get_children():
		c.queue_free()

	# Soft radial contact shadow glued just above the ground
	_contact_shadow = MeshInstance3D.new()
	var shadow_quad := PlaneMesh.new()
	shadow_quad.size = Vector2(0.95, 0.95)
	_contact_shadow.mesh = shadow_quad
	var smat := ShaderMaterial.new()
	smat.shader = SHADOW_SHADER
	_contact_shadow.material_override = smat
	_contact_shadow.position = Vector3(0.0, 0.015, 0.0)
	_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_contact_shadow)

	if ResourceLoader.exists(HERO_GLB_PATH):
		var hero_scene := load(HERO_GLB_PATH) as PackedScene
		if hero_scene:
			var hero := hero_scene.instantiate()
			hero.name = "HeroModel"
			add_child(hero)
			return

	var m_skin := _mat(Color("ffd0b2"), 0.56, 0.26)
	var m_blush := _mat(Color("f5958a"), 0.65, 0.12)
	var m_hair := _mat(Color("222026"), 0.52, 0.28)
	var m_shirt := _mat(Color("e63932"), 0.60, 0.26)
	var m_shorts := _mat(Color("f5cc38"), 0.62, 0.24)
	var m_shoe := _mat(Color("f2c636"), 0.55, 0.22)
	var m_white := _mat(Color("f7f5f0"), 0.55, 0.20)
	var m_mouth := _mat(Color("9c3b35"), 0.60, 0.10)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	add_child(_body_pivot)

	# --- Torso (Red shirt + Yellow shorts) ---
	_add_capsule(_body_pivot, Vector3(0.0, 0.60, 0.0), 0.19, 0.44, m_shirt)
	_add_cyl(_body_pivot, Vector3(0.0, 0.40, 0.0), 0.195, 0.21, 0.18, m_shorts)

	# --- Head (Oversized stylized vinyl-toy proportions, facing +Z) ---
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 0.94, 0.02)
	_body_pivot.add_child(_head_pivot)

	# Main head + soft chubby lower-cheek bulge
	_add_sphere(_head_pivot, Vector3(0.0, 0.06, 0.0), Vector3(0.27, 0.25, 0.26), m_skin)
	_add_sphere(_head_pivot, Vector3(0.0, -0.02, 0.04), Vector3(0.285, 0.17, 0.25), m_skin)

	# Hair cap (rounded crop)
	_add_sphere(_head_pivot, Vector3(0.0, 0.13, -0.03), Vector3(0.265, 0.21, 0.25), m_hair)
	# Cute ears
	_add_sphere(_head_pivot, Vector3(-0.26, 0.02, -0.01), Vector3(0.065, 0.075, 0.055), m_skin)
	_add_sphere(_head_pivot, Vector3(0.26, 0.02, -0.01), Vector3(0.065, 0.075, 0.055), m_skin)

	# Thick playful eyebrows + eyes + rosy cheeks + cheerful "o" mouth
	_add_box(_head_pivot, Vector3(-0.085, 0.13, 0.235), Vector3(0.11, 0.036, 0.03), m_hair, Vector3(0, -10, 12))
	_add_box(_head_pivot, Vector3(0.085, 0.13, 0.235), Vector3(0.11, 0.036, 0.03), m_hair, Vector3(0, 10, -12))
	_add_sphere(_head_pivot, Vector3(-0.085, 0.055, 0.242), Vector3(0.038, 0.042, 0.022), m_hair)
	_add_sphere(_head_pivot, Vector3(0.085, 0.055, 0.242), Vector3(0.038, 0.042, 0.022), m_hair)
	_add_sphere(_head_pivot, Vector3(-0.075, 0.068, 0.258), Vector3(0.012, 0.012, 0.01), m_white)
	_add_sphere(_head_pivot, Vector3(0.095, 0.068, 0.258), Vector3(0.012, 0.012, 0.01), m_white)
	_add_sphere(_head_pivot, Vector3(-0.155, -0.015, 0.228), Vector3(0.052, 0.03, 0.018), m_blush)
	_add_sphere(_head_pivot, Vector3(0.155, -0.015, 0.228), Vector3(0.052, 0.03, 0.018), m_blush)
	_add_sphere(_head_pivot, Vector3(0.0, -0.065, 0.255), Vector3(0.028, 0.034, 0.022), m_mouth)

	# --- Arms ---
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.22, 0.72, 0.0)
	_body_pivot.add_child(_arm_l)
	_add_capsule(_arm_l, Vector3(-0.04, -0.11, 0.02), 0.058, 0.24, m_shirt, Vector3(0, 0, -16))
	_add_sphere(_arm_l, Vector3(-0.07, -0.24, 0.03), Vector3(0.06, 0.06, 0.06), m_skin)

	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.22, 0.72, 0.0)
	_body_pivot.add_child(_arm_r)
	_add_capsule(_arm_r, Vector3(0.04, -0.11, 0.03), 0.058, 0.24, m_shirt, Vector3(0, 0, 16))
	_add_sphere(_arm_r, Vector3(0.07, -0.24, 0.05), Vector3(0.06, 0.06, 0.06), m_skin)

	# Mini Robo-Beetle toy figure tucked under Kenta's right arm (original IP!)
	_build_robo_beetle_toy(_arm_r)

	# --- Legs + Yellow Sneakers with White Soles ---
	_leg_l = _build_leg(Vector3(-0.10, 0.34, 0.0), m_shorts, m_skin, m_shoe, m_white)
	_leg_r = _build_leg(Vector3(0.10, 0.34, 0.0), m_shorts, m_skin, m_shoe, m_white)
	_body_pivot.add_child(_leg_l)
	_body_pivot.add_child(_leg_r)


func _build_leg(hip_pos: Vector3, m_shorts: Material, m_skin: Material,
		m_shoe: Material, m_white: Material) -> Node3D:
	var leg := Node3D.new()
	leg.position = hip_pos
	_add_cyl(leg, Vector3(0.0, -0.05, 0.0), 0.085, 0.08, 0.12, m_shorts)
	_add_capsule(leg, Vector3(0.0, -0.18, 0.0), 0.052, 0.20, m_skin)
	_add_sphere(leg, Vector3(0.0, -0.29, 0.035), Vector3(0.068, 0.055, 0.11), m_shoe)
	_add_box(leg, Vector3(0.0, -0.325, 0.035), Vector3(0.12, 0.032, 0.20), m_white)
	return leg


func _build_robo_beetle_toy(parent: Node3D) -> void:
	var toy := Node3D.new()
	toy.name = "RoboBeetleToy"
	toy.position = Vector3(0.10, -0.20, 0.10)
	toy.rotation_degrees = Vector3(22.0, -18.0, 28.0)
	parent.add_child(toy)

	var m_blue := _mat(Color("2e77c9"), 0.45, 0.25)
	var m_teal := _mat(Color("34a88f"), 0.48, 0.25)
	var m_red := _mat(Color("e0463c"), 0.48, 0.25)
	var m_gold := _mat(Color("f5cb3d"), 0.40, 0.25)

	_add_capsule(toy, Vector3(0.0, 0.0, 0.0), 0.055, 0.14, m_teal)
	_add_sphere(toy, Vector3(0.0, 0.11, 0.0), Vector3(0.065, 0.065, 0.065), m_blue)
	# Beetle horn crest
	_add_box(toy, Vector3(0.0, 0.17, 0.03), Vector3(0.025, 0.07, 0.025), m_gold, Vector3(25, 0, 0))
	_add_sphere(toy, Vector3(0.0, 0.11, 0.055), Vector3(0.05, 0.022, 0.02), m_gold)
	# Boots/gloves
	_add_capsule(toy, Vector3(-0.035, -0.10, 0.0), 0.024, 0.10, m_red)
	_add_capsule(toy, Vector3(0.035, -0.10, 0.0), 0.024, 0.10, m_red)


func _mat(col: Color, rough: float, rim: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = VINYL_SHADER
	m.set_shader_parameter(&"albedo_color", col)
	m.set_shader_parameter(&"use_vertex_color", false)
	m.set_shader_parameter(&"roughness", rough)
	m.set_shader_parameter(&"specular", 0.36)
	m.set_shader_parameter(&"shadow_lift", 0.06)
	m.set_shader_parameter(&"subsurface_strength", 0.22)
	m.set_shader_parameter(&"light_wrap", 0.28)
	m.set_shader_parameter(&"rim_strength", rim)
	m.set_shader_parameter(&"rim_power", 2.8)
	m.set_shader_parameter(&"ao_bottom", -0.2)
	m.set_shader_parameter(&"ao_top", 0.6)
	m.set_shader_parameter(&"ao_strength", 0.14)
	return m


func _add_sphere(parent: Node3D, pos: Vector3, radii: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 16
	sp.rings = 10
	mi.mesh = sp
	mi.scale = radii
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)


func _add_capsule(parent: Node3D, pos: Vector3, r: float, h: float,
		mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = r
	cap.height = h
	cap.radial_segments = 12
	cap.rings = 6
	mi.mesh = cap
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)


func _add_cyl(parent: Node3D, pos: Vector3, r_top: float, r_bot: float, h: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = 14
	mi.mesh = c
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)


func _add_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material,
		rot_deg: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	mi.mesh = b
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)

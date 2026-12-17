extends Node3D
## Bouncy vinyl fetch ball for playing Fetch with Mochi!
## Uses lightweight deterministic gravity + ground bounce (WebGL 2.0 safe,
## zero RigidBody tunneling) and attaches cleanly to Mochi's snout when caught.

const VINYL_SHADER := preload("res://shaders/vinyl_toy.gdshader")
const SHADOW_SHADER := preload("res://shaders/contact_shadow.gdshader")

enum BallState { THROWN, CARRIED, DONE }

var state: BallState = BallState.THROWN
var velocity: Vector3 = Vector3.ZERO
var _mesh: MeshInstance3D
var _shadow: MeshInstance3D
var _carrier: Node3D
var _bounces: int = 0
var _age: float = 0.0


func _ready() -> void:
	_build_visual()


func launch(start_pos: Vector3, dir: Vector3, speed: float = 10.5, loft: float = 5.4) -> void:
	global_position = start_pos
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.001:
		flat = Vector3.FORWARD
	flat = flat.normalized()
	velocity = flat * speed + Vector3(0.0, loft, 0.0)
	state = BallState.THROWN
	_bounces = 0
	_age = 0.0


func attach_to_dog(dog: Node3D) -> void:
	_carrier = dog
	state = BallState.CARRIED
	velocity = Vector3.ZERO


func complete_return() -> void:
	state = BallState.DONE
	queue_free()


func _physics_process(delta: float) -> void:
	_age += delta
	if _age > 20.0:
		queue_free()
		return

	if state == BallState.CARRIED:
		if is_instance_valid(_carrier):
			var fwd := _carrier.global_basis.z.normalized()
			global_position = _carrier.global_position + fwd * 0.42 + Vector3(0.0, 0.48, 0.0)
			if _shadow:
				_shadow.visible = false
		else:
			queue_free()
		return

	if state != BallState.THROWN:
		return

	velocity.y -= 18.0 * delta
	global_position += velocity * delta

	if _mesh:
		_mesh.rotation.x += velocity.length() * delta * 1.4

	# Ground bounce (y = 0.16 = ball radius)
	if global_position.y <= 0.16:
		global_position.y = 0.16
		if absf(velocity.y) > 1.2:
			velocity.y = -velocity.y * 0.60
			velocity.x *= 0.80
			velocity.z *= 0.80
			_bounces += 1
			if _bounces == 1:
				CozyVFX.spawn_dust(get_parent(), Vector3(global_position.x, 0.0, global_position.z), 4)
				var am = get_node_or_null(^"/root/AudioManager")
				if am:
					am.play_ui_click()
		else:
			velocity.y = 0.0
			velocity.x = move_toward(velocity.x, 0.0, 6.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 6.0 * delta)

	# Keep ball inside neighborhood bounds
	global_position.x = clampf(global_position.x, -26.0, 26.0)
	global_position.z = clampf(global_position.z, -32.0, 14.0)

	if _shadow:
		_shadow.visible = true
		_shadow.global_position = Vector3(global_position.x, 0.018, global_position.z)
		var h_scale := clampf(1.0 - (global_position.y - 0.16) * 0.18, 0.35, 1.0)
		_shadow.scale = Vector3(h_scale, 1.0, h_scale)


func _build_visual() -> void:
	_mesh = MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.16
	sp.height = 0.32
	sp.radial_segments = 14
	sp.rings = 8
	_mesh.mesh = sp
	var m := ShaderMaterial.new()
	m.shader = VINYL_SHADER
	m.set_shader_parameter(&"albedo_color", Color("ff5c5c"))
	m.set_shader_parameter(&"use_vertex_color", false)
	m.set_shader_parameter(&"roughness", 0.42)
	m.set_shader_parameter(&"rim_strength", 0.35)
	_mesh.material_override = m
	add_child(_mesh)

	# Bright yellow equatorial stripe so the spin is readable
	var stripe := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.164
	cyl.bottom_radius = 0.164
	cyl.height = 0.06
	cyl.radial_segments = 14
	stripe.mesh = cyl
	var ms := ShaderMaterial.new()
	ms.shader = VINYL_SHADER
	ms.set_shader_parameter(&"albedo_color", Color("ffd84a"))
	ms.set_shader_parameter(&"use_vertex_color", false)
	ms.set_shader_parameter(&"roughness", 0.42)
	stripe.material_override = ms
	_mesh.add_child(stripe)

	_shadow = MeshInstance3D.new()
	var sq := PlaneMesh.new()
	sq.size = Vector2(0.45, 0.45)
	_shadow.mesh = sq
	var smat := ShaderMaterial.new()
	smat.shader = SHADOW_SHADER
	_shadow.material_override = smat
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)

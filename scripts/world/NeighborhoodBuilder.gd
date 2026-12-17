@tool
extends Node3D
## Builds a cozy, sunlit Japanese suburban neighborhood (houses, block walls,
## iron fences, utility poles + power lines, boxwood hedges, puffy shade trees,
## playground swings & slide, benches, and MultiMesh grass/flowers/pebbles).
##
## Runs deterministically in both the editor (@tool) and runtime, keeping draw
## calls low for 60 FPS WebGL 2.0 (gl_compatibility) performance.

const VINYL_SHADER := preload("res://shaders/vinyl_toy.gdshader")
const FOLIAGE_SHADER := preload("res://shaders/stylized_foliage.gdshader")

var _mat_cache: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_mat_cache.clear()
	_rng.seed = 20261216

	_build_houses()
	_build_walls_and_fences()
	_build_utility_poles()
	_build_park_hedges()
	_build_park_playground()
	_build_bakery_zone()
	_build_trees()
	_build_ground_dressing_multimesh()


# ==========================================================================
# Material helpers (shared per color so Godot batches draw calls)
# ==========================================================================

func _vinyl(key: String, color: Color, roughness: float = 0.64, ao_top: float = 1.2) -> ShaderMaterial:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = VINYL_SHADER
	m.set_shader_parameter(&"albedo_color", color)
	m.set_shader_parameter(&"use_vertex_color", false)
	m.set_shader_parameter(&"roughness", roughness)
	m.set_shader_parameter(&"specular", 0.30)
	m.set_shader_parameter(&"shadow_lift", 0.08)
	m.set_shader_parameter(&"rim_strength", 0.18)
	m.set_shader_parameter(&"rim_power", 3.2)
	m.set_shader_parameter(&"ao_bottom", 0.0)
	m.set_shader_parameter(&"ao_top", ao_top)
	m.set_shader_parameter(&"ao_strength", 0.18)
	_mat_cache[key] = m
	return m


func _foliage(key: String, top_col: Color, bot_col: Color, grad_h: float = 1.6) -> ShaderMaterial:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = FOLIAGE_SHADER
	m.set_shader_parameter(&"top_color", top_col)
	m.set_shader_parameter(&"bottom_color", bot_col)
	m.set_shader_parameter(&"gradient_height", grad_h)
	_mat_cache[key] = m
	return m


func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material,
		rot_deg: Vector3 = Vector3.ZERO, with_collider: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	if with_collider:
		var body := StaticBody3D.new()
		body.position = pos
		body.rotation_degrees = rot_deg
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		parent.add_child(body)
	return mi


func _add_cyl(parent: Node3D, pos: Vector3, r_top: float, r_bot: float, h: float,
		mat: Material, rot_deg: Vector3 = Vector3.ZERO, radial_seg: int = 12,
		with_collider: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = r_top
	mesh.bottom_radius = r_bot
	mesh.height = h
	mesh.radial_segments = radial_seg
	mi.mesh = mesh
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	if with_collider:
		var body := StaticBody3D.new()
		body.position = pos
		body.rotation_degrees = rot_deg
		var col := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = maxf(r_top, r_bot)
		shape.height = h
		col.shape = shape
		body.add_child(col)
		parent.add_child(body)
	return mi


# ==========================================================================
# Japanese Suburban Houses
# ==========================================================================

func _build_houses() -> void:
	var root := Node3D.new()
	root.name = "Houses"
	add_child(root)

	# Left foreground (Kenta's house), mid-left, background center-left, center-right, far-right
	_spawn_house(root, Vector3(-12.5, 0.0, 2.0), 90.0, Color("f6ead4"), Color("d96b52"), 1.05)
	_spawn_house(root, Vector3(-13.0, 0.0, -13.0), 90.0, Color("f3e5cf"), Color("d45d4a"), 0.95)
	_spawn_house(root, Vector3(-3.0, 0.0, -35.0), 0.0, Color("e8edf2"), Color("5a7d9a"), 1.0)
	_spawn_house(root, Vector3(11.0, 0.0, -34.5), 0.0, Color("f7ecd2"), Color("d98245"), 1.02)
	_spawn_house(root, Vector3(25.0, 0.0, -35.5), 0.0, Color("ebe8e1"), Color("6e8874"), 0.95)
	_spawn_house(root, Vector3(-18.0, 0.0, -35.0), 0.0, Color("f4e8d6"), Color("c9624b"), 0.92)


func _spawn_house(parent: Node3D, pos: Vector3, yaw_deg: float,
		wall_col: Color, roof_col: Color, s: float) -> void:
	var h := Node3D.new()
	h.position = pos
	h.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	h.scale = Vector3.ONE * s
	parent.add_child(h)

	var mat_wall := _vinyl("wall_%s" % wall_col.to_html(), wall_col, 0.78, 2.5)
	var mat_roof := _vinyl("roof_%s" % roof_col.to_html(), roof_col, 0.58, 1.0)
	var mat_trim := _vinyl("trim", Color("e4dbc9"), 0.72, 1.0)
	var mat_glass := _vinyl("glass", Color("6f95ad"), 0.25, 0.5)
	var mat_frame := _vinyl("frame", Color("4a4e54"), 0.55, 0.5)
	var mat_wood := _vinyl("door_wood", Color("8a5738"), 0.68, 1.0)
	var mat_base := _vinyl("foundation", Color("b5b2a8"), 0.85, 0.8)

	# Concrete foundation + main 2-story body
	_add_box(h, Vector3(0.0, 0.25, 0.0), Vector3(8.4, 0.5, 6.8), mat_base, Vector3.ZERO, true)
	_add_box(h, Vector3(0.0, 3.25, 0.0), Vector3(8.0, 5.5, 6.4), mat_wall, Vector3.ZERO, true)
	# Mid-story fascia band
	_add_box(h, Vector3(0.0, 3.05, 0.0), Vector3(8.25, 0.22, 6.65), mat_trim)

	# Pitched gable roof (two angled slabs + ridge cap)
	_add_box(h, Vector3(0.0, 6.75, 1.85), Vector3(8.8, 0.28, 4.3), mat_roof, Vector3(26.0, 0.0, 0.0))
	_add_box(h, Vector3(0.0, 6.75, -1.85), Vector3(8.8, 0.28, 4.3), mat_roof, Vector3(-26.0, 0.0, 0.0))
	_add_box(h, Vector3(0.0, 7.62, 0.0), Vector3(8.85, 0.26, 0.36), mat_roof)
	# Gable infill triangles approximated with stepped boxes
	_add_box(h, Vector3(0.0, 6.45, 0.0), Vector3(7.9, 1.0, 4.6), mat_wall)
	_add_box(h, Vector3(0.0, 7.05, 0.0), Vector3(7.9, 0.8, 2.2), mat_wall)

	# First-floor eave overhang above entrance
	_add_box(h, Vector3(0.0, 3.1, 3.65), Vector3(8.4, 0.2, 1.25), mat_roof, Vector3(14.0, 0.0, 0.0))

	# Front door (wooden) + awning
	_add_box(h, Vector3(2.1, 1.55, 3.22), Vector3(1.15, 2.2, 0.14), mat_wood)
	_add_box(h, Vector3(2.1, 1.55, 3.19), Vector3(1.3, 2.32, 0.08), mat_frame)
	# Rain gutter along roof eave + vertical downspout
	_add_cyl(h, Vector3(0.0, 3.0, 4.25), 0.055, 0.055, 8.45, mat_trim, Vector3(0.0, 0.0, 90.0), 8)
	_add_cyl(h, Vector3(4.05, 1.5, 3.35), 0.045, 0.045, 3.0, mat_trim, Vector3.ZERO, 8)
	# Striped cozy porch awning over the left ground-floor window
	var mat_awning := _vinyl("awning_coral", Color("e37c59"), 0.72, 0.6)
	_add_box(h, Vector3(-1.5, 2.75, 3.62), Vector3(2.9, 0.12, 0.9), mat_awning, Vector3(18.0, 0.0, 0.0))

	# Sliding glass windows (1F large + 2F pair)
	_add_window(h, Vector3(-1.5, 1.6, 3.23), Vector2(2.6, 1.8), mat_frame, mat_glass)
	_add_window(h, Vector3(-1.8, 4.5, 3.23), Vector2(2.0, 1.4), mat_frame, mat_glass)
	_add_window(h, Vector3(1.8, 4.5, 3.23), Vector2(1.8, 1.4), mat_frame, mat_glass)

	# Small 2F balcony railing
	_add_box(h, Vector3(-1.8, 3.7, 3.55), Vector3(2.5, 0.12, 0.6), mat_trim)
	_add_box(h, Vector3(-1.8, 4.25, 3.82), Vector3(2.5, 0.08, 0.08), mat_frame)


func _add_window(parent: Node3D, pos: Vector3, sz: Vector2, mat_frame: Material, mat_glass: Material) -> void:
	_add_box(parent, pos, Vector3(sz.x, sz.y, 0.08), mat_frame)
	_add_box(parent, pos + Vector3(0.0, 0.0, 0.03), Vector3(sz.x - 0.16, sz.y - 0.16, 0.06), mat_glass)
	_add_box(parent, pos + Vector3(0.0, 0.0, 0.05), Vector3(0.07, sz.y - 0.12, 0.06), mat_frame)


# ==========================================================================
# Concrete Block Garden Walls, Iron Fences & Wooden Gates
# ==========================================================================

func _build_walls_and_fences() -> void:
	var root := Node3D.new()
	root.name = "WallsAndFences"
	add_child(root)

	var mat_block := _vinyl("concrete_block", Color("d2cdc2"), 0.86, 1.0)
	var mat_cap := _vinyl("concrete_cap", Color("dedad0"), 0.82, 0.4)
	var mat_iron := _vinyl("iron_fence", Color("5c5147"), 0.55, 0.5)
	var mat_gate := _vinyl("wood_gate", Color("8f6243"), 0.70, 0.8)

	# Left sidewalk concrete garden wall running along X = -6.0
	for z_seg in [10.0, 6.0, 2.0, -5.0, -9.0, -13.0, -17.0]:
		_add_box(root, Vector3(-6.0, 0.45, z_seg), Vector3(0.32, 0.9, 3.7), mat_block, Vector3.ZERO, true)
		_add_box(root, Vector3(-6.0, 0.94, z_seg), Vector3(0.38, 0.08, 3.75), mat_cap)
		# Iron picket top
		_add_box(root, Vector3(-6.0, 1.48, z_seg), Vector3(0.06, 0.06, 3.6), mat_iron)
		_add_box(root, Vector3(-6.0, 1.05, z_seg), Vector3(0.06, 0.06, 3.6), mat_iron)
		for p in range(-4, 5):
			_add_box(root, Vector3(-6.0, 1.27, z_seg + p * 0.4), Vector3(0.05, 0.46, 0.05), mat_iron)

	# Concrete pillars + wooden driveway gate near Z = -1.5
	for pz in [12.0, 4.0, 0.0, -3.0, -11.0, -19.0]:
		_add_box(root, Vector3(-6.0, 0.75, pz), Vector3(0.46, 1.5, 0.46), mat_block, Vector3.ZERO, true)
		_add_box(root, Vector3(-6.0, 1.55, pz), Vector3(0.54, 0.1, 0.54), mat_cap)

	# Double slatted wooden gate between Z = 0.0 and Z = -3.0
	for side_z in [-0.75, -2.25]:
		_add_box(root, Vector3(-6.0, 1.25, side_z), Vector3(0.11, 0.09, 1.28), mat_gate)
		_add_box(root, Vector3(-6.0, 0.25, side_z), Vector3(0.11, 0.09, 1.28), mat_gate)
		for slat in range(-3, 4):
			_add_box(root, Vector3(-6.0, 0.75, side_z + slat * 0.17), Vector3(0.07, 1.18, 0.10), mat_gate)
	# Gate collider
	var gate_body := StaticBody3D.new()
	gate_body.position = Vector3(-6.0, 0.72, -1.5)
	var gate_col := CollisionShape3D.new()
	var gate_shape := BoxShape3D.new()
	gate_shape.size = Vector3(0.2, 1.35, 2.6)
	gate_col.shape = gate_shape
	gate_body.add_child(gate_col)
	root.add_child(gate_body)


# ==========================================================================
# Japanese Concrete Utility Poles & Catenary Power Lines
# ==========================================================================

func _build_utility_poles() -> void:
	var root := Node3D.new()
	root.name = "UtilityPoles"
	add_child(root)

	var mat_pole := _vinyl("pole_concrete", Color("aba8a1"), 0.84, 2.0)
	var mat_metal := _vinyl("pole_metal", Color("5a5e63"), 0.50, 0.5)
	var mat_lamp := _vinyl("lamp_glow", Color("fff6d6"), 0.2, 0.2)
	var mat_wire := _vinyl("power_wire", Color("2d3136"), 0.6, 0.2)

	var pole_positions := [
		Vector3(-5.5, 0.0, -10.0),
		Vector3(-5.5, 0.0, -29.0),
		Vector3(16.0, 0.0, -29.0),
	]
	for p in pole_positions:
		_add_cyl(root, p + Vector3(0.0, 5.2, 0.0), 0.11, 0.19, 10.4, mat_pole, Vector3.ZERO, 10, true)
		# Cross-arms
		_add_box(root, p + Vector3(0.0, 9.6, 0.0), Vector3(1.9, 0.1, 0.1), mat_metal)
		_add_box(root, p + Vector3(0.0, 8.8, 0.0), Vector3(1.5, 0.09, 0.09), mat_metal)
		# Streetlight arm + bulb
		_add_box(root, p + Vector3(0.65, 6.9, 0.0), Vector3(1.2, 0.07, 0.07), mat_metal, Vector3(0.0, 0.0, 12.0))
		_add_box(root, p + Vector3(1.22, 6.98, 0.0), Vector3(0.32, 0.12, 0.18), mat_lamp)

	# Power lines between poles (segmented catenary sag)
	_add_wire(root, pole_positions[0] + Vector3(-0.7, 9.6, 0.0), pole_positions[1] + Vector3(-0.7, 9.6, 0.0), mat_wire)
	_add_wire(root, pole_positions[0] + Vector3(0.7, 9.6, 0.0), pole_positions[1] + Vector3(0.7, 9.6, 0.0), mat_wire)
	_add_wire(root, pole_positions[1] + Vector3(0.0, 9.6, 0.0), pole_positions[2] + Vector3(0.0, 9.6, 0.0), mat_wire)
	_add_wire(root, pole_positions[1] + Vector3(0.0, 8.8, 0.0), pole_positions[2] + Vector3(0.0, 8.8, 0.0), mat_wire)


func _add_wire(parent: Node3D, a: Vector3, b: Vector3, mat: Material) -> void:
	var segs := 6
	var prev := a
	for i in range(1, segs + 1):
		var t := float(i) / float(segs)
		var sag := sin(t * PI) * 0.75
		var curr := a.lerp(b, t) - Vector3(0.0, sag, 0.0)
		var mid := (prev + curr) * 0.5
		var dist := prev.distance_to(curr)
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.035, 0.035, dist)
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = mid
		parent.add_child(mi)
		mi.look_at_from_position(mid, curr, Vector3.UP)
		prev = curr


# ==========================================================================
# Cozy Boxwood Hedges (bordering the park on the right)
# ==========================================================================

func _build_park_hedges() -> void:
	var root := Node3D.new()
	root.name = "ParkHedges"
	add_child(root)

	var mat_hedge := _foliage("hedge", Color("589231"), Color("234d1d"), 1.3)

	var hedge_defs := [
		[Vector3(5.6, 0.65, 3.0), Vector3(1.5, 1.3, 4.4)],
		[Vector3(5.6, 0.65, -4.5), Vector3(1.5, 1.3, 4.6)],
		[Vector3(5.6, 0.65, -13.5), Vector3(1.5, 1.3, 4.2)],
		[Vector3(10.5, 0.65, 5.8), Vector3(7.2, 1.3, 1.4)],
	]
	for d in hedge_defs:
		var pos: Vector3 = d[0]
		var sz: Vector3 = d[1]
		# Rounded hedge core + puffy bumps so it looks leafy instead of boxy
		_add_box(root, pos, sz * Vector3(0.92, 0.9, 0.95), mat_hedge, Vector3.ZERO, true)
		var bumps := int(maxf(sz.x, sz.z) * 1.4)
		for i in range(bumps):
			var mi := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = _rng.randf_range(0.55, 0.78)
			sp.height = sp.radius * 1.7
			sp.radial_segments = 10
			sp.rings = 6
			mi.mesh = sp
			mi.material_override = mat_hedge
			mi.position = pos + Vector3(
				_rng.randf_range(-sz.x * 0.35, sz.x * 0.35),
				_rng.randf_range(-0.15, 0.28),
				_rng.randf_range(-sz.z * 0.42, sz.z * 0.42)
			)
			root.add_child(mi)


# ==========================================================================
# Neighborhood Park Playground (Swings, Slide Tower, Benches, Yellow Rails)
# ==========================================================================

func _build_park_playground() -> void:
	var root := Node3D.new()
	root.name = "ParkPlayground"
	add_child(root)

	var mat_blue := _vinyl("play_blue", Color("4884c7"), 0.50, 1.5)
	var mat_orange := _vinyl("play_orange", Color("eb8838"), 0.50, 1.5)
	var mat_red := _vinyl("play_red", Color("de4c43"), 0.48, 1.5)
	var mat_yellow := _vinyl("play_yellow", Color("f2c94c"), 0.52, 1.2)
	var mat_wood := _vinyl("bench_wood", Color("96623d"), 0.72, 0.8)
	var mat_metal := _vinyl("bench_metal", Color("4b4f54"), 0.55, 0.6)

	# --- Swing Set (POI on minimap!) ---
	var swings := Node3D.new()
	swings.name = "ParkSwings"
	swings.position = Vector3(13.5, 0.0, -11.5)
	swings.add_to_group(&"minimap_poi")
	swings.set_meta(&"minimap_color", Color("ffd23f"))
	root.add_child(swings)

	# Top crossbar
	_add_cyl(swings, Vector3(0.0, 3.0, 0.0), 0.07, 0.07, 5.0, mat_orange, Vector3(0.0, 0.0, 90.0), 10)
	# A-frame legs (left & right)
	for sx in [-2.3, 2.3]:
		_add_cyl(swings, Vector3(sx, 1.5, 0.6), 0.06, 0.06, 3.25, mat_blue, Vector3(-20.0, 0.0, 0.0), 8, true)
		_add_cyl(swings, Vector3(sx, 1.5, -0.6), 0.06, 0.06, 3.25, mat_blue, Vector3(20.0, 0.0, 0.0), 8, true)
	# Two hanging swings
	for seat_x in [-1.0, 1.0]:
		_add_cyl(swings, Vector3(seat_x - 0.28, 1.85, 0.0), 0.018, 0.018, 2.2, mat_metal, Vector3.ZERO, 6)
		_add_cyl(swings, Vector3(seat_x + 0.28, 1.85, 0.0), 0.018, 0.018, 2.2, mat_metal, Vector3.ZERO, 6)
		_add_box(swings, Vector3(seat_x, 0.75, 0.0), Vector3(0.68, 0.08, 0.28), mat_red)

	# --- Slide & Playhouse Tower ---
	var slide := Node3D.new()
	slide.name = "ParkSlide"
	slide.position = Vector3(19.5, 0.0, -5.0)
	slide.rotation_degrees = Vector3(0.0, -35.0, 0.0)
	root.add_child(slide)

	# 4 corner posts + platform + pitched red canopy
	for px in [-0.7, 0.7]:
		for pz in [-0.7, 0.7]:
			_add_cyl(slide, Vector3(px, 1.8, pz), 0.07, 0.07, 3.6, mat_blue, Vector3.ZERO, 8, true)
	_add_box(slide, Vector3(0.0, 1.8, 0.0), Vector3(1.55, 0.16, 1.55), mat_yellow, Vector3.ZERO, true)
	_add_box(slide, Vector3(0.0, 3.7, 0.45), Vector3(1.8, 0.12, 1.15), mat_red, Vector3(28.0, 0.0, 0.0))
	_add_box(slide, Vector3(0.0, 3.7, -0.45), Vector3(1.8, 0.12, 1.15), mat_red, Vector3(-28.0, 0.0, 0.0))
	# Red slide chute
	_add_box(slide, Vector3(0.0, 1.0, 2.1), Vector3(0.85, 0.12, 3.1), mat_red, Vector3(32.0, 0.0, 0.0), true)
	_add_box(slide, Vector3(-0.42, 1.12, 2.1), Vector3(0.08, 0.22, 3.1), mat_red, Vector3(32.0, 0.0, 0.0))
	_add_box(slide, Vector3(0.42, 1.12, 2.1), Vector3(0.08, 0.22, 3.1), mat_red, Vector3(32.0, 0.0, 0.0))

	# --- Park Benches ---
	_spawn_bench(root, Vector3(9.5, 0.0, -2.5), -25.0, mat_wood, mat_metal)
	_spawn_bench(root, Vector3(10.0, 0.0, -14.5), 10.0, mat_wood, mat_metal)

	# --- Yellow Japanese Park Safety Railings ---
	for rx in [10.0, 16.0]:
		_add_cyl(root, Vector3(rx - 0.8, 0.45, -17.5), 0.04, 0.04, 0.9, mat_yellow, Vector3.ZERO, 8)
		_add_cyl(root, Vector3(rx + 0.8, 0.45, -17.5), 0.04, 0.04, 0.9, mat_yellow, Vector3.ZERO, 8)
		_add_cyl(root, Vector3(rx, 0.88, -17.5), 0.04, 0.04, 1.65, mat_yellow, Vector3(0.0, 0.0, 90.0), 8)


func _spawn_bench(parent: Node3D, pos: Vector3, yaw_deg: float, mat_wood: Material, mat_metal: Material) -> void:
	var b := Node3D.new()
	b.position = pos
	b.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	parent.add_child(b)
	_add_box(b, Vector3(0.0, 0.48, 0.0), Vector3(1.8, 0.09, 0.55), mat_wood, Vector3.ZERO, true)
	_add_box(b, Vector3(0.0, 0.85, -0.25), Vector3(1.8, 0.36, 0.08), mat_wood, Vector3(-12.0, 0.0, 0.0))
	for lx in [-0.72, 0.72]:
		_add_box(b, Vector3(lx, 0.24, 0.16), Vector3(0.08, 0.48, 0.08), mat_metal)
		_add_box(b, Vector3(lx, 0.42, -0.2), Vector3(0.08, 0.84, 0.08), mat_metal)


# ==========================================================================
# Sunlit Puffy Stylized Trees
# ==========================================================================

func _build_bakery_zone() -> void:
	var root := Node3D.new()
	root.name = "SunnyBakery"
	root.position = Vector3(3.5, 0.0, -30.0)
	add_child(root)

	var mat_cream := _vinyl("bakery_cream", Color("faf0dc"), 0.72, 1.5)
	var mat_wood := _vinyl("bakery_wood", Color("9c673f"), 0.70, 1.0)
	var mat_awning := _vinyl("bakery_awning", Color("eb7d44"), 0.65, 1.0)
	var mat_stripe := _vinyl("bakery_stripe", Color("fff7e6"), 0.65, 1.0)
	var mat_bread := _vinyl("melon_bread", Color("e6a94c"), 0.58, 0.4)
	var mat_board := _vinyl("chalkboard", Color("2c4238"), 0.80, 0.8)

	# Cozy bakery counter + back stall wall
	_add_box(root, Vector3(0.0, 0.55, 0.0), Vector3(4.2, 1.1, 1.2), mat_wood, Vector3.ZERO, true)
	_add_box(root, Vector3(0.0, 1.14, 0.05), Vector3(4.4, 0.12, 1.38), mat_cream)
	_add_box(root, Vector3(0.0, 1.65, -0.7), Vector3(4.4, 3.3, 0.25), mat_cream, Vector3.ZERO, true)
	# Corner posts + striped awning canopy
	_add_cyl(root, Vector3(-2.0, 1.6, 0.55), 0.07, 0.07, 3.2, mat_wood, Vector3.ZERO, 8)
	_add_cyl(root, Vector3(2.0, 1.6, 0.55), 0.07, 0.07, 3.2, mat_wood, Vector3.ZERO, 8)
	_add_box(root, Vector3(0.0, 3.15, 0.35), Vector3(4.6, 0.18, 2.2), mat_awning, Vector3(16.0, 0.0, 0.0))
	for sx in [-1.5, -0.5, 0.5, 1.5]:
		_add_box(root, Vector3(sx, 3.18, 0.35), Vector3(0.45, 0.20, 2.22), mat_stripe, Vector3(16.0, 0.0, 0.0))
	# Display trays of warm golden Melon Bread
	for bx in [-1.3, -0.5, 0.5, 1.3]:
		_add_cyl(root, Vector3(bx, 1.28, 0.15), 0.20, 0.24, 0.18, mat_bread, Vector3.ZERO, 10)
	# Side A-frame chalkboard menu
	_add_box(root, Vector3(-2.65, 0.65, 0.65), Vector3(0.65, 1.1, 0.12), mat_board, Vector3(-10.0, 22.0, 0.0))


func _build_trees() -> void:
	var root := Node3D.new()
	root.name = "Trees"
	add_child(root)

	var mat_bark := _vinyl("bark", Color("7a5337"), 0.85, 2.0)
	var mat_leaf_a := _foliage("tree_a", Color("6eb33b"), Color("285e20"), 2.4)
	var mat_leaf_b := _foliage("tree_b", Color("80bf45"), Color("326b25"), 2.4)

	var tree_spots := [
		[Vector3(10.5, 0.0, 3.2), 1.35, mat_leaf_a],     # Big foreground-right shade tree
		[Vector3(-8.5, 0.0, -5.5), 1.15, mat_leaf_b],    # Behind left fence
		[Vector3(-8.0, 0.0, -20.0), 1.05, mat_leaf_a],
		[Vector3(6.5, 0.0, -28.0), 1.2, mat_leaf_b],
		[Vector3(19.5, 0.0, -27.0), 1.1, mat_leaf_a],
		[Vector3(24.5, 0.0, -14.0), 1.3, mat_leaf_b],
		[Vector3(-18.5, 0.0, 4.0), 1.25, mat_leaf_a],
	]
	for t in tree_spots:
		_spawn_tree(root, t[0], t[1], mat_bark, t[2])


func _spawn_tree(parent: Node3D, pos: Vector3, s: float, mat_bark: Material, mat_leaf: Material) -> void:
	var tree := Node3D.new()
	tree.position = pos
	tree.scale = Vector3.ONE * s
	parent.add_child(tree)

	_add_cyl(tree, Vector3(0.0, 1.5, 0.0), 0.24, 0.38, 3.0, mat_bark, Vector3.ZERO, 10, true)

	# Clustered puffy spheres create a painterly silhouette without alpha-card overdraw
	var puffs := [
		[Vector3(0.0, 3.7, 0.0), 1.65],
		[Vector3(1.1, 3.3, 0.6), 1.25],
		[Vector3(-1.1, 3.4, 0.5), 1.2],
		[Vector3(0.3, 3.3, -1.1), 1.3],
		[Vector3(-0.7, 3.2, -0.8), 1.15],
		[Vector3(0.2, 4.6, -0.1), 1.15],
	]
	for pf in puffs:
		var mi := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = pf[1]
		sp.height = pf[1] * 1.85
		sp.radial_segments = 12
		sp.rings = 8
		mi.mesh = sp
		mi.material_override = mat_leaf
		mi.position = pf[0]
		tree.add_child(mi)


# ==========================================================================
# Batched Ground Dressing (MultiMeshInstance3D: Grass, Daisies, Pebbles)
# ==========================================================================

func _build_ground_dressing_multimesh() -> void:
	var root := Node3D.new()
	root.name = "GroundDressing"
	add_child(root)

	# --- 1. Splayed multi-blade grass clumps along path borders & hedges ---
	var grass_positions: Array[Vector3] = []
	for i in range(280):
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * _rng.randf_range(3.5, 6.4) + (-0.5 if side < 0.0 else 0.0)
		var z := _rng.randf_range(-19.5, 12.5)
		grass_positions.append(Vector3(x, 0.0, z))

	var grass_mesh := PrismMesh.new()
	grass_mesh.size = Vector3(0.11, 0.42, 0.04)
	var grass_mm := _create_multimesh(
		grass_mesh,
		_foliage("grass_tuft", Color("82cc42"), Color("336b20"), 0.45),
		grass_positions.size()
	)
	for i in range(grass_positions.size()):
		var p := grass_positions[i]
		var b := Basis.from_euler(Vector3(
			_rng.randf_range(-0.34, 0.34),
			_rng.randf_range(0.0, TAU),
			_rng.randf_range(-0.34, 0.34)
		))
		var sc := Vector3(_rng.randf_range(0.75, 1.35), _rng.randf_range(0.65, 1.45), _rng.randf_range(0.8, 1.2))
		grass_mm.multimesh.set_instance_transform(i, Transform3D(b.scaled(sc), p + Vector3(0.0, 0.16 * sc.y, 0.0)))
	root.add_child(grass_mm)

	# --- 2. Cozy white & peach daisies with golden pollen centers ---
	var flower_white: Array[Vector3] = []
	var flower_peach: Array[Vector3] = []
	var flower_centers: Array[Vector3] = []
	for i in range(52):
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * _rng.randf_range(3.9, 5.6) + (-0.4 if side < 0.0 else 0.0)
		var z := _rng.randf_range(-16.0, 11.5)
		var fp := Vector3(x, 0.17, z)
		flower_centers.append(fp + Vector3(0.0, 0.032, 0.0))
		if i % 3 == 0:
			flower_peach.append(fp)
		else:
			flower_white.append(fp)

	var petal_mesh := CylinderMesh.new()
	petal_mesh.top_radius = 0.145
	petal_mesh.bottom_radius = 0.055
	petal_mesh.height = 0.045
	petal_mesh.radial_segments = 6

	var center_mesh := SphereMesh.new()
	center_mesh.radius = 0.055
	center_mesh.height = 0.06
	center_mesh.radial_segments = 8
	center_mesh.rings = 4

	root.add_child(_populate_simple_mm(petal_mesh, _vinyl("flower_w", Color("fffdf6"), 0.45, 0.2), flower_white, 0.85, 1.25))
	root.add_child(_populate_simple_mm(petal_mesh, _vinyl("flower_p", Color("f7a163"), 0.45, 0.2), flower_peach, 0.85, 1.3))
	root.add_child(_populate_simple_mm(center_mesh, _vinyl("flower_c", Color("f7cb38"), 0.4, 0.2), flower_centers, 0.9, 1.15))

	# --- 3. Small dirt-lane pebbles ---
	var pebbles: Array[Vector3] = []
	for i in range(55):
		pebbles.append(Vector3(_rng.randf_range(-4.2, 3.6), 0.03, _rng.randf_range(-18.0, 11.0)))
	var pebble_mesh := SphereMesh.new()
	pebble_mesh.radius = 0.09
	pebble_mesh.height = 0.10
	pebble_mesh.radial_segments = 7
	pebble_mesh.rings = 4
	root.add_child(_populate_simple_mm(pebble_mesh, _vinyl("pebble", Color("aba293"), 0.85, 0.2), pebbles, 0.55, 1.35))


func _create_multimesh(mesh: Mesh, mat: Material, count: int) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	mmi.multimesh = mm
	mmi.material_override = mat
	return mmi


func _populate_simple_mm(mesh: Mesh, mat: Material, positions: Array[Vector3],
		min_s: float, max_s: float) -> MultiMeshInstance3D:
	var mmi := _create_multimesh(mesh, mat, positions.size())
	for i in range(positions.size()):
		var sc := _rng.randf_range(min_s, max_s)
		var b := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * sc)
		mmi.multimesh.set_instance_transform(i, Transform3D(b, positions[i]))
	return mmi

extends Node3D
## Lightweight, WebGL 2.0-safe 3D VFX bursts (dust puffs, golden sparkles,
## and affection hearts). Uses simple tweened low-poly SphereMeshes instead of
## GPUParticles3D to avoid first-frame shader compilation hitches in browsers.

class_name CozyVFX


static func spawn_dust(parent: Node, world_pos: Vector3, count: int = 5) -> void:
	_spawn_burst(parent, world_pos + Vector3(0.0, 0.08, 0.0), count,
		Color("e5cfa8"), 0.14, 0.9, 0.35, 0.35)


static func spawn_sparkle(parent: Node, world_pos: Vector3, color: Color = Color("ffd84a"), count: int = 7) -> void:
	_spawn_burst(parent, world_pos + Vector3(0.0, 0.45, 0.0), count,
		color, 0.11, 1.4, 1.2, 0.45)


static func spawn_hearts(parent: Node, world_pos: Vector3, count: int = 4) -> void:
	_spawn_burst(parent, world_pos + Vector3(0.0, 0.85, 0.0), count,
		Color("ff6b81"), 0.10, 0.7, 1.35, 0.65)


static func spawn_popup(parent: Node, world_pos: Vector3, text: String,
		color: Color = Color("fff3a6")) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var lbl := Label3D.new()
	lbl.text = text
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 38
	lbl.outline_size = 10
	lbl.modulate = color
	lbl.outline_modulate = Color("2e1d13")
	lbl.no_depth_test = true
	parent.add_child(lbl)
	lbl.global_position = world_pos + Vector3(0.0, 1.0, 0.0)

	var tw := lbl.create_tween().set_parallel(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(lbl, ^"position:y", lbl.position.y + 0.95, 0.85)
	tw.tween_property(lbl, ^"modulate:a", 0.0, 0.85)
	tw.tween_property(lbl, ^"outline_modulate:a", 0.0, 0.85)
	tw.chain().tween_callback(lbl.queue_free)


static func _spawn_burst(parent: Node, origin: Vector3, count: int, color: Color,
		radius: float, spread: float, rise: float, duration: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var host := Node3D.new()
	parent.add_child(host)
	host.global_position = origin

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4

	var tw := host.create_tween().set_parallel(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	for i in range(count):
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(mi)

		var angle := (TAU * float(i) / float(max(count, 1))) + randf_range(-0.3, 0.3)
		var target := Vector3(
			cos(angle) * spread * randf_range(0.55, 1.1),
			rise * randf_range(0.5, 1.15),
			sin(angle) * spread * randf_range(0.55, 1.1)
		)
		tw.tween_property(mi, ^"position", target, duration)
		tw.tween_property(mi, ^"scale", Vector3(0.01, 0.01, 0.01), duration)

	tw.chain().tween_callback(host.queue_free)

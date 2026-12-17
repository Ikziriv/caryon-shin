extends Node3D
## Gentle ambient summer butterflies fluttering over the park hedges and flowers.
## Ultra-lightweight (a handful of unshaded tiny quads, zero shadow casting)
## for 60 FPS WebGL 2.0 performance.

@export var butterfly_count: int = 7

var _flies: Array[Dictionary] = []
var _time: float = 0.0


func _ready() -> void:
	var centers := [
		Vector3(4.8, 1.5, 2.2),
		Vector3(5.2, 1.6, -4.5),
		Vector3(9.5, 1.5, -1.8),
		Vector3(12.5, 1.7, -9.5),
		Vector3(-4.6, 1.4, 1.0),
		Vector3(7.2, 1.6, -12.0),
		Vector3(17.5, 1.8, -6.5),
	]
	var colors := [
		Color("fff6b8"),
		Color("ffd275"),
		Color("a8e1ff"),
		Color("ffbfd2"),
	]

	var wing_mesh := PlaneMesh.new()
	wing_mesh.size = Vector2(0.16, 0.12)

	for i in range(mini(butterfly_count, centers.size())):
		var root := Node3D.new()
		root.position = centers[i]
		add_child(root)

		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = colors[i % colors.size()]

		var wing_l := MeshInstance3D.new()
		wing_l.mesh = wing_mesh
		wing_l.material_override = mat
		wing_l.position = Vector3(-0.08, 0.0, 0.0)
		wing_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(wing_l)

		var wing_r := MeshInstance3D.new()
		wing_r.mesh = wing_mesh
		wing_r.material_override = mat
		wing_r.position = Vector3(0.08, 0.0, 0.0)
		wing_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(wing_r)

		_flies.append({
			"root": root,
			"wl": wing_l,
			"wr": wing_r,
			"center": centers[i],
			"radius": 1.2 + float(i % 3) * 0.45,
			"speed": 0.65 + float(i % 4) * 0.14,
			"phase": float(i) * 1.37,
		})


func _process(delta: float) -> void:
	_time += delta
	for f in _flies:
		var root: Node3D = f["root"]
		var wl: MeshInstance3D = f["wl"]
		var wr: MeshInstance3D = f["wr"]
		var a: float = _time * f["speed"] + f["phase"]
		var r: float = f["radius"]
		var center: Vector3 = f["center"]
		var next_pos := center + Vector3(
			cos(a) * r,
			sin(a * 2.3) * 0.32,
			sin(a * 0.85) * r
		)
		var dir := next_pos - root.position
		if dir.length_squared() > 0.00001:
			root.rotation.y = atan2(dir.x, dir.z)
		root.position = next_pos

		var flap := sin(_time * 16.0 + f["phase"]) * 0.85
		wl.rotation.z = flap
		wr.rotation.z = -flap

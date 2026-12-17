extends Control
## Lightweight circular minimap (no SubViewport, no second camera).
##
## Maps the player's world (x, z) onto a static top-down texture by feeding
## `center_uv` / `map_rotation` uniforms to res://shaders/minimap_circle.gdshader
## on the child `Map` ColorRect: one quad, one texture sample, one draw call.
## The player arrow and points of interest are drawn on the `Overlay` child
## with a handful of polygons.
##
## Map texture convention: top of the image = world -Z (north), left = -X,
## covering `world_min` .. `world_min + world_size` (keep it square).
##
## Optional POIs: add any Node3D to the "minimap_poi" group. Set metadata
## `minimap_color` (Color) on it to override the dot color.

@export var map_texture: Texture2D
@export var world_min: Vector2 = Vector2(-50.0, -50.0)
@export var world_size: Vector2 = Vector2(100.0, 100.0)
## World meters visible across the minimap's diameter.
@export_range(5.0, 200.0) var view_meters: float = 32.0
## True: camera-forward is always "up" (map spins). False: north-up, arrow spins.
@export var rotate_with_camera: bool = true
@export var player_group: StringName = &"player"
@export var poi_group: StringName = &"minimap_poi"
@export var poi_refresh_interval: float = 0.5

@export_group("Style")
@export var arrow_color: Color = Color("52a8f2")
@export var arrow_outline_color: Color = Color("1f2e3d")
@export var poi_color: Color = Color("ffd23f")
@export var poi_radius: float = 5.0
## Must match the shader's ring widths so markers stay inside the border.
@export var inner_radius_ratio: float = 0.88

@onready var _map: ColorRect = $Map
@onready var _overlay: Control = $Overlay

var _player: Node3D
var _material: ShaderMaterial
var _theta: float = 0.0           # Map rotation (radians) sent to the shader.
var _facing_screen: Vector2 = Vector2.UP
var _pois: Array[Node] = []
var _poi_timer: float = 0.0
var _last_center_uv: Vector2 = Vector2(INF, INF)
var _last_theta: float = INF
var _last_facing: Vector2 = Vector2.ZERO
var _arrow_points := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material = _map.material as ShaderMaterial
	if _material == null:
		push_warning("Minimap: Map node needs a ShaderMaterial with minimap_circle.gdshader.")
	elif map_texture:
		_material.set_shader_parameter(&"map_texture", map_texture)
	if not is_equal_approx(world_size.x, world_size.y):
		push_warning("Minimap: world_size should be square to avoid stretching.")
	_overlay.draw.connect(_draw_overlay)
	resized.connect(_overlay.queue_redraw)


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(player_group) as Node3D
		if _player == null:
			return

	_poi_timer -= delta
	if _poi_timer <= 0.0:
		_poi_timer = poi_refresh_interval
		_pois = get_tree().get_nodes_in_group(poi_group)

	var pos := Vector2(_player.global_position.x, _player.global_position.z)
	var center_uv := (pos - world_min) / world_size

	# Camera forward = (-sin yaw, -cos yaw) in (x, z). Rotating the map by -yaw
	# makes that direction point to screen-up.
	var cam_yaw := 0.0
	if rotate_with_camera and _player.has_method(&"get_camera_yaw"):
		cam_yaw = _player.call(&"get_camera_yaw")
	_theta = -cam_yaw

	var facing3 := Vector3.FORWARD
	if _player.has_method(&"get_facing_direction"):
		facing3 = _player.call(&"get_facing_direction")
	_facing_screen = _map_to_screen(Vector2(facing3.x, facing3.z)).normalized()

	# Only push uniforms / redraw when something visibly changed.
	var moved := not center_uv.is_equal_approx(_last_center_uv)
	var turned := not is_equal_approx(_theta, _last_theta)
	if moved or turned:
		_last_center_uv = center_uv
		_last_theta = _theta
		if _material:
			_material.set_shader_parameter(&"center_uv", center_uv)
			_material.set_shader_parameter(&"map_rotation", _theta)
			_material.set_shader_parameter(&"view_fraction", view_meters / world_size.x)
	if moved or turned or not _facing_screen.is_equal_approx(_last_facing) or not _pois.is_empty():
		_last_facing = _facing_screen
		_overlay.queue_redraw()


## Inverse of the shader's rotation: map-space offset -> screen-space offset.
func _map_to_screen(v: Vector2) -> Vector2:
	return v.rotated(-_theta)


func _draw_overlay() -> void:
	var center := _overlay.size * 0.5
	var radius := minf(_overlay.size.x, _overlay.size.y) * 0.5 * inner_radius_ratio

	# Points of interest (clamped to the rim when off-map).
	if is_instance_valid(_player):
		var player_xz := Vector2(_player.global_position.x, _player.global_position.z)
		var half_view := view_meters * 0.5
		for poi in _pois:
			if not is_instance_valid(poi) or not (poi is Node3D):
				continue
			var p3: Vector3 = (poi as Node3D).global_position
			var offset := _map_to_screen((Vector2(p3.x, p3.z) - player_xz) / half_view)
			var on_edge := offset.length() > 0.9
			if on_edge:
				offset = offset.normalized() * 0.9
			var col: Color = poi.get_meta(&"minimap_color", poi_color)
			var r := poi_radius * (0.75 if on_edge else 1.0)
			var at := center + offset * radius
			_overlay.draw_circle(at, r + 1.5, arrow_outline_color)
			_overlay.draw_circle(at, r, col)

	# Top white pointer triangle on the minimap rim (matches reference UI)
	var top_pt := Vector2(center.x, center.y - minf(_overlay.size.x, _overlay.size.y) * 0.5)
	var tri := PackedVector2Array([
		top_pt + Vector2(0.0, -9.0),
		top_pt + Vector2(7.0, 2.0),
		top_pt + Vector2(-7.0, 2.0),
	])
	_overlay.draw_colored_polygon(tri, Color.WHITE)

	# Player arrow (always centered).
	var dir := _facing_screen if _facing_screen != Vector2.ZERO else Vector2.UP
	var side := Vector2(-dir.y, dir.x)
	var s := radius * 0.12
	_arrow_points[0] = center + dir * s * 1.3
	_arrow_points[1] = center - dir * s * 0.8 + side * s * 0.9
	_arrow_points[2] = center - dir * s * 0.35
	_arrow_points[3] = center - dir * s * 0.8 - side * s * 0.9
	_overlay.draw_colored_polygon(_arrow_points, arrow_color)
	var outline := _arrow_points.duplicate()
	outline.append(_arrow_points[0])
	_overlay.draw_polyline(outline, arrow_outline_color, 2.0, true)

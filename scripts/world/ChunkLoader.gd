extends Node
## Lightweight single-threaded distance-based chunk visibility manager
## (res://scripts/world/ChunkLoader.gd per AGENTS.md).
##
## Periodically checks the player's distance to registered world chunk nodes
## (any child under `Neighborhood` or nodes in group `world_chunk`) and toggles
## visibility smoothly beyond `cull_distance` to keep WebGL 2.0 draw calls low
## as the neighborhood expands.

@export var check_interval: float = 0.35
@export var cull_distance: float = 85.0
@export var neighborhood_path: NodePath = ^"../Neighborhood"

var _timer: float = 0.0
var _chunks: Array[Node3D] = []


func _ready() -> void:
	_refresh_chunks.call_deferred()


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = check_interval
	update_visibility()


func _refresh_chunks() -> void:
	_chunks.clear()
	var nb := get_node_or_null(neighborhood_path)
	if nb:
		for child in nb.get_children():
			if child is Node3D:
				_chunks.append(child as Node3D)
	for node in get_tree().get_nodes_in_group(&"world_chunk"):
		if node is Node3D and not _chunks.has(node):
			_chunks.append(node as Node3D)


func update_visibility() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null:
		return
	var max_dist_sq := cull_distance * cull_distance
	for chunk in _chunks:
		if not is_instance_valid(chunk):
			continue
		var d_sq := player.global_position.distance_squared_to(chunk.global_position)
		chunk.visible = d_sq <= max_dist_sq


func get_tracked_chunk_count() -> int:
	return _chunks.size()

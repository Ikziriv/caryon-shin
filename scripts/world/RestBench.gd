@tool
extends Area3D
## Interactive cozy park rest spot!
## Pressing [E] lets Kenta catch his breath on the bench, restoring +1 Health
## with floating hearts and a chime.

var _prompt: Label3D


func _ready() -> void:
	collision_layer = 4
	collision_mask = 0
	_build_prompt()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or _prompt == null:
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	_prompt.visible = player != null and global_position.distance_to(player.global_position) <= 2.8


func interact(_player: Node) -> void:
	var gm = get_node_or_null(^"/root/GameManager")
	var am = get_node_or_null(^"/root/AudioManager")
	if gm == null:
		return
	if gm.health < gm.max_health:
		gm.heal(1)
		if am:
			am.play_snack_pickup()
		CozyVFX.spawn_hearts(get_parent(), global_position, 5)
		CozyVFX.spawn_popup(get_parent(), global_position, "Refreshed! +1 HP", Color("ff9eb5"))
	else:
		if am:
			am.play_ui_click()
		CozyVFX.spawn_hearts(get_parent(), global_position, 3)
		CozyVFX.spawn_popup(get_parent(), global_position, "Nice Sunny Breeze!", Color("a8f0ff"))


func _build_prompt() -> void:
	for c in get_children():
		if c.name == "PromptLabel":
			c.queue_free()
	_prompt = Label3D.new()
	_prompt.name = "PromptLabel"
	_prompt.text = "[E] Rest on Bench"
	_prompt.position = Vector3(0.0, 1.35, 0.0)
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.font_size = 32
	_prompt.outline_size = 9
	_prompt.modulate = Color("fff5c2")
	_prompt.outline_modulate = Color("2e1d13")
	_prompt.visible = Engine.is_editor_hint()
	add_child(_prompt)

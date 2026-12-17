# Headless verification runner for Caryon Shin core systems.
# Run: Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/test_core_systems.gd
extends SceneTree

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	# `--script` on a SceneTree runs standalone without project autoloads,
	# so mount QuestManager and GameManager under root in the same order.
	if root.get_node_or_null("AudioManager") == null:
		var am_node: Node = load("res://scripts/autoload/AudioManager.gd").new()
		am_node.name = "AudioManager"
		root.add_child(am_node)
	if root.get_node_or_null("QuestManager") == null:
		var qm_node: Node = load("res://scripts/autoload/QuestManager.gd").new()
		qm_node.name = "QuestManager"
		root.add_child(qm_node)
	if root.get_node_or_null("GameManager") == null:
		var gm_node: Node = load("res://scripts/autoload/GameManager.gd").new()
		gm_node.name = "GameManager"
		root.add_child(gm_node)
	await process_frame

	for test_name in [
		"test_audio_and_theme",
		"test_title_screen",
		"test_xp_and_leveling",
		"test_inventory_and_search_history",
		"test_main_scene_npc_clue_story_loop",
	]:
		if await call(test_name) != true:
			failed += 1
			push_error("FAIL %s: aborted before completion" % test_name)

	print("Core system tests: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func assert_eq(actual, expected, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])


func test_audio_and_theme() -> bool:
	var am = root.get_node_or_null("AudioManager")
	assert_eq(am != null, true, "AudioManager autoload exists")
	if am == null:
		return false
	assert_eq(am._sfx_cache.size() >= 8, true, "AudioManager synthesized all procedural SFX & BGM")
	assert_eq(am._sfx_cache.has(&"cozy_bgm"), true, "AudioManager synthesized looping cozy_bgm")
	am.play_ui_click()
	am.play_snack_pickup()
	am.play_boing()
	am.play_level_up()
	am.start_neighborhood_music()
	am.stop_music()
	var theme := load("res://assets/ui/cozy_theme.tres") as Theme
	assert_eq(theme != null, true, "cozy_theme.tres loads cleanly")
	return true


func test_title_screen() -> bool:
	var packed := load("res://scenes/main/TitleScreen.tscn") as PackedScene
	assert_eq(packed != null, true, "TitleScreen.tscn loads")
	if packed == null:
		return false
	var ts := packed.instantiate()
	root.add_child(ts)
	await process_frame
	assert_eq(ts.get_node_or_null(^"Backdrop3D/OrbitPivot") != null, true, "TitleScreen has live 3D OrbitPivot")
	ts._open_about()
	assert_eq(ts._about_backdrop.visible, true, "About/Credits modal opens")
	ts._close_about()
	assert_eq(ts._about_backdrop.visible, false, "About/Credits modal closes")
	ts.queue_free()
	return true


func test_xp_and_leveling() -> bool:
	var gm = root.get_node_or_null("GameManager")
	assert_eq(gm != null, true, "GameManager autoload exists")
	if gm == null:
		return false

	gm.new_game()
	assert_eq(gm.level, 1, "starts at level 1")
	assert_eq(gm.xp, 0, "starts with 0 xp")

	gm.add_xp(50)  # Exactly triggers Lv.2 (BASE_XP_PER_LEVEL = 50)
	assert_eq(gm.level, 2, "levels up to 2 at 50 xp")
	assert_eq(gm.xp, 0, "xp resets cleanly on exact level-up")

	gm.add_xp(100)  # Lv.2 needs 85 -> Lv.3 with 15 leftover
	assert_eq(gm.level, 3, "levels up to 3")
	assert_eq(gm.xp, 15, "carries over excess xp")
	return true


func test_inventory_and_search_history() -> bool:
	var gm = root.get_node_or_null("GameManager")
	if gm == null:
		return false
	gm.new_game()

	gm.add_item("choco_star", "Choco Star Box", 1, "Snack", 10)
	gm.add_item("choco_star", "Choco Star Box", 2, "Snack", 10)
	assert_eq(gm.inventory.has("choco_star"), true, "inventory stores item")
	assert_eq(int(gm.inventory["choco_star"]["count"]), 3, "inventory stacks item count")

	var added_first: bool = gm.record_search_clue("c1", "Gate Tip", "Front Yard", "Ran north.", 15)
	var added_dup: bool = gm.record_search_clue("c1", "Gate Tip", "Front Yard", "Ran north.", 15)
	assert_eq(added_first, true, "records first clue")
	assert_eq(added_dup, false, "deduplicates repeated clue")
	assert_eq(gm.search_history.size(), 1, "search history has 1 entry")

	# Save & reload round-trip
	assert_eq(gm.save_game(), true, "save_game succeeds")
	gm.level = 1
	gm.inventory.clear()
	gm.search_history.clear()
	assert_eq(gm.load_game(), true, "load_game succeeds")
	assert_eq(int(gm.inventory["choco_star"]["count"]), 3, "inventory persisted across load")
	assert_eq(gm.search_history.size(), 1, "search history persisted across load")
	gm.delete_save()
	return true


func test_main_scene_npc_clue_story_loop() -> bool:
	var gm = root.get_node_or_null("GameManager")
	var qm = root.get_node_or_null("QuestManager")
	if gm == null or qm == null:
		return false
	gm.new_game()

	var packed := load("res://scenes/main/Main.tscn") as PackedScene
	assert_eq(packed != null, true, "Main.tscn loads")
	if packed == null:
		return false

	var main := packed.instantiate()
	root.add_child(main)
	await process_frame

	var mom = main.get_node_or_null(^"Interactables/MomNPC")
	var clue1 = main.get_node_or_null(^"Interactables/PawClue1")
	var clue2 = main.get_node_or_null(^"Interactables/PawClue2")
	var clue3 = main.get_node_or_null(^"Interactables/PawClue3")
	var dog = main.get_node_or_null(^"Interactables/PetDogNPC")
	var hud = main.get_node_or_null(^"HUD")
	var lmgi = main.get_node_or_null(^"LightmapGI")
	var player = main.get_node_or_null(^"Player")
	var ambient = main.get_node_or_null(^"AmbientLife")
	var beacon = main.get_node_or_null(^"ObjectiveBeacon")
	var chunks = main.get_node_or_null(^"ChunkLoader")

	assert_eq(mom != null and dog != null and hud != null, true, "NPCs and HUD present in Main.tscn")
	assert_eq(lmgi != null, true, "LightmapGI present in Main.tscn")
	assert_eq(ambient != null and ambient._flies.size() == 7, true, "AmbientLife spawned 7 butterflies")
	assert_eq(beacon != null and beacon._has_target, true, "ObjectiveBeacon tracks initial quest target")
	assert_eq(chunks != null and chunks.get_tracked_chunk_count() >= 5, true, "ChunkLoader tracks neighborhood zones")
	chunks.update_visibility()

	# Verify TimeOfDayManager cycles Afternoon -> Sunset -> Morning -> Afternoon
	var tod = main.get_node_or_null(^"TimeOfDayManager")
	assert_eq(tod != null, true, "TimeOfDayManager present in Main.tscn")
	if tod:
		assert_eq(tod.cycle_period(true), "Golden Sunset", "cycles to Golden Sunset")
		assert_eq(tod.cycle_period(true), "Fresh Morning", "cycles to Fresh Morning")
		assert_eq(tod.cycle_period(true), "Sunny Afternoon", "cycles back to Sunny Afternoon")
	assert_eq(hud._touch_controls != null, true, "TouchControls mounted in HUD")
	hud._touch_controls.set_touch_visible(true)
	hud._touch_controls.set_touch_visible(false)
	CozyVFX.spawn_dust(main, Vector3.ZERO, 3)
	CozyVFX.spawn_sparkle(main, Vector3.ZERO, Color.YELLOW, 3)
	CozyVFX.spawn_hearts(main, Vector3.ZERO, 3)
	CozyVFX.spawn_popup(main, Vector3.ZERO, "+15 XP", Color.YELLOW)

	# Verify SnackStand vending machine economy (spend snacks -> heal + Melon Soda)
	var stand = main.get_node_or_null(^"Interactables/SnackStand")
	assert_eq(stand != null, true, "SnackStand present in Main.tscn")
	gm.add_snacks(3)
	gm.damage(1)
	stand.interact(null)
	assert_eq(gm.snacks, 1, "SnackStand spent 2 snacks")
	assert_eq(gm.health, gm.max_health, "SnackStand restored full health")
	assert_eq(gm.inventory.has("melon_soda_can"), true, "SnackStand added Melon Soda to inventory")

	# Verify ParkBounceToy launches player upward
	var bounce = main.get_node_or_null(^"Interactables/ParkBounceToy")
	assert_eq(bounce != null, true, "ParkBounceToy present in Main.tscn")
	if bounce and player:
		bounce.trigger_bounce(player)
		assert_eq(player.velocity.y > 10.0, true, "ParkBounceToy launches player upward")

	# Verify ParkRestBench heals +1 HP
	var bench = main.get_node_or_null(^"Interactables/ParkRestBench")
	assert_eq(bench != null, true, "ParkRestBench present in Main.tscn")
	if bench:
		gm.damage(1)
		var hp_before: int = gm.health
		bench.interact(null)
		assert_eq(gm.health, hp_before + 1, "ParkRestBench restores +1 HP")
	assert_eq(player != null and player.has_method(&"set_dialogue_focus"), true, "Player supports dialogue camera focus")
	player.set_dialogue_focus(true)
	player.set_dialogue_focus(false)

	# Play through the pet search story!
	mom.interact(null)
	assert_eq(qm.step_index, 1, "talking to Mom advances quest to paw-print step")
	clue1.interact(null)
	clue2.interact(null)
	clue3.interact(null)
	assert_eq(qm.step_index, 2, "3 paw clues advance quest to finding pet dog")
	dog.interact(null)
	assert_eq(qm.is_quest_completed("wheres_mochi"), true, "finding pet dog completes chapter 1")
	assert_eq(dog.is_following(), true, "pet dog follows Kenta after reunion")
	assert_eq(gm.search_history.size(), 5, "all 5 story milestones logged in search history")
	assert_eq(gm.level >= 2, true, "story XP rewards level up player")

	# Verify Fetch mini-game with Mochi
	var snacks_before_fetch: int = gm.snacks
	var ball: Node3D = player.throw_fetch_ball()
	assert_eq(ball != null, true, "player throws FetchBall after reunion")
	assert_eq(dog.is_busy_fetching(), true, "Mochi starts chasing FetchBall")
	dog.complete_fetch_now()
	assert_eq(dog.is_busy_fetching(), false, "Mochi finishes fetch return")
	assert_eq(gm.fetch_catches, 1, "fetch_catches incremented")
	assert_eq(gm.snacks, snacks_before_fetch + 1, "fetch awards +1 bonus snack")

	# Chapter 2: collect 4 Robo-Beetle parts and return to Mom at the yard
	for p_name in ["RoboPart1", "RoboPart2", "RoboPart3", "RoboPart4"]:
		var part = main.get_node_or_null("Interactables/" + p_name)
		assert_eq(part != null, true, p_name + " present in Main.tscn")
		if part:
			part.collect()
	assert_eq(qm.active_quest_id, "robo_beetle_hunt", "chapter 2 active")
	assert_eq(qm.step_index, 1, "4 Robo-Beetle parts advance chapter 2 to return-to-yard")
	mom.interact(null)
	assert_eq(qm.is_quest_completed("robo_beetle_hunt"), true, "returning to Mom completes chapter 2")
	assert_eq(gm.get_explorer_rank(), "Master Neighborhood Explorer", "unlocks Master Explorer rank")
	assert_eq(qm.active_quest_id, "bakery_delivery", "chapter 3 starts after chapter 2")
	assert_eq(beacon._has_target, true, "ObjectiveBeacon guides to Baker Kenji for chapter 3")

	# Chapter 3: Sunny Bakery Delivery (Baker -> Hana -> Baker)
	var baker = main.get_node_or_null(^"Interactables/BakerNPC")
	var hana = main.get_node_or_null(^"Interactables/NeighborNPC")
	assert_eq(baker != null and hana != null, true, "BakerNPC and NeighborNPC present")
	baker.interact(null)
	assert_eq(qm.step_index, 1, "talking to Baker starts delivery to Hana")
	hana.interact(null)
	assert_eq(qm.step_index, 2, "delivering bread to Hana advances to return-to-baker")
	baker.interact(null)
	assert_eq(qm.is_quest_completed("bakery_delivery"), true, "returning to Baker completes chapter 3")
	assert_eq(gm.get_explorer_rank(), "Grand Neighborhood Champion", "unlocks Grand Champion rank")
	assert_eq(beacon._has_target, false, "ObjectiveBeacon hides after all 3 chapters complete")

	# Verify Map & Fast-Travel (warps Kenta + following Mochi cleanly)
	hud.open_map()
	assert_eq(hud._map_backdrop.visible, true, "Neighborhood Map modal opens")
	var dest := Vector3(3.5, 0.2, -26.5)
	assert_eq(hud.fast_travel_to("Sunny Bakery", dest), true, "fast_travel_to succeeds")
	assert_eq(player.global_position.is_equal_approx(dest), true, "Kenta warped to Sunny Bakery")
	assert_eq(dog.global_position.distance_to(dest) < 3.0, true, "Following Mochi warped beside Kenta")

	# Verify Profile, Pause & Photo Mode toggles cleanly
	hud.open_profile()
	hud.close_profile()
	hud.open_pause()
	hud.close_pause()
	hud.toggle_photo_mode()
	assert_eq(hud._margin.visible, false, "Photo Mode hides HUD")
	hud.toggle_photo_mode()
	assert_eq(hud._margin.visible, true, "Photo Mode restores HUD")

	main.queue_free()
	gm.delete_save()
	await process_frame
	return true

extends Node
## GameManager (Autoload)
##
## Owns core player state (snacks, health, collected pickups) and the save
## system. Designed for single-threaded HTML5 exports:
##
## * On the web, `user://` is an in-memory filesystem that Godot mirrors to
##   IndexedDB asynchronously. In private/incognito windows, sandboxed iframes
##   (e.g. some itch.io embeds) or when storage quota is exceeded, IndexedDB can
##   be unavailable and writes silently fail to persist.
## * GDScript has no try/catch, so every storage call is "wrapped" by checking
##   return values (null FileAccess, error codes, JSON parse results) and the
##   game always falls through to the next storage tier instead of crashing:
##       1. user:// file (atomic write + .bak backup)
##       2. Browser localStorage mirror (web only, synchronous, JS try/catch)
##       3. In-memory snapshot (session only; game keeps working, HUD can warn)

signal snacks_changed(count: int)
signal health_changed(value: int)
signal xp_changed(xp: int, xp_needed: int, level: int)
signal level_up(new_level: int)
signal inventory_changed(items: Dictionary)
signal search_history_updated(history: Array)
signal dialogue_requested(speaker: String, lines: Array, role: String)
signal player_died
signal game_saved(success: bool)
signal game_loaded(success: bool)
## Emitted when persistence is unavailable so the UI can show
## "Progress will not be saved in this browser window."
signal storage_status_changed(persistent: bool, message: String)

enum StorageMode { PERSISTENT, BROWSER_FALLBACK, SESSION_ONLY }

const SAVE_VERSION := 1
const SAVE_DIR := "user://"
const SAVE_FILE := "savegame.json"
const TMP_FILE := "savegame.json.tmp"
const BACKUP_FILE := "savegame.json.bak"
const LOCAL_STORAGE_KEY := "caryon_shin_save_v1"
const MAX_SAVE_BYTES := 256 * 1024  # Reject absurd/corrupt files early.
const AUTOSAVE_DELAY_SEC := 2.0

const MAX_HEALTH_DEFAULT := 3
const MAX_SNACKS := 9999
const BASE_XP_PER_LEVEL := 50
const XP_GROWTH_PER_LEVEL := 35
const PLAYER_NAME := "Kenta"
const PLAYER_TITLE := "Neighborhood Explorer"

var snacks: int = 0:
	set(value):
		var clamped := clampi(value, 0, MAX_SNACKS)
		if clamped == snacks:
			return
		snacks = clamped
		snacks_changed.emit(snacks)
		mark_dirty()

var max_health: int = MAX_HEALTH_DEFAULT

var health: int = MAX_HEALTH_DEFAULT:
	set(value):
		var clamped := clampi(value, 0, max_health)
		if clamped == health:
			return
		health = clamped
		health_changed.emit(health)
		mark_dirty()
		if health == 0:
			player_died.emit()

var level: int = 1
var xp: int = 0
var fetch_catches: int = 0
## Item ID -> { "name": String, "count": int, "category": String }
var inventory: Dictionary = {}
## Chronological pet-search clues & sightings: Array[Dictionary]
var search_history: Array[Dictionary] = []

## IDs of one-time pickups/clues already collected, so they don't respawn.
var collected_ids: Dictionary = {}

var storage_mode: StorageMode = StorageMode.PERSISTENT
var autosave_enabled: bool = true

var _is_web: bool = false
var _dirty: bool = false
var _suppress_dirty: bool = false
var _memory_snapshot: String = ""
var _autosave_timer: Timer


func _ready() -> void:
	# Keep autosave ticking while the game tree is paused (menus, dialogue).
	process_mode = Node.PROCESS_MODE_ALWAYS
	_is_web = OS.has_feature("web")

	_autosave_timer = Timer.new()
	_autosave_timer.one_shot = true
	_autosave_timer.wait_time = AUTOSAVE_DELAY_SEC
	_autosave_timer.timeout.connect(_on_autosave_timeout)
	add_child(_autosave_timer)

	_detect_storage_mode()
	# Deferred so every autoload (and the first scene) is fully in the tree.
	_boot.call_deferred()


func _boot() -> void:
	if not load_game():
		new_game()


func _notification(what: int) -> void:
	match what:
		# Browsers give no reliable "before close" hook to WASM; losing focus or
		# the tab becoming hidden is the last dependable moment to flush.
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			if _dirty:
				save_game()


# --------------------------------------------------------------------------
# Gameplay API
# --------------------------------------------------------------------------

func new_game() -> void:
	_suppress_dirty = true
	max_health = MAX_HEALTH_DEFAULT
	snacks = 0
	health = max_health
	level = 1
	xp = 0
	fetch_catches = 0
	inventory.clear()
	search_history.clear()
	collected_ids.clear()
	QuestManager.reset()
	_suppress_dirty = false
	# Force HUD refresh even if values didn't change from defaults.
	snacks_changed.emit(snacks)
	health_changed.emit(health)
	xp_changed.emit(xp, get_xp_to_next_level(), level)
	inventory_changed.emit(inventory)
	search_history_updated.emit(search_history)
	mark_dirty()


func get_xp_to_next_level(for_level: int = -1) -> int:
	var lv := level if for_level < 1 else for_level
	return BASE_XP_PER_LEVEL + (lv - 1) * XP_GROWTH_PER_LEVEL


func get_explorer_rank() -> String:
	var qm = get_node_or_null(^"/root/QuestManager")
	if qm and qm.is_quest_completed("bakery_delivery"):
		return "Grand Neighborhood Champion"
	if qm and qm.is_quest_completed("robo_beetle_hunt"):
		return "Master Neighborhood Explorer"
	if level >= 4:
		return "Neighborhood Legend"
	if level == 3:
		return "Park Adventurer"
	if level == 2:
		return "Paw-Print Detective"
	return "Rookie Explorer"


func add_xp(amount: int) -> void:
	if amount <= 0:
		return
	xp += amount
	var leveled := false
	while xp >= get_xp_to_next_level():
		xp -= get_xp_to_next_level()
		level += 1
		leveled = true
		level_up.emit(level)
	xp_changed.emit(xp, get_xp_to_next_level(), level)
	mark_dirty()
	if leveled:
		# Refill health on level-up as a cozy reward.
		health = max_health


func add_item(item_id: String, display_name: String, amount: int = 1,
		category: String = "Collectible", xp_reward: int = 10) -> void:
	if item_id.is_empty() or amount <= 0:
		return
	if inventory.has(item_id):
		inventory[item_id]["count"] = int(inventory[item_id]["count"]) + amount
	else:
		inventory[item_id] = {
			"name": display_name,
			"count": amount,
			"category": category,
		}
	inventory_changed.emit(inventory)
	if xp_reward > 0:
		add_xp(xp_reward)
	mark_dirty()


func record_search_clue(clue_id: String, title: String, location: String,
		summary: String, xp_reward: int = 15) -> bool:
	for entry in search_history:
		if entry.get("id", "") == clue_id:
			return false
	search_history.append({
		"id": clue_id,
		"title": title,
		"location": location,
		"summary": summary,
		"step": search_history.size() + 1,
	})
	search_history_updated.emit(search_history)
	if xp_reward > 0:
		add_xp(xp_reward)
	mark_dirty()
	return true


func record_fetch_catch(xp_reward: int = 15, snack_reward: int = 1) -> void:
	fetch_catches += 1
	if snack_reward > 0:
		add_snacks(snack_reward)
	if xp_reward > 0:
		add_xp(xp_reward)
	mark_dirty()


func request_dialogue(speaker: String, lines: Array, role: String = "") -> void:
	dialogue_requested.emit(speaker, lines, role)


func add_snacks(amount: int = 1) -> void:
	if amount > 0:
		snacks += amount


## Returns false (and changes nothing) if the player can't afford it.
func spend_snacks(amount: int) -> bool:
	if amount <= 0 or snacks < amount:
		return false
	snacks -= amount
	return true


func damage(amount: int = 1) -> void:
	if amount > 0 and health > 0:
		health -= amount


func heal(amount: int = 1) -> void:
	if amount > 0:
		health += amount


func is_dead() -> bool:
	return health <= 0


func mark_collected(id: String) -> void:
	if id.is_empty() or collected_ids.has(id):
		return
	collected_ids[id] = true
	mark_dirty()


func is_collected(id: String) -> bool:
	return collected_ids.has(id)


func is_storage_persistent() -> bool:
	return storage_mode != StorageMode.SESSION_ONLY


# --------------------------------------------------------------------------
# Save / Load
# --------------------------------------------------------------------------

func mark_dirty() -> void:
	if _suppress_dirty:
		return
	_dirty = true
	if autosave_enabled and is_instance_valid(_autosave_timer) and _autosave_timer.is_inside_tree():
		_autosave_timer.start()  # Restart = debounce bursts of changes.


func has_save() -> bool:
	if FileAccess.file_exists(SAVE_DIR + SAVE_FILE) \
			or FileAccess.file_exists(SAVE_DIR + BACKUP_FILE):
		return true
	return _is_web and not _local_storage_get().is_empty()


## Never crashes; returns true if the save reached at least one durable tier.
func save_game() -> bool:
	var data := {
		"version": SAVE_VERSION,
		"saved_at": Time.get_unix_time_from_system(),
		"player": {
			"snacks": snacks,
			"health": health,
			"max_health": max_health,
			"level": level,
			"xp": xp,
			"fetch_catches": fetch_catches,
		},
		"inventory": inventory,
		"search_history": search_history,
		"collected_ids": collected_ids.keys(),
		"quests": QuestManager.get_save_data(),
	}
	var text := JSON.stringify(data)
	_memory_snapshot = text  # Always succeeds; keeps in-session reloads working.

	var file_ok := _write_file_atomic(text)
	var browser_ok := false
	if _is_web:
		# Mirror synchronously: IndexedDB sync is async and may not finish
		# before the tab closes; localStorage writes are immediate.
		browser_ok = _local_storage_set(text)

	var durable := (file_ok and (not _is_web or OS.is_userfs_persistent())) or browser_ok
	_update_storage_mode(file_ok, browser_ok)
	_dirty = false
	game_saved.emit(durable)
	return durable


## Tries every tier, picks the newest valid save. Returns false if none found.
func load_game() -> bool:
	var candidates: Array[Dictionary] = []
	for path in [SAVE_DIR + SAVE_FILE, SAVE_DIR + BACKUP_FILE]:
		var parsed := _parse_save(_read_file(path))
		if not parsed.is_empty():
			candidates.append(parsed)
			break  # Primary valid -> no need for backup.
	if _is_web:
		var parsed_ls := _parse_save(_local_storage_get())
		if not parsed_ls.is_empty():
			candidates.append(parsed_ls)
	if candidates.is_empty():
		var parsed_mem := _parse_save(_memory_snapshot)
		if not parsed_mem.is_empty():
			candidates.append(parsed_mem)

	if candidates.is_empty():
		game_loaded.emit(false)
		return false

	var best: Dictionary = candidates[0]
	for c in candidates:
		if float(c.get("saved_at", 0.0)) > float(best.get("saved_at", 0.0)):
			best = c

	_apply_save(best)
	_dirty = false
	game_loaded.emit(true)
	return true


func delete_save() -> void:
	var dir := DirAccess.open(SAVE_DIR)
	if dir:
		for f in [SAVE_FILE, TMP_FILE, BACKUP_FILE]:
			if dir.file_exists(f):
				dir.remove(f)
	if _is_web:
		_js_eval_safe("(function(){try{localStorage.removeItem(%s);return true;}catch(e){return false;}})()"
				% JSON.stringify(LOCAL_STORAGE_KEY))
	_memory_snapshot = ""


# --------------------------------------------------------------------------
# Save internals
# --------------------------------------------------------------------------

func _apply_save(data: Dictionary) -> void:
	_suppress_dirty = true
	var player = data.get("player", {})
	if not (player is Dictionary):
		player = {}
	max_health = clampi(_to_int(player.get("max_health"), MAX_HEALTH_DEFAULT), 1, 99)
	snacks = _to_int(player.get("snacks"), 0)
	var saved_health := _to_int(player.get("health"), max_health)
	health = saved_health if saved_health > 0 else max_health  # Never resume dead.
	level = maxi(_to_int(player.get("level"), 1), 1)
	xp = maxi(_to_int(player.get("xp"), 0), 0)
	fetch_catches = maxi(_to_int(player.get("fetch_catches"), 0), 0)

	inventory.clear()
	var saved_inv = data.get("inventory", {})
	if saved_inv is Dictionary:
		for k in saved_inv.keys():
			if k is String and saved_inv[k] is Dictionary:
				var entry: Dictionary = saved_inv[k]
				inventory[k] = {
					"name": String(entry.get("name", k)),
					"count": maxi(_to_int(entry.get("count"), 1), 1),
					"category": String(entry.get("category", "Collectible")),
				}

	search_history.clear()
	var saved_hist = data.get("search_history", [])
	if saved_hist is Array:
		for h in saved_hist:
			if h is Dictionary and h.has("id"):
				search_history.append({
					"id": String(h.get("id", "")),
					"title": String(h.get("title", "")),
					"location": String(h.get("location", "")),
					"summary": String(h.get("summary", "")),
					"step": maxi(_to_int(h.get("step"), search_history.size() + 1), 1),
				})

	collected_ids.clear()
	var ids = data.get("collected_ids", [])
	if ids is Array:
		for id in ids:
			if id is String:
				collected_ids[id] = true

	var quests = data.get("quests", {})
	QuestManager.apply_save_data(quests if quests is Dictionary else {})
	_suppress_dirty = false

	snacks_changed.emit(snacks)
	health_changed.emit(health)
	xp_changed.emit(xp, get_xp_to_next_level(), level)
	inventory_changed.emit(inventory)
	search_history_updated.emit(search_history)


## Validates JSON text and runs migrations. Returns {} on any problem.
func _parse_save(text: String) -> Dictionary:
	if text.is_empty() or text.length() > MAX_SAVE_BYTES:
		return {}
	var json := JSON.new()
	if json.parse(text) != OK:
		push_warning("GameManager: corrupt save ignored (line %d: %s)."
				% [json.get_error_line(), json.get_error_message()])
		return {}
	var data = json.data
	if not (data is Dictionary):
		return {}
	var version := _to_int(data.get("version"), 0)
	if version <= 0 or version > SAVE_VERSION:
		push_warning("GameManager: unsupported save version %d." % version)
		return {}
	return _migrate(data, version)


func _migrate(data: Dictionary, _from_version: int) -> Dictionary:
	# Add sequential upgrades here when SAVE_VERSION increases, e.g.:
	# if _from_version < 2: data["player"]["stamina"] = 100
	data["version"] = SAVE_VERSION
	return data


## Type-safe int coercion for untrusted JSON values (numbers parse as float).
static func _to_int(value: Variant, fallback: int) -> int:
	if value is int or value is float:
		return int(value)
	return fallback


func _read_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("GameManager: cannot read %s (error %d)." % [path, FileAccess.get_open_error()])
		return ""
	if f.get_length() > MAX_SAVE_BYTES:
		f.close()
		return ""
	var text := f.get_as_text()
	f.close()
	return text


## Write to .tmp, then rotate: current -> .bak, .tmp -> current.
## A crash/tab-close mid-write can never destroy the last good save.
func _write_file_atomic(text: String) -> bool:
	var tmp_path := SAVE_DIR + TMP_FILE
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		push_warning("GameManager: cannot open save for writing (error %d)." % FileAccess.get_open_error())
		return false
	f.store_string(text)
	var write_err := f.get_error()
	f.close()
	if write_err != OK:
		push_warning("GameManager: save write failed (error %d)." % write_err)
		return false

	var dir := DirAccess.open(SAVE_DIR)
	if dir == null:
		push_warning("GameManager: cannot open %s (error %d)." % [SAVE_DIR, DirAccess.get_open_error()])
		return false
	if dir.file_exists(SAVE_FILE):
		if dir.file_exists(BACKUP_FILE):
			dir.remove(BACKUP_FILE)
		dir.rename(SAVE_FILE, BACKUP_FILE)
	var err := dir.rename(TMP_FILE, SAVE_FILE)
	if err != OK:
		push_warning("GameManager: save rename failed (error %d)." % err)
		return false
	return true


func _on_autosave_timeout() -> void:
	if _dirty:
		save_game()


# --------------------------------------------------------------------------
# Storage detection & browser fallback
# --------------------------------------------------------------------------

func _detect_storage_mode() -> void:
	if not _is_web:
		storage_mode = StorageMode.PERSISTENT
		return
	var idb_ok := OS.is_userfs_persistent()
	var ls_ok := _local_storage_probe()
	_set_storage_mode(
		StorageMode.PERSISTENT if idb_ok
		else (StorageMode.BROWSER_FALLBACK if ls_ok else StorageMode.SESSION_ONLY))


func _update_storage_mode(file_ok: bool, browser_ok: bool) -> void:
	if not _is_web:
		_set_storage_mode(StorageMode.PERSISTENT if file_ok else StorageMode.SESSION_ONLY)
	elif file_ok and OS.is_userfs_persistent():
		_set_storage_mode(StorageMode.PERSISTENT)
	elif browser_ok:
		_set_storage_mode(StorageMode.BROWSER_FALLBACK)
	else:
		_set_storage_mode(StorageMode.SESSION_ONLY)


func _set_storage_mode(mode: StorageMode) -> void:
	if mode == storage_mode:
		return  # Only notify on transitions; UI can poll is_storage_persistent().
	storage_mode = mode
	match mode:
		StorageMode.PERSISTENT:
			storage_status_changed.emit(true, "")
		StorageMode.BROWSER_FALLBACK:
			storage_status_changed.emit(true, "Saving with limited browser storage.")
		StorageMode.SESSION_ONLY:
			push_warning("GameManager: persistent storage unavailable; session-only saves.")
			storage_status_changed.emit(false,
					"Progress can't be saved in this browser window (private mode or storage blocked).")


func _local_storage_probe() -> bool:
	var r = _js_eval_safe(
		"(function(){try{var k='__cs_probe__';localStorage.setItem(k,'1');"
		+ "localStorage.removeItem(k);return true;}catch(e){return false;}})()")
	return r == true


func _local_storage_set(text: String) -> bool:
	var r = _js_eval_safe("(function(){try{localStorage.setItem(%s,%s);return true;}catch(e){return false;}})()"
			% [JSON.stringify(LOCAL_STORAGE_KEY), JSON.stringify(text)])
	return r == true


func _local_storage_get() -> String:
	var r = _js_eval_safe("(function(){try{return localStorage.getItem(%s)||'';}catch(e){return '';}})()"
			% JSON.stringify(LOCAL_STORAGE_KEY))
	return r if r is String else ""


## All JS runs inside its own try/catch, so a SecurityError from a blocked
## storage API can never propagate into the engine.
func _js_eval_safe(code: String) -> Variant:
	if not _is_web or not ClassDB.class_exists("JavaScriptBridge"):
		return null
	return JavaScriptBridge.eval(code, true)

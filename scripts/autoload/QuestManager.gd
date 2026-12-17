extends Node
## QuestManager (Autoload)
##
## Data-driven, event-based quest tracker. Gameplay code never touches quest
## internals directly; it just reports events:
##     QuestManager.report_event("talked_to_mom")
##     QuestManager.report_event("found_paw_print")
## and the HUD listens to `objective_updated(text)`.
##
## Persistence is owned by GameManager, which calls get_save_data() /
## apply_save_data(). Every change calls GameManager.mark_dirty() so the
## debounced autosave picks it up.

signal objective_updated(text: String)
signal quest_started(quest_id: String)
signal quest_step_completed(quest_id: String, step_index: int)
signal quest_completed(quest_id: String)

const NO_OBJECTIVE_TEXT := "Explore the neighborhood."
## Original IP default per AGENTS.md; change here in one place if needed.
const PET_NAME := "Mochi"

## Quest definitions. Each step completes when `event` has been reported
## `count` times. `{progress}` / `{count}` / `{pet}` placeholders are filled in for the HUD.
## All names are original IP.
const QUESTS := {
	"wheres_mochi": {
		"title": "Where's Mochi?",
		"next": "robo_beetle_hunt",
		"steps": [
			{"event": "talked_to_mom", "count": 1,
				"text": "Ask Mom about {pet} in the front yard."},
			{"event": "found_paw_print", "count": 3,
				"text": "Follow {pet}'s paw prints down the lane ({progress}/{count})."},
			{"event": "found_pet_dog", "count": 1,
				"text": "Find {pet} near the park playground!"},
		],
	},
	"robo_beetle_hunt": {
		"title": "Robo-Beetle Hunt",
		"next": "bakery_delivery",
		"steps": [
			{"event": "found_robo_beetle_part", "count": 4,
				"text": "Collect Robo-Beetle parts around the park ({progress}/{count})."},
			{"event": "returned_to_yard", "count": 1,
				"text": "Bring the parts back to Mom in the yard."},
		],
	},
	"bakery_delivery": {
		"title": "Sunny Bakery Delivery",
		"next": "",
		"steps": [
			{"event": "talked_to_baker", "count": 1,
				"text": "Cross the street to visit Baker Kenji at Sunny Bakery."},
			{"event": "delivered_bread_hana", "count": 1,
				"text": "Deliver warm Melon Bread to Hana by the park bench."},
			{"event": "finished_bakery_delivery", "count": 1,
				"text": "Report back to Baker Kenji at Sunny Bakery!"},
		],
	},
}

const FIRST_QUEST := "wheres_mochi"

var active_quest_id: String = ""
var step_index: int = 0
var step_progress: int = 0
var completed_quests: Array[String] = []


# --------------------------------------------------------------------------
# Public API
# --------------------------------------------------------------------------

func reset() -> void:
	active_quest_id = ""
	step_index = 0
	step_progress = 0
	completed_quests.clear()
	start_quest(FIRST_QUEST)


func start_quest(quest_id: String) -> bool:
	if not QUESTS.has(quest_id):
		push_warning("QuestManager: unknown quest '%s'." % quest_id)
		return false
	if completed_quests.has(quest_id):
		return false
	active_quest_id = quest_id
	step_index = 0
	step_progress = 0
	quest_started.emit(quest_id)
	_emit_objective()
	_mark_dirty()
	return true


## Report a gameplay event. Returns true if it advanced the active objective.
func report_event(event_id: String, amount: int = 1) -> bool:
	var step := _current_step()
	if step.is_empty() or step["event"] != event_id or amount <= 0:
		return false

	step_progress = mini(step_progress + amount, int(step["count"]))
	if step_progress >= int(step["count"]):
		_advance_step()
	else:
		_emit_objective()
	_mark_dirty()
	return true


func is_quest_completed(quest_id: String) -> bool:
	return completed_quests.has(quest_id)


func get_active_quest_title() -> String:
	if active_quest_id.is_empty():
		return ""
	return String(QUESTS[active_quest_id]["title"])


func get_objective_text() -> String:
	var step := _current_step()
	if step.is_empty():
		return NO_OBJECTIVE_TEXT
	return String(step["text"]).format({
		"progress": step_progress,
		"count": int(step["count"]),
		"pet": PET_NAME,
	})


# --------------------------------------------------------------------------
# Persistence (called by GameManager)
# --------------------------------------------------------------------------

func get_save_data() -> Dictionary:
	return {
		"active_quest_id": active_quest_id,
		"step_index": step_index,
		"step_progress": step_progress,
		"completed_quests": completed_quests.duplicate(),
	}


## Applies untrusted save data defensively: wrong types or stale quest IDs
## (e.g. after a content update) fall back to safe values instead of crashing.
func apply_save_data(data: Dictionary) -> void:
	completed_quests.clear()
	var saved_completed = data.get("completed_quests", [])
	if saved_completed is Array:
		for q in saved_completed:
			if q is String and QUESTS.has(q) and not completed_quests.has(q):
				completed_quests.append(q)

	var quest_id = data.get("active_quest_id", "")
	if quest_id is String and QUESTS.has(quest_id) and not completed_quests.has(quest_id):
		var steps: Array = QUESTS[quest_id]["steps"]
		active_quest_id = quest_id
		step_index = clampi(_to_int(data.get("step_index"), 0), 0, steps.size() - 1)
		step_progress = clampi(_to_int(data.get("step_progress"), 0), 0,
				int(steps[step_index]["count"]) - 1)
	else:
		active_quest_id = ""
		step_index = 0
		step_progress = 0
		# Resume the chain if the saved quest no longer exists.
		if not completed_quests.has(FIRST_QUEST):
			active_quest_id = FIRST_QUEST

	_emit_objective()


# --------------------------------------------------------------------------
# Internals
# --------------------------------------------------------------------------

func _current_step() -> Dictionary:
	if active_quest_id.is_empty() or not QUESTS.has(active_quest_id):
		return {}
	var steps: Array = QUESTS[active_quest_id]["steps"]
	if step_index < 0 or step_index >= steps.size():
		return {}
	return steps[step_index]


func _advance_step() -> void:
	quest_step_completed.emit(active_quest_id, step_index)
	var steps: Array = QUESTS[active_quest_id]["steps"]
	step_index += 1
	step_progress = 0
	if step_index < steps.size():
		_emit_objective()
		return

	var finished := active_quest_id
	completed_quests.append(finished)
	active_quest_id = ""
	step_index = 0
	quest_completed.emit(finished)

	var next_id: String = QUESTS[finished].get("next", "")
	if not next_id.is_empty():
		start_quest(next_id)
	else:
		_emit_objective()


static func _to_int(value: Variant, fallback: int) -> int:
	if value is int or value is float:
		return int(value)
	return fallback


func _emit_objective() -> void:
	objective_updated.emit(get_objective_text())


func _mark_dirty() -> void:
	# GameManager is registered after us; guard for early calls / unit tests.
	var gm = get_node_or_null("/root/GameManager")
	if gm:
		gm.mark_dirty()

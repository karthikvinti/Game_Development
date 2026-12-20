extends Node

var clues_found: Dictionary = {}
var visited_rooms: Dictionary = {}
var pending_spawn: String = ""

# Boiler Room breaker-balance puzzle state (A=20kW, B=35kW, C=15kW; target=55kW)
var relay_states: Array[bool] = [false, false, true]
var boiler_power_balanced: bool = false

signal clue_added(clue_id: String, summary: String)
signal boiler_relays_changed()

func record_clue(clue_id: String, summary: String) -> bool:
	if clue_id == "" or clues_found.has(clue_id):
		return false
	clues_found[clue_id] = summary
	emit_signal("clue_added", clue_id, summary)
	return true

func mark_visited(room_id: String) -> void:
	visited_rooms[room_id] = true

func get_clue_count() -> int:
	return clues_found.size()

func get_boiler_kw() -> int:
	var total: int = 0
	if relay_states[0]:
		total += 20
	if relay_states[1]:
		total += 35
	if relay_states[2]:
		total += 15
	return total

func toggle_relay(index: int) -> bool:
	if index < 0 or index >= relay_states.size():
		return false
	relay_states[index] = not relay_states[index]
	boiler_power_balanced = (get_boiler_kw() == 55)
	emit_signal("boiler_relays_changed")
	return boiler_power_balanced

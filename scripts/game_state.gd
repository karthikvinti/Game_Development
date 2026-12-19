extends Node

var clues_found: Dictionary = {}
var visited_rooms: Dictionary = {}
var pending_spawn: String = ""

signal clue_added(clue_id: String, summary: String)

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

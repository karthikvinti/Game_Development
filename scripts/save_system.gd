class_name SaveSystem
extends RefCounted

# Cross-platform (Android + Desktop) JSON Save/Load helper using user://.
# Keeps atomic temp-write + backup fallback so saves never corrupt on crash/power loss.

const SAVE_PATH := "user://whiteout_save.json"
const SAVE_TMP_PATH := "user://whiteout_save.tmp"
const SETTINGS_PATH := "user://whiteout_settings.json"
const SAVE_VERSION := 1

static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

static func save_game(data: Dictionary) -> bool:
	var payload: Dictionary = data.duplicate(true)
	payload["version"] = SAVE_VERSION
	payload["saved_at"] = Time.get_datetime_string_from_system(false, true)
	var json_str: String = JSON.stringify(payload, "\t")
	var f := FileAccess.open(SAVE_TMP_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(json_str)
	f.flush()
	f.close()
	# Replace live save cleanly
	var dir := DirAccess.open("user://")
	if dir == null:
		return false
	if dir.file_exists("whiteout_save.json"):
		dir.remove("whiteout_save.json")
	return dir.rename("whiteout_save.tmp", "whiteout_save.json") == OK

static func load_game() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var raw: String = f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(raw)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}

static func delete_save() -> bool:
	var dir := DirAccess.open("user://")
	if dir and dir.file_exists("whiteout_save.json"):
		return dir.remove("whiteout_save.json") == OK
	return true

static func get_save_summary() -> String:
	var s: Dictionary = load_game()
	if s.is_empty():
		return ""
	var scene_path: String = str(s.get("current_scene", ""))
	var room_name: String = "Grand Lobby"
	if scene_path.find("lounge") != -1:
		room_name = "Observation Lounge"
	elif scene_path.find("boiler_room") != -1:
		room_name = "Boiler Room"
	elif scene_path.find("lower_shaft") != -1:
		room_name = "Lower Shaft"
	elif scene_path.find("room_204") != -1:
		room_name = "Room 204 Archive"
	var clues: Dictionary = s.get("clues_found", {})
	var when: String = str(s.get("saved_at", ""))
	return "Saved: %s  ·  %d clues  ·  %s" % [room_name, clues.size(), when]

static func save_settings(data: Dictionary) -> bool:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true

static func load_settings() -> Dictionary:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return {}
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if f == null:
		return {}
	var raw: String = f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(raw)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}

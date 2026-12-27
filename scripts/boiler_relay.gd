extends StaticBody3D

@export var relay_index: int = 0
@export var relay_label: String = "Relay A (20 kW)"

var display_name: String = ""
var prompt_verb: String = "Flip"

func _ready() -> void:
	display_name = relay_label

func interact() -> Dictionary:
	var solved: bool = GameState.toggle_relay(relay_index)
	GameState.play_relay_sfx(solved)
	var state_str: String = "ON" if GameState.relay_states[relay_index] else "OFF"
	var kw: int = GameState.get_boiler_kw()
	var msg: String = "%s switched %s. Current auxiliary load: %d kW (Target: 55 kW)." % [relay_label, state_str, kw]
	var clue_id: String = ""
	var clue_sum: String = ""
	if solved:
		GameState.record_clue("hatch_grease", "Hidden Lower Shaft Hatch is locked at 55 kW load; fresh grease marks the wheel.")
		msg = "55 kW — EXACT LOAD! The steel conduits roar to life and the status lamp above the Lower Shaft Hatch flips from red to green."
		clue_id = "breaker_unlocked"
		clue_sum = "Balanced boiler relays to 55 kW, powering open the Lower Shaft Hatch."
	return {
		"speaker": "Breaker Panel",
		"text": msg,
		"clue_id": clue_id,
		"clue_summary": clue_sum,
		"target_scene": "",
		"target_spawn": ""
	}

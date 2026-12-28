extends StaticBody3D

@export var relay_index: int = 0
@export var relay_label: String = "Relay A (20 kW)"

var display_name: String = ""
var prompt_verb: String = "Flip"

func _ready() -> void:
	display_name = relay_label

func interact() -> Dictionary:
	# Step 1: Relay panel starts sealed by a braided steel lock-tie (cut with wire_cutters!)
	if not GameState.relay_seal_cut:
		if GameState.selected_item == "wire_cutters":
			GameState.relay_seal_cut = true
			GameState.consume_item("wire_cutters")
			GameState.play_use_sfx()
			WorldFX.spawn_sparks(self, Vector3(-0.08, 0.05, 0.0))
			GameState.emit_signal("boiler_relays_changed")
			return {
				"speaker": "Breaker Panel",
				"text": "SNIP! Your Insulated Cutters slice straight through the steel lock-tie. All three breaker levers are now free to flip!",
				"clue_id": "",
				"clue_summary": "",
				"target_scene": "",
				"target_spawn": ""
			}
		GameState.play_error_sfx()
		var seal_msg := "A braided steel lock-tie holds the breaker levers shut."
		if GameState.has_item("wire_cutters"):
			seal_msg += " Select the Cutters in your inventory and tap the breaker panel to snip it!"
		else:
			seal_msg += " Grab the Insulated Wire Cutters from Soren's workbench in the south-east corner."
		return {
			"speaker": "Sealed Breaker Panel",
			"text": seal_msg,
			"clue_id": "",
			"clue_summary": "",
			"target_scene": "",
			"target_spawn": ""
		}

	# Step 2: Relay B (35 kW) needs the Spare 35A Fuse from Dr. Lind's satchel!
	if relay_index == 1 and not GameState.relay_b_fuse_installed:
		if GameState.selected_item == "fuse_35a":
			GameState.relay_b_fuse_installed = true
			GameState.consume_item("fuse_35a")
			GameState.play_use_sfx()
			WorldFX.attach_fuse_mesh(self)
			WorldFX.spawn_sparks(self, Vector3(-0.08, -0.10, 0.0))
			GameState.emit_signal("boiler_relays_changed")
			return {
				"speaker": "Relay B (35 kW)",
				"text": "CLICK! The Spare 35A Fuse snaps cleanly into Relay B's blown socket. Tap Relay B again to flip it ON and reach 55 kW!",
				"clue_id": "",
				"clue_summary": "",
				"target_scene": "",
				"target_spawn": ""
			}
		GameState.play_error_sfx()
		var fuse_msg := "Relay B (35 kW) has a blown glass fuse! The socket is empty."
		if GameState.has_item("fuse_35a"):
			fuse_msg += " Select the 35A Fuse in your inventory and tap Relay B to install it!"
		else:
			fuse_msg += " Search Dr. Lind's Leather Satchel upstairs in the Observation Lounge for a spare 35A Fuse."
		return {
			"speaker": "Relay B — Blown Fuse",
			"text": fuse_msg,
			"clue_id": "",
			"clue_summary": "",
			"target_scene": "",
			"target_spawn": ""
		}

	var solved: bool = GameState.toggle_relay(relay_index)
	GameState.play_relay_sfx(solved)
	var state_str: String = "ON" if GameState.relay_states[relay_index] else "OFF"
	var kw: int = GameState.get_boiler_kw()
	var msg: String = "%s switched %s. Current auxiliary load: %d kW (Target: 55 kW)." % [relay_label, state_str, kw]
	var clue_id: String = ""
	var clue_sum: String = ""
	if solved:
		GameState.record_clue("hatch_grease", "Hidden Lower Shaft Hatch is locked at 55 kW load; fresh grease marks the wheel.")
		msg = "55 kW — EXACT LOAD! The steel conduits roar to life and the status lamp above the Lower Shaft Hatch flips green. Now attach the Iron Valve Wheel to crank it open!"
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

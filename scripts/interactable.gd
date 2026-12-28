extends StaticBody3D

@export var display_name: String = "Object"
@export var prompt_verb: String = "Inspect"
@export var speaker: String = "Tobi (Officer)"
@export_multiline var dialogue_text: String = "Nothing unusual here."
@export var grants_clue_id: String = ""
@export var clue_summary: String = ""
@export var target_scene: String = ""
@export var target_spawn: String = ""

var interacted := false

func interact() -> Dictionary:
	interacted = true

	# 1. Boiler Room Door (Lobby): Requires Brass Service Key from Guest Ledger!
	if name == "BasementDoor" and target_scene.find("boiler_room") != -1:
		if not GameState.boiler_door_unlocked:
			if GameState.selected_item == "brass_key":
				GameState.boiler_door_unlocked = true
				GameState.consume_item("brass_key")
				GameState.play_use_sfx()
				WorldFX.play_key_turn_fx(self)
				return {
					"speaker": "Boiler Room Door",
					"text": "The Brass Key turns smoothly in the heavy deadbolt! The door to the Boiler Room unlocks. Tap the door again to swing it open and enter.",
					"clue_id": "",
					"clue_summary": "",
					"target_scene": "",
					"target_spawn": ""
				}
			GameState.play_error_sfx()
			var hint := "The Boiler Room door is locked tight."
			if GameState.has_item("brass_key"):
				hint = "The door is locked! Tap the Brass Key in your inventory at the bottom, then tap the door to unlock it."
			else:
				hint = "The Boiler Room door is locked. Check the Guest Ledger on Nadia's desk for a spare Brass Key."
			return {
				"speaker": "Locked Door",
				"text": hint,
				"clue_id": "",
				"clue_summary": "",
				"target_scene": "",
				"target_spawn": ""
			}

	# 2. Rotary PA Intercom (Lounge): Insert Elena's Camera SD Card!
	if name == "IntercomBox":
		var base_txt := dialogue_text
		if not GameState.intercom_sd_inserted:
			if GameState.selected_item == "sd_card":
				GameState.intercom_sd_inserted = true
				GameState.consume_item("sd_card")
				GameState.play_use_sfx()
				return {
					"speaker": "PA Terminal · SD Playback",
					"text": "You slot Elena's SD Card into the side reader! A hidden audio-photo log plays: Dr. Lind calling the lower station at 22:18 — 'Freight #4 cleared. Erase Maya's shaft drive before dawn!'",
					"clue_id": grants_clue_id,
					"clue_summary": "SD Card playback exposed Dr. Lind ordering Maya's shaft drive erased at 22:18!",
					"doc_key": "IntercomBox",
					"target_scene": "",
					"target_spawn": ""
				}
			elif GameState.has_item("sd_card"):
				base_txt += "\n\n[Tip: Select the SD Card in your inventory & tap this intercom to play Elena's hidden recording!]"
			else:
				base_txt += "\n\n(There's an empty SD Card reader slot on the side — maybe Elena Morales has a card.)"
			return {
				"speaker": speaker,
				"text": base_txt,
				"clue_id": grants_clue_id,
				"clue_summary": clue_summary,
				"target_scene": "",
				"target_spawn": ""
			}

	# 3. Item Pickups attached to existing clues (zero broken scenes!)
	var extra_note := ""
	var grant_item := ""
	if name == "GuestLedger" and not GameState.items_ever_picked.has("brass_key"):
		grant_item = "brass_key"
		extra_note = "\n\n[ITEM FOUND: Brass Key — added to your Inventory! Use it on the Boiler Room door.]"
	elif name == "LindSatchel" and not GameState.items_ever_picked.has("fuse_35a"):
		grant_item = "fuse_35a"
		extra_note = "\n\n[ITEM FOUND: 35A Fuse — added to your Inventory! Place it into Relay B in the Boiler Room.]"
	elif name == "WireCutters" and not GameState.items_ever_picked.has("wire_cutters"):
		grant_item = "wire_cutters"
		extra_note = "\n\n[ITEM FOUND: Insulated Cutters — added to your Inventory! Use them on the sealed Relay Box.]"
	elif name == "DieselGenerator" and not GameState.items_ever_picked.has("valve_wheel"):
		grant_item = "valve_wheel"
		extra_note = "\n\n[ITEM FOUND: Iron Valve Wheel — added to your Inventory! Attach it to the Lower Shaft Hatch once powered.]"
	# Act II Lower Shaft Pickups
	elif name == "WinchMachinery" and not GameState.items_ever_picked.has("torch_shell"):
		grant_item = "torch_shell"
		extra_note = "\n\n[ITEM FOUND: UV Shell — combine with UV Cell to craft a UV Lamp!]"
	elif name == "JunctionPanel" and not GameState.items_ever_picked.has("key_shaft"):
		grant_item = "key_shaft"
		extra_note = "\n\n[ITEM FOUND: Key Shaft — combine with the broken Key Head to repair the 204 Key!]"
	elif name == "HiddenCompartment" and not GameState.items_ever_picked.has("key_head"):
		grant_item = "key_head"
		extra_note = "\n\n[ITEM FOUND: Key Head (204) — combine with Key Shaft in your Inventory!]"
	elif name == "SupplyCrate":
		if not GameState.items_ever_picked.has("uv_battery"):
			GameState.add_item("uv_battery")
			extra_note += "\n\n[ITEM FOUND: UV Cell — combine with UV Shell!]"
		if not GameState.items_ever_picked.has("tape_reel_a"):
			GameState.add_item("tape_reel_a")
			extra_note += "\n[ITEM FOUND: Tape A — find Tape B in Room 204 Archive!]"

	# 3b. Room 204 Maintenance Door (Lower Shaft): Needs crafted archive_key!
	if name == "Room204Door":
		if not bool(GameState.unlocked_locations.get("room_204", false)):
			if GameState.selected_item == "archive_key":
				GameState.unlocked_locations["room_204"] = true
				GameState.consume_item("archive_key")
				GameState.play_use_sfx()
				WorldFX.play_key_turn_fx(self)
				GameState.auto_save()
				return {
					"speaker": "Room 204 Door",
					"text": "The repaired 204 Key turns with a heavy clunk! The teal bulkhead to the Radio Archive unlocks.",
					"clue_id": "",
					"clue_summary": "",
					"target_scene": "",
					"target_spawn": ""
				}
			GameState.play_error_sfx()
			var rhint := "This reinforced door is marked '204 — RADIO ARCHIVE'. It's locked."
			if GameState.has_item("archive_key"):
				rhint = "Select the crafted 204 Key in your Inventory, then tap this door!"
			else:
				rhint = "Locked. Find BOTH broken halves (Splice Box + Loose Wall Panel) and Combine them into the 204 Key!"
			return {
				"speaker": "Locked Archive Door",
				"text": rhint,
				"clue_id": "",
				"clue_summary": "",
				"target_scene": "",
				"target_spawn": ""
			}
		if not ResourceLoader.exists("res://scenes/room_204.tscn"):
			return {
				"speaker": "Room 204 Radio Archive",
				"text": "The teal door unlocks and swings ajar — Phase 4 will add the full Room 204 Radio Archive behind it!",
				"clue_id": "",
				"clue_summary": "",
				"target_scene": "",
				"target_spawn": ""
			}

	# 3c. Room 204 Radio Archive — 6 Act II interactive puzzles!
	if name == "ArchiveDeskDrawer":
		if GameState.solved_puzzles.get("drawer", false):
			return {"speaker": display_name, "text": "Already searched — Pattern Card: Moon · Signal · Peak · Reel. Frequency: 104.2 MHz.", "clue_id": "", "clue_summary": "", "target_scene": "", "target_spawn": ""}
		return {"puzzle_id": "drawer", "speaker": display_name, "text": "", "clue_id": "", "clue_summary": "", "target_scene": "", "target_spawn": ""}
	if name == "CipherJournal":
		if GameState.solved_puzzles.get("cipher", false):
			return {"speaker": display_name, "text": "Decoded keyword: 'SHAFT'. Carrier frequency: 104.2 MHz.", "clue_id": "", "clue_summary": "", "target_scene": "", "target_spawn": ""}
		if GameState.selected_item == "uv_flashlight":
			GameState.story_decisions["uv_cipher_seen"] = true
			GameState.auto_save()
		return {"puzzle_id": "cipher", "speaker": display_name, "text": "", "clue_id": "", "clue_summary": "", "target_scene": "", "target_spawn": ""}
	if name == "ArchiveSafe":
		if GameState.solved_puzzles.get("safe", false):
			return {"speaker": display_name, "text": "Already unlocked (22:18) — you recovered Tape B and Lind's signed manifest.", "clue_id": "", "clue_summary": "", "target_scene": "", "target_spawn": ""}
		return {"puzzle_id": "safe", "speaker": display_name, "text": "", "clue_id": "", "clue_summary": "", "target_scene": "", "target_spawn": ""}
	if name == "SymbolCabinet":
		if GameState.solved_puzzles.get("symbols", false):
			return {"speaker": display_name, "text": "Classified dossier unlocked: Nadia kept the hatch wheel hidden to protect Maya from Dr. Lind.", "clue_id": "", "clue_summary": "", "target_scene": "", "target_spawn": ""}
		return {"puzzle_id": "symbols", "speaker": display_name, "text": "", "clue_id": "", "clue_summary": "", "target_scene": "", "target_spawn": ""}
	if name == "RadioTuner":
		if GameState.solved_puzzles.get("radio", false):
			return {"speaker": display_name, "text": "Signal locked at 104.2 MHz — Maya's beacon confirms she survived the blackout.", "clue_id": "", "clue_summary": "", "target_scene": "", "target_spawn": ""}
		return {"puzzle_id": "radio", "speaker": display_name, "text": "", "clue_id": "", "clue_summary": "", "target_scene": "", "target_spawn": ""}
	if name == "TapeDeck":
		if GameState.solved_puzzles.get("audio", false):
			return {"speaker": display_name, "text": "Full 22:18 tape reconstructed: Lind orchestrated Freight #4; Soren stalled the tram to stop him!", "clue_id": "", "clue_summary": "", "target_scene": "", "target_spawn": ""}
		if not GameState.has_item("restored_reel") and not bool(GameState.story_decisions.get("reel_loaded", false)):
			if GameState.selected_item == "restored_reel":
				GameState.consume_item("restored_reel")
				GameState.story_decisions["reel_loaded"] = true
				GameState.play_use_sfx()
				GameState.auto_save()
			else:
				GameState.play_error_sfx()
				var th := "The tape deck needs Maya's Full 22:18 Reel!"
				if GameState.has_item("restored_reel"):
					th += " Select Full Reel in your Inventory and tap the Tape Deck."
				else:
					th += " Combine Tape A (Lower Shaft crate) + Tape B (Room 204 Safe)."
				return {"speaker": "Tape Deck", "text": th, "clue_id": "", "clue_summary": "", "target_scene": "", "target_spawn": ""}
		return {"puzzle_id": "audio", "speaker": display_name, "text": "", "clue_id": "", "clue_summary": "", "target_scene": "", "target_spawn": ""}
	if name == "FinalCaseBoard":
		return {"open_accusation": true, "speaker": "Final Case Board", "text": "Review your clues, connect contradictions on the Clue Board, and make your final accusation.", "clue_id": "", "clue_summary": "", "target_scene": "", "target_spawn": ""}

	# 4. Lower Shaft Hatch (Boiler Room): Needs 55 kW + Iron Valve Wheel!
	if name == "ShaftHatch" and GameState.boiler_power_balanced:
		if not GameState.hatch_wheel_attached:
			if GameState.selected_item == "valve_wheel":
				GameState.hatch_wheel_attached = true
				GameState.consume_item("valve_wheel")
				GameState.play_use_sfx()
				return {
					"speaker": "Lower Shaft Hatch",
					"text": "You bolt the Iron Valve Wheel onto the greased spindle and crank it open! The heavy steel hatch groans wide, revealing rungs descending into Maya's sealed monitoring shaft.",
					"clue_id": "hatch_opened",
					"clue_summary": "Attached the Iron Valve Wheel and opened the Lower Shaft Hatch!",
					"anim_hatch": self,
					"target_scene": "",
					"target_spawn": ""
				}
			GameState.play_error_sfx()
			var whent := "The magnetic lock is GREEN (55 kW), but the crank wheel is missing!"
			if GameState.has_item("valve_wheel"):
				whent += " Select the Iron Valve Wheel in your inventory and tap the hatch!"
			else:
				whent += " Check beside the Diesel Generator on the west wall for the spare Valve Wheel."
			return {
				"speaker": "Lower Shaft Hatch",
				"text": whent,
				"clue_id": grants_clue_id if not GameState.clues_found.has("hatch_grease") else "",
				"clue_summary": "Hidden Lower Shaft Hatch is unlocked at 55 kW; missing its Iron Valve Wheel.",
				"target_scene": "",
				"target_spawn": ""
			}

	if grant_item != "":
		GameState.add_item(grant_item)

	var doc_key := ""
	if name in ["GuestLedger", "SurveyBinder", "MayaClipboard", "DieselGenerator", "ShaftLogbook"]:
		doc_key = name
	elif name == "IntercomBox" and GameState.intercom_sd_inserted:
		doc_key = "IntercomBox"

	return {
		"speaker": speaker,
		"text": dialogue_text + extra_note,
		"clue_id": grants_clue_id,
		"clue_summary": clue_summary,
		"doc_key": doc_key,
		"target_scene": target_scene,
		"target_spawn": target_spawn
	}

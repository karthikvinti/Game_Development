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
	if name in ["GuestLedger", "SurveyBinder", "MayaClipboard", "DieselGenerator"]:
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

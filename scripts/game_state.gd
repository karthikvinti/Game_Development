extends Node

var clues_found: Dictionary = {}
var visited_rooms: Dictionary = {}
var pending_spawn: String = ""

# Persistent Settings (live-editable from the in-game Settings menu!)
var look_sensitivity_scale: float = 1.0
var joystick_scale: float = 1.0 # 0.78=Normal, 1.0=Large (default), 1.22=XL
var graphics_quality: String = "medium" # "low", "medium", "high"
var show_npc_names: bool = true
var flashlight_default_on: bool = false # Flashlight OFF by default!
var third_person_view: bool = true
var audio_muted: bool = false

# Boiler Room breaker-balance puzzle state (A=20kW, B=35kW, C=15kW; target=55kW)
var relay_states: Array[bool] = [false, false, true]
var boiler_power_balanced: bool = false

# First-time interactive onboarding state
var tutorial_walk_done: bool = false
var tutorial_look_done: bool = false
var tutorial_talk_done: bool = false
var act1_ending_shown: bool = false

# Ghost Case-style Inventory & Place-on-Object Puzzle State
var inventory: Array[String] = []
var items_ever_picked: Dictionary = {}
var selected_item: String = ""
var combine_mode: bool = false

var boiler_door_unlocked: bool = false
var intercom_sd_inserted: bool = false
var relay_seal_cut: bool = false
var relay_b_fuse_installed: bool = false
var hatch_wheel_attached: bool = false

# Act II extensible progression state (persisted cleanly via SaveSystem!)
var current_scene_path: String = "res://scenes/lobby.tscn"
var solved_puzzles: Dictionary = {}
var dialogue_progress: Dictionary = {}
var story_decisions: Dictionary = {}
var unlocked_locations: Dictionary = {"lobby": true, "lounge": true}
var clue_connections: Array = []
var auto_save_enabled: bool = true

const ITEM_DEFS := {
	"brass_key": {
		"name": "Brass Key", "tag": "Key",
		"icon": "res://assets/art/items/brass_key.png",
		"desc": "A tarnished master key tucked inside the Guest Ledger. Tagged 'BOILER CORRIDOR'."
	},
	"sd_card": {
		"name": "SD Card", "tag": "Evidence",
		"icon": "res://assets/art/items/sd_card.png",
		"desc": "Elena's camera memory card containing a backup audio recording from 22:18."
	},
	"fuse_35a": {
		"name": "35A Fuse", "tag": "Tool",
		"icon": "res://assets/art/items/fuse_35a.png",
		"desc": "Heavy ceramic-and-glass 35-amp spare fuse from Dr. Lind's leather satchel."
	},
	"wire_cutters": {
		"name": "Cutters", "tag": "Tool",
		"icon": "res://assets/art/items/wire_cutters.png",
		"desc": "Insulated steel cutters stained with braided wire flecks and orange fabric fiber."
	},
	"valve_wheel": {
		"name": "Valve Wheel", "tag": "Tool",
		"icon": "res://assets/art/items/valve_wheel.png",
		"desc": "Red iron bulkhead wheel matching the greased spindle on the Lower Shaft Hatch."
	},
	# Act II Items & Crafted Combinations
	"torch_shell": {
		"name": "UV Shell", "tag": "Part",
		"icon": "res://assets/art/items/torch_shell.png",
		"desc": "A rugged ultraviolet lamp casing found inside the Lower Shaft. Missing its battery cell."
	},
	"uv_battery": {
		"name": "UV Cell", "tag": "Part",
		"icon": "res://assets/art/items/uv_battery.png",
		"desc": "A high-charge violet battery cell sealed in a waterproof pouch."
	},
	"uv_flashlight": {
		"name": "UV Lamp", "tag": "Crafted Tool",
		"icon": "res://assets/art/items/uv_flashlight.png",
		"desc": "Working UV inspection lamp! Reveals invisible ink ciphers hidden inside the Archive."
	},
	"key_shaft": {
		"name": "Key Shaft", "tag": "Part",
		"icon": "res://assets/art/items/key_shaft.png",
		"desc": "The notched lower half of a teal-painted Room 204 security key."
	},
	"key_head": {
		"name": "Key Head", "tag": "Part",
		"icon": "res://assets/art/items/key_head.png",
		"desc": "The bow of a broken security key stamped '204'."
	},
	"archive_key": {
		"name": "204 Key", "tag": "Crafted Key",
		"icon": "res://assets/art/items/archive_key.png",
		"desc": "Repaired security key stamped '204' — unlocks the maintenance door to Room 204 Radio Archive."
	},
	"tape_reel_a": {
		"name": "Tape A", "tag": "Evidence",
		"icon": "res://assets/art/items/tape_reel_a.png",
		"desc": "First half of Maya's torn 22:18 emergency reel recovered beneath the shaft winch."
	},
	"tape_reel_b": {
		"name": "Tape B", "tag": "Evidence",
		"icon": "res://assets/art/items/tape_reel_b.png",
		"desc": "Second half of Maya's 22:18 reel locked inside the Radio Archive cabinet."
	},
	"restored_reel": {
		"name": "Full Reel", "tag": "Crafted Evidence",
		"icon": "res://assets/art/items/restored_reel.png",
		"desc": "Spliced 22:18 backup reel — ready to reconstruct on Room 204's audio desk!"
	},
}

const COMBINE_RECIPES := [
	{"a": "torch_shell", "b": "uv_battery", "result": "uv_flashlight", "msg": "Crafted UV Lamp! Now you can reveal hidden ink clues."},
	{"a": "key_shaft",   "b": "key_head",   "result": "archive_key",   "msg": "Repaired Room 204 Key! Unlocks the Radio Archive door."},
	{"a": "tape_reel_a", "b": "tape_reel_b","result": "restored_reel", "msg": "Spliced Maya's Full 22:18 Reel!"},
]

# Per-room clue catalog (18 total) with spoiler-free hints for Notes
const ROOM_CLUE_INFO := {
	"LOBBY": [
		{"id": "nadia_warning", "label": "Nadia Novak", "hint": "Talk to the caretaker behind the reception desk."},
		{"id": "guest_ledger", "label": "Guest Ledger", "hint": "Check the open logbook on the reception counter."},
		{"id": "lobby_clock", "label": "Frozen Clock (22:18)", "hint": "Look up at the wall clock behind the desk."},
	],
	"LOUNGE": [
		{"id": "snow_report", "label": "Glaciology Survey Binder", "hint": "Inspect the binder on the center coffee table."},
		{"id": "stove_ashes", "label": "Cast-Iron Woodstove", "hint": "Inspect the glowing woodstove near the east wall."},
		{"id": "lind_satchel", "label": "Leather Sample Satchel", "hint": "Check the satchel on the floor near Dr. Lind."},
		{"id": "lounge_intercom", "label": "Rotary PA Intercom", "hint": "Check the intercom box on the south-east wall."},
		{"id": "cliff_view", "label": "Cliffside Storm Window", "hint": "Look out the frosted north-west panoramic window."},
		{"id": "lind_alibi", "label": "Dr. Henrik Lind", "hint": "Question Dr. Lind standing near the woodstove."},
		{"id": "camera_sd", "label": "Elena Morales", "hint": "Speak with Elena the photographer by the window."},
	],
	"BOILER": [
		{"id": "boiler_clock", "label": "Boiler Utility Clock", "hint": "Look up at the stopped clock on the north wall."},
		{"id": "hatch_grease", "label": "Lower Shaft Hatch", "hint": "Inspect the locked hatch (or balance relays to 55 kW)."},
		{"id": "breaker_formula", "label": "Generator Load Plaque", "hint": "Inspect the diesel generator on the west side."},
		{"id": "wire_cutters", "label": "Insulated Wire Cutters", "hint": "Check the workbench tools in the south-east corner."},
		{"id": "pa_relay_note", "label": "Service Clipboard", "hint": "Read the clipboard next to the wire cutters."},
		{"id": "soren_confession", "label": "Soren Takahashi", "hint": "Question the technician standing near the relays."},
		{"id": "breaker_unlocked", "label": "55 kW Breaker Balance", "hint": "Flip East-wall relays A (20) + B (35) ON, C (15) OFF."},
		{"id": "hatch_opened", "label": "Opened Shaft Hatch", "hint": "Open the Lower Shaft Hatch after it turns green."},
	],
	"SHAFT": [
		{"id": "shaft_winch", "label": "Broken Winch Machinery", "hint": "Inspect the rusted cable drum on the west side."},
		{"id": "shaft_splice", "label": "Suspicious Splice Box", "hint": "Check the electrical box on the east wall."},
		{"id": "maya_coat_note", "label": "Maya's Equipment Crate", "hint": "Search the wooden crate in the south-west corner."},
		{"id": "shaft_stash", "label": "Loose Wall Panel", "hint": "Open the hidden plate on the south-east pipe wall."},
		{"id": "shaft_logbook", "label": "Underground Logbook", "hint": "Read the water-stained logbook on the workbench."},
	],
	"ARCHIVE": [
		{"id": "drawer_notes", "label": "Archive Desk Drawer", "hint": "Search the desk drawer on the west wall for 4 hidden clues."},
		{"id": "cipher_204", "label": "Coded Archive Journal", "hint": "Decode 'VKDIW' using Caesar shift -3 on the radio desk."},
		{"id": "safe_manifest", "label": "Archive Wall Safe", "hint": "Unlock the east wall safe with the clock code (2218)."},
		{"id": "classified_dossier", "label": "Symbol Cabinet", "hint": "Match Moon · Signal · Peak · Reel on the east cabinet."},
		{"id": "radio_1042", "label": "Shortwave Radio Tuner", "hint": "Tune the radio dial precisely to 104.2 MHz."},
		{"id": "maya_full_tape", "label": "22:18 Reconstructed Tape", "hint": "Combine Tape A + Tape B, load Tape Deck & order clips."},
	],
}

const SUSPECT_INFO := [
	{
		"key": "nadia",
		"name": "Nadia Novak",
		"role": "Hotel Caretaker · Grand Lobby",
		"clue_id": "nadia_warning",
		"alibi": "Says the power cut hit at 22:18 during the storm and warns someone tampered with the Lower Shaft.",
	},
	{
		"key": "lind",
		"name": "Dr. Henrik Lind",
		"role": "Alpine Hydrologist · Lounge",
		"clue_id": "lind_alibi",
		"alibi": "Claims he stayed by the woodstove all night, though his satchel and Elena's photo suggest otherwise.",
	},
	{
		"key": "elena",
		"name": "Elena Morales",
		"role": "Photographer · Lounge",
		"clue_id": "camera_sd",
		"alibi": "Spotted Dr. Lind passing a sealed steel case to a courier three nights before Maya vanished.",
	},
	{
		"key": "soren",
		"name": "Soren Takahashi",
		"role": "Cable-Car Technician · Boiler Room",
		"clue_id": "soren_confession",
		"alibi": "Knows the generator circuit inside out; points toward the 55 kW mag-lock on the Lower Shaft Hatch.",
	},
]

const TOTAL_CLUES: int = 29

signal clue_added(clue_id: String, summary: String)
signal boiler_relays_changed()
signal settings_changed()
signal tutorial_updated()
signal inventory_changed()
signal selection_changed()

var _sfx_player: AudioStreamPlayer = null

func _ready() -> void:
	if is_mobile():
		graphics_quality = "medium"
	else:
		graphics_quality = "high"
	_load_persisted_settings()
	apply_graphics_quality()
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "UISfxPlayer"
	_sfx_player.volume_db = -8.0
	add_child(_sfx_player)

func _load_persisted_settings() -> void:
	var s: Dictionary = SaveSystem.load_settings()
	if s.is_empty():
		return
	look_sensitivity_scale = clampf(float(s.get("look_sensitivity_scale", look_sensitivity_scale)), 0.4, 2.4)
	joystick_scale = clampf(float(s.get("joystick_scale", joystick_scale)), 0.6, 1.5)
	graphics_quality = str(s.get("graphics_quality", graphics_quality))
	show_npc_names = bool(s.get("show_npc_names", show_npc_names))
	flashlight_default_on = bool(s.get("flashlight_default_on", flashlight_default_on))
	third_person_view = bool(s.get("third_person_view", third_person_view))
	audio_muted = bool(s.get("audio_muted", audio_muted))

func save_settings_to_disk() -> void:
	SaveSystem.save_settings({
		"look_sensitivity_scale": look_sensitivity_scale,
		"joystick_scale": joystick_scale,
		"graphics_quality": graphics_quality,
		"show_npc_names": show_npc_names,
		"flashlight_default_on": flashlight_default_on,
		"third_person_view": third_person_view,
		"audio_muted": audio_muted,
	})

func serialize_state() -> Dictionary:
	var cur := get_tree().current_scene
	if cur and cur.scene_file_path.begins_with("res://scenes/") and cur.scene_file_path.find("intro.tscn") == -1:
		current_scene_path = cur.scene_file_path
	return {
		"current_scene": current_scene_path,
		"pending_spawn": pending_spawn,
		"clues_found": clues_found.duplicate(true),
		"visited_rooms": visited_rooms.duplicate(true),
		"inventory": inventory.duplicate(),
		"items_ever_picked": items_ever_picked.duplicate(true),
		"selected_item": selected_item,
		"relay_states": relay_states.duplicate(),
		"boiler_power_balanced": boiler_power_balanced,
		"boiler_door_unlocked": boiler_door_unlocked,
		"intercom_sd_inserted": intercom_sd_inserted,
		"relay_seal_cut": relay_seal_cut,
		"relay_b_fuse_installed": relay_b_fuse_installed,
		"hatch_wheel_attached": hatch_wheel_attached,
		"tutorial_walk_done": tutorial_walk_done,
		"tutorial_look_done": tutorial_look_done,
		"tutorial_talk_done": tutorial_talk_done,
		"act1_ending_shown": act1_ending_shown,
		"solved_puzzles": solved_puzzles.duplicate(true),
		"dialogue_progress": dialogue_progress.duplicate(true),
		"story_decisions": story_decisions.duplicate(true),
		"unlocked_locations": unlocked_locations.duplicate(true),
		"clue_connections": clue_connections.duplicate(true),
	}

func hydrate_state(data: Dictionary) -> bool:
	if data.is_empty():
		return false
	var sc: String = str(data.get("current_scene", "res://scenes/lobby.tscn"))
	if not ResourceLoader.exists(sc):
		sc = "res://scenes/lobby.tscn"
	current_scene_path = sc
	pending_spawn = str(data.get("pending_spawn", ""))
	clues_found = (data.get("clues_found", {}) as Dictionary).duplicate(true)
	visited_rooms = (data.get("visited_rooms", {}) as Dictionary).duplicate(true)
	inventory.clear()
	for it in data.get("inventory", []):
		var id := str(it)
		if ITEM_DEFS.has(id):
			inventory.append(id)
	items_ever_picked = (data.get("items_ever_picked", {}) as Dictionary).duplicate(true)
	selected_item = str(data.get("selected_item", ""))
	if not inventory.has(selected_item):
		selected_item = ""

	var raw_relays: Array = data.get("relay_states", [false, false, true])
	relay_states = [false, false, true]
	for i in range(min(3, raw_relays.size())):
		relay_states[i] = bool(raw_relays[i])
	boiler_power_balanced = bool(data.get("boiler_power_balanced", get_boiler_kw() == 55))

	boiler_door_unlocked = bool(data.get("boiler_door_unlocked", false))
	intercom_sd_inserted = bool(data.get("intercom_sd_inserted", false))
	relay_seal_cut = bool(data.get("relay_seal_cut", false))
	relay_b_fuse_installed = bool(data.get("relay_b_fuse_installed", false))
	hatch_wheel_attached = bool(data.get("hatch_wheel_attached", false))
	tutorial_walk_done = bool(data.get("tutorial_walk_done", false))
	tutorial_look_done = bool(data.get("tutorial_look_done", false))
	tutorial_talk_done = bool(data.get("tutorial_talk_done", false))
	act1_ending_shown = bool(data.get("act1_ending_shown", false))

	solved_puzzles = (data.get("solved_puzzles", {}) as Dictionary).duplicate(true)
	dialogue_progress = (data.get("dialogue_progress", {}) as Dictionary).duplicate(true)
	story_decisions = (data.get("story_decisions", {}) as Dictionary).duplicate(true)
	unlocked_locations = (data.get("unlocked_locations", {"lobby": true, "lounge": true}) as Dictionary).duplicate(true)
	clue_connections = (data.get("clue_connections", []) as Array).duplicate(true)

	emit_signal("boiler_relays_changed")
	emit_signal("tutorial_updated")
	emit_signal("inventory_changed")
	emit_signal("selection_changed")
	return true

func save_progress() -> bool:
	return SaveSystem.save_game(serialize_state())

func load_progress() -> bool:
	var data: Dictionary = SaveSystem.load_game()
	if data.is_empty():
		return false
	return hydrate_state(data)

func auto_save() -> void:
	if not auto_save_enabled:
		return
	var cur := get_tree().current_scene
	if cur and cur.scene_file_path != "" and cur.scene_file_path.find("intro.tscn") == -1:
		save_progress()

func play_tone(freq_start: float, freq_end: float, duration: float = 0.22, vol: float = 0.35) -> void:
	if _sfx_player == null or audio_muted:
		return
	var rate: int = 22050
	var sample_count: int = int(rate * duration)
	var gen := AudioStreamWAV.new()
	gen.format = AudioStreamWAV.FORMAT_16_BITS
	gen.mix_rate = rate
	gen.stereo = false
	var buf := PackedByteArray()
	buf.resize(sample_count * 2)
	var phase: float = 0.0
	for i in range(sample_count):
		var t: float = float(i) / float(sample_count)
		var freq: float = lerp(freq_start, freq_end, t)
		var env: float = sin(t * PI) * (1.0 - t * 0.35)
		phase += TAU * freq / float(rate)
		var s: float = (sin(phase) * 0.78 + sin(phase * 2.0) * 0.22) * env * vol
		var v: int = clampi(int(s * 32767.0), -32768, 32767)
		buf.encode_s16(i * 2, v)
	gen.data = buf
	_sfx_player.stream = gen
	_sfx_player.play()

func play_clue_sfx() -> void:
	play_tone(523.25, 783.99, 0.28, 0.36)

func play_relay_sfx(unlocked: bool = false) -> void:
	if unlocked:
		play_tone(392.0, 659.25, 0.42, 0.40)
	else:
		play_tone(210.0, 145.0, 0.09, 0.30)

func play_use_sfx() -> void:
	play_tone(440.0, 659.25, 0.24, 0.38)

func play_error_sfx() -> void:
	play_tone(175.0, 125.0, 0.14, 0.30)

func add_item(item_id: String) -> bool:
	if item_id == "" or not ITEM_DEFS.has(item_id) or items_ever_picked.has(item_id):
		return false
	items_ever_picked[item_id] = true
	inventory.append(item_id)
	play_clue_sfx()
	emit_signal("inventory_changed")
	auto_save()
	return true

func has_item(item_id: String) -> bool:
	return inventory.has(item_id)

func consume_item(item_id: String) -> void:
	var idx := inventory.find(item_id)
	if idx != -1:
		inventory.remove_at(idx)
	if selected_item == item_id:
		selected_item = ""
		emit_signal("selection_changed")
	emit_signal("inventory_changed")
	auto_save()

func select_item(item_id: String) -> void:
	if item_id == "" or selected_item == item_id:
		selected_item = ""
	elif inventory.has(item_id):
		selected_item = item_id
		play_tone(660.0, 740.0, 0.07, 0.20)
	emit_signal("selection_changed")

func get_item_name(item_id: String) -> String:
	if ITEM_DEFS.has(item_id):
		return str(ITEM_DEFS[item_id]["name"])
	return item_id

func can_item_combine(item_id: String) -> bool:
	for r in COMBINE_RECIPES:
		if r["a"] == item_id or r["b"] == item_id:
			return true
	return false

func try_combine_items(id_a: String, id_b: String) -> Dictionary:
	combine_mode = false
	if id_a == "" or id_b == "" or id_a == id_b:
		return {"ok": false, "result": "", "msg": "Pick two different items to combine."}
	for r in COMBINE_RECIPES:
		if (r["a"] == id_a and r["b"] == id_b) or (r["a"] == id_b and r["b"] == id_a):
			var res: String = str(r["result"])
			inventory.erase(id_a)
			inventory.erase(id_b)
			items_ever_picked[res] = true
			if not inventory.has(res):
				inventory.append(res)
			selected_item = res
			play_tone(392.0, 784.0, 0.34, 0.38)
			emit_signal("inventory_changed")
			emit_signal("selection_changed")
			auto_save()
			return {"ok": true, "result": res, "msg": str(r["msg"])}
	return {"ok": false, "result": "", "msg": "%s and %s don't combine." % [get_item_name(id_a), get_item_name(id_b)]}

func mark_tutorial(step: String) -> void:
	var changed := false
	if step == "walk" and not tutorial_walk_done:
		tutorial_walk_done = true
		changed = true
	elif step == "look" and not tutorial_look_done:
		tutorial_look_done = true
		changed = true
	elif step == "talk" and not tutorial_talk_done:
		tutorial_talk_done = true
		changed = true
	if changed:
		emit_signal("tutorial_updated")

func get_room_clue_progress(room_key: String) -> Vector2i:
	var list: Array = ROOM_CLUE_INFO.get(room_key, [])
	var found: int = 0
	for item in list:
		if clues_found.has(str(item["id"])):
			found += 1
	return Vector2i(found, list.size())

func get_suspects_questioned() -> int:
	var count: int = 0
	for s in SUSPECT_INFO:
		if clues_found.has(str(s["clue_id"])):
			count += 1
	return count

func reset_game() -> void:
	clues_found.clear()
	visited_rooms.clear()
	pending_spawn = ""
	relay_states = [false, false, true]
	boiler_power_balanced = false
	tutorial_walk_done = false
	tutorial_look_done = false
	tutorial_talk_done = false
	act1_ending_shown = false
	inventory.clear()
	items_ever_picked.clear()
	selected_item = ""
	boiler_door_unlocked = false
	intercom_sd_inserted = false
	relay_seal_cut = false
	relay_b_fuse_installed = false
	hatch_wheel_attached = false
	current_scene_path = "res://scenes/lobby.tscn"
	solved_puzzles.clear()
	dialogue_progress.clear()
	story_decisions.clear()
	unlocked_locations = {"lobby": true, "lounge": true}
	clue_connections.clear()
	emit_signal("boiler_relays_changed")
	emit_signal("tutorial_updated")
	emit_signal("inventory_changed")
	emit_signal("selection_changed")

func is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.get_name() == "Android" or OS.get_name() == "iOS"

func apply_graphics_quality() -> void:
	var vp := get_viewport()
	if vp:
		if graphics_quality == "low":
			vp.scaling_3d_scale = 0.58
			Engine.max_fps = 60
		elif graphics_quality == "medium":
			vp.scaling_3d_scale = 0.72
			Engine.max_fps = 60
		else:
			vp.scaling_3d_scale = 1.0
			Engine.max_fps = 0
	var cur := get_tree().current_scene
	if cur:
		optimize_scene_for_mobile(cur)

func optimize_scene_for_mobile(root: Node) -> void:
	if root == null:
		return
	var use_low: bool = (graphics_quality == "low") or (graphics_quality == "medium" and is_mobile())
	var disable_omni_shadows: bool = is_mobile() or graphics_quality != "high"
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is OmniLight3D:
			(n as OmniLight3D).shadow_enabled = not disable_omni_shadows
		elif n is SpotLight3D:
			(n as SpotLight3D).shadow_enabled = not disable_omni_shadows
		elif n is WorldEnvironment:
			var env: Environment = (n as WorldEnvironment).environment
			if env:
				env.ssao_enabled = (graphics_quality == "high" and not is_mobile())
				env.glow_enabled = (graphics_quality != "low")
		elif n is CPUParticles3D and use_low:
			var p: CPUParticles3D = n as CPUParticles3D
			if p.amount > 40:
				p.amount = max(14, int(p.amount * 0.35))
		elif n is Label3D and n.name == "NameTag":
			(n as Label3D).visible = show_npc_names
		for ch in n.get_children():
			stack.append(ch)

func notify_settings_changed() -> void:
	apply_graphics_quality()
	save_settings_to_disk()
	emit_signal("settings_changed")

func record_clue(clue_id: String, summary: String) -> bool:
	if clue_id == "" or clues_found.has(clue_id):
		return false
	clues_found[clue_id] = summary
	emit_signal("clue_added", clue_id, summary)
	auto_save()
	return true

func mark_visited(room_id: String) -> void:
	visited_rooms[room_id] = true
	auto_save()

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
	auto_save()
	return boiler_power_balanced

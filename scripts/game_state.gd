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

var boiler_door_unlocked: bool = false
var intercom_sd_inserted: bool = false
var relay_seal_cut: bool = false
var relay_b_fuse_installed: bool = false
var hatch_wheel_attached: bool = false

const ITEM_DEFS := {
	"brass_key": {"name": "Brass Key", "icon": "res://assets/art/items/brass_key.png"},
	"sd_card": {"name": "SD Card", "icon": "res://assets/art/items/sd_card.png"},
	"fuse_35a": {"name": "35A Fuse", "icon": "res://assets/art/items/fuse_35a.png"},
	"wire_cutters": {"name": "Cutters", "icon": "res://assets/art/items/wire_cutters.png"},
	"valve_wheel": {"name": "Valve Wheel", "icon": "res://assets/art/items/valve_wheel.png"},
}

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

const TOTAL_CLUES: int = 18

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
	apply_graphics_quality()
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "UISfxPlayer"
	_sfx_player.volume_db = -8.0
	add_child(_sfx_player)

func play_tone(freq_start: float, freq_end: float, duration: float = 0.22, vol: float = 0.35) -> void:
	if _sfx_player == null:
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
	emit_signal("settings_changed")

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

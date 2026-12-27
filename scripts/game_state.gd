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

signal clue_added(clue_id: String, summary: String)
signal boiler_relays_changed()
signal settings_changed()

func _ready() -> void:
	if is_mobile():
		graphics_quality = "medium"
	else:
		graphics_quality = "high"
	apply_graphics_quality()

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

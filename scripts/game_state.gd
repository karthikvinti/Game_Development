extends Node

var clues_found: Dictionary = {}
var visited_rooms: Dictionary = {}
var pending_spawn: String = ""

# Boiler Room breaker-balance puzzle state (A=20kW, B=35kW, C=15kW; target=55kW)
var relay_states: Array[bool] = [false, false, true]
var boiler_power_balanced: bool = false

signal clue_added(clue_id: String, summary: String)
signal boiler_relays_changed()

func _ready() -> void:
	# Apply automatic mobile performance profile so Android phones run silky smooth
	if is_mobile():
		get_viewport().scaling_3d_scale = 0.72
		Engine.max_fps = 60

func is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.get_name() == "Android" or OS.get_name() == "iOS"

func optimize_scene_for_mobile(root: Node) -> void:
	if not is_mobile() or root == null:
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		# OmniLight3D cubemap shadows render 6 shadow passes each — huge lag on phones!
		if n is OmniLight3D:
			(n as OmniLight3D).shadow_enabled = false
		elif n is SpotLight3D:
			(n as SpotLight3D).shadow_enabled = false
		elif n is WorldEnvironment:
			var env: Environment = (n as WorldEnvironment).environment
			if env:
				env.ssao_enabled = false
				env.glow_enabled = false
		elif n is CPUParticles3D:
			var p: CPUParticles3D = n as CPUParticles3D
			p.amount = max(12, int(p.amount * 0.28))
		for ch in n.get_children():
			stack.append(ch)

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

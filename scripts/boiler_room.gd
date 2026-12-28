extends Node3D

@onready var firebox_light: OmniLight3D = get_node_or_null("Lighting/BoilerFireLight")
@onready var hatch_light: OmniLight3D = get_node_or_null("Lighting/HatchStatusLight")
@onready var cool_light: OmniLight3D = get_node_or_null("Lighting/CoolFlickerLight")
@onready var soren_npc: Node3D = get_node_or_null("Interactables/SorenNPC")
@onready var hatch_node: StaticBody3D = get_node_or_null("Interactables/ShaftHatch")

var _t: float = 0.0
var _soren_base_y: float = 0.0

var _mat_on: StandardMaterial3D
var _mat_off: StandardMaterial3D

func _ready() -> void:
	if soren_npc:
		_soren_base_y = soren_npc.position.y

	_mat_on = StandardMaterial3D.new()
	_mat_on.albedo_color = Color(0.25, 0.95, 0.45, 1)
	_mat_on.emission_enabled = true
	_mat_on.emission = Color(0.18, 0.92, 0.38, 1)
	_mat_on.emission_energy_multiplier = 4.5

	_mat_off = StandardMaterial3D.new()
	_mat_off.albedo_color = Color(0.95, 0.22, 0.16, 1)
	_mat_off.emission_enabled = true
	_mat_off.emission = Color(0.95, 0.16, 0.12, 1)
	_mat_off.emission_energy_multiplier = 4.0

	GameState.boiler_relays_changed.connect(_sync_puzzle_visuals)
	_ensure_from_shaft_spawn()
	_sync_puzzle_visuals()

func _ensure_from_shaft_spawn() -> void:
	var sp := get_node_or_null("SpawnPoints")
	if sp and sp.get_node_or_null("FromShaft") == null:
		var m := Marker3D.new()
		m.name = "FromShaft"
		m.position = Vector3(3.35, 0.95, -3.2)
		sp.add_child(m)

func _sync_puzzle_visuals() -> void:
	var names: Array[String] = ["RelayA", "RelayB", "RelayC"]
	for i in range(3):
		var rnode: Node3D = get_node_or_null("Interactables/" + names[i])
		if rnode:
			var lever: Node3D = rnode.get_node_or_null("Lever")
			if lever:
				var target_rot: float = -0.55 if GameState.relay_states[i] else 0.55
				var tw := lever.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				tw.tween_property(lever, "rotation:z", target_rot, 0.22)
			var lamp: MeshInstance3D = rnode.get_node_or_null("Lamp")
			if lamp:
				lamp.set_surface_override_material(0, _mat_on if GameState.relay_states[i] else _mat_off)
			if i == 1 and GameState.relay_b_fuse_installed:
				WorldFX.attach_fuse_mesh(rnode)

	var solved: bool = GameState.boiler_power_balanced
	if hatch_light:
		hatch_light.light_color = Color(0.22, 0.95, 0.48, 1) if solved else Color(1.0, 0.2, 0.14, 1)
		hatch_light.light_energy = 2.8 if solved else 1.8

	if hatch_node:
		if solved and GameState.hatch_wheel_attached:
			hatch_node.display_name = "Lower Shaft (Act II)"
			hatch_node.prompt_verb = "Enter"
			hatch_node.target_scene = "res://scenes/lower_shaft.tscn"
			hatch_node.target_spawn = "FromBoiler"
			hatch_node.dialogue_text = "The heavy hatch hangs open, revealing rungs descending into the Lower Shaft."
			hatch_node.grants_clue_id = "hatch_opened"
			hatch_node.clue_summary = "Opened the Lower Shaft Hatch; grease marks confirm recent use."
		elif solved:
			hatch_node.display_name = "Lower Shaft Hatch (NEEDS WHEEL)"
			hatch_node.prompt_verb = "Use Wheel"
			hatch_node.dialogue_text = "The mag-lock is green (55 kW), but the Iron Valve Wheel is missing!"
			hatch_node.grants_clue_id = "hatch_grease"
			hatch_node.clue_summary = "Hidden Lower Shaft Hatch is unlocked at 55 kW load; missing its Iron Valve Wheel."
		else:
			hatch_node.display_name = "Lower Shaft Hatch (LOCKED)"
			hatch_node.prompt_verb = "Inspect"
			hatch_node.dialogue_text = "A heavy riveted bulkhead hatch hidden behind the boiler pipes. The red lock light glows dimly—balance the East-wall breaker panel to exactly 55 kW to release the mag-lock."

func _process(delta: float) -> void:
	_t += delta

	# Warm pulsing boiler firebox glow
	if firebox_light:
		var pulse: float = sin(_t * 6.8) * 0.35 + sin(_t * 17.2) * 0.22
		firebox_light.light_energy = max(1.9, 3.2 + pulse)

	# Subtle fluorescent hum / occasional cold flicker near tunnel hatch
	if cool_light:
		var f: float = sin(_t * 23.0) * sin(_t * 3.7)
		cool_light.light_energy = 0.7 if f > 0.88 else 2.2

	# Gentle breathing idle motion for Soren Takahashi
	if soren_npc:
		soren_npc.position.y = _soren_base_y + sin(_t * 1.85 + 0.6) * 0.011

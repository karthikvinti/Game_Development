extends Node3D

# Lower Shaft (Act II — Location 1)
# Dark underground industrial tunnel beneath Kestrel Ridge Station.
# Features flickering worklamp, subtle steam particles, broken winch, electrical
# splice box, rusted supply crate, hidden wall compartment, and Room 204 door.

@onready var work_light: OmniLight3D = get_node_or_null("Lighting/WorkLamp")
@onready var door_light: OmniLight3D = get_node_or_null("Lighting/Door204Light")
@onready var door_204: StaticBody3D = get_node_or_null("Interactables/Room204Door")

var _t: float = 0.0
var _drip_timer: float = 4.2

func _ready() -> void:
	GameState.unlocked_locations["lower_shaft"] = true
	GameState.optimize_scene_for_mobile(self)
	_sync_door_visuals()
	GameState.inventory_changed.connect(_sync_door_visuals)

func _sync_door_visuals() -> void:
	var unlocked: bool = bool(GameState.unlocked_locations.get("room_204", false))
	if door_light:
		door_light.light_color = Color(0.28, 0.96, 0.62, 1.0) if unlocked else Color(0.96, 0.34, 0.24, 1.0)
		door_light.light_energy = 2.6 if unlocked else 1.8
	if door_204:
		if unlocked:
			door_204.display_name = "Room 204 Radio Archive"
			door_204.prompt_verb = "Enter"
			door_204.target_scene = "res://scenes/room_204.tscn"
			door_204.target_spawn = "FromShaft"
		else:
			door_204.display_name = "Room 204 Door (LOCKED)"
			door_204.prompt_verb = "Unlock"
			door_204.target_scene = ""

func _process(delta: float) -> void:
	_t += delta
	if work_light:
		var fl: float = sin(_t * 19.0) * sin(_t * 2.9)
		work_light.light_energy = 1.05 if fl > 0.86 else 2.55

	# Subtle atmospheric underground water-drip audio cue
	_drip_timer -= delta
	if _drip_timer <= 0.0:
		_drip_timer = randf_range(3.8, 7.5)
		GameState.play_tone(1180.0, 620.0, 0.06, 0.09)

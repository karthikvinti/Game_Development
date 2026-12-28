extends Node3D

# Room 204 Radio Archive (Act II — Location 2)
# Abandoned alpine radio room containing all 6 Act II puzzles & final revelation.

@onready var radio_light: OmniLight3D = get_node_or_null("Lighting/RadioGlow")
var _t: float = 0.0

func _ready() -> void:
	GameState.unlocked_locations["room_204"] = true
	GameState.optimize_scene_for_mobile(self)

func _process(delta: float) -> void:
	_t += delta
	if radio_light:
		radio_light.light_energy = 2.0 + sin(_t * 4.2) * 0.42

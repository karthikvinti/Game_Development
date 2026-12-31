extends Node3D

# Room 204 Radio Archive (Act II — Location 2)
# Abandoned alpine radio room containing all 6 Act II puzzles & final revelation.
# Maya appears live here after unlocking the Secret Ending ("Dawn at Station 9")!

@onready var radio_light: OmniLight3D = get_node_or_null("Lighting/RadioGlow")
@onready var maya_npc: Node3D = get_node_or_null("Interactables/MayaNPC")
var _t: float = 0.0

func _ready() -> void:
	GameState.unlocked_locations["room_204"] = true
	GameState.optimize_scene_for_mobile(self)
	_sync_maya_visibility()
	var hud := get_node_or_null("HUD")
	if hud:
		var ac = hud.get("_accusation_ui")
		if ac and ac.has_signal("secret_ending_unlocked"):
			ac.secret_ending_unlocked.connect(_sync_maya_visibility)

func _sync_maya_visibility() -> void:
	if maya_npc == null:
		return
	var unlocked: bool = (str(GameState.story_decisions.get("ending_id", "")) == "secret")
	maya_npc.visible = unlocked
	var col := maya_npc.get_node_or_null("Col") as CollisionShape3D
	if col:
		col.disabled = not unlocked

func _process(delta: float) -> void:
	_t += delta
	if radio_light:
		radio_light.light_energy = 2.0 + sin(_t * 4.2) * 0.42

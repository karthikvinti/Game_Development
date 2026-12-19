extends Node3D

@export var fire_base_energy: float = 3.6
@export var fire_flicker_amp: float = 0.85

@onready var stove_light: OmniLight3D = get_node_or_null("Lighting/StoveFireLight")
@onready var beacon_light: OmniLight3D = get_node_or_null("ExteriorFX/BeaconGlowLight")
@onready var pendant_n_light: OmniLight3D = get_node_or_null("Lighting/PendantLightNorth")
@onready var pendant_s_light: OmniLight3D = get_node_or_null("Lighting/PendantLightSouth")
@onready var lind_npc: Node3D = get_node_or_null("Interactables/HenrikLindNPC")
@onready var elena_npc: Node3D = get_node_or_null("Interactables/ElenaNPC")

var t: float = 0.0
var _pendant_n_base: Vector3 = Vector3.ZERO
var _pendant_s_base: Vector3 = Vector3.ZERO
var _lind_base_y: float = 0.0
var _elena_base_y: float = 0.0

func _ready() -> void:
	if pendant_n_light:
		_pendant_n_base = pendant_n_light.position
	if pendant_s_light:
		_pendant_s_base = pendant_s_light.position
	if lind_npc:
		_lind_base_y = lind_npc.position.y
	if elena_npc:
		_elena_base_y = elena_npc.position.y

func _process(delta: float) -> void:
	t += delta

	# Organic layered woodstove firelight flicker
	if stove_light:
		var f1 := sin(t * 7.3) * 0.45
		var f2 := sin(t * 17.9 + 1.4) * 0.3
		var f3 := sin(t * 29.1 + 3.2) * 0.18
		var gust := (f1 + f2 + f3) * fire_flicker_amp
		stove_light.light_energy = max(1.8, fire_base_energy + gust)
		stove_light.position.x = 4.48 + sin(t * 11.2) * 0.03
		stove_light.position.y = 0.88 + cos(t * 13.7) * 0.025

	# Subtle storm-vibration sway on pendant lights
	if pendant_n_light:
		pendant_n_light.position.x = _pendant_n_base.x + sin(t * 1.15) * 0.04
	if pendant_s_light:
		pendant_s_light.position.x = _pendant_s_base.x + sin(t * 1.05 + 0.9) * 0.04

	# Distant cable-car tower amber beacon pulse through blizzard fog
	if beacon_light:
		var pulse := pow(max(0.0, sin(t * 1.85)), 4.0)
		beacon_light.light_energy = 1.5 + pulse * 10.5

	# Subtle idle breathing motion for NPCs
	if lind_npc:
		lind_npc.position.y = _lind_base_y + sin(t * 1.7) * 0.012
	if elena_npc:
		elena_npc.position.y = _elena_base_y + sin(t * 1.9 + 1.2) * 0.01

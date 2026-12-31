class_name AmbienceManager
extends Node

# Manages seamless per-room ambient audio loops + footsteps respecting GameState.audio_muted.

const ROOM_TRACKS := {
	"LOBBY": "res://assets/audio/wind_lobby.wav",
	"LOUNGE": "res://assets/audio/fire_lounge.wav",
	"BOILER": "res://assets/audio/boiler_hum.wav",
	"SHAFT": "res://assets/audio/shaft_drip.wav",
	"204": "res://assets/audio/radio_static.wav",
}

var _amb_player: AudioStreamPlayer
var _step_player: AudioStreamPlayer
var _step_stream: AudioStreamWAV
var _step_cooldown: float = 0.0

func _ready() -> void:
	_amb_player = AudioStreamPlayer.new()
	_amb_player.name = "RoomAmbiencePlayer"
	_amb_player.volume_db = -14.0
	add_child(_amb_player)

	_step_player = AudioStreamPlayer.new()
	_step_player.name = "FootstepPlayer"
	_step_player.volume_db = -12.0
	add_child(_step_player)

	if ResourceLoader.exists("res://assets/audio/footstep.wav"):
		_step_stream = load("res://assets/audio/footstep.wav")

func play_for_room(room_title: String) -> void:
	if _amb_player == null:
		return
	var up := room_title.to_upper()
	var path := ""
	for k in ROOM_TRACKS.keys():
		if up.find(k) != -1:
			path = str(ROOM_TRACKS[k])
			break
	if path == "" or not ResourceLoader.exists(path):
		return
	var wav := load(path) as AudioStreamWAV
	if wav == null:
		return
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = int(wav.get_length() * wav.mix_rate)
	_amb_player.stream = wav
	_sync_mute()
	if not GameState.audio_muted:
		_amb_player.play()

func sync_mute() -> void:
	_sync_mute()

func _sync_mute() -> void:
	if _amb_player == null:
		return
	if GameState.audio_muted:
		_amb_player.stop()
	elif _amb_player.stream != null and not _amb_player.playing:
		_amb_player.play()

func tick_footstep(delta: float, is_moving: bool) -> void:
	if _step_cooldown > 0.0:
		_step_cooldown -= delta
	if not is_moving or GameState.audio_muted or _step_stream == null or _step_cooldown > 0.0:
		return
	_step_cooldown = 0.42
	_step_player.stream = _step_stream
	_step_player.pitch_scale = randf_range(0.88, 1.12)
	_step_player.play()

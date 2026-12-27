extends "res://scripts/interactable.gd"

@export var conversation_lines: PackedStringArray = []
@export var gesture_style: String = "calm"
@export var look_range: float = 8.0
@export var turn_speed: float = 4.2
@export var shoulder_height: float = 1.38
@export var neck_height: float = 1.48

var is_talking: bool = false
var _talk_timer: float = 0.0
var _t: float = 0.0
var _base_yaw: float = 0.0
var _player: Node3D
var _sprite: Sprite3D = null
var _sprite_base_y: float = 0.0
var _target_height: float = 1.78

func _ready() -> void:
	_base_yaw = rotation.y
	_player = get_node_or_null("../../Player") as Node3D
	_setup_cartoon_sprite()
	_add_nameplate()

func _pick_sprite_path() -> String:
	var low: String = (name + " " + speaker + " " + display_name).to_lower()
	if low.find("nadia") != -1:
		_target_height = 1.78
		return "res://assets/art/sprites/nadia_full.png"
	if low.find("lind") != -1 or low.find("henrik") != -1:
		_target_height = 1.88
		return "res://assets/art/sprites/lind_full.png"
	if low.find("elena") != -1:
		_target_height = 1.76
		return "res://assets/art/sprites/elena_full.png"
	if low.find("soren") != -1:
		_target_height = 1.82
		return "res://assets/art/sprites/soren_full.png"
	return ""

func _setup_cartoon_sprite() -> void:
	var spath: String = _pick_sprite_path()
	if spath == "":
		return
	var tex: Texture2D = load(spath)
	if tex == null:
		return

	# Hide legacy 3D mesh so only the vibrant ink-outlined cartoon character shows!
	var old_model := get_node_or_null("Model") as Node3D
	if old_model:
		old_model.visible = false

	_sprite = Sprite3D.new()
	_sprite.name = "CartoonSprite"
	_sprite.texture = tex
	var px_size: float = _target_height / float(max(1, tex.get_height()))
	_sprite.pixel_size = px_size
	_sprite.centered = true
	_sprite.offset = Vector2(0.0, float(tex.get_height()) * 0.5)
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.shaded = false
	_sprite.transparent = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	_sprite.position = Vector3(0.0, 0.0, 0.0)
	_sprite_base_y = 0.0
	add_child(_sprite)

	# Grounded soft shadow disc right beneath boots
	var sh_tex: Texture2D = load("res://assets/art/sprites/shadow_disc.png")
	if sh_tex:
		var sh := MeshInstance3D.new()
		sh.name = "ContactShadow"
		var qm := QuadMesh.new()
		qm.size = Vector2(0.88, 0.62)
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.albedo_texture = sh_tex
		qm.material = sm
		sh.mesh = qm
		sh.rotation.x = -PI * 0.5
		sh.position = Vector3(0.0, 0.015, 0.0)
		add_child(sh)

func _add_nameplate() -> void:
	var tag := Label3D.new()
	tag.name = "NameTag"
	tag.text = speaker if speaker != "" else display_name
	tag.position = Vector3(0.0, _target_height + 0.16, 0.0)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.font_size = 30
	tag.pixel_size = 0.0026
	tag.modulate = Color(0.88, 0.93, 1.0, 0.95)
	tag.outline_size = 8
	tag.outline_modulate = Color(0.04, 0.05, 0.08, 0.92)
	tag.visible = GameState.show_npc_names
	add_child(tag)

func start_talking(duration: float = 4.0) -> void:
	is_talking = true
	_talk_timer = max(_talk_timer, duration)

func stop_talking() -> void:
	is_talking = false
	_talk_timer = 0.0

func interact() -> Dictionary:
	interacted = true
	var lines: Array[String] = []
	if conversation_lines.size() > 0:
		for l in conversation_lines:
			lines.append(l)
	else:
		lines.append(dialogue_text)
	start_talking(5.0)
	return {
		"speaker": speaker,
		"text": lines[0],
		"lines": lines,
		"clue_id": grants_clue_id,
		"clue_summary": clue_summary,
		"target_scene": target_scene,
		"target_spawn": target_spawn,
		"npc": self
	}

func _process(delta: float) -> void:
	_t += delta

	if _talk_timer > 0.0:
		_talk_timer -= delta
		if _talk_timer <= 0.0:
			is_talking = false

	# Lively cartoon breathing & expressive talking bounce/tilt
	if _sprite:
		if is_talking:
			var speed: float = 7.5 if gesture_style == "urgent" else (8.4 if gesture_style == "nervous" else 6.2)
			var bounce: float = abs(sin(_t * speed)) * 0.055
			var squash: float = sin(_t * speed * 2.0) * 0.025
			var wobble: float = sin(_t * speed * 0.7) * 0.032
			_sprite.position.y = lerp(_sprite.position.y, _sprite_base_y + bounce, delta * 14.0)
			_sprite.scale.y = lerp(_sprite.scale.y, 1.0 + squash, delta * 14.0)
			_sprite.scale.x = lerp(_sprite.scale.x, 1.0 - squash * 0.65, delta * 14.0)
			_sprite.rotation.z = lerp(_sprite.rotation.z, wobble, delta * 12.0)
		else:
			var breathe: float = sin(_t * 1.9 + _base_yaw) * 0.016
			_sprite.position.y = lerp(_sprite.position.y, _sprite_base_y, delta * 10.0)
			_sprite.scale.y = lerp(_sprite.scale.y, 1.0 + breathe, delta * 6.0)
			_sprite.scale.x = lerp(_sprite.scale.x, 1.0 - breathe * 0.55, delta * 6.0)
			_sprite.rotation.z = lerp(_sprite.rotation.z, 0.0, delta * 8.0)

	# Keep sprite facing Tobi horizontally via subtle flip check when side-looking
	if _sprite and _player:
		var cam := get_viewport().get_camera_3d()
		if cam:
			var cam_right: Vector3 = cam.global_transform.basis.x
			var to_player: Vector3 = _player.global_position - global_position
			var dot_r: float = to_player.dot(cam_right)
			if abs(dot_r) > 0.35:
				_sprite.flip_h = (dot_r < 0.0)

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
var _left_pivot: Node3D
var _right_pivot: Node3D
var _head_pivot: Node3D
var _player: Node3D
var _skel: Skeleton3D = null
var _b_ua_l: int = -1
var _b_ua_r: int = -1
var _b_la_l: int = -1
var _b_la_r: int = -1
var _b_hd_l: int = -1
var _b_hd_r: int = -1
var _b_th_l: int = -1
var _b_th_r: int = -1
var _b_head: int = -1
var _b_neck: int = -1
var _b_sp_2: int = -1
var _pb_clav_l := Basis.IDENTITY
var _pb_clav_r := Basis.IDENTITY
var _pb_pelvis := Basis.IDENTITY
var _talk_blend: float = 0.0
var _d_ua_l := Vector3(0.13, -0.99, 0.04)
var _d_ua_r := Vector3(-0.13, -0.99, 0.04)
var _d_la_l := Vector3(0.04, -0.97, 0.22)
var _d_la_r := Vector3(-0.04, -0.97, 0.22)
var _s_head := Vector3.ZERO

const ARM_LEFT_TOKENS := ["_Arm_-1", "_Cuff_-1", "_Hand_-1", "_Thumb_-1", "_ArmRefl_-1"]
const ARM_RIGHT_TOKENS := ["_Arm_1", "_Cuff_1", "_Hand_1", "_Thumb_1", "_ArmRefl_1"]
const HEAD_TOKENS := [
	"_Head", "_Ear_", "_Nose", "_EyeW_", "_Iris_", "_Brow_", "_Lips",
	"_HairCap", "_HairSide_", "_HairWave_", "_HairBack", "_HairTie", "_Braid",
	"_Beard", "_Mustache", "_Beanie", "_BrowScar",
	"_Rim_", "_Lens_", "_Temple_", "_Bridge"
]

func _ready() -> void:
	_base_yaw = rotation.y
	_player = get_node_or_null("../../Player") as Node3D
	var model := get_node_or_null("Model") as Node3D
	if model:
		model.visible = true
		ToonStyle.apply_to_character(model)
		_skel = ToonStyle.find_skeleton(model)
		if _skel:
			_b_ua_l = _skel.find_bone("upperarm_l")
			_b_ua_r = _skel.find_bone("upperarm_r")
			_b_la_l = _skel.find_bone("lowerarm_l")
			_b_la_r = _skel.find_bone("lowerarm_r")
			_b_hd_l = _skel.find_bone("hand_l")
			_b_hd_r = _skel.find_bone("hand_r")
			_b_th_l = _skel.find_bone("thigh_l")
			_b_th_r = _skel.find_bone("thigh_r")
			_b_head = _skel.find_bone("head")
			_b_neck = _skel.find_bone("neck_01")
			_b_sp_2 = _skel.find_bone("spine_02")
			_pb_clav_l = ToonStyle.bone_parent_rest_basis(_skel, _b_ua_l)
			_pb_clav_r = ToonStyle.bone_parent_rest_basis(_skel, _b_ua_r)
			_pb_pelvis = ToonStyle.bone_parent_rest_basis(_skel, _b_th_l)
			_apply_npc_skeleton_pose(0.0)
		else:
			_setup_limb_pivots()
			if _head_pivot:
				_head_pivot.scale = Vector3(1.16, 1.16, 1.16)
	_add_contact_shadow()
	_add_nameplate()

func _apply_npc_skeleton_pose(breathe: float) -> void:
	if _skel == null:
		return
	var ua_lb: Basis = ToonStyle.aim_bone_dir(_skel, _b_ua_l, _d_ua_l, _pb_clav_l)
	var ua_rb: Basis = ToonStyle.aim_bone_dir(_skel, _b_ua_r, _d_ua_r, _pb_clav_r)
	var la_lb: Basis = ToonStyle.aim_bone_dir(_skel, _b_la_l, _d_la_l, ua_lb)
	var la_rb: Basis = ToonStyle.aim_bone_dir(_skel, _b_la_r, _d_la_r, ua_rb)
	ToonStyle.aim_bone_dir(_skel, _b_hd_l, _d_la_l + Vector3(-0.04, 0.06 * _talk_blend, 0.04), la_lb)
	ToonStyle.aim_bone_dir(_skel, _b_hd_r, _d_la_r + Vector3(0.04, 0.06 * _talk_blend, 0.04), la_rb)
	# Relaxed standing hip posture (feet shoulder-width, grounded straight)
	ToonStyle.aim_bone_dir(_skel, _b_th_l, Vector3(0.035, -0.999, 0.0), _pb_pelvis)
	ToonStyle.aim_bone_dir(_skel, _b_th_r, Vector3(-0.035, -0.999, 0.0), _pb_pelvis)
	ToonStyle.apply_skel_euler(_skel, _b_neck, _s_head * 0.42)
	ToonStyle.apply_skel_euler(_skel, _b_head, _s_head)
	ToonStyle.apply_skel_euler(_skel, _b_sp_2, Vector3(breathe * 0.4 + _talk_blend * 0.035, sin(_t * 0.7) * 0.03, 0.0))

func _add_contact_shadow() -> void:
	var sh_tex: Texture2D = load("res://assets/art/sprites/shadow_disc.png")
	if sh_tex == null:
		return
	var sh := MeshInstance3D.new()
	sh.name = "ContactShadow"
	var qm := QuadMesh.new()
	qm.size = Vector2(0.84, 0.84)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_texture = sh_tex
	qm.material = sm
	sh.mesh = qm
	sh.rotation.x = -PI * 0.5
	sh.position = Vector3(0.0, 0.014, 0.0)
	add_child(sh)

func _setup_limb_pivots() -> void:
	var model := get_node_or_null("Model")
	if model == null:
		return

	_left_pivot = Node3D.new()
	_left_pivot.name = "LeftShoulderPivot"
	_left_pivot.position = Vector3(-0.22, shoulder_height, 0.0)
	model.add_child(_left_pivot)

	_right_pivot = Node3D.new()
	_right_pivot.name = "RightShoulderPivot"
	_right_pivot.position = Vector3(0.22, shoulder_height, 0.0)
	model.add_child(_right_pivot)

	_head_pivot = Node3D.new()
	_head_pivot.name = "HeadPivot"
	_head_pivot.position = Vector3(0.0, neck_height, 0.0)
	model.add_child(_head_pivot)

	var left_nodes: Array[Node3D] = []
	var right_nodes: Array[Node3D] = []
	var head_nodes: Array[Node3D] = []

	_collect_limb_nodes(model, left_nodes, right_nodes, head_nodes)
	for n in left_nodes:
		_reparent_keep_transform(n, _left_pivot)
	for n in right_nodes:
		_reparent_keep_transform(n, _right_pivot)
	for n in head_nodes:
		_reparent_keep_transform(n, _head_pivot)

func _collect_limb_nodes(
	node: Node,
	left_nodes: Array[Node3D],
	right_nodes: Array[Node3D],
	head_nodes: Array[Node3D]
) -> void:
	for child in node.get_children():
		if child == _left_pivot or child == _right_pivot or child == _head_pivot:
			continue
		if child is Node3D:
			var nm: String = child.name
			if _matches_any(nm, ARM_LEFT_TOKENS):
				left_nodes.append(child)
				continue
			if _matches_any(nm, ARM_RIGHT_TOKENS):
				right_nodes.append(child)
				continue
			if _matches_any(nm, HEAD_TOKENS):
				head_nodes.append(child)
				continue
		_collect_limb_nodes(child, left_nodes, right_nodes, head_nodes)

func _matches_any(text: String, tokens: Array) -> bool:
	for tok in tokens:
		if text.find(str(tok)) != -1:
			return true
	return false

func _reparent_keep_transform(child: Node3D, new_parent: Node3D) -> void:
	var xf: Transform3D = child.global_transform
	child.get_parent().remove_child(child)
	new_parent.add_child(child)
	child.global_transform = xf

func _add_nameplate() -> void:
	var tag := Label3D.new()
	tag.name = "NameTag"
	tag.text = speaker if speaker != "" else display_name
	tag.position = Vector3(0.0, 2.06, 0.0)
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

func _get_confrontation_lines() -> Array[String]:
	var c := GameState.clue_connections
	var out: Array[String] = []
	if name == "HenrikLindNPC":
		if c.has("conn_false_report") and not bool(GameState.story_decisions.get("confronted_lind_report", false)):
			GameState.story_decisions["confronted_lind_report"] = true
			GameState.auto_save()
			out.append("[CONFRONTATION — FALSIFIED KR-09 REPORT]")
			out.append("Tobi: Your alibi says the slope readings were 'noise.' Maya's raw KR-09 log screams CRITICAL — and you signed SAFE right over it!")
			out.append("Dr. Lind (rattled): ...That was an internal projection! You have no jurisdiction up here, Officer. Stay out of Room 204!")
		elif c.has("conn_freight_bribe") and not bool(GameState.story_decisions.get("confronted_lind_bribe", false)):
			GameState.story_decisions["confronted_lind_bribe"] = true
			GameState.auto_save()
			out.append("[CONFRONTATION — FREIGHT #4 PAYOUT]")
			out.append("Tobi: The torn ledger matches your signed manifest. You bribed the Freight #4 courier to erase Maya's data drive!")
			out.append("Dr. Lind (voice cracking): Pure coincidence! Take that accusation to the board if you dare — your evidence won't hold up!")
	elif name == "NadiaNPC" and c.has("conn_maya_safe") and not bool(GameState.story_decisions.get("confronted_nadia_secret", false)):
		GameState.story_decisions["confronted_nadia_secret"] = true
		GameState.auto_save()
		out.append("[CONFRONTATION — WHY MAYA STAYED HIDDEN]")
		out.append("Tobi: I read the classified dossier and heard Maya on 104.2 MHz. You didn't hide that shaft wheel to trap her — you hid it to keep Lind out!")
		out.append("Nadia (relieved tears): She begged me to swear silence until someone trustworthy arrived. Bring Lind down at the Final Case Board, Tobi — she's safe below!")
	elif name == "SorenNPC" and c.has("conn_tram_motive") and not bool(GameState.story_decisions.get("confronted_soren_tram", false)):
		GameState.story_decisions["confronted_soren_tram"] = true
		GameState.auto_save()
		out.append("[CONFRONTATION — TRAM SENSOR SABOTAGE]")
		out.append("Tobi: Your orange fiber matches the snipped tram cable. You didn't cut it to hurt Maya — you stalled the cable car to trap Dr. Lind here!")
		out.append("Soren (exhaling): Guilty as charged. Lind tried to rush out before sunrise with the drive. I wasn't letting him take that gondola!")
	elif name == "ElenaNPC" and c.has("conn_freight_bribe") and not bool(GameState.story_decisions.get("confronted_elena_freight", false)):
		GameState.story_decisions["confronted_elena_freight"] = true
		GameState.auto_save()
		out.append("[CONFRONTATION — FREIGHT #4 WITNESS]")
		out.append("Elena (lowering voice): I knew it! My long lens caught Lind slipping a thick envelope to the Freight #4 pilot at 22:18. Lock him in on the Final Case Board!")
	return out

func interact() -> Dictionary:
	interacted = true
	var lines: Array[String] = _get_confrontation_lines()
	if lines.is_empty():
		if conversation_lines.size() > 0:
			for l in conversation_lines:
				lines.append(l)
		else:
			lines.append(dialogue_text)
	else:
		GameState.play_relay_sfx(true)
	if name == "ElenaNPC" and not GameState.items_ever_picked.has("sd_card"):
		GameState.add_item("sd_card")
		lines.append("[ITEM RECEIVED: Camera SD Card — Select it in your Inventory & insert it into the PA Intercom in this room!]")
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

	# Smoothly rotate entire 3D character to face Officer Tobi when nearby or talking
	if _player:
		var to_player: Vector3 = _player.global_position - global_position
		var dist: float = Vector2(to_player.x, to_player.z).length()
		var target_yaw: float = _base_yaw
		if is_talking or dist <= look_range:
			target_yaw = atan2(to_player.x, to_player.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, clamp(delta * turn_speed, 0.0, 1.0))

	if _talk_timer > 0.0:
		_talk_timer -= delta
		if _talk_timer <= 0.0:
			is_talking = false

	# Natural idle breathing vs expressive 3D talking hand gestures & head nods
	var amp: float = 1.0
	var freq: float = 3.2
	if gesture_style == "urgent":
		amp = 1.3
		freq = 4.6
	elif gesture_style == "guarded":
		amp = 0.85
		freq = 2.6
	elif gesture_style == "nervous":
		amp = 1.25
		freq = 5.1

	if _skel:
		var breathe: float = sin(_t * 1.7) * 0.03
		_talk_blend = lerp(_talk_blend, 1.0 if is_talking else 0.0, clamp(delta * 5.0, 0.0, 1.0))
		if is_talking:
			var g_l: float = sin(_t * freq) * amp
			var g_r: float = cos(_t * freq * 0.85 + 0.9) * amp
			# Keep elbows tucked comfortably close to ribs; lift forearms smoothly in front of chest!
			var t_ua_l := Vector3(0.15, -0.94, 0.24 + g_l * 0.08)
			var t_ua_r := Vector3(-0.15, -0.95, 0.16 + g_r * 0.07)
			var t_la_l := Vector3(-0.10, -0.10 + g_l * 0.24, 0.94)
			var t_la_r := Vector3(0.10, -0.34 + g_r * 0.20, 0.90)
			var t_head := Vector3(sin(_t * freq * 0.78) * 0.075, sin(_t * freq * 0.35) * 0.05, sin(_t * freq * 0.45 + 1.1) * 0.045)
			_d_ua_l = _d_ua_l.lerp(t_ua_l, delta * 5.5)
			_d_ua_r = _d_ua_r.lerp(t_ua_r, delta * 5.5)
			_d_la_l = _d_la_l.lerp(t_la_l, delta * 5.5)
			_d_la_r = _d_la_r.lerp(t_la_r, delta * 5.5)
			_s_head = _s_head.lerp(t_head, delta * 5.5)
		else:
			var i_ua_l := Vector3(0.13 + breathe * 0.15, -0.99, 0.04)
			var i_ua_r := Vector3(-0.13 - breathe * 0.15, -0.99, 0.04)
			var i_la_l := Vector3(0.04, -0.97, 0.22)
			var i_la_r := Vector3(-0.04, -0.97, 0.22)
			var i_head := Vector3(sin(_t * 0.85) * 0.015, sin(_t * 0.45) * 0.03, sin(_t * 0.9) * 0.02)
			_d_ua_l = _d_ua_l.lerp(i_ua_l, delta * 4.0)
			_d_ua_r = _d_ua_r.lerp(i_ua_r, delta * 4.0)
			_d_la_l = _d_la_l.lerp(i_la_l, delta * 4.0)
			_d_la_r = _d_la_r.lerp(i_la_r, delta * 4.0)
			_s_head = _s_head.lerp(i_head, delta * 3.5)
		_apply_npc_skeleton_pose(breathe)
		return

	if _left_pivot and _right_pivot:
		if is_talking:
			var lx: float = (-0.52 - sin(_t * freq) * 0.24) * amp
			var lz: float = (0.14 + cos(_t * freq * 0.7) * 0.09) * amp
			var rx: float = (-0.38 - cos(_t * freq * 0.9 + 0.8) * 0.26) * amp
			var rz: float = (-0.12 - sin(_t * freq * 0.65) * 0.08) * amp
			_left_pivot.rotation.x = lerp(_left_pivot.rotation.x, lx, delta * 6.0)
			_left_pivot.rotation.z = lerp(_left_pivot.rotation.z, lz, delta * 6.0)
			_right_pivot.rotation.x = lerp(_right_pivot.rotation.x, rx, delta * 6.0)
			_right_pivot.rotation.z = lerp(_right_pivot.rotation.z, rz, delta * 6.0)
		else:
			var breathe: float = sin(_t * 1.7) * 0.025
			_left_pivot.rotation.x = lerp(_left_pivot.rotation.x, breathe, delta * 4.0)
			_left_pivot.rotation.z = lerp(_left_pivot.rotation.z, 0.02, delta * 4.0)
			_right_pivot.rotation.x = lerp(_right_pivot.rotation.x, -breathe * 0.5, delta * 4.0)
			_right_pivot.rotation.z = lerp(_right_pivot.rotation.z, -0.02, delta * 4.0)

	if _head_pivot:
		if is_talking:
			var nod: float = sin(_t * freq * 0.8) * 0.075
			var tilt: float = sin(_t * freq * 0.45 + 1.1) * 0.055
			_head_pivot.rotation.x = lerp(_head_pivot.rotation.x, nod, delta * 6.0)
			_head_pivot.rotation.z = lerp(_head_pivot.rotation.z, tilt, delta * 5.0)
		else:
			var idle_tilt: float = sin(_t * 0.9) * 0.025
			_head_pivot.rotation.x = lerp(_head_pivot.rotation.x, 0.0, delta * 3.5)
			_head_pivot.rotation.z = lerp(_head_pivot.rotation.z, idle_tilt, delta * 3.5)

extends CharacterBody3D

@export var move_speed: float = 4.2
@export var mouse_sensitivity: float = 0.0024
@export var pan_sensitivity: float = 0.012
@export var bob_amount: float = 0.025
@export var bob_speed: float = 9.5
@export var base_fov: float = 68.0
@export var min_fov: float = 38.0
@export var max_fov: float = 86.0
@export var third_person_default: bool = true
@export var third_person_distance: float = 2.2

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var flashlight: SpotLight3D = $Head/Flashlight
@onready var interact_ray: RayCast3D = $Head/InteractRay
@onready var hud: CanvasLayer = $"../HUD"

var pitch: float = -0.14
var roll: float = 0.0
var target_fov: float = 68.0
var bob_timer: float = 0.0
var walk_phase: float = 0.0
var head_base_y: float = 0.65
var is_transitioning: bool = false
var is_third_person: bool = true

var _is_left_dragging: bool = false
var _left_drag_dist: float = 0.0
var _is_tilt_dragging: bool = false
var _active_touches: Dictionary = {}
var _prev_pinch_dist: float = 0.0
var _inspector: Node3D = null
var _tobi_model: Node3D = null
var _tobi_label: Label3D = null
var _spring_arm: SpringArm3D = null
var _t: float = 0.0
var _reach_timer: float = 0.0

# Procedural limb pivots (legacy fallback) + Skeleton3D animation (MPFB2 rigged 3D characters)
var _arm_l: Node3D = null
var _arm_r: Node3D = null
var _leg_l: Node3D = null
var _leg_r: Node3D = null
var _skel: Skeleton3D = null
var _b_ua_l: int = -1
var _b_ua_r: int = -1
var _b_la_l: int = -1
var _b_la_r: int = -1
var _b_hd_l: int = -1
var _b_hd_r: int = -1
var _b_th_l: int = -1
var _b_th_r: int = -1
var _b_cf_l: int = -1
var _b_cf_r: int = -1
var _b_ft_l: int = -1
var _b_ft_r: int = -1
var _b_sp_1: int = -1
var _b_head: int = -1
var _walk_blend: float = 0.0
var _pb_clav_l := Basis.IDENTITY
var _pb_clav_r := Basis.IDENTITY
var _pb_pelvis := Basis.IDENTITY

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

const TOBI_ARM_L := ["Tobi_Arm_-1", "Tobi_Cuff_-1", "Tobi_Hand_-1", "Tobi_Thumb_-1"]
const TOBI_ARM_R := ["Tobi_Arm_1", "Tobi_Cuff_1", "Tobi_Hand_1", "Tobi_Thumb_1"]
const TOBI_LEG_L := ["Tobi_Leg_-1", "Tobi_Boot_-1", "Tobi_Sole_-1", "Tobi_Toe_-1"]
const TOBI_LEG_R := ["Tobi_Leg_1", "Tobi_Boot_1", "Tobi_Sole_1", "Tobi_Toe_1"]

func _ready() -> void:
	head_base_y = head.position.y
	if camera:
		base_fov = camera.fov
		target_fov = base_fov
	# Cursor is VISIBLE by default; press ESC to hide/capture it for FPS mouse look
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	is_third_person = GameState.third_person_view
	_apply_pending_spawn()
	_spawn_tobi_character()
	_setup_camera_rig()
	_apply_view_mode()
	if flashlight:
		flashlight.visible = GameState.flashlight_default_on
	GameState.settings_changed.connect(_on_settings_changed)

	var insp_script: Script = load("res://scripts/room_inspector.gd")
	if insp_script:
		_inspector = insp_script.new()
		_inspector.name = "RoomInspector"
		get_parent().call_deferred("add_child", _inspector)
		_inspector.call_deferred("setup", camera, hud)

	if hud.has_signal("virtual_interact_pressed"):
		hud.connect("virtual_interact_pressed", _try_interact)
	if hud.has_signal("virtual_torch_pressed"):
		hud.connect("virtual_torch_pressed", _toggle_flashlight)
	if hud.has_signal("virtual_inspect_pressed"):
		hud.connect("virtual_inspect_pressed", _toggle_inspector)
	if hud.has_signal("virtual_camera_pressed"):
		hud.connect("virtual_camera_pressed", _cycle_camera_angle)

func _setup_camera_rig() -> void:
	if not camera or not head:
		return
	# SpringArm3D pulls the 3rd-person camera forward automatically near walls
	_spring_arm = SpringArm3D.new()
	_spring_arm.name = "CameraSpringArm"
	_spring_arm.position = Vector3(0.42, 0.24, 0.0)
	_spring_arm.spring_length = third_person_distance
	_spring_arm.margin = 0.22
	_spring_arm.add_excluded_object(get_rid())
	head.add_child(_spring_arm)

	camera.get_parent().remove_child(camera)
	_spring_arm.add_child(camera)
	camera.position = Vector3.ZERO
	camera.rotation = Vector3.ZERO

	# Place flashlight at Tobi's right hand/chest so it illuminates ahead, never his back
	if flashlight:
		flashlight.position = Vector3(0.32, -0.18, -0.42)
	if interact_ray:
		interact_ray.position = Vector3(0.0, -0.08, -0.25)
		interact_ray.target_position = Vector3(0.0, 0.0, -5.2)

func _apply_view_mode() -> void:
	if _spring_arm:
		_spring_arm.position = Vector3(0.42, 0.24, 0.0) if is_third_person else Vector3.ZERO
		_spring_arm.spring_length = third_person_distance if is_third_person else 0.0
	if _tobi_model:
		_tobi_model.visible = is_third_person or (_inspector and _inspector.is_active)
	if _tobi_label:
		_tobi_label.visible = is_third_person or (_inspector and _inspector.is_active)
	if is_third_person:
		head.rotation.x = clamp(pitch, -0.85, 0.45)

func _on_settings_changed() -> void:
	is_third_person = GameState.third_person_view
	_apply_view_mode()

func _spawn_tobi_character() -> void:
	var tobi_scene: PackedScene = load("res://assets/models/tobi.glb")
	if tobi_scene == null:
		return
	_tobi_model = tobi_scene.instantiate() as Node3D
	_tobi_model.name = "TobiModel"
	# Feet planted at floor (y=0); Player origin is y=0.95. Rotate PI so Tobi faces -Z (forward)
	_tobi_model.position = Vector3(0.0, -0.95, 0.0)
	_tobi_model.rotation.y = PI
	add_child(_tobi_model)

	# Preserve real MPFB2 UV textures + fix hair/brow alpha scissor for mobile GLES3
	ToonStyle.apply_to_character(_tobi_model)

	_skel = ToonStyle.find_skeleton(_tobi_model)
	if _skel:
		_b_ua_l = _skel.find_bone("upperarm_l")
		_b_ua_r = _skel.find_bone("upperarm_r")
		_b_la_l = _skel.find_bone("lowerarm_l")
		_b_la_r = _skel.find_bone("lowerarm_r")
		_b_hd_l = _skel.find_bone("hand_l")
		_b_hd_r = _skel.find_bone("hand_r")
		_b_th_l = _skel.find_bone("thigh_l")
		_b_th_r = _skel.find_bone("thigh_r")
		_b_cf_l = _skel.find_bone("calf_l")
		_b_cf_r = _skel.find_bone("calf_r")
		_b_ft_l = _skel.find_bone("foot_l")
		_b_ft_r = _skel.find_bone("foot_r")
		_b_sp_1 = _skel.find_bone("spine_02")
		_b_head = _skel.find_bone("head")
		_pb_clav_l = ToonStyle.bone_parent_rest_basis(_skel, _b_ua_l)
		_pb_clav_r = ToonStyle.bone_parent_rest_basis(_skel, _b_ua_r)
		_pb_pelvis = ToonStyle.bone_parent_rest_basis(_skel, _b_th_l)
		# Natural relaxed stance right on frame 0
		_apply_tobi_skeleton_pose(0.0, 0.0)
	else:
		# Legacy procedural-mesh fallback
		_arm_l = _create_pivot(_tobi_model, "TobiArmL", Vector3(-0.24, 1.40, 0.0), TOBI_ARM_L)
		_arm_r = _create_pivot(_tobi_model, "TobiArmR", Vector3(0.24, 1.40, 0.0), TOBI_ARM_R)
		_leg_l = _create_pivot(_tobi_model, "TobiLegL", Vector3(-0.105, 0.85, 0.0), TOBI_LEG_L)
		_leg_r = _create_pivot(_tobi_model, "TobiLegR", Vector3(0.105, 0.85, 0.0), TOBI_LEG_R)
	# Overhead name label intentionally disabled for clean visual immersion

func _create_pivot(model: Node3D, pivot_name: String, pos: Vector3, names: Array) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = pivot_name
	pivot.position = pos
	model.add_child(pivot)
	var matches: Array[Node3D] = []
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur == pivot:
			continue
		if cur is Node3D and names.has(cur.name):
			matches.append(cur)
			continue
		for ch in cur.get_children():
			stack.append(ch)
	for m in matches:
		var xf: Transform3D = m.global_transform
		m.get_parent().remove_child(m)
		pivot.add_child(m)
		m.global_transform = xf
	return pivot

func set_character_visible(show: bool) -> void:
	if _tobi_model:
		_tobi_model.visible = show or is_third_person
	if _tobi_label:
		_tobi_label.visible = show or is_third_person

func _toggle_inspector() -> void:
	if _inspector and _inspector.has_method("toggle"):
		_inspector.toggle()

func _cycle_camera_angle() -> void:
	if _inspector and _inspector.has_method("cycle_preset"):
		_inspector.cycle_preset()

func _apply_pending_spawn() -> void:
	if GameState.pending_spawn == "":
		return
	var spawns_root := get_node_or_null("../SpawnPoints")
	if spawns_root:
		var marker := spawns_root.get_node_or_null(GameState.pending_spawn) as Node3D
		if marker:
			global_position = marker.global_position
			rotation.y = marker.rotation.y
	GameState.pending_spawn = ""

func _toggle_flashlight() -> void:
	flashlight.visible = not flashlight.visible

func _apply_room_rotation(dx: float, dy: float, sens: float) -> void:
	if absf(dx) + absf(dy) > 3.5:
		GameState.mark_tutorial("look")
	var s: float = sens * GameState.look_sensitivity_scale
	rotate_y(-dx * s)
	var min_p: float = -0.85 if is_third_person else -1.35
	var max_p: float = 0.45 if is_third_person else 1.35
	pitch = clamp(pitch - dy * s, min_p, max_p)
	head.rotation.x = pitch

func _apply_room_roll(dx: float, dy: float) -> void:
	roll = clamp(roll + dx * 0.0032, -0.65, 0.65)
	pitch = clamp(pitch - dy * 0.0026, -1.1, 0.6)
	head.rotation.x = pitch
	head.rotation.z = roll

func _reset_camera_angles() -> void:
	pitch = -0.14 if is_third_person else 0.0
	roll = 0.0
	target_fov = base_fov
	head.rotation.x = pitch
	head.rotation.z = 0.0

func _is_ui_blocking() -> bool:
	if hud.has_method("is_notebook_open") and hud.is_notebook_open():
		return true
	if hud.has_method("is_help_open") and hud.is_help_open():
		return true
	if hud.has_method("is_settings_open") and hud.is_settings_open():
		return true
	if hud.has_method("is_ending_open") and hud.is_ending_open():
		return true
	if hud.has_method("is_doc_open") and hud.is_doc_open():
		return true
	if hud.has_method("is_item_inspect_open") and hud.is_item_inspect_open():
		return true
	if hud.has_method("is_puzzle_open") and hud.is_puzzle_open():
		return true
	if hud.has_method("is_clue_board_open") and hud.is_clue_board_open():
		return true
	if hud.has_method("is_accusation_open") and hud.is_accusation_open():
		return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if is_transitioning:
		return

	if _inspector and _inspector.is_active:
		if _inspector.handle_input(event):
			return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_P:
			is_third_person = not is_third_person
			_apply_view_mode()
			return
		if event.keycode == KEY_C:
			_cycle_camera_angle()
			return
		if event.keycode >= KEY_2 and event.keycode <= KEY_6 and _inspector and _inspector.has_method("select_preset"):
			_inspector.select_preset(event.keycode - KEY_1)
			return
		if event.keycode == KEY_V:
			_toggle_inspector()
			return
		if event.keycode == KEY_H and hud.has_method("toggle_help"):
			hud.toggle_help()
			return
		if event.keycode == KEY_R:
			_reset_camera_angles()
			return

	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if _is_tilt_dragging:
			_apply_room_roll(event.relative.x, event.relative.y)
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_apply_room_rotation(event.relative.x, event.relative.y, mouse_sensitivity)
		elif _is_left_dragging:
			_left_drag_dist += event.relative.length()
			_apply_room_rotation(event.relative.x, event.relative.y, mouse_sensitivity * 1.45)

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			target_fov = clamp(target_fov - 4.0, min_fov, max_fov)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			target_fov = clamp(target_fov + 4.0, min_fov, max_fov)
		elif event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
			_is_tilt_dragging = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and event.pressed:
				_try_interact()
			elif Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
				if event.pressed:
					_is_left_dragging = true
					_left_drag_dist = 0.0
				else:
					_is_left_dragging = false
					if _left_drag_dist < 8.0 and not _is_ui_blocking():
						_try_click_interact(event.position)

	# Native mobile multi-touch drag look + pinch-to-zoom
	if event is InputEventScreenTouch:
		if event.pressed:
			_active_touches[event.index] = event.position
		else:
			_active_touches.erase(event.index)
		if _active_touches.size() < 2:
			_prev_pinch_dist = 0.0

	if event is InputEventScreenDrag:
		_active_touches[event.index] = event.position
		if _active_touches.size() == 2:
			var pts: Array = _active_touches.values()
			var dist: float = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
			if _prev_pinch_dist > 0.0:
				var delta_pinch: float = dist - _prev_pinch_dist
				target_fov = clamp(target_fov - delta_pinch * 0.08, min_fov, max_fov)
			_prev_pinch_dist = dist
		elif _active_touches.size() == 1:
			_apply_room_rotation(event.relative.x, event.relative.y, mouse_sensitivity * 1.65)

	if event is InputEventMagnifyGesture:
		target_fov = clamp(target_fov - (event.factor - 1.0) * 18.0, min_fov, max_fov)

	if event is InputEventPanGesture:
		_apply_room_rotation(event.delta.x * 16.0, event.delta.y * 16.0, pan_sensitivity * 0.25)

	if event.is_action_pressed("ui_cancel"):
		if hud.has_method("is_doc_open") and hud.is_doc_open():
			hud._doc_reader.close_doc()
		elif hud.has_method("is_settings_open") and hud.is_settings_open():
			hud.toggle_settings()
		elif hud.has_method("is_help_open") and hud.is_help_open():
			hud.toggle_help()
		elif hud.has_method("is_notebook_open") and hud.is_notebook_open():
			hud.toggle_notebook()
		elif Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if event.is_action_pressed("toggle_notebook"):
		if hud.has_method("toggle_notebook"):
			hud.toggle_notebook()

	if event.is_action_pressed("toggle_flashlight"):
		_toggle_flashlight()

	if event.is_action_pressed("interact"):
		_try_interact()

func _apply_tobi_skeleton_pose(breathe: float, s: float) -> void:
	if _skel == null:
		return
	var w: float = _walk_blend
	var cs: float = cos(walk_phase)

	# Upper arms hang close beside hips (idle: ±0.13 X) & swing smoothly in walk stride
	var idle_ua_l := Vector3(0.13 + breathe * 0.15, -0.99, 0.04)
	var idle_ua_r := Vector3(-0.13 - breathe * 0.15, -0.99, 0.04)
	var walk_ua_l := Vector3(0.12, -0.94, -s * 0.34)
	var walk_ua_r := Vector3(-0.12, -0.94, s * 0.34)

	# Forearms: subtle natural forward curve when idle, athletic flex on forward swing
	var idle_la_l := Vector3(0.04, -0.97, 0.22)
	var idle_la_r := Vector3(-0.04, -0.97, 0.22)
	var walk_la_l := Vector3(0.02, -0.90, clamp(0.24 - s * 0.38, 0.05, 0.66))
	var walk_la_r := Vector3(-0.02, -0.90, clamp(0.24 + s * 0.38, 0.05, 0.66))

	var ua_lb: Basis = ToonStyle.aim_bone_dir(_skel, _b_ua_l, idle_ua_l.lerp(walk_ua_l, w), _pb_clav_l)
	var reach_amt: float = clamp(_reach_timer / 0.25, 0.0, 1.0) if _reach_timer > 0.0 else 0.0
	var r_ua_tgt: Vector3 = idle_ua_r.lerp(walk_ua_r, w).lerp(Vector3(-0.08, -0.45, 0.88), reach_amt)
	var r_la_tgt: Vector3 = idle_la_r.lerp(walk_la_r, w).lerp(Vector3(0.06, -0.05, 0.99), reach_amt)
	var ua_rb: Basis = ToonStyle.aim_bone_dir(_skel, _b_ua_r, r_ua_tgt, _pb_clav_r)
	var la_lb: Basis = ToonStyle.aim_bone_dir(_skel, _b_la_l, idle_la_l.lerp(walk_la_l, w), ua_lb)
	var la_rb: Basis = ToonStyle.aim_bone_dir(_skel, _b_la_r, r_la_tgt, ua_rb)
	ToonStyle.aim_bone_dir(_skel, _b_hd_l, idle_la_l.lerp(walk_la_l, w) + Vector3(-0.02, -0.04, 0.0), la_lb)
	ToonStyle.aim_bone_dir(_skel, _b_hd_r, r_la_tgt + Vector3(0.02, -0.04, 0.0), la_rb)

	# Legs: grounded straight stance when idle; natural stride + backward knee bend when walking
	var idle_th_l := Vector3(0.03, -0.999, 0.0)
	var idle_th_r := Vector3(-0.03, -0.999, 0.0)
	var walk_th_l := Vector3(0.02, -0.92, s * 0.42)
	var walk_th_r := Vector3(-0.02, -0.92, -s * 0.42)

	var knee_l: float = max(0.0, -cs) * 0.56
	var knee_r: float = max(0.0, cs) * 0.56
	var idle_cf_l := Vector3(0.0, -0.999, -0.02)
	var idle_cf_r := Vector3(0.0, -0.999, -0.02)
	var walk_cf_l := Vector3(0.0, -0.94, s * 0.14 - knee_l)
	var walk_cf_r := Vector3(0.0, -0.94, -s * 0.14 - knee_r)

	var th_lb: Basis = ToonStyle.aim_bone_dir(_skel, _b_th_l, idle_th_l.lerp(walk_th_l, w), _pb_pelvis)
	var th_rb: Basis = ToonStyle.aim_bone_dir(_skel, _b_th_r, idle_th_r.lerp(walk_th_r, w), _pb_pelvis)
	var cf_lb: Basis = ToonStyle.aim_bone_dir(_skel, _b_cf_l, idle_cf_l.lerp(walk_cf_l, w), th_lb)
	var cf_rb: Basis = ToonStyle.aim_bone_dir(_skel, _b_cf_r, idle_cf_r.lerp(walk_cf_r, w), th_rb)
	ToonStyle.aim_bone_dir(_skel, _b_ft_l, Vector3(0.02, -0.38, 0.92), cf_lb)
	ToonStyle.aim_bone_dir(_skel, _b_ft_r, Vector3(-0.02, -0.38, 0.92), cf_rb)

	# Subtle breathing + counter-rotating torso twist & steady forward gaze
	ToonStyle.apply_skel_euler(_skel, _b_sp_1, Vector3(breathe * 0.35 + w * 0.04, -s * 0.075 * w, 0.0))
	ToonStyle.apply_skel_euler(_skel, _b_head, Vector3(-breathe * 0.15, s * 0.04 * w, 0.0))

	# Gentle hip bounce synced to footsteps (twice per stride cycle)
	if _tobi_model:
		_tobi_model.position.y = -0.95 + absf(s) * 0.028 * w

func _animate_tobi(delta: float, horiz_speed: float) -> void:
	_t += delta
	if _reach_timer > 0.0:
		_reach_timer = max(0.0, _reach_timer - delta)
	var breathe: float = sin(_t * 1.7) * 0.03
	if _skel:
		var moving: float = clamp(horiz_speed / move_speed, 0.0, 1.0)
		var target_blend: float = moving if horiz_speed > 0.15 else 0.0
		_walk_blend = lerp(_walk_blend, target_blend, clamp(delta * 9.0, 0.0, 1.0))
		if _walk_blend > 0.01:
			walk_phase += delta * lerp(4.0, 9.6, moving)
		_apply_tobi_skeleton_pose(breathe, sin(walk_phase))
		return

	if _arm_l == null or _leg_l == null:
		return
	if horiz_speed > 0.2:
		walk_phase += delta * 9.0
		var leg_swing: float = sin(walk_phase) * 0.42
		var arm_swing: float = -sin(walk_phase) * 0.34
		_leg_l.rotation.x = lerp(_leg_l.rotation.x, leg_swing, delta * 10.0)
		_leg_r.rotation.x = lerp(_leg_r.rotation.x, -leg_swing, delta * 10.0)
		_arm_l.rotation.x = lerp(_arm_l.rotation.x, arm_swing, delta * 10.0)
		_arm_r.rotation.x = lerp(_arm_r.rotation.x, -arm_swing, delta * 10.0)
	else:
		var idle_sway: float = sin(_t * 1.7) * 0.025
		_leg_l.rotation.x = lerp(_leg_l.rotation.x, 0.0, delta * 8.0)
		_leg_r.rotation.x = lerp(_leg_r.rotation.x, 0.0, delta * 8.0)
		_arm_l.rotation.x = lerp(_arm_l.rotation.x, idle_sway, delta * 6.0)
		_arm_r.rotation.x = lerp(_arm_r.rotation.x, -idle_sway, delta * 6.0)

func _physics_process(delta: float) -> void:
	if is_transitioning:
		return
	if _inspector and _inspector.is_active:
		_animate_tobi(delta, 0.0)
		return

	if not is_on_floor():
		velocity.y -= gravity * delta

	if camera:
		camera.fov = lerp(camera.fov, target_fov, clamp(delta * 10.0, 0.0, 1.0))

	var moving_allowed: bool = not _is_ui_blocking()
	var input_dir := Vector2.ZERO
	if moving_allowed:
		input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if hud.has_method("get_virtual_move_vector"):
			var vdir: Vector2 = hud.get_virtual_move_vector()
			if vdir.length_squared() > 0.0:
				input_dir = (input_dir + vdir).limit_length(1.0)

	var move_mag: float = clamp(input_dir.length(), 0.0, 1.0)
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	if move_mag > 0.01:
		velocity.x = direction.x * move_speed * move_mag
		velocity.z = direction.z * move_speed * move_mag
		bob_timer += delta * bob_speed
		head.position.y = head_base_y + sin(bob_timer) * bob_amount
		GameState.mark_tutorial("walk")
	else:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
		head.position.y = move_toward(head.position.y, head_base_y, delta * 1.4)

	move_and_slide()
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	_animate_tobi(delta, horiz_speed)
	_update_prompt()

func _update_prompt() -> void:
	if hud.has_method("is_dialogue_active") and hud.is_dialogue_active():
		hud.set_prompt("")
		if hud.has_method("set_context_action"):
			hud.set_context_action("NEXT", true)
		return
	if interact_ray.is_colliding():
		var target := interact_ray.get_collider()
		if target and target.has_method("interact"):
			var verb: String = "Inspect"
			if "prompt_verb" in target and target.prompt_verb != "":
				verb = target.prompt_verb
			if GameState.is_mobile():
				hud.set_prompt("%s: %s" % [verb, target.display_name])
			else:
				hud.set_prompt("[E / Click] %s: %s" % [verb, target.display_name])
			if hud.has_method("set_context_action"):
				hud.set_context_action(verb.to_upper(), true)
			return
	hud.set_prompt("")
	if hud.has_method("set_context_action"):
		hud.set_context_action("INTERACT", false)

func _interact_with(target: Object) -> void:
	if target == null or not target.has_method("interact"):
		return
	_reach_timer = 0.55
	var result: Dictionary = target.interact()
	var next_scene: String = result.get("target_scene", "")
	if next_scene != "":
		is_transitioning = true
		hud.set_prompt("")
		GameState.pending_spawn = result.get("target_spawn", "")
		if camera:
			var tw_cam := create_tween().set_parallel(true)
			tw_cam.tween_property(camera, "fov", max(min_fov, camera.fov - 10.0), 0.62).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		WorldFX.swing_door_open(target as Node3D, func() -> void:
			if hud.has_method("transition_to_scene"):
				hud.transition_to_scene(next_scene)
			else:
				get_tree().change_scene_to_file(next_scene)
		)
	elif result.has("anim_hatch") and result["anim_hatch"] is Node3D:
		is_transitioning = true
		hud.set_prompt("")
		WorldFX.attach_and_spin_valve_wheel(result["anim_hatch"] as Node3D, func() -> void:
			is_transitioning = false
			hud.show_dialogue(result)
		)
	else:
		hud.show_dialogue(result)

func _try_interact() -> void:
	if hud.has_method("is_doc_open") and hud.is_doc_open():
		hud._doc_reader.close_doc()
		return
	if hud.has_method("is_dialogue_active") and hud.is_dialogue_active():
		hud.advance_dialogue()
		return
	if interact_ray.is_colliding():
		_interact_with(interact_ray.get_collider())

func _try_click_interact(screen_pos: Vector2) -> void:
	if hud.has_method("is_dialogue_active") and hud.is_dialogue_active():
		return
	if not camera:
		return
	var origin: Vector3 = camera.project_ray_origin(screen_pos)
	var end: Vector3 = origin + camera.project_ray_normal(screen_pos) * 9.0
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit and hit.has("collider"):
		_interact_with(hit["collider"])

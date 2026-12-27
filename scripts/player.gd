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
var _tobi_sprite: Sprite3D = null
var _tobi_label: Label3D = null
var _spring_arm: SpringArm3D = null
var _t: float = 0.0

# Procedural limb pivots for Officer Tobi walk & idle animation
var _arm_l: Node3D = null
var _arm_r: Node3D = null
var _leg_l: Node3D = null
var _leg_r: Node3D = null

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
	var tobi_tex: Texture2D = load("res://assets/art/sprites/tobi_full.png")
	if tobi_tex == null:
		return
	_tobi_model = Node3D.new()
	_tobi_model.name = "TobiModel"
	# Feet planted squarely on floor (y=0); Player origin sits at y=0.95
	_tobi_model.position = Vector3(0.0, -0.95, 0.0)
	add_child(_tobi_model)

	_tobi_sprite = Sprite3D.new()
	_tobi_sprite.name = "CartoonSprite"
	_tobi_sprite.texture = tobi_tex
	var target_h: float = 1.82
	_tobi_sprite.pixel_size = target_h / float(max(1, tobi_tex.get_height()))
	_tobi_sprite.centered = true
	_tobi_sprite.offset = Vector2(0.0, float(tobi_tex.get_height()) * 0.5)
	_tobi_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_tobi_sprite.shaded = false
	_tobi_sprite.transparent = true
	_tobi_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	_tobi_model.add_child(_tobi_sprite)

	# Grounded soft shadow disc right beneath Officer Tobi's boots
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
		_tobi_model.add_child(sh)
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
		if hud.has_method("is_settings_open") and hud.is_settings_open():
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

func _animate_tobi(delta: float, horiz_speed: float) -> void:
	_t += delta
	if _tobi_sprite == null:
		return
	if horiz_speed > 0.2:
		walk_phase += delta * (7.5 + horiz_speed * 0.9)
		var hop: float = abs(sin(walk_phase)) * 0.075
		var waddle: float = sin(walk_phase) * 0.055
		var stretch: float = abs(sin(walk_phase)) * 0.028
		_tobi_sprite.position.y = lerp(_tobi_sprite.position.y, hop, delta * 14.0)
		_tobi_sprite.rotation.z = lerp(_tobi_sprite.rotation.z, waddle, delta * 12.0)
		_tobi_sprite.scale.y = lerp(_tobi_sprite.scale.y, 1.0 + stretch, delta * 12.0)
		_tobi_sprite.scale.x = lerp(_tobi_sprite.scale.x, 1.0 - stretch * 0.55, delta * 12.0)
		var local_v: Vector3 = transform.basis.inverse() * velocity
		if abs(local_v.x) > 0.35:
			_tobi_sprite.flip_h = (local_v.x < 0.0)
	else:
		var breathe: float = sin(_t * 1.9) * 0.016
		_tobi_sprite.position.y = lerp(_tobi_sprite.position.y, 0.0, delta * 10.0)
		_tobi_sprite.rotation.z = lerp(_tobi_sprite.rotation.z, 0.0, delta * 8.0)
		_tobi_sprite.scale.y = lerp(_tobi_sprite.scale.y, 1.0 + breathe, delta * 6.0)
		_tobi_sprite.scale.x = lerp(_tobi_sprite.scale.x, 1.0 - breathe * 0.55, delta * 6.0)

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
		return
	if interact_ray.is_colliding():
		var target := interact_ray.get_collider()
		if target and target.has_method("interact"):
			var verb: String = "Inspect"
			if "prompt_verb" in target and target.prompt_verb != "":
				verb = target.prompt_verb
			hud.set_prompt("[E / Enter / Click] %s: %s" % [verb, target.display_name])
			return
	hud.set_prompt("")

func _interact_with(target: Object) -> void:
	if target == null or not target.has_method("interact"):
		return
	var result: Dictionary = target.interact()
	var next_scene: String = result.get("target_scene", "")
	if next_scene != "":
		is_transitioning = true
		hud.set_prompt("")
		GameState.pending_spawn = result.get("target_spawn", "")
		if hud.has_method("transition_to_scene"):
			hud.transition_to_scene(next_scene)
		else:
			get_tree().change_scene_to_file(next_scene)
	else:
		hud.show_dialogue(result)

func _try_interact() -> void:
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

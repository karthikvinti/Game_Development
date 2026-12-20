extends CharacterBody3D

@export var move_speed: float = 4.2
@export var mouse_sensitivity: float = 0.0024
@export var pan_sensitivity: float = 0.012
@export var bob_amount: float = 0.032
@export var bob_speed: float = 9.5
@export var base_fov: float = 68.0
@export var min_fov: float = 38.0
@export var max_fov: float = 86.0

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var flashlight: SpotLight3D = $Head/Flashlight
@onready var interact_ray: RayCast3D = $Head/InteractRay
@onready var hud: CanvasLayer = $"../HUD"

var pitch: float = 0.0
var roll: float = 0.0
var target_fov: float = 68.0
var bob_timer: float = 0.0
var head_base_y: float = 0.65
var is_transitioning: bool = false

var _is_left_dragging: bool = false
var _left_drag_dist: float = 0.0
var _is_tilt_dragging: bool = false
var _inspector: Node3D = null
var _tobi_model: Node3D = null
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

func _ready() -> void:
	head_base_y = head.position.y
	if camera:
		base_fov = camera.fov
		target_fov = base_fov
	# Cursor is VISIBLE by default; press ESC to hide/capture it for FPS mouse look
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_apply_pending_spawn()
	_spawn_tobi_character()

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

func _spawn_tobi_character() -> void:
	var tobi_scene: PackedScene = load("res://assets/models/tobi.glb")
	if tobi_scene == null:
		return
	_tobi_model = tobi_scene.instantiate() as Node3D
	_tobi_model.name = "TobiModel"
	# Feet planted at floor (y=0); Player origin is y=0.95. Rotate PI so Tobi faces -Z (forward)
	_tobi_model.position = Vector3(0.0, -0.95, 0.0)
	_tobi_model.rotation.y = PI
	# Hidden in first-person view; shown automatically in Camera Angles 2-6 & 3D Inspect
	_tobi_model.visible = false
	add_child(_tobi_model)

func set_character_visible(show: bool) -> void:
	if _tobi_model:
		_tobi_model.visible = show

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
	# Player position stays completely constant; room rotates around player on Y (yaw) & X (pitch)
	rotate_y(-dx * sens)
	pitch = clamp(pitch - dy * sens, -1.35, 1.35)
	head.rotation.x = pitch

func _apply_room_roll(dx: float, dy: float) -> void:
	# Right/Middle-drag tilts/rolls the room view around Z & adjusts X pitch — player stays completely still
	roll = clamp(roll + dx * 0.0032, -0.65, 0.65)
	pitch = clamp(pitch - dy * 0.0026, -1.35, 1.35)
	head.rotation.x = pitch
	head.rotation.z = roll

func _reset_camera_angles() -> void:
	pitch = 0.0
	roll = 0.0
	target_fov = base_fov
	head.rotation.x = 0.0
	head.rotation.z = 0.0

func _is_ui_blocking() -> bool:
	if hud.has_method("is_notebook_open") and hud.is_notebook_open():
		return true
	if hud.has_method("is_help_open") and hud.is_help_open():
		return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if is_transitioning:
		return

	if _inspector and _inspector.is_active:
		if _inspector.handle_input(event):
			return

	if event is InputEventKey and event.pressed and not event.echo:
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

	# Mouse strictly rotates the room view around the player (X pitch, Y yaw, Z roll) — player stays in place!
	if event is InputEventMouseMotion:
		if _is_tilt_dragging:
			_apply_room_roll(event.relative.x, event.relative.y)
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_apply_room_rotation(event.relative.x, event.relative.y, mouse_sensitivity)
		elif _is_left_dragging:
			_left_drag_dist += event.relative.length()
			_apply_room_rotation(event.relative.x, event.relative.y, mouse_sensitivity * 1.45)

	# Scroll wheel zooms FOV smoothly in/out WITHOUT moving the player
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

	# Native laptop two-finger touchpad pan gesture rotates the room smoothly in place
	if event is InputEventPanGesture:
		_apply_room_rotation(event.delta.x * 16.0, event.delta.y * 16.0, pan_sensitivity * 0.25)

	if event.is_action_pressed("ui_cancel"):
		if hud.has_method("is_help_open") and hud.is_help_open():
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

func _physics_process(delta: float) -> void:
	if is_transitioning or (_inspector and _inspector.is_active):
		return

	if not is_on_floor():
		velocity.y -= gravity * delta

	# Smooth FOV zoom interpolation (player stays completely still)
	if camera:
		camera.fov = lerp(camera.fov, target_fov, clamp(delta * 10.0, 0.0, 1.0))

	# Only keyboard (WASD / Arrows) or on-screen D-Pad moves the player position
	var moving_allowed: bool = not _is_ui_blocking()
	var input_dir := Vector2.ZERO
	if moving_allowed:
		input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if hud.has_method("get_virtual_move_vector"):
			var vdir: Vector2 = hud.get_virtual_move_vector()
			if vdir.length_squared() > 0.0:
				input_dir = (input_dir + vdir).limit_length(1.0)

	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	if direction.length_squared() > 0.001:
		velocity.x = direction.x * move_speed
		velocity.z = direction.z * move_speed
		bob_timer += delta * bob_speed
		head.position.y = head_base_y + sin(bob_timer) * bob_amount
	else:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
		head.position.y = move_toward(head.position.y, head_base_y, delta * 1.4)

	move_and_slide()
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
	var end: Vector3 = origin + camera.project_ray_normal(screen_pos) * 7.5
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit and hit.has("collider"):
		_interact_with(hit["collider"])

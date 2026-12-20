extends CharacterBody3D

@export var move_speed: float = 4.2
@export var mouse_sensitivity: float = 0.0022
@export var pan_sensitivity: float = 0.012
@export var bob_amount: float = 0.032
@export var bob_speed: float = 9.5
@export var min_eye_offset_y: float = -0.52
@export var max_eye_offset_y: float = 0.85

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var flashlight: SpotLight3D = $Head/Flashlight
@onready var interact_ray: RayCast3D = $Head/InteractRay
@onready var hud: CanvasLayer = $"../HUD"

var pitch: float = 0.0
var bob_timer: float = 0.0
var head_base_y: float = 0.65
var eye_offset_y: float = 0.0
var is_transitioning: bool = false

var _is_left_dragging: bool = false
var _left_drag_dist: float = 0.0
var _is_xy_dragging: bool = false
var _scroll_z_velocity: float = 0.0
var _pan_x_velocity: float = 0.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

func _ready() -> void:
	head_base_y = head.position.y
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_apply_pending_spawn()
	if hud.has_signal("virtual_interact_pressed"):
		hud.connect("virtual_interact_pressed", _try_interact)
	if hud.has_signal("virtual_torch_pressed"):
		hud.connect("virtual_torch_pressed", _toggle_flashlight)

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

func _apply_look_delta(dx: float, dy: float, sens: float) -> void:
	rotate_y(-dx * sens)
	pitch = clamp(pitch - dy * sens, -1.2, 1.2)
	head.rotation.x = pitch

func _is_ui_blocking() -> bool:
	if hud.has_method("is_notebook_open") and hud.is_notebook_open():
		return true
	if hud.has_method("is_help_open") and hud.is_help_open():
		return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if is_transitioning:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_H and hud.has_method("toggle_help"):
			hud.toggle_help()
			return
		if event.keycode == KEY_R:
			eye_offset_y = 0.0
			pitch = 0.0
			head.rotation.x = 0.0
			return

	# Mouse Look (yaw/pitch) + Mouse X/Y Strafe & Height Pan
	if event is InputEventMouseMotion:
		if _is_xy_dragging:
			# Mouse X -> Strafe left/right in room; Mouse Y -> Raise/lower camera eye height
			_pan_x_velocity = clamp(event.relative.x * 0.65, -7.5, 7.5)
			eye_offset_y = clamp(eye_offset_y - event.relative.y * 0.0045, min_eye_offset_y, max_eye_offset_y)
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_apply_look_delta(event.relative.x, event.relative.y, mouse_sensitivity)
		elif _is_left_dragging:
			_left_drag_dist += event.relative.length()
			_apply_look_delta(event.relative.x, event.relative.y, mouse_sensitivity * 1.45)

	# Mouse Buttons: Scroll Z, Right/Middle Drag X+Y, Left Click-to-Interact or Drag Look
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_scroll_z_velocity = clamp(_scroll_z_velocity + 3.8, -6.5, 6.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_scroll_z_velocity = clamp(_scroll_z_velocity - 3.8, -6.5, 6.5)
		elif event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
			_is_xy_dragging = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and event.pressed:
				_try_interact()
			elif Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
				if event.pressed:
					_is_left_dragging = true
					_left_drag_dist = 0.0
				else:
					_is_left_dragging = false
					# Quick click (not a drag) lets beginners point-and-click any clue, NPC, or door!
					if _left_drag_dist < 8.0 and not _is_ui_blocking():
						_try_click_interact(event.position)

	# Native laptop two-finger pan gesture look
	if event is InputEventPanGesture:
		_apply_look_delta(event.delta.x * 16.0, event.delta.y * 16.0, pan_sensitivity * 0.25)

	if event.is_action_pressed("ui_cancel"):
		if hud.has_method("is_help_open") and hud.is_help_open():
			hud.toggle_help()
		elif hud.has_method("is_notebook_open") and hud.is_notebook_open():
			hud.toggle_notebook()
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if event.is_action_pressed("toggle_notebook"):
		if hud.has_method("toggle_notebook"):
			hud.toggle_notebook()

	if event.is_action_pressed("toggle_flashlight"):
		_toggle_flashlight()

	if event.is_action_pressed("interact"):
		_try_interact()

func _physics_process(delta: float) -> void:
	if is_transitioning:
		return

	if not is_on_floor():
		velocity.y -= gravity * delta

	var moving_allowed: bool = not _is_ui_blocking()
	var input_dir := Vector2.ZERO
	if moving_allowed:
		input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if hud.has_method("get_virtual_move_vector"):
			var vdir: Vector2 = hud.get_virtual_move_vector()
			if vdir.length_squared() > 0.0:
				input_dir = (input_dir + vdir).limit_length(1.0)

	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var forward_vec := -transform.basis.z
	var right_vec := transform.basis.x

	# Combine keyboard/D-pad + mouse Scroll-Z + mouse X-strafe smoothly
	var target_vx: float = direction.x * move_speed + forward_vec.x * _scroll_z_velocity + right_vec.x * _pan_x_velocity
	var target_vz: float = direction.z * move_speed + forward_vec.z * _scroll_z_velocity + right_vec.z * _pan_x_velocity

	_scroll_z_velocity = move_toward(_scroll_z_velocity, 0.0, delta * 14.0)
	_pan_x_velocity = move_toward(_pan_x_velocity, 0.0, delta * 18.0)

	if moving_allowed and (abs(target_vx) > 0.02 or abs(target_vz) > 0.02):
		velocity.x = target_vx
		velocity.z = target_vz
		if direction.length_squared() > 0.01:
			bob_timer += delta * bob_speed
			head.position.y = head_base_y + eye_offset_y + sin(bob_timer) * bob_amount
		else:
			head.position.y = move_toward(head.position.y, head_base_y + eye_offset_y, delta * 1.4)
	else:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
		head.position.y = move_toward(head.position.y, head_base_y + eye_offset_y, delta * 1.4)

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
			hud.set_prompt("[E / Click] %s: %s" % [verb, target.display_name])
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

extends CharacterBody3D

@export var move_speed: float = 4.2
@export var mouse_sensitivity: float = 0.0022
@export var pan_sensitivity: float = 0.012
@export var bob_amount: float = 0.032
@export var bob_speed: float = 9.5

@onready var head: Node3D = $Head
@onready var flashlight: SpotLight3D = $Head/Flashlight
@onready var interact_ray: RayCast3D = $Head/InteractRay
@onready var hud: CanvasLayer = $"../HUD"

var pitch: float = 0.0
var bob_timer: float = 0.0
var head_base_y: float = 0.65
var is_transitioning: bool = false
var _is_dragging_look: bool = false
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

func _unhandled_input(event: InputEvent) -> void:
	if is_transitioning:
		return

	# Standard captured mouse look
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_apply_look_delta(event.relative.x, event.relative.y, mouse_sensitivity)
		elif _is_dragging_look:
			_apply_look_delta(event.relative.x, event.relative.y, mouse_sensitivity * 1.45)

	# Laptop touchpad click-and-drag look when cursor is visible
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_is_dragging_look = event.pressed
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			elif not (hud.has_method("is_notebook_open") and hud.is_notebook_open()):
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# Native laptop two-finger touchpad pan gesture look
	if event is InputEventPanGesture:
		_apply_look_delta(event.delta.x * 16.0, event.delta.y * 16.0, pan_sensitivity * 0.25)

	if event.is_action_pressed("ui_cancel"):
		if hud.has_method("is_notebook_open") and hud.is_notebook_open():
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

	var moving_allowed: bool = not (hud.has_method("is_notebook_open") and hud.is_notebook_open())
	var input_dir := Vector2.ZERO
	if moving_allowed:
		input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if hud.has_method("get_virtual_move_vector"):
			var vdir: Vector2 = hud.get_virtual_move_vector()
			if vdir.length_squared() > 0.0:
				input_dir = (input_dir + vdir).limit_length(1.0)
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	if direction:
		velocity.x = direction.x * move_speed
		velocity.z = direction.z * move_speed
		bob_timer += delta * bob_speed
		head.position.y = head_base_y + sin(bob_timer) * bob_amount
	else:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
		head.position.y = move_toward(head.position.y, head_base_y, delta * 0.4)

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
			hud.set_prompt("[E] %s: %s" % [verb, target.display_name])
			return
	hud.set_prompt("")

func _try_interact() -> void:
	# If a live conversation is already open, pressing E advances the live sentence!
	if hud.has_method("is_dialogue_active") and hud.is_dialogue_active():
		hud.advance_dialogue()
		return
	if interact_ray.is_colliding():
		var target := interact_ray.get_collider()
		if target and target.has_method("interact"):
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

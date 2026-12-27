extends Control

@export var base_radius: float = 92.0
@export var knob_radius: float = 38.0
@export var max_radius: float = 66.0
@export var deadzone: float = 0.10

var output: Vector2 = Vector2.ZERO
var _knob_offset: Vector2 = Vector2.ZERO
var _touch_index: int = -1
var _mouse_dragging: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	apply_scale_preset(GameState.joystick_scale)

func apply_scale_preset(scale_factor: float) -> void:
	base_radius = 92.0 * scale_factor
	knob_radius = 38.0 * scale_factor
	max_radius = 66.0 * scale_factor
	var box: float = (base_radius + 22.0) * 2.0
	custom_minimum_size = Vector2(box, box)
	size = Vector2(box, box)
	if get_parent() is Control:
		var p: Control = get_parent() as Control
		p.offset_left = 18.0
		p.offset_bottom = -16.0
		p.offset_right = 18.0 + box
		p.offset_top = -16.0 - box
	queue_redraw()

func _draw() -> void:
	var c: Vector2 = size * 0.5
	var active: bool = (_touch_index != -1 or _mouse_dragging)

	# Outer translucent ring base (Free Fire / BGMI large analog pad)
	draw_circle(c, base_radius, Color(0.05, 0.07, 0.11, 0.46 if active else 0.30))
	draw_arc(c, base_radius, 0.0, TAU, 56, Color(0.95, 0.86, 0.62, 0.78 if active else 0.48), 3.0, true)
	draw_arc(c, base_radius * 0.5, 0.0, TAU, 36, Color(0.95, 0.86, 0.62, 0.24), 1.8, true)

	# Subtle N / S / E / W directional ticks
	var tick_col := Color(0.95, 0.86, 0.62, 0.62)
	for ang in [0.0, PI * 0.5, PI, PI * 1.5]:
		var d := Vector2(cos(ang), sin(ang))
		draw_line(c + d * (base_radius - 14.0), c + d * (base_radius - 4.0), tick_col, 2.5, true)

	# Inner draggable thumb knob
	var kp: Vector2 = c + _knob_offset
	draw_circle(kp, knob_radius, Color(0.96, 0.84, 0.54, 0.78 if active else 0.52))
	draw_arc(kp, knob_radius, 0.0, TAU, 36, Color(1.0, 0.96, 0.86, 0.95 if active else 0.7), 2.5, true)
	draw_circle(kp, knob_radius * 0.36, Color(1.0, 0.98, 0.92, 0.78 if active else 0.48))

func _update_from_local(local_pos: Vector2) -> void:
	var c: Vector2 = size * 0.5
	var delta: Vector2 = local_pos - c
	var dist: float = delta.length()
	if dist > max_radius:
		delta = delta / dist * max_radius
	_knob_offset = delta
	var raw: Vector2 = delta / max_radius
	output = Vector2.ZERO if raw.length() < deadzone else raw
	queue_redraw()

func _reset() -> void:
	_touch_index = -1
	_mouse_dragging = false
	_knob_offset = Vector2.ZERO
	output = Vector2.ZERO
	queue_redraw()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		if _touch_index != -1 or _mouse_dragging:
			_reset()
		return

	if event is InputEventScreenTouch:
		var local_p: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if event.pressed:
			if _touch_index == -1 and local_p.distance_to(size * 0.5) <= base_radius * 1.45:
				_touch_index = event.index
				_update_from_local(local_p)
				get_viewport().set_input_as_handled()
		elif event.index == _touch_index:
			_reset()
			get_viewport().set_input_as_handled()

	elif event is InputEventScreenDrag:
		if event.index == _touch_index:
			var local_p: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
			_update_from_local(local_p)
			get_viewport().set_input_as_handled()

	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var local_p: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
			if event.pressed:
				if local_p.distance_to(size * 0.5) <= base_radius * 1.3:
					_mouse_dragging = true
					_update_from_local(local_p)
					get_viewport().set_input_as_handled()
			elif _mouse_dragging:
				_reset()
				get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion and _mouse_dragging and event.device != InputEvent.DEVICE_ID_EMULATION:
		var local_p: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		_update_from_local(local_p)
		get_viewport().set_input_as_handled()

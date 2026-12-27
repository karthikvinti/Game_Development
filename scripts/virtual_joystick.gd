extends Control

@export var base_radius: float = 66.0
@export var knob_radius: float = 26.0
@export var max_radius: float = 48.0
@export var deadzone: float = 0.12

var output: Vector2 = Vector2.ZERO
var _knob_offset: Vector2 = Vector2.ZERO
var _touch_index: int = -1
var _mouse_dragging: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(168, 168)
	size = Vector2(168, 168)
	queue_redraw()

func _draw() -> void:
	var c: Vector2 = size * 0.5
	var active: bool = (_touch_index != -1 or _mouse_dragging)

	# Outer translucent ring base (Free Fire / BGMI analog pad style)
	draw_circle(c, base_radius, Color(0.06, 0.08, 0.12, 0.42 if active else 0.28))
	draw_arc(c, base_radius, 0.0, TAU, 48, Color(0.95, 0.86, 0.62, 0.72 if active else 0.42), 2.5, true)
	draw_arc(c, base_radius * 0.48, 0.0, TAU, 32, Color(0.95, 0.86, 0.62, 0.22), 1.5, true)

	# Subtle N / S / E / W tick markers
	var tick_col := Color(0.95, 0.86, 0.62, 0.55)
	for ang in [0.0, PI * 0.5, PI, PI * 1.5]:
		var d := Vector2(cos(ang), sin(ang))
		draw_line(c + d * (base_radius - 11.0), c + d * (base_radius - 3.0), tick_col, 2.0, true)

	# Inner draggable thumb knob
	var kp: Vector2 = c + _knob_offset
	draw_circle(kp, knob_radius, Color(0.96, 0.84, 0.54, 0.72 if active else 0.48))
	draw_arc(kp, knob_radius, 0.0, TAU, 32, Color(1.0, 0.96, 0.86, 0.92 if active else 0.65), 2.2, true)
	draw_circle(kp, knob_radius * 0.36, Color(1.0, 0.98, 0.92, 0.75 if active else 0.45))

func _update_from_local(local_pos: Vector2) -> void:
	var c: Vector2 = size * 0.5
	var delta: Vector2 = local_pos - c
	var dist: float = delta.length()
	if dist > max_radius:
		delta = delta / dist * max_radius
	_knob_offset = delta
	var raw: Vector2 = delta / max_radius
	if raw.length() < deadzone:
		output = Vector2.ZERO
	else:
		output = raw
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

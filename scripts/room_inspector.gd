extends Node3D

@export var center_point: Vector3 = Vector3(0.0, 1.35, 0.0)
@export var default_angles_deg: Vector3 = Vector3(-24.0, 32.0, 0.0)
@export var default_distance: float = 10.2
@export var min_distance: float = 3.2
@export var max_distance: float = 24.0
@export var orbit_speed: float = 0.0085

var is_active: bool = false
var show_axes: bool = false
var axis_mode: String = "FREE" # "FREE", "X", "Y", "Z"
var angles_deg: Vector3 = Vector3(-28.0, 38.0, 0.0)
var distance: float = 12.5

var _pivot: Node3D
var _cam: Camera3D
var _axis_root: Node3D
var _player_cam: Camera3D
var _hud: CanvasLayer
var _root_scene: Node3D
var _ui_bar: PanelContainer
var _readout: Label
var _axis_buttons: Dictionary = {}
var _dragging: bool = false

# Cutaway wall/ceiling buckets (node -> original visible state)
var _buckets: Dictionary = {
	"north": [],
	"south": [],
	"east": [],
	"west": [],
	"ceiling": [],
}
var _orig_visible: Dictionary = {}

func setup(player_cam: Camera3D, hud_node: CanvasLayer) -> void:
	_player_cam = player_cam
	_hud = hud_node
	_root_scene = get_tree().current_scene as Node3D
	if _root_scene == null:
		_root_scene = get_parent() as Node3D

	angles_deg = default_angles_deg
	distance = default_distance

	_pivot = Node3D.new()
	_pivot.name = "InspectorPivot"
	_pivot.position = center_point
	add_child(_pivot)

	_cam = Camera3D.new()
	_cam.name = "InspectorCamera"
	_cam.fov = 56.0
	_cam.position = Vector3(0.0, 0.0, distance)
	_pivot.add_child(_cam)

	_build_axis_gizmo()
	_collect_cutaway_nodes()
	_build_ui_bar()
	_apply_transform()
	set_process(false)

func _make_axis_rod(nm: String, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	bm.material = mat
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = bm
	mi.position = pos
	return mi

func _build_axis_gizmo() -> void:
	_axis_root = Node3D.new()
	_axis_root.name = "AxisGizmo"
	_axis_root.position = center_point
	_axis_root.visible = false
	_axis_root.add_child(_make_axis_rod("AxisX", Vector3(14.0, 0.035, 0.035), Vector3.ZERO, Color(0.95, 0.25, 0.25)))
	_axis_root.add_child(_make_axis_rod("AxisY", Vector3(0.035, 5.8, 0.035), Vector3(0.0, 1.5, 0.0), Color(0.28, 0.92, 0.34)))
	_axis_root.add_child(_make_axis_rod("AxisZ", Vector3(0.035, 0.035, 14.0), Vector3.ZERO, Color(0.28, 0.56, 1.0)))
	add_child(_axis_root)

func _collect_cutaway_nodes() -> void:
	if _root_scene == null:
		return
	var stack: Array[Node] = [_root_scene]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Node3D and cur != self:
			var nm: String = cur.name
			var bucket: String = _classify_node(nm)
			if bucket != "":
				_buckets[bucket].append(cur)
				if not _orig_visible.has(cur):
					_orig_visible[cur] = (cur as Node3D).visible
				# Don't descend into a matched wall container (e.g. WallNorth -> Col/Mesh)
				continue
		for ch in cur.get_children():
			stack.append(ch)

func _classify_node(nm: String) -> String:
	# Skip colliders so we never touch physics shapes unnecessarily
	if nm.ends_with("Col") or nm == "Colliders" or nm == "Interactables":
		return ""
	if nm.begins_with("Ceiling") or nm.begins_with("RidgeBeam") or nm.begins_with("Truss") \
		or nm.begins_with("Corbel") or nm.begins_with("Gusset") or nm.begins_with("Girder") \
		or nm == "WallN_Gable" or nm == "WallS_Gable" or nm == "WallN_Header" or nm == "WallW_Header":
		return "ceiling"
	if nm == "WallNorth" or nm == "Wall_North" or nm == "Dado_North" \
		or nm.begins_with("WallN_") or nm.begins_with("WinN_"):
		return "north"
	if nm == "WallSouth" or nm == "Wall_South" or nm == "Dado_South" \
		or nm.begins_with("WallS_"):
		return "south"
	if nm == "WallWest" or nm == "Wall_West" or nm == "Dado_West" \
		or nm.begins_with("WallW_") or nm.begins_with("WinW_"):
		return "west"
	if nm == "WallEast" or nm == "Wall_East" or nm == "Dado_East" \
		or nm.begins_with("WallE_"):
		return "east"
	return ""

func _build_ui_bar() -> void:
	if _hud == null:
		return
	_ui_bar = PanelContainer.new()
	_ui_bar.anchor_left = 0.5
	_ui_bar.anchor_right = 0.5
	_ui_bar.anchor_top = 1.0
	_ui_bar.anchor_bottom = 1.0
	_ui_bar.offset_left = -350.0
	_ui_bar.offset_right = 350.0
	_ui_bar.offset_top = -94.0
	_ui_bar.offset_bottom = -14.0
	_ui_bar.visible = false

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_ui_bar.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	_readout = Label.new()
	_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_readout.add_theme_font_size_override("font_size", 13)
	_readout.modulate = Color(0.95, 0.88, 0.72, 1.0)
	vbox.add_child(_readout)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	vbox.add_child(row)

	var modes := [
		["FREE", "FREE Orbit", Color(0.9, 0.9, 0.92)],
		["X", "X-Axis", Color(1.0, 0.45, 0.42)],
		["Y", "Y-Axis", Color(0.42, 0.95, 0.5)],
		["Z", "Z-Axis", Color(0.45, 0.7, 1.0)],
	]
	for entry in modes:
		var m_id: String = entry[0]
		var btn := Button.new()
		btn.text = entry[1]
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_color_override("font_color", entry[2])
		btn.pressed.connect(func() -> void: set_axis_mode(m_id))
		row.add_child(btn)
		_axis_buttons[m_id] = btn

	var reset_btn := Button.new()
	reset_btn.text = "Reset [R]"
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.pressed.connect(reset_view)
	row.add_child(reset_btn)

	var axes_btn := Button.new()
	axes_btn.text = "Axes [G]"
	axes_btn.focus_mode = Control.FOCUS_NONE
	axes_btn.pressed.connect(toggle_axes)
	row.add_child(axes_btn)

	var exit_btn := Button.new()
	exit_btn.text = "Exit [V]"
	exit_btn.focus_mode = Control.FOCUS_NONE
	exit_btn.pressed.connect(toggle)
	row.add_child(exit_btn)

	_hud.add_child(_ui_bar)
	_update_readout()
	_refresh_axis_highlights()

func set_axis_mode(mode: String) -> void:
	axis_mode = mode
	_refresh_axis_highlights()
	_update_readout()

func _refresh_axis_highlights() -> void:
	for key in _axis_buttons.keys():
		var b: Button = _axis_buttons[key]
		b.modulate = Color(1.25, 1.25, 1.25, 1.0) if key == axis_mode else Color(0.72, 0.72, 0.76, 0.85)

func reset_view() -> void:
	angles_deg = default_angles_deg
	distance = default_distance
	_apply_transform()
	_update_readout()

func toggle_axes() -> void:
	show_axes = not show_axes
	if _axis_root:
		_axis_root.visible = is_active and show_axes

func toggle() -> void:
	is_active = not is_active
	_dragging = false
	set_process(is_active)

	if _axis_root:
		_axis_root.visible = is_active and show_axes
	if _ui_bar:
		_ui_bar.visible = is_active

	if is_active:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _cam:
			_cam.make_current()
		if _hud and _hud.has_method("set_prompt"):
			_hud.set_prompt("")
		_apply_transform()
		_update_cutaway()
		_update_readout()
	else:
		_restore_cutaway()
		if _player_cam:
			_player_cam.make_current()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func handle_input(event: InputEvent) -> bool:
	if not is_active:
		return false

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_X:
			set_axis_mode("X")
			return true
		if event.keycode == KEY_Y:
			set_axis_mode("Y")
			return true
		if event.keycode == KEY_Z:
			set_axis_mode("Z")
			return true
		if event.keycode == KEY_R:
			reset_view()
			return true
		if event.keycode == KEY_G:
			toggle_axes()
			return true
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_V:
			toggle()
			return true

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			distance = clamp(distance - 0.9, min_distance, max_distance)
			_apply_transform()
			_update_readout()
			return true
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			distance = clamp(distance + 0.9, min_distance, max_distance)
			_apply_transform()
			_update_readout()
			return true
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_dragging = event.pressed
			return true

	if event is InputEventMouseMotion and _dragging:
		var dx: float = event.relative.x
		var dy: float = event.relative.y
		var deg_scale: float = rad_to_deg(orbit_speed)
		if axis_mode == "X":
			angles_deg.x = wrapf(angles_deg.x - dy * deg_scale, -180.0, 180.0)
		elif axis_mode == "Y":
			angles_deg.y = wrapf(angles_deg.y - dx * deg_scale, -180.0, 180.0)
		elif axis_mode == "Z":
			angles_deg.z = wrapf(angles_deg.z + dx * deg_scale, -180.0, 180.0)
		else:
			angles_deg.y = wrapf(angles_deg.y - dx * deg_scale, -180.0, 180.0)
			angles_deg.x = clamp(angles_deg.x - dy * deg_scale, -85.0, 85.0)
		_apply_transform()
		_update_readout()
		return true

	return false

func _apply_transform() -> void:
	if _pivot == null or _cam == null:
		return
	_pivot.rotation_degrees = angles_deg
	_cam.position = Vector3(0.0, 0.0, distance)

func _process(_delta: float) -> void:
	if is_active:
		_update_cutaway()

func _update_cutaway() -> void:
	if _cam == null:
		return
	var dir: Vector3 = (_cam.global_position - center_point).normalized()
	_set_bucket_visible("north", dir.z > -0.22)
	_set_bucket_visible("south", dir.z < 0.22)
	_set_bucket_visible("west", dir.x > -0.22)
	_set_bucket_visible("east", dir.x < 0.22)
	_set_bucket_visible("ceiling", dir.y < 0.14)

func _set_bucket_visible(bucket: String, show: bool) -> void:
	for node in _buckets.get(bucket, []):
		if is_instance_valid(node):
			(node as Node3D).visible = show and bool(_orig_visible.get(node, true))

func _restore_cutaway() -> void:
	for node in _orig_visible.keys():
		if is_instance_valid(node):
			(node as Node3D).visible = bool(_orig_visible[node])

func _update_readout() -> void:
	if _readout == null:
		return
	_readout.text = "3D ROOM INSPECT  ·  Drag to Rotate [%s]   |   X: %d°   Y: %d°   Z: %d°   |   Zoom: %.1fm" % [
		axis_mode,
		int(round(angles_deg.x)),
		int(round(angles_deg.y)),
		int(round(angles_deg.z)),
		distance,
	]

extends CanvasLayer

@export var room_title: String = "GRAND LOBBY"
@export var room_subtitle: String = "Kestrel Ridge Station"
@export var chars_per_second: float = 42.0

@onready var prompt_label: Label = $PromptLabel
@onready var speaker_label: Label = $DialoguePanel/VBox/SpeakerLabel
@onready var text_label: Label = $DialoguePanel/VBox/TextLabel
@onready var dialogue_panel: PanelContainer = $DialoguePanel
@onready var clue_label: Label = $ClueCounter
@onready var controls_hint: Label = $ControlsHint

var toast_timer: float = 0.0
var auto_close_timer: float = 0.0

# Live streaming conversation state
var _active_lines: Array[String] = []
var _line_index: int = 0
var _full_text: String = ""
var _shown_chars: float = 0.0
var _is_typing: bool = false
var _active_npc: Node = null
var _pending_clue_id: String = ""
var _pending_clue_summary: String = ""

# Dynamic UI references
var fade_rect: ColorRect
var room_banner: Label
var toast_label: Label
var notebook_panel: PanelContainer
var notebook_list: Label
var next_btn: Button
var line_progress_label: Label

# Touch / On-screen D-Pad state
var pad_up: bool = false
var pad_down: bool = false
var pad_left: bool = false
var pad_right: bool = false

signal virtual_interact_pressed()
signal virtual_torch_pressed()

func _ready() -> void:
	prompt_label.text = ""
	dialogue_panel.visible = false
	controls_hint.text = "WASD/Arrows Move · Drag Look · F Torch · E Talk · TAB Notes"
	_build_dynamic_ui()
	_update_clue_label()
	GameState.mark_visited(room_title)
	_show_room_banner()
	_fade_in()

func _make_pad_button(label_text: String, pos: Vector2, btn_size: Vector2) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.position = pos
	btn.size = btn_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.modulate = Color(1, 1, 1, 0.72)
	btn.add_theme_font_size_override("font_size", 18)
	return btn

func _build_dynamic_ui() -> void:
	# Room title banner (top-center)
	room_banner = Label.new()
	room_banner.anchor_left = 0.5
	room_banner.anchor_right = 0.5
	room_banner.offset_left = -300.0
	room_banner.offset_right = 300.0
	room_banner.offset_top = 48.0
	room_banner.offset_bottom = 112.0
	room_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_banner.text = "%s\n%s" % [room_title.to_upper(), room_subtitle]
	room_banner.add_theme_font_size_override("font_size", 20)
	room_banner.modulate = Color(0.95, 0.9, 0.78, 0.0)
	add_child(room_banner)

	# Clue toast (top-left under counter)
	toast_label = Label.new()
	toast_label.offset_left = 20.0
	toast_label.offset_top = 48.0
	toast_label.offset_right = 500.0
	toast_label.offset_bottom = 80.0
	toast_label.add_theme_font_size_override("font_size", 14)
	toast_label.modulate = Color(1.0, 0.82, 0.45, 0.0)
	add_child(toast_label)

	# Conversation footer row inside DialoguePanel
	var vbox := $DialoguePanel/VBox as VBoxContainer
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 12)

	line_progress_label = Label.new()
	line_progress_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line_progress_label.modulate = Color(0.84, 0.78, 0.64, 0.88)
	line_progress_label.add_theme_font_size_override("font_size", 12)
	footer.add_child(line_progress_label)

	next_btn = Button.new()
	next_btn.text = "[E] Next ▸"
	next_btn.focus_mode = Control.FOCUS_NONE
	next_btn.pressed.connect(advance_dialogue)
	footer.add_child(next_btn)
	vbox.add_child(footer)

	# Make DialoguePanel slightly taller for comfortable live sentences
	dialogue_panel.offset_top = -128.0
	dialogue_panel.offset_bottom = -16.0
	prompt_label.offset_top = -164.0
	prompt_label.offset_bottom = -134.0

	# Translucent On-Screen D-Pad (bottom-left) for Arrows / Touchpad / Touch users
	var pad_anchor := Control.new()
	pad_anchor.anchor_top = 1.0
	pad_anchor.anchor_bottom = 1.0
	pad_anchor.offset_left = 18.0
	pad_anchor.offset_top = -158.0
	pad_anchor.offset_right = 182.0
	pad_anchor.offset_bottom = -14.0
	add_child(pad_anchor)

	var btn_up := _make_pad_button("▲", Vector2(54, 0), Vector2(46, 44))
	var btn_down := _make_pad_button("▼", Vector2(54, 96), Vector2(46, 44))
	var btn_left := _make_pad_button("◀", Vector2(4, 48), Vector2(46, 44))
	var btn_right := _make_pad_button("▶", Vector2(104, 48), Vector2(46, 44))

	btn_up.button_down.connect(func() -> void: pad_up = true)
	btn_up.button_up.connect(func() -> void: pad_up = false)
	btn_up.mouse_exited.connect(func() -> void: pad_up = false)

	btn_down.button_down.connect(func() -> void: pad_down = true)
	btn_down.button_up.connect(func() -> void: pad_down = false)
	btn_down.mouse_exited.connect(func() -> void: pad_down = false)

	btn_left.button_down.connect(func() -> void: pad_left = true)
	btn_left.button_up.connect(func() -> void: pad_left = false)
	btn_left.mouse_exited.connect(func() -> void: pad_left = false)

	btn_right.button_down.connect(func() -> void: pad_right = true)
	btn_right.button_up.connect(func() -> void: pad_right = false)
	btn_right.mouse_exited.connect(func() -> void: pad_right = false)

	pad_anchor.add_child(btn_up)
	pad_anchor.add_child(btn_down)
	pad_anchor.add_child(btn_left)
	pad_anchor.add_child(btn_right)

	# Compact Action Buttons (bottom-right) for Touchpad / Touch users
	var act_anchor := Control.new()
	act_anchor.anchor_left = 1.0
	act_anchor.anchor_right = 1.0
	act_anchor.anchor_top = 1.0
	act_anchor.anchor_bottom = 1.0
	act_anchor.offset_left = -168.0
	act_anchor.offset_top = -114.0
	act_anchor.offset_right = -18.0
	act_anchor.offset_bottom = -16.0
	add_child(act_anchor)

	var btn_talk := _make_pad_button("E  Talk", Vector2(0, 0), Vector2(142, 42))
	btn_talk.add_theme_font_size_override("font_size", 14)
	btn_talk.pressed.connect(func() -> void: emit_signal("virtual_interact_pressed"))

	var btn_torch := _make_pad_button("F  Torch", Vector2(0, 50), Vector2(142, 42))
	btn_torch.add_theme_font_size_override("font_size", 14)
	btn_torch.pressed.connect(func() -> void: emit_signal("virtual_torch_pressed"))

	act_anchor.add_child(btn_talk)
	act_anchor.add_child(btn_torch)

	# Case Notebook overlay
	notebook_panel = PanelContainer.new()
	notebook_panel.anchor_left = 0.5
	notebook_panel.anchor_top = 0.5
	notebook_panel.anchor_right = 0.5
	notebook_panel.anchor_bottom = 0.5
	notebook_panel.offset_left = -310.0
	notebook_panel.offset_top = -200.0
	notebook_panel.offset_right = 310.0
	notebook_panel.offset_bottom = 200.0
	notebook_panel.visible = false

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	notebook_panel.add_child(margin)

	var nb_vbox := VBoxContainer.new()
	nb_vbox.add_theme_constant_override("separation", 12)
	margin.add_child(nb_vbox)

	var header := Label.new()
	header.text = "CASE NOTEBOOK — MAYA RAO  [TAB / ESC to Close]"
	header.add_theme_font_size_override("font_size", 17)
	header.modulate = Color(0.96, 0.82, 0.52, 1.0)
	nb_vbox.add_child(header)

	notebook_list = Label.new()
	notebook_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notebook_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	notebook_list.add_theme_font_size_override("font_size", 15)
	nb_vbox.add_child(notebook_list)
	add_child(notebook_panel)

	# Screen fade overlay
	fade_rect = ColorRect.new()
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.color = Color(0.02, 0.03, 0.05, 1.0)
	add_child(fade_rect)

func get_virtual_move_vector() -> Vector2:
	var x: float = (1.0 if pad_right else 0.0) - (1.0 if pad_left else 0.0)
	var y: float = (1.0 if pad_down else 0.0) - (1.0 if pad_up else 0.0)
	return Vector2(x, y)

func _fade_in() -> void:
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 0.0, 0.55)

func transition_to_scene(scene_path: String) -> void:
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0, 0.4)
	tw.tween_callback(func() -> void:
		get_tree().change_scene_to_file(scene_path)
	)

func _show_room_banner() -> void:
	var tw := create_tween()
	tw.tween_property(room_banner, "modulate:a", 0.95, 0.6)
	tw.tween_interval(2.6)
	tw.tween_property(room_banner, "modulate:a", 0.0, 1.0)

func _process(delta: float) -> void:
	# Live streaming typewriter sentence update
	if _is_typing and dialogue_panel.visible:
		_shown_chars += delta * chars_per_second
		var count: int = int(_shown_chars)
		if count >= _full_text.length():
			text_label.text = _full_text
			_is_typing = false
			if _active_npc and _active_npc.has_method("start_talking"):
				_active_npc.start_talking(0.8)
			_update_footer()
			if _line_index >= _active_lines.size() - 1:
				auto_close_timer = 7.5
		else:
			text_label.text = _full_text.substr(0, count)
			# Keep active NPC gesturing while sentences stream live!
			if _active_npc and _active_npc.has_method("start_talking"):
				_active_npc.start_talking(0.5)
	elif dialogue_panel.visible and auto_close_timer > 0.0:
		auto_close_timer -= delta
		if auto_close_timer <= 0.0:
			_close_dialogue()

	if toast_timer > 0.0:
		toast_timer -= delta
		if toast_timer <= 0.0:
			var tw := create_tween()
			tw.tween_property(toast_label, "modulate:a", 0.0, 0.6)

func set_prompt(text: String) -> void:
	prompt_label.text = text

func is_dialogue_active() -> bool:
	return dialogue_panel.visible

func show_dialogue(data: Dictionary) -> void:
	if _active_npc and _active_npc != data.get("npc", null) and _active_npc.has_method("stop_talking"):
		_active_npc.stop_talking()

	_active_npc = data.get("npc", null)
	speaker_label.text = str(data.get("speaker", "Aarav")).to_upper()

	_active_lines.clear()
	var incoming = data.get("lines", null)
	if incoming is Array and incoming.size() > 0:
		for item in incoming:
			_active_lines.append(str(item))
	else:
		_active_lines.append(str(data.get("text", "")))

	_pending_clue_id = str(data.get("clue_id", ""))
	_pending_clue_summary = str(data.get("clue_summary", _pending_clue_id))
	_line_index = 0
	dialogue_panel.visible = true
	_start_current_line()

	# Record clue immediately when starting inspection (or when conversation begins)
	if _pending_clue_id != "" and _active_lines.size() == 1:
		_commit_pending_clue()

func _start_current_line() -> void:
	_full_text = _active_lines[_line_index]
	_shown_chars = 0.0
	_is_typing = true
	auto_close_timer = 0.0
	text_label.text = ""
	if _active_npc and _active_npc.has_method("start_talking"):
		_active_npc.start_talking(max(2.5, _full_text.length() / chars_per_second + 0.5))
	_update_footer()

func _update_footer() -> void:
	var total: int = _active_lines.size()
	if total > 1:
		line_progress_label.text = "LIVE  ·  %d / %d" % [_line_index + 1, total]
	else:
		line_progress_label.text = "LIVE"
	if _is_typing:
		next_btn.text = "[E] Skip ▸"
	elif _line_index < total - 1:
		next_btn.text = "[E] Next ▸"
	else:
		next_btn.text = "[E] Close"

func advance_dialogue() -> void:
	if not dialogue_panel.visible:
		return
	if _is_typing:
		text_label.text = _full_text
		_is_typing = false
		_update_footer()
		return
	if _line_index < _active_lines.size() - 1:
		_line_index += 1
		_start_current_line()
		return
	_commit_pending_clue()
	_close_dialogue()

func _commit_pending_clue() -> void:
	if _pending_clue_id != "" and GameState.record_clue(_pending_clue_id, _pending_clue_summary):
		_update_clue_label()
		toast_label.text = "NEW CLUE: %s" % _pending_clue_summary
		toast_label.modulate.a = 1.0
		toast_timer = 4.5
	_pending_clue_id = ""
	_pending_clue_summary = ""

func _close_dialogue() -> void:
	dialogue_panel.visible = false
	_is_typing = false
	auto_close_timer = 0.0
	if _active_npc and _active_npc.has_method("stop_talking"):
		_active_npc.stop_talking()
	_active_npc = null

func is_notebook_open() -> bool:
	return notebook_panel != null and notebook_panel.visible

func toggle_notebook() -> void:
	if not notebook_panel:
		return
	notebook_panel.visible = not notebook_panel.visible
	if notebook_panel.visible:
		_refresh_notebook()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _refresh_notebook() -> void:
	if GameState.clues_found.is_empty():
		notebook_list.text = "No clues recorded yet.\nExplore Kestrel Ridge Station and press [E] to inspect objects and speak with guests."
		return
	var lines: PackedStringArray = []
	var idx := 1
	for cid in GameState.clues_found.keys():
		lines.append("%d. %s" % [idx, GameState.clues_found[cid]])
		idx += 1
	notebook_list.text = "\n\n".join(lines)

func _update_clue_label() -> void:
	clue_label.text = "CLUES: %d" % GameState.get_clue_count()

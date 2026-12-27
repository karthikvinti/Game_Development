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
var objective_label: Label
var toast_label: Label
var notebook_panel: PanelContainer
var notebook_list: Label
var help_panel: PanelContainer
var settings_panel: PanelContainer
var portrait_rect: TextureRect
var _portraits: Dictionary = {}
var _portrait_base_y: float = -334.0
var _portrait_tween: Tween = null
var next_btn: Button
var line_progress_label: Label
var pad_anchor: Control
var act_anchor: Control
var virtual_joystick: Control

signal virtual_interact_pressed()
signal virtual_torch_pressed()
signal virtual_inspect_pressed()
signal virtual_camera_pressed()

func _ready() -> void:
	prompt_label.text = ""
	dialogue_panel.visible = false
	controls_hint.text = "WASD/Arrows Walk · C / 1-6 Angles · V Rotate · E/Enter Talk · H Help"
	controls_hint.offset_left = -560.0
	_build_dynamic_ui()
	_update_clue_label()
	_update_objective()
	GameState.mark_visited(room_title)
	GameState.optimize_scene_for_mobile(get_tree().current_scene)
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

	# Beginner-friendly live Objective Hint (top-left under clue count)
	objective_label = Label.new()
	objective_label.offset_left = 20.0
	objective_label.offset_top = 44.0
	objective_label.offset_right = 520.0
	objective_label.offset_bottom = 70.0
	objective_label.add_theme_font_size_override("font_size", 13)
	objective_label.modulate = Color(0.84, 0.9, 0.96, 0.88)
	add_child(objective_label)

	# Clue toast (top-left under objective)
	toast_label = Label.new()
	toast_label.offset_left = 20.0
	toast_label.offset_top = 72.0
	toast_label.offset_right = 540.0
	toast_label.offset_bottom = 102.0
	toast_label.add_theme_font_size_override("font_size", 14)
	toast_label.modulate = Color(1.0, 0.82, 0.45, 0.0)
	add_child(toast_label)

	# Compact top-left Notes button (for mobile / touch players without TAB key)
	var notes_btn := Button.new()
	notes_btn.offset_left = 128.0
	notes_btn.offset_top = 12.0
	notes_btn.offset_right = 248.0
	notes_btn.offset_bottom = 42.0
	notes_btn.text = "Notes [TAB]"
	notes_btn.focus_mode = Control.FOCUS_NONE
	notes_btn.modulate = Color(1.0, 0.88, 0.56, 0.92)
	notes_btn.pressed.connect(toggle_notebook)
	add_child(notes_btn)

	# Compact top-right buttons: [C] Cam, [V] Inspect, Settings, [H] Help
	var settings_btn := Button.new()
	settings_btn.anchor_left = 1.0
	settings_btn.anchor_right = 1.0
	settings_btn.offset_left = -486.0
	settings_btn.offset_top = 48.0
	settings_btn.offset_right = -392.0
	settings_btn.offset_bottom = 78.0
	settings_btn.text = "Settings"
	settings_btn.focus_mode = Control.FOCUS_NONE
	settings_btn.modulate = Color(0.92, 0.94, 0.98, 0.92)
	settings_btn.pressed.connect(toggle_settings)
	add_child(settings_btn)

	var cam_btn := Button.new()
	cam_btn.anchor_left = 1.0
	cam_btn.anchor_right = 1.0
	cam_btn.offset_left = -384.0
	cam_btn.offset_top = 48.0
	cam_btn.offset_right = -264.0
	cam_btn.offset_bottom = 78.0
	cam_btn.text = "[C] Cam Angle"
	cam_btn.focus_mode = Control.FOCUS_NONE
	cam_btn.modulate = Color(0.84, 0.94, 1.0, 0.92)
	cam_btn.pressed.connect(func() -> void: emit_signal("virtual_camera_pressed"))
	add_child(cam_btn)

	var inspect_btn := Button.new()
	inspect_btn.anchor_left = 1.0
	inspect_btn.anchor_right = 1.0
	inspect_btn.offset_left = -256.0
	inspect_btn.offset_top = 48.0
	inspect_btn.offset_right = -120.0
	inspect_btn.offset_bottom = 78.0
	inspect_btn.text = "[V] 3D Inspect"
	inspect_btn.focus_mode = Control.FOCUS_NONE
	inspect_btn.modulate = Color(1.0, 0.9, 0.65, 0.92)
	inspect_btn.pressed.connect(func() -> void: emit_signal("virtual_inspect_pressed"))
	add_child(inspect_btn)

	var help_btn := Button.new()
	help_btn.anchor_left = 1.0
	help_btn.anchor_right = 1.0
	help_btn.offset_left = -112.0
	help_btn.offset_top = 48.0
	help_btn.offset_right = -20.0
	help_btn.offset_bottom = 78.0
	help_btn.text = "[H] Help"
	help_btn.focus_mode = Control.FOCUS_NONE
	help_btn.modulate = Color(1, 1, 1, 0.8)
	help_btn.pressed.connect(toggle_help)
	add_child(help_btn)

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

	dialogue_panel.offset_top = -128.0
	dialogue_panel.offset_bottom = -16.0
	prompt_label.offset_top = -164.0
	prompt_label.offset_bottom = -134.0

	# Expressive 2D Cartoon Character Portrait beside DialoguePanel
	_portraits = {
		"tobi": load("res://assets/art/portraits/tobi.png"),
		"nadia": load("res://assets/art/portraits/nadia.png"),
		"lind": load("res://assets/art/portraits/lind.png"),
		"elena": load("res://assets/art/portraits/elena.png"),
		"soren": load("res://assets/art/portraits/soren.png"),
	}
	portrait_rect = TextureRect.new()
	portrait_rect.anchor_left = 0.5
	portrait_rect.anchor_right = 0.5
	portrait_rect.anchor_top = 1.0
	portrait_rect.anchor_bottom = 1.0
	portrait_rect.offset_left = -376.0
	portrait_rect.offset_right = -156.0
	portrait_rect.offset_top = _portrait_base_y
	portrait_rect.offset_bottom = _portrait_base_y + 218.0
	portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_rect.visible = false
	add_child(portrait_rect)

	# Smooth 360° Free Fire / BGMI-style Round Virtual Joystick (bottom-left)
	pad_anchor = Control.new()
	pad_anchor.anchor_top = 1.0
	pad_anchor.anchor_bottom = 1.0
	pad_anchor.offset_left = 22.0
	pad_anchor.offset_top = -194.0
	pad_anchor.offset_right = 190.0
	pad_anchor.offset_bottom = -26.0
	add_child(pad_anchor)

	var joy_script: Script = load("res://scripts/virtual_joystick.gd")
	if joy_script:
		virtual_joystick = joy_script.new()
		pad_anchor.add_child(virtual_joystick)

	# Compact Action Buttons (bottom-right, thumb-friendly for mobile!)
	act_anchor = Control.new()
	act_anchor.anchor_left = 1.0
	act_anchor.anchor_right = 1.0
	act_anchor.anchor_top = 1.0
	act_anchor.anchor_bottom = 1.0
	act_anchor.offset_left = -176.0
	act_anchor.offset_top = -132.0
	act_anchor.offset_right = -14.0
	act_anchor.offset_bottom = -14.0
	add_child(act_anchor)

	var btn_talk := _make_pad_button("E / Talk", Vector2(0, 0), Vector2(154, 52))
	btn_talk.add_theme_font_size_override("font_size", 16)
	btn_talk.pressed.connect(func() -> void: emit_signal("virtual_interact_pressed"))

	var btn_torch := _make_pad_button("F / Torch", Vector2(0, 60), Vector2(154, 52))
	btn_torch.add_theme_font_size_override("font_size", 16)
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

	# Quick In-Game Help / Controls Overlay ([H])
	help_panel = PanelContainer.new()
	help_panel.anchor_left = 0.5
	help_panel.anchor_top = 0.5
	help_panel.anchor_right = 0.5
	help_panel.anchor_bottom = 0.5
	help_panel.offset_left = -350.0
	help_panel.offset_top = -185.0
	help_panel.offset_right = 350.0
	help_panel.offset_bottom = 185.0
	help_panel.visible = false

	var h_margin := MarginContainer.new()
	h_margin.add_theme_constant_override("margin_left", 24)
	h_margin.add_theme_constant_override("margin_right", 24)
	h_margin.add_theme_constant_override("margin_top", 20)
	h_margin.add_theme_constant_override("margin_bottom", 18)
	help_panel.add_child(h_margin)

	var h_vbox := VBoxContainer.new()
	h_vbox.add_theme_constant_override("separation", 10)
	h_margin.add_child(h_vbox)

	var h_title := Label.new()
	h_title.text = "QUICK CONTROLS GUIDE  [H / ESC to Close]"
	h_title.add_theme_font_size_override("font_size", 18)
	h_title.modulate = Color(0.96, 0.82, 0.52, 1.0)
	h_vbox.add_child(h_title)

	var h_body := Label.new()
	h_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h_body.add_theme_font_size_override("font_size", 14)
	h_body.text = "• WALK (Officer Tobi): W A S D  ·  Arrow Keys (↑ ↓ ← →)  ·  On-screen ▲ ▼ ◀ ▶ buttons\n• VIEW: Press P to toggle 3rd-Person (Tobi visible) / 1st-Person\n• CAMERA ANGLES: Press C to cycle, or keys 1-6 (Corner, Top-Down, Front, Side, Close-Up)\n• ROTATE ROOM: Press V — drag to spin clean 3D room · Lock X, Y, Z axes · Scroll = Zoom\n• INTERACT / TALK / DOORS: Press E or Enter  ·  or Click directly on objects\n• TOOLS: F = Flashlight  ·  TAB / J = Case Notebook  ·  R = Reset  ·  ESC = Hide/Show Cursor"
	h_vbox.add_child(h_body)

	var h_close := Button.new()
	h_close.text = "Got It — Resume Game"
	h_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	h_close.pressed.connect(toggle_help)
	h_vbox.add_child(h_close)
	add_child(help_panel)

	# Quick In-Game Settings Overlay
	_build_settings_panel()

	# Screen fade overlay
	fade_rect = ColorRect.new()
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.color = Color(0.02, 0.03, 0.05, 1.0)
	add_child(fade_rect)

func set_inspect_mode_ui(active: bool, angle_name: String = "") -> void:
	if pad_anchor:
		pad_anchor.visible = not active
	if act_anchor:
		act_anchor.visible = not active
	if active and dialogue_panel.visible:
		_close_dialogue()
	if angle_name != "" and toast_label:
		toast_label.text = "CAMERA: %s" % angle_name.to_upper()
		toast_label.modulate.a = 1.0
		toast_timer = 2.4

func get_virtual_move_vector() -> Vector2:
	if virtual_joystick and "output" in virtual_joystick:
		return virtual_joystick.output
	return Vector2.ZERO

func _update_objective() -> void:
	if not objective_label:
		return
	var r := room_title.to_upper()
	if r.find("LOBBY") != -1:
		if not GameState.clues_found.has("nadia_warning"):
			objective_label.text = "GOAL: Talk to Nadia Novak behind the reception desk [E]"
		elif not GameState.clues_found.has("lobby_clock") or not GameState.clues_found.has("guest_ledger"):
			objective_label.text = "GOAL: Inspect the Guest Ledger & Frozen Clock (22:18)"
		else:
			objective_label.text = "GOAL: Explore Lounge (West door) or Boiler Room (North-East door)"
	elif r.find("LOUNGE") != -1:
		if not GameState.clues_found.has("snow_report"):
			objective_label.text = "GOAL: Inspect the survey binder on the coffee table & talk to Elena / Dr. Lind"
		else:
			objective_label.text = "GOAL: Return to Lobby & enter the Boiler Room (North-East door)"
	elif r.find("BOILER") != -1:
		if not GameState.boiler_power_balanced:
			objective_label.text = "GOAL: Talk to Soren & flip East-wall relays to exactly 55 kW"
		else:
			objective_label.text = "GOAL: Inspect the unlocked Lower Shaft Hatch (North-East wall)!"
	else:
		objective_label.text = ""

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
	var spk: String = str(data.get("speaker", "Tobi (Officer)"))
	speaker_label.text = spk.to_upper()
	_show_portrait_for_speaker(spk)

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
		next_btn.text = "[E / Enter] Skip ▸"
	elif _line_index < total - 1:
		next_btn.text = "[E / Enter] Next ▸"
	else:
		next_btn.text = "[E / Enter] Close"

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
	_update_objective()

func _show_portrait_for_speaker(spk: String) -> void:
	if not portrait_rect:
		return
	var low := spk.to_lower()
	var key := ""
	if low.find("nadia") != -1:
		key = "nadia"
	elif low.find("lind") != -1 or low.find("henrik") != -1:
		key = "lind"
	elif low.find("elena") != -1:
		key = "elena"
	elif low.find("soren") != -1:
		key = "soren"
	elif low.find("tobi") != -1 or low.find("breaker") != -1:
		key = "tobi"
	var tex: Texture2D = _portraits.get(key, null)
	if tex == null:
		portrait_rect.visible = false
		return
	portrait_rect.texture = tex
	portrait_rect.visible = true
	if _portrait_tween and _portrait_tween.is_valid():
		_portrait_tween.kill()
	portrait_rect.modulate.a = 0.0
	portrait_rect.offset_top = _portrait_base_y + 22.0
	portrait_rect.offset_bottom = _portrait_base_y + 240.0
	_portrait_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_portrait_tween.tween_property(portrait_rect, "modulate:a", 1.0, 0.22)
	_portrait_tween.tween_property(portrait_rect, "offset_top", _portrait_base_y, 0.26)
	_portrait_tween.tween_property(portrait_rect, "offset_bottom", _portrait_base_y + 218.0, 0.26)

func _close_dialogue() -> void:
	dialogue_panel.visible = false
	if portrait_rect:
		portrait_rect.visible = false
	_is_typing = false
	auto_close_timer = 0.0
	if _active_npc and _active_npc.has_method("stop_talking"):
		_active_npc.stop_talking()
	_active_npc = null

func _build_settings_panel() -> void:
	settings_panel = PanelContainer.new()
	settings_panel.anchor_left = 0.5
	settings_panel.anchor_top = 0.5
	settings_panel.anchor_right = 0.5
	settings_panel.anchor_bottom = 0.5
	settings_panel.offset_left = -280.0
	settings_panel.offset_top = -205.0
	settings_panel.offset_right = 280.0
	settings_panel.offset_bottom = 205.0
	settings_panel.visible = false

	var sm := MarginContainer.new()
	sm.add_theme_constant_override("margin_left", 24)
	sm.add_theme_constant_override("margin_right", 24)
	sm.add_theme_constant_override("margin_top", 20)
	sm.add_theme_constant_override("margin_bottom", 18)
	settings_panel.add_child(sm)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 12)
	sm.add_child(sv)

	var stitle := Label.new()
	stitle.text = "SETTINGS  ·  WHITEOUT: STATION 9"
	stitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stitle.add_theme_font_size_override("font_size", 18)
	stitle.modulate = Color(0.96, 0.82, 0.52, 1.0)
	sv.add_child(stitle)

	# 1. Look Sensitivity slider
	var sens_row := HBoxContainer.new()
	sens_row.add_theme_constant_override("separation", 12)
	var sens_lbl := Label.new()
	sens_lbl.text = "Look Sensitivity: %.1fx" % GameState.look_sensitivity_scale
	sens_lbl.custom_minimum_size = Vector2(180, 0)
	var sens_slider := HSlider.new()
	sens_slider.min_value = 0.4
	sens_slider.max_value = 2.4
	sens_slider.step = 0.1
	sens_slider.value = GameState.look_sensitivity_scale
	sens_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sens_slider.value_changed.connect(func(v: float) -> void:
		GameState.look_sensitivity_scale = v
		sens_lbl.text = "Look Sensitivity: %.1fx" % v
	)
	sens_row.add_child(sens_lbl)
	sens_row.add_child(sens_slider)
	sv.add_child(sens_row)

	# 2. Joystick Size selector
	var joy_row := HBoxContainer.new()
	joy_row.add_theme_constant_override("separation", 8)
	var joy_lbl := Label.new()
	joy_lbl.text = "Joystick Size:"
	joy_lbl.custom_minimum_size = Vector2(140, 0)
	joy_row.add_child(joy_lbl)
	for pair in [["Normal", 0.78], ["Large", 1.0], ["XL", 1.24]]:
		var jb := Button.new()
		jb.text = str(pair[0])
		var sc: float = float(pair[1])
		jb.focus_mode = Control.FOCUS_NONE
		jb.pressed.connect(func() -> void:
			GameState.joystick_scale = sc
			if virtual_joystick and virtual_joystick.has_method("apply_scale_preset"):
				virtual_joystick.apply_scale_preset(sc)
		)
		joy_row.add_child(jb)
	sv.add_child(joy_row)

	# 3. Graphics Quality selector
	var gfx_row := HBoxContainer.new()
	gfx_row.add_theme_constant_override("separation", 8)
	var gfx_lbl := Label.new()
	gfx_lbl.text = "Graphics:"
	gfx_lbl.custom_minimum_size = Vector2(140, 0)
	gfx_row.add_child(gfx_lbl)
	for q in ["low", "medium", "high"]:
		var qb := Button.new()
		qb.text = q.capitalize()
		qb.focus_mode = Control.FOCUS_NONE
		qb.pressed.connect(func() -> void:
			GameState.graphics_quality = q
			GameState.notify_settings_changed()
		)
		gfx_row.add_child(qb)
	sv.add_child(gfx_row)

	# 4. NPC Name Tags toggle
	var tag_cb := CheckButton.new()
	tag_cb.text = "Show Character Name Tags (NPCs)"
	tag_cb.button_pressed = GameState.show_npc_names
	tag_cb.focus_mode = Control.FOCUS_NONE
	tag_cb.toggled.connect(func(on: bool) -> void:
		GameState.show_npc_names = on
		GameState.notify_settings_changed()
	)
	sv.add_child(tag_cb)

	# 5. Flashlight Default toggle
	var fl_cb := CheckButton.new()
	fl_cb.text = "Flashlight ON by Default"
	fl_cb.button_pressed = GameState.flashlight_default_on
	fl_cb.focus_mode = Control.FOCUS_NONE
	fl_cb.toggled.connect(func(on: bool) -> void:
		GameState.flashlight_default_on = on
	)
	sv.add_child(fl_cb)

	# 6. Camera View Mode toggle
	var vp_cb := CheckButton.new()
	vp_cb.text = "3rd-Person View (Show Officer Tobi)"
	vp_cb.button_pressed = GameState.third_person_view
	vp_cb.focus_mode = Control.FOCUS_NONE
	vp_cb.toggled.connect(func(on: bool) -> void:
		GameState.third_person_view = on
		GameState.notify_settings_changed()
	)
	sv.add_child(vp_cb)

	# Bottom buttons: Title Screen + Close
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	var title_btn := Button.new()
	title_btn.text = "Title Screen"
	title_btn.focus_mode = Control.FOCUS_NONE
	title_btn.pressed.connect(func() -> void:
		transition_to_scene("res://scenes/intro.tscn")
	)
	var close_btn := Button.new()
	close_btn.text = "Done"
	close_btn.custom_minimum_size = Vector2(120, 0)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(toggle_settings)
	btn_row.add_child(title_btn)
	btn_row.add_child(close_btn)
	sv.add_child(btn_row)

	add_child(settings_panel)

func is_settings_open() -> bool:
	return settings_panel != null and settings_panel.visible

func toggle_settings() -> void:
	if not settings_panel:
		return
	if help_panel and help_panel.visible:
		help_panel.visible = false
	if notebook_panel and notebook_panel.visible:
		notebook_panel.visible = false
	settings_panel.visible = not settings_panel.visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func is_notebook_open() -> bool:
	return notebook_panel != null and notebook_panel.visible

func is_help_open() -> bool:
	return help_panel != null and help_panel.visible

func toggle_notebook() -> void:
	if not notebook_panel:
		return
	if settings_panel and settings_panel.visible:
		settings_panel.visible = false
	if help_panel and help_panel.visible:
		help_panel.visible = false
	notebook_panel.visible = not notebook_panel.visible
	if notebook_panel.visible:
		_refresh_notebook()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func toggle_help() -> void:
	if not help_panel:
		return
	if settings_panel and settings_panel.visible:
		settings_panel.visible = false
	if notebook_panel and notebook_panel.visible:
		notebook_panel.visible = false
	help_panel.visible = not help_panel.visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _refresh_notebook() -> void:
	if GameState.clues_found.is_empty():
		notebook_list.text = "No clues recorded yet.\nExplore Kestrel Ridge Station and press [E] (or click) to inspect objects and speak with guests."
		return
	var lines: PackedStringArray = []
	var idx := 1
	for cid in GameState.clues_found.keys():
		lines.append("%d. %s" % [idx, GameState.clues_found[cid]])
		idx += 1
	notebook_list.text = "\n\n".join(lines)

func _update_clue_label() -> void:
	clue_label.text = "CLUES: %d" % GameState.get_clue_count()

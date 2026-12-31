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
var objective_panel: PanelContainer
var objective_label: Label
var room_progress_label: Label
var tutorial_panel: PanelContainer
var tutorial_label: Label
var boiler_panel: PanelContainer
var boiler_label: Label
var toast_label: Label
var notes_btn: Button
var btn_talk: Button
var notebook_panel: PanelContainer
var notebook_scroll: ScrollContainer
var notebook_list: Label
var notebook_suspects_box: VBoxContainer
var help_panel: PanelContainer
var settings_panel: PanelContainer
var ending_panel: PanelContainer
var ending_summary: Label
var ending_rank_label: Label
var _trigger_ending_after_close: bool = false
var _notebook_tab: String = "clues"
var portrait_rect: TextureRect
var _portraits: Dictionary = {}
var _portrait_base_y: float = -334.0
var _portrait_tween: Tween = null
var next_btn: Button
var line_progress_label: Label
var pad_anchor: Control
var act_anchor: Control
var virtual_joystick: Control
var _signpost: Node3D = null
var inv_panel: PanelContainer
var inv_hbox: HBoxContainer
var inv_hint_label: Label
var _item_icons: Dictionary = {}
var _last_inv_count: int = 0
var _doc_reader: Control = null
var _pending_doc_key: String = ""
var _inv_ui: InventoryPanel = null
var _puzzle_ui: PuzzleModals = null
var _clue_board_ui: ClueBoard = null
var _accusation_ui: AccusationPanel = null
var _ambience: AmbienceManager = null
var _sound_btn: Button = null
var _hint_btn: Button = null

signal virtual_interact_pressed()
signal virtual_torch_pressed()
signal virtual_inspect_pressed()
signal virtual_camera_pressed()

func _ready() -> void:
	prompt_label.text = ""
	dialogue_panel.visible = false
	if GameState.is_mobile():
		controls_hint.visible = false
		clue_label.visible = false
	else:
		controls_hint.text = "WASD/Arrows Walk · C / 1-6 Angles · V Rotate · E/Enter Talk · H Help"
		controls_hint.offset_left = -560.0
		clue_label.visible = false
	_build_dynamic_ui()
	_attach_world_signpost()
	_attach_ambience()
	_update_clue_label()
	_update_objective()
	_update_tutorial()
	_update_boiler_bar()
	GameState.mark_visited(room_title)
	GameState.optimize_scene_for_mobile(get_tree().current_scene)
	GameState.tutorial_updated.connect(_update_tutorial)
	GameState.boiler_relays_changed.connect(_update_boiler_bar)
	GameState.clue_added.connect(func(_id: String, _sum: String) -> void:
		_update_clue_label()
		_update_objective()
	)
	_show_room_banner()
	_fade_in()

func _attach_world_signpost() -> void:
	var sp_script: Script = load("res://scripts/world_signpost.gd")
	var root := get_tree().current_scene
	if sp_script and root:
		_signpost = sp_script.new()
		_signpost.name = "WorldSignpost"
		root.call_deferred("add_child", _signpost)
		_signpost.call_deferred("setup", room_title)

func _attach_ambience() -> void:
	var am_script: Script = load("res://scripts/ambience_manager.gd")
	if am_script:
		_ambience = am_script.new()
		_ambience.name = "AmbienceManager"
		add_child(_ambience)
		_ambience.play_for_room(room_title)
	GameState.settings_changed.connect(func() -> void:
		if _ambience:
			_ambience.sync_mute()
		if _sound_btn:
			_sound_btn.text = "Muted" if GameState.audio_muted else "Sound"
	)

func tick_footstep(delta: float, moving: bool) -> void:
	if _ambience:
		_ambience.tick_footstep(delta, moving)

func _make_pill_style(bg: Color, border: Color, radius: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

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
	# Room title banner (top-center, fades smoothly out)
	room_banner = Label.new()
	room_banner.anchor_left = 0.5
	room_banner.anchor_right = 0.5
	room_banner.offset_left = -280.0
	room_banner.offset_right = 280.0
	room_banner.offset_top = 114.0
	room_banner.offset_bottom = 174.0
	room_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_banner.text = "%s\n%s" % [room_title.to_upper(), room_subtitle]
	room_banner.add_theme_font_size_override("font_size", 20)
	room_banner.modulate = Color(0.96, 0.90, 0.74, 0.0)
	add_child(room_banner)

	# Clean Top-Center Objective Pill + Room Clue Progress
	objective_panel = PanelContainer.new()
	objective_panel.anchor_left = 0.5
	objective_panel.anchor_right = 0.5
	objective_panel.offset_left = -290.0
	objective_panel.offset_right = 290.0
	objective_panel.offset_top = 10.0
	objective_panel.offset_bottom = 64.0
	objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_panel.add_theme_stylebox_override("panel", _make_pill_style(Color(0.05, 0.07, 0.11, 0.78), Color(0.96, 0.80, 0.42, 0.55), 14))
	var obj_v := VBoxContainer.new()
	obj_v.add_theme_constant_override("separation", 1)
	objective_panel.add_child(obj_v)

	objective_label = Label.new()
	objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	objective_label.add_theme_font_size_override("font_size", 14)
	objective_label.modulate = Color(1.0, 0.95, 0.82, 0.98)
	obj_v.add_child(objective_label)

	room_progress_label = Label.new()
	room_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_progress_label.add_theme_font_size_override("font_size", 11)
	room_progress_label.modulate = Color(0.76, 0.84, 0.94, 0.88)
	obj_v.add_child(room_progress_label)
	add_child(objective_panel)

	# Interactive 3-Step First-Time Onboarding Pill (auto-hides once complete!)
	tutorial_panel = PanelContainer.new()
	tutorial_panel.anchor_left = 0.5
	tutorial_panel.anchor_right = 0.5
	tutorial_panel.offset_left = -250.0
	tutorial_panel.offset_right = 250.0
	tutorial_panel.offset_top = 72.0
	tutorial_panel.offset_bottom = 106.0
	tutorial_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tutorial_panel.add_theme_stylebox_override("panel", _make_pill_style(Color(0.11, 0.18, 0.28, 0.88), Color(0.45, 0.80, 1.0, 0.82), 16))
	tutorial_label = Label.new()
	tutorial_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tutorial_label.add_theme_font_size_override("font_size", 13)
	tutorial_label.modulate = Color(0.88, 0.96, 1.0, 1.0)
	tutorial_panel.add_child(tutorial_label)
	add_child(tutorial_panel)

	# Live 55 kW Boiler Relay Power Bar (Boiler Room only)
	boiler_panel = PanelContainer.new()
	boiler_panel.anchor_left = 0.5
	boiler_panel.anchor_right = 0.5
	boiler_panel.offset_left = -245.0
	boiler_panel.offset_right = 245.0
	boiler_panel.offset_top = 70.0
	boiler_panel.offset_bottom = 102.0
	boiler_panel.visible = false
	boiler_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boiler_panel.add_theme_stylebox_override("panel", _make_pill_style(Color(0.08, 0.09, 0.12, 0.84), Color(1.0, 0.72, 0.28, 0.70), 12))
	boiler_label = Label.new()
	boiler_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boiler_label.add_theme_font_size_override("font_size", 13)
	boiler_panel.add_child(boiler_label)
	add_child(boiler_panel)

	# Clue toast (top-left under Notes button)
	toast_label = Label.new()
	toast_label.offset_left = 16.0
	toast_label.offset_top = 56.0
	toast_label.offset_right = 440.0
	toast_label.offset_bottom = 94.0
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.add_theme_font_size_override("font_size", 13)
	toast_label.modulate = Color(1.0, 0.86, 0.44, 0.0)
	add_child(toast_label)

	# Clean Top-Left Notes Button showing live total progress
	notes_btn = Button.new()
	notes_btn.offset_left = 14.0
	notes_btn.offset_top = 12.0
	notes_btn.offset_right = 152.0
	notes_btn.offset_bottom = 48.0
	notes_btn.text = "Notes (0/29)"
	notes_btn.focus_mode = Control.FOCUS_NONE
	notes_btn.modulate = Color(1.0, 0.90, 0.58, 0.96)
	notes_btn.pressed.connect(toggle_notebook)
	add_child(notes_btn)

	# Context-sensitive Hint Button beside Notes
	_hint_btn = Button.new()
	_hint_btn.offset_left = 160.0
	_hint_btn.offset_top = 12.0
	_hint_btn.offset_right = 230.0
	_hint_btn.offset_bottom = 48.0
	_hint_btn.text = "Hint"
	_hint_btn.focus_mode = Control.FOCUS_NONE
	_hint_btn.modulate = Color(0.72, 0.94, 1.0, 0.95)
	_hint_btn.pressed.connect(_show_smart_hint)
	add_child(_hint_btn)

	# Clean Top-Right Buttons (hide keyboard clutter on mobile!)
	_sound_btn = Button.new()
	_sound_btn.anchor_left = 1.0
	_sound_btn.anchor_right = 1.0
	_sound_btn.offset_left = -270.0
	_sound_btn.offset_top = 12.0
	_sound_btn.offset_right = -196.0
	_sound_btn.offset_bottom = 46.0
	_sound_btn.text = "Muted" if GameState.audio_muted else "Sound"
	_sound_btn.focus_mode = Control.FOCUS_NONE
	_sound_btn.modulate = Color(0.86, 0.96, 0.92, 0.94)
	_sound_btn.pressed.connect(func() -> void:
		GameState.audio_muted = not GameState.audio_muted
		GameState.notify_settings_changed()
	)
	add_child(_sound_btn)

	var settings_btn := Button.new()
	settings_btn.anchor_left = 1.0
	settings_btn.anchor_right = 1.0
	settings_btn.offset_left = -188.0
	settings_btn.offset_top = 12.0
	settings_btn.offset_right = -96.0
	settings_btn.offset_bottom = 46.0
	settings_btn.text = "Settings"
	settings_btn.focus_mode = Control.FOCUS_NONE
	settings_btn.modulate = Color(0.92, 0.94, 0.98, 0.94)
	settings_btn.pressed.connect(toggle_settings)
	add_child(settings_btn)

	var help_btn := Button.new()
	help_btn.anchor_left = 1.0
	help_btn.anchor_right = 1.0
	help_btn.offset_left = -88.0
	help_btn.offset_top = 12.0
	help_btn.offset_right = -14.0
	help_btn.offset_bottom = 46.0
	help_btn.text = "Help"
	help_btn.focus_mode = Control.FOCUS_NONE
	help_btn.modulate = Color(0.92, 0.96, 1.0, 0.92)
	help_btn.pressed.connect(toggle_help)
	add_child(help_btn)

	if not GameState.is_mobile():
		var cam_btn := Button.new()
		cam_btn.anchor_left = 1.0
		cam_btn.anchor_right = 1.0
		cam_btn.offset_left = -362.0
		cam_btn.offset_top = 12.0
		cam_btn.offset_right = -278.0
		cam_btn.offset_bottom = 46.0
		cam_btn.text = "[C] Cam"
		cam_btn.focus_mode = Control.FOCUS_NONE
		cam_btn.modulate = Color(0.84, 0.94, 1.0, 0.90)
		cam_btn.pressed.connect(func() -> void: emit_signal("virtual_camera_pressed"))
		add_child(cam_btn)

		var inspect_btn := Button.new()
		inspect_btn.anchor_left = 1.0
		inspect_btn.anchor_right = 1.0
		inspect_btn.offset_left = -454.0
		inspect_btn.offset_top = 12.0
		inspect_btn.offset_right = -370.0
		inspect_btn.offset_bottom = 46.0
		inspect_btn.text = "[V] 3D"
		inspect_btn.focus_mode = Control.FOCUS_NONE
		inspect_btn.modulate = Color(1.0, 0.9, 0.65, 0.90)
		inspect_btn.pressed.connect(func() -> void: emit_signal("virtual_inspect_pressed"))
		add_child(inspect_btn)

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
		"maya": load("res://assets/art/portraits/maya.png") if ResourceLoader.exists("res://assets/art/portraits/maya.png") else null,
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

	btn_talk = _make_pad_button("INTERACT", Vector2(0, 0), Vector2(156, 56))
	btn_talk.add_theme_font_size_override("font_size", 16)
	btn_talk.modulate = Color(1, 1, 1, 0.48)
	btn_talk.pressed.connect(func() -> void: emit_signal("virtual_interact_pressed"))

	var btn_torch := _make_pad_button("Torch", Vector2(0, 64), Vector2(156, 48))
	btn_torch.add_theme_font_size_override("font_size", 15)
	btn_torch.pressed.connect(func() -> void: emit_signal("virtual_torch_pressed"))

	act_anchor.add_child(btn_talk)
	act_anchor.add_child(btn_torch)

	# Case Notebook overlay (Clues by Room + Suspects Tab!)
	notebook_panel = PanelContainer.new()
	notebook_panel.anchor_left = 0.5
	notebook_panel.anchor_top = 0.5
	notebook_panel.anchor_right = 0.5
	notebook_panel.anchor_bottom = 0.5
	notebook_panel.offset_left = -335.0
	notebook_panel.offset_top = -225.0
	notebook_panel.offset_right = 335.0
	notebook_panel.offset_bottom = 225.0
	notebook_panel.visible = false

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	notebook_panel.add_child(margin)

	var nb_vbox := VBoxContainer.new()
	nb_vbox.add_theme_constant_override("separation", 10)
	margin.add_child(nb_vbox)

	var nb_top := HBoxContainer.new()
	nb_top.add_theme_constant_override("separation", 10)
	var header := Label.new()
	header.text = "CASE NOTEBOOK — MAYA"
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_theme_font_size_override("font_size", 17)
	header.modulate = Color(0.96, 0.82, 0.52, 1.0)
	nb_top.add_child(header)

	var tab_clues := Button.new()
	tab_clues.text = "Clues"
	tab_clues.focus_mode = Control.FOCUS_NONE
	tab_clues.pressed.connect(func() -> void:
		_notebook_tab = "clues"
		_refresh_notebook()
	)
	nb_top.add_child(tab_clues)

	var tab_suspects := Button.new()
	tab_suspects.text = "Suspects"
	tab_suspects.focus_mode = Control.FOCUS_NONE
	tab_suspects.pressed.connect(func() -> void:
		_notebook_tab = "suspects"
		_refresh_notebook()
	)
	nb_top.add_child(tab_suspects)

	var tab_board := Button.new()
	tab_board.text = "Clue Board"
	tab_board.focus_mode = Control.FOCUS_NONE
	tab_board.modulate = Color(1.0, 0.88, 0.45, 1.0)
	tab_board.pressed.connect(func() -> void:
		notebook_panel.visible = false
		if _clue_board_ui:
			_clue_board_ui.open_board()
		_sync_inv_suppression()
	)
	nb_top.add_child(tab_board)

	var nb_close := Button.new()
	nb_close.text = "Close"
	nb_close.focus_mode = Control.FOCUS_NONE
	nb_close.pressed.connect(toggle_notebook)
	nb_top.add_child(nb_close)
	nb_vbox.add_child(nb_top)

	notebook_scroll = ScrollContainer.new()
	notebook_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	notebook_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	nb_vbox.add_child(notebook_scroll)

	var scroll_inner := VBoxContainer.new()
	scroll_inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notebook_scroll.add_child(scroll_inner)

	notebook_list = Label.new()
	notebook_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notebook_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notebook_list.add_theme_font_size_override("font_size", 14)
	scroll_inner.add_child(notebook_list)

	notebook_suspects_box = VBoxContainer.new()
	notebook_suspects_box.add_theme_constant_override("separation", 10)
	notebook_suspects_box.visible = false
	scroll_inner.add_child(notebook_suspects_box)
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

	# Act I Complete Ending Screen
	_build_ending_panel()

	# Ghost Case-style Inventory Bar (bottom-center!)
	_build_inventory_bar()

	# Close-up animated Open Book / Document Reader overlay
	var doc_script: Script = load("res://scripts/document_reader.gd")
	if doc_script:
		_doc_reader = doc_script.new()
		_doc_reader.name = "DocumentReader"
		_doc_reader.closed.connect(_on_doc_closed)
		add_child(_doc_reader)

	var pz_script: Script = load("res://scripts/puzzle_modals.gd")
	if pz_script:
		_puzzle_ui = pz_script.new()
		_puzzle_ui.name = "PuzzleModals"
		_puzzle_ui.puzzle_solved.connect(func(_pid: String, msg: String) -> void:
			if toast_label:
				toast_label.text = msg
				toast_label.modulate.a = 1.0
				toast_timer = 4.6
			_update_clue_label()
			_update_objective()
		)
		_puzzle_ui.closed.connect(func() -> void:
			if _inv_ui:
				_inv_ui.set_suppressed(false)
		)
		add_child(_puzzle_ui)

	var cb_script: Script = load("res://scripts/clue_board.gd")
	if cb_script:
		_clue_board_ui = cb_script.new()
		_clue_board_ui.name = "ClueBoard"
		_clue_board_ui.connection_made.connect(func(_id: String, title: String) -> void:
			if toast_label:
				toast_label.text = title
				toast_label.modulate.a = 1.0
				toast_timer = 4.6
		)
		_clue_board_ui.accuse_requested.connect(func() -> void:
			if _accusation_ui:
				_accusation_ui.open_panel()
				_sync_inv_suppression()
		)
		_clue_board_ui.closed.connect(_sync_inv_suppression)
		add_child(_clue_board_ui)

	var ac_script: Script = load("res://scripts/accusation_panel.gd")
	if ac_script:
		_accusation_ui = ac_script.new()
		_accusation_ui.name = "AccusationPanel"
		_accusation_ui.closed.connect(_sync_inv_suppression)
		_accusation_ui.replay_requested.connect(func() -> void:
			GameState.reset_game()
			transition_to_scene("res://scenes/intro.tscn")
		)
		add_child(_accusation_ui)

	# Screen fade overlay
	fade_rect = ColorRect.new()
	fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.color = Color(0.02, 0.03, 0.05, 1.0)
	add_child(fade_rect)

func _build_inventory_bar() -> void:
	for k in GameState.ITEM_DEFS.keys():
		var p := str(GameState.ITEM_DEFS[k]["icon"])
		if ResourceLoader.exists(p):
			_item_icons[k] = load(p)
	var script: Script = load("res://scripts/inventory_panel.gd")
	if script:
		_inv_ui = script.new()
		_inv_ui.name = "InventoryPanel"
		_inv_ui.item_fly_requested.connect(_play_item_pickup_anim)
		_inv_ui.toast_requested.connect(func(msg: String) -> void:
			if toast_label:
				toast_label.text = msg
				toast_label.modulate.a = 1.0
				toast_timer = 4.2
			_update_objective()
		)
		add_child(_inv_ui)

func _sync_inv_suppression() -> void:
	if not _inv_ui:
		return
	var blocked: bool = (
		dialogue_panel.visible
		or is_settings_open()
		or is_notebook_open()
		or is_help_open()
		or is_ending_open()
		or is_doc_open()
		or is_puzzle_open()
		or is_clue_board_open()
		or is_accusation_open()
	)
	_inv_ui.set_suppressed(blocked)

func _refresh_inventory() -> void:
	_sync_inv_suppression()
	_update_objective()

func is_item_inspect_open() -> bool:
	return _inv_ui != null and _inv_ui.is_inspect_open()

func _play_item_pickup_anim(item_id: String) -> void:
	var tex: Texture2D = _item_icons.get(item_id, null)
	if tex == null:
		return
	var flyer := TextureRect.new()
	flyer.texture = tex
	flyer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flyer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	flyer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flyer.size = Vector2(116, 116)
	flyer.pivot_offset = Vector2(58, 58)
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	flyer.position = vp_sz * 0.5 - Vector2(58, 86)
	flyer.scale = Vector2(0.2, 0.2)
	flyer.modulate = Color(1.0, 0.96, 0.78, 0.0)
	add_child(flyer)

	var target_pos := Vector2(vp_sz.x * 0.5 - 58.0, vp_sz.y - 110.0)
	var tw := create_tween()
	tw.tween_property(flyer, "scale", Vector2(1.18, 1.18), 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(flyer, "modulate:a", 1.0, 0.18)
	tw.tween_interval(0.45)
	tw.tween_property(flyer, "position", target_pos, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(flyer, "scale", Vector2(0.32, 0.32), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(flyer, "modulate:a", 0.0, 0.42)
	tw.tween_callback(flyer.queue_free)

func is_doc_open() -> bool:
	return _doc_reader != null and _doc_reader.has_method("is_doc_open") and _doc_reader.is_doc_open()

func is_puzzle_open() -> bool:
	return _puzzle_ui != null and _puzzle_ui.is_puzzle_open()

func is_clue_board_open() -> bool:
	return _clue_board_ui != null and _clue_board_ui.is_board_open()

func is_accusation_open() -> bool:
	return _accusation_ui != null and _accusation_ui.is_panel_open()

func _on_doc_closed() -> void:
	_commit_pending_clue()
	_refresh_inventory()

func set_inspect_mode_ui(active: bool, angle_name: String = "") -> void:
	if pad_anchor:
		pad_anchor.visible = not active
	if act_anchor:
		act_anchor.visible = not active
	if _inv_ui:
		_inv_ui.set_suppressed(active or dialogue_panel.visible or is_settings_open() or is_notebook_open() or is_help_open())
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
			objective_label.text = "Talk to Nadia Novak at the reception desk"
		elif not GameState.items_ever_picked.has("brass_key"):
			objective_label.text = "Inspect Guest Ledger to grab the Brass Key"
		elif not GameState.boiler_door_unlocked and not GameState.items_ever_picked.has("fuse_35a"):
			objective_label.text = "Explore Lounge (West) or unlock Boiler Room with Key"
		elif not GameState.boiler_door_unlocked:
			objective_label.text = "Select Brass Key & tap Boiler Room Door"
		else:
			objective_label.text = "Enter Boiler Room (North-East door)"
	elif r.find("LOUNGE") != -1:
		if not GameState.items_ever_picked.has("sd_card"):
			objective_label.text = "Talk to Elena Morales for her SD Card"
		elif not GameState.intercom_sd_inserted:
			objective_label.text = "Select SD Card & insert into PA Intercom"
		elif not GameState.items_ever_picked.has("fuse_35a"):
			objective_label.text = "Inspect Dr. Lind's Satchel for the 35A Fuse"
		elif not GameState.clues_found.has("lind_alibi"):
			objective_label.text = "Question Dr. Henrik Lind near the stove"
		else:
			objective_label.text = "Return to Lobby → unlock Boiler Room"
	elif r.find("BOILER") != -1:
		if not GameState.items_ever_picked.has("wire_cutters"):
			objective_label.text = "Grab Wire Cutters on Soren's workbench"
		elif not GameState.relay_seal_cut:
			objective_label.text = "Select Cutters & tap East-wall Breaker Panel"
		elif not GameState.relay_b_fuse_installed:
			objective_label.text = "Place 35A Fuse from Lounge into Relay B"
		elif not GameState.boiler_power_balanced:
			objective_label.text = "Flip relays A+B ON & C OFF to reach 55 kW"
		elif not GameState.items_ever_picked.has("valve_wheel"):
			objective_label.text = "Grab Iron Valve Wheel by the Generator"
		elif not GameState.hatch_wheel_attached:
			objective_label.text = "Select Valve Wheel & open Lower Shaft Hatch!"
		else:
			objective_label.text = "Climb down the open Lower Shaft Hatch (Act II)!"
	elif r.find("SHAFT") != -1:
		if not GameState.items_ever_picked.has("torch_shell"):
			objective_label.text = "Inspect Broken Winch for UV Lamp Shell"
		elif not GameState.items_ever_picked.has("key_shaft"):
			objective_label.text = "Inspect East Splice Box for broken Key Shaft"
		elif not GameState.items_ever_picked.has("uv_battery"):
			objective_label.text = "Search Maya's Equipment Crate (UV Cell + Tape A)"
		elif not GameState.items_ever_picked.has("key_head"):
			objective_label.text = "Open Loose Wall Panel for Key Head (204)"
		elif not bool(GameState.unlocked_locations.get("room_204", false)):
			objective_label.text = "Combine Key Shaft + Head → unlock Room 204 Door!"
		else:
			objective_label.text = "Enter Room 204 Radio Archive (North door)"
	elif r.find("204") != -1:
		if not GameState.solved_puzzles.get("drawer", false):
			objective_label.text = "Search Archive Desk Drawer for 4 clues"
		elif not GameState.solved_puzzles.get("safe", false):
			objective_label.text = "Crack Archive Safe (2218) for Tape B"
		elif not GameState.solved_puzzles.get("cipher", false):
			objective_label.text = "Decode Coded Journal (use UV Lamp)"
		elif not GameState.solved_puzzles.get("symbols", false):
			objective_label.text = "Unlock Symbol Cabinet (Moon·Signal·Peak·Reel)"
		elif not GameState.solved_puzzles.get("radio", false):
			objective_label.text = "Tune Radio Tuner to 104.2 MHz"
		elif not GameState.solved_puzzles.get("audio", false):
			objective_label.text = "Combine Tape A+B → reconstruct on Tape Deck"
		else:
			objective_label.text = "Inspect Final Case Board to make your accusation!"
	else:
		objective_label.text = ""

	if room_progress_label:
		var p_lob: Vector2i = GameState.get_room_clue_progress("LOBBY")
		var p_lng: Vector2i = GameState.get_room_clue_progress("LOUNGE")
		var p_blr: Vector2i = GameState.get_room_clue_progress("BOILER")
		var p_shf: Vector2i = GameState.get_room_clue_progress("SHAFT")
		var p_arc: Vector2i = GameState.get_room_clue_progress("ARCHIVE")
		room_progress_label.text = "Lobby %d/%d · Lounge %d/%d · Boiler %d/%d · Shaft %d/%d · 204 %d/%d" % [
			p_lob.x, p_lob.y, p_lng.x, p_lng.y, p_blr.x, p_blr.y, p_shf.x, p_shf.y, p_arc.x, p_arc.y
		]

func _update_tutorial() -> void:
	if not tutorial_panel or not tutorial_label:
		return
	var r := room_title.to_upper()
	if r.find("BOILER") != -1 or r.find("SHAFT") != -1 or r.find("204") != -1:
		tutorial_panel.visible = false
		return
	if not GameState.tutorial_walk_done:
		tutorial_panel.visible = true
		tutorial_label.text = "Step 1/3 · Move using the joystick" if GameState.is_mobile() else "Step 1/3 · Move using WASD, Arrow keys, or joystick"
	elif not GameState.tutorial_look_done:
		tutorial_panel.visible = true
		tutorial_label.text = "Step 2/3 · Drag anywhere on screen to look around"
	elif not GameState.tutorial_talk_done:
		tutorial_panel.visible = true
		tutorial_label.text = "Step 3/3 · Tap glowing Nadia Novak (!) to talk"
	else:
		tutorial_panel.visible = false

func _update_boiler_bar() -> void:
	if not boiler_panel or not boiler_label:
		return
	if room_title.to_upper().find("BOILER") == -1:
		boiler_panel.visible = false
		return
	boiler_panel.visible = true
	var kw: int = GameState.get_boiler_kw()
	var s_a := "ON" if GameState.relay_states[0] else "OFF"
	var s_b := "ON" if GameState.relay_states[1] else "OFF"
	var s_c := "ON" if GameState.relay_states[2] else "OFF"
	if GameState.boiler_power_balanced and GameState.hatch_wheel_attached:
		boiler_label.text = "55 / 55 kW  ·  LOWER SHAFT HATCH OPEN!"
		boiler_label.modulate = Color(0.42, 1.0, 0.58, 1.0)
	elif GameState.boiler_power_balanced:
		boiler_label.text = "55 / 55 kW — Attach Iron Valve Wheel to Hatch!"
		boiler_label.modulate = Color(0.42, 1.0, 0.58, 1.0)
	elif not GameState.relay_seal_cut:
		boiler_label.text = "BREAKER SEALED — Use Wire Cutters on panel!"
		boiler_label.modulate = Color(1.0, 0.56, 0.36, 1.0)
	elif not GameState.relay_b_fuse_installed:
		boiler_label.text = "RELAY B BLOWN — Install 35A Fuse from Lounge!"
		boiler_label.modulate = Color(1.0, 0.72, 0.36, 1.0)
	else:
		boiler_label.text = "A(20):%s  B(35):%s  C(15):%s   →   %d / 55 kW" % [s_a, s_b, s_c, kw]
		boiler_label.modulate = Color(1.0, 0.88, 0.52, 1.0)

func set_context_action(verb: String, active: bool) -> void:
	if not btn_talk:
		return
	btn_talk.text = verb
	if active:
		btn_talk.modulate = Color(1.0, 0.88, 0.36, 0.98)
	else:
		btn_talk.modulate = Color(0.9, 0.92, 0.96, 0.42)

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
	if data.get("open_accusation", false) and _accusation_ui:
		if _inv_ui:
			_inv_ui.set_suppressed(true)
		_accusation_ui.open_panel()
		return
	if data.has("puzzle_id") and _puzzle_ui and _puzzle_ui.open_puzzle(str(data["puzzle_id"])):
		if _inv_ui:
			_inv_ui.set_suppressed(true)
		return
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
	_pending_doc_key = str(data.get("doc_key", ""))
	_line_index = 0

	# Open books, binders, clipboards, stencil plaques & decoded SD log in close-up animated spread!
	if _pending_doc_key != "" and _doc_reader and _doc_reader.open_doc(_pending_doc_key):
		if _inv_ui:
			_inv_ui.set_suppressed(true)
		return

	dialogue_panel.visible = true
	if _inv_ui:
		_inv_ui.set_suppressed(true)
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
	if _pending_clue_id != "":
		if _pending_clue_id == "nadia_warning":
			GameState.mark_tutorial("talk")
		if _pending_clue_id == "hatch_opened" and not GameState.act1_ending_shown:
			_trigger_ending_after_close = true
		if GameState.record_clue(_pending_clue_id, _pending_clue_summary):
			GameState.play_clue_sfx()
			_update_clue_label()
			toast_label.text = "CLUE FOUND: %s" % _pending_clue_summary
			toast_label.modulate.a = 1.0
			toast_timer = 4.5
	_pending_clue_id = ""
	_pending_clue_summary = ""
	_update_objective()
	_update_tutorial()

func _show_smart_hint() -> void:
	var r := room_title.to_upper()
	var msg := ""
	if r.find("LOBBY") != -1:
		if not GameState.clues_found.has("nadia_warning"):
			msg = "HINT: Walk over to Nadia Novak at the reception desk and tap Interact."
		elif not GameState.items_ever_picked.has("brass_key"):
			msg = "HINT: Inspect the Guest Ledger on Nadia's desk to find the Brass Key."
		elif not GameState.items_ever_picked.has("fuse_35a"):
			msg = "HINT: Head west into the Observation Lounge to find Elena, Dr. Lind & the 35A Fuse."
		elif not GameState.boiler_door_unlocked:
			msg = "HINT: Tap Brass Key in your Inventory, then tap the North-East Boiler Room door."
		else:
			msg = "HINT: Enter the unlocked Boiler Room (North-East door)."
	elif r.find("LOUNGE") != -1:
		if not GameState.items_ever_picked.has("sd_card"):
			msg = "HINT: Speak with Elena Morales to receive her Camera SD Card."
		elif not GameState.intercom_sd_inserted:
			msg = "HINT: Select SD Card in your Inventory and use it on the wall PA Intercom."
		elif not GameState.items_ever_picked.has("fuse_35a"):
			msg = "HINT: Inspect Dr. Lind's leather satchel near the stove for the 35A Fuse."
		elif not GameState.clues_found.has("lind_alibi"):
			msg = "HINT: Question Dr. Henrik Lind to log his alibi for the Clue Board!"
		else:
			msg = "HINT: Return east to the Lobby and unlock the Boiler Room with the Brass Key."
	elif r.find("BOILER") != -1:
		if not GameState.items_ever_picked.has("wire_cutters"):
			msg = "HINT: Pick up the Insulated Wire Cutters on Soren's workbench."
		elif not GameState.relay_seal_cut:
			msg = "HINT: Select Wire Cutters and tap the sealed East-wall Breaker Panel."
		elif not GameState.relay_b_fuse_installed:
			msg = "HINT: Select the 35A Fuse (from Lounge) and place it into Relay B."
		elif not GameState.boiler_power_balanced:
			msg = "HINT: Flip Relays A (20 kW) ON, B (35 kW) ON, and C (15 kW) OFF for 55 kW!"
		elif not GameState.items_ever_picked.has("valve_wheel"):
			msg = "HINT: Search beside the Diesel Generator on the west wall for the Iron Valve Wheel."
		elif not GameState.hatch_wheel_attached:
			msg = "HINT: Select the Iron Valve Wheel and attach it to the Lower Shaft Hatch!"
		else:
			msg = "HINT: Climb down the open Lower Shaft Hatch to begin Act II!"
	elif r.find("SHAFT") != -1:
		if not GameState.items_ever_picked.has("torch_shell"):
			msg = "HINT: Inspect the Broken Winch on the west side for the UV Lamp Shell."
		elif not GameState.items_ever_picked.has("key_shaft"):
			msg = "HINT: Inspect the East-wall Splice Box for the broken Key Shaft."
		elif not GameState.items_ever_picked.has("uv_battery"):
			msg = "HINT: Search Maya's Equipment Crate (south-west) for the UV Cell & Tape A."
		elif not GameState.items_ever_picked.has("key_head"):
			msg = "HINT: Open the Loose Wall Panel by the south-east drainpipe for the Key Head."
		elif not bool(GameState.unlocked_locations.get("room_204", false)):
			msg = "HINT: Select Key Shaft → tap Combine → tap Key Head to craft the 204 Key, then unlock the North door!"
		else:
			msg = "HINT: Step through the unlocked North bulkhead into Room 204 Radio Archive."
	elif r.find("204") != -1:
		if not GameState.solved_puzzles.get("drawer", false):
			msg = "HINT: Search the Archive Desk Drawer on the west wall to find 4 hidden clues."
		elif not GameState.solved_puzzles.get("safe", false):
			msg = "HINT: Crack the riveted Archive Safe using the frozen clock time: 2-2-1-8."
		elif not GameState.solved_puzzles.get("cipher", false):
			msg = "HINT: Decode the Archive Journal (Caesar shift -3 on VKDIW → SHAFT)."
		elif not GameState.solved_puzzles.get("symbols", false):
			msg = "HINT: Unlock the Symbol Cabinet with: Moon · Signal · Peak · Reel."
		elif not GameState.solved_puzzles.get("radio", false):
			msg = "HINT: Tune the Shortwave Radio right to 104.2 MHz to hear Maya's beacon!"
		elif not GameState.solved_puzzles.get("audio", false):
			msg = "HINT: Combine Tape A + Tape B in Inventory, then load the Full Reel on the Tape Deck."
		elif GameState.clue_connections.size() < 3:
			msg = "HINT: Open Notes → Clue Board and link 3+ clue pairs (unlocks confrontation lines & Secret Ending!)."
		else:
			msg = "HINT: Review the Final Case Board (south-west) to accuse the culprit!"
	else:
		msg = "HINT: Explore the room and tap glowing objects to inspect them."
	GameState.play_tone(540.0, 680.0, 0.08, 0.18)
	if toast_label:
		toast_label.text = msg
		toast_label.modulate.a = 1.0
		toast_timer = 6.0

func _show_portrait_for_speaker(spk: String) -> void:
	if not portrait_rect:
		return
	var low := spk.to_lower()
	var key := ""
	if low.find("maya") != -1:
		key = "maya"
	elif low.find("nadia") != -1:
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
	_refresh_inventory()
	if _trigger_ending_after_close:
		_trigger_ending_after_close = false
		_show_ending_screen()

func _build_ending_panel() -> void:
	ending_panel = PanelContainer.new()
	ending_panel.anchor_left = 0.5
	ending_panel.anchor_top = 0.5
	ending_panel.anchor_right = 0.5
	ending_panel.anchor_bottom = 0.5
	ending_panel.offset_left = -310.0
	ending_panel.offset_top = -205.0
	ending_panel.offset_right = 310.0
	ending_panel.offset_bottom = 205.0
	ending_panel.visible = false

	var em := MarginContainer.new()
	em.add_theme_constant_override("margin_left", 28)
	em.add_theme_constant_override("margin_right", 28)
	em.add_theme_constant_override("margin_top", 22)
	em.add_theme_constant_override("margin_bottom", 20)
	ending_panel.add_child(em)

	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", 12)
	em.add_child(ev)

	var etitle := Label.new()
	etitle.text = "ACT I COMPLETE — THE SHAFT UNLOCKED"
	etitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etitle.add_theme_font_size_override("font_size", 20)
	etitle.modulate = Color(0.98, 0.84, 0.44, 1.0)
	ev.add_child(etitle)

	ending_rank_label = Label.new()
	ending_rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ending_rank_label.add_theme_font_size_override("font_size", 17)
	ending_rank_label.modulate = Color(0.45, 0.96, 0.64, 1.0)
	ev.add_child(ending_rank_label)

	ending_summary = Label.new()
	ending_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ending_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ending_summary.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ending_summary.add_theme_font_size_override("font_size", 15)
	ev.add_child(ending_summary)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)

	var keep_btn := Button.new()
	keep_btn.text = "Keep Exploring"
	keep_btn.custom_minimum_size = Vector2(148, 42)
	keep_btn.focus_mode = Control.FOCUS_NONE
	keep_btn.pressed.connect(func() -> void:
		ending_panel.visible = false
		_sync_inv_suppression()
	)
	row.add_child(keep_btn)

	var act2_btn := Button.new()
	act2_btn.text = "Lower Shaft (Act II) ▸"
	act2_btn.custom_minimum_size = Vector2(180, 42)
	act2_btn.focus_mode = Control.FOCUS_NONE
	act2_btn.modulate = Color(0.75, 0.98, 0.82, 1.0)
	act2_btn.pressed.connect(func() -> void:
		ending_panel.visible = false
		GameState.pending_spawn = "FromBoiler"
		transition_to_scene("res://scenes/lower_shaft.tscn")
	)
	row.add_child(act2_btn)

	var replay_btn := Button.new()
	replay_btn.text = "Play Again"
	replay_btn.custom_minimum_size = Vector2(130, 42)
	replay_btn.focus_mode = Control.FOCUS_NONE
	replay_btn.pressed.connect(func() -> void:
		GameState.reset_game()
		transition_to_scene("res://scenes/intro.tscn")
	)
	row.add_child(replay_btn)
	ev.add_child(row)
	add_child(ending_panel)

func _show_ending_screen() -> void:
	if not ending_panel:
		return
	GameState.act1_ending_shown = true
	GameState.play_relay_sfx(true)
	var total: int = GameState.get_clue_count()
	var sq: int = GameState.get_suspects_questioned()
	var p_lob: Vector2i = GameState.get_room_clue_progress("LOBBY")
	var p_lng: Vector2i = GameState.get_room_clue_progress("LOUNGE")
	var p_blr: Vector2i = GameState.get_room_clue_progress("BOILER")
	var rank: String = "FIELD ROOKIE"
	if total >= 16:
		rank = "RANK: LEAD DETECTIVE"
	elif total >= 10:
		rank = "RANK: SHARP INVESTIGATOR"
	else:
		rank = "RANK: FIELD ROOKIE"
	ending_rank_label.text = rank
	ending_summary.text = "Officer Tobi breached the sealed monitoring shaft beneath Kestrel Ridge Station.\n\nClues Found: %d / %d   ·   Suspects Questioned: %d / 4\n\nGrand Lobby: %d / %d   ·   Lounge: %d / %d   ·   Boiler Room: %d / %d\n\nProceed below to uncover Maya's truth in Act II!" % [
		total, GameState.TOTAL_CLUES, sq,
		p_lob.x, p_lob.y, p_lng.x, p_lng.y, p_blr.x, p_blr.y
	]
	ending_panel.visible = true
	_sync_inv_suppression()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func is_ending_open() -> bool:
	return ending_panel != null and ending_panel.visible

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

	# Save / Load controls inside Settings
	var save_row := HBoxContainer.new()
	save_row.alignment = BoxContainer.ALIGNMENT_CENTER
	save_row.add_theme_constant_override("separation", 10)
	var save_btn := Button.new()
	save_btn.text = "Save Game"
	save_btn.focus_mode = Control.FOCUS_NONE
	save_btn.modulate = Color(0.76, 0.98, 0.82, 1.0)
	save_btn.pressed.connect(func() -> void:
		if GameState.save_progress():
			GameState.play_use_sfx()
			toast_label.text = "PROGRESS SAVED!"
			toast_label.modulate.a = 1.0
			toast_timer = 3.0
		else:
			GameState.play_error_sfx()
	)
	var load_btn := Button.new()
	load_btn.text = "Load Save"
	load_btn.focus_mode = Control.FOCUS_NONE
	load_btn.disabled = not SaveSystem.has_save()
	load_btn.pressed.connect(func() -> void:
		if GameState.load_progress():
			GameState.play_use_sfx()
			transition_to_scene(GameState.current_scene_path)
	)
	save_row.add_child(save_btn)
	save_row.add_child(load_btn)
	sv.add_child(save_row)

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
	_sync_inv_suppression()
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
	_sync_inv_suppression()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func toggle_help() -> void:
	if not help_panel:
		return
	if settings_panel and settings_panel.visible:
		settings_panel.visible = false
	if notebook_panel and notebook_panel.visible:
		notebook_panel.visible = false
	help_panel.visible = not help_panel.visible
	_sync_inv_suppression()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _refresh_notebook() -> void:
	if _notebook_tab == "suspects":
		notebook_list.visible = false
		notebook_suspects_box.visible = true
		for ch in notebook_suspects_box.get_children():
			ch.queue_free()
		for s in GameState.SUSPECT_INFO:
			var card := HBoxContainer.new()
			card.add_theme_constant_override("separation", 12)
			var img := TextureRect.new()
			img.texture = _portraits.get(str(s["key"]), null)
			img.custom_minimum_size = Vector2(68, 68)
			img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			card.add_child(img)
			var txt := Label.new()
			txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			txt.add_theme_font_size_override("font_size", 13)
			var talked: bool = GameState.clues_found.has(str(s["clue_id"]))
			var status: String = "[✓ QUESTIONED]" if talked else "[! NOT QUESTIONED YET]"
			var desc: String = str(s["alibi"]) if talked else "Find and speak with them to learn their alibi."
			txt.text = "%s  %s\n%s\n%s" % [str(s["name"]).to_upper(), status, str(s["role"]), desc]
			card.add_child(txt)
			notebook_suspects_box.add_child(card)
		return

	notebook_list.visible = true
	notebook_suspects_box.visible = false
	var sections := [
		["LOBBY", "GRAND LOBBY"],
		["LOUNGE", "OBSERVATION LOUNGE"],
		["BOILER", "BOILER ROOM"],
		["SHAFT", "LOWER SHAFT (ACT II)"],
		["ARCHIVE", "ROOM 204 RADIO ARCHIVE"],
	]
	var out: PackedStringArray = []
	for sec in sections:
		var key: String = str(sec[0])
		var title: String = str(sec[1])
		var prog: Vector2i = GameState.get_room_clue_progress(key)
		out.append("── %s (%d/%d) ──" % [title, prog.x, prog.y])
		for item in GameState.ROOM_CLUE_INFO.get(key, []):
			var cid: String = str(item["id"])
			if GameState.clues_found.has(cid):
				out.append("  [✓] %s" % str(GameState.clues_found[cid]))
			else:
				out.append("  [ ] %s — Hint: %s" % [str(item["label"]), str(item["hint"])])
		out.append("")
	notebook_list.text = "\n".join(out)

func _update_clue_label() -> void:
	if clue_label:
		clue_label.text = "CLUES: %d / %d" % [GameState.get_clue_count(), GameState.TOTAL_CLUES]
	if notes_btn:
		notes_btn.text = "Notes (%d/%d)" % [GameState.get_clue_count(), GameState.TOTAL_CLUES]

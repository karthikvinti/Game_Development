extends CanvasLayer

@export var room_title: String = "GRAND LOBBY"
@export var room_subtitle: String = "Kestrel Ridge Station"

@onready var prompt_label: Label = $PromptLabel
@onready var speaker_label: Label = $DialoguePanel/VBox/SpeakerLabel
@onready var text_label: Label = $DialoguePanel/VBox/TextLabel
@onready var dialogue_panel: PanelContainer = $DialoguePanel
@onready var clue_label: Label = $ClueCounter
@onready var controls_hint: Label = $ControlsHint

var hide_timer: float = 0.0
var title_timer: float = 0.0
var toast_timer: float = 0.0

var fade_rect: ColorRect
var room_banner: Label
var toast_label: Label
var notebook_panel: PanelContainer
var notebook_list: Label

func _ready() -> void:
	prompt_label.text = ""
	dialogue_panel.visible = false
	controls_hint.text = "WASD Move · F Torch · E Interact · TAB Notes · ESC Cursor"
	_build_dynamic_ui()
	_update_clue_label()
	GameState.mark_visited(room_title)
	_show_room_banner()
	_fade_in()

func _build_dynamic_ui() -> void:
	# Room title banner (top-center)
	room_banner = Label.new()
	room_banner.anchor_left = 0.5
	room_banner.anchor_right = 0.5
	room_banner.offset_left = -280.0
	room_banner.offset_right = 280.0
	room_banner.offset_top = 48.0
	room_banner.offset_bottom = 110.0
	room_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_banner.text = "%s\n%s" % [room_title.to_upper(), room_subtitle]
	room_banner.add_theme_font_size_override("font_size", 20)
	room_banner.modulate = Color(0.95, 0.9, 0.78, 0.0)
	add_child(room_banner)

	# Clue toast (top-left under counter)
	toast_label = Label.new()
	toast_label.offset_left = 20.0
	toast_label.offset_top = 48.0
	toast_label.offset_right = 460.0
	toast_label.offset_bottom = 80.0
	toast_label.add_theme_font_size_override("font_size", 14)
	toast_label.modulate = Color(1.0, 0.82, 0.45, 0.0)
	add_child(toast_label)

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

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var header := Label.new()
	header.text = "CASE NOTEBOOK — MAYA RAO  [TAB / ESC to Close]"
	header.add_theme_font_size_override("font_size", 17)
	header.modulate = Color(0.96, 0.82, 0.52, 1.0)
	vbox.add_child(header)

	notebook_list = Label.new()
	notebook_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notebook_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	notebook_list.add_theme_font_size_override("font_size", 15)
	vbox.add_child(notebook_list)
	add_child(notebook_panel)

	# Screen fade overlay (for smooth room transitions)
	fade_rect = ColorRect.new()
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.color = Color(0.02, 0.03, 0.05, 1.0)
	add_child(fade_rect)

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
	title_timer = 4.2
	var tw := create_tween()
	tw.tween_property(room_banner, "modulate:a", 0.95, 0.6)
	tw.tween_interval(2.6)
	tw.tween_property(room_banner, "modulate:a", 0.0, 1.0)

func _process(delta: float) -> void:
	if hide_timer > 0.0:
		hide_timer -= delta
		if hide_timer <= 0.0:
			dialogue_panel.visible = false
	if toast_timer > 0.0:
		toast_timer -= delta
		if toast_timer <= 0.0:
			var tw := create_tween()
			tw.tween_property(toast_label, "modulate:a", 0.0, 0.6)

func set_prompt(text: String) -> void:
	prompt_label.text = text

func show_dialogue(data: Dictionary) -> void:
	speaker_label.text = data.get("speaker", "Aarav").to_upper()
	text_label.text = data.get("text", "")
	dialogue_panel.visible = true
	hide_timer = 8.0

	var cid: String = data.get("clue_id", "")
	var summary: String = data.get("clue_summary", cid)
	if cid != "" and GameState.record_clue(cid, summary):
		_update_clue_label()
		toast_label.text = "NEW CLUE: %s" % summary
		toast_label.modulate.a = 1.0
		toast_timer = 4.5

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

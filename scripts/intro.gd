extends Node3D

@onready var cam: Camera3D = $Camera3D
@onready var stove_light: OmniLight3D = $StoveLight
@onready var story_panel: Control = $UI/StoryPanel
@onready var guide_panel: Control = $UI/GuidePanel
@onready var fade_rect: ColorRect = $UI/FadeRect
@onready var story_body: Label = $UI/StoryPanel/Margin/VBox/StoryText

var _t: float = 0.0
var _starting: bool = false
var _story_full: String = ""
var _shown_chars: float = 0.0
var _typing: bool = true

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameState.optimize_scene_for_mobile(self)
	story_panel.visible = true
	guide_panel.visible = false
	_story_full = story_body.text
	story_body.text = ""
	_setup_continue_button()
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 0.0, 0.85)

func _setup_continue_button() -> void:
	if not SaveSystem.has_save():
		return
	var btn_row := get_node_or_null("UI/StoryPanel/Margin/VBox/BtnRow") as HBoxContainer
	var vbox := get_node_or_null("UI/StoryPanel/Margin/VBox") as VBoxContainer
	if btn_row:
		var cont_btn := Button.new()
		cont_btn.name = "ContinueBtn"
		cont_btn.text = "CONTINUE GAME  ▸"
		cont_btn.custom_minimum_size = Vector2(210, 44)
		cont_btn.modulate = Color(0.75, 0.96, 0.80, 1.0)
		cont_btn.pressed.connect(_on_continue_pressed)
		btn_row.add_child(cont_btn)
		btn_row.move_child(cont_btn, 1)
	if vbox:
		var info := Label.new()
		info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		info.add_theme_font_size_override("font_size", 12)
		info.modulate = Color(0.62, 0.88, 0.92, 0.92)
		info.text = SaveSystem.get_save_summary()
		vbox.add_child(info)

func _on_continue_pressed() -> void:
	if _starting:
		return
	if not GameState.load_progress():
		return
	_starting = true
	var target: String = GameState.current_scene_path
	if not ResourceLoader.exists(target):
		target = "res://scenes/lobby.tscn"
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0, 0.45)
	tw.tween_callback(func() -> void:
		get_tree().change_scene_to_file(target)
	)

func _process(delta: float) -> void:
	_t += delta

	# Gentle cinematic drift inside the Observation Lounge overlooking snow & stove
	if cam:
		cam.position.x = 0.8 + sin(_t * 0.16) * 1.15
		cam.position.y = 1.95 + sin(_t * 0.24) * 0.12
		cam.position.z = 3.2 + cos(_t * 0.12) * 0.45
		cam.look_at(Vector3(0.4, 1.35, -3.5), Vector3.UP)

	# Warm woodstove fire flicker
	if stove_light:
		stove_light.light_energy = 3.2 + sin(_t * 7.5) * 0.45 + sin(_t * 18.0) * 0.22

	# Live typewriter story reveal
	if _typing:
		_shown_chars += delta * 52.0
		var n: int = int(_shown_chars)
		if n >= _story_full.length():
			story_body.text = _story_full
			_typing = false
		else:
			story_body.text = _story_full.substr(0, n)

func _unhandled_input(event: InputEvent) -> void:
	if _starting:
		return
	if event.is_action_pressed("ui_accept"):
		_on_start_pressed()

func _on_how_to_play_pressed() -> void:
	story_panel.visible = false
	guide_panel.visible = true

func _on_back_pressed() -> void:
	guide_panel.visible = false
	story_panel.visible = true

func _on_start_pressed() -> void:
	if _starting:
		return
	_starting = true
	GameState.auto_save_enabled = false
	GameState.reset_game()
	GameState.auto_save_enabled = true
	GameState.pending_spawn = ""
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0, 0.5)
	tw.tween_callback(func() -> void:
		get_tree().change_scene_to_file("res://scenes/lobby.tscn")
	)

extends CanvasLayer

@onready var prompt_label: Label = $PromptLabel
@onready var speaker_label: Label = $DialoguePanel/VBox/SpeakerLabel
@onready var text_label: Label = $DialoguePanel/VBox/TextLabel
@onready var dialogue_panel: PanelContainer = $DialoguePanel
@onready var clue_label: Label = $ClueCounter

var clues_found: Dictionary = {}
var hide_timer: float = 0.0

func _ready() -> void:
	prompt_label.text = ""
	dialogue_panel.visible = false
	_update_clue_label()

func _process(delta: float) -> void:
	if hide_timer > 0.0:
		hide_timer -= delta
		if hide_timer <= 0.0:
			dialogue_panel.visible = false

func set_prompt(text: String) -> void:
	prompt_label.text = text

func show_dialogue(data: Dictionary) -> void:
	speaker_label.text = data.get("speaker", "Aarav").to_upper()
	text_label.text = data.get("text", "")
	dialogue_panel.visible = true
	hide_timer = 7.5

	var cid: String = data.get("clue_id", "")
	if cid != "" and not clues_found.has(cid):
		clues_found[cid] = data.get("clue_summary", cid)
		_update_clue_label()

func _update_clue_label() -> void:
	clue_label.text = "CLUES: %d" % clues_found.size()

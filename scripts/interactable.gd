extends StaticBody3D

@export var display_name: String = "Object"
@export var speaker: String = "Aarav"
@export_multiline var dialogue_text: String = "Nothing unusual here."
@export var grants_clue_id: String = ""
@export var clue_summary: String = ""

var interacted := false

func interact() -> Dictionary:
	interacted = true
	return {
		"speaker": speaker,
		"text": dialogue_text,
		"clue_id": grants_clue_id,
		"clue_summary": clue_summary
	}

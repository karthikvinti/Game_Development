class_name AccusationPanel
extends Control

# Final Investigation & 4-Ending Accusation Sequence (Phase 7)
#  1. Timeline Reconstruction (Oct 16: 22:12 -> 22:18 -> 22:21)
#  2. Present Decisive Evidence
#  3. Accuse Suspect -> Evaluates Secret / True / Incomplete / Wrong Ending!

signal replay_requested()
signal closed()
signal secret_ending_unlocked()

var _title_lbl: Label
var _body: VBoxContainer
var _is_open: bool = false

var _timeline_pick: Array[int] = []
var _evidence_pick: String = ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.06, 0.84)
	add_child(dim)

	var card := PanelContainer.new()
	card.anchor_left = 0.5
	card.anchor_top = 0.5
	card.anchor_right = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -350.0
	card.offset_top = -210.0
	card.offset_right = 350.0
	card.offset_bottom = 210.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.10, 0.15, 0.98)
	sb.border_color = Color(0.96, 0.78, 0.40, 0.90)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	card.add_theme_stylebox_override("panel", sb)
	add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	card.add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	margin.add_child(outer)

	var hdr := HBoxContainer.new()
	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 19)
	_title_lbl.modulate = Color(1.0, 0.88, 0.50, 1.0)
	hdr.add_child(_title_lbl)

	var xbtn := Button.new()
	xbtn.text = "Close"
	xbtn.focus_mode = Control.FOCUS_NONE
	xbtn.pressed.connect(close_panel)
	hdr.add_child(xbtn)
	outer.add_child(hdr)

	var a_scroll := ScrollContainer.new()
	a_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	a_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(a_scroll)

	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	a_scroll.add_child(_body)

func is_panel_open() -> bool:
	return _is_open

func open_panel() -> void:
	_timeline_pick.clear()
	_evidence_pick = ""
	_is_open = true
	visible = true
	_show_step_timeline()

func close_panel() -> void:
	_is_open = false
	visible = false
	emit_signal("closed")

func _clear() -> void:
	for ch in _body.get_children():
		ch.queue_free()

func _msg(text: String, col := Color(0.88, 0.92, 0.96, 1.0), sz := 14) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.modulate = col
	l.add_theme_font_size_override("font_size", sz)
	_body.add_child(l)
	return l

func _show_step_timeline() -> void:
	_clear()
	_title_lbl.text = "FINAL INVESTIGATION · STEP 1 / 3: TIMELINE"
	_msg("Tap the 3 events of October 16 in chronological order (1 → 3):")
	var events := [
		[1, "22:18 — Power fails; clocks freeze; Freight #4 call goes out."],
		[0, "22:12 — Maya locks the real KR-09 logs inside Room 204."],
		[2, "22:21 — Soren pulls the tram sensor to stop the culprit leaving."],
	]
	var status := _msg("Selected: 0 / 3", Color(0.62, 0.88, 0.96, 1.0), 13)
	for ev in events:
		var b := Button.new()
		b.text = str(ev[1])
		b.custom_minimum_size = Vector2(560, 44)
		b.focus_mode = Control.FOCUS_NONE
		var idx: int = int(ev[0])
		b.pressed.connect(func() -> void:
			if _timeline_pick.has(idx):
				return
			_timeline_pick.append(idx)
			b.disabled = true
			GameState.play_tone(460.0 + float(idx) * 80.0, 520.0, 0.09, 0.2)
			status.text = "Selected: %d / 3" % _timeline_pick.size()
			if _timeline_pick.size() == 3:
				_show_step_evidence()
		)
		_body.add_child(b)

func _show_step_evidence() -> void:
	_clear()
	_title_lbl.text = "FINAL INVESTIGATION · STEP 2 / 3: EVIDENCE"
	_msg("Select your decisive evidence to present before making the accusation:")
	var opts := [
		["safe_manifest", "Signed Freight #4 Courier Manifest (Archive Safe)"],
		["maya_full_tape", "Reconstructed 22:18 Audio Tape (Room 204 Tape Deck)"],
		["guest_ledger", "Torn Guest Ledger Page ('H. Lind — Freight #4')"],
		["lobby_clock", "Frozen Lobby Clock (22:18)"],
	]
	for o in opts:
		var cid: String = str(o[0])
		var has_it: bool = GameState.clues_found.has(cid)
		var b := Button.new()
		b.text = ("%s %s" % ["✓" if has_it else "○", str(o[1])]) + ("" if has_it else "  [Not found]")
		b.disabled = not has_it
		b.custom_minimum_size = Vector2(560, 44)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			_evidence_pick = cid
			GameState.play_tone(580.0, 680.0, 0.10, 0.22)
			_show_step_accuse()
		)
		_body.add_child(b)

	var skip := Button.new()
	skip.text = "Skip Evidence (Proceed Anyway)"
	skip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	skip.focus_mode = Control.FOCUS_NONE
	skip.pressed.connect(func() -> void:
		_evidence_pick = ""
		_show_step_accuse()
	)
	_body.add_child(skip)

func _show_step_accuse() -> void:
	_clear()
	_title_lbl.text = "FINAL INVESTIGATION · STEP 3 / 3: ACCUSE"
	_msg("Who orchestrated Maya's disappearance and falsified the KR-09 report?", Color(1.0, 0.86, 0.48, 1.0))
	var suspects := [
		["nadia", "Nadia Novak — Hotel Caretaker"],
		["lind",  "Dr. Henrik Lind — Alpine Hydrologist"],
		["elena", "Elena Morales — Investigative Photographer"],
		["soren", "Soren Takahashi — Cable-Car Technician"],
	]
	for s in suspects:
		var key: String = str(s[0])
		var b := Button.new()
		b.text = "Accuse: " + str(s[1])
		b.custom_minimum_size = Vector2(460, 44)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			var res: Dictionary = evaluate_ending(key, _timeline_pick, _evidence_pick)
			GameState.story_decisions["ending_id"] = str(res["id"])
			GameState.story_decisions["accused"] = key
			GameState.auto_save()
			_show_ending(res)
		)
		_body.add_child(b)

static func evaluate_ending(accused: String, timeline: Array, evidence_id: String) -> Dictionary:
	var timeline_ok: bool = (timeline.size() == 3 and timeline[0] == 0 and timeline[1] == 1 and timeline[2] == 2)
	var total_clues: int = GameState.get_clue_count()
	var conns: int = GameState.clue_connections.size()
	var has_tape: bool = GameState.clues_found.has("maya_full_tape")

	if accused != "lind":
		return {
			"id": "wrong",
			"tag": "ENDING 2 / 4  ·  WRONG ACCUSATION",
			"title": "The Scapegoat",
			"color": Color(1.0, 0.42, 0.38, 1.0),
			"body": "You accused %s — an innocent witness.\n\nWhile security detains the wrong person, Dr. Henrik Lind quietly boards the sunrise tram with the wiped KR-09 records. Maya's warning vanishes into the snow." % accused.capitalize()
		}

	if timeline_ok and has_tape and total_clues >= 22 and conns >= 3:
		return {
			"id": "secret",
			"tag": "ENDING 4 / 4  ·  SECRET TRUE ENDING",
			"title": "Dawn at Station 9",
			"color": Color(0.45, 0.98, 0.68, 1.0),
			"body": "EVERY piece fits!\n\nWith the reconstructed 22:18 tape, the Freight #4 manifest, and your Clue Board deductions, Dr. Henrik Lind is arrested before sunrise. Soren is cleared for stalling the tram, Nadia embraces Maya — who emerges safely from the lower bunker — and Station 9 broadcasts the truth down the ridge!"
		}

	if timeline_ok and (evidence_id == "safe_manifest" or evidence_id == "maya_full_tape" or total_clues >= 14):
		return {
			"id": "true",
			"tag": "ENDING 1 / 4  ·  TRUE ENDING",
			"title": "Case Closed",
			"color": Color(0.54, 0.92, 1.0, 1.0),
			"body": "You nailed the right culprit — Dr. Henrik Lind!\n\nYour evidence proves he falsified the KR-09 slope logs and ordered Freight #4 to bury Maya's research. Lind is taken into custody as the whiteout clears.\n\n(Connect 3+ theories on the Clue Board with 22+ clues & the full tape to unlock the Secret Ending!)"
		}

	return {
		"id": "incomplete",
		"tag": "ENDING 3 / 4  ·  INCOMPLETE INVESTIGATION",
		"title": "Insufficient Proof",
		"color": Color(1.0, 0.80, 0.38, 1.0),
		"body": "Your instincts pointed at Dr. Henrik Lind — but without a verified timeline and decisive evidence (like the Archive Safe manifest or reconstructed 22:18 tape), Lind's lawyers tear your report apart.\n\nKeep exploring and connect more clues before accusing him!"
	}

func _show_ending(res: Dictionary) -> void:
	_clear()
	var is_secret: bool = (res["id"] == "secret")
	GameState.play_relay_sfx(res["id"] == "true" or is_secret)
	_title_lbl.text = str(res["tag"])
	_msg(str(res["title"]), res["color"] as Color, 28)
	if is_secret:
		if ResourceLoader.exists("res://assets/art/portraits/maya.png"):
			var pr := TextureRect.new()
			pr.texture = load("res://assets/art/portraits/maya.png")
			pr.custom_minimum_size = Vector2(128, 128)
			pr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			pr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_body.add_child(pr)
		emit_signal("secret_ending_unlocked")
	_msg(str(res["body"]), Color(0.92, 0.95, 0.98, 1.0), 14)
	_msg(
		"Clues: %d / %d   ·   Clue Board Theories: %d / %d" % [
			GameState.get_clue_count(), GameState.TOTAL_CLUES,
			GameState.clue_connections.size(), ClueBoard.CONNECTIONS.size()
		],
		Color(0.76, 0.88, 0.96, 0.95),
		13
	)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	var back := Button.new()
	back.text = "Keep Investigating"
	back.custom_minimum_size = Vector2(165, 42)
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(close_panel)
	row.add_child(back)
	var replay := Button.new()
	replay.text = "Play Again"
	replay.custom_minimum_size = Vector2(145, 42)
	replay.focus_mode = Control.FOCUS_NONE
	replay.pressed.connect(func() -> void:
		close_panel()
		emit_signal("replay_requested")
	)
	row.add_child(replay)
	_body.add_child(row)

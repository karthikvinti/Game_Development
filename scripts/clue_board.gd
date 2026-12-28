class_name ClueBoard
extends Control

# Interactive Detective Clue Board (Phase 6)
# Players connect pairs of collected clues to uncover contradictions & theories.
# Deductions persist cleanly inside GameState.clue_connections via SaveSystem.

signal connection_made(conn_id: String, title: String)
signal accuse_requested()
signal closed()

const CONNECTIONS := [
	{
		"id": "conn_false_report",
		"a": "snow_report",
		"b": "lind_alibi",
		"title": "CONTRADICTION: Falsified Report",
		"insight": "Maya's raw KR-09 log screams CRITICAL, yet Dr. Lind called it 'preliminary noise' and signed SAFE."
	},
	{
		"id": "conn_freight_bribe",
		"a": "guest_ledger",
		"b": "safe_manifest",
		"title": "THEORY: Freight #4 Cover-Up",
		"insight": "The torn ledger matches Lind's signed payout — he bribed the courier to remove Maya's data drive."
	},
	{
		"id": "conn_tram_motive",
		"a": "wire_cutters",
		"b": "soren_confession",
		"title": "THEORY: Soren Tried to Help",
		"insight": "Soren's orange fiber matches the cut tram sensor — he stalled the cable car to trap Lind, not Maya!"
	},
	{
		"id": "conn_maya_safe",
		"a": "classified_dossier",
		"b": "maya_full_tape",
		"title": "SECRET: Why Maya Stayed Hidden",
		"insight": "Nadia hid the shaft wheel to protect Maya while Maya safely broadcast on 104.2 MHz."
	},
]

var _title_lbl: Label
var _hint_lbl: Label
var _list_vbox: VBoxContainer
var _selected_clue: String = ""
var _is_open: bool = false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.06, 0.80)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			close_board()
	)
	add_child(dim)

	var card := PanelContainer.new()
	card.anchor_left = 0.5
	card.anchor_top = 0.5
	card.anchor_right = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -350.0
	card.offset_top = -235.0
	card.offset_right = 350.0
	card.offset_bottom = 235.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.11, 0.16, 0.98)
	sb.border_color = Color(0.95, 0.78, 0.42, 0.88)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	card.add_theme_stylebox_override("panel", sb)
	add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	card.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	margin.add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 18)
	_title_lbl.modulate = Color(1.0, 0.88, 0.50, 1.0)
	hdr.add_child(_title_lbl)

	var acc_btn := Button.new()
	acc_btn.text = "Accuse Suspect ▸"
	acc_btn.focus_mode = Control.FOCUS_NONE
	acc_btn.modulate = Color(1.0, 0.76, 0.42, 1.0)
	acc_btn.pressed.connect(func() -> void:
		close_board()
		emit_signal("accuse_requested")
	)
	hdr.add_child(acc_btn)

	var xbtn := Button.new()
	xbtn.text = "Close"
	xbtn.focus_mode = Control.FOCUS_NONE
	xbtn.pressed.connect(close_board)
	hdr.add_child(xbtn)
	vb.add_child(hdr)

	_hint_lbl = Label.new()
	_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_lbl.add_theme_font_size_override("font_size", 13)
	_hint_lbl.modulate = Color(0.68, 0.88, 0.96, 0.96)
	vb.add_child(_hint_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(_list_vbox)

static func try_connect(clue_a: String, clue_b: String) -> Dictionary:
	if clue_a == "" or clue_b == "" or clue_a == clue_b:
		return {"ok": false, "msg": "Pick two different clues to connect."}
	for c in CONNECTIONS:
		if (c["a"] == clue_a and c["b"] == clue_b) or (c["a"] == clue_b and c["b"] == clue_a):
			var cid: String = str(c["id"])
			if GameState.clue_connections.has(cid):
				return {"ok": false, "msg": "You already forged that deduction!"}
			GameState.clue_connections.append(cid)
			GameState.story_decisions[cid] = true
			GameState.play_relay_sfx(true)
			GameState.auto_save()
			return {"ok": true, "id": cid, "title": str(c["title"]), "msg": "%s — %s" % [c["title"], c["insight"]]}
	return {"ok": false, "msg": "Those two clues don't directly contradict or link."}

func is_board_open() -> bool:
	return _is_open

func open_board() -> void:
	_selected_clue = ""
	_is_open = true
	visible = true
	_refresh()

func close_board() -> void:
	_is_open = false
	visible = false
	emit_signal("closed")

func _refresh() -> void:
	_title_lbl.text = "CLUE BOARD  ·  %d / %d THEORIES" % [GameState.clue_connections.size(), CONNECTIONS.size()]
	if _selected_clue != "":
		_hint_lbl.text = "Selected: [%s] — tap a related clue to connect them!" % _selected_clue
	else:
		_hint_lbl.text = "Tap TWO related clues to expose contradictions & build theories (key for the Secret Ending!)."

	for ch in _list_vbox.get_children():
		ch.queue_free()

	# Show already-forged deductions first in crisp green
	if not GameState.clue_connections.is_empty():
		var h1 := Label.new()
		h1.text = "── FORGED DEDUCTIONS ──"
		h1.add_theme_font_size_override("font_size", 12)
		h1.modulate = Color(0.42, 0.96, 0.58, 1.0)
		_list_vbox.add_child(h1)
		for c in CONNECTIONS:
			if GameState.clue_connections.has(str(c["id"])):
				var lbl := Label.new()
				lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				lbl.add_theme_font_size_override("font_size", 13)
				lbl.modulate = Color(0.76, 0.98, 0.82, 1.0)
				lbl.text = "✓ %s\n   %s" % [c["title"], c["insight"]]
				_list_vbox.add_child(lbl)

	# Show collected linkable clues
	var h2 := Label.new()
	h2.text = "── COLLECTED EVIDENCE (TAP 2 TO LINK) ──"
	h2.add_theme_font_size_override("font_size", 12)
	h2.modulate = Color(1.0, 0.86, 0.48, 0.95)
	_list_vbox.add_child(h2)

	if GameState.clues_found.is_empty():
		var empty := Label.new()
		empty.text = "No clues collected yet. Explore Station 9 first!"
		_list_vbox.add_child(empty)
		return

	for cid in GameState.clues_found.keys():
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.focus_mode = Control.FOCUS_NONE
		btn.text = "%s %s" % ["●" if _selected_clue == cid else "○", str(GameState.clues_found[cid])]
		btn.modulate = Color(1.0, 0.88, 0.36, 1.0) if _selected_clue == cid else Color(0.92, 0.95, 0.98, 0.95)
		var id_copy := str(cid)
		btn.pressed.connect(func() -> void: _on_clue_clicked(id_copy))
		_list_vbox.add_child(btn)

func _on_clue_clicked(cid: String) -> void:
	if _selected_clue == "":
		_selected_clue = cid
		GameState.play_tone(540.0, 620.0, 0.06, 0.18)
		_refresh()
		return
	if _selected_clue == cid:
		_selected_clue = ""
		_refresh()
		return
	var res: Dictionary = try_connect(_selected_clue, cid)
	_selected_clue = ""
	if res.get("ok", false):
		emit_signal("connection_made", str(res["id"]), str(res["title"]))
		_refresh()
		_hint_lbl.text = "✓ " + str(res["msg"])
		_hint_lbl.modulate = Color(0.45, 0.98, 0.62, 1.0)
	else:
		GameState.play_error_sfx()
		_refresh()
		_hint_lbl.text = str(res["msg"])
		_hint_lbl.modulate = Color(1.0, 0.48, 0.40, 1.0)

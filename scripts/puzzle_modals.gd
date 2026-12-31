class_name PuzzleModals
extends Control

# Modular Act II Puzzle Suite — all 6 playable clue-backed puzzles:
#  1. "safe"      — 4-Dial Safe Combination (2218)
#  2. "cipher"    — Caesar Cipher Wheel (VKDIW shifted -3 -> SHAFT)
#  3. "drawer"    — Hidden-Object Desk Drawer (find 4 evidence items)
#  4. "symbols"   — Symbol & Pattern Lock (Moon · Signal · Peak · Reel)
#  5. "radio"     — Radio Frequency Tuner (tune slider to 104.2 MHz)
#  6. "audio"     — Audio Message Reconstruction (order 4 tape segments)

signal puzzle_solved(puzzle_id: String, msg: String)
signal closed()

const ALPHA := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"

var _overlay: Control
var _title_lbl: Label
var _body_vbox: VBoxContainer
var _is_open: bool = false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.06, 0.78)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			close_puzzle()
	)
	add_child(dim)

	var card := PanelContainer.new()
	card.anchor_left = 0.5
	card.anchor_top = 0.5
	card.anchor_right = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -330.0
	card.offset_top = -210.0
	card.offset_right = 330.0
	card.offset_bottom = 210.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.10, 0.15, 0.97)
	sb.border_color = Color(0.92, 0.76, 0.42, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	card.add_theme_stylebox_override("panel", sb)
	add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	card.add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	margin.add_child(outer)

	var hdr := HBoxContainer.new()
	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 18)
	_title_lbl.modulate = Color(1.0, 0.88, 0.52, 1.0)
	hdr.add_child(_title_lbl)

	var xbtn := Button.new()
	xbtn.text = "Close"
	xbtn.focus_mode = Control.FOCUS_NONE
	xbtn.pressed.connect(close_puzzle)
	hdr.add_child(xbtn)
	outer.add_child(hdr)

	var p_scroll := ScrollContainer.new()
	p_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(p_scroll)

	_body_vbox = VBoxContainer.new()
	_body_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_vbox.add_theme_constant_override("separation", 10)
	p_scroll.add_child(_body_vbox)

func is_puzzle_open() -> bool:
	return _is_open

func close_puzzle() -> void:
	_is_open = false
	visible = false
	for ch in _body_vbox.get_children():
		ch.queue_free()
	emit_signal("closed")

func open_puzzle(puzzle_id: String) -> bool:
	for ch in _body_vbox.get_children():
		ch.queue_free()
	match puzzle_id:
		"safe":
			_build_safe()
		"cipher":
			_build_cipher()
		"drawer":
			_build_drawer()
		"symbols":
			_build_symbols()
		"radio":
			_build_radio()
		"audio":
			_build_audio()
		_:
			return false
	_is_open = true
	visible = true
	GameState.play_tone(420.0, 560.0, 0.12, 0.22)
	return true

func _finish(pid: String, msg: String) -> void:
	GameState.solved_puzzles[pid] = true
	GameState.play_relay_sfx(true)
	GameState.auto_save()
	emit_signal("puzzle_solved", pid, msg)
	close_puzzle()

func _add_msg(text: String, col: Color = Color(0.84, 0.90, 0.96, 1.0)) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.modulate = col
	l.add_theme_font_size_override("font_size", 13)
	_body_vbox.add_child(l)
	return l

# 1. SAFE COMBINATION PUZZLE (2-2-1-8)
func _build_safe() -> void:
	_title_lbl.text = "Archive Safe — 4-Digit Combination"
	_add_msg("Enter the exact time both station clocks froze during the blackout.")
	var digits: Array[int] = [0, 0, 0, 0]
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	_body_vbox.add_child(row)

	var vals: Array[Label] = []
	for i in range(4):
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		var up := Button.new()
		up.text = "▲"
		up.custom_minimum_size = Vector2(56, 36)
		up.focus_mode = Control.FOCUS_NONE
		var vl := Label.new()
		vl.text = "0"
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vl.add_theme_font_size_override("font_size", 32)
		vl.modulate = Color(1.0, 0.88, 0.44, 1.0)
		vals.append(vl)
		var dn := Button.new()
		dn.text = "▼"
		dn.custom_minimum_size = Vector2(56, 36)
		dn.focus_mode = Control.FOCUS_NONE
		var idx := i
		up.pressed.connect(func() -> void:
			digits[idx] = (digits[idx] + 1) % 10
			vals[idx].text = str(digits[idx])
			GameState.play_tone(520.0, 460.0, 0.05, 0.16)
		)
		dn.pressed.connect(func() -> void:
			digits[idx] = (digits[idx] + 9) % 10
			vals[idx].text = str(digits[idx])
			GameState.play_tone(460.0, 400.0, 0.05, 0.16)
		)
		col.add_child(up)
		col.add_child(vl)
		col.add_child(dn)
		row.add_child(col)

	var status := _add_msg("Hint: Check the stopped Lobby & Boiler clocks (HH:MM).", Color(0.62, 0.88, 0.96, 0.92))
	var btn := Button.new()
	btn.text = "Unlock Safe"
	btn.custom_minimum_size = Vector2(180, 42)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(func() -> void:
		if digits[0] == 2 and digits[1] == 2 and digits[2] == 1 and digits[3] == 8:
			GameState.add_item("tape_reel_b")
			GameState.record_clue("safe_manifest", "Signed Freight #4 courier payout proves Dr. Henrik Lind bribed the lower station.")
			_finish("safe", "Safe opened (22:18)! Found Tape B & Lind's signed Freight #4 manifest.")
		else:
			GameState.play_error_sfx()
			status.text = "Wrong combination — remember the frozen clocks read 22:18!"
			status.modulate = Color(1.0, 0.44, 0.38, 1.0)
	)
	_body_vbox.add_child(btn)

static func caesar_shift(text: String, shift: int) -> String:
	var out := ""
	for i in range(text.length()):
		var ch := text[i]
		var idx := ALPHA.find(ch)
		if idx == -1:
			out += ch
		else:
			out += ALPHA[(idx + shift + 26) % 26]
	return out

# 2. CIPHER WHEEL PUZZLE (VKDIW shifted -3 -> SHAFT)
func _build_cipher() -> void:
	_title_lbl.text = "Cipher Wheel — Coded Archive Entry"
	var encoded := "VKDIW"
	var shift := [0]
	var has_uv: bool = bool(GameState.story_decisions.get("uv_cipher_seen", false)) or GameState.has_item("uv_flashlight")
	_add_msg("Rotate the Caesar cipher wheel to decode Maya's hidden keyword:")

	var out_lbl := Label.new()
	out_lbl.text = encoded
	out_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	out_lbl.add_theme_font_size_override("font_size", 32)
	out_lbl.modulate = Color(0.56, 0.90, 1.0, 1.0)
	_body_vbox.add_child(out_lbl)

	var ctrl := HBoxContainer.new()
	ctrl.alignment = BoxContainer.ALIGNMENT_CENTER
	ctrl.add_theme_constant_override("separation", 14)
	var m_btn := Button.new()
	m_btn.text = "◀ Shift -1"
	m_btn.custom_minimum_size = Vector2(115, 38)
	m_btn.focus_mode = Control.FOCUS_NONE
	var s_lbl := Label.new()
	s_lbl.text = "Shift: 0"
	s_lbl.custom_minimum_size = Vector2(88, 0)
	s_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var p_btn := Button.new()
	p_btn.text = "Shift +1 ▶"
	p_btn.custom_minimum_size = Vector2(115, 38)
	p_btn.focus_mode = Control.FOCUS_NONE
	var refresh := func() -> void:
		out_lbl.text = caesar_shift(encoded, shift[0])
		s_lbl.text = "Shift: %+d" % shift[0]
	m_btn.pressed.connect(func() -> void:
		shift[0] = maxi(-6, shift[0] - 1)
		GameState.play_tone(480.0, 420.0, 0.05, 0.16)
		refresh.call()
	)
	p_btn.pressed.connect(func() -> void:
		shift[0] = mini(6, shift[0] + 1)
		GameState.play_tone(520.0, 580.0, 0.05, 0.16)
		refresh.call()
	)
	ctrl.add_child(m_btn)
	ctrl.add_child(s_lbl)
	ctrl.add_child(p_btn)
	_body_vbox.add_child(ctrl)

	var hint_txt := "UV Ink reads: SHIFT -3  |  Carrier Freq: 104.2 MHz" if has_uv else "Hint: Craft the UV Lamp (UV Shell + UV Cell) — or try shifting backward (-3)!"
	var status := _add_msg(hint_txt, Color(0.76, 0.64, 1.0, 0.95) if has_uv else Color(0.62, 0.88, 0.96, 0.92))

	var ok_btn := Button.new()
	ok_btn.text = "Confirm Decoded Word"
	ok_btn.custom_minimum_size = Vector2(210, 42)
	ok_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok_btn.focus_mode = Control.FOCUS_NONE
	ok_btn.pressed.connect(func() -> void:
		if caesar_shift(encoded, shift[0]) == "SHAFT":
			GameState.story_decisions["uv_cipher_seen"] = true
			GameState.record_clue("cipher_204", "Decoded cipher 'SHAFT': Maya's beacon broadcasts on 104.2 MHz from Room 204.")
			_finish("cipher", "Cipher decoded: SHAFT! Hidden frequency noted: 104.2 MHz.")
		else:
			GameState.play_error_sfx()
			status.text = "Not a match — shift backward to -3!"
			status.modulate = Color(1.0, 0.44, 0.38, 1.0)
	)
	_body_vbox.add_child(ok_btn)

# 3. HIDDEN-OBJECT DRAWER PUZZLE (find 4 evidence scraps)
func _build_drawer() -> void:
	_title_lbl.text = "Hidden-Object Search — Archive Desk Drawer"
	_add_msg("Tap all 4 hidden clues tucked inside the cluttered desk drawer:")
	var board := Control.new()
	board.custom_minimum_size = Vector2(580, 210)
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.16, 0.12, 0.09, 1.0)
	board.add_child(bg)
	_body_vbox.add_child(board)

	var found := {"count": 0}
	var targets := [
		["Cipher Slip", Vector2(70, 48), Color(0.76, 0.62, 1.0, 1.0)],
		["104.2 Tag", Vector2(390, 36), Color(0.45, 0.90, 1.0, 1.0)],
		["Pattern Card", Vector2(180, 134), Color(1.0, 0.86, 0.40, 1.0)],
		["Red Wax Seal", Vector2(435, 138), Color(0.96, 0.36, 0.32, 1.0)],
	]
	var status := _add_msg("Found: 0 / 4 items  (Pattern: Moon · Signal · Peak · Reel)", Color(0.84, 0.90, 0.96, 0.95))

	for dec in [["Pencil", Vector2(260, 62)], ["Paperclip", Vector2(48, 132)], ["Old Stamp", Vector2(308, 152)]]:
		var db := Button.new()
		db.text = str(dec[0])
		db.position = dec[1] as Vector2
		db.modulate = Color(0.65, 0.62, 0.58, 0.65)
		db.focus_mode = Control.FOCUS_NONE
		db.pressed.connect(func() -> void:
			GameState.play_tone(240.0, 200.0, 0.07, 0.16)
			status.text = "Just desk clutter — keep looking for the 4 marked clues!"
		)
		board.add_child(db)

	for t in targets:
		var tb := Button.new()
		tb.text = "★ " + str(t[0])
		tb.position = t[1] as Vector2
		tb.modulate = t[2] as Color
		tb.focus_mode = Control.FOCUS_NONE
		tb.pressed.connect(func() -> void:
			tb.disabled = true
			tb.modulate.a = 0.28
			found["count"] += 1
			GameState.play_clue_sfx()
			status.text = "Found: %d / 4 items — Pattern Card shows: Moon · Signal · Peak · Reel" % found["count"]
			if found["count"] >= 4:
				GameState.record_clue("drawer_notes", "Desk drawer yielded the 104.2 MHz tag, Pattern Card (Moon·Signal·Peak·Reel), and Lind's wax seal.")
				_finish("drawer", "All 4 drawer clues recovered! Check the Symbol Cabinet & Radio Tuner.")
		)
		board.add_child(tb)

# 4. SYMBOL & PATTERN LOCK (Moon · Signal · Peak · Reel)
func _build_symbols() -> void:
	_title_lbl.text = "Symbol & Pattern Lock — Classified Cabinet"
	_add_msg("Tap each stone tile to match the pattern card from the desk drawer:")
	var pool := ["☽ Moon", "⚡ Signal", "▲ Peak", "◎ Reel"]
	var state: Array[int] = [2, 3, 1, 0]
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	_body_vbox.add_child(row)

	for i in range(4):
		var b := Button.new()
		b.custom_minimum_size = Vector2(124, 88)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 15)
		b.text = pool[state[i]]
		var idx := i
		b.pressed.connect(func() -> void:
			state[idx] = (state[idx] + 1) % 4
			b.text = pool[state[idx]]
			GameState.play_tone(500.0 + float(state[idx]) * 70.0, 480.0, 0.06, 0.18)
		)
		row.add_child(b)

	var status := _add_msg("Hint: Moon → Signal → Peak → Reel", Color(0.62, 0.88, 0.96, 0.92))
	var ok_btn := Button.new()
	ok_btn.text = "Unlock Cabinet"
	ok_btn.custom_minimum_size = Vector2(190, 42)
	ok_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok_btn.focus_mode = Control.FOCUS_NONE
	ok_btn.pressed.connect(func() -> void:
		if state[0] == 0 and state[1] == 1 and state[2] == 2 and state[3] == 3:
			GameState.record_clue("classified_dossier", "Classified dossier: Maya discovered Dr. Lind faked KR-09 data; Nadia kept the hatch wheel hidden to protect Maya.")
			_finish("symbols", "Cabinet unlocked! Classified dossier reveals why Nadia hid the shaft wheel.")
		else:
			GameState.play_error_sfx()
			status.text = "Lock jammed — align Moon · Signal · Peak · Reel!"
			status.modulate = Color(1.0, 0.44, 0.38, 1.0)
	)
	_body_vbox.add_child(ok_btn)

# 5. RADIO FREQUENCY TUNER (104.2 MHz)
func _build_radio() -> void:
	_title_lbl.text = "Radio Frequency Tuner — Archive Transceiver"
	_add_msg("Slide the dial to lock onto Maya's hidden emergency carrier wave:")
	var freq_lbl := Label.new()
	freq_lbl.text = "94.0 MHz  (STATIC)"
	freq_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	freq_lbl.add_theme_font_size_override("font_size", 26)
	freq_lbl.modulate = Color(1.0, 0.72, 0.38, 1.0)
	_body_vbox.add_child(freq_lbl)

	var meter := ProgressBar.new()
	meter.min_value = 0.0
	meter.max_value = 100.0
	meter.value = 12.0
	meter.custom_minimum_size = Vector2(460, 22)
	meter.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_body_vbox.add_child(meter)

	var slider := HSlider.new()
	slider.min_value = 88.0
	slider.max_value = 108.0
	slider.step = 0.2
	slider.value = 94.0
	slider.custom_minimum_size = Vector2(480, 32)
	slider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_body_vbox.add_child(slider)

	var status := _add_msg("Hint: Desk drawer & cipher notes point to 104.2 MHz.", Color(0.62, 0.88, 0.96, 0.92))
	slider.value_changed.connect(func(v: float) -> void:
		var dist: float = absf(v - 104.2)
		var sig: float = clampf(100.0 - dist * 16.0, 0.0, 100.0)
		meter.value = sig
		if dist <= 0.3:
			freq_lbl.text = "%.1f MHz  (★ CLEAR SIGNAL!)" % v
			freq_lbl.modulate = Color(0.42, 1.0, 0.58, 1.0)
			GameState.play_tone(720.0, 880.0, 0.08, 0.20)
		else:
			freq_lbl.text = "%.1f MHz  (STATIC)" % v
			freq_lbl.modulate = Color(1.0, 0.72, 0.38, 1.0)
			GameState.play_tone(180.0 + sig * 2.5, 160.0 + sig * 2.5, 0.05, 0.12)
	)

	var lock_btn := Button.new()
	lock_btn.text = "Lock Signal"
	lock_btn.custom_minimum_size = Vector2(180, 42)
	lock_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lock_btn.focus_mode = Control.FOCUS_NONE
	lock_btn.pressed.connect(func() -> void:
		if absf(slider.value - 104.2) <= 0.4:
			GameState.record_clue("radio_1042", "104.2 MHz broadcast confirms Maya is alive on backup power — waiting to expose Dr. Lind.")
			_finish("radio", "Locked 104.2 MHz! Maya's live distress beacon decoded!")
		else:
			GameState.play_error_sfx()
			status.text = "Too much static — tune precisely to 104.2 MHz!"
			status.modulate = Color(1.0, 0.44, 0.38, 1.0)
	)
	_body_vbox.add_child(lock_btn)

# 6. AUDIO MESSAGE RECONSTRUCTION (order 4 fragmented tape clips)
func _build_audio() -> void:
	_title_lbl.text = "Audio Reconstruction — Maya's 22:18 Tape"
	_add_msg("Tap the 4 tape segments in chronological order (1 → 4) to rebuild the message:")
	var clips := [
		[2, "\"…22:18 — Power just cut! Someone tripped the boiler relay!\""],
		[0, "\"…22:12 — I'm locking the real KR-09 logs inside Room 204.\""],
		[3, "\"…22:21 — Soren pulled the tram sensor. Don't let Lind leave!\""],
		[1, "\"…22:15 — I heard Dr. Lind paying for Freight #4 at the desk.\""],
	]
	var chosen: Array[int] = []
	var status := _add_msg("Selected: 0 / 4 segments", Color(0.62, 0.88, 0.96, 0.92))
	var btns: Array[Button] = []

	for c in clips:
		var b := Button.new()
		b.text = str(c[1])
		b.custom_minimum_size = Vector2(560, 42)
		b.focus_mode = Control.FOCUS_NONE
		var order_id: int = int(c[0])
		btns.append(b)
		b.pressed.connect(func() -> void:
			if chosen.has(order_id):
				return
			chosen.append(order_id)
			b.disabled = true
			GameState.play_tone(380.0 + float(order_id) * 95.0, 520.0, 0.14, 0.22)
			status.text = "Selected: %d / 4 segments" % chosen.size()
			if chosen.size() == 4:
				if chosen[0] == 0 and chosen[1] == 1 and chosen[2] == 2 and chosen[3] == 3:
					GameState.record_clue("maya_full_tape", "Full 22:18 tape proves Dr. Lind orchestrated Freight #4; Soren stalled the tram to stop him!")
					_finish("audio", "Tape reconstructed! You now have the full truth — ready for the Clue Board & Accusation!")
				else:
					GameState.play_error_sfx()
					status.text = "Wrong timeline order! Follow the timestamps (22:12 → 22:15 → 22:18 → 22:21)."
					status.modulate = Color(1.0, 0.44, 0.38, 1.0)
					chosen.clear()
					for x in btns:
						x.disabled = false
		)
		_body_vbox.add_child(b)

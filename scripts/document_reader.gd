class_name DocumentReader
extends Control

# Animated close-up Open Book / Binder / Clipboard / Stencil Plaque reader.
# Slides & tilts smoothly into view with a soft paper-rustle sound effect and
# lets players read documents & flip pages naturally like a mystery game.

signal closed()

var _card: PanelContainer
var _title_lbl: Label
var _stamp_lbl: Label
var _left_page: Label
var _right_page: Label
var _left_panel: PanelContainer
var _right_panel: PanelContainer
var _page_lbl: Label
var _next_btn: Button
var _close_btn: Button

var _pages: Array = []
var _page_idx: int = 0
var _is_open: bool = false
var _is_closing: bool = false

const DOCS := {
	"GuestLedger": {
		"title": "KESTREL RIDGE — GUEST LEDGER",
		"stamp": "PAGE TORN OUT",
		"style": "book",
		"pages": [
			[
				"OCT 14 — Check-In\n\n• Dr. Henrik Lind\n  Room 201 · Hydrologist\n  Purpose: Core Survey\n\n• Elena Morales\n  Room 203 · Press Photo\n  Purpose: Feature Story\n\n• Soren Takahashi\n  Staff Bunk · Cable Tech",
				"OCT 15 — FREIGHT LOG\n\n  [ TORN PAGE ]\n\n  Carbon impression on\n  underlying sheet:\n\n  \"H. LIND — FREIGHT #4\n   Lower Station Courier\n   22:00 Dispatch\"\n\n  ★ Spare Brass Key\n  tucked inside binding!"
			],
			[
				"OCT 16 — Notes\n\n• Maya Rao (Lead Geo)\n  Signed into Lower\n  Monitoring Shaft at\n  18:40.\n\n  No checkout signature\n  recorded.",
				"CARETAKER NOTE\n\n\"Do NOT enter the\nBoiler Corridor during\nthe whiteout.\n\n  Power relays trip at\n  55 kW load limit.\"\n\n        — N. Novak"
			],
		]
	},
	"SurveyBinder": {
		"title": "GLACIOLOGY SURVEY BINDER",
		"stamp": "CRITICAL",
		"style": "binder",
		"pages": [
			[
				"RAW ICE-CORE LOG\nSample Set: KR-09\nLead: Maya Rao\n\n• Fracture Depth: 14.2m\n• Melt Shear: 4.8x Norm\n• Slope Rating:\n   [ CRITICAL ]\n\nRECOMMENDATION:\nHalt ALL drilling\nimmediately.",
				"PUBLISHED COVER SHEET\nApproved By:\nDr. Henrik Lind\n\n• Fracture Depth: 4.1m\n• Slope Rating:\n   [ SAFE ]\n\nNOTE:\nMaya's CRITICAL log\nwas quietly swapped\nbefore filing."
			],
		]
	},
	"MayaClipboard": {
		"title": "MAINTENANCE SLIP — M.R.",
		"stamp": "VERIFIED",
		"style": "clipboard",
		"pages": [
			[
				"WORK ORDER #407\nInitialed: M.R.\n(Maya Rao)\n\nDATE: 3 days before\ndisappearance.\n\nLogged entry to:\nLOWER MONITORING SHAFT\nvia Boiler Bulkhead.",
				"HANDWRITTEN NOTE\n(back of slip)\n\n\"PA relay spliced to\nRoom 204 tape deck.\n\nIf power drops at\n22:18, backup reel\nkeeps looping.\nCheck Intercom!\""
			],
		]
	},
	"DieselGenerator": {
		"title": "GENERATOR LOAD PLAQUE",
		"stamp": "55 kW EXACT",
		"style": "metal",
		"pages": [
			[
				"AUXILIARY SHAFT LOCK\nPOWER SPECIFICATION\n\n  RELAY A  =  20 kW\n  RELAY B  =  35 kW\n  RELAY C  =  15 kW\n\nTARGET LOAD:\n  EXACTLY  55 kW",
				"CIRCUIT DIAGRAM\n\n  [A] 20 kW  (ON)\n+ [B] 35 kW  (ON)\n+ [C] 15 kW  (OFF)\n──────────────────\n=     55 kW  [GREEN]\n\n(Spare Iron Valve\nWheel hangs beside\nconsole frame.)"
			],
		]
	},
	"ShaftLogbook": {
		"title": "LOWER SHAFT — INSPECTION LOG",
		"stamp": "ACT II",
		"style": "book",
		"pages": [
			[
				"OCT 16 · 22:12\nLogged By: Maya Rao\n\n\"Lind signed the FALSE\nSAFE sheet today. I\npulled the raw drive &\ncame down here before\nhe could burn it.\"",
				"NOTE TO FINDER:\n\n\"I split the Room 204\nArchive key in two:\n • Splice Box (East)\n • Loose Pipe Plate\n\nCombine them, bring\nthe UV Lamp, and\ndecode the Archive!\""
			],
		]
	},
	"IntercomBox": {
		"title": "PA TERMINAL — BACKUP LOG",
		"stamp": "AUDIO DECODED",
		"style": "metal",
		"pages": [
			[
				"SOURCE: ELENA SD CARD\nTIMESTAMP: 22:18:04\nCHANNEL: Lower Line\n\n[REC 01:14]\n\"Freight #4 cleared.\nCut the PA relay and\nseal the hatch wheel.\"",
				"[REC 01:28]\n\"Erase Maya's shaft\ndrive before dawn.\nNo one hikes up in a\nwhiteout.\"\n\nVOICE MATCH:\nDr. Henrik Lind (98%)"
			],
		]
	},
}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	# Soft dimmed backdrop
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.03, 0.06, 0.72)
	bg.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and not _is_closing:
			close_doc()
	)
	add_child(bg)

	# Outer animated book/document frame
	_card = PanelContainer.new()
	_card.anchor_left = 0.5
	_card.anchor_top = 0.5
	_card.anchor_right = 0.5
	_card.anchor_bottom = 0.5
	_card.offset_left = -350.0
	_card.offset_top = -210.0
	_card.offset_right = 350.0
	_card.offset_bottom = 210.0
	_card.pivot_offset = Vector2(350.0, 210.0)
	add_child(_card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	_card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	# Header bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 18)
	_title_lbl.modulate = Color(0.98, 0.88, 0.62, 1.0)
	header.add_child(_title_lbl)

	_stamp_lbl = Label.new()
	_stamp_lbl.add_theme_font_size_override("font_size", 13)
	_stamp_lbl.modulate = Color(1.0, 0.36, 0.28, 0.96)
	header.add_child(_stamp_lbl)
	vbox.add_child(header)

	# Open 2-page spread inside a ScrollContainer so height NEVER overflows mobile screens!
	var doc_scroll := ScrollContainer.new()
	doc_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	doc_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(doc_scroll)

	var spread := HBoxContainer.new()
	spread.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread.add_theme_constant_override("separation", 10)
	doc_scroll.add_child(spread)

	_left_panel = PanelContainer.new()
	_left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_panel.pivot_offset = Vector2(150.0, 150.0)
	_left_page = Label.new()
	_left_page.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_left_page.add_theme_font_size_override("font_size", 14)
	var lm := MarginContainer.new()
	lm.add_theme_constant_override("margin_left", 16)
	lm.add_theme_constant_override("margin_right", 16)
	lm.add_theme_constant_override("margin_top", 14)
	lm.add_theme_constant_override("margin_bottom", 14)
	lm.add_child(_left_page)
	_left_panel.add_child(lm)
	spread.add_child(_left_panel)

	_right_panel = PanelContainer.new()
	_right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_panel.pivot_offset = Vector2(0.0, 150.0)
	_right_page = Label.new()
	_right_page.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right_page.add_theme_font_size_override("font_size", 14)
	var rm := MarginContainer.new()
	rm.add_theme_constant_override("margin_left", 16)
	rm.add_theme_constant_override("margin_right", 16)
	rm.add_theme_constant_override("margin_top", 14)
	rm.add_theme_constant_override("margin_bottom", 14)
	rm.add_child(_right_page)
	_right_panel.add_child(rm)
	spread.add_child(_right_panel)

	# Footer row (page counter + Flip Page + Close)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 12)
	_page_lbl = Label.new()
	_page_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_lbl.add_theme_font_size_override("font_size", 12)
	_page_lbl.modulate = Color(0.84, 0.80, 0.70, 0.90)
	footer.add_child(_page_lbl)

	_next_btn = Button.new()
	_next_btn.text = "Turn Page ▸"
	_next_btn.focus_mode = Control.FOCUS_NONE
	_next_btn.custom_minimum_size = Vector2(126, 38)
	_next_btn.pressed.connect(_turn_page)
	footer.add_child(_next_btn)

	_close_btn = Button.new()
	_close_btn.text = "Close Book"
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.custom_minimum_size = Vector2(126, 38)
	_close_btn.pressed.connect(close_doc)
	footer.add_child(_close_btn)
	vbox.add_child(footer)

func _make_box(bg: Color, border: Color, rad: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(rad)
	return sb

func _apply_theme(style: String) -> void:
	if style == "metal":
		_card.add_theme_stylebox_override("panel", _make_box(Color(0.10, 0.13, 0.17, 0.97), Color(0.45, 0.56, 0.66, 0.9), 12))
		_left_panel.add_theme_stylebox_override("panel", _make_box(Color(0.14, 0.18, 0.22, 1.0), Color(0.32, 0.42, 0.52, 0.8), 6))
		_right_panel.add_theme_stylebox_override("panel", _make_box(Color(0.14, 0.18, 0.22, 1.0), Color(0.32, 0.42, 0.52, 0.8), 6))
		_left_page.modulate = Color(0.86, 0.94, 0.98, 1.0)
		_right_page.modulate = Color(0.98, 0.88, 0.58, 1.0)
		_stamp_lbl.modulate = Color(0.42, 0.96, 0.64, 1.0)
		_close_btn.text = "Put Back"
	else:
		# Warm vintage leather cover & aged parchment paper pages!
		var cover := Color(0.24, 0.15, 0.10, 0.98) if style == "book" else Color(0.18, 0.21, 0.26, 0.98)
		_card.add_theme_stylebox_override("panel", _make_box(cover, Color(0.76, 0.58, 0.30, 0.9), 12))
		_left_panel.add_theme_stylebox_override("panel", _make_box(Color(0.94, 0.89, 0.78, 1.0), Color(0.72, 0.63, 0.48, 0.85), 5))
		_right_panel.add_theme_stylebox_override("panel", _make_box(Color(0.96, 0.91, 0.81, 1.0), Color(0.72, 0.63, 0.48, 0.85), 5))
		_left_page.modulate = Color(0.18, 0.13, 0.09, 1.0)
		_right_page.modulate = Color(0.18, 0.13, 0.09, 1.0)
		_stamp_lbl.modulate = Color(0.96, 0.28, 0.22, 1.0)
		_close_btn.text = "Close Book"

func has_doc(doc_key: String) -> bool:
	return DOCS.has(doc_key)

func open_doc(doc_key: String) -> bool:
	if not DOCS.has(doc_key):
		return false
	var info: Dictionary = DOCS[doc_key]
	_title_lbl.text = str(info["title"])
	_stamp_lbl.text = "[ %s ]" % str(info["stamp"])
	_pages = info["pages"]
	_page_idx = 0
	_apply_theme(str(info["style"]))
	_render_page()

	_is_open = true
	_is_closing = false
	visible = true
	GameState.play_tone(320.0, 520.0, 0.14, 0.24)  # Soft page-open swoosh

	# Tactile open-book pop & subtle tilt animation
	_card.scale = Vector2(0.72, 0.65)
	_card.rotation = -0.04
	_card.modulate.a = 0.0
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_card, "scale", Vector2(1.0, 1.0), 0.32)
	tw.tween_property(_card, "rotation", 0.0, 0.32)
	tw.tween_property(_card, "modulate:a", 1.0, 0.22)
	return true

func _render_page() -> void:
	var pair: Array = _pages[_page_idx]
	_left_page.text = str(pair[0])
	_right_page.text = str(pair[1])
	var total: int = _pages.size()
	_page_lbl.text = "Page %d / %d" % [_page_idx + 1, total]
	_next_btn.visible = (total > 1)
	if total > 1:
		_next_btn.text = "Next Page ▸" if _page_idx < total - 1 else "◂ Prev Page"

func _turn_page() -> void:
	if _pages.size() <= 1:
		return
	GameState.play_tone(460.0, 290.0, 0.11, 0.22)  # Crisp page-flip rustle
	_page_idx = (_page_idx + 1) % _pages.size()
	var tw := create_tween()
	tw.tween_property(_right_panel, "scale:x", 0.06, 0.12).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(_render_page)
	tw.tween_property(_right_panel, "scale:x", 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func is_doc_open() -> bool:
	return _is_open

func close_doc() -> void:
	if not _is_open or _is_closing:
		return
	_is_closing = true
	GameState.play_tone(360.0, 210.0, 0.12, 0.18)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_card, "scale", Vector2(0.82, 0.76), 0.18)
	tw.tween_property(_card, "modulate:a", 0.0, 0.18)
	tw.chain().tween_callback(func() -> void:
		visible = false
		_is_open = false
		_is_closing = false
		emit_signal("closed")
	)

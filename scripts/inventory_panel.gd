class_name InventoryPanel
extends Control

# Modular Ghost Case-style Inventory Bar + Item Inspect Modal + 2-Item Combine Mode.
# Reuses GameState.inventory, ITEM_DEFS, COMBINE_RECIPES, and SaveSystem persistence.

signal item_fly_requested(item_id: String)
signal toast_requested(msg: String)

var _holder: VBoxContainer
var _action_row: HBoxContainer
var _hint_lbl: Label
var _inspect_btn: Button
var _combine_btn: Button
var _clear_btn: Button
var _bar_panel: PanelContainer
var _scroll: ScrollContainer
var _slots_hbox: HBoxContainer

var _inspect_overlay: Control
var _insp_icon: TextureRect
var _insp_tag: Label
var _insp_title: Label
var _insp_desc: Label
var _insp_tip: Label

var _icons: Dictionary = {}
var _last_count: int = 0
var _suppressed: bool = false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in GameState.ITEM_DEFS.keys():
		var path := str(GameState.ITEM_DEFS[k]["icon"])
		if ResourceLoader.exists(path):
			_icons[k] = load(path)
	_build_bar()
	_build_inspect_modal()
	GameState.inventory_changed.connect(refresh)
	GameState.selection_changed.connect(refresh)
	_last_count = GameState.inventory.size()
	refresh()

func _pill(bg: Color, border: Color, radius: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

func _build_bar() -> void:
	_holder = VBoxContainer.new()
	_holder.anchor_left = 0.5
	_holder.anchor_right = 0.5
	_holder.anchor_top = 1.0
	_holder.anchor_bottom = 1.0
	_holder.offset_left = -280.0
	_holder.offset_right = 280.0
	_holder.offset_top = -132.0
	_holder.offset_bottom = -12.0
	_holder.alignment = BoxContainer.ALIGNMENT_END
	_holder.add_theme_constant_override("separation", 4)
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_holder)

	_action_row = HBoxContainer.new()
	_action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_action_row.add_theme_constant_override("separation", 6)
	_action_row.visible = false
	_holder.add_child(_action_row)

	_hint_lbl = Label.new()
	_hint_lbl.add_theme_font_size_override("font_size", 12)
	_hint_lbl.modulate = Color(1.0, 0.88, 0.42, 0.98)
	_action_row.add_child(_hint_lbl)

	_inspect_btn = Button.new()
	_inspect_btn.text = "Inspect"
	_inspect_btn.focus_mode = Control.FOCUS_NONE
	_inspect_btn.pressed.connect(_open_inspect)
	_action_row.add_child(_inspect_btn)

	_combine_btn = Button.new()
	_combine_btn.text = "Combine"
	_combine_btn.focus_mode = Control.FOCUS_NONE
	_combine_btn.pressed.connect(func() -> void:
		if GameState.selected_item == "":
			return
		GameState.combine_mode = not GameState.combine_mode
		GameState.play_tone(620.0, 720.0, 0.06, 0.18)
		refresh()
	)
	_action_row.add_child(_combine_btn)

	_clear_btn = Button.new()
	_clear_btn.text = "Clear"
	_clear_btn.focus_mode = Control.FOCUS_NONE
	_clear_btn.pressed.connect(func() -> void:
		GameState.combine_mode = false
		GameState.select_item("")
	)
	_action_row.add_child(_clear_btn)

	_bar_panel = PanelContainer.new()
	_bar_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar_panel.custom_minimum_size = Vector2(220, 0)
	_bar_panel.add_theme_stylebox_override("panel", _pill(Color(0.05, 0.07, 0.11, 0.84), Color(0.76, 0.66, 0.44, 0.68), 14))
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(300, 76)
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_slots_hbox = HBoxContainer.new()
	_slots_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_slots_hbox.add_theme_constant_override("separation", 8)
	_scroll.add_child(_slots_hbox)
	_bar_panel.add_child(_scroll)
	_holder.add_child(_bar_panel)

func _build_inspect_modal() -> void:
	_inspect_overlay = Control.new()
	_inspect_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_inspect_overlay.visible = false
	_inspect_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_inspect_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.06, 0.72)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			_inspect_overlay.visible = false
	)
	_inspect_overlay.add_child(dim)

	var card := PanelContainer.new()
	card.anchor_left = 0.5
	card.anchor_top = 0.5
	card.anchor_right = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -250.0
	card.offset_top = -155.0
	card.offset_right = 250.0
	card.offset_bottom = 155.0
	card.add_theme_stylebox_override("panel", _pill(Color(0.08, 0.11, 0.16, 0.96), Color(0.92, 0.76, 0.42, 0.85), 16))
	_inspect_overlay.add_child(card)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 20)
	m.add_theme_constant_override("margin_right", 20)
	m.add_theme_constant_override("margin_top", 16)
	m.add_theme_constant_override("margin_bottom", 16)
	card.add_child(m)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	m.add_child(vb)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	_insp_icon = TextureRect.new()
	_insp_icon.custom_minimum_size = Vector2(76, 76)
	_insp_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_insp_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(_insp_icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_insp_tag = Label.new()
	_insp_tag.add_theme_font_size_override("font_size", 11)
	_insp_tag.modulate = Color(0.56, 0.86, 0.98, 0.95)
	_insp_title = Label.new()
	_insp_title.add_theme_font_size_override("font_size", 20)
	_insp_title.modulate = Color(1.0, 0.90, 0.62, 1.0)
	info.add_child(_insp_tag)
	info.add_child(_insp_title)
	top.add_child(info)
	vb.add_child(top)

	_insp_desc = Label.new()
	_insp_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_insp_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_insp_desc.add_theme_font_size_override("font_size", 14)
	vb.add_child(_insp_desc)

	_insp_tip = Label.new()
	_insp_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_insp_tip.add_theme_font_size_override("font_size", 12)
	_insp_tip.modulate = Color(0.72, 0.94, 0.78, 0.92)
	vb.add_child(_insp_tip)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.custom_minimum_size = Vector2(120, 36)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(func() -> void: _inspect_overlay.visible = false)
	vb.add_child(close_btn)

func _open_inspect() -> void:
	var id: String = GameState.selected_item
	if id == "" or not GameState.ITEM_DEFS.has(id):
		return
	var def: Dictionary = GameState.ITEM_DEFS[id]
	_insp_icon.texture = _icons.get(id, null)
	_insp_tag.text = str(def.get("tag", "ITEM")).to_upper()
	_insp_title.text = str(def.get("name", id))
	_insp_desc.text = str(def.get("desc", "A useful item recovered inside Kestrel Ridge Station."))
	var can_combine := GameState.can_item_combine(id)
	_insp_tip.text = "Tip: Select this item and tap Combine to pair it with another piece." if can_combine else "Tip: Select this item and tap the matching object in the room to use it."
	GameState.play_tone(480.0, 620.0, 0.09, 0.22)
	_inspect_overlay.visible = true

func is_inspect_open() -> bool:
	return _inspect_overlay != null and _inspect_overlay.visible

func set_suppressed(flag: bool) -> void:
	_suppressed = flag
	if _suppressed:
		_inspect_overlay.visible = false
	refresh()

func get_icon(item_id: String) -> Texture2D:
	return _icons.get(item_id, null)

func refresh() -> void:
	if _slots_hbox == null:
		return
	for ch in _slots_hbox.get_children():
		ch.queue_free()

	var count: int = GameState.inventory.size()
	if count > _last_count and count > 0:
		var newest: String = GameState.inventory[count - 1]
		emit_signal("toast_requested", "ITEM ADDED: %s (tap slot to inspect or use!)" % GameState.get_item_name(newest))
		emit_signal("item_fly_requested", newest)
	_last_count = count

	var show_bar: bool = not _suppressed
	_bar_panel.visible = show_bar

	var sel: String = GameState.selected_item
	_action_row.visible = show_bar and (count > 0) and (sel != "")
	if _action_row.visible:
		if GameState.combine_mode:
			_hint_lbl.text = "COMBINE %s + tap 2nd item!" % GameState.get_item_name(sel).to_upper()
			_combine_btn.modulate = Color(1.0, 0.85, 0.28, 1.0)
		else:
			_hint_lbl.text = "%s" % GameState.get_item_name(sel).to_upper()
			_combine_btn.modulate = Color(1.0, 1.0, 1.0, 0.94)
		_combine_btn.disabled = (count < 2)

	if count == 0:
		if _scroll:
			_scroll.custom_minimum_size = Vector2(320, 40)
		var empty_lbl := Label.new()
		empty_lbl.text = "INVENTORY (0)  ·  Pick up keys & tools to use here"
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.modulate = Color(0.84, 0.88, 0.94, 0.78)
		_slots_hbox.add_child(empty_lbl)
		return

	if _scroll:
		var target_w: float = clampf(float(count) * 86.0 - 8.0, 96.0, 520.0)
		_scroll.custom_minimum_size = Vector2(target_w, 76)

	for item_id in GameState.inventory:
		var is_sel: bool = (sel == item_id)
		var slot := Button.new()
		slot.custom_minimum_size = Vector2(78, 70)
		slot.focus_mode = Control.FOCUS_NONE
		slot.text = GameState.get_item_name(item_id)
		slot.icon = _icons.get(item_id, null)
		slot.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		slot.expand_icon = true
		slot.add_theme_font_size_override("font_size", 10)
		var border_col := Color(1.0, 0.85, 0.28, 1.0) if is_sel else Color(0.50, 0.56, 0.66, 0.65)
		var bg_col := Color(0.26, 0.21, 0.08, 0.94) if is_sel else Color(0.09, 0.12, 0.18, 0.88)
		slot.add_theme_stylebox_override("normal", _pill(bg_col, border_col, 10))
		slot.add_theme_stylebox_override("hover", _pill(bg_col.lightened(0.1), border_col, 10))
		slot.add_theme_stylebox_override("pressed", _pill(bg_col.lightened(0.15), border_col, 10))
		var cid: String = item_id
		slot.pressed.connect(func() -> void: _on_slot_pressed(cid))
		_slots_hbox.add_child(slot)

func _on_slot_pressed(item_id: String) -> void:
	if GameState.combine_mode and GameState.selected_item != "" and GameState.selected_item != item_id:
		var res: Dictionary = GameState.try_combine_items(GameState.selected_item, item_id)
		if res.get("ok", false):
			emit_signal("toast_requested", str(res["msg"]))
			emit_signal("item_fly_requested", str(res["result"]))
		else:
			GameState.play_error_sfx()
			emit_signal("toast_requested", str(res["msg"]))
		return
	GameState.combine_mode = false
	GameState.select_item(item_id)

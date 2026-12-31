extends Node3D

# Adds beginner-friendly 3D world signposting to every room:
#  - Subtle glowing golden beacons above uncollected clue objects
#  - Warm amber "!" badges above unquestioned NPCs
#  - Clear floating 3D labels above doors & the Boiler Shaft Hatch / Breaker Panel
#  - Soft glowing floor ring highlighting the player's current next objective

var _beacons: Array[Dictionary] = []
var _door_labels: Dictionary = {}
var _ring_mesh: MeshInstance3D = null
var _t: float = 0.0
var _room_key: String = ""

func setup(room_title: String) -> void:
	var low := room_title.to_upper()
	if low.find("LOBBY") != -1:
		_room_key = "LOBBY"
	elif low.find("LOUNGE") != -1:
		_room_key = "LOUNGE"
	elif low.find("BOILER") != -1:
		_room_key = "BOILER"
	elif low.find("SHAFT") != -1:
		_room_key = "SHAFT"
	elif low.find("204") != -1:
		_room_key = "ARCHIVE"

	var interactables := get_parent().get_node_or_null("Interactables")
	if interactables == null:
		return

	_add_door_signs(interactables)
	_build_beacons(interactables)
	_build_goal_ring()
	_refresh_state()

	GameState.clue_added.connect(func(_id: String, _sum: String) -> void: _refresh_state())
	GameState.boiler_relays_changed.connect(_refresh_state)
	GameState.inventory_changed.connect(_refresh_state)

func _make_sign(text: String, pos: Vector3, col: Color, font_sz: int = 40, px: float = 0.0042) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.font_size = font_sz
	lbl.pixel_size = px
	lbl.modulate = col
	lbl.outline_size = 10
	lbl.outline_modulate = Color(0.03, 0.04, 0.07, 0.94)
	add_child(lbl)
	return lbl

func _add_door_signs(interactables: Node) -> void:
	var door_defs: Array = []
	if _room_key == "LOBBY":
		door_defs = [
			["LoungeDoor", "← OBSERVATION LOUNGE", Vector3(0.45, 1.38, 0.0), Color(0.82, 0.93, 1.0, 0.95)],
			["BasementDoor", "BOILER ROOM →", Vector3(0.0, 1.38, 0.35), Color(1.0, 0.85, 0.56, 0.95)],
		]
	elif _room_key == "LOUNGE":
		door_defs = [
			["LobbyReturnDoor", "↑ GRAND LOBBY", Vector3(0.0, 1.35, -0.35), Color(0.86, 0.94, 1.0, 0.95)],
		]
	elif _room_key == "BOILER":
		door_defs = [
			["LobbyDoor", "↑ GRAND LOBBY", Vector3(0.0, 1.35, -0.35), Color(0.86, 0.94, 1.0, 0.95)],
			["ShaftHatch", "LOCKED HATCH · 55 kW", Vector3(0.0, 1.05, 0.35), Color(1.0, 0.45, 0.38, 0.96)],
			["RelayB", "BREAKER PANEL (55 kW)", Vector3(-0.35, 0.95, 0.0), Color(1.0, 0.86, 0.46, 0.96)],
		]
	elif _room_key == "SHAFT":
		door_defs = [
			["BoilerLadder", "↑ BOILER ROOM", Vector3(0.0, 1.45, -0.35), Color(0.86, 0.94, 1.0, 0.95)],
			["Room204Door", "ROOM 204 (LOCKED · 204 KEY)", Vector3(0.0, 1.48, 0.35), Color(1.0, 0.62, 0.36, 0.96)],
		]
	elif _room_key == "ARCHIVE":
		door_defs = [
			["ShaftReturnDoor", "↑ LOWER SHAFT", Vector3(0.0, 1.45, -0.35), Color(0.86, 0.94, 1.0, 0.95)],
			["FinalCaseBoard", "★ FINAL CASE BOARD", Vector3(0.35, 1.15, 0.0), Color(1.0, 0.86, 0.40, 0.98)],
		]

	for d in door_defs:
		var node := interactables.get_node_or_null(str(d[0])) as Node3D
		if node == null:
			continue
		var lbl := _make_sign(str(d[1]), node.global_position + (d[2] as Vector3), d[3] as Color, 36, 0.0040)
		_door_labels[str(d[0])] = lbl

func _build_beacons(interactables: Node) -> void:
	for ch in interactables.get_children():
		if not (ch is StaticBody3D):
			continue
		if not ch.visible:
			continue
		var clue_id: String = ""
		if "grants_clue_id" in ch:
			clue_id = str(ch.grants_clue_id)
		var is_npc: bool = ch.name.find("NPC") != -1
		if clue_id == "" and not is_npc:
			continue
		# Hatch gets its own live door label above
		if ch.name == "ShaftHatch":
			continue

		var glyph: String = "!" if is_npc else "◆"
		var col: Color = Color(1.0, 0.78, 0.25, 0.98) if is_npc else Color(1.0, 0.88, 0.42, 0.95)
		var base_pos: Vector3 = ch.global_position
		var y_off: float = 2.38 if is_npc else 0.78
		if ch.name.find("Clock") != -1:
			y_off = -0.62
		elif ch.name == "PanoramicWindow":
			y_off = 0.0
		elif ch.name == "IntercomBox":
			y_off = 0.50
		elif ch.name == "GuestLedger":
			y_off = 0.62

		var lbl := _make_sign(glyph, base_pos + Vector3(0.0, y_off, 0.0), col, 58 if is_npc else 44, 0.0048)
		_beacons.append({
			"node": lbl,
			"clue_id": clue_id,
			"base_y": base_pos.y + y_off,
			"phase": float(_beacons.size()) * 0.85,
		})

func _build_goal_ring() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.48
	torus.outer_radius = 0.60
	torus.rings = 24
	torus.ring_segments = 8
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.84, 0.34, 0.72)
	torus.material = mat
	_ring_mesh = MeshInstance3D.new()
	_ring_mesh.name = "GoalRing"
	_ring_mesh.mesh = torus
	_ring_mesh.visible = false
	add_child(_ring_mesh)

func _pick_goal_node(interactables: Node) -> Node3D:
	if _room_key == "LOBBY":
		if not GameState.clues_found.has("nadia_warning"):
			return interactables.get_node_or_null("NadiaNPC") as Node3D
		if not GameState.items_ever_picked.has("brass_key"):
			return interactables.get_node_or_null("GuestLedger") as Node3D
		if not GameState.items_ever_picked.has("fuse_35a"):
			return interactables.get_node_or_null("LoungeDoor") as Node3D
		return interactables.get_node_or_null("BasementDoor") as Node3D
	elif _room_key == "LOUNGE":
		if not GameState.items_ever_picked.has("sd_card"):
			return interactables.get_node_or_null("ElenaNPC") as Node3D
		if not GameState.intercom_sd_inserted:
			return interactables.get_node_or_null("IntercomBox") as Node3D
		if not GameState.items_ever_picked.has("fuse_35a"):
			return interactables.get_node_or_null("LindSatchel") as Node3D
		return interactables.get_node_or_null("LobbyReturnDoor") as Node3D
	elif _room_key == "BOILER":
		if not GameState.items_ever_picked.has("wire_cutters"):
			return interactables.get_node_or_null("WireCutters") as Node3D
		if not GameState.relay_seal_cut or not GameState.relay_b_fuse_installed or not GameState.boiler_power_balanced:
			return interactables.get_node_or_null("RelayB") as Node3D
		if not GameState.items_ever_picked.has("valve_wheel"):
			return interactables.get_node_or_null("DieselGenerator") as Node3D
		if not GameState.hatch_wheel_attached:
			return interactables.get_node_or_null("ShaftHatch") as Node3D
		return interactables.get_node_or_null("ShaftHatch") as Node3D
	elif _room_key == "SHAFT":
		if not GameState.items_ever_picked.has("torch_shell"):
			return interactables.get_node_or_null("WinchMachinery") as Node3D
		if not GameState.items_ever_picked.has("key_shaft"):
			return interactables.get_node_or_null("JunctionPanel") as Node3D
		if not GameState.items_ever_picked.has("uv_battery"):
			return interactables.get_node_or_null("SupplyCrate") as Node3D
		if not GameState.items_ever_picked.has("key_head"):
			return interactables.get_node_or_null("HiddenCompartment") as Node3D
		return interactables.get_node_or_null("Room204Door") as Node3D
	elif _room_key == "ARCHIVE":
		if not GameState.solved_puzzles.get("drawer", false):
			return interactables.get_node_or_null("ArchiveDeskDrawer") as Node3D
		if not GameState.solved_puzzles.get("safe", false):
			return interactables.get_node_or_null("ArchiveSafe") as Node3D
		if not GameState.solved_puzzles.get("cipher", false):
			return interactables.get_node_or_null("CipherJournal") as Node3D
		if not GameState.solved_puzzles.get("symbols", false):
			return interactables.get_node_or_null("SymbolCabinet") as Node3D
		if not GameState.solved_puzzles.get("radio", false):
			return interactables.get_node_or_null("RadioTuner") as Node3D
		if not GameState.solved_puzzles.get("audio", false):
			return interactables.get_node_or_null("TapeDeck") as Node3D
		return interactables.get_node_or_null("FinalCaseBoard") as Node3D
	return null

func _refresh_state() -> void:
	for b in _beacons:
		var cid: String = str(b["clue_id"])
		var show: bool = (cid == "") or (not GameState.clues_found.has(cid))
		(b["node"] as Label3D).visible = show

	if _door_labels.has("BasementDoor"):
		var bl: Label3D = _door_labels["BasementDoor"] as Label3D
		if GameState.boiler_door_unlocked:
			bl.text = "BOILER ROOM →"
			bl.modulate = Color(0.56, 0.96, 1.0, 0.96)
		else:
			bl.text = "BOILER ROOM (LOCKED · KEY)"
			bl.modulate = Color(1.0, 0.72, 0.36, 0.96)

	if _door_labels.has("RelayB"):
		var rl: Label3D = _door_labels["RelayB"] as Label3D
		if not GameState.relay_seal_cut:
			rl.text = "SEALED · USE CUTTERS"
			rl.modulate = Color(1.0, 0.52, 0.36, 0.98)
		elif not GameState.relay_b_fuse_installed:
			rl.text = "RELAY B · NEEDS 35A FUSE"
			rl.modulate = Color(1.0, 0.76, 0.34, 0.98)
		else:
			rl.text = "BREAKER PANEL (55 kW)"
			rl.modulate = Color(0.60, 0.98, 0.66, 0.98)

	if _door_labels.has("Room204Door"):
		var r2: Label3D = _door_labels["Room204Door"] as Label3D
		if bool(GameState.unlocked_locations.get("room_204", false)):
			r2.text = "★ ROOM 204 RADIO ARCHIVE →"
			r2.modulate = Color(0.42, 1.0, 0.72, 0.98)
		else:
			r2.text = "ROOM 204 (LOCKED · 204 KEY)"
			r2.modulate = Color(1.0, 0.62, 0.36, 0.96)

	if _door_labels.has("ShaftHatch"):
		var hl: Label3D = _door_labels["ShaftHatch"] as Label3D
		if GameState.boiler_power_balanced and GameState.hatch_wheel_attached:
			hl.text = "★ ENTER LOWER SHAFT (ACT II)"
			hl.modulate = Color(0.35, 1.0, 0.56, 0.98)
		elif GameState.boiler_power_balanced:
			hl.text = "★ NEEDS VALVE WHEEL"
			hl.modulate = Color(0.98, 0.92, 0.34, 0.98)
		else:
			hl.text = "LOCKED HATCH · %d / 55 kW" % GameState.get_boiler_kw()
			hl.modulate = Color(1.0, 0.45, 0.38, 0.96)

	var interactables := get_parent().get_node_or_null("Interactables")
	if interactables and _ring_mesh:
		var target := _pick_goal_node(interactables)
		if target:
			_ring_mesh.visible = true
			_ring_mesh.position = Vector3(target.global_position.x, 0.04, target.global_position.z)
		else:
			_ring_mesh.visible = false

func _process(delta: float) -> void:
	_t += delta
	for b in _beacons:
		var lbl := b["node"] as Label3D
		if lbl.visible:
			var ph: float = float(b["phase"])
			lbl.position.y = float(b["base_y"]) + sin(_t * 2.6 + ph) * 0.09
	if _ring_mesh and _ring_mesh.visible:
		var sc: float = 0.94 + sin(_t * 3.0) * 0.08
		_ring_mesh.scale = Vector3(sc, 1.0, sc)

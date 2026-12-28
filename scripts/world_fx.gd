class_name WorldFX
extends RefCounted

# Reusable procedural 3D visual animations for WHITEOUT: Station 9:
#  - Hinged door swing animation (reparents door panel onto real hinge pivot!)
#  - 3D Brass Key insert & turn animation
#  - 3D Iron Valve Wheel attach & spin animation on the Lower Shaft Hatch
#  - 3D glowing 35A Fuse mesh popping into Relay B's socket
#  - Golden spark burst when cutting the breaker panel lock-tie

static func _reparent_keep(child: Node3D, new_parent: Node3D) -> void:
	var xf: Transform3D = child.global_transform
	child.get_parent().remove_child(child)
	new_parent.add_child(child)
	child.global_transform = xf

static func swing_door_open(door: Node3D, on_done: Callable) -> void:
	if door == null:
		on_done.call()
		return
	var host := door.get_tree().current_scene
	if host == null:
		on_done.call()
		return

	# Find the swinging panel + handle children and build a hinge pivot on the real edge
	var pivot := door.get_node_or_null("HingePivot") as Node3D
	var swing_angle_y: float = -1.35  # ~77 deg inward swing

	if pivot == null:
		var parts: Array[Node3D] = []
		var hinge_local := Vector3.ZERO
		if door.name == "BasementDoor":
			for nm in ["DoorMesh", "Handle"]:
				var n := door.get_node_or_null(nm) as Node3D
				if n:
					parts.append(n)
			hinge_local = Vector3(0.57, 0.0, 0.0)
			swing_angle_y = -1.32
		elif door.name == "LoungeDoor":
			for nm in ["Panel", "BrassHandle"]:
				var n := door.get_node_or_null(nm) as Node3D
				if n:
					parts.append(n)
			hinge_local = Vector3(0.0, 0.0, -0.72)
			swing_angle_y = 1.32
		elif door.name == "Room204Door":
			for nm in ["DoorMesh", "Handle"]:
				var n := door.get_node_or_null(nm) as Node3D
				if n:
					parts.append(n)
			hinge_local = Vector3(0.67, 0.0, 0.0)
			swing_angle_y = -1.32

		if not parts.is_empty():
			pivot = Node3D.new()
			pivot.name = "HingePivot"
			pivot.position = hinge_local
			door.add_child(pivot)
			for p in parts:
				_reparent_keep(p, pivot)

	# Soft wooden creak + latch click
	GameState.play_tone(145.0, 92.0, 0.36, 0.28)

	if pivot:
		var tw := door.create_tween()
		tw.tween_property(pivot, "rotation:y", swing_angle_y, 0.62).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.10)
		tw.tween_callback(on_done)
	else:
		# Fallback slight pause for rooms without separate panel geometry
		var tw2 := door.create_tween()
		tw2.tween_interval(0.28)
		tw2.tween_callback(on_done)

static func play_key_turn_fx(door: Node3D) -> void:
	if door == null:
		return
	var key := Node3D.new()
	key.name = "KeyAnim"
	key.position = Vector3(-0.36, -0.05, 0.28)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.98, 0.80, 0.28, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.95, 0.72, 0.20, 1.0)
	mat.emission_energy_multiplier = 1.4
	mat.metallic = 0.85
	mat.roughness = 0.25

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.035
	tm.outer_radius = 0.06
	tm.material = mat
	ring.mesh = tm
	ring.rotation.x = PI * 0.5
	ring.position.z = 0.06
	key.add_child(ring)

	var shaft := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.012
	cm.bottom_radius = 0.012
	cm.height = 0.14
	cm.material = mat
	shaft.mesh = cm
	shaft.rotation.x = PI * 0.5
	shaft.position.z = -0.02
	key.add_child(shaft)

	door.add_child(key)
	var tw := door.create_tween()
	tw.tween_property(key, "position:z", 0.14, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(key, "rotation:z", PI * 0.55, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.18)
	tw.tween_property(key, "scale", Vector3.ZERO, 0.18)
	tw.tween_callback(key.queue_free)

static func spawn_sparks(parent: Node3D, local_pos: Vector3 = Vector3(-0.08, 0.05, 0.0)) -> void:
	if parent == null:
		return
	var p := CPUParticles3D.new()
	p.position = local_pos
	p.amount = 18
	p.one_shot = true
	p.explosiveness = 0.92
	p.lifetime = 0.55
	p.direction = Vector3(-1.0, 0.4, 0.0)
	p.spread = 65.0
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 3.4
	p.gravity = Vector3(0.0, -7.5, 0.0)
	var q := BoxMesh.new()
	q.size = Vector3(0.025, 0.025, 0.025)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.86, 0.35, 1.0)
	q.material = m
	p.mesh = q
	parent.add_child(p)
	p.emitting = true
	var tw := parent.create_tween()
	tw.tween_interval(0.9)
	tw.tween_callback(p.queue_free)

static func attach_fuse_mesh(relay_b: Node3D) -> void:
	if relay_b == null or relay_b.get_node_or_null("InstalledFuse") != null:
		return
	var fuse := MeshInstance3D.new()
	fuse.name = "InstalledFuse"
	var cm := CylinderMesh.new()
	cm.top_radius = 0.028
	cm.bottom_radius = 0.028
	cm.height = 0.14
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.72, 0.24, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.62, 0.18, 1.0)
	mat.emission_energy_multiplier = 2.6
	cm.material = mat
	fuse.mesh = cm
	fuse.position = Vector3(-0.08, -0.14, 0.0)
	fuse.scale = Vector3(0.1, 0.1, 0.1)
	relay_b.add_child(fuse)
	var tw := relay_b.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(fuse, "scale", Vector3.ONE, 0.28)

static func attach_and_spin_valve_wheel(hatch: Node3D, on_done: Callable) -> void:
	if hatch == null:
		on_done.call()
		return
	var wheel := hatch.get_node_or_null("AttachedWheel") as Node3D
	if wheel == null:
		wheel = Node3D.new()
		wheel.name = "AttachedWheel"
		wheel.position = Vector3(0.0, 0.0, 0.28)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.86, 0.22, 0.18, 1.0)
		mat.metallic = 0.55
		mat.roughness = 0.35

		var rim := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.20
		tm.outer_radius = 0.26
		tm.material = mat
		rim.mesh = tm
		rim.rotation.x = PI * 0.5
		wheel.add_child(rim)

		for ang in [0.0, PI * 0.25, PI * 0.5, PI * 0.75]:
			var spoke := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.46, 0.045, 0.04)
			bm.material = mat
			spoke.mesh = bm
			spoke.rotation.z = ang
			wheel.add_child(spoke)

		var hub := MeshInstance3D.new()
		var hm := CylinderMesh.new()
		hm.top_radius = 0.07
		hm.bottom_radius = 0.07
		hm.height = 0.08
		var hmat := StandardMaterial3D.new()
		hmat.albedo_color = Color(0.92, 0.76, 0.32, 1.0)
		hmat.metallic = 0.85
		hm.material = hmat
		hub.mesh = hm
		hub.rotation.x = PI * 0.5
		wheel.add_child(hub)
		hatch.add_child(wheel)

	wheel.scale = Vector3(0.2, 0.2, 0.2)
	wheel.rotation.z = 0.0
	var tw := hatch.create_tween()
	tw.tween_property(wheel, "scale", Vector3.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(wheel, "rotation:z", TAU * 1.5, 0.85).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(0.15)
	tw.tween_callback(on_done)

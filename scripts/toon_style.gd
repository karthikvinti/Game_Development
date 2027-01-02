class_name ToonStyle
extends RefCounted

static var _toon_shader: Shader = null
static var _outline_shader: Shader = null

const NO_OUTLINE_TOKENS := ["_Lens", "_Iris", "_EyeW", "_BrowScar", "_Rim_", "_Bridge", "_Temple_", "Eye", "eye", "Brow", "brow", "eyebrow", "low-poly", "Hair", "hair", "braid", "bob", "short", "ponytail", "Lash"]
const THIN_OUTLINE_TOKENS := ["_Nose", "_Lips", "_Ear_", "_Button", "_Snap", "_Key", "_Badge", "_Tie", "Glass", "Compass", "Lanyard", "Stripe", "Camera", "Acc_"]

static func apply_to_character(root: Node, head_scale: float = 1.0) -> void:
	if root == null:
		return
	if _toon_shader == null:
		_toon_shader = load("res://shaders/toon_character.gdshader")
	if _outline_shader == null:
		_outline_shader = load("res://shaders/toon_outline.gdshader")
	if _toon_shader == null or _outline_shader == null:
		return

	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			var nm: String = mi.name
			_stylize_mesh(mi, nm)
		for ch in cur.get_children():
			stack.append(ch)

static func _matches(nm: String, tokens: Array) -> bool:
	for t in tokens:
		if nm.find(str(t)) != -1:
			return true
	return false

static func find_skeleton(root: Node) -> Skeleton3D:
	if root == null:
		return null
	if root is Skeleton3D:
		return root as Skeleton3D
	for ch in root.get_children():
		var found := find_skeleton(ch)
		if found != null:
			return found
	return null

static func apply_skel_euler(skel: Skeleton3D, idx: int, skel_euler: Vector3) -> void:
	if skel == null or idx < 0:
		return
	var rest_local: Basis = skel.get_bone_rest(idx).basis.orthonormalized()
	var parent_idx: int = skel.get_bone_parent(idx)
	var parent_rest_global: Basis = Basis.IDENTITY
	if parent_idx >= 0:
		parent_rest_global = skel.get_bone_global_rest(parent_idx).basis.orthonormalized()
	var delta_skel: Basis = Basis.from_euler(skel_euler)
	var target_local: Basis = (parent_rest_global.inverse() * delta_skel * parent_rest_global * rest_local).orthonormalized()
	skel.set_bone_pose_rotation(idx, target_local.get_rotation_quaternion())

static func bone_parent_rest_basis(skel: Skeleton3D, idx: int) -> Basis:
	if skel == null or idx < 0:
		return Basis.IDENTITY
	var pidx: int = skel.get_bone_parent(idx)
	if pidx < 0:
		return Basis.IDENTITY
	return skel.get_bone_global_rest(pidx).basis.orthonormalized()

static func aim_bone_dir(
	skel: Skeleton3D,
	idx: int,
	target_dir_skel: Vector3,
	parent_global_basis: Basis
) -> Basis:
	if skel == null or idx < 0:
		return parent_global_basis
	var rest_local: Basis = skel.get_bone_rest(idx).basis.orthonormalized()
	var p_basis: Basis = parent_global_basis.orthonormalized()
	var cur_global: Basis = (p_basis * rest_local).orthonormalized()
	var cur_dir: Vector3 = cur_global.y.normalized()
	var tgt_dir: Vector3 = target_dir_skel.normalized()
	var q_align := Quaternion(cur_dir, tgt_dir)
	var target_global: Basis = (Basis(q_align) * cur_global).orthonormalized()
	var target_local: Basis = (p_basis.inverse() * target_global).orthonormalized()
	skel.set_bone_pose_rotation(idx, target_local.get_rotation_quaternion())
	return target_global

static func _stylize_mesh(mi: MeshInstance3D, nm: String) -> void:
	# Free Fire-style crisp stylized PBR shading:
	#  - Zero comic ink outlines (clean modern 3D silhouettes)
	#  - Natural athletic proportions (1:1 heads baked cleanly in Blender)
	#  - Glossy eyes, satin skin, crisp brushed metals & tactical fabric rim lighting!
	var mesh: Mesh = mi.mesh
	if mesh == null:
		return
	var sc: int = mesh.get_surface_count()
	for i in range(sc):
		var orig: Material = mi.get_active_material(i)
		if not (orig is BaseMaterial3D):
			continue
		var bm: BaseMaterial3D = (orig as BaseMaterial3D).duplicate() as BaseMaterial3D
		var mat_name: String = (nm + " " + bm.resource_name).to_lower()
		var has_tex: bool = bm.albedo_texture != null

		if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and not (
			mat_name.find("hair") != -1
			or mat_name.find("brow") != -1
			or mat_name.find("braid") != -1
			or mat_name.find("bob") != -1
			or mat_name.find("short") != -1
			or mat_name.find("ponytail") != -1
			or mat_name.find("eyelash") != -1
		):
			mi.set_surface_override_material(i, bm)
			continue

		var is_hair_or_brow: bool = (
			mat_name.find("hair") != -1
			or mat_name.find("brow") != -1
			or mat_name.find("braid") != -1
			or mat_name.find("bob") != -1
			or mat_name.find("short") != -1
			or mat_name.find("ponytail") != -1
			or mat_name.find("eyelash") != -1
		)
		var is_eye: bool = (mat_name.find("eye") != -1 or mat_name.find("low-poly") != -1) and not is_hair_or_brow
		var is_skin: bool = mat_name.find("skin") != -1 or mat_name.find("body") != -1 or mat_name.find("lips") != -1 or mat_name.find("base") != -1
		var is_metal: bool = (
			mat_name.find("gold") != -1
			or mat_name.find("brass") != -1
			or mat_name.find("badge") != -1
			or mat_name.find("buckle") != -1
			or mat_name.find("key") != -1
			or mat_name.find("snap") != -1
			or mat_name.find("compass") != -1
			or mat_name.find("lens") != -1
			or mat_name.find("frame") != -1
			or bm.metallic > 0.55
		)
		var is_reflective: bool = mat_name.find("reflective") != -1 or mat_name.find("stripe") != -1

		bm.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
		bm.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		bm.next_pass = null

		if is_hair_or_brow and has_tex:
			bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			bm.alpha_scissor_threshold = 0.42
			bm.cull_mode = BaseMaterial3D.CULL_DISABLED
			bm.roughness = 0.52
			bm.metallic = 0.08
			bm.rim_enabled = true
			bm.rim = 0.30
			bm.rim_tint = 0.38
		elif is_eye:
			bm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			bm.cull_mode = BaseMaterial3D.CULL_BACK
			bm.roughness = 0.08
			bm.metallic = 0.0
			bm.clearcoat_enabled = true
			bm.clearcoat = 0.85
			bm.clearcoat_roughness = 0.06
		elif is_metal:
			bm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			bm.cull_mode = BaseMaterial3D.CULL_BACK
			bm.metallic = 0.88
			bm.roughness = 0.24
			bm.rim_enabled = true
			bm.rim = 0.22
			bm.rim_tint = 0.5
		elif is_reflective:
			bm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			bm.cull_mode = BaseMaterial3D.CULL_BACK
			bm.metallic = 0.55
			bm.roughness = 0.22
			bm.rim_enabled = true
			bm.rim = 0.42
			bm.rim_tint = 0.15
		elif is_skin:
			bm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			bm.cull_mode = BaseMaterial3D.CULL_BACK
			bm.metallic = 0.0
			bm.roughness = 0.56
			bm.rim_enabled = true
			bm.rim = 0.24
			bm.rim_tint = 0.40
		else:
			# Crisp tactical outfits, coats, parkas, scarves, leather & boots
			bm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			bm.cull_mode = BaseMaterial3D.CULL_BACK
			bm.metallic = 0.06
			bm.roughness = 0.72
			bm.rim_enabled = true
			bm.rim = 0.28
			bm.rim_tint = 0.32

		mi.set_surface_override_material(i, bm)

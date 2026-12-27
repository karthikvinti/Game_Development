class_name ToonStyle
extends RefCounted

static var _toon_shader: Shader = null
static var _outline_shader: Shader = null

const NO_OUTLINE_TOKENS := ["_Lens", "_Iris", "_EyeW", "_BrowScar", "_Rim_", "_Bridge", "_Temple_"]
const THIN_OUTLINE_TOKENS := ["_Nose", "_Lips", "_Brow_", "_Ear_", "_Button", "_Snap", "_Key", "_BadgeStar", "_TieKnot"]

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
	var mesh: Mesh = mi.mesh
	if mesh == null:
		return
	var sc: int = mesh.get_surface_count()
	for i in range(sc):
		var orig: Material = mi.get_active_material(i)
		if orig is BaseMaterial3D and (orig as BaseMaterial3D).albedo_texture != null:
			# Preserve real MPFB2 UV textures (skin, eyes, hair, outfits) cleanly!
			var bm: BaseMaterial3D = (orig as BaseMaterial3D).duplicate() as BaseMaterial3D
			var mat_name: String = (nm + " " + bm.resource_name).to_lower()
			var is_hair_or_brow: bool = (
				mat_name.find("hair") != -1
				or mat_name.find("brow") != -1
				or mat_name.find("braid") != -1
				or mat_name.find("bob") != -1
				or mat_name.find("short") != -1
				or mat_name.find("eyelash") != -1
			)
			var is_eye: bool = mat_name.find("eye") != -1 and not is_hair_or_brow
			var is_skin: bool = mat_name.find("body") != -1 or mat_name.find("lips") != -1 or mat_name.find("ear") != -1

			if is_hair_or_brow:
				bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				bm.alpha_scissor_threshold = 0.42
				bm.cull_mode = BaseMaterial3D.CULL_DISABLED
				bm.roughness = 0.72
				bm.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
			else:
				bm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				bm.cull_mode = BaseMaterial3D.CULL_BACK
				if is_eye:
					bm.roughness = 0.16
				elif is_skin:
					bm.roughness = 0.64
					bm.metallic = 0.0
				else:
					bm.roughness = 0.78
					bm.metallic = 0.0

			bm.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
			bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			mi.set_surface_override_material(i, bm)
			continue

		var col := Color(0.8, 0.8, 0.8, 1.0)
		var is_transparent := false
		if orig is BaseMaterial3D:
			var bm2 := orig as BaseMaterial3D
			col = bm2.albedo_color
			if bm2.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or col.a < 0.92:
				is_transparent = true
		if is_transparent or nm.find("_Lens") != -1:
			continue

		var toon_mat := ShaderMaterial.new()
		toon_mat.shader = _toon_shader
		toon_mat.set_shader_parameter("albedo_color", col)

		# Give eyes/brows extra crisp bright clarity; give bodies bold comic outlines!
		if nm.find("_EyeW") != -1:
			toon_mat.set_shader_parameter("brightness_boost", 1.18)
			toon_mat.set_shader_parameter("ambient_lift", 0.32)
		elif nm.find("_Iris") != -1:
			toon_mat.set_shader_parameter("brightness_boost", 1.0)
			toon_mat.set_shader_parameter("ambient_lift", 0.1)

		if not _matches(nm, NO_OUTLINE_TOKENS):
			var out_mat := ShaderMaterial.new()
			out_mat.shader = _outline_shader
			var w: float = 0.0085
			if _matches(nm, THIN_OUTLINE_TOKENS):
				w = 0.0032
			out_mat.set_shader_parameter("outline_width", w)
			out_mat.set_shader_parameter("outline_color", Color(0.11, 0.075, 0.06, 1.0))
			toon_mat.next_pass = out_mat

		mi.set_surface_override_material(i, toon_mat)

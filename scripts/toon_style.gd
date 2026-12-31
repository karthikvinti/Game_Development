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
	var mesh: Mesh = mi.mesh
	if mesh == null:
		return
	var sc: int = mesh.get_surface_count()
	for i in range(sc):
		var orig: Material = mi.get_active_material(i)
		if orig is BaseMaterial3D:
			var bm: BaseMaterial3D = orig as BaseMaterial3D
			var mat_name: String = (nm + " " + bm.resource_name).to_lower()
			var has_tex: bool = bm.albedo_texture != null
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

			# Keep hair alpha cutouts & glossy eyes sharp; apply stepped cel-shading + comic ink outline everywhere else!
			if is_hair_or_brow and has_tex:
				var hbm: BaseMaterial3D = bm.duplicate() as BaseMaterial3D
				hbm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				hbm.alpha_scissor_threshold = 0.42
				hbm.cull_mode = BaseMaterial3D.CULL_DISABLED
				hbm.roughness = 0.72
				hbm.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				mi.set_surface_override_material(i, hbm)
				continue

			if is_eye:
				var ebm: BaseMaterial3D = bm.duplicate() as BaseMaterial3D
				ebm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				ebm.cull_mode = BaseMaterial3D.CULL_BACK
				ebm.roughness = 0.14
				ebm.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
				mi.set_surface_override_material(i, ebm)
				continue

			if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or bm.albedo_color.a < 0.92 or nm.find("_Lens") != -1:
				continue

			var toon_mat := ShaderMaterial.new()
			toon_mat.shader = _toon_shader
			toon_mat.set_shader_parameter("albedo_color", bm.albedo_color)
			if has_tex:
				toon_mat.set_shader_parameter("use_albedo_tex", true)
				toon_mat.set_shader_parameter("albedo_tex", bm.albedo_texture)
			else:
				toon_mat.set_shader_parameter("use_albedo_tex", false)
			toon_mat.set_shader_parameter("alpha_scissor", 0.0)
			toon_mat.set_shader_parameter("brightness_boost", 1.12)
			toon_mat.set_shader_parameter("saturation_boost", 1.24)
			toon_mat.set_shader_parameter("rim_amount", 0.25)
			toon_mat.set_shader_parameter("ambient_lift", 0.18)

			if not _matches(nm + "_" + bm.resource_name, NO_OUTLINE_TOKENS):
				var out_mat := ShaderMaterial.new()
				out_mat.shader = _outline_shader
				var is_thin: bool = _matches(nm + "_" + bm.resource_name, THIN_OUTLINE_TOKENS)
				var is_body: bool = mat_name.find("skin") != -1 or mat_name.find("body") != -1 or mat_name.find("base") != -1
				out_mat.set_shader_parameter("outline_width", 0.0026 if is_thin else (0.0040 if is_body else 0.0052))
				out_mat.set_shader_parameter("outline_color", Color(0.09, 0.06, 0.055, 1.0))
				toon_mat.next_pass = out_mat

			mi.set_surface_override_material(i, toon_mat)

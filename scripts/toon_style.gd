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

static func _stylize_mesh(mi: MeshInstance3D, nm: String) -> void:
	var mesh: Mesh = mi.mesh
	if mesh == null:
		return
	var sc: int = mesh.get_surface_count()
	for i in range(sc):
		var orig: Material = mi.get_active_material(i)
		var col := Color(0.8, 0.8, 0.8, 1.0)
		var is_transparent := false
		if orig is BaseMaterial3D:
			var bm := orig as BaseMaterial3D
			col = bm.albedo_color
			if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or col.a < 0.92:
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

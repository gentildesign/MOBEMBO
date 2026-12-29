@tool
class_name Paint
extends RefCounted
## Materials shared by boats and props. Meshes only carry names; the look is decided here.

const TEX := "res://assets/tex/"
static var _made := {}
static var _meshes := {}

static func _pbr(tex: String, scale: float, tint := Color.WHITE, rough := 1.0, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = tint
	if tex != "":
		m.albedo_texture = load(TEX + tex + "_col.jpg")
		m.normal_enabled = true
		m.normal_texture = load(TEX + tex + "_nor.jpg")
		m.uv1_scale = Vector3.ONE * scale
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func get_material(n: String) -> Material:
	if _made.has(n):
		return _made[n]
	var m: StandardMaterial3D
	match n:
		"log": m = _pbr("weathered_brown_planks", 0.35, Color(0.62, 0.50, 0.42), 0.85)
		"log_in": m = _pbr("weathered_brown_planks", 0.45, Color(0.80, 0.68, 0.56), 0.9)
		"plank": m = _pbr("brown_planks_03", 0.5, Color(0.86, 0.76, 0.66), 0.85)
		"plank_in": m = _pbr("weathered_brown_planks", 0.6, Color(0.92, 0.82, 0.70), 0.92)
		"paint": m = _pbr("blue_painted_planks", 0.5, Color.WHITE, 0.6)
		"steel": m = _pbr("rusty_painted_metal", 0.25, Color(0.80, 0.82, 0.86), 0.7, 0.2)
		"deck": m = _pbr("concrete_floor_worn_001", 0.35, Color(0.66, 0.60, 0.53), 0.9)
		"corr": m = _pbr("corrugated_iron", 0.5, Color(0.55, 0.22, 0.14), 0.6, 0.2)
		"tin": m = _pbr("rusty_corrugated_iron", 0.45, Color(1.1, 1.05, 1.0), 0.75, 0.15)
		"gel": m = _pbr("", 1.0, Color(0.90, 0.90, 0.87), 0.22)
		"white": m = _pbr("painted_plaster_wall", 0.3, Color(0.98, 0.97, 0.93), 0.55)
		"tarp": 
			m = _pbr("", 1.0, Color(1.35, 1.35, 1.35), 0.8)
			m.normal_enabled = true
			m.normal_texture = load(TEX + "fabric_pattern_07_nor.jpg")
			m.uv1_scale = Vector3.ONE * 1.6
		"seat", "plastic": m = _pbr("", 1.0, Color.WHITE, 0.45)
		"cloth": m = _pbr("", 1.0, Color.WHITE, 0.95)
		"sack": m = _pbr("", 1.0, Color(0.80, 0.74, 0.62), 0.95)
		"fish": m = _pbr("", 1.0, Color(0.55, 0.56, 0.55), 0.35, 0.3)
		"rubber": m = _pbr("", 1.0, Color(0.035, 0.035, 0.035), 0.9)
		"metal": m = _pbr("", 1.0, Color(0.85, 0.85, 0.85), 0.4, 0.6)
		"paint_dark": m = _pbr("", 1.0, Color.WHITE, 0.3)
		"dark": m = _pbr("", 1.0, Color.WHITE, 1.0)
		"glass":
			m = _pbr("", 1.0, Color(0.10, 0.15, 0.17, 0.42), 0.05)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		"net":
			m = _pbr("", 1.0, Color(0.55, 0.62, 0.50), 0.95)
			m.albedo_texture = _net()
			m.uv1_scale = Vector3.ONE * 2.4
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.35
		_:
			m = _pbr("", 1.0, Color(0.7, 0.7, 0.7), 0.8)
	if n in ["cloth", "tarp", "net"]:
		m.backlight_enabled = true
		m.backlight = Color(0.25, 0.25, 0.25)
	_made[n] = m
	return m

static func _net() -> ImageTexture:
	var im := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	im.fill(Color(1, 1, 1, 0))
	for i in 64:
		for w in 3:
			im.set_pixel((i + w) % 64, i, Color.WHITE)
			im.set_pixel((63 - i + w) % 64, i, Color.WHITE)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

## The coloured strake of a boat, in the owner's colour.
static func strake(c: Color) -> Material:
	var k := "strake" + c.to_html()
	if not _made.has(k):
		var m: StandardMaterial3D = get_material("paint").duplicate()
		# The scanned paint is blue: keep its wear, not its hue
		m.albedo_texture = load(TEX + "worn_plaster_wall_col.jpg")
		m.albedo_color = c * 1.25
		_made[k] = m
	return _made[k]

## A mesh of boats.glb or props.glb, dressed.
static func mesh(file: String, part: String) -> Mesh:
	if not _meshes.has(file):
		var d := {}
		var s: Node = (load("res://assets/models/%s.glb" % file) as PackedScene).instantiate()
		for n: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = n.mesh
			for i in m.get_surface_count():
				var name_ := m.surface_get_material(i).resource_name
				m.surface_set_material(i, get_material(name_))
			d[String(n.name)] = m
		s.free()
		_meshes[file] = d
	return _meshes[file].get(part)

static func node(file: String, part: String) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh(file, part)
	n.name = part
	return n

static func recolour(n: MeshInstance3D, from: String, to: Material) -> void:
	for i in n.mesh.get_surface_count():
		if n.mesh.surface_get_material(i) == get_material(from):
			n.set_surface_override_material(i, to)

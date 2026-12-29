@tool
extends Node3D
## Ground of the zone: flat tiles raised by the shader from one height map, coarser with the distance.

const TILE := 256.0
const STEPS: Array[int] = [64, 32, 16, 8]
const REACH: Array[float] = [420.0, 900.0, 2200.0]

var material: ShaderMaterial
var _meshes: Array[ArrayMesh] = []
var _tiles: Array[MeshInstance3D] = []
var _next := 0

func _ready() -> void:
	material = ShaderMaterial.new()
	material.shader = preload("res://src/world/terrain.gdshader")
	material.set_shader_parameter("cover", load("res://data/cover.png"))
	material.set_shader_parameter("roads", load("res://data/roads.png"))
	for t: Array in [["mud", "brown_mud"], ["sand", "coast_sand_01"], ["grass", "sparse_grass"], ["earth", "red_dirt_mud_01"]]:
		material.set_shader_parameter(t[0] + "_col", load("res://assets/tex/%s_col.jpg" % t[1]))
		material.set_shader_parameter(t[0] + "_nor", load("res://assets/tex/%s_nor.jpg" % t[1]))
	material.set_shader_parameter("road_col", load("res://assets/tex/asphalt_02_col.jpg"))
	for n in STEPS:
		_meshes.append(grid(TILE, TILE, n, n, 6.0))
	for j in int(River.SIZE.y / TILE):
		for i in int(River.SIZE.x / TILE):
			var c := Vector2((i + 0.5) * TILE, (j + 0.5) * TILE) - River.SIZE * 0.5
			var top := -INF
			var low := INF
			for b in range(-32, 33, 2):
				for a in range(-32, 33, 2):
					var h := River.bed(clampf(c.x + a * 4.0, -4093, 4093), clampf(c.y + b * 4.0, -3069, 3069))
					top = maxf(top, h)
					low = minf(low, h)
			# The bed is hidden by the silt-laden water: tiles that never surface are not drawn
			if top < -0.25:
				continue
			var m := MeshInstance3D.new()
			m.mesh = _meshes[3]
			m.material_override = material
			m.position = Vector3(c.x, 0, c.y)
			m.custom_aabb = AABB(Vector3(-TILE / 2, low - 7, -TILE / 2), Vector3(TILE, top - low + 9, TILE))
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(m)
			_tiles.append(m)
	var far := MeshInstance3D.new()
	far.mesh = grid(River.FAR_SIZE.x, River.FAR_SIZE.y, 256, 192, 0.0)
	var fm: ShaderMaterial = material.duplicate()
	fm.set_shader_parameter("horizon", true)
	far.material_override = fm
	far.custom_aabb = AABB(Vector3(-8192, -90, -6144), Vector3(16384, 400, 12288))
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(far)

func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if Engine.is_editor_hint():
		cam = Engine.get_singleton("EditorInterface").get_editor_viewport_3d(0).get_camera_3d()
	if not cam:
		return
	var p := cam.global_position
	for k in mini(40, _tiles.size()):
		_next = (_next + 1) % _tiles.size()
		var t := _tiles[_next]
		var d := maxf(absf(t.position.x - p.x), absf(t.position.z - p.z)) - TILE * 0.5
		var l := 0
		while l < 3 and d > REACH[l]:
			l += 1
		if t.mesh != _meshes[l]:
			t.mesh = _meshes[l]

## A flat lattice; its border is doubled by a skirt that hides the cracks between two levels of detail.
static func grid(w: float, h: float, nx: int, nz: int, skirt: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in nz + 1:
		for i in nx + 1:
			v.append(Vector3((float(i) / nx - 0.5) * w, 0, (float(j) / nz - 0.5) * h))
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			idx.append_array([a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1])
	if skirt > 0.0:
		var edge := PackedInt32Array()
		for i in nx: edge.append(i)
		for j in nz: edge.append(j * (nx + 1) + nx)
		for i in nx: edge.append(nz * (nx + 1) + nx - i)
		for j in nz: edge.append((nz - j) * (nx + 1))
		var base := v.size()
		for e in edge:
			v.append(v[e] + Vector3(0, -skirt, 0))
		for i in edge.size():
			var n := (i + 1) % edge.size()
			idx.append_array([edge[i], base + i, edge[n], edge[n], base + i, base + n])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m

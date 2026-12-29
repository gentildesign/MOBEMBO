@tool
extends Node3D
## Trees of the two banks, reeds of the marshes, and the rafts of water hyacinth that come down the river.

const KINDS: Array[String] = ["mango", "oil_palm", "coconut", "acacia"]
const BLOCK := 512.0
## Metres up to which trees keep all their leaves.
@export var fine_reach := 230.0
@export var far_reach := 3800.0
## Number of drifting rafts of hyacinth around the camera.
@export_range(0, 400) var rafts := 150

var leaf := ShaderMaterial.new()
var bark := StandardMaterial3D.new()
var _mesh := {}
var _weed: MultiMeshInstance3D
var _spots := PackedVector4Array()
var _turn := 0

func _ready() -> void:
	leaf.shader = preload("res://src/world/leaves.gdshader")
	leaf.set_shader_parameter("leaves", preload("res://assets/flora/leaves.png"))
	bark.albedo_texture = preload("res://assets/flora/bark.jpg")
	bark.normal_enabled = true
	bark.normal_texture = preload("res://assets/flora/bark_nor.jpg")
	bark.albedo_color = Color(0.95, 0.88, 0.80)
	bark.roughness = 0.95
	var s: Node = (load("res://assets/flora/flora.glb") as PackedScene).instantiate()
	for n: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = n.mesh
		for k in m.get_surface_count():
			m.surface_set_material(k, bark if m.surface_get_material(k).resource_name == "bark" else leaf)
		_mesh[String(n.name)] = m
	s.free()
	_trees()
	_reeds()
	if not Engine.is_editor_hint() and rafts > 0:
		_hyacinth()

func _plant(mesh: Mesh, at: Array[Transform3D], origin: Vector3, from: float, to: float, shadow: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.position = origin
	n.visibility_range_begin = from
	n.visibility_range_end = to
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)

func _trees() -> void:
	var d := FileAccess.get_file_as_bytes("res://data/trees.bin")
	# Small blocks: the switch between near and far trees is made block by block
	var B := 128.0
	var g := {}
	for o in range(0, d.size(), 6):
		var x := d.decode_s16(o) / 4.0
		var z := d.decode_s16(o + 2) / 4.0
		var k := d.decode_u8(o + 4)
		var r := d.decode_u8(o + 5) / 255.0
		var c := Vector3i(floori(x / B), k, floori(z / B))
		var y := River.bed(x, z)
		if y < 0.35:
			continue
		var t := Transform3D(Basis(Vector3.UP, r * TAU * 7.0).scaled(Vector3.ONE * (0.72 + 0.55 * fposmod(r * 13.7, 1.0))), Vector3(x - c.x * B, y - 0.15, z - c.z * B))
		if not g.has(c):
			var e: Array[Transform3D] = []
			g[c] = e
		g[c].append(t)
	for c: Vector3i in g:
		var o := Vector3(c.x * B, 0, c.z * B)
		_plant(_mesh[KINDS[c.y]], g[c], o, 0.0, fine_reach, true)
		_plant(_mesh[KINDS[c.y] + "_far"], g[c], o, fine_reach, far_reach, false)

func _reeds() -> void:
	var d := FileAccess.get_file_as_bytes("res://data/reeds.bin")
	var g := {}
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for o in range(0, d.size(), 4):
		var x := d.decode_s16(o) / 4.0
		var z := d.decode_s16(o + 2) / 4.0
		var c := Vector2i(floori(x / 128.0), floori(z / 128.0))
		if not g.has(c):
			var e: Array[Transform3D] = []
			g[c] = e
		for k in 4:
			var p := Vector2(x + r.randf_range(-2.4, 2.4), z + r.randf_range(-2.4, 2.4))
			var y := River.bed(p.x, p.y)
			if y > -0.7:
				g[c].append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.75, 1.35)), Vector3(p.x - c.x * 128.0, minf(y, 1.6) - 0.1, p.y - c.y * 128.0)))
	for c: Vector2i in g:
		_plant(_mesh["reeds"], g[c], Vector3(c.x * 128.0, 0, c.y * 128.0), 0.0, 700.0, false)

## Rafts of kongo ya sika: each one is a patch of plants that follows the current.
func _hyacinth() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _mesh["hyacinth"]
	mm.instance_count = rafts * 9
	_weed = MultiMeshInstance3D.new()
	_weed.multimesh = mm
	_weed.custom_aabb = AABB(Vector3(-9000, -2, -9000), Vector3(18000, 5, 18000))
	_weed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_weed.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_weed)
	_spots.resize(rafts)
	for i in rafts:
		_spots[i] = Vector4(INF, 0, 0, 0)

func _process(dt: float) -> void:
	if not _weed:
		return
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	var c := Vector2(cam.global_position.x, cam.global_position.z)
	_turn += 1
	var frame := dt
	for i in rafts:
		var s := _spots[i]
		var p := Vector2(s.x, s.y)
		# Rafts far away are moved in turn, one frame in eight
		dt = frame
		if p.distance_squared_to(c) > 70.0 * 70.0 and not is_inf(s.x):
			if (_turn + i) % 8 != 0:
				continue
			dt = frame * 8.0
		var fresh := is_inf(s.x)
		if fresh or p.distance_squared_to(c) > 380.0 * 380.0:
			# A new raft enters at the edge of sight, upstream if it can
			p = c + Vector2.from_angle(randf() * TAU) * (sqrt(randf()) * 360.0 if fresh else 372.0)
			s = Vector4(p.x, p.y, randf() * TAU, randf())
			if River.depth(p.x, p.y) < 0.6:
				_spots[i] = Vector4(p.x, p.y, s.z, -1.0)
				_hide(i)
				continue
		if s.w < 0.0:
			var gone := p + River.current(p.x, p.y) * dt
			_spots[i] = Vector4(gone.x + 2.0 * dt, gone.y, s.z, s.w)
			continue
		var f := River.current(p.x, p.y)
		p += f * dt
		s.z += 0.02 * dt
		s.x = p.x
		s.y = p.y
		_spots[i] = s
		var many := 1 + int(s.w * s.w * 8.99)
		for k in 9:
			if k >= many:
				_weed.multimesh.set_instance_transform(i * 9 + k, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -50, 0)))
				continue
			var q := p + Vector2.from_angle(s.z + k * 2.4) * sqrt(float(k)) * 0.95
			_weed.multimesh.set_instance_transform(i * 9 + k, Transform3D(Basis(Vector3.UP, s.z + k).scaled(Vector3.ONE * (1.0 + 0.4 * sin(k * 5.0 + i))), Vector3(q.x, River.wave(q.x, q.y) - 0.03, q.y)))

func _hide(i: int) -> void:
	for k in 9:
		_weed.multimesh.set_instance_transform(i * 9 + k, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -50, 0)))

## How much weed a hull is ploughing through, 0 to 1.
func weed_at(p: Vector2, reach: float) -> float:
	var m := 0.0
	for s in _spots:
		if s.w > 0.0 and absf(s.x - p.x) < reach and absf(s.y - p.y) < reach:
			m = maxf(m, s.w)
	return m

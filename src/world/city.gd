@tool
extends Node3D
## Raises the real footprints of Kinshasa and Brazzaville (OpenStreetMap), block by block, nearest first, on worker threads.

signal progressed(done: float)

const BLOCK := 512.0
## Builds the city in the editor too. Turn off if the editor feels slow.
@export var show_in_editor := true
## Blocks farther than this from the start point are not built.
@export var reach := 6500.0
@export var centre := Vector2(1200, 300)

var material := ShaderMaterial.new()
var _blocks: Array[Dictionary] = []
var _data: PackedByteArray
var _task := -1
var _done := 0
var _made: Array[MeshInstance3D] = []
var _lock := Mutex.new()

func _ready() -> void:
	if Engine.is_editor_hint() and not show_in_editor:
		return
	material.shader = preload("res://src/world/facade.gdshader")
	for t: Array in [["plaster_col", "worn_plaster_wall_col"], ["plaster_nor", "worn_plaster_wall_nor"], ["concrete_col", "concrete_wall_006_col"], ["tin_col", "corrugated_iron_col"], ["tin_nor", "corrugated_iron_nor"], ["rust_col", "rusty_corrugated_iron_col"]]:
		material.set_shader_parameter(t[0], load("res://assets/tex/%s.jpg" % t[1]))
	_data = FileAccess.get_file_as_bytes("res://data/buildings.bin")
	var o := 8
	for i in _data.decode_u32(4):
		var b := {"x": _data.decode_s16(o), "z": _data.decode_s16(o + 2), "n": _data.decode_u32(o + 4), "at": o + 12}
		o += 12 + _data.decode_u32(o + 8)
		if Vector2(b.x + 0.5, b.z + 0.5).distance_to(centre / BLOCK) * BLOCK < reach:
			_blocks.append(b)
	_blocks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Vector2(a.x, a.z).distance_squared_to(centre / BLOCK) < Vector2(b.x, b.z).distance_squared_to(centre / BLOCK))
	_task = WorkerThreadPool.add_group_task(_raise, _blocks.size(), -1, false, "city")

func _process(_dt: float) -> void:
	if _task < 0:
		return
	_lock.lock()
	var m := _made
	_made = []
	_lock.unlock()
	for n in m:
		add_child(n)
		_done += 1
	if not m.is_empty():
		progressed.emit(float(_done) / _blocks.size())
	if _done == _blocks.size():
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
	for n in _made:
		n.free()
	_made.clear()

func finished() -> bool:
	return _task < 0

class Shell:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()
	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, no: Vector3, t: Rect2, size: Vector2, col: Color) -> void:
		var k := v.size()
		v.append_array([a, b, d, e])
		n.append_array([no, no, no, no])
		u.append_array([Vector2(t.position.x, t.position.y), Vector2(t.end.x, t.position.y), Vector2(t.end.x, t.end.y), Vector2(t.position.x, t.end.y)])
		u2.append_array([size, size, size, size])
		c.append_array([col, col, col, col])
		# The front of a triangle is clockwise: turn it towards its normal
		if (d - a).cross(b - a).dot(no) >= 0.0:
			i.append_array([k, k + 1, k + 2, k, k + 2, k + 3])
		else:
			i.append_array([k, k + 2, k + 1, k, k + 3, k + 2])
	func tri(a: Vector3, b: Vector3, d: Vector3, no: Vector3, ta: Vector2, tb: Vector2, td: Vector2, size: Vector2, col: Color) -> void:
		var k := v.size()
		v.append_array([a, b, d])
		n.append_array([no, no, no])
		u.append_array([ta, tb, td])
		u2.append_array([size, size, size])
		c.append_array([col, col, col])
		i.append_array([k, k + 2, k + 1])

func _raise(index: int) -> void:
	var b := _blocks[index]
	var s := Shell.new()
	var o: int = b.at
	var ox: float = b.x * BLOCK
	var oz: float = b.z * BLOCK
	var detailed := absf(ox + 256) < River.SIZE.x * 0.5 and absf(oz + 256) < River.SIZE.y * 0.5
	for k: int in b.n:
		var kind := _data.decode_u8(o)
		var floors := _data.decode_u8(o + 1)
		var count := _data.decode_u8(o + 2)
		var seed_ := _data.decode_u8(o + 3)
		o += 4
		var p := PackedVector2Array()
		for q in count:
			p.append(Vector2(_data.decode_s16(o) / 16.0, _data.decode_s16(o + 2) / 16.0))
			o += 4
		_building(s, p, kind, floors, seed_, ox, oz, detailed)
	var m := MeshInstance3D.new()
	if not s.v.is_empty():
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = s.v
		a[Mesh.ARRAY_NORMAL] = s.n
		a[Mesh.ARRAY_TEX_UV] = s.u
		a[Mesh.ARRAY_TEX_UV2] = s.u2
		a[Mesh.ARRAY_COLOR] = s.c
		a[Mesh.ARRAY_INDEX] = s.i
		var t := PackedFloat32Array()
		t.resize(s.v.size() * 4)
		for q in s.v.size():
			var no := s.n[q]
			var tg := Vector3(1, 0, 0) if absf(no.y) > 0.7 else Vector3(no.z, 0, -no.x).normalized()
			t[q * 4] = tg.x
			t[q * 4 + 1] = tg.y
			t[q * 4 + 2] = tg.z
			t[q * 4 + 3] = 1.0
		a[Mesh.ARRAY_TANGENT] = t
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(0, material)
		m.mesh = mesh
	m.position = Vector3(ox, 0, oz)
	_lock.lock()
	_made.append(m)
	_lock.unlock()

func _building(s: Shell, p: PackedVector2Array, kind: int, floors: int, seed_: int, ox: float, oz: float, detailed: bool) -> void:
	if Geometry2D.is_polygon_clockwise(p):
		p.reverse()
	# Counter-clockwise in (x, z) seen from above with z down: the outside is on the right
	var low := INF
	var high := -INF
	for q in p:
		var g := River.bed(ox + q.x, oz + q.y)
		low = minf(low, g)
		high = maxf(high, g)
	if low < 0.15:
		low = -1.5
		high = maxf(high, 1.1)
	var foot := low - 0.4
	var base := high + 0.15
	var h := floors * 3.2 if kind != 3 else 5.5 + (seed_ % 5) * 0.7
	if kind == 4:
		h = 106.0
	var top := base + h
	var col := Color(kind / 8.0, seed_ / 255.0, minf(floors / 64.0, 1.0), 1.0)
	var n := p.size()
	var area := 0.0
	for i in n:
		area += p[i].cross(p[(i + 1) % n])
	var turn := -1.0 if area > 0.0 else 1.0
	if kind == 4:
		_nabemba(s, p, base, h, col)
		return
	for i in n:
		var a := p[i]
		var b := p[(i + 1) % n]
		var l := a.distance_to(b)
		if l < 0.05:
			continue
		var no := Vector3((b.y - a.y) / l, 0, -(b.x - a.x) / l) * -turn
		var A := a
		var B := b
		if turn > 0.0:
			A = b
			B = a
		s.quad(Vector3(A.x, foot, A.y), Vector3(B.x, foot, B.y), Vector3(B.x, top, B.y), Vector3(A.x, top, A.y), no, Rect2(0, foot - base, l, top - foot), Vector2(l, h), col)
		if detailed and kind == 1 or kind == 2:
			# Parapet: the back of the wall that stands above the roof
			s.quad(Vector3(B.x, top - 0.9, B.y), Vector3(A.x, top - 0.9, A.y), Vector3(A.x, top, A.y), Vector3(B.x, top, B.y), -no, Rect2(0, 0, l, 0.9), Vector2(1, 1), Color(col.r, col.g, col.b, 0.5))
	var rc := Color(col.r, col.g, col.b, 0.0)
	var one := Vector2.ONE
	if (kind == 0 or kind == 3) and n == 4 and floors < 4:
		# Tin roof with two slopes and eaves
		var q := p.duplicate()
		if q[0].distance_to(q[1]) < q[1].distance_to(q[2]):
			q = PackedVector2Array([q[1], q[2], q[3], q[0]])
		var c := (q[0] + q[1] + q[2] + q[3]) * 0.25
		var e := PackedVector2Array()
		var wide := q[1].distance_to(q[2])
		for k in 4:
			e.append(q[k] + (q[k] - c).normalized() * 0.55)
		var r0 := (e[3] + e[0]) * 0.5
		var r1 := (e[1] + e[2]) * 0.5
		var ry := top + clampf(wide * (0.16 if kind == 0 else 0.10), 0.5, 3.5)
		var ty := top - 0.08
		for side: Array in [[e[0], e[1], r1, r0], [e[2], e[3], r0, r1]]:
			var A3 := Vector3(side[0].x, ty, side[0].y)
			var B3 := Vector3(side[1].x, ty, side[1].y)
			var C3 := Vector3(side[2].x, ry, side[2].y)
			var D3 := Vector3(side[3].x, ry, side[3].y)
			var no := (B3 - A3).cross(D3 - A3).normalized()
			var L := A3.distance_to(B3)
			var W := A3.distance_to(D3)
			if no.y < 0.0:
				no = -no
				s.quad(B3, A3, D3, C3, no, Rect2(0, 0, L, W), one, rc)
			else:
				s.quad(A3, B3, C3, D3, no, Rect2(0, 0, L, W), one, rc)
			# Underside of the eaves
			s.quad(A3 + Vector3(0, -0.04, 0), D3 + Vector3(0, -0.04, 0), C3 + Vector3(0, -0.04, 0), B3 + Vector3(0, -0.04, 0), -no, Rect2(0, 0, W, L), one, Color(col.r, col.g, col.b, 0.5)) if no.y > 0.0 else null
		for g: Array in [[q[3], q[0], r0], [q[1], q[2], r1]]:
			var m2: Vector2 = (g[0] + g[1]) * 0.5
			var d2: Vector2 = (m2 - c).normalized()
			var A4 := Vector3(g[0].x, top, g[0].y)
			var B4 := Vector3(g[1].x, top, g[1].y)
			var C4 := Vector3(m2.x, ry - 0.05, m2.y)
			var W2 := A4.distance_to(B4)
			var no2 := Vector3(d2.x, 0, d2.y)
			var kc := Color(col.r, col.g, col.b, 0.5)
			if (B4 - A4).cross(C4 - A4).dot(no2) > 0.0:
				s.tri(A4, B4, C4, no2, Vector2.ZERO, Vector2(W2, 0), Vector2(W2 / 2, 1), one, kc)
			else:
				s.tri(B4, A4, C4, no2, Vector2.ZERO, Vector2(W2, 0), Vector2(W2 / 2, 1), one, kc)
		return
	var tris := Geometry2D.triangulate_polygon(p)
	var ry2 := top - (0.9 if kind == 1 or kind == 2 else 0.0)
	var f := s.v.size()
	for q in p:
		s.v.append(Vector3(q.x, ry2, q.y))
		s.n.append(Vector3.UP)
		s.u.append(q)
		s.u2.append(one)
		s.c.append(rc)
	for t in range(0, tris.size(), 3):
		var a2 := p[tris[t]]
		var b2 := p[tris[t + 1]]
		var c2 := p[tris[t + 2]]
		if (b2 - a2).cross(c2 - a2) > 0.0:
			s.i.append_array([f + tris[t], f + tris[t + 1], f + tris[t + 2]])
		else:
			s.i.append_array([f + tris[t], f + tris[t + 2], f + tris[t + 1]])
	if detailed and floors >= 3 and tris.size() >= 3:
		# Stair head and water tank on the roof
		var c3 := (p[tris[0]] + p[tris[1]] + p[tris[2]]) / 3.0
		_box(s, Vector3(c3.x, ry2 + 1.3, c3.y), Vector3(3.2, 2.6, 2.6) if kind == 1 else Vector3(7, 4.4, 5), Color(0.125, col.g, 0, 0.5))
		if seed_ % 2 == 0:
			_box(s, Vector3(c3.x + 2.9, ry2 + 0.9, c3.y + 0.6), Vector3(1.5, 1.8, 1.5), Color(0.125, 0.02, 0, 0.5))

func _box(s: Shell, c: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	for k in 4:
		var d := Vector3(1, 0, 0).rotated(Vector3.UP, k * PI / 2).round()
		var r := Vector3(-d.z, 0, d.x)
		var a := c + d * h - r * h - Vector3(0, h.y, 0)
		var b := c + d * h + r * h - Vector3(0, h.y, 0)
		var up := Vector3(0, size.y, 0)
		s.quad(b, a, a + up, b + up, d, Rect2(0, 0, a.distance_to(b), size.y), Vector2(1, size.y), col)
	var t := c + Vector3(0, h.y, 0)
	s.quad(t + Vector3(-h.x, 0, h.z), t + Vector3(h.x, 0, h.z), t + Vector3(h.x, 0, -h.z), t + Vector3(-h.x, 0, -h.z), Vector3.UP, Rect2(0, 0, size.x, size.z), Vector2.ONE, Color(col.r, col.g, col.b, 0.0))

## The Elf tower of Brazzaville: round, pinched at mid-height, flaring at the crown.
func _nabemba(s: Shell, p: PackedVector2Array, base: float, h: float, col: Color) -> void:
	var c := Vector2.ZERO
	for q in p:
		c += q / p.size()
	var prof: Array[Vector2] = [Vector2(17.5, -2), Vector2(16.0, 6), Vector2(13.2, 22), Vector2(11.6, 42), Vector2(11.2, 60), Vector2(12.0, 78), Vector2(13.6, 92), Vector2(14.6, 100), Vector2(11.5, 103), Vector2(4.0, h)]
	var around := 36
	for j in prof.size() - 1:
		for i in around:
			var a := TAU * i / around
			var b := TAU * (i + 1) / around
			var A := prof[j]
			var B := prof[j + 1]
			var no := Vector3(cos((a + b) / 2), (A.x - B.x) / (B.y - A.y), sin((a + b) / 2)).normalized()
			s.quad(Vector3(c.x + cos(b) * A.x, base + A.y, c.y + sin(b) * A.x), Vector3(c.x + cos(a) * A.x, base + A.y, c.y + sin(a) * A.x), Vector3(c.x + cos(a) * B.x, base + B.y, c.y + sin(a) * B.x), Vector3(c.x + cos(b) * B.x, base + B.y, c.y + sin(b) * B.x), no, Rect2(0, A.y, 2.2, B.y - A.y), Vector2(2.2, h), col)

@tool
extends Node
## The river itself: ground and bed heights, current, waves. Everything that floats or draws water asks here.
## World frame: metres, x = east, z = south, y = 0 at the mean surface.

const SIZE := Vector2(8192, 6144)
const CELL := 4.0
const FAR_SIZE := Vector2(16384, 12288)
const FAR_CELL := 32.0
const LON0 := 15.305
const LAT0 := -4.290

## Wind waves: direction offset (degrees), length (m), relative height, phase. The water shader holds the same table.
const WAVES: Array[Vector4] = [
	Vector4(0, 17.0, 0.30, 0.0), Vector4(24, 11.3, 0.24, 1.7), Vector4(-31, 7.1, 0.17, 4.1),
	Vector4(47, 4.6, 0.10, 2.6), Vector4(-58, 3.1, 0.06, 5.2), Vector4(12, 2.2, 0.04, 0.9)]
## The breeze comes up the river, from the west-south-west, against the current.
const WIND_FROM := 248.0

var clock := 0.0
## Height of the waves, 0 = oil, 1 = storm.
var chop := 0.3
var ground := PackedFloat32Array()
var ground_far := PackedFloat32Array()
var flow := PackedFloat32Array()
var height_image: Image

var _w := int(SIZE.x / CELL)
var _h := int(SIZE.y / CELL)
var _fw := int(FAR_SIZE.x / FAR_CELL)
var _fh := int(FAR_SIZE.y / FAR_CELL)
var _k := PackedVector2Array()
var _om := PackedFloat32Array()
var _am := PackedFloat32Array()
var _ph := PackedFloat32Array()
## Rings left on the water by passing hulls: x, z, birth, strength.
var _rings: Array[Vector4] = []

func _enter_tree() -> void:
	height_image = _image("res://data/height.bin", _w, _h, Image.FORMAT_RH)
	var far := _image("res://data/height_far.bin", _fw, _fh, Image.FORMAT_RH)
	var fl := _image("res://data/flow.bin", _fw, _fh, Image.FORMAT_RGH)
	_share("height_map", height_image)
	_share("height_far", far)
	_share("flow_map", fl)
	ground = _floats(height_image, Image.FORMAT_RF)
	ground_far = _floats(far, Image.FORMAT_RF)
	flow = _floats(fl, Image.FORMAT_RGF)
	for w in WAVES:
		var a := deg_to_rad(WIND_FROM + 180.0 + w.x)
		var k := TAU / w.y
		_k.append(Vector2(sin(a), -cos(a)) * k)
		_om.append(sqrt(9.81 * k))
		_am.append(w.z)
		_ph.append(w.w)

func _process(dt: float) -> void:
	clock += dt
	RenderingServer.global_shader_parameter_set("river_clock", clock)
	RenderingServer.global_shader_parameter_set("river_chop", chop)
	while not _rings.is_empty() and clock - _rings[0].z > 9.0:
		_rings.pop_front()

func _image(path: String, w: int, h: int, format: Image.Format) -> Image:
	return Image.create_from_data(w, h, false, format, FileAccess.get_file_as_bytes(path))

var _kept: Array[Texture2D] = []
func _share(param: String, image: Image) -> void:
	var t := ImageTexture.create_from_image(image)
	_kept.append(t)
	RenderingServer.global_shader_parameter_set(param, t)

func _floats(image: Image, format: Image.Format) -> PackedFloat32Array:
	var c: Image = image.duplicate()
	c.convert(format)
	return c.get_data().to_float32_array()

## Height of the ground or of the bed. Negative under the river.
func bed(x: float, z: float) -> float:
	var u := (x + SIZE.x * 0.5) / CELL - 0.5
	var v := (z + SIZE.y * 0.5) / CELL - 0.5
	if u < 0.0 or v < 0.0 or u >= _w - 1 or v >= _h - 1:
		return _sample(ground_far, _fw, _fh, x, z)
	var i := int(u)
	var j := int(v)
	var p := j * _w + i
	var fx := u - i
	return lerpf(lerpf(ground[p], ground[p + 1], fx), lerpf(ground[p + _w], ground[p + _w + 1], fx), v - j)

func _sample(a: PackedFloat32Array, w: int, h: int, x: float, z: float) -> float:
	var u := clampf((x + FAR_SIZE.x * 0.5) / FAR_CELL - 0.5, 0, w - 1.001)
	var v := clampf((z + FAR_SIZE.y * 0.5) / FAR_CELL - 0.5, 0, h - 1.001)
	var i := int(u)
	var j := int(v)
	var p := j * w + i
	return lerpf(lerpf(a[p], a[p + 1], u - i), lerpf(a[p + w], a[p + w + 1], u - i), v - j)

func depth(x: float, z: float) -> float:
	return -bed(x, z)

## Speed of the water in m/s, as (east, south).
func current(x: float, z: float) -> Vector2:
	var u := clampf((x + FAR_SIZE.x * 0.5) / FAR_CELL - 0.5, 0, _fw - 1.001)
	var v := clampf((z + FAR_SIZE.y * 0.5) / FAR_CELL - 0.5, 0, _fh - 1.001)
	var i := int(u)
	var j := int(v)
	var p := (j * _fw + i) * 2
	var q := p + _fw * 2
	var fx := u - i
	var fz := v - j
	return Vector2(lerpf(lerpf(flow[p], flow[p + 2], fx), lerpf(flow[q], flow[q + 2], fx), fz),
		lerpf(lerpf(flow[p + 1], flow[p + 3], fx), lerpf(flow[q + 1], flow[q + 3], fx), fz))

## Height of the waves at a place. Shallow water stays calm.
func wave(x: float, z: float, deep := 3.0) -> float:
	var s := 0.0
	for i in 6:
		var k := _k[i]
		s += _am[i] * sin(k.x * x + k.y * z - _om[i] * clock + _ph[i])
	return s * chop * 0.5 * clampf(deep / 2.5, 0.12, 1.0)

func leave_ring(x: float, z: float, strength: float) -> void:
	_rings.append(Vector4(x, z, clock, strength))
	if _rings.size() > 160:
		_rings.pop_front()

## Rings close enough to matter around a place, to be handed back to wash().
func rings_near(x: float, z: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for r in _rings:
		if absf(r.x - x) < 34.0 and absf(r.y - z) < 34.0:
			out.append(r)
	return out

## Swell left by other boats.
func wash(rings: Array[Vector4], x: float, z: float) -> float:
	var s := 0.0
	for r in rings:
		var age := clock - r.z
		var d := sqrt((r.x - x) * (r.x - x) + (r.y - z) * (r.y - z)) - age * 2.6
		if absf(d) < 5.0:
			s += r.w * exp(-age * 0.32 - d * d * 0.16) * cos(d * 1.3)
	return clampf(s, -0.5, 0.5)

static func from_lonlat(lon: float, lat: float) -> Vector2:
	return Vector2((lon - LON0) * 111320.0 * cos(deg_to_rad(LAT0)), -(lat - LAT0) * 110574.0)

## The nearest shoreline from a point, with the direction that leads to open water.
func shore(from: Vector2) -> Dictionary:
	var best := Vector2.INF
	for r in range(0, 400, 3):
		for a in 32:
			var p := from + Vector2.from_angle(a * TAU / 32.0) * r
			var q := p + Vector2.from_angle(a * TAU / 32.0) * 3.0
			if (bed(p.x, p.y) > 0.0) != (bed(q.x, q.y) > 0.0):
				best = (p + q) * 0.5
				break
		if best != Vector2.INF:
			break
	if best == Vector2.INF:
		best = from
	var out := Vector2.ZERO
	for a in 48:
		var d := Vector2.from_angle(a * TAU / 48.0)
		for r: float in [8.0, 16.0, 28.0, 44.0]:
			out += d * clampf(depth(best.x + d.x * r, best.y + d.y * r), -2.0, 4.0)
	return {"at": best, "out": out.normalized()}

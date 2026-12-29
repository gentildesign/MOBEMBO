extends RefCounted
## Runs wake.glsl: a square of water that follows the camera, where hulls raise waves and foam.

const SIDE := 1024
const CELL := 0.25
const MOST := 16

var texture := Texture2DRD.new()
var centre := Vector2.ZERO
var ready := false

var _rd: RenderingDevice
var _shader: RID
var _pipe: RID
var _tex: Array[RID] = []
var _sets: Array[RID] = []
var _hulls: RID
var _turn := 0
var _snap := Vector2i.ZERO

func _init() -> void:
	RenderingServer.call_on_render_thread(_start)

func _start() -> void:
	_rd = RenderingServer.get_rendering_device()
	if not _rd:
		return
	var file: RDShaderFile = load("res://src/river/wake.glsl")
	_shader = _rd.shader_create_from_spirv(file.get_spirv())
	_pipe = _rd.compute_pipeline_create(_shader)
	var f := RDTextureFormat.new()
	f.width = SIDE
	f.height = SIDE
	f.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	for i in 2:
		var t := _rd.texture_create(f, RDTextureView.new())
		_rd.texture_clear(t, Color(0, 0, 0, 0), 0, 1, 0, 1)
		_tex.append(t)
	_hulls = _rd.storage_buffer_create(MOST * 48)
	for i in 2:
		var u: Array[RDUniform] = []
		for b in 3:
			var x := RDUniform.new()
			x.binding = b
			x.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER if b == 2 else RenderingDevice.UNIFORM_TYPE_IMAGE
			x.add_id(_hulls if b == 2 else _tex[(i + b) % 2])
			u.append(x)
		_sets.append(_rd.uniform_set_create(u, _shader, 0))
	ready = true

## hulls: twelve floats each (see wake.glsl). drift: current, in metres for this step.
func step(at: Vector2, hulls: PackedFloat32Array, drift: Vector2) -> void:
	if not ready:
		return
	var s := Vector2i((at / CELL / 8.0).round()) * 8
	var shift := s - _snap
	_snap = s
	centre = Vector2(s) * CELL
	var n := mini(hulls.size() / 12, MOST)
	hulls.resize(MOST * 12)
	RenderingServer.call_on_render_thread(_run.bind(shift, n, hulls.to_byte_array(), centre, drift / CELL))

func _run(shift: Vector2i, n: int, data: PackedByteArray, c: Vector2, drift: Vector2) -> void:
	_rd.buffer_update(_hulls, 0, data.size(), data)
	var push := PackedByteArray()
	push.resize(32)
	push.encode_s32(0, shift.x)
	push.encode_s32(4, shift.y)
	push.encode_s32(8, n)
	push.encode_float(12, CELL)
	push.encode_float(16, c.x)
	push.encode_float(20, c.y)
	push.encode_float(24, drift.x)
	push.encode_float(28, drift.y)
	var l := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(l, _pipe)
	_rd.compute_list_bind_uniform_set(l, _sets[_turn], 0)
	_rd.compute_list_set_push_constant(l, push, 32)
	_rd.compute_list_dispatch(l, SIDE / 8, SIDE / 8, 1)
	_rd.compute_list_end()
	_turn = 1 - _turn
	texture.texture_rd_rid = _tex[_turn]

func close() -> void:
	texture.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_free)

func _free() -> void:
	if not ready:
		return
	ready = false
	for r: RID in _sets + _tex + [_hulls, _pipe, _shader] as Array[RID]:
		if r.is_valid() and _rd:
			_rd.free_rid(r)

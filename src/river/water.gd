@tool
extends MeshInstance3D
## Surface of the river: a disc that follows the camera, dense at the centre, and the wakes drawn on it.

## Colour of the silt in the light. The Congo is brown; make it redder in the rainy season.
@export var silt := Color(0.44, 0.36, 0.25):
	set(v):
		silt = v
		_paint()
## Colour of the deep channel.
@export var deep := Color(0.25, 0.215, 0.165):
	set(v):
		deep = v
		_paint()

const WakeField := preload("res://src/river/wake_field.gd")
var _mat := ShaderMaterial.new()
var _wake: WakeField
var _late := 0.0

func _ready() -> void:
	_mat.shader = preload("res://src/river/water.gdshader")
	_mat.set_shader_parameter("ripples", preload("res://assets/water/ripples_nor.png"))
	_mat.set_shader_parameter("foam", preload("res://assets/water/foam.png"))
	mesh = _disc(288, 190)
	material_override = _mat
	custom_aabb = AABB(Vector3(-9000, -3, -9000), Vector3(18000, 6, 18000))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_paint()
	if not Engine.is_editor_hint():
		_wake = WakeField.new()
		_mat.set_shader_parameter("wake", _wake.texture)

func _exit_tree() -> void:
	if _wake:
		_wake.close()
		_wake = null

func _paint() -> void:
	_mat.set_shader_parameter("silt", silt)
	_mat.set_shader_parameter("deep", deep)

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if Engine.is_editor_hint():
		cam = Engine.get_singleton("EditorInterface").get_editor_viewport_3d(0).get_camera_3d()
	if not cam:
		return
	var c := cam.global_position
	global_position = Vector3(c.x, 0, c.z)
	if not _wake or not RenderingServer.render_loop_enabled:
		return
	# Boats near the camera: cut out of the water, and pushing it
	var near: Array[Node] = get_tree().get_nodes_in_group("hulls").filter(func(b: Node3D) -> bool: return b.global_position.distance_squared_to(c) < 26000.0)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(c) < b.global_position.distance_squared_to(c))
	near.resize(mini(near.size(), 16))
	var place := PackedVector4Array()
	var size := PackedVector4Array()
	var data := PackedFloat32Array()
	for b: Node3D in near:
		var t := b.get_global_transform_interpolated()
		var f := Vector2(-t.basis.z.x, -t.basis.z.z).normalized()
		var h: Vector4 = b.hull_shape()
		place.append(Vector4(t.origin.x, t.origin.z, f.x, -f.y))
		size.append(h)
		var v: float = absf(b.speed_through_water())
		var push := clampf(v * 0.0016, 0.0, 0.011) * (0.6 + h.y * 0.5)
		data.append_array([t.origin.x, t.origin.z, f.x, -f.y, h.x, h.y, push, clampf((v - 0.8) * 0.17, 0.0, 1.0) * b.churn(), 0, 0, 0, 0])
	place.resize(16)
	size.resize(16)
	_mat.set_shader_parameter("hulls", place)
	_mat.set_shader_parameter("hull_size", size)
	_mat.set_shader_parameter("hull_count", near.size())
	# The ripples advance at sixty steps a second whatever the frame rate
	_late = minf(_late + dt, 0.05)
	while _late >= 1.0 / 60.0:
		_late -= 1.0 / 60.0
		_wake.step(Vector2(c.x, c.z), data, River.current(c.x, c.z) / 60.0)
	_mat.set_shader_parameter("wake_area", Vector3(_wake.centre.x, _wake.centre.y, WakeField.SIDE * WakeField.CELL))

func _disc(sides: int, rings: int) -> ArrayMesh:
	var v := PackedVector3Array([Vector3.ZERO])
	var idx := PackedInt32Array()
	for j in rings:
		var t := float(j + 1) / rings
		var r := 34.0 * t + 8900.0 * pow(t, 7.5)
		for i in sides:
			var a := TAU * (i + 0.5 * (j % 2)) / sides
			v.append(Vector3(cos(a) * r, 0, sin(a) * r))
	for i in sides:
		idx.append_array([0, 1 + i, 1 + (i + 1) % sides])
		for j in rings - 1:
			var a := 1 + j * sides + i
			var b := 1 + j * sides + (i + 1) % sides
			if j % 2 == 0:
				idx.append_array([a, a + sides, b, b, a + sides, b + sides])
			else:
				idx.append_array([a, a + sides, b + sides, a, b + sides, b])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m

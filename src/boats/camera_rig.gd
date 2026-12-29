class_name CameraRig
extends Node3D
## Follows the player's boat from behind, or looks from the pilot's eyes. Mouse or right stick to look around.

var boat: Boat
var inside := false
var cam := Camera3D.new()
var _look := Vector2(0, 0.17)
var _free := 0.0
var _zoom := 1.0
var _yaw := 0.0
var _shake := 0.0
var _at := Vector3.ZERO

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.far = 11000
	cam.near = 0.12
	cam.fov = 62
	add_child(cam)
	cam.current = true

func follow(b: Boat) -> void:
	boat = b
	_yaw = b.global_rotation.y
	_look = Vector2(0, 0.17)
	_at = b.global_position

func jolt(v: float) -> void:
	_shake = maxf(_shake, clampf(v * 0.07, 0, 0.5))

func _unhandled_input(e: InputEvent) -> void:
	if not boat:
		return
	if e is InputEventMouseMotion and (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)):
		_look.x -= e.relative.x * 0.0042
		_look.y = clampf(_look.y + e.relative.y * 0.0032, -0.35, 1.2)
		_free = 2.5
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: _zoom = maxf(0.45, _zoom * 0.9)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _zoom = minf(3.2, _zoom * 1.1)

func _process(dt: float) -> void:
	if not boat:
		return
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() > 0.2:
		_look.x -= stick.x * dt * 2.4
		_look.y = clampf(_look.y + stick.y * dt * 1.4, -0.35, 1.2)
		_free = 1.5
	_free -= dt
	if _free < 0.0 and boat.speed_kmh() > 3.0:
		_look.x = lerp_angle(_look.x, 0.0, dt * 1.4)
		_look.y = lerpf(_look.y, 0.17, dt * 0.8)
	_shake = maxf(0.0, _shake - dt * 1.4)
	var t := boat.get_global_transform_interpolated()
	var jerk := Vector3(randf() - 0.5, randf() - 0.5, 0) * _shake * 0.5
	if inside:
		global_transform = t
		cam.position = boat.spec.eye + jerk * 0.4
		cam.rotation = Vector3(-_look.y + 0.10, _look.x, 0)
		cam.near = 0.06
		cam.fov = lerpf(cam.fov, 70.0, dt * 3.0)
		if boat.pilot:
			boat.pilot.visible = false
		return
	if boat.pilot:
		boat.pilot.visible = true
	_yaw = lerp_angle(_yaw, t.basis.get_euler().y, 1.0 - exp(-dt * 2.6))
	_at = _at.lerp(t.origin, 1.0 - exp(-dt * 14.0))
	var back := boat.spec.camera_back * _zoom
	var focus := Vector3(_at.x, lerpf(_at.y, 0.0, 0.5) + 1.0 + boat.spec.height * 0.7, _at.z)
	var dir := Basis(Vector3.UP, _yaw + _look.x) * Basis(Vector3.RIGHT, -_look.y) * Vector3(0, 0, 1)
	var p := focus + dir * back
	var floor_ := maxf(River.wave(p.x, p.z), River.bed(p.x, p.z)) + 0.6
	p.y = maxf(p.y, floor_)
	global_transform = Transform3D(Basis(), p)
	cam.position = jerk
	cam.look_at(focus + Basis(Vector3.UP, _yaw) * Vector3(0, 0, -boat.spec.length * 0.2), Vector3.UP)
	cam.near = 0.12
	cam.fov = lerpf(cam.fov, 60.0 + 13.0 * clampf(boat.speed_kmh() / 60.0, 0, 1), dt * 2.0)

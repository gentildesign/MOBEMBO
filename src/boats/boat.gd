class_name Boat
extends RigidBody3D
## A craft on the river: floats on sampled points, drifts with the current, answers to throttle and helm.
## The player, the skippers and the missions all drive the same body.

signal bumped(strength: float)
signal grounded
signal engine_changed(on: bool)
signal stroke(side: int)
signal ran_dry

@export var spec: BoatSpec
@export var strake := Color(0.10, 0.36, 0.62)
@export var painted_name := ""

## Orders, from -1 to 1.
var throttle := 0.0
var helm := 0.0
var is_player := false

var engine_on := false
var power := 0.0
var fuel := 20.0
var heat := 0.0
var health := 1.0
var cargo_kg := 0.0
var passengers: Array[Person] = []
var pilot: Person
## Set while tied to a landing: the place to keep, and the heading.
var moored_to := Vector3.INF
var moored_heading := 0.0
## Weed around the hull, 0 to 1. Written by the world.
var weed := 0.0
var aground := false

var _points := PackedVector3Array()
var _rake := 0.0
var _starting := 0.0
var _beat := 0.0
var _side := 1
var _pulse := 0.0
var _trail := Vector2.INF
var _bump_wait := 0.0
var _mesh: MeshInstance3D
var _paddle: Node3D
var _cargo: Node3D
var _lamp: OmniLight3D
var _water_speed := 0.0
var _tow: Barge
## Far from the camera the hull is laid on the water instead of floated point by point.
var distant := false

## What a tug pushes: part of its body, but a hull of its own for the water.
class Barge extends Node3D:
	var tug: Boat
	func _ready() -> void:
		add_to_group("hulls")
	func hull_shape() -> Vector4:
		return Vector4(tug.spec.pushed_length * 0.5, 5.25, 1.0, 26.0)
	func speed_through_water() -> float:
		return tug._water_speed
	func churn() -> float:
		return 0.5

func _ready() -> void:
	add_to_group("boats")
	add_to_group("hulls")
	collision_layer = 1
	collision_mask = 1 | 2
	mass = spec.mass
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 3
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.05
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, spec.height * 0.32, 0)
	var L := spec.length
	var B := spec.beam
	inertia = Vector3(mass * L * L / 11.0, mass * (L * L + B * B) / 12.0, mass * B * B / 5.0)
	var hull := ConvexPolygonShape3D.new()
	var v := PackedVector3Array()
	for y: float in [0.05, spec.height]:
		for p: Vector2 in [Vector2(0.0, -0.98), Vector2(0.62, -0.72), Vector2(1, -0.30), Vector2(1, 0.45), Vector2(maxf(spec.stern, 0.62 if spec.stern == 0.0 else 0.0), 0.75 if spec.stern == 0.0 else 0.98), Vector2(spec.stern * 0.9, 0.98)]:
			for s: float in [-1.0, 1.0]:
				v.append(Vector3(p.x * s * B * 0.48, y, p.y * L * 0.5))
	hull.points = v
	var c := CollisionShape3D.new()
	c.shape = hull
	add_child(c)
	var m := PhysicsMaterial.new()
	m.friction = 0.25
	m.bounce = 0.12
	physics_material_override = m
	for z: float in [-0.42, -0.21, 0.0, 0.21, 0.42]:
		for x: float in [-0.36, 0.36]:
			_points.append(Vector3(x * B * (0.55 if absf(z) > 0.4 else 1.0), 0, z * L))
	_mesh = Paint.node("boats", spec.mesh)
	add_child(_mesh)
	set_strake(strake)
	fuel = spec.tank * 0.7
	if spec.pushes != "":
		_tow = Barge.new()
		_tow.tug = self
		_tow.position.z = -(spec.length + spec.pushed_length) * 0.5 - 0.35
		_tow.add_child(Paint.node("boats", spec.pushes))
		add_child(_tow)
		var box := CollisionShape3D.new()
		box.shape = BoxShape3D.new()
		box.shape.size = Vector3(10.4, 2.0, spec.pushed_length)
		box.position = _tow.position + Vector3(0, 1.0, 0)
		add_child(box)
	if painted_name != "":
		for s: float in [-1.0, 1.0]:
			var l := Label3D.new()
			l.text = painted_name
			l.font_size = 64
			l.pixel_size = 0.0045 if spec.height > 0.9 else 0.0028
			l.modulate = Color(0.95, 0.93, 0.85)
			l.outline_size = 0
			l.shaded = true
			l.double_sided = false
			l.position = Vector3(s * (B * 0.5 + 0.03), spec.height * 0.80, -L * 0.13)
			l.rotation.y = s * PI / 2
			l.visibility_range_end = 120
			add_child(l)
	if not spec.paddled:
		_lamp = OmniLight3D.new()
		_lamp.light_color = Color(1.0, 0.82, 0.55)
		_lamp.omni_range = 9.0
		_lamp.position = spec.pilot + Vector3(0, 1.9, -0.8)
		_lamp.visible = false
		add_child(_lamp)
	body_entered.connect(_on_touch)
	reset_height()

func reset_height() -> void:
	var t := global_position
	t.y = River.wave(t.x, t.z) - spec.draught
	global_position = t
	reset_physics_interpolation()

func set_strake(c: Color) -> void:
	strake = c
	if _mesh:
		Paint.recolour(_mesh, "paint", Paint.strake(c))

func set_pilot(kind: String) -> void:
	if pilot:
		pilot.queue_free()
	pilot = Person.make(kind, "paddle" if spec.paddled else ("idle" if spec.pilot_stands else "steer"))
	pilot.position = spec.pilot - (Vector3.ZERO if spec.pilot_stands else Vector3(0, 0.45, 0))
	add_child(pilot)
	if spec.paddled:
		_paddle = Paint.node("props", "paddle")
		add_child(_paddle)

# --- Passengers and freight ---

func seats_free() -> int:
	return spec.seats - passengers.size()

func board(kind: String) -> bool:
	if seats_free() <= 0:
		return false
	var p := Person.make(kind, "sit")
	var i := passengers.size()
	p.position = spec.seat_places[i % spec.seat_places.size()] - Vector3(0, 0.45, 0) if not spec.seat_places.is_empty() else Vector3.ZERO
	p.rotation.y = randf_range(-0.35, 0.35)
	add_child(p)
	if _still:
		p.process_mode = Node.PROCESS_MODE_DISABLED
	passengers.append(p)
	_weigh()
	return true

func land_all() -> int:
	var n := passengers.size()
	for p in passengers:
		p.queue_free()
	passengers.clear()
	_weigh()
	return n

func set_cargo(kg: float) -> void:
	cargo_kg = kg
	if _cargo:
		_cargo.queue_free()
		_cargo = null
	if kg > 0.0:
		_cargo = Node3D.new()
		add_child(_cargo)
		var piles := clampi(ceili(kg / 260.0), 1, 6)
		for i in piles:
			var s := Paint.node("props", "sacks")
			var k := clampf(spec.beam / 2.4, 0.42, 1.0)
			s.scale = Vector3.ONE * k
			s.position = spec.cargo_place + Vector3(0, 0, (i - (piles - 1) * 0.5) * 1.35 * k)
			_cargo.add_child(s)
	_weigh()

func _weigh() -> void:
	mass = spec.mass + cargo_kg + passengers.size() * 68.0

var _still := false
## People on a boat too far away stop moving.
func still_life(on: bool) -> void:
	if on == _still:
		return
	_still = on
	var m := Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	for p in passengers:
		p.process_mode = m
	if pilot:
		pilot.process_mode = m

# --- What the water needs to know ---

## Half length, half beam, stern width, fullness: the outline cut out of the river.
func hull_shape() -> Vector4:
	return Vector4(spec.length * 0.5, spec.beam * 0.5, spec.stern, spec.fullness)

func speed_through_water() -> float:
	return _water_speed

func churn() -> float:
	return 0.35 if spec.paddled else 1.0

func forward() -> Vector2:
	var b := global_basis.z
	return Vector2(-b.x, -b.z).normalized()

## Speed over the ground, km/h.
func speed_kmh() -> float:
	return Vector2(linear_velocity.x, linear_velocity.z).length() * 3.6

func heading() -> float:
	var f := forward()
	return fposmod(rad_to_deg(atan2(f.x, -f.y)), 360.0)

# --- Engine ---

func start_engine() -> void:
	if spec.paddled or engine_on or _starting > 0.0 or fuel <= 0.0:
		return
	_starting = 0.9

func stop_engine() -> void:
	_starting = 0.0
	if engine_on:
		engine_on = false
		engine_changed.emit(false)

func toggle_engine() -> void:
	if engine_on:
		stop_engine()
	else:
		start_engine()

func lights(on: bool) -> void:
	if _lamp:
		_lamp.visible = on

func _drive(dt: float) -> void:
	if _starting > 0.0:
		_starting -= dt
		if _starting <= 0.0:
			engine_on = true
			engine_changed.emit(true)
	var want := throttle if engine_on else 0.0
	if want < 0.0:
		want *= 0.45
	# Weed around the propeller, or a hot engine, take the power away
	want *= 1.0 - 0.55 * weed
	if heat > 0.85:
		want *= 0.55
	want *= lerpf(0.45, 1.0, clampf(health * 1.6, 0.0, 1.0))
	power = move_toward(power, want, dt / spec.spool)
	if engine_on:
		var burn := (0.06 + 0.94 * absf(power)) * spec.thirst / 3600.0 * dt
		if is_player:
			# The river is shown at its true size, the day is not: fuel runs six times faster
			fuel = maxf(0.0, fuel - burn * 6.0)
		if fuel <= 0.0:
			stop_engine()
			ran_dry.emit()
	var load_ := absf(power) * absf(power) * (1.0 + weed * 1.6)
	heat = clampf(heat + (load_ * 0.012 - 0.0085 * (1.0 - heat * 0.2)) * dt, 0.0, 1.0)

# --- Physics ---

func _physics_process(dt: float) -> void:
	var t := global_transform
	var at := t.origin
	var cur := River.current(at.x, at.z)
	var flow := Vector3(cur.x, 0, cur.y)
	var rel := linear_velocity - flow
	var fwd := -t.basis.z
	var flat := Vector3(fwd.x, 0, fwd.z).normalized()
	var right := Vector3(-flat.z, 0, flat.x)
	var v := rel.dot(flat)
	var side := rel.dot(right)
	_water_speed = v
	var top := spec.top_speed()
	var lift := clampf(absf(v) / top, 0.0, 1.2)
	_rake = lerpf(helm, _rake, exp(-dt * 5.0))
	if distant:
		_lay(at)
	else:
		_float(t, at, dt, lift)

	# Resistance. The coefficients come from the speed the boat must reach.
	var full := spec.thrust / (top * top)
	var extra := mass / spec.mass
	var drag := full * (0.72 + 0.28 * extra)
	var hold := 1.0 + weed * 2.2 + (3.0 if aground else 0.0)
	var f := -flat * (drag * v * absf(v) + spec.thrust * 0.035 * v / top * 2.0) * hold
	var broad := 1030.0 * 0.55 * spec.length * spec.draught * extra * 0.9
	f -= right * (broad * side * absf(side) + mass * 0.55 * side)
	apply_central_force(f)
	var w := angular_velocity.y
	var arm := spec.length * 0.5
	var turn_hold := broad * arm * arm * arm * 0.22 * w * absf(w) + inertia.y * w * (0.55 + 0.22 * absf(v))
	apply_torque(Vector3.UP * -turn_hold)

	if spec.paddled:
		_paddle_on(dt, flat, right, top, v)
	else:
		_drive(dt)
		var angle := deg_to_rad(spec.helm_angle) * _rake
		var stern := t.basis * Vector3(0, 0, arm * 0.96)
		var push := (flat * cos(angle) - right * sin(angle)) * power * spec.thrust
		apply_central_force(push)
		apply_torque(Vector3.UP * (stern.cross(push).y))
		# The skeg or rudder still bites when the engine idles
		var rudder := -right * sin(angle) * v * absf(v) * full * 0.75
		apply_torque(Vector3.UP * stern.cross(rudder).y)
		# Boats lean into the turn and lift the bow with speed
		apply_torque(-flat * _rake * v * mass * 0.05 * spec.beam * -1.0)
		apply_torque(right * spec.planing * lift * (1.0 - 0.45 * lift) * mass * 9.8 * spec.length * 0.13)
	if moored_to != Vector3.INF:
		var d := moored_to - at
		d.y = 0
		apply_central_force((d.limit_length(3.0) * 1.1 - Vector3(linear_velocity.x, 0, linear_velocity.z) * 1.3) * mass + right * mass * 0.55 * side)
		var a := wrapf(deg_to_rad(moored_heading) - deg_to_rad(heading()), -PI, PI)
		apply_torque(Vector3.UP * (-a * 1.6 - w * 2.0) * inertia.y)
	_leave_wash(at, v)
	_bump_wait -= dt

func _lay(at: Vector3) -> void:
	linear_velocity.y = (River.wave(at.x, at.z) - spec.draught * mass / spec.mass - at.y) * 4.0
	var level := global_basis.y.cross(Vector3.UP) * 3.0
	angular_velocity = Vector3(level.x, angular_velocity.y, level.z)
	apply_central_force(Vector3.UP * mass * 9.8)
	aground = River.bed(at.x, at.z) > at.y + 0.1

func _float(t: Transform3D, at: Vector3, dt: float, lift: float) -> void:
	var n := _points.size()
	var g := 9.81
	var full_mass := spec.mass
	# Each point carries a column of water: at rest the empty hull sinks by its draught
	var k := full_mass * g / (n * spec.draught)
	var c := 1.5 * sqrt(k * mass / n)
	var rings: Array[Vector4] = []
	if is_player:
		rings = River.rings_near(at.x, at.z)
	var deep := River.depth(at.x, at.z)
	aground = false
	for p in _points:
		var o := t.basis * p
		var q := at + o
		var top := River.wave(q.x, q.z, deep)
		if not rings.is_empty():
			top += River.wash(rings, q.x, q.z)
		var sub := top - q.y
		var pv := linear_velocity + angular_velocity.cross(o - t.basis * center_of_mass)
		if sub > 0.0:
			var up := k * minf(sub, spec.height * 1.1) * (1.0 + 0.35 * spec.planing * lift) - c * pv.y
			apply_force(Vector3.UP * maxf(up, 0.0), o)
		var bed := River.bed(q.x, q.z)
		if q.y < bed:
			# The keel touches: silt holds, it does not break
			aground = true
			var up2 := k * 2.2 * (bed - q.y) - c * minf(pv.y, 0.0) * 1.5
			apply_force(Vector3(-pv.x, 0, -pv.z) * mass / n * 1.7 + Vector3.UP * up2, o)
	if aground and _bump_wait <= 0.0 and speed_kmh() > 5.0:
		_bump_wait = 1.5
		grounded.emit()

func _paddle_on(dt: float, flat: Vector3, right: Vector3, top: float, v: float) -> void:
	var want := clampf(absf(throttle) + absf(helm) * 0.7, 0.0, 1.0)
	_beat += dt * (0.55 + 0.45 * want) if want > 0.05 or _beat > 0.0 else 0.0
	if _beat >= 1.05:
		_beat = 0.0
		if absf(helm) > 0.25:
			_side = 1 if helm < 0.0 else -1
		else:
			_side = -_side
	var pull := 0.0
	if want > 0.05 and _beat > 0.18 and _beat < 0.68:
		pull = sin((_beat - 0.18) / 0.5 * PI)
		if _pulse == 0.0:
			_pulse = 1.0
			stroke.emit(_side)
	else:
		_pulse = 0.0
	var go := throttle if absf(throttle) > 0.05 else 0.25 * absf(helm)
	apply_central_force(flat * pull * go * spec.thrust * 3.9)
	apply_torque(Vector3.UP * inertia.y * (-helm * pull * 1.5 + _side * pull * 0.10 * absf(go)))
	# Held in the water, the blade steers
	apply_torque(Vector3.UP * inertia.y * -helm * clampf(v / top, 0.0, 1.0) * 0.35)
	power = pull * want
	if pilot:
		if want > 0.05 and pilot.gesture != "paddle":
			pilot.act("paddle", 1.25)
		elif want <= 0.05 and pilot.gesture == "paddle":
			pilot.act("sit")
	if _paddle:
		var a := (_beat / 1.05) * TAU
		var s := float(_side)
		_paddle.position = _paddle.position.lerp(spec.pilot + Vector3(s * (spec.beam * 0.5 + 0.12), 0.10 + 0.20 * cos(a), -0.55 - 0.42 * sin(a + 0.6)), dt * 9.0)
		_paddle.rotation = Vector3(0.55 * sin(a + 0.5), 0, s * 0.30)

func _leave_wash(at: Vector3, v: float) -> void:
	var p := Vector2(at.x, at.z)
	if absf(v) < 2.2 or p.distance_squared_to(_trail) < 20.0:
		return
	_trail = p
	var f := forward()
	River.leave_ring(p.x - f.x * spec.length * 0.35, p.y - f.y * spec.length * 0.35, clampf(v * v * 0.0011 * sqrt(mass / 900.0), 0.01, 0.30))

func _on_touch(body: Node) -> void:
	var other := (body as RigidBody3D).linear_velocity if body is RigidBody3D else Vector3.ZERO
	var hit := (linear_velocity - other).length()
	if hit < 0.9 or _bump_wait > 0.0 or moored_to != Vector3.INF:
		return
	_bump_wait = 0.7
	if hit > 2.0:
		health = maxf(0.0, health - (hit - 2.0) * 0.022)
	bumped.emit(hit)

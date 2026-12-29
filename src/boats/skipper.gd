class_name Skipper
extends Node
## Pilots a boat: follows a way, keeps to the right, gives way to starboard, stays off the shoals.

signal arrived

enum Job { SHUTTLE, FISH, RACE, IDLE }

var boat: Boat
var job := Job.SHUTTLE
## Landings served in turn.
var stops: Array[Landing] = []
## Share of the engine used when nothing is in the way.
var haste := 0.8
var way := PackedVector2Array()
var leg := 1
var finished := false

var _stop := 0
var _wait := 0.0
var _think := randf() * 0.3
var _want := 0.0
var _speed := 0.0
var _stuck := 0.0
var _home := Vector2.ZERO
var _berth := Vector3.INF
var _act := 0.0

func _ready() -> void:
	boat = get_parent()
	process_physics_priority = -1
	_home = Vector2(boat.global_position.x, boat.global_position.z)
	if job == Job.SHUTTLE:
		_wait = randf_range(2, 14)
	boat.start_engine()

## Sails to the stop number n, already on the way.
func head_for(n: int) -> void:
	_stop = n
	_berth = stops[n].claim(boat)
	if _berth == Vector3.INF:
		_berth = stops[n].berth + Vector3(0, 0, 30)
	go(Vector2(_berth.x, _berth.z))

func go(to: Vector2) -> void:
	way = Pilotage.way(_at(), to)
	leg = 1

func _at() -> Vector2:
	return Vector2(boat.global_position.x, boat.global_position.z)

func _physics_process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		var d := cam.global_position.distance_squared_to(boat.global_position)
		boat.distant = d > 240.0 * 240.0
		boat.still_life(d > 200.0 * 200.0)
	match job:
		Job.FISH: _fish(dt)
		Job.SHUTTLE: _shuttle(dt)
	if job == Job.IDLE or way.is_empty():
		if job != Job.FISH:
			boat.throttle = 0.0
			boat.helm = 0.0
		return
	_think -= dt
	if _think <= 0.0:
		_think = 0.2 if not boat.distant else 0.5
		_decide()
	var f := boat.forward()
	var now := atan2(f.x, -f.y)
	var err := wrapf(_want - now, -PI, PI)
	boat.helm = clampf(err * 1.6 - boat.angular_velocity.y * -0.9, -1, 1)
	boat.throttle = move_toward(boat.throttle, _speed * (1.0 - 0.55 * clampf(absf(err) - 0.5, 0.0, 1.0)), dt * 0.8)
	if boat.spec.paddled:
		boat.throttle = maxf(boat.throttle, 0.3)

func _decide() -> void:
	var p := _at()
	if leg >= way.size():
		_done()
		return
	var goal := way[leg]
	var last := leg == way.size() - 1
	var near := maxf(boat.spec.length * 0.8, 9.0) if last else maxf(boat.spec.length * 1.6, 26.0)
	if job == Job.RACE:
		near = 16.0
	if p.distance_to(goal) < near:
		leg += 1
		if leg >= way.size():
			_done()
			return
		goal = way[leg]
	var to := goal - p
	var dist := to.length()
	var dir := to / maxf(dist, 0.1)
	if job != Job.RACE and dist > 90.0:
		# Traffic keeps to the right of the line that joins two points
		var from := way[leg - 1]
		var line := (goal - from).normalized()
		var off := (p - from).dot(line.orthogonal() * -1.0)
		dir = (dir + line.orthogonal() * -1.0 * clampf((22.0 - off) / 160.0, -0.2, 0.2)).normalized()
	# Crab into the current so as to hold the line
	var cur := River.current(p.x, p.y)
	var cruise := boat.spec.top_speed() * haste
	var across := cur - dir * cur.dot(dir)
	dir = (dir * cruise - across * 0.9).normalized()
	_speed = haste
	if last and job != Job.RACE:
		_speed = minf(haste, 0.18 + dist / (boat.spec.length * 9.0))
	dir = _avoid(p, dir, cruise)
	dir = _shoals(p, dir)
	_want = atan2(dir.x, -dir.y)
	if boat.speed_kmh() < 0.8 and boat.throttle > 0.2:
		_stuck += 0.2
		if _stuck > 9.0:
			_stuck = 0.0
			boat.apply_central_impulse(Vector3(cur.x, 0, cur.y).normalized() * boat.mass * 1.5)
			go(way[way.size() - 1])
	else:
		_stuck = 0.0

## Rules of the road: meet port to port, give way to starboard, overtake wide.
func _avoid(p: Vector2, dir: Vector2, cruise: float) -> Vector2:
	var v := Vector2(boat.linear_velocity.x, boat.linear_velocity.z)
	# Racing, nobody gives way: they only keep their hulls apart
	var racing := job == Job.RACE and boat.spec.pushes == ""
	var pace := _speed
	var starboard := Vector2(-dir.y, dir.x)
	for o: Boat in boat.get_tree().get_nodes_in_group("boats"):
		if o == boat:
			continue
		var d := Vector2(o.global_position.x, o.global_position.z) - p
		var reach := 45.0 + cruise * 9.0 + o.spec.pushed_length
		if d.length_squared() > reach * reach:
			continue
		var ov := Vector2(o.linear_velocity.x, o.linear_velocity.z)
		var rel := ov - v
		var t := clampf(-d.dot(rel) / maxf(rel.length_squared(), 0.05), 0.0, 14.0)
		var closest := (d + rel * t).length()
		var room := (boat.spec.length + o.spec.length + o.spec.pushed_length) * (0.3 if racing else 0.6) + (1.5 if racing else 7.0)
		if closest > room or d.dot(dir) < -4.0:
			continue
		var urgent := clampf(1.0 - t / 14.0, 0.15, 1.0)
		var ahead := d.normalized().dot(dir)
		var from_right := d.dot(starboard) > 0.0
		var facing := ov.normalized().dot(dir)
		if ahead > 0.75 and facing > 0.35:
			# Overtaking: pass on the side that is already open
			dir = (dir + starboard * (-0.9 if from_right else 0.9) * urgent).normalized()
		elif facing < -0.3 or from_right or o.spec.length > boat.spec.length * 1.8 or ov.length() < 0.8:
			dir = (dir + starboard * (1.1 if facing < -0.3 or not from_right or ov.length() > 0.8 else -1.1) * urgent).normalized()
			if from_right and t < 5.0:
				_speed *= 0.45
		elif t < 2.5:
			_speed *= 0.4
	if racing:
		_speed = pace
	return dir

func _shoals(p: Vector2, dir: Vector2) -> Vector2:
	var need := boat.spec.draught + 0.55
	if boat.aground or River.depth(p.x, p.y) < boat.spec.draught + 0.35:
		# Touching: head for the deepest water around, whatever the errand
		var best := dir
		var most := -INF
		for a in 16:
			var d := Vector2.from_angle(a * TAU / 16.0)
			var m := minf(River.depth(p.x + d.x * 8.0, p.y + d.y * 8.0), 4.0) + minf(River.depth(p.x + d.x * 20.0, p.y + d.y * 20.0), 4.0) + d.dot(dir) * 0.3
			if m > most:
				most = m
				best = d
		_speed = 0.8
		return best
	var look := 14.0 + boat.spec.length + absf(boat.speed_through_water()) * 4.0
	if _depth_along(p, dir, look) > need:
		return dir
	for a: float in [0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.6, -1.6, 2.3, -2.3]:
		var d := dir.rotated(a)
		if _depth_along(p, d, look) > need:
			if absf(a) > 0.8:
				_speed *= 0.5
			return d
	_speed *= 0.4
	return dir

func _depth_along(p: Vector2, d: Vector2, look: float) -> float:
	var m := INF
	var left := p.distance_to(way[way.size() - 1]) if not way.is_empty() else look
	for k in 4:
		var q := p + d * minf(look * (k + 1) / 4.0, maxf(left, 4.0))
		m = minf(m, River.depth(q.x, q.y))
	return m

func _done() -> void:
	way = PackedVector2Array()
	finished = true
	arrived.emit()
	if job == Job.SHUTTLE and not stops.is_empty():
		_wait = randf_range(18, 45)
		boat.moored_to = _berth
		boat.moored_heading = stops[_stop].berth_heading
		boat.land_all()

func _shuttle(dt: float) -> void:
	if not way.is_empty() or stops.is_empty():
		return
	_wait -= dt
	if _wait > 0.0:
		return
	var next := (_stop + 1) % stops.size()
	var place := stops[next].claim(boat)
	if place == Vector3.INF:
		_wait = 8.0
		return
	if boat.spec.seats > 1 and boat.passengers.is_empty():
		for i in randi_range(1, mini(boat.spec.seats, 7)):
			boat.board(Person.KINDS[[1, 3, 4, 5, 4, 5].pick_random()])
	stops[_stop].leave(boat)
	boat.moored_to = Vector3.INF
	boat.start_engine()
	_stop = next
	_berth = place
	go(Vector2(place.x, place.z))
	if way.is_empty():
		_wait = 20.0

## A fisher holds a place against the current, casts and hauls.
func _fish(dt: float) -> void:
	var p := _at()
	if way.is_empty():
		_act -= dt
		if _act < 0.0:
			_act = randf_range(6, 15)
			if boat.pilot:
				boat.pilot.act(["cast", "haul", "haul", "sit"].pick_random())
		var cur := River.current(p.x, p.y)
		var back := _home - p
		# Anchored by the bow: the boat lies along the current
		var hold := back.limit_length(6.0) * 0.12 - Vector2(boat.linear_velocity.x, boat.linear_velocity.z) * 0.6
		boat.apply_central_force(Vector3(hold.x, 0, hold.y) * boat.mass)
		if cur.length() > 0.05:
			var a := wrapf(atan2(-cur.x, cur.y) - deg_to_rad(boat.heading()), -PI, PI)
			boat.apply_torque(Vector3.UP * -a * boat.inertia.y * 0.25)
		boat.throttle = 0.0
		boat.helm = 0.0

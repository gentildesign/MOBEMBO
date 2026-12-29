@tool
class_name Landing
extends Node3D
## A landing stage. Drop the node anywhere near a bank: it finds the shore and builds its quay, its market and its people.

enum Kind { PORT, BEACH, VILLAGE, CLUB }

@export var id := &""
@export var title := "Débarcadère"
@export var city := "Kinshasa"
@export var kind := Kind.BEACH
@export_group("Services")
@export var sells_fuel := true
@export var has_garage := false
@export var buys_fish := true
## Price of goods here: 1 = the river's average. Keys are the ids of data/goods.
@export var prices := {}
@export_group("Life")
@export_range(0, 24) var waiting := 6
@export_range(0, 10) var stalls := 3
@export_range(0, 8) var porters := 2
@export var random_seed := 1
@export_tool_button("Build again") var again := build

## Where the player's boat lies, and the side it shows to the quay.
var berth := Vector3.ZERO
var berth_heading := 0.0
var ai_berths: Array[Vector3] = []
var deck := 0.7
var waiters: Array[Person] = []

var _place: Node3D
var _look := 0.0
var _r := RandomNumberGenerator.new()
var _s := Vector2.ZERO
var _out := Vector2.ZERO
var _along := Vector2.ZERO
var _reach := 10.0

func _ready() -> void:
	add_to_group("landings")
	build()

var _claims := {}

## A free berth for a boat of the traffic, kept until it leaves. INF when the landing is full.
func claim(b: Boat) -> Vector3:
	for i in ai_berths.size():
		if not _claims.has(i) or not is_instance_valid(_claims[i]):
			_claims[i] = b
			return ai_berths[i]
	return Vector3.INF

func leave(b: Boat) -> void:
	for i: int in _claims.keys():
		if _claims[i] == b:
			_claims.erase(i)

## Where a boat of this width lies against the quay.
func berth_for(spec: BoatSpec) -> Vector3:
	return berth + Vector3(_out.x, 0, _out.y) * (spec.beam * 0.5 + 0.55 - 1.9)

func _put(n: Node3D, u: float, v: float, y := NAN, turn := 0.0) -> Node3D:
	## u: metres along the bank, v: metres towards the river (negative inland)
	var p := _s + _along * u + _out * v
	n.position = Vector3(p.x, maxf(River.bed(p.x, p.y), -1.0) if is_nan(y) else y, p.y)
	n.rotation.y = atan2(-_out.x, -_out.y) + turn
	_place.add_child(n)
	return n

func _solid(u: float, v: float, y: float, size: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 2
	b.collision_mask = 0
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = size
	b.add_child(c)
	_put(b, u, v, y)

## Nobody moves on a quay too far away to be seen.
func _process(dt: float) -> void:
	_look -= dt
	var cam := get_viewport().get_camera_3d()
	if _look > 0.0 or not cam or Engine.is_editor_hint():
		return
	_look = 0.4
	var near := cam.global_position.distance_squared_to(berth) < 280.0 * 280.0
	_place.process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED

func build() -> void:
	if _place:
		_place.free()
	_place = Node3D.new()
	_place.top_level = true
	add_child(_place)
	waiters.clear()
	ai_berths.clear()
	_r.seed = random_seed
	var g := River.shore(Vector2(global_position.x, global_position.z))
	_s = g.at
	_out = g.out
	_along = Vector2(-_out.y, _out.x)
	_reach = 6.0
	while _reach < 60.0:
		var q := _s + _out * _reach
		if minf(River.depth(q.x, q.y), minf(River.depth(q.x + _along.x * 9, q.y + _along.y * 9), River.depth(q.x - _along.x * 9, q.y - _along.y * 9))) > 1.25:
			break
		_reach += 1.0
	var half := 12.0
	var wide := 3.5
	if kind == Kind.VILLAGE or kind == Kind.CLUB:
		_jetty()
		half = 6.0
		wide = 1.1
	else:
		_pontoon()
	var edge := _reach + wide
	var b := _s + _out * (edge + 1.9)
	berth = Vector3(b.x, 0, b.y)
	berth_heading = fposmod(rad_to_deg(atan2(_along.x, -_along.y)), 360.0)
	# Berths for the others, clear of the player's
	for v: float in [5.0, 19.0]:
		for u: float in [half + 14.0, -half - 14.0, half + 35.0, -half - 35.0, half + 56.0]:
			var q := _s + _along * u + _out * (edge + v)
			if River.depth(q.x, q.y) > 1.0:
				ai_berths.append(Vector3(q.x, 0, q.y))
	_market()
	_people(half, wide)
	match kind:
		Kind.PORT: _port()
		Kind.VILLAGE: _village()
	_sign()

func _pontoon() -> void:
	_put(Paint.node("props", "pontoon"), 0, _reach, 0.05)
	_solid(0, _reach, 0.0, Vector3(24, 1.5, 7))
	deck = 0.70
	var a := _s - _out * 7.0
	_gangway(Vector3(a.x, River.bed(a.x, a.y) + 0.12, a.y), Vector3(_s.x + _out.x * (_reach - 3.2), deck + 0.02, _s.y + _out.y * (_reach - 3.2)), 2.4)

func _gangway(a: Vector3, b: Vector3, width: float) -> void:
	var m := MeshInstance3D.new()
	var x := BoxMesh.new()
	x.size = Vector3(width, 0.12, a.distance_to(b) + 0.6)
	x.material = Paint.get_material("plank")
	m.mesh = x
	_place.add_child(m)
	m.look_at_from_position((a + b) * 0.5, b, Vector3.UP)

func _jetty() -> void:
	deck = 0.62
	var a := _s - _out * 5.0
	var n := ceili((_reach + 5.0) / 6.0)
	for i in n:
		_put(Paint.node("props", "jetty"), 0, _reach - 3.0 - i * 6.0, maxf(deck - 0.05, _ground(0, _reach - 3.0 - i * 6.0) + 0.05))
	for i: int in [-1, 0, 1]:
		_put(Paint.node("props", "jetty"), i * 5.0, _reach, deck - 0.05, PI / 2)
	_solid(0, _reach, 0.1, Vector3(15.5, 1.2, 2.2))
	_solid(0, _reach * 0.5, 0.1, Vector3(2.2, 1.2, _reach))

func _ground(u: float, v: float) -> float:
	var p := _s + _along * u + _out * v
	return River.bed(p.x, p.y)

func _market() -> void:
	for i in stalls:
		var u := (i - (stalls - 1) * 0.5) * 4.6 + _r.randf_range(-0.6, 0.6) + (6.0 if i >= stalls / 2.0 else -6.0)
		var v := _r.randf_range(-15.0, -11.0)
		_put(Paint.node("props", "stall"), u, v, NAN, PI + _r.randf_range(-0.2, 0.2))
		_someone(["maman", "commercante"][i % 2], ["talk", "idle", "work"][_r.randi() % 3], u + 0.3, v - 1.1, 0.0)
		if _r.randf() < 0.75:
			_someone(Person.KINDS[_r.randi() % 6], "talk" if _r.randf() < 0.5 else "idle", u + _r.randf_range(-0.8, 0.8), v + 1.6, PI + _r.randf_range(-0.4, 0.4))
		var b := Paint.node("props", "basin")
		b.scale = Vector3.ONE * 1.1
		_put(b, u + 1.5, v + 0.5)
	for i in 2 + int(kind == Kind.PORT) * 3:
		_put(Paint.node("props", "sacks"), _r.randf_range(-11, 11), _r.randf_range(-10, -6), NAN, _r.randf() * TAU)

func _someone(who: String, what: String, u: float, v: float, turn: float, y := NAN) -> Person:
	var p := Person.make(who, what)
	_put(p, u, v, y, turn)
	return p

func _people(half: float, wide: float) -> void:
	for i in waiting:
		var who: String = [&"maman", &"commercante", &"sapeur", &"piroguier", &"maman", &"docker"][_r.randi() % 6]
		var p := _someone(who, ["idle", "talk", "idle", "wave"][_r.randi() % 4] if i > 0 else "talk", _r.randf_range(-half + 1.0, half - 1.0), _reach + _r.randf_range(-wide * 0.7, wide * 0.55), _r.randf_range(-0.9, 0.9), deck)
		waiters.append(p)
	for i in porters:
		var u := _r.randf_range(-0.7, 0.7)
		var path := PackedVector3Array()
		for q: Vector2 in [Vector2(_r.randf_range(-9, 9), _r.randf_range(-22, -14)), Vector2(u, -8.0), Vector2(u, _reach - wide - 0.4), Vector2(_r.randf_range(-half * 0.6, half * 0.6), _reach)]:
			var w := _s + _along * q.x + _out * q.y
			path.append(Vector3(w.x, maxf(River.bed(w.x, w.y) + 0.05, deck if q.y > 0.0 else -INF), w.y))
		var p := Person.make(["docker", "piroguier", "maman"][i % 3], "carry")
		_place.add_child(p)
		var l := Node3D.new()
		var s := Paint.node("props", "basin" if i % 3 == 2 else "basin")
		l.add_child(s)
		p.stroll(path, l)

func _port() -> void:
	for i in 3:
		var u := -34.0 + i * 34.0 + (12.0 if i > 0 else 0.0)
		if _ground(u, -7) > 0.6:
			var c := Paint.node("props", "crane")
			c.set_surface_override_material(0, c.get_surface_override_material(0))
			Paint.recolour(c, "paint", Paint.strake([Color(0.86, 0.56, 0.10), Color(0.20, 0.36, 0.42)][i % 2]))
			_put(c, u, -7.5, NAN, PI + _r.randf_range(-0.7, 0.7))
	for i in 16:
		var u := _r.randi_range(-7, 7) * 6.5
		var v := -27.0 - _r.randi_range(0, 3) * 3.0
		for k in _r.randi_range(1, 3):
			var c := Paint.node("props", "container")
			Paint.recolour(c, "corr", _box_paint(_r.randi() % 5))
			_put(c, u, v, _ground(u, v) + k * 2.62 - 2.6, PI / 2)

static var _boxes := {}
static func _box_paint(i: int) -> Material:
	if not _boxes.has(i):
		var m: StandardMaterial3D = Paint.get_material("corr").duplicate()
		m.albedo_color = [Color(0.55, 0.20, 0.13), Color(0.13, 0.28, 0.45), Color(0.70, 0.68, 0.62), Color(0.16, 0.38, 0.26), Color(0.78, 0.50, 0.12)][i]
		_boxes[i] = m
	return _boxes[i]

func _village() -> void:
	for i in 9:
		var u := (i % 5 - 2) * 10.5 + _r.randf_range(-2, 2)
		var v := -9.0 - floorf(i / 5.0) * 10.0 + _r.randf_range(-2, 2)
		if absf(u) < 3.5 or _ground(u, v) < 0.05:
			continue
		_put(Paint.node("props", "hut"), u, v, maxf(_ground(u, v), 0.2) + 0.35, PI + _r.randf_range(-0.35, 0.35))
	for q: Array in [["rack", -5.5, -3.0], ["rack", 6.0, -3.5], ["net", -11.0, -2.0], ["net", 11.5, -2.5]]:
		_put(Paint.node("props", q[0]), q[1], q[2], NAN, _r.randf_range(-0.3, 0.3))
	_someone("maman", "work", -5.4, -4.4, 0.0)
	_someone("pecheur", "haul", 11.5, -3.6, 0.0)
	_someone("commercante", "work", 6.0, -5.0, 0.0)

func _sign() -> void:
	var s := Paint.node("props", "sign")
	_put(s, -8.5, -4.5, NAN, PI)
	for k: float in [1.0, -1.0]:
		var l := Label3D.new()
		l.text = title.to_upper()
		l.font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
		l.font_size = 72
		l.pixel_size = minf(0.0052, 3.1 / maxf(title.length() * 30.0, 1.0))
		l.position = Vector3(0, 1.62, 0.045 * k)
		l.rotation.y = 0.0 if k > 0 else PI
		l.shaded = true
		l.outline_size = 0
		l.double_sided = false
		s.add_child(l)

func price_of(good: GoodSpec) -> int:
	var day := floorf(Game.world_days * 4.0)
	var mood := 1.0 + 0.10 * sin(day * 1.7 + hash(String(id) + String(good.id)) % 17)
	return roundi(good.price * float(prices.get(String(good.id), 1.0)) * mood / 100.0) * 100

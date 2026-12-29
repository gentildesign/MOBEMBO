class_name Traffic
extends Node3D
## Life on the water: taxis, whaleboats, fishers, a pushed convoy. They have their own errands, player or not.

const NAMES: Array[String] = ["NZAMBE MALAMU", "ELIKYA", "BOLINGO", "DIEU MERCI", "MAMA NA NGAI", "LIBOKE", "MOKILI", "LA PATIENCE", "KIMIA", "BOYOKANI", "MOSALA", "TATA MOBATELI", "ZALA NA MOTEMA", "MALOBA", "BANA KIN"]
const COLOURS: Array[Color] = [Color(0.10, 0.36, 0.62), Color(0.72, 0.14, 0.10), Color(0.90, 0.66, 0.10), Color(0.12, 0.44, 0.26), Color(0.88, 0.87, 0.80), Color(0.10, 0.48, 0.52)]

@export_range(0, 30) var taxis := 5
@export_range(0, 30) var motor_canoes := 5
@export_range(0, 12) var whaleboats := 3
@export_range(0, 30) var fishers := 9
@export_range(0, 4) var convoys := 1

var _n := 0

func spawn(id: String, at: Vector2, heading := 0.0, pilot := "piroguier", colour := Color.TRANSPARENT) -> Boat:
	var b := Boat.new()
	b.spec = load("res://data/boats/%s.tres" % id)
	b.strake = COLOURS[_n % COLOURS.size()] if colour.a == 0.0 else colour
	b.painted_name = NAMES[_n % NAMES.size()] if not b.spec.paddled and b.spec.pushes == "" else ""
	_n += 1
	b.position = Vector3(at.x, 0, at.y)
	b.rotation.y = -deg_to_rad(heading)
	add_child(b)
	if pilot != "":
		b.set_pilot(pilot)
	return b

func skipper(b: Boat, job: Skipper.Job, stops: Array[Landing] = []) -> Skipper:
	var s := Skipper.new()
	s.job = job
	s.stops = stops
	s.haste = randf_range(0.62, 0.9)
	b.add_child(s)
	return s

func populate(landings: Dictionary) -> void:
	var pick := func(ids: Array) -> Array[Landing]:
		var o: Array[Landing] = []
		for i: String in ids:
			if landings.has(i):
				o.append(landings[i])
		return o
	for i in taxis:
		_shuttle("canot_rapide", pick.call(["ngobila", "brazza"]), i, float(i) / taxis)
	var rounds := [["gombe", "ngobila"], ["ngobila", "mbamou"], ["funa", "sctp", "ngobila"], ["club", "brazza", "mbamou"], ["gombe", "brazza"]]
	for i in motor_canoes:
		_shuttle("pirogue_moteur", pick.call(rounds[i % rounds.size()]), i, randf())
	var heavy := [["sctp", "brazza"], ["funa", "sctp"], ["sctp", "mbamou"]]
	for i in whaleboats:
		var b := _shuttle("baleiniere", pick.call(heavy[i % heavy.size()]), i, randf())
		if b:
			b.set_cargo(randf_range(1500, 6000))
	var spots: Array[Vector2] = [Vector2(-650, 330), Vector2(-520, 470), Vector2(1330, 420), Vector2(1700, 560), Vector2(780, -1980), Vector2(930, -1850), Vector2(2880, -60), Vector2(-1300, -1180), Vector2(2650, 1500), Vector2(3150, 1950), Vector2(560, -2050), Vector2(-250, 560)]
	for i in fishers:
		var p := spots[i % spots.size()] + Vector2(randf_range(-60, 60), randf_range(-60, 60))
		for k in 30:
			if River.depth(p.x, p.y) > 1.4:
				break
			p += Vector2(randf_range(-40, 40), randf_range(-40, 40))
		if River.depth(p.x, p.y) < 0.8:
			continue
		var b := spawn("pirogue" if i % 3 != 2 else "peche", p, randf() * 360, "pecheur")
		b.board("pecheur")
		skipper(b, Skipper.Job.FISH)
	for i in convoys:
		var b := spawn("pousseur", Vector2(2200, -500), 285, "docker")
		var s := skipper(b, Skipper.Job.SHUTTLE)
		s.haste = 0.75
		s.job = Skipper.Job.RACE
		s.way = PackedVector2Array([Vector2(2200, -500), Vector2(900, -350), Vector2(-700, -250), Vector2(-2200, 250), Vector2(-700, -520), Vector2(1000, -700), Vector2(2700, -300)])
		s.arrived.connect(func() -> void:
			s.way = PackedVector2Array([Vector2(2700, -300), Vector2(900, -350), Vector2(-700, -250), Vector2(-2200, 250), Vector2(-700, -520), Vector2(1000, -700), Vector2(2700, -300)])
			s.leg = 1, CONNECT_DEFERRED)

func _shuttle(id: String, stops: Array[Landing], i: int, along: float) -> Boat:
	if stops.size() < 2:
		return null
	var a := stops[0].berth
	var b := stops[1].berth
	var w := Pilotage.way(Vector2(a.x, a.z), Vector2(b.x, b.z))
	if w.is_empty():
		return null
	# Somewhere on the way, so that the river is alive from the first second
	var total := 0.0
	for k in w.size() - 1:
		total += w[k].distance_to(w[k + 1])
	var d := total * clampf(along, 0.08, 0.92)
	var at := w[0]
	var dir := Vector2.UP
	var leg := 1
	for k in w.size() - 1:
		var l := w[k].distance_to(w[k + 1])
		if d <= l:
			at = w[k].lerp(w[k + 1], d / l)
			dir = (w[k + 1] - w[k]).normalized()
			leg = k + 1
			break
		d -= l
	var x := spawn(id, at + dir.orthogonal() * -20.0, rad_to_deg(atan2(dir.x, -dir.y)), "piroguier" if i % 2 == 0 else "sapeur")
	var s := skipper(x, Skipper.Job.SHUTTLE, stops)
	s.way = w
	s.leg = leg
	s._stop = 1
	x.throttle = 0.6
	x.linear_velocity = Vector3(dir.x, 0, dir.y) * x.spec.top_speed() * 0.5
	for k in randi_range(2, mini(x.spec.seats, 7)):
		x.board(["maman", "commercante", "sapeur", "piroguier", "docker"].pick_random())
	return x

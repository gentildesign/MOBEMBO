class_name MissionManager
extends Node
## Offers contracts at the landings, follows the one in progress, pays it.

signal updated
signal ended(won: bool, title: String, lines: Array)

var landings := {}
var traffic: Traffic
var boat: Boat
var active: MissionSpec
var clock := 0.0
## 1 = delighted passengers or intact goods.
var mood := 1.0
var target := Vector2.INF
var target_name := ""
var hint := ""
## Race: buoy to pass, countdown, place.
var buoy := 0
var countdown := 0.0
var place := 1
var rivals: Array[Skipper] = []
var generated := {}

var _marks: Array[Node3D] = []
var _say := 0.0
var _last_v := Vector3.ZERO

func offers(l: Landing) -> Array[MissionSpec]:
	var o: Array[MissionSpec] = []
	for m in Game.missions:
		if m.from_id == l.id and m.level <= Game.level() and (m.kind == MissionSpec.Kind.RACE or not Game.done.has(String(m.id))):
			o.append(m)
	if not generated.has(l.id):
		generated[l.id] = [_contract(l), _contract(l)]
	for m: MissionSpec in generated[l.id]:
		o.append(m)
	return o

## Ordinary work never runs out: contracts drawn from the distance and the size of the boat.
func _contract(l: Landing) -> MissionSpec:
	var others := landings.values().filter(func(x: Landing) -> bool: return x != l)
	var to: Landing = others.pick_random()
	var m := MissionSpec.new()
	m.id = &"contrat"
	m.from_id = l.id
	m.to_id = to.id
	var km := l.berth.distance_to(to.berth) / 1000.0
	var spec: BoatSpec = Game.boats[Game.boat]
	if randf() < 0.55:
		m.kind = MissionSpec.Kind.PASSENGERS
		m.amount = randi_range(1, maxi(1, mini(spec.seats, 12)))
		m.title = "%d passager%s pour %s" % [m.amount, "s" if m.amount > 1 else "", to.title]
		m.brief = ["On les attend de l'autre côté. Ils n'aiment pas être mouillés.", "Une famille avec ses paquets. Doucement sur les vagues.", "Ils sont pressés, mais ils tiennent à arriver."].pick_random()
		m.reward = roundi((8000 + 9000 * km) * m.amount / 500.0) * 500
	else:
		m.kind = MissionSpec.Kind.FREIGHT
		m.amount = roundi(minf(spec.hold_kg * randf_range(0.35, 0.9), 6000.0) / 50.0) * 50
		m.cargo = ["sacs de fufu", "sacs de charbon", "régimes de makemba", "sacs de ciment", "casiers de boissons"].pick_random()
		m.title = "%d kg de fret pour %s" % [m.amount, to.title]
		m.brief = "Des %s. Chaque choc se paie." % m.cargo
		m.reward = roundi((12000 + (50.0 + 70.0 * km) * minf(m.amount, 900.0 + m.amount * 0.35)) / 500.0) * 500
	m.minutes = 2.0 + km * 60.0 / maxf(spec.top_speed_kmh * 0.5, 4.0)
	m.xp = 15 + int(km * 12.0)
	return m

func can_take(m: MissionSpec) -> String:
	if active:
		return "Un contrat est déjà en cours"
	if m.kind == MissionSpec.Kind.PASSENGERS and boat.spec.seats < m.amount:
		return "Il faut %d places" % m.amount
	if m.kind == MissionSpec.Kind.FREIGHT and boat.spec.hold_kg < m.amount + Game.goods_kg() + Game.catch_kg():
		return "La cale est trop petite ou déjà chargée"
	if m.kind == MissionSpec.Kind.RACE and m.boat_id != &"" and m.boat_id != boat.spec.id:
		return "Réservé : %s" % Game.boats[String(m.boat_id)].title
	return ""

func take(m: MissionSpec) -> void:
	active = m
	clock = 0.0
	mood = 1.0
	_say = 6.0
	_last_v = boat.linear_velocity
	match m.kind:
		MissionSpec.Kind.PASSENGERS:
			var from: Landing = landings[String(m.from_id)]
			for i in m.amount:
				var who: String = ["maman", "commercante", "sapeur", "piroguier"].pick_random()
				# They leave the quay for the boat
				if not from.waiters.is_empty():
					var w: Person = from.waiters.pop_back()
					who = w.kind
					w.queue_free()
				boat.board(who)
			Snd.say(["embarque_1", "embarque_2"].pick_random(), "Passager", true)
		MissionSpec.Kind.FREIGHT:
			refresh_load()
			Snd.say("mission_2", "Chef de quai", true)
		MissionSpec.Kind.RACE:
			_line_up()
	_aim()
	updated.emit()

## Weight on board: contract freight, own goods and the catch.
func refresh_load() -> void:
	var kg := Game.goods_kg() + Game.catch_kg()
	if active and active.kind == MissionSpec.Kind.FREIGHT:
		kg += active.amount
	boat.set_cargo(kg)

func _aim() -> void:
	if not active:
		target = Vector2.INF
		target_name = ""
	elif active.kind == MissionSpec.Kind.RACE:
		target = active.buoys[mini(buoy, active.buoys.size() - 1)]
		target_name = "Bouée %d / %d" % [mini(buoy + 1, active.buoys.size()), active.buoys.size()]
	else:
		var l: Landing = landings[String(active.to_id)]
		target = Vector2(l.berth.x, l.berth.z)
		target_name = l.title

func moored(l: Landing) -> void:
	if active and active.kind != MissionSpec.Kind.RACE and l.id == active.to_id:
		_deliver()

func _deliver() -> void:
	var m := active
	var late := clampf((clock / 60.0 - m.minutes) / m.minutes, 0.0, 0.6)
	var pay := roundi(m.reward * (1.0 - late) * lerpf(0.4, 1.15, mood) / 100.0) * 100
	var lines := [["Prix convenu", Game.fc(m.reward) + " FC"], ["Temps", "%s (prévu %s)" % [time(clock), time(m.minutes * 60.0)]],
		["Confort" if m.kind == MissionSpec.Kind.PASSENGERS else "État du fret", "%d %%" % roundi(mood * 100)], ["Reçu", Game.fc(pay) + " FC"]]
	boat.land_all()
	if m.kind == MissionSpec.Kind.PASSENGERS:
		Snd.say(["arrive_1", "arrive_2"].pick_random() if mood > 0.45 else "vite_1", "Passager", true)
	_close(m)
	Game.earn(pay)
	Game.learn(m.xp)
	refresh_load()
	ended.emit(true, m.title, lines)

func _close(m: MissionSpec) -> void:
	if m.id != &"contrat" and not Game.done.has(String(m.id)):
		Game.done.append(String(m.id))
	generated.erase(m.from_id)
	active = null
	for n in _marks: n.queue_free()
	_marks.clear()
	for s in rivals:
		s.boat.queue_free()
	rivals.clear()
	countdown = 0.0
	_aim()
	updated.emit()

func abandon() -> void:
	if not active:
		return
	var m := active
	boat.land_all()
	var mark := Game.done.has(String(m.id))
	_close(m)
	if not mark: Game.done.erase(String(m.id))
	refresh_load()
	Game.toast.emit("Contrat abandonné", 2)

static func time(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]

func _physics_process(dt: float) -> void:
	if not active or not boat:
		return
	if countdown > 0.0:
		var before := ceili(countdown)
		countdown -= dt
		boat.throttle = 0.0
		if ceili(countdown) != before:
			Snd.play("clic", 6, 0.8 if countdown > 0.0 else 1.6)
		if countdown <= 0.0:
			for s in rivals:
				s.job = Skipper.Job.RACE
		return
	clock += dt
	if active.kind == MissionSpec.Kind.RACE:
		_race()
		return
	# Comfort: what the passengers feel is the change of speed
	var a := (boat.linear_velocity - _last_v) / dt
	_last_v = boat.linear_velocity
	var felt := Vector2(a.x, a.z).length() * 0.6 + absf(a.y) * 0.5
	if felt > 3.4 and boat.moored_to == Vector3.INF:
		mood = maxf(0.0, mood - (felt - 3.4) * dt * 0.035)
		_say -= dt * 4.0
		if _say < 0.0 and active.kind == MissionSpec.Kind.PASSENGERS:
			_say = 14.0
			Snd.say("vite_1", "Passager")

func hit(strength: float) -> void:
	if active and active.kind != MissionSpec.Kind.RACE:
		mood = maxf(0.0, mood - strength * 0.045)
		if active.kind == MissionSpec.Kind.PASSENGERS:
			Snd.say(["choc_1", "choc_2"].pick_random(), "Passager", true)

# --- Races ---

func _line_up() -> void:
	var m := active
	buoy = 0
	place = 1
	var a := m.buoys[0]
	var b := m.buoys[1]
	var dir := (b - a).normalized()
	var head := rad_to_deg(atan2(dir.x, -dir.y))
	var start := a - dir * 62.0
	for i in m.buoys.size():
		var n := (m.buoys[(i + 1) % m.buoys.size()] - m.buoys[posmod(i - 1, m.buoys.size())]).normalized().orthogonal()
		for s: float in [-1.0, 1.0]:
			var p := m.buoys[i] + n * 14.0 * s
			var x := Paint.node("props", "buoy")
			Paint.recolour(x, "paint", Paint.strake(Color(0.85, 0.12, 0.08) if s < 0 else Color(0.10, 0.52, 0.20)))
			x.scale = Vector3.ONE * 1.3
			x.position = Vector3(p.x, 0, p.y)
			add_child(x)
			_marks.append(x)
	boat.moored_to = Vector3.INF
	boat.global_transform = Transform3D(Basis(Vector3.UP, -deg_to_rad(head)), Vector3(start.x, 0, start.y))
	boat.linear_velocity = Vector3.ZERO
	boat.angular_velocity = Vector3.ZERO
	boat.reset_height()
	boat.start_engine()
	var course := m.buoys.duplicate()
	for i in m.rivals:
		var p := start + dir.orthogonal() * (i + 1) * 9.0 * (1.0 if i % 2 == 0 else -1.0)
		var r := traffic.spawn(String(boat.spec.id), p, head, ["pecheur", "docker", "piroguier"][i % 3])
		var s := traffic.skipper(r, Skipper.Job.IDLE)
		s.haste = [0.97, 0.90, 0.84, 0.8][i % 4]
		s.way = PackedVector2Array([p]) + course
		s.leg = 1
		rivals.append(s)
	countdown = 4.0
	Snd.say("course_1", "Starter", true)

func _race() -> void:
	for n in _marks:
		n.position.y = River.wave(n.position.x, n.position.z)
	var p := Vector2(boat.global_position.x, boat.global_position.z)
	if p.distance_to(active.buoys[buoy]) < 19.0:
		buoy += 1
		Snd.play("clic", 4, 1.4)
		if buoy >= active.buoys.size():
			_finish_race()
			return
		_aim()
		updated.emit()
	place = 1
	var mine := buoy * 1000.0 - p.distance_to(active.buoys[buoy])
	for s in rivals:
		var q := Vector2(s.boat.global_position.x, s.boat.global_position.z)
		var his := INF if s.finished else (s.leg - 1) * 1000.0 - q.distance_to(active.buoys[mini(s.leg - 1, active.buoys.size() - 1)])
		if his > mine:
			place += 1

func _finish_race() -> void:
	var m := active
	var rank_ := Game.record(String(m.id), clock)
	var won: int = [m.reward, m.reward / 2, m.reward / 4, 0][mini(place - 1, 3)]
	var at := place
	var lines := [["Arrivée", "%d%s sur %d" % [at, "er" if at == 1 else "e", rivals.size() + 1]], ["Temps", "%d:%04.1f" % [int(clock) / 60, fmod(clock, 60.0)]], ["Classement général", "%de" % rank_ if rank_ > 1 else "1er"], ["Prime", Game.fc(won) + " FC"]]
	_close(m)
	Game.earn(won)
	Game.learn(m.xp if at == 1 else m.xp / 2)
	Game.write()
	ended.emit(at == 1, m.title, lines)

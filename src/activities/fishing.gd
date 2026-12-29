class_name Fishing
extends Node3D
## Net and line, thrown from any boat that lies still.

signal caught(list: Array)

enum Step { NONE, AIM, SINK, HAUL, BITE, FIGHT }

var boat: Boat
var step := Step.NONE
var with_line := false
## Shown by the HUD: moving needle, window of success, progress, tension.
var needle := 0.0
var window := Vector2(0.4, 0.6)
var progress := 0.0
var tension := 0.0
var message := ""

var _dir := 1.0
var _timer := 0.0
var _good := 0
var _pulls := 0
var _power := 0.0
var _spent := {}
var _net: MeshInstance3D
var _float: MeshInstance3D
var _where := Vector3.ZERO
var _prey: FishSpec
var _weight := 0.0

func _ready() -> void:
	top_level = true
	_net = MeshInstance3D.new()
	_net.mesh = _net_mesh()
	_net.visible = false
	add_child(_net)
	_float = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.07
	s.height = 0.18
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.15, 0.08)
	s.material = m
	_float.mesh = s
	_float.visible = false
	add_child(_float)

func can_fish() -> String:
	if step != Step.NONE:
		return ""
	if boat.speed_through_water() > 1.4 or boat.speed_kmh() > 9.0:
		return "Arrêtez-vous pour pêcher"
	var p := boat.global_position
	if River.depth(p.x, p.z) < 0.7:
		return "Pas assez d'eau ici"
	if Game.catch_kg() + Game.goods_kg() + 20.0 > boat.spec.hold_kg:
		return "La cale est pleine"
	return ""

func begin(line: bool) -> void:
	var no := can_fish()
	if no != "":
		Game.toast.emit(no, 2)
		return
	if step != Step.NONE:
		return
	with_line = line
	step = Step.AIM
	needle = 0.0
	_dir = 1.0
	window = Vector2(0.70, 0.90)
	message = "Relâchez dans la zone claire pour lancer"
	_gesture("cast", 0.35)

func _gesture(g: String, speed := 1.0) -> void:
	if boat.pilot and not boat.spec.paddled:
		boat.pilot.position = boat.spec.pilot - Vector3(0, 0.12, 0) if g != "steer" or boat.spec.pilot_stands else boat.spec.pilot - Vector3(0, 0.45, 0)
	if boat.pilot:
		boat.pilot.act(g, speed)

func release() -> void:
	if step != Step.AIM:
		return
	_power = 1.0 if needle >= window.x and needle <= window.y else (0.72 if needle > 0.45 else 0.4)
	var f := boat.global_basis * Vector3(1.0, 0, -0.35).normalized()
	_where = boat.global_position + f * (3.0 + 6.0 * _power)
	step = Step.SINK
	_timer = 2.2 if not with_line else 1.2
	message = "Parfait" if _power == 1.0 else "Lancer court"
	_gesture("cast", 1.6)
	Snd.play_at("plouf", _where, -2.0, 1.0 if not with_line else 1.7)
	_net.visible = not with_line
	_float.visible = with_line
	_net.scale = Vector3.ONE * 0.2

## The action button while something is in the water.
func press() -> void:
	match step:
		Step.HAUL:
			_pulls += 1
			if needle >= window.x and needle <= window.y:
				_good += 1
				progress += 0.25
				Snd.play("pagaie", -4, 1.2)
				_next_window()
			else:
				progress += 0.10
				tension += 0.34
				Snd.play("pagaie", -8, 0.8)
			if tension >= 1.0:
				_end([], "Le filet s'est accroché : tout est perdu")
			elif progress >= 1.0:
				_draw_net()
		Step.BITE:
			if _timer < 0.0 and _timer > -1.1:
				step = Step.FIGHT
				progress = 0.25
				tension = 0.35
				message = "Tenez la tension dans le vert : Espace pour tirer"
				_gesture("haul", 1.0)
			elif _timer > 0.0:
				_end([], "Trop tôt")

func cancel() -> void:
	if step != Step.NONE:
		_end([], "")

func _next_window() -> void:
	var w := lerpf(0.26, 0.15, clampf(progress, 0, 1))
	var a := randf_range(0.12, 0.88 - w)
	window = Vector2(a, a + w)

func _process(dt: float) -> void:
	if step == Step.NONE:
		return
	if boat.speed_through_water() > 3.0:
		_end([], "Le bateau va trop vite")
		return
	var cur := River.current(_where.x, _where.z)
	_where += Vector3(cur.x, 0, cur.y) * dt
	_where.y = River.wave(_where.x, _where.z)
	match step:
		Step.AIM:
			needle += _dir * dt * 0.85
			if needle > 1.0 or needle < 0.0:
				_dir = -_dir
		Step.SINK:
			_timer -= dt
			_net.scale = _net.scale.lerp(Vector3(1.5, 0.6, 1.5) * _power * 1.4, dt * 5.0)
			_net.global_position = _where + Vector3(0, -0.05 - maxf(0.0, 1.1 - _timer) * 0.5, 0)
			if _timer <= 0.0:
				if with_line:
					step = Step.BITE
					_prey = _draw_fish(true)
					_timer = randf_range(3.5, 13.0) / maxf(richness(_where), 0.15)
					_timer = minf(_timer, 24.0)
					message = "Attendez que le flotteur plonge…"
				else:
					step = Step.HAUL
					progress = 0.0
					tension = 0.0
					_good = 0
					_pulls = 0
					needle = 0.0
					_next_window()
					message = "Espace au passage de la zone claire pour haler"
					_gesture("haul")
					Snd.say("peche_2", "Pêcheur")
		Step.HAUL:
			needle += _dir * dt * (0.75 + 0.45 * progress)
			if needle > 1.0 or needle < 0.0:
				_dir = -_dir
				needle = clampf(needle, 0, 1)
			tension = maxf(0.0, tension - dt * 0.05)
			_net.global_position = _where.lerp(boat.global_position, progress * 0.7) + Vector3(0, -0.15, 0)
			_net.scale = Vector3(1.5, 0.8, 1.5) * lerpf(1.4, 0.5, progress) * _power
		Step.BITE:
			_timer -= dt
			_float.global_position = _where + Vector3(0, 0.03 if _timer > 0.0 else -0.16, 0)
			if _timer <= 0.0:
				message = "FERREZ !"
			elif _timer < 1.6 and fmod(_timer, 0.4) < 0.1:
				_float.global_position.y -= 0.05
			if _timer < -1.1:
				_end([], "Il a pris l'appât")
		Step.FIGHT:
			var pull := Input.is_action_pressed("fish_action")
			var run := _prey.fight * (0.75 + 0.6 * sin(River.clock * 2.3) * sin(River.clock * 0.9 + 1.0))
			tension += ((0.62 if pull else -0.55) + run * 0.55) * dt
			window = Vector2(0.38, 0.78)
			needle = clampf(tension, 0, 1)
			if tension > window.x and tension < window.y:
				progress += dt * 0.17 / (0.6 + _prey.fight)
			elif tension < window.x:
				progress -= dt * 0.10
			_float.global_position = _where.lerp(boat.global_position, clampf(progress, 0, 1) * 0.8) + Vector3(sin(River.clock * 3.0) * 0.6, -0.05, 0)
			if tension >= 1.0:
				_end([], "La ligne a cassé")
			elif tension <= 0.0 or progress <= 0.0:
				_end([], "Il s'est décroché")
			elif progress >= 1.0:
				_end([[String(_prey.id), _weight]], "")

## Fish keep to the slack water near the banks and islands, and a place empties when it is worked.
func richness(p: Vector3) -> float:
	var d := River.depth(p.x, p.z)
	var v := River.current(p.x, p.z).length()
	var r := smoothstep(0.6, 1.6, d) * lerpf(1.0, 0.45, smoothstep(5.0, 11.0, d)) * lerpf(1.25, 0.35, smoothstep(0.25, 1.1, v))
	var c := Vector2i(floori(p.x / 90.0), floori(p.z / 90.0))
	if _spent.has(c):
		r *= 1.0 - 0.8 * clampf(1.0 - (River.clock - _spent[c]) / 300.0, 0.0, 1.0)
	return r

func _draw_fish(line: bool) -> FishSpec:
	var d := River.depth(_where.x, _where.z)
	var sum := 0.0
	var w: Array[float] = []
	for f in Game.fish:
		var k := f.common * (f.line if line else 1.0 - f.line)
		if d < f.depth_min or d > f.depth_max:
			k *= 0.08
		w.append(k)
		sum += k
	var r := randf() * sum
	for i in w.size():
		r -= w[i]
		if r <= 0.0:
			_weight = snappedf(lerpf(Game.fish[i].weight_min, Game.fish[i].weight_max, pow(randf(), 2.2)), 0.1)
			return Game.fish[i]
	return Game.fish[0]

func _draw_net() -> void:
	var r := richness(_where) * _power * (0.55 + 0.45 * _good / maxf(_pulls, 1.0))
	var n := int(r * randf_range(2.5, 7.5) + randf() * 0.6)
	var l := []
	for i in n:
		var f := _draw_fish(false)
		l.append([String(f.id), _weight])
	_spent[Vector2i(floori(_where.x / 90.0), floori(_where.z / 90.0))] = River.clock
	_end(l, "Le filet remonte vide" if l.is_empty() else "")

func _end(l: Array, why: String) -> void:
	step = Step.NONE
	_net.visible = false
	_float.visible = false
	_gesture("sit" if boat.spec.paddled else ("idle" if boat.spec.pilot_stands else "steer"))
	if why != "":
		Game.toast.emit(why, 2)
	if l.is_empty():
		if why.begins_with("Le filet remonte"):
			Snd.say("peche_3", "Pêcheur")
		return
	for f: Array in l:
		Game.catch.append(f)
		Game.best_catch[f[0]] = maxf(Game.best_catch.get(f[0], 0.0), f[1])
	Game.learn(4 + 3 * l.size())
	Snd.play("plouf", -10, 1.4)
	if l.size() > 3:
		Snd.say("peche_1", "Pêcheur")
	caught.emit(l)

func _net_mesh() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 24:
		var a := TAU * i / 24
		var b := TAU * (i + 1) / 24
		for j in 4:
			var r0 := j / 4.0
			var r1 := (j + 1) / 4.0
			var q := [[a, r0], [b, r0], [b, r1], [a, r0], [b, r1], [a, r1]]
			for k: Array in q:
				var p := Vector3(cos(k[0]) * k[1], 0.45 * (1.0 - k[1] * k[1]), sin(k[0]) * k[1])
				s.set_uv(Vector2(p.x, p.z) * 1.5)
				s.set_normal(Vector3.UP)
				s.add_vertex(p)
	s.set_material(Paint.get_material("net"))
	return s.commit()

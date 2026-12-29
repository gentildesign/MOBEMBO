extends Node3D
## Conductor: loads the world, opens the menu, hands the helm to the player, and joins the systems together.

enum Mode { LOADING, TITLE, SAIL, ASHORE, MAP, PAUSE }

@export var world: Node3D
@export var traffic: Traffic
@export var missions: MissionManager

var mode := Mode.LOADING
var boat: Boat
var rig := CameraRig.new()
var fishing := Fishing.new()
var hud := Hud.new()
var menu := MainMenu.new()
var ashore := LandingPanel.new()
var landings := {}

var sky: Node3D
var _chart := Chart.new()
var _chart_box := Control.new()
var _load := ColorRect.new()
var _load_bar := ProgressBar.new()
var _result := PanelContainer.new()
var _tick := 0.0
var _slow := 0.0
var _title_turn := 0.0
var _save_clock := 0.0
var _seller := 9.0
var _step := 0
var _horn := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n: Node in [world, traffic, missions]:
		n.process_mode = Node.PROCESS_MODE_PAUSABLE
	sky = world.get_node("Sky")
	var ui := CanvasLayer.new()
	add_child(ui)
	rig.process_mode = Node.PROCESS_MODE_PAUSABLE
	fishing.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(rig)
	add_child(fishing)
	for c: Control in [hud, ashore, _chart_box, menu, _result, _load]:
		ui.add_child(c)
	_build_chart()
	_build_loading()
	_result.hide()
	hud.hide()
	Quality.apply(get_tree(), sky)
	menu.settings_changed.connect(func() -> void:
		Quality.apply(get_tree(), sky)
		if Game.has_save(): Game.write())
	menu.sail.connect(_sail)
	menu.explore.connect(_explore)
	menu.compete.connect(_compete)
	menu.resume.connect(func() -> void: _set_mode(Mode.SAIL))
	menu.to_title.connect(_to_title)
	menu.tow.connect(_tow)
	ashore.closed.connect(func() -> void: _set_mode(Mode.SAIL))
	ashore.boat_changed.connect(func() -> void:
		var l := ashore.landing
		_take_boat(l)
		ashore.boat = boat)
	missions.ended.connect(_show_result)
	sky.thunder.connect(func() -> void:
		await get_tree().create_timer(randf_range(0.6, 3.5)).timeout
		Snd.play("tonnerre", randf_range(-6, 2), randf_range(0.85, 1.1)))
	var city := world.get_node("City")
	city.progressed.connect(func(d: float) -> void: _load_bar.value = d * 100.0)
	while not city.finished():
		await get_tree().process_frame
	for l: Landing in get_tree().get_nodes_in_group("landings"):
		landings[String(l.id)] = l
	missions.landings = landings
	missions.traffic = traffic
	menu.landings = landings
	_chart.landings = landings
	traffic.populate(landings)
	await get_tree().process_frame
	create_tween().tween_property(_load, "modulate:a", 0.0, 0.8)
	_to_title()

func _build_loading() -> void:
	_load.color = Look.INK
	_load.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_load.theme = Look.theme()
	_load.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := Look.label("MOBEMBO", 96, Look.CREAM, Look.TITLE)
	t.position = Vector2(88, 620)
	_load.add_child(t)
	_load_bar.position = Vector2(92, 760)
	_load_bar.size = Vector2(520, 6)
	_load_bar.show_percentage = false
	_load_bar.add_theme_stylebox_override("background", Look.box(Color(Look.CREAM, 0.15), 0, 0))
	_load_bar.add_theme_stylebox_override("fill", Look.box(Look.OCHRE, 0, 0))
	_load.add_child(_load_bar)

func _build_chart() -> void:
	_chart_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_chart_box.theme = Look.theme()
	_chart.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_chart_box.add_child(_chart)
	var h := PanelContainer.new()
	h.position = Vector2(32, 32)
	var r := Look.row(18)
	h.add_child(r)
	r.add_child(Look.label("Pool Malebo", 28, Look.CREAM, Look.TITLE))
	r.add_child(Look.label("Cliquez pour tracer un cap. Molette : zoom.", 18, Look.DIM))
	r.add_child(Look.button("Effacer le cap", func() -> void: _course(Vector2.INF)))
	r.add_child(Look.button("Fermer", func() -> void: _set_mode(Mode.SAIL), true))
	_chart_box.add_child(h)
	_chart_box.hide()
	_chart.course_set.connect(_course)

func _course(at: Vector2) -> void:
	hud.waypoint = at
	_chart.waypoint = at
	_route()

## Draws the way by water to the contract, or to the course the player set.
func _route() -> void:
	var to := missions.target if missions.target != Vector2.INF else hud.waypoint
	if hud.waypoint != Vector2.INF:
		to = hud.waypoint
	var way := PackedVector2Array()
	if to != Vector2.INF and boat and (not missions.active or missions.active.kind != MissionSpec.Kind.RACE):
		way = Pilotage.way(Vector2(boat.global_position.x, boat.global_position.z), to)
	elif missions.active and missions.active.kind == MissionSpec.Kind.RACE:
		way = missions.active.buoys.slice(missions.buoy)
	_chart.route = way
	hud.chart.route = way

func _set_mode(m: Mode) -> void:
	mode = m
	get_tree().paused = m == Mode.PAUSE or m == Mode.MAP
	hud.visible = m == Mode.SAIL or m == Mode.ASHORE
	ashore.visible = m == Mode.ASHORE
	hud.ashore = m == Mode.ASHORE
	hud.chart.visible = m != Mode.ASHORE
	_chart_box.visible = m == Mode.MAP
	menu.visible = m == Mode.TITLE or m == Mode.PAUSE
	if m == Mode.SAIL:
		_result.hide()
		_route()
	if m == Mode.PAUSE:
		menu.open(true)
	if m == Mode.MAP:
		_chart.boat = boat
		_chart.target = missions.target
		_chart.waypoint = hud.waypoint
		_chart.centre = Vector2(boat.global_position.x, boat.global_position.z)
		_chart.metres = 4.6
		_route()
	Snd.bed("likembe", 0.7 if m == Mode.TITLE else 0.0)

func _to_title() -> void:
	if boat:
		_store()
		missions.abandon()
		boat.queue_free()
		boat = null
		rig.boat = null
		missions.boat = null
		hud.boat = null
	fishing.boat = null
	fishing.step = Fishing.Step.NONE
	_result.hide()
	_set_mode(Mode.TITLE)
	menu.open(false)
	sky.changing = false
	sky.weather = 0
	sky.hour = 17.1
	sky.day_minutes = 0.0

func _start_sky() -> void:
	sky.changing = true
	sky.day_minutes = 40.0

func _sail(fresh: bool) -> void:
	hud.waypoint = Vector2.INF
	if fresh:
		Game.restart()
	_step = 0 if not Game.done.has("premier_passage") else 99
	_start_sky()
	sky.hour = fposmod(7.4 + Game.world_days * 24.0, 24.0)
	_take_boat(landings.get(Game.last_landing, landings["ngobila"]))
	_set_mode(Mode.SAIL)
	Snd.say(["salut_1", "salut_2", "salut_3"].pick_random(), "Beach Ngobila" if fresh else "", true)
	Game.write()

func _explore(at: String, id: String, hour: float, weather: int) -> void:
	hud.waypoint = Vector2.INF
	_step = 99
	Game.boat = id
	Game.hired.erase(id)
	_start_sky()
	sky.hour = hour
	sky.weather = weather
	sky._now = sky.LOOKS[weather].duplicate()
	_take_boat(landings[at])
	_set_mode(Mode.SAIL)

func _compete(m: MissionSpec) -> void:
	hud.waypoint = Vector2.INF
	_step = 99
	Game.boat = String(m.boat_id)
	Game.hired.erase(Game.boat)
	_start_sky()
	sky.hour = 9.0
	_take_boat(landings[String(m.from_id)])
	missions.take(m)
	rig.follow(boat)
	_set_mode(Mode.SAIL)

## Puts the player's current boat alongside a landing.
func _take_boat(l: Landing) -> void:
	if fishing.boat:
		fishing.cancel()
	if boat:
		_store()
		boat.remove_from_group("boats")
		boat.remove_from_group("hulls")
		boat.queue_free()
	var spec: BoatSpec = Game.boats[Game.boat]
	boat = Boat.new()
	boat.spec = spec
	boat.is_player = true
	boat.strake = Color(Game.owned.get(Game.boat, "1a5c9e"))
	boat.painted_name = "MOBEMBO" if not spec.paddled else ""
	boat.position = l.berth_for(spec)
	boat.rotation.y = -deg_to_rad(l.berth_heading)
	boat.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(boat)
	boat.set_pilot("piroguier")
	boat.fuel = float(Game.fuel.get(Game.boat, spec.tank * 0.8))
	boat.health = float(Game.health.get(Game.boat, 1.0))
	if not spec.paddled:
		boat.add_child(EngineSound.new())
	boat.moored_to = l.berth_for(spec)
	boat.moored_heading = l.berth_heading
	boat.bumped.connect(func(v: float) -> void:
		rig.jolt(v)
		missions.hit(v)
		Snd.play_at("choc", boat.global_position, clampf(v * 2.0 - 8.0, -8, 4)))
	boat.grounded.connect(func() -> void: Game.toast.emit("La quille touche le fond", 2))
	boat.ran_dry.connect(func() -> void:
		Snd.say("panne_1", "Piroguier", true)
		Game.toast.emit("Plus d'essence. Pause, puis « Se faire remorquer »", 2))
	boat.stroke.connect(func(_s: int) -> void: Snd.play_at("pagaie", boat.global_position, -6, randf_range(0.9, 1.1), 60))
	missions.boat = boat
	missions.refresh_load()
	fishing.boat = boat
	hud.boat = boat
	hud.missions = missions
	hud.fishing = fishing
	rig.follow(boat)
	Game.last_landing = String(l.id)

func _store() -> void:
	if boat:
		Game.fuel[String(boat.spec.id)] = boat.fuel
		Game.health[String(boat.spec.id)] = boat.health

func _tow() -> void:
	missions.abandon()
	Game.money = maxi(0, Game.money - 8000)
	Game.changed.emit()
	_take_boat(nearest())
	if boat.fuel < 3.0:
		boat.fuel = 3.0
	_set_mode(Mode.SAIL)

func nearest() -> Landing:
	var best: Landing
	for l: Landing in landings.values():
		if not best or l.berth.distance_squared_to(boat.global_position) < best.berth.distance_squared_to(boat.global_position):
			best = l
	return best

func can_moor(l: Landing) -> bool:
	return l.berth_for(boat.spec).distance_to(Vector3(boat.global_position.x, 0, boat.global_position.z)) < 22.0 + boat.spec.length * 0.3

## F: alongside, go ashore; close to a quay, moor; otherwise nothing.
func interact() -> void:
	var l := nearest()
	if boat.moored_to != Vector3.INF:
		_store()
		Game.write()
		_set_mode(Mode.ASHORE)
		ashore.open(l, missions, boat)
		return
	if not can_moor(l) or (missions.active and missions.active.kind == MissionSpec.Kind.RACE):
		return
	if boat.speed_kmh() > 10.0:
		Game.toast.emit("Trop vite pour accoster", 2)
		return
	boat.throttle = 0.0
	boat.helm = 0.0
	boat.stop_engine()
	boat.moored_to = l.berth_for(boat.spec)
	var h := l.berth_heading
	if absf(wrapf(boat.heading() - h, -180, 180)) > 90.0:
		h += 180.0
	boat.moored_heading = h
	Game.last_landing = String(l.id)
	missions.moored(l)
	_store()
	Game.write()

func cast_off() -> void:
	fishing.cancel()
	boat.moored_to = Vector3.INF

func _show_result(won: bool, title: String, lines: Array) -> void:
	Look.clear(_result)
	_result.theme = Look.theme()
	_result.add_theme_stylebox_override("panel", Look.box(Color(Look.PANEL, 0.96), 4, 30, Look.OCHRE if won else Look.LINE, 4))
	var v := Look.column(8)
	v.custom_minimum_size.x = 430
	_result.add_child(v)
	v.add_child(Look.label("Contrat rempli" if won else "Course terminée", 19, Look.OCHRE, Look.STRONG))
	v.add_child(Look.label(title, 36, Look.CREAM, Look.TITLE))
	for l: Array in lines:
		var h := Look.row()
		h.add_child(Look.label(l[0], 20, Look.DIM))
		h.add_child(Look.spring())
		h.add_child(Look.label(l[1], 20, Look.CREAM, Look.STRONG))
		v.add_child(h)
	v.add_child(Look.button("Continuer", func() -> void: _result.hide(), true))
	_result.show()
	_result.reset_size()
	_result.position = (get_viewport().get_visible_rect().size - _result.size) * 0.5
	Look.focus_first(_result)
	_route()
	Game.write()

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("pause"):
		match mode:
			Mode.SAIL: _set_mode(Mode.PAUSE)
			Mode.PAUSE, Mode.MAP, Mode.ASHORE: _set_mode(Mode.SAIL)
		get_viewport().set_input_as_handled()
		return
	if e.is_action_pressed("map") and mode in [Mode.SAIL, Mode.MAP]:
		_set_mode(Mode.MAP if mode == Mode.SAIL else Mode.SAIL)
		return
	if mode != Mode.SAIL or _result.visible:
		return
	if e.is_action_pressed("engine"):
		boat.toggle_engine()
	elif e.is_action_pressed("interact"):
		interact()
	elif e.is_action_pressed("camera"):
		rig.inside = not rig.inside
	elif e.is_action_pressed("horn") and _horn <= 0.0:
		_horn = 2.0
		Snd.play_at("corne", boat.global_position, 2.0, 1.0, 900.0)
	elif e.is_action_pressed("lights"):
		boat.lights(not (boat._lamp and boat._lamp.visible))
	elif e.is_action_pressed("net") or e.is_action_pressed("line"):
		if missions.active and missions.active.kind == MissionSpec.Kind.RACE:
			return
		fishing.begin(e.is_action_pressed("line"))
	elif e.is_action_released("net") or e.is_action_released("line"):
		fishing.release()
	elif e.is_action_pressed("fish_action"):
		fishing.press()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and boat:
		_store()
		Game.write()

func _physics_process(dt: float) -> void:
	if mode != Mode.SAIL or not boat or missions.countdown > 0.0:
		if boat and mode == Mode.ASHORE:
			boat.throttle = 0.0
			boat.helm = 0.0
		return
	var up := Input.get_action_strength("throttle_up")
	var down := Input.get_action_strength("throttle_down")
	var helm := Input.get_axis("helm_left", "helm_right")
	if boat.moored_to != Vector3.INF:
		if up > 0.2 or down > 0.2:
			cast_off()
	if boat.spec.paddled:
		boat.throttle = up - down * 0.6
	else:
		if Game.settings.assist and not boat.engine_on and (up > 0.2 or down > 0.2):
			boat.start_engine()
		var was := boat.throttle
		boat.throttle = clampf(was + (up - down) * dt * 0.85, -1, 1)
		# A notch at idle, so that slowing down does not send the boat astern
		if was * boat.throttle < 0.0:
			boat.throttle = 0.0
			_tick = 0.25
		if _tick > 0.0:
			_tick -= dt
			boat.throttle = 0.0
	boat.helm = move_toward(boat.helm, helm, dt * (3.4 if helm != 0.0 else 4.5))
	# The chart ends here
	var p := boat.global_position
	var over := Vector3(maxf(0, absf(p.x) - 3950) * signf(p.x), 0, maxf(0, absf(p.z) - 2950) * signf(p.z))
	if over != Vector3.ZERO:
		boat.apply_central_force(-over.limit_length(30.0) * boat.mass * 0.4)
		hud.prompt = "Fin de la carte"

func _process(dt: float) -> void:
	_horn -= dt
	if mode == Mode.TITLE:
		_title_turn += dt * 0.012
		# Along the quay of Beach Ngobila, towards the setting sun
		var l: Landing = landings["ngobila"]
		var u := Vector3(l._along.x, 0, l._along.y)
		var v := Vector3(l._out.x, 0, l._out.y)
		rig.global_transform = Transform3D()
		rig.cam.look_at_from_position(l.berth + u * (34.0 + 6.0 * sin(_title_turn)) + v * (7.0 + 4.0 * cos(_title_turn * 0.7)) + Vector3(0, 3.0, 0), l.berth - u * 60.0 + v * 16.0 + Vector3(0, 6.5, 0))
		_ambience(rig.cam.global_position, 0.0)
		return
	if not boat or mode == Mode.LOADING:
		return
	if not get_tree().paused:
		Game.world_days += dt / (40.0 * 60.0)
		_save_clock += dt
		if _save_clock > 60.0:
			_save_clock = 0.0
			_store()
			Game.write()
	_slow -= dt
	if _slow > 0.0:
		return
	_slow = 0.2
	var p := boat.global_position
	boat.weed = move_toward(boat.weed, world.get_node("Flora").weed_at(Vector2(p.x, p.z), boat.spec.length * 0.5), 0.12)
	var h: float = sky.hour
	hud.clock_text = "%02d:%02d   %s   courant %s km/h" % [int(h), int(fmod(h, 1.0) * 60.0), sky.NAMES[sky.weather], ("%.1f" % (River.current(p.x, p.z).length() * 3.6)).replace(".", ",")]
	_ambience(p, boat.speed_kmh())
	if hud.waypoint != Vector2.INF and hud.waypoint.distance_to(Vector2(p.x, p.z)) < 40.0:
		_course(Vector2.INF)
	var l := nearest()
	hud.prompt = ""
	if mode == Mode.SAIL and not _result.visible:
		if boat.moored_to != Vector3.INF:
			hud.prompt = "%s  %s        %s  larguer les amarres" % [Look.key("interact"), l.title, Look.key("throttle_up")]
		elif can_moor(l) and fishing.step == Fishing.Step.NONE:
			hud.prompt = "%s  accoster à %s" % [Look.key("interact"), l.title]
		elif fishing.step == Fishing.Step.NONE and boat.speed_kmh() < 7.0 and not missions.active and River.depth(p.x, p.z) > 0.7:
			hud.prompt = "%s  jeter le filet        %s  pêcher à la ligne" % [Look.key("net"), Look.key("line")]
	_seller -= 0.2
	if l.berth.distance_to(p) < 70.0 and _seller < 0.0 and l.stalls > 1:
		_seller = randf_range(13, 26)
		Snd.play_at("voix/marche_%d" % randi_range(1, 4), l._place.get_child(0).global_position + Vector3(randf_range(-6, 6), 1.5, randf_range(-6, 6)), 0.0, 1.0, 130)
	_teach()

func _ambience(p: Vector3, kmh: float) -> void:
	var near := 0.0
	var crowd := 0.0
	for l: Landing in landings.values():
		crowd = maxf(crowd, 1.0 - l.berth.distance_to(p) / 150.0)
	for d: Vector2 in [Vector2(90, 0), Vector2(-90, 0), Vector2(0, 90), Vector2(0, -90)]:
		if River.bed(p.x + d.x, p.z + d.y) > 0.0:
			near = 1.0
	Snd.bed("clapot", 0.42 + 0.3 * River.chop)
	Snd.bed("vent", clampf(River.chop * 0.7 + kmh * 0.006, 0, 0.9))
	Snd.bed("sillage", clampf((kmh - 4.0) / 34.0, 0, 0.8))
	Snd.bed("oiseaux", near * (1.0 - sky.night) * 0.45)
	Snd.bed("nuit", sky.night * (0.25 + 0.4 * near))
	Snd.bed("pluie", sky.rain() * 0.9)
	Snd.bed("foule", clampf(crowd, 0, 1) * 0.55 * (1.0 - 0.6 * sky.night))

## The first trip teaches by doing.
func _teach() -> void:
	hud.tutorial = ""
	if _step >= 99 or mode != Mode.SAIL or _result.visible:
		return
	var m := missions.active
	if not m and Game.done.has("premier_passage"):
		hud.tutorial = "Le fleuve est à vous. Contrats, pêche, commerce, courses : à chaque débarcadère, %s." % Look.key("interact")
		if boat.moored_to == Vector3.INF:
			_step = 99
	elif not m:
		hud.tutorial = "%s : parlez au chef de quai et acceptez « Premier passage »." % Look.key("interact") if boat.moored_to != Vector3.INF else ""
	elif boat.moored_to != Vector3.INF:
		hud.tutorial = "%s pour larguer et lancer le moteur. %s et %s à la barre." % [Look.key("throttle_up"), Look.key("helm_left"), Look.key("helm_right")]
	elif missions.clock < 40.0:
		hud.tutorial = "Suivez le repère orange de la boussole. %s ouvre la carte. Tenez la droite : ici, on se croise bâbord contre bâbord." % Look.key("map")
	elif boat.weed > 0.25:
		hud.tutorial = "Les jacinthes d'eau étouffent l'hélice. Contournez-les, ou coupez les gaz et reculez."
	elif Vector2(boat.global_position.x, boat.global_position.z).distance_to(missions.target) < 260.0:
		hud.tutorial = "Réduisez avec %s. Sous 10 km/h, le long du ponton, %s pour accoster." % [Look.key("throttle_down"), Look.key("interact")]

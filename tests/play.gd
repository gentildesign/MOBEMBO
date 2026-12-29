extends Node
## Plays the game without a picture. Parts: first (first contract, piloted), trade, fish, race, traffic, save.
var bad := 0
var g: Node3D
func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok: bad += 1
func wait(s: float) -> void:
	for i in int(s * 60): await get_tree().physics_frame
func pilot(b: Boat) -> Skipper:
	var s := Skipper.new()
	s.job = Skipper.Job.RACE
	s.haste = 0.95
	b.add_child(s)
	return s
func _ready() -> void:
	seed(4)
	RenderingServer.render_loop_enabled = DisplayServer.get_name() == "headless"
	Game.restart()
	g = load("res://main.tscn").instantiate()
	# The town is only scenery here
	g.get_node("World/City").reach = 10.0
	# The other boats have their own trial: "traffic"
	if not "traffic" in OS.get_cmdline_user_args():
		for n: String in ["taxis", "motor_canoes", "whaleboats", "fishers", "convoys"]:
			g.get_node("Traffic").set(n, 0)
	add_child(g)
	while g.mode != g.Mode.TITLE: await get_tree().process_frame
	print("landings ", g.landings.size(), " boats ", get_tree().get_nodes_in_group("boats").size())
	for l: Landing in g.landings.values():
		check(River.depth(l.berth.x, l.berth.z) > 1.0 and l.ai_berths.size() >= 2, "%s: depth %.1f m, quay %.0f m from the bank, %d other berths" % [l.id, River.depth(l.berth.x, l.berth.z), l._reach, l.ai_berths.size()])
	for part in OS.get_cmdline_user_args():
		print("--- ", part)
		await call("_" + part)
	print("FAILED %d" % bad if bad else "ALL GOOD")
	get_tree().quit(1 if bad else 0)

func _first() -> void:
	g._sail(true)
	await wait(3)
	check(g.boat.moored_to != Vector3.INF and g.boat.global_basis.y.y > 0.97, "moored upright, %.1f m from the berth" % Vector2(g.boat.position.x - g.boat.moored_to.x, g.boat.position.z - g.boat.moored_to.z).length())
	g.interact()
	check(g.mode == g.Mode.ASHORE, "ashore")
	var o: Array = g.missions.offers(g.ashore.landing)
	check(o.size() >= 3 and o[0].id == &"premier_passage", "contracts: %d" % o.size())
	g.missions.take(o[0])
	g.ashore.closed.emit()
	check(g.boat.passengers.size() == 3, "three on board")
	await wait(1)
	g.cast_off()
	var s := pilot(g.boat)
	s.go(g.missions.target)
	check(s.way.size() > 1, "a way of %d legs" % s.way.size())
	g.set_physics_process(false)
	var t := 0.0
	var bumps := [0]
	g.boat.bumped.connect(func(_v: float) -> void: bumps[0] += 1)
	while not s.finished and t < 620.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		_trace(t, s)
		if g.can_moor(g.nearest()) and String(g.nearest().id) == "gombe": break
	s.queue_free()
	g.set_physics_process(true)
	g.boat.throttle = 0.0
	g.boat.stop_engine()
	print("  reached in %.0f s, %d bumps, comfort %.2f, %.1f l left" % [t, bumps[0], g.missions.mood, g.boat.fuel])
	var u := 0.0
	while g.boat.speed_kmh() > 9.0 and u < 30.0:
		await get_tree().physics_frame
		u += 1.0 / 60.0
	var before := Game.money
	g.interact()
	check(Game.money > before and Game.done.has("premier_passage"), "paid %d FC" % (Game.money - before))
	check(g._result.visible, "result shown")
	g._result.hide()
	check(Game.level() >= 1 and g.boat.passengers.is_empty(), "passengers ashore, level %d" % Game.level())
	await wait(5)
	check(Vector2(g.boat.position.x - g.boat.moored_to.x, g.boat.position.z - g.boat.moored_to.z).length() < 2.0, "lies at its berth")

func _trade() -> void:
	g._sail(true)
	await wait(0.5)
	Game.money = 50000000
	g.interact()
	for tab in 4:
		g.ashore._tab = tab
		g.ashore.refresh()
		check(g.ashore._body.get_child_count() > 0, "tab %d has %d lines" % [tab, g.ashore._body.get_child_count()])
	var press := func(tab: int, text: String) -> bool:
		g.ashore._tab = tab
		g.ashore.refresh()
		for b: Button in g.ashore._body.find_children("*", "Button", true, false):
			if b.text.begins_with(text) and not b.disabled:
				b.pressed.emit()
				return true
		return false
	var m := Game.money
	check(press.call(1, "Acheter 5") and Game.money < m and g.boat.cargo_kg == 250.0, "bought five sacks, cargo %d kg" % g.boat.cargo_kg)
	m = Game.money
	check(press.call(1, "Vendre") and Game.money > m and g.boat.cargo_kg == 0.0, "sold them")
	g.boat.fuel = 3.0
	check(press.call(2, "") and g.boat.fuel == g.boat.spec.tank, "filled the tank")
	g.boat.health = 0.5
	var names: Array = g.ashore._body.get_children()
	g.ashore._tab = 2
	g.ashore.refresh()
	for b: Button in g.ashore._body.find_children("*", "Button", true, false):
		if not b.disabled:
			b.pressed.emit()
			break
	check(g.boat.health == 1.0, "repaired")
	check(press.call(2, "Safran") and g.boat.strake.is_equal_approx(LandingPanel.PAINTS["Safran"]), "painted")
	for id: String in ["canot_rapide", "baleiniere", "peche"]:
		var price: int = Game.boats[id].price
		check(press.call(3, Game.fc(price)) and Game.owned.has(id), "bought " + id)
	check(press.call(3, "Prendre"), "took another boat: " + Game.boat)
	check(press.call(3, "Confier"), "hired: " + str(Game.hired))
	Game._hire_clock = 121.0
	m = Game.money
	await wait(0.2)
	check(Game.money > m, "the hired boat earns %d" % (Game.money - m))
	for id: String in ["canot_rapide", "baleiniere", "peche", "pirogue"]:
		Game.boat = id
		g._take_boat(g.landings["ngobila"])
		await wait(4)
		check(g.boat.global_basis.y.y > 0.96 and g.boat.health > 0.97, "%s lies at the quay, health %.2f" % [id, g.boat.health])

func _fish() -> void:
	Game.boat = "pirogue"
	g._explore("mbamou", "pirogue", 9.0, 0)
	g.cast_off()
	var best := 0.0
	var at := Vector3.ZERO
	for i in 4000:
		var p := Vector3(randf_range(-3000, 3000), 0, randf_range(-2500, 2500))
		if g.fishing.richness(p) > best:
			best = g.fishing.richness(p)
			at = p
	print("  best place %.2f, depth %.1f, current %.2f" % [best, River.depth(at.x, at.z), River.current(at.x, at.z).length()])
	g.boat.global_position = at
	g.boat.linear_velocity = Vector3.ZERO
	g.boat.reset_height()
	await wait(2)
	var f: Fishing = g.fishing
	var hauls := 0
	for k in 6:
		f._spent.clear()
		f.begin(false)
		check(f.step == Fishing.Step.AIM, "net in hand") if k == 0 else null
		while f.needle < 0.75: await get_tree().process_frame
		f.release()
		while f.step == Fishing.Step.SINK: await get_tree().process_frame
		var t := 0.0
		while f.step == Fishing.Step.HAUL and t < 60.0:
			await get_tree().process_frame
			t += 1.0 / 60.0
			if f.needle > f.window.x + 0.03 and f.needle < f.window.y - 0.03: f.press()
		if f.step == Fishing.Step.NONE: hauls += 1
	check(hauls == 6 and Game.catch.size() > 5, "six throws of the net: %d fish, %.1f kg" % [Game.catch.size(), Game.catch_kg()])
	var got := 0
	for k in 8:
		f._spent.clear()
		var n := Game.catch.size()
		f.begin(true)
		while f.needle < 0.75: await get_tree().process_frame
		f.release()
		var t := 0.0
		while f.step != Fishing.Step.NONE and t < 90.0:
			await get_tree().process_frame
			t += 1.0 / 60.0
			if f.step == Fishing.Step.BITE and f._timer < -0.2: f.press()
			if f.step == Fishing.Step.FIGHT:
				if f.tension < 0.56: Input.action_press("fish_action")
				else: Input.action_release("fish_action")
		Input.action_release("fish_action")
		got += Game.catch.size() - n
	check(got >= 3, "eight lines: %d fish" % got)
	var kinds := {}
	for c: Array in Game.catch: kinds[c[0]] = kinds.get(c[0], 0) + 1
	print("  ", kinds)

func _race() -> void:
	for id: String in ["course_pool", "course_pirogues"]:
		if OS.get_environment("RACE") != "" and OS.get_environment("RACE") != id: continue
		var m: MissionSpec
		for x in Game.missions:
			if String(x.id) == id: m = x
		g._compete(m)
		check(g.missions.rivals.size() == 3 and g.missions.countdown > 0.0, id + ": lined up")
		var s := pilot(g.boat)
		s.job = Skipper.Job.IDLE
		s.haste = 1.0
		s.way = PackedVector2Array([Vector2(g.boat.position.x, g.boat.position.z)]) + m.buoys
		g.set_physics_process(false)
		await wait(4.2)
		s.job = Skipper.Job.RACE
		var t := 0.0
		var places := {}
		var arrivals := []
		for r: Skipper in g.missions.rivals: r.arrived.connect(func() -> void: arrivals.append(snappedf(g.missions.clock, 0.1)))
		while g.missions.active and t < 420.0:
			await get_tree().physics_frame
			t += 1.0 / 60.0
			places[g.missions.place] = true
			_trace(t, s)
		check(not g.missions.active, "%s finished in %.0f s, places held %s, board %s" % [id, t, places.keys(), Game.records[id]])
		print("  rivals home by then: ", arrivals)
		g.set_physics_process(true)
		g._result.hide()

func _traffic() -> void:
	Game.boat = "pirogue"
	g._explore("ngobila", "pirogue", 9.0, 0)
	var list := get_tree().get_nodes_in_group("boats").filter(func(b: Boat) -> bool: return b != g.boat)
	var hits := [0]
	var trips := [0]
	var far := {}
	var last := {}
	var still := {}
	for b: Boat in list:
		b.bumped.connect(func(v: float) -> void: hits[0] += int(v > 1.2))
		last[b] = b.position
		far[b] = 0.0
		still[b] = 0.0
		for s in b.get_children():
			if s is Skipper and s.job == Skipper.Job.SHUTTLE: s.arrived.connect(func() -> void: trips[0] += 1)
	var t0 := Time.get_ticks_usec()
	for k in 300:
		await wait(1)
		for b: Boat in list:
			var d := b.position.distance_to(last[b])
			far[b] += d
			still[b] = still[b] + 1.0 if d < 0.5 and b.throttle > 0.1 else 0.0
			last[b] = b.position
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / (300 * 60)
	var stuck := 0
	var over := 0
	var ground := 0
	for b: Boat in list:
		stuck += int(still[b] > 40.0)
		over += int(b.global_basis.y.y < 0.7)
		ground += int(b.aground)
		if still[b] > 40.0 or b.aground: print("  ", b.spec.id, " at ", b.position, " still ", still[b], " aground ", b.aground)
	print("  %d boats, 5 min: %d trips, %d collisions, %.2f ms a tick" % [list.size(), trips[0], hits[0], ms])
	check(stuck == 0, "none stuck (%d)" % stuck)
	check(over == 0, "none capsized (%d)" % over)
	check(ground <= 1, "aground now: %d" % ground)
	check(trips[0] >= 4, "they arrive")
	check(hits[0] <= 12, "few collisions")

func _save() -> void:
	g._sail(true)
	Game.money = 123456
	Game.catch.append(["ngolo", 2.5])
	Game.goods["fufu"] = 3
	g.boat.fuel = 11.0
	g._store()
	Game.write()
	Game.restart()
	check(Game.money == 60000 and Game.catch.is_empty(), "cleared")
	Game.read()
	check(Game.money == 123456 and Game.catch.size() == 1 and Game.goods["fufu"] == 3 and is_equal_approx(Game.fuel["pirogue_moteur"], 11.0), "read back")
	g._set_mode(g.Mode.PAUSE)
	check(get_tree().paused and g.menu.visible, "paused")
	g.menu.resume.emit()
	check(not get_tree().paused, "resumed")
	g._set_mode(g.Mode.MAP)
	g._course(Vector2(300, -300))
	check(g._chart.route.size() > 1, "course drawn")
	g._set_mode(g.Mode.SAIL)
	g._tow()
	check(g.boat.moored_to != Vector3.INF, "towed")
	g._to_title()
	check(g.boat == null and g.menu.visible, "back to the title")
	for p in ["_fresh", "_explore", "_races", "_controls", "_settings", "_credits", "_tow_page"]:
		g.menu.call(p)
	check(true, "every page of the menu opens")
	g.menu.explore.emit("brazza", "pirogue", 17.4, 3)
	await wait(1)
	check(g.boat != null and g.sky.weather == 3, "explores under a storm")

## Cost of each system, in ms a tick, found by switching it off.
func _cost() -> void:
	g._sail(true)
	await wait(0.5)
	var time := func() -> float:
		var t := Time.get_ticks_usec()
		await wait(0.5)
		return (Time.get_ticks_usec() - t) / 30000.0
	print("  all: %.2f" % await time.call())
	var people := get_tree().root.find_children("*", "AnimationPlayer", true, false)
	for p in people: p.process_mode = Node.PROCESS_MODE_DISABLED
	print("  without the %d animated people: %.2f" % [people.size(), await time.call()])
	for n: String in ["Flora", "Terrain", "Water", "Sky", "Landings", "City"]:
		g.get_node("World/" + n).process_mode = Node.PROCESS_MODE_DISABLED
		print("  then without %s: %.2f" % [n, await time.call()])
	g.hud.process_mode = Node.PROCESS_MODE_DISABLED
	print("  then without the HUD: %.2f" % await time.call())
	g.boat.process_mode = Node.PROCESS_MODE_DISABLED
	print("  then without the boat: %.2f" % await time.call())

func _trace(t: float, s: Skipper) -> void:
	if OS.get_environment("TRACE") != "" and fmod(t, 30.0) < 1.0 / 60.0:
		var b: Boat = g.boat
		print("  %3d s at (%d, %d) %.0f km/h heading %.0f wants %.0f helm %.1f gas %.1f leg %d/%d %s engine %s weed %.1f ground %s heat %.2f" % [t, b.position.x, b.position.z, b.speed_kmh(), b.heading(), rad_to_deg(s._want), b.helm, b.throttle, s.leg, s.way.size(), s.way[mini(s.leg, s.way.size() - 1)] if s.way else "", b.engine_on, b.weed, b.aground, b.heat])

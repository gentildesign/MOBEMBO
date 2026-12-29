extends Node
## Pictures of the running game: tour.tscn -- outdir name…   Runs with --fixed-fps 60.
var g: Node3D
func steps(n: int) -> void:
	for i in n: await get_tree().process_frame
func shot(out: String, n: String) -> void:
	# Software rendering: only these frames are drawn. Needs --fixed-fps
	RenderingServer.render_loop_enabled = true
	get_tree().root.disable_3d = false
	await steps(3)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + n + ".png")
	RenderingServer.render_loop_enabled = false
	backstage()
	print(n, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
## The engine draws a frame whenever a buffer changes, even with the loop off: leave the 3D out of those.
func backstage() -> void:
	get_tree().root.disable_3d = true
func say(t: String) -> void:
	print("[%.1f s] %s" % [Time.get_ticks_msec() / 1000.0, t])
func _ready() -> void:
	seed(7)
	RenderingServer.render_loop_enabled = false
	Game.restart()
	var a := OS.get_cmdline_user_args()
	g = load("res://main.tscn").instantiate()
	add_child(g)
	backstage()
	while g.mode != g.Mode.TITLE: await get_tree().process_frame
	say("title")
	await steps(60)
	say("ready")
	for n in a.slice(1):
		await call("_" + n)
		say("posed " + n)
		await shot(a[0], n)
		say("done")
	get_tree().quit()
func _title() -> void:
	g._to_title()
	await steps(60)
func _quay() -> void:
	g._sail(true)
	g.sky.hour = 8.6
	await steps(200)
func _panel() -> void:
	await _quay()
	g.interact()
	await steps(20)
func _run(id: String, from: String, hour: float, weather: int, s: float) -> void:
	Game.owned[id] = "b8241a"
	g._explore(from, id, hour, weather)
	g.cast_off()
	var l: Landing = g.landings[from]
	g.boat.position += Vector3(l._out.x, 0, l._out.y) * 60.0
	g.boat.reset_height()
	g.boat.start_engine()
	g.set_physics_process(false)
	await steps(70)
	say("afloat")
	g.boat.throttle = 1.0
	g.boat.helm = -0.25
	await steps(int(s * 60))
	say("sailed")
	g.boat.helm = 0.0
	# The wake only advances on drawn frames: draw a second of them very small
	get_tree().root.scaling_3d_scale = 0.1
	get_tree().root.disable_3d = false
	RenderingServer.render_loop_enabled = true
	for n: String in ["Flora", "City", "Landings", "Terrain"]: g.get_node("World/" + n).hide()
	await steps(24)
	for n: String in ["Flora", "City", "Landings", "Terrain"]: g.get_node("World/" + n).show()
	backstage()
	get_tree().root.scaling_3d_scale = 1.0
	RenderingServer.render_loop_enabled = false
func _sail() -> void: await _run("pirogue_moteur", "gombe", 9.0, 0, 9)
func _taxi() -> void: await _run("canot_rapide", "ngobila", 16.6, 0, 9)
func _sunset() -> void: await _run("baleiniere", "gombe", 17.6, 0, 9)
func _storm() -> void: await _run("canot_rapide", "sctp", 15.0, 3, 8)
func _night() -> void:
	await _run("pirogue_moteur", "ngobila", 21.0, 0, 6)
	g.boat.lights(true)
func _pilot() -> void:
	await _run("pirogue_moteur", "ngobila", 9.0, 0, 8)
	g.rig.inside = true
	await steps(5)
func _village() -> void:
	g._explore("mbamou", "pirogue", 8.5, 0)
	g.rig._look = Vector2(-1.3, 0.12)
	g.rig._free = 99.0
	await steps(120)
func _net() -> void:
	await _run("pirogue", "mbamou", 9.0, 0, 1)
	g.boat.throttle = 0.0
	await steps(400)
	g.set_physics_process(true)
	say("fish? '%s'" % g.fishing.can_fish())
	g.fishing.begin(false)
	while g.fishing.step == Fishing.Step.AIM and g.fishing.needle < 0.75: await get_tree().process_frame
	g.fishing.release()
	await steps(160)
func _market() -> void:
	await _panel()
	g.ashore._tab = 1
	g.ashore.refresh()
	await steps(3)
func _fleet() -> void:
	await _panel()
	g.ashore._tab = 3
	g.ashore.refresh()
	await steps(3)
func _map() -> void:
	if not g.boat: await _quay()
	g._course(Vector2(-1243, -1900))
	g._set_mode(g.Mode.MAP)
	await steps(3)
func _races() -> void:
	g.menu._races()
	await steps(3)
## What each part of the world costs to draw from the village.
func _load() -> void:
	await _village()
	get_tree().root.disable_3d = false
	get_tree().root.scaling_3d_scale = 0.1
	RenderingServer.render_loop_enabled = true
	var info := func(n: String) -> void:
		await steps(2)
		var t := Time.get_ticks_msec()
		await steps(2)
		print("draws %-12s %5d objects %5d tris %8d  %d ms" % [n, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), (Time.get_ticks_msec() - t) / 2])
	await info.call("all")
	for n: String in ["Landings", "Flora", "City", "Terrain", "Water"]:
		g.get_node("World/" + n).hide()
		await info.call("- " + n)
	g.sky._sun.shadow_enabled = false
	await info.call("- shadow")
	g.sky.env.background_mode = Environment.BG_COLOR
	g.sky.env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	g.sky.env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	await info.call("- sky")

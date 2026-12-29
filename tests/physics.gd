extends Node3D
## Sea trials, no picture needed: floats, speeds, turning circles, stopping distances. Fails loudly.
var bad := 0
func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok: bad += 1
func wait(s: float) -> void:
	for i in int(s * 60): await get_tree().physics_frame
func _ready() -> void:
	River.chop = 0.24
	# Open water in the middle of the Pool, and no current: the numbers are those of the boat
	River.flow.fill(0.0)
	var ids: Array = OS.get_cmdline_user_args()
	if ids.is_empty(): ids = ["pirogue", "pirogue_moteur", "peche", "canot_rapide", "baleiniere", "pousseur"]
	for id: String in ids:
		var b := Boat.new()
		b.spec = load("res://data/boats/%s.tres" % id)
		b.position = Vector3(300, 0, -300)
		b.is_player = true
		add_child(b)
		print(id, " depth ", River.depth(300, -300))
		await wait(6)
		var sink := River.wave(b.position.x, b.position.z) - b.position.y
		check(absf(sink - b.spec.draught) < 0.12 + b.spec.draught * 0.25 and b.global_basis.y.y > 0.98, "%s floats: draught %.2f (wanted %.2f)" % [id, sink, b.spec.draught])
		b.start_engine()
		await wait(1.2)
		b.throttle = 1
		var t := 0.0
		while t < 60.0 and b.speed_kmh() < b.spec.top_speed_kmh * 0.63:
			await get_tree().physics_frame
			t += 1.0 / 60.0
		await wait(25)
		var pitch := rad_to_deg(asin(clampf(-b.global_basis.z.y, -1, 1)))
		check(absf(b.speed_kmh() / b.spec.top_speed_kmh - 1.0) < 0.22, "%s top speed %.1f km/h (wanted %.1f), 63%% in %.1f s, trim %.1f deg" % [id, b.speed_kmh(), b.spec.top_speed_kmh, t, pitch])
		b.helm = 1
		await wait(4)
		var h0 := b.heading()
		var turned := 0.0
		var x0 := b.position
		var far := 0.0
		t = 0.0
		var roll := 0.0
		while turned < 360.0 and t < 120.0:
			await get_tree().physics_frame
			t += 1.0 / 60.0
			var h := b.heading()
			turned += wrapf(h - h0, -180, 180)
			h0 = h
			far = maxf(far, b.position.distance_to(x0))
			roll = maxf(roll, rad_to_deg(acos(clampf(b.global_basis.y.y, -1, 1))))
		check(turned >= 360.0 and roll < 30.0, "%s turns right: circle %.0f m (%.1f lengths) in %.0f s, lean %.0f deg" % [id, far, far / b.spec.length, t, roll])
		b.helm = 0
		b.throttle = 0
		x0 = b.position
		t = 0.0
		while b.speed_kmh() > 2.5 and t < 180.0:
			await get_tree().physics_frame
			t += 1.0 / 60.0
		check(t < 179, "%s stops in %.0f m, %.0f s" % [id, b.position.distance_to(x0), t])
		b.queue_free()
		await wait(0.1)
	print("FAILED %d" % bad if bad else "ALL GOOD")
	get_tree().quit(1 if bad else 0)

class_name Hud
extends Control
## What the pilot needs, and nothing more: speed, power, fuel, heading, chart, contract, words spoken.

var boat: Boat
var missions: MissionManager
var fishing: Fishing
var chart := Chart.new()
var clock_text := ""
var prompt := ""
var tutorial := ""
var waypoint := Vector2.INF
## The left of the screen belongs to the landing's panel.
var ashore := false

var _toasts := Look.column(6)
var _said: Label
var _said_fr: Label
var _said_time := 0.0
var _card: PanelContainer
var _card_title: Label
var _card_text: Label
var _prompt: Label
var _tip: PanelContainer
var _tip_label: Label
var _money: Label
var _clock: Label
var _big: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = Look.theme()
	chart.round_ = true
	chart.size = Vector2(212, 212)
	add_child(chart)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", Look.box(Look.PANEL, 3, 14, Look.OCHRE, 3))
	_card.position = Vector2(32, 32)
	_card.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_card)
	var v := Look.column(2)
	_card.add_child(v)
	_card_title = Look.label("", 24, Look.CREAM, Look.TITLE)
	_card_text = Look.label("", 18, Look.DIM)
	v.add_child(_card_title)
	v.add_child(_card_text)
	_money = _shadowed(Look.label("", 28, Look.CREAM, Look.TITLE))
	_clock = _shadowed(Look.label("", 19, Look.CREAM, Look.STRONG))
	for l: Label in [_money, _clock]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.size = Vector2(400, 32)
		add_child(l)
	_toasts.size = Vector2(420, 300)
	_toasts.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_toasts)
	_prompt = _shadowed(Look.label("", 22, Look.CREAM, Look.STRONG))
	_said = _shadowed(Look.label("", 26, Look.CREAM, Look.STRONG))
	_said_fr = _shadowed(Look.label("", 20, Look.CREAM))
	_big = _shadowed(Look.label("", 120, Look.CREAM, Look.TITLE))
	for l: Label in [_prompt, _said, _said_fr, _big]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(l)
	_tip = PanelContainer.new()
	_tip.mouse_filter = MOUSE_FILTER_IGNORE
	_tip_label = Look.prose("", 20, Look.CREAM, 520)
	_tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.add_child(_tip_label)
	add_child(_tip)
	Game.toast.connect(toast)
	Game.said.connect(func(who: String, lin: String, fr: String) -> void:
		_said.text = ("%s — " % who if who != "" else "") + (lin if lin != "" else fr)
		_said_fr.text = fr if lin != "" else ""
		_said_time = 5.0)

func _shadowed(l: Label) -> Label:
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.06, 0.75))
	l.add_theme_constant_override("outline_size", 5)
	return l

func toast(text: String, tone: int) -> void:
	var p := PanelContainer.new()
	p.mouse_filter = MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = SIZE_SHRINK_END
	p.add_theme_stylebox_override("panel", Look.box(Look.PANEL, 3, 12, [Look.CREAM, Look.GREEN, Look.RED][tone], 3))
	p.add_child(Look.label(text, 18))
	_toasts.add_child(p)
	if _toasts.get_child_count() > 5:
		_toasts.get_child(0).queue_free()
	var t := p.create_tween()
	t.tween_interval(4.5)
	t.tween_property(p, "modulate:a", 0.0, 0.5)
	t.tween_callback(p.queue_free)

func _process(dt: float) -> void:
	if not boat or not is_instance_valid(boat):
		return
	var w := size
	chart.position = Vector2(34, w.y - 246)
	chart.boat = boat
	chart.landings = missions.landings
	chart.centre = Vector2(boat.global_position.x, boat.global_position.z)
	chart.metres = lerpf(chart.metres, 3.2 + boat.speed_kmh() * 0.07, dt * 2.0)
	chart.turn = -deg_to_rad(boat.heading())
	chart.target = missions.target
	chart.waypoint = waypoint
	_money.text = Game.fc(Game.money) + " FC"
	_clock.text = clock_text
	_money.position = Vector2(w.x - 432, 26)
	_clock.position = Vector2(w.x - 432, 60)
	_toasts.position = Vector2(w.x - 452, 100)
	_prompt.text = prompt
	_said_time -= dt
	for l: Label in [_said, _said_fr]:
		l.modulate.a = clampf(_said_time * 2.0, 0, 1)
	for q: Array in [[_said, w.y - 186.0], [_said_fr, w.y - 152.0], [_prompt, w.y - 96.0]]:
		var x := 730.0 if ashore else 0.0
		q[0].size = Vector2(w.x - x, 30)
		q[0].position = Vector2(x, q[1])
	_big.size = Vector2(w.x, 150)
	_big.position = Vector2(0, w.y * 0.24)
	_big.text = str(ceili(missions.countdown)) if missions.countdown > 0.0 else ""
	_tip.visible = tutorial != ""
	_tip_label.text = tutorial
	_tip.reset_size()
	_tip.position = Vector2((w.x - _tip.size.x) * 0.5, 86)
	_contract()
	queue_redraw()

func _contract() -> void:
	var m := missions.active
	_card.visible = not ashore and (m != null or waypoint != Vector2.INF)
	if not _card.visible:
		return
	var here := Vector2(boat.global_position.x, boat.global_position.z)
	if not m:
		_card_title.text = "Cap choisi"
		_card_text.text = _far(here.distance_to(waypoint))
	else:
		_card_title.text = m.title
		var d := _far(here.distance_to(missions.target))
		if m.kind == MissionSpec.Kind.RACE:
			_card_text.text = "%s   %s\nPosition %d / %d   %s" % [missions.target_name, d, missions.place, missions.rivals.size() + 1, MissionManager.time(missions.clock)]
		else:
			var late := missions.clock > m.minutes * 60.0
			_card_text.text = "Vers %s   %s\n%s %d %%   %s / %s%s" % [missions.target_name, d, "Confort" if m.kind == 0 else "Fret", roundi(missions.mood * 100), MissionManager.time(missions.clock), MissionManager.time(m.minutes * 60), "  en retard" if late else ""]
	_card.reset_size()

static func _far(d: float) -> String:
	return "%d m" % (roundi(d / 10.0) * 10) if d < 1000.0 else ("%.1f km" % (d / 1000.0)).replace(".", ",")

func _draw() -> void:
	if not boat or not is_instance_valid(boat):
		return
	_gauge(Vector2(size.x - 150, size.y - 138))
	if not ashore:
		_compass()
	if fishing.step != Fishing.Step.NONE:
		_fishing()

func _gauge(c: Vector2) -> void:
	var r := 98.0
	var a0 := PI * 0.75
	var sweep := PI * 1.5
	var top := boat.spec.top_speed_kmh * 1.25
	draw_circle(c, r + 14, Color(Look.INK, 0.62), true, -1, true)
	draw_arc(c, r, a0, a0 + sweep, 64, Color(Look.CREAM, 0.16), 7, true)
	draw_arc(c, r, a0, a0 + sweep * clampf(boat.speed_kmh() / top, 0.002, 1), 64, Look.CREAM, 7, true)
	# The lever: where the hand is, and what the engine really gives
	draw_arc(c, r - 13, a0, a0 + sweep * clampf(absf(boat.power), 0.002, 1), 64, Look.OCHRE if boat.power >= 0.0 else Look.RED, 4, true)
	var l := a0 + sweep * absf(boat.throttle)
	draw_line(c + Vector2.from_angle(l) * (r - 22), c + Vector2.from_angle(l) * (r - 5), Look.OCHRE, 3, true)
	_centred(Look.TITLE, c + Vector2(0, 18), str(roundi(boat.speed_kmh())), 66, Look.CREAM)
	_centred(Look.BODY, c + Vector2(0, 42), "km/h", 16, Look.DIM)
	var state := ""
	var tone := Look.DIM
	if boat.aground:
		state = "ÉCHOUÉ"
		tone = Look.RED
	elif boat.moored_to != Vector3.INF:
		state = "AMARRÉ"
	elif not boat.spec.paddled and not boat.engine_on:
		state = "MOTEUR COUPÉ"
	elif boat.weed > 0.25:
		state = "JACINTHES"
		tone = Look.OCHRE
	elif boat.throttle < -0.05:
		state = "ARRIÈRE"
	_centred(Look.STRONG, c + Vector2(0, -46), state, 14, tone)
	var bars: Array = [["Coque", boat.health, Look.GREEN if boat.health > 0.35 else Look.RED]]
	if not boat.spec.paddled:
		bars.push_front(["Chaleur", boat.heat, Look.CREAM if boat.heat < 0.75 else Look.RED])
		bars.push_front(["Essence", boat.fuel / maxf(boat.spec.tank, 0.1), Look.OCHRE if boat.fuel / maxf(boat.spec.tank, 0.1) > 0.15 else Look.RED])
	var x := c.x - r - 172.0
	for i in bars.size():
		var y := c.y + 74.0 - (bars.size() - 1 - i) * 30.0
		draw_rect(Rect2(x - 12, y - 19, 152, 27), Color(Look.INK, 0.62))
		draw_string(Look.BODY, Vector2(x, y), bars[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Look.CREAM)
		draw_rect(Rect2(x + 64, y - 9, 66, 7), Color(Look.CREAM, 0.18))
		draw_rect(Rect2(x + 64, y - 9, 66 * clampf(bars[i][1], 0, 1), 7), bars[i][2])

func _centred(f: Font, p: Vector2, s: String, px: int, c: Color) -> void:
	draw_string(f, p - Vector2(100, 0), s, HORIZONTAL_ALIGNMENT_CENTER, 200, px, c)

func _compass() -> void:
	var c := size.x * 0.5
	var h := boat.heading()
	var half := 230.0
	draw_rect(Rect2(c - half, 24, half * 2, 40), Color(Look.INK, 0.62))
	for a in range(0, 360, 15):
		var d := wrapf(a - h, -180, 180)
		if absf(d) > 62:
			continue
		var x := c + d / 65.0 * half
		var main := a % 45 == 0
		if main:
			_centred(Look.STRONG, Vector2(x, 47), ["N", "NE", "E", "SE", "S", "SO", "O", "NO"][a / 45], 18, Look.CREAM)
		draw_line(Vector2(x, 57 if main else 52), Vector2(x, 63), Color(Look.CREAM, 0.6), 1.5)
	var here := Vector2(boat.global_position.x, boat.global_position.z)
	for q: Array in [[waypoint, Look.CREAM], [missions.target, Look.OCHRE]]:
		if q[0] == Vector2.INF:
			continue
		var to: Vector2 = q[0] - here
		var d := clampf(wrapf(rad_to_deg(atan2(to.x, -to.y)) - h, -180, 180), -62, 62)
		var x := c + d / 65.0 * half
		draw_colored_polygon(PackedVector2Array([Vector2(x - 8, 66), Vector2(x + 8, 66), Vector2(x, 79)]), q[1])
	draw_colored_polygon(PackedVector2Array([Vector2(c - 6, 18), Vector2(c + 6, 18), Vector2(c, 27)]), Look.CREAM)

func _fishing() -> void:
	var w := 420.0
	var p := Vector2((size.x - w) * 0.5, size.y - 262)
	draw_rect(Rect2(p - Vector2(20, 42), Vector2(w + 40, 92)), Color(Look.INK, 0.78))
	draw_string(Look.STRONG, p + Vector2(0, -14), fishing.message, HORIZONTAL_ALIGNMENT_CENTER, w, 19, Look.CREAM)
	if fishing.step in [Fishing.Step.AIM, Fishing.Step.HAUL, Fishing.Step.FIGHT]:
		draw_rect(Rect2(p, Vector2(w, 16)), Color(Look.CREAM, 0.16))
		draw_rect(Rect2(p + Vector2(w * fishing.window.x, 0), Vector2(w * (fishing.window.y - fishing.window.x), 16)), Color(Look.GREEN, 0.85))
		draw_rect(Rect2(p + Vector2(w * fishing.needle - 2, -5), Vector2(4, 26)), Look.CREAM)
	if fishing.step in [Fishing.Step.HAUL, Fishing.Step.FIGHT]:
		draw_rect(Rect2(p + Vector2(0, 28), Vector2(w, 6)), Color(Look.CREAM, 0.16))
		draw_rect(Rect2(p + Vector2(0, 28), Vector2(w * clampf(fishing.progress, 0, 1), 6)), Look.OCHRE)

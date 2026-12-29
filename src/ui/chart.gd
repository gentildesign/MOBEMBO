class_name Chart
extends Control
## The chart of the Pool. Small and round on the bridge, or full screen: drag, zoom, click to set a course.

signal course_set(at: Vector2)

const IMAGE := preload("res://data/chart.png")
const WORLD := Vector2(8192, 6144)

var round_ := false
var centre := Vector2.ZERO
var metres := 5.5
var turn := 0.0
var boat: Boat
var landings := {}
var target := Vector2.INF
var waypoint := Vector2.INF
var route := PackedVector2Array()
var _dragged := 0.0

func _ready() -> void:
	clip_contents = not round_
	mouse_filter = Control.MOUSE_FILTER_IGNORE if round_ else Control.MOUSE_FILTER_STOP

## Keeps the sheet over the whole screen.
func _hold() -> void:
	metres = clampf(metres, 1.0, maxf(1.0, minf(WORLD.x / maxf(size.x, 1.0), WORLD.y / maxf(size.y, 1.0))))
	var room := (WORLD * 0.5 - size * 0.5 * metres).max(Vector2.ZERO)
	centre = centre.clamp(-room, room)

func to_screen(p: Vector2) -> Vector2:
	return size * 0.5 + ((p - centre) / metres).rotated(turn)

func to_world(s: Vector2) -> Vector2:
	return centre + (s - size * 0.5).rotated(-turn) * metres

func _process(_dt: float) -> void:
	if is_visible_in_tree():
		if not round_:
			_hold()
		queue_redraw()

func _draw() -> void:
	if round_:
		_disc()
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color("33525a"))
		var a := to_screen(-WORLD * 0.5)
		draw_texture_rect(IMAGE, Rect2(a, WORLD / metres), false)
	if route.size() > 1:
		for i in route.size() - 1:
			_dashes(to_screen(route[i]), to_screen(route[i + 1]))
	for o: Boat in get_tree().get_nodes_in_group("boats"):
		if o != boat:
			var p := to_screen(Vector2(o.global_position.x, o.global_position.z))
			if _inside(p, 3):
				draw_circle(p, 2.2 if round_ else 3.2, Color(1, 1, 1, 0.75))
	for id: String in landings:
		var l: Landing = landings[id]
		var p := to_screen(Vector2(l.berth.x, l.berth.z))
		if _inside(p, 6):
			draw_circle(p, 5.0 if round_ else 7.0, Look.INK)
			draw_circle(p, 3.4 if round_ else 5.0, Look.CREAM)
		if not round_:
			draw_string_outline(Look.STRONG, p + Vector2(12, 6), l.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, Look.INK)
			draw_string(Look.STRONG, p + Vector2(12, 6), l.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Look.CREAM)
	for q: Array in [[waypoint, Look.CREAM], [target, Look.OCHRE]]:
		if q[0] != Vector2.INF:
			var p := to_screen(q[0])
			if round_ and p.distance_to(size * 0.5) > size.x * 0.5 - 9:
				p = size * 0.5 + (p - size * 0.5).normalized() * (size.x * 0.5 - 9)
			var d := PackedVector2Array([p + Vector2(0, -8), p + Vector2(8, 0), p + Vector2(0, 8), p + Vector2(-8, 0)])
			draw_colored_polygon(d, q[1])
			d.append(d[0])
			draw_polyline(d, Look.INK, 2.0, true)
	if boat:
		var p := to_screen(Vector2(boat.global_position.x, boat.global_position.z))
		var f := boat.forward().rotated(turn)
		var r := f.orthogonal()
		var k := 10.0
		var d := PackedVector2Array([p + f * k * 1.3, p - f * k + r * k * 0.8, p - f * k * 0.55, p - f * k - r * k * 0.8])
		draw_colored_polygon(d, Look.RED)
		d.append(d[0])
		draw_polyline(d, Color.WHITE, 1.6, true)
	if round_:
		draw_arc(size * 0.5, size.x * 0.5, 0, TAU, 72, Color(Look.INK, 0.9), 5.0, true)
		draw_arc(size * 0.5, size.x * 0.5, 0, TAU, 72, Color(Look.CREAM, 0.55), 1.5, true)
		var n := size * 0.5 + Vector2(0, -1).rotated(turn) * (size.x * 0.5)
		draw_circle(n, 11, Look.INK)
		draw_string(Look.STRONG, n + Vector2(-5, 5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Look.OCHRE)

func _inside(p: Vector2, m: float) -> bool:
	return p.distance_to(size * 0.5) < size.x * 0.5 - m if round_ else Rect2(Vector2.ZERO, size).has_point(p)

func _disc() -> void:
	var v := PackedVector2Array()
	var uv := PackedVector2Array()
	for i in 56:
		var p := size * 0.5 + Vector2.from_angle(TAU * i / 56) * size.x * 0.5
		v.append(p)
		uv.append((to_world(p) + WORLD * 0.5) / WORLD)
	draw_polygon(v, PackedColorArray([Color(0.92, 0.95, 0.95)]), uv, IMAGE)

func _dashes(a: Vector2, b: Vector2) -> void:
	var n := int(a.distance_to(b) / 11.0)
	for i in n:
		var p := a.lerp(b, float(i) / n)
		var q := a.lerp(b, (i + 0.55) / n)
		if not round_ or (_inside(p, 4) and _inside(q, 4)):
			draw_line(p, q, Look.OCHRE, 2.0 if round_ else 3.0, true)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		centre -= e.relative * metres
		_dragged += e.relative.length()
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_dragged = 0.0
			elif _dragged < 6.0:
				course_set.emit(to_world(e.position))
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var at := to_world(e.position)
			metres = clampf(metres * (0.86 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.16), 1.0, 8.0)
			centre += at - to_world(e.position)
	_hold()

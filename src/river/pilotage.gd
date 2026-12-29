class_name Pilotage
extends RefCounted
## Finds a way by water between two places, keeping off the banks.

const CELL := 48.0
static var _grid: AStarGrid2D

static func _build() -> void:
	_grid = AStarGrid2D.new()
	var n := Vector2i((River.SIZE / CELL).ceil())
	_grid.region = Rect2i(Vector2i.ZERO, n)
	_grid.cell_size = Vector2.ONE * CELL
	_grid.offset = -River.SIZE * 0.5 + Vector2.ONE * CELL * 0.5
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for j in n.y:
		for i in n.x:
			var p := _grid.get_point_position(Vector2i(i, j))
			var d := INF
			for a: Vector2 in [Vector2.ZERO, Vector2(24, 0), Vector2(-24, 0), Vector2(0, 24), Vector2(0, -24)]:
				d = minf(d, River.depth(p.x + a.x, p.y + a.y))
			if d < 1.0:
				_grid.set_point_solid(Vector2i(i, j))
			else:
				_grid.set_point_weight_scale(Vector2i(i, j), 1.0 + 3.0 * clampf((4.5 - d) / 4.0, 0.0, 1.0))

static func _cell(p: Vector2) -> Vector2i:
	var c := Vector2i(((p + River.SIZE * 0.5) / CELL).floor()).clamp(Vector2i.ZERO, _grid.region.size - Vector2i.ONE)
	if not _grid.is_point_solid(c):
		return c
	for r in range(1, 14):
		var best := Vector2i(-1, -1)
		var near := INF
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var q := c + Vector2i(x, y)
				if _grid.is_in_boundsv(q) and not _grid.is_point_solid(q):
					var d := _grid.get_point_position(q).distance_to(p)
					if d < near:
						near = d
						best = q
		if best.x >= 0:
			return best
	return c

## The way from a to b, both included. Empty when no water joins them.
static func way(a: Vector2, b: Vector2) -> PackedVector2Array:
	if not _grid:
		_build()
	var raw := _grid.get_point_path(_cell(a), _cell(b))
	if raw.is_empty():
		return raw
	# Straighten: skip every point that open water lets us skip
	var out := PackedVector2Array([a])
	var i := 0
	while i < raw.size() - 1:
		var j := mini(raw.size() - 1, i + 24)
		while j > i + 1 and not clear(raw[i], raw[j]):
			j -= 1
		out.append(raw[j])
		i = j
	out[out.size() - 1] = b
	return out

static func clear(a: Vector2, b: Vector2) -> bool:
	var n := ceili(a.distance_to(b) / 16.0)
	var side := (b - a).normalized().orthogonal() * 14.0
	for k in n + 1:
		var p := a.lerp(b, float(k) / n)
		for s: Vector2 in [Vector2.ZERO, side, -side]:
			if River.depth(p.x + s.x, p.y + s.y) < 1.3:
				return false
	return true

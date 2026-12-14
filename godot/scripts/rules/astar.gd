class_name AStarPathfinder
extends RefCounted
## Grid A* port of entity/AStarPathfinder.java. Returns an Array of tile
## centres (Vector2 world pixels) or [] when no path is found.

const MAX_SEARCH_RADIUS_TILES := 40
const MAX_ITERATIONS := 4000

const NEIGHBOURS := [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]


static func find_path(tiles: TileManager, start_world: Vector2, target_world: Vector2) -> Array:
	if tiles == null:
		return []
	var size := Config.TILE_SIZE
	var start := Vector2i(int(start_world.x / size), int(start_world.y / size))
	var target := Vector2i(int(target_world.x / size), int(target_world.y / size))
	if absi(target.x - start.x) > MAX_SEARCH_RADIUS_TILES or absi(target.y - start.y) > MAX_SEARCH_RADIUS_TILES:
		return []
	if tiles.is_blocked(target.x, target.y):
		return []

	var open: Array = []            # [{pos: Vector2i, g: int}]
	var g_score: Dictionary = {start: 0}
	var came_from: Dictionary = {}
	var closed: Dictionary = {}
	open.append({"pos": start, "g": 0, "f": _heuristic(start, target)})

	var iterations := 0
	while not open.is_empty() and iterations < MAX_ITERATIONS:
		iterations += 1
		var best_index := 0
		for i in range(1, open.size()):
			if int(open[i]["f"]) < int(open[best_index]["f"]):
				best_index = i
		var current: Dictionary = open[best_index]
		open.remove_at(best_index)
		var pos: Vector2i = current["pos"]
		if closed.has(pos):
			continue
		closed[pos] = true

		if pos == target:
			return _reconstruct(came_from, pos, size)

		for dir in NEIGHBOURS:
			var nxt: Vector2i = pos + dir
			if closed.has(nxt):
				continue
			if tiles.is_blocked(nxt.x, nxt.y):
				continue
			if dir.x != 0 and dir.y != 0:
				if tiles.is_blocked(pos.x + dir.x, pos.y) and tiles.is_blocked(pos.x, pos.y + dir.y):
					continue
			var move_cost := 14 if (dir.x != 0 and dir.y != 0) else 10
			var tentative: int = int(g_score.get(pos, 999999)) + move_cost
			if tentative < int(g_score.get(nxt, 999999)):
				g_score[nxt] = tentative
				came_from[nxt] = pos
				open.append({"pos": nxt, "g": tentative, "f": tentative + _heuristic(nxt, target)})
	return []


static func _heuristic(a: Vector2i, b: Vector2i) -> int:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	return 10 * (dx + dy) - 6 * mini(dx, dy)


static func _reconstruct(came_from: Dictionary, end: Vector2i, size: int) -> Array:
	var reverse: Array = []
	var current := end
	var guard := 0
	while came_from.has(current) and guard < 20000:
		reverse.append(current)
		current = came_from[current]
		guard += 1
	reverse.reverse()
	var out: Array = []
	# Drop the first tile (where we already stand) so units start moving.
	for i in range(1, reverse.size()):
		var t: Vector2i = reverse[i]
		out.append(Vector2(t.x * size + size * 0.5, t.y * size + size * 0.5))
	return out

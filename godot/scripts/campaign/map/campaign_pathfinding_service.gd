class_name CampaignPathfindingService
extends RefCounted
## Grid A* over CampaignTerrain with an ID-pair path cache.
##
## Parties almost always travel between settlements, so caching by start/end cell
## removes nearly all repeat work. Free movement (player right-click) uses the
## same service and shares the cache.

const DIRECTIONS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0),
	Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]

var terrain: CampaignTerrain
var astar: AStar2D
var cache_limit: int = 8192

var _cache: Dictionary = {}


func _init(p_terrain: CampaignTerrain = null) -> void:
	terrain = p_terrain
	astar = AStar2D.new()
	if terrain != null:
		_build_graph()


func _build_graph() -> void:
	astar.clear()
	for y in range(terrain.height):
		for x in range(terrain.width):
			var cell := Vector2i(x, y)
			if not terrain.is_passable_cell(cell):
				continue
			var factor := terrain.speed_factor_cell(cell)
			if factor <= 0.0:
				continue
			astar.add_point(terrain.cell_id(cell), terrain.cell_to_world(cell), 1.0 / factor)

	for y in range(terrain.height):
		for x in range(terrain.width):
			var cell := Vector2i(x, y)
			var point_id := terrain.cell_id(cell)
			if point_id < 0 or not astar.has_point(point_id):
				continue
			for direction in DIRECTIONS:
				var neighbor: Vector2i = cell + direction
				var neighbor_id := terrain.cell_id(neighbor)
				if neighbor_id <= point_id or neighbor_id < 0 or not astar.has_point(neighbor_id):
					continue
				if direction.x != 0 and direction.y != 0:
					if not terrain.is_passable_cell(Vector2i(cell.x + direction.x, cell.y)):
						continue
					if not terrain.is_passable_cell(Vector2i(cell.x, cell.y + direction.y)):
						continue
				astar.connect_points(point_id, neighbor_id, true)


func request(from_position: Vector2, to_position: Vector2) -> PackedVector2Array:
	if terrain == null:
		return PackedVector2Array()
	if terrain.world_to_cell(from_position).x < 0:
		return PackedVector2Array()
	if terrain.world_to_cell(to_position).x < 0:
		return PackedVector2Array()
	var start_cell := terrain.nearest_passable_cell(from_position)
	var end_cell := terrain.nearest_passable_cell(to_position)
	if start_cell.x < 0 or end_cell.x < 0:
		return PackedVector2Array()
	var start_id := terrain.cell_id(start_cell)
	var end_id := terrain.cell_id(end_cell)
	var key := Vector2i(start_id, end_id)
	var cached: Variant = _cache.get(key)
	if cached is PackedVector2Array:
		return cached

	var expanded := PackedVector2Array()
	if start_id == end_id:
		expanded.append(from_position)
		if from_position.distance_to(to_position) > 0.01:
			expanded.append(to_position)
	else:
		var ids := astar.get_id_path(start_id, end_id)
		if ids.is_empty():
			return PackedVector2Array()
		for point_id in ids:
			expanded.append(terrain.cell_to_world(terrain.cell_from_id(point_id)))
		expanded[0] = from_position
		expanded[expanded.size() - 1] = to_position

	if _cache.size() >= cache_limit:
		_cache.clear()
	_cache[key] = expanded
	return expanded


func request_between_settlements(from_settlement: CampaignSettlement, to_settlement: CampaignSettlement) -> PackedVector2Array:
	if from_settlement == null or to_settlement == null:
		return PackedVector2Array()
	return request(from_settlement.position, to_settlement.position)


func cache_size() -> int:
	return _cache.size()


func clear_cache() -> void:
	_cache.clear()


func has_route(from_position: Vector2, to_position: Vector2) -> bool:
	return not request(from_position, to_position).is_empty()

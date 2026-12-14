class_name CampaignTerrain
extends RefCounted
## Coarse campaign terrain used by navigation and the speed model.
##
## The terrain is generated deterministically from the campaign seed. Roads are
## carved after the noise field so every settlement is reachable, then stored as
## a road flag rather than a separate terrain type. The resulting texture is a
## small CPU-generated map image, not a set of per-cell nodes.

const CELL_SIZE := 20.0
const WIDTH := 64
const HEIGHT := 40

const TERRAIN_PLAINS := 0
const TERRAIN_FOREST := 1
const TERRAIN_HILLS := 2
const TERRAIN_MOUNTAINS := 3
const TERRAIN_WATER := 4
const TERRAIN_MARSH := 5
const TERRAIN_STEPPE := 6

const TERRAIN_NAMES := ["Plains", "Forest", "Hills", "Mountains", "Water", "Marsh", "Steppe"]
const TERRAIN_SPEED := [1.0, 0.72, 0.82, 0.0, 0.0, 0.58, 1.04]
const ROAD_SPEED := 1.12

var width: int = WIDTH
var height: int = HEIGHT
var cell_size: float = CELL_SIZE
var cells: PackedByteArray = PackedByteArray()
var road_flags: PackedByteArray = PackedByteArray()
var texture: ImageTexture = null
var generated_seed: int = 0


func generate(p_seed: int, settlement_positions: Dictionary, road_links: Array) -> void:
	generated_seed = p_seed
	width = WIDTH
	height = HEIGHT
	cell_size = CELL_SIZE
	cells.resize(width * height)
	road_flags.resize(width * height)
	cells.fill(TERRAIN_PLAINS)
	road_flags.fill(0)

	var elevation := FastNoiseLite.new()
	elevation.seed = p_seed
	elevation.frequency = 0.032
	elevation.fractal_octaves = 3
	var moisture := FastNoiseLite.new()
	moisture.seed = p_seed + 7919
	moisture.frequency = 0.041
	moisture.fractal_octaves = 2

	for y in range(height):
		for x in range(width):
			var world_position := cell_to_world(Vector2i(x, y))
			var height_value := elevation.get_noise_2d(world_position.x, world_position.y)
			var moisture_value := moisture.get_noise_2d(world_position.x, world_position.y)
			var code := TERRAIN_PLAINS
			if height_value > 0.52:
				code = TERRAIN_MOUNTAINS
			elif height_value < -0.53:
				code = TERRAIN_WATER
			elif moisture_value > 0.34:
				code = TERRAIN_FOREST
			elif height_value > 0.24:
				code = TERRAIN_HILLS
			elif moisture_value < -0.34:
				code = TERRAIN_STEPPE
			if moisture_value > 0.6 and height_value < 0.12:
				code = TERRAIN_MARSH
			cells[_index(x, y)] = code

	for raw_position in settlement_positions.values():
		if raw_position is Vector2:
			_flatten_around(raw_position as Vector2, 2)

	for raw_link in road_links:
		if raw_link is Dictionary:
			_carve_road(raw_link as Dictionary, settlement_positions)

	build_texture()


func is_passable_cell(cell: Vector2i) -> bool:
	if not _in_bounds(cell):
		return false
	var code := int(cells[_index(cell.x, cell.y)])
	return code != TERRAIN_MOUNTAINS and code != TERRAIN_WATER


func is_passable_world(world_position: Vector2) -> bool:
	return is_passable_cell(world_to_cell(world_position))


func terrain_at_cell(cell: Vector2i) -> int:
	if not _in_bounds(cell):
		return -1
	return int(cells[_index(cell.x, cell.y)])


func terrain_at_world(world_position: Vector2) -> int:
	return terrain_at_cell(world_to_cell(world_position))


func terrain_name_at(world_position: Vector2) -> String:
	var code := terrain_at_world(world_position)
	if code < 0 or code >= TERRAIN_NAMES.size():
		return "Unknown"
	return String(TERRAIN_NAMES[code])


func speed_factor_at(world_position: Vector2) -> float:
	var cell := world_to_cell(world_position)
	if not _in_bounds(cell):
		return 1.0
	return speed_factor_cell(cell)


func speed_factor_cell(cell: Vector2i) -> float:
	if not _in_bounds(cell):
		return 0.0
	var code := int(cells[_index(cell.x, cell.y)])
	var factor := float(TERRAIN_SPEED[clampi(code, 0, TERRAIN_SPEED.size() - 1)])
	if bool(road_flags[_index(cell.x, cell.y)]):
		factor *= ROAD_SPEED
	return factor


func is_road_cell(cell: Vector2i) -> bool:
	return _in_bounds(cell) and bool(road_flags[_index(cell.x, cell.y)])


func is_road_at(world_position: Vector2) -> bool:
	return is_road_cell(world_to_cell(world_position))


func world_to_cell(world_position: Vector2) -> Vector2i:
	var x := int(floor(world_position.x / cell_size))
	var y := int(floor(world_position.y / cell_size))
	if x < 0 or y < 0 or x >= width or y >= height:
		return Vector2i(-1, -1)
	return Vector2i(x, y)


func cell_to_world(cell: Vector2i) -> Vector2:
	return Vector2(
		(float(cell.x) + 0.5) * cell_size,
		(float(cell.y) + 0.5) * cell_size
	)


func cell_id(cell: Vector2i) -> int:
	if not _in_bounds(cell):
		return -1
	return _index(cell.x, cell.y)


func cell_from_id(point_id: int) -> Vector2i:
	if point_id < 0 or point_id >= cells.size():
		return Vector2i(-1, -1)
	return Vector2i(point_id % width, point_id / width)


func nearest_passable_cell(world_position: Vector2) -> Vector2i:
	var direct := world_to_cell(world_position)
	if is_passable_cell(direct):
		return direct
	var origin := direct
	if not _in_bounds(origin):
		origin = Vector2i(
			clampi(int(floor(world_position.x / cell_size)), 0, width - 1),
			clampi(int(floor(world_position.y / cell_size)), 0, height - 1)
		)
	for radius in range(1, 9):
		for y in range(origin.y - radius, origin.y + radius + 1):
			for x in range(origin.x - radius, origin.x + radius + 1):
				if abs(x - origin.x) != radius and abs(y - origin.y) != radius:
					continue
				var candidate := Vector2i(x, y)
				if is_passable_cell(candidate):
					return candidate
	return Vector2i(-1, -1)


func build_texture() -> void:
	if cells.is_empty():
		return
	var image := Image.create(width, height, false, Image.FORMAT_RGBA8)
	for y in range(height):
		for x in range(width):
			var code := int(cells[_index(x, y)])
			var color := _terrain_color(code)
			if bool(road_flags[_index(x, y)]):
				color = Color("8b744a")
			image.set_pixel(x, y, color)
	texture = ImageTexture.create_from_image(image)


func _terrain_color(code: int) -> Color:
	match code:
		TERRAIN_FOREST:
			return Color("2d4a2c")
		TERRAIN_HILLS:
			return Color("6c6542")
		TERRAIN_MOUNTAINS:
			return Color("565b63")
		TERRAIN_WATER:
			return Color("2d5876")
		TERRAIN_MARSH:
			return Color("3e5747")
		TERRAIN_STEPPE:
			return Color("787044")
		_:
			return Color("496b3c")


func _flatten_around(world_position: Vector2, radius: int) -> void:
	var center := world_to_cell(world_position)
	if not _in_bounds(center):
		return
	for y in range(center.y - radius, center.y + radius + 1):
		for x in range(center.x - radius, center.x + radius + 1):
			var cell := Vector2i(x, y)
			if not _in_bounds(cell):
				continue
			if Vector2(x - center.x, y - center.y).length() > float(radius) + 0.5:
				continue
			cells[_index(x, y)] = TERRAIN_PLAINS


func _carve_road(link: Dictionary, settlement_positions: Dictionary) -> void:
	var a_id := String(link.get("a", ""))
	var b_id := String(link.get("b", ""))
	var raw_a: Variant = settlement_positions.get(a_id)
	var raw_b: Variant = settlement_positions.get(b_id)
	if not (raw_a is Vector2) or not (raw_b is Vector2):
		return
	var a: Vector2 = raw_a
	var b: Vector2 = raw_b
	var steps := maxi(1, int(ceil(a.distance_to(b) / (cell_size * 0.35))))
	for step in range(steps + 1):
		var t := float(step) / float(steps)
		var point := a.lerp(b, t)
		var center := world_to_cell(point)
		if not _in_bounds(center):
			continue
		for y in range(center.y - 1, center.y + 2):
			for x in range(center.x - 1, center.x + 2):
				if not _in_bounds(Vector2i(x, y)):
					continue
				cells[_index(x, y)] = TERRAIN_PLAINS
				road_flags[_index(x, y)] = 1


func _in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func _index(x: int, y: int) -> int:
	return y * width + x

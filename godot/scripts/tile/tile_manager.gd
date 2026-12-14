class_name TileManager
extends RefCounted
## Port of tile/tileManager.java. Loads .txt grids and .tmx layers, builds
## tile sprites from the original 16px spritesheets and answers collision
## queries in world pixels.

const MAP_ROOT := "res://assets/maps/"
const TILE_PX := Config.TILE_SIZE
const BLOCKED_DECOR := [12, 13, 27]

var map_name: String = ""
var width: int = 0
var height: int = 0
var layers: Array = []          # Array[PackedInt32Array], row-major
var is_tmx: bool = false
var tiles: Array = []           # Array[Texture2D], index = tile number
var spritesheet: Texture2D = null
var sheet_columns: int = 0
var sheet_tile_px: int = 16
var sheet_spacing: int = 0
var sheet_margin: int = 0


func _init() -> void:
	load_map("map1.txt")


func load_map(filename: String) -> bool:
	map_name = filename
	layers.clear()
	tiles.clear()
	spritesheet = null
	is_tmx = filename.to_lower().ends_with(".tmx")
	width = 0
	height = 0

	var ok := false
	if is_tmx:
		ok = _load_tmx(filename)
	else:
		ok = _load_txt(filename)

	if not ok:
		push_warning("TileManager: falling back to a generated grass map for " + filename)
		_build_fallback()
	return ok


func _load_txt(filename: String) -> bool:
	var path := MAP_ROOT + filename
	if not FileAccess.file_exists(path):
		return false
	var text := FileAccess.get_file_as_string(path)
	var rows: Array = []
	for line in text.split("\n"):
		line = line.strip_edges()
		if line.is_empty():
			continue
		rows.append(line.split(" ", false))
	if rows.is_empty():
		return false
	width = 0
	for row in rows:
		width = maxi(width, row.size())
	height = rows.size()

	# Pick the matching tilesheet before decoding tile numbers.
	_load_sheet_for(filename)

	var cells := PackedInt32Array()
	cells.resize(width * height)
	cells.fill(0)
	for r in range(height):
		var row: Array = rows[r]
		for c in range(row.size()):
			cells[r * width + c] = int(row[c])
	layers.append(cells)
	return true


func _load_sheet_for(filename: String) -> void:
	if filename == "mapA.txt":
		_build_sheet("res://assets/maps/mapA/spritesheet.png", 16, 0, 0)
	elif filename == "home.txt":
		_build_sheet("res://assets/maps/home/spritesheet.png", 16, 0, 0)
	elif filename == "forest.txt" or filename == "forest.tmx":
		_build_sheet("res://assets/maps/forest/spritesheet.png", 16, 0, 0)
	else:
		_build_default_tiles()


func _build_default_tiles() -> void:
	tiles.clear()
	for name in ["greenFloor", "wall", "water"]:
		var tex := Assets.texture("res://assets/tiles/" + name + ".png")
		tiles.append(tex)


func _build_sheet(path: String, tile_px: int, spacing: int, margin: int) -> void:
	spritesheet = Assets.texture(path)
	sheet_tile_px = tile_px
	sheet_spacing = spacing
	sheet_margin = margin
	tiles.clear()
	if spritesheet == null:
		_build_default_tiles()
		return
	sheet_columns = int(spritesheet.get_width() / (tile_px + spacing))
	var rows := int(spritesheet.get_height() / (tile_px + spacing))
	var index := 0
	for y in range(rows):
		for x in range(sheet_columns):
			var at := AtlasTexture.new()
			at.atlas = spritesheet
			at.region = Rect2(
				x * (tile_px + spacing) + margin,
				y * (tile_px + spacing) + margin,
				tile_px, tile_px)
			tiles.append(at)
			index += 1


func _load_tmx(filename: String) -> bool:
	var path := MAP_ROOT + filename
	if not FileAccess.file_exists(path):
		return false
	var parser := XMLParser.new()
	if parser.open(path) != OK:
		return false

	var first_gid := 1
	var ts_tile_px := 16
	var ts_columns := 0
	var ts_spacing := 0
	var ts_margin := 0
	var ts_image := ""
	var current_cells := PackedInt32Array()
	var in_layer := false
	var in_data := false
	var data_encoding := ""
	var layer_visible := true
	var map_w := 0
	var map_h := 0
	var pending: Array = []

	while parser.read() == OK:
		match parser.get_node_type():
			XMLParser.NODE_ELEMENT:
				var tag := parser.get_node_name()
				match tag:
					"map":
						map_w = _attr_int(parser, "width", 0)
						map_h = _attr_int(parser, "height", 0)
					"tileset":
						first_gid = _attr_int(parser, "firstgid", 1)
						ts_tile_px = _attr_int(parser, "tilewidth", 16)
						ts_columns = _attr_int(parser, "columns", 0)
						ts_spacing = _attr_int(parser, "spacing", 0)
						ts_margin = _attr_int(parser, "margin", 0)
					"image":
						ts_image = _attr_str(parser, "source", "")
					"layer":
						in_layer = true
						layer_visible = _attr_int(parser, "visible", 1) != 0
						current_cells = PackedInt32Array()
					"data":
						in_data = true
						data_encoding = _attr_str(parser, "encoding", "")
			XMLParser.NODE_TEXT:
				if in_data and data_encoding == "csv":
					_decode_csv(parser.get_node_data(), map_w, map_h, first_gid, current_cells)
			XMLParser.NODE_ELEMENT_END:
				var end_tag := parser.get_node_name()
				if end_tag == "data":
					in_data = false
				elif end_tag == "layer":
					in_layer = false
					if layer_visible:
						pending.append(current_cells)
					current_cells = PackedInt32Array()

	width = map_w
	height = map_h
	if width <= 0 or height <= 0:
		return false

	# The TMX references the tilesheet relative to itself.
	var sheet_path := path.get_base_dir().path_join(ts_image) if not ts_image.is_empty() else ""
	if sheet_path.is_empty():
		_load_sheet_for(filename)
	else:
		_build_sheet(sheet_path, ts_tile_px, ts_spacing, ts_margin)
		if ts_columns <= 0:
			sheet_columns = maxi(1, int(spritesheet.get_width() / ts_tile_px))

	for cells in pending:
		var fixed := PackedInt32Array()
		fixed.resize(width * height)
		fixed.fill(0)
		for i in range(mini(cells.size(), fixed.size())):
			var gid: int = cells[i]
			fixed[i] = 0 if gid == 0 else gid - first_gid
		layers.append(fixed)
	return not layers.is_empty()


func _attr_int(parser: XMLParser, name: String, fallback: int) -> int:
	var v := parser.get_named_attribute_value_safe(name)
	if v.is_empty():
		return fallback
	return int(v)


func _attr_str(parser: XMLParser, name: String, fallback: String) -> String:
	var v := parser.get_named_attribute_value_safe(name)
	return fallback if v.is_empty() else v


func _decode_csv(text: String, map_w: int, map_h: int, first_gid: int, target: PackedInt32Array) -> void:
	var expected := map_w * map_h
	target.resize(expected)
	target.fill(0)
	var idx := 0
	for raw in text.replace("\n", ",").replace("\r", ",").replace("\t", ",").split(",", false):
		var token := raw.strip_edges()
		if token.is_empty():
			continue
		if idx >= expected:
			break
		var gid := int(token)
		target[idx] = 0 if gid == 0 else gid - first_gid + 1
		idx += 1


func _build_fallback() -> void:
	width = 32
	height = 24
	var cells := PackedInt32Array()
	cells.resize(width * height)
	cells.fill(0)
	for x in range(width):
		cells[x] = 1
		cells[(height - 1) * width + x] = 1
	layers.clear()
	layers.append(cells)
	_build_default_tiles()
	is_tmx = false


func tile_at(col: int, row: int, layer_index: int = 0) -> int:
	if col < 0 or row < 0 or col >= width or row >= height:
		return 0
	if layer_index >= layers.size():
		return 0
	return layers[layer_index][row * width + col]


func is_blocked_world(world_x: float, world_y: float) -> bool:
	var col := int(floor(world_x / TILE_PX))
	var row := int(floor(world_y / TILE_PX))
	return is_blocked(col, row)


func is_blocked(col: int, row: int) -> bool:
	if col < 0 or row < 0 or col >= width or row >= height:
		return true
	var tile_num := tile_at(col, row, 0)
	if tile_num == 1 or tile_num == 2:
		return true
	if layers.size() >= 2:
		var deco := tile_at(col, row, 1)
		if BLOCKED_DECOR.has(deco):
			return true
	return false


func pixel_width() -> float:
	return width * TILE_PX


func pixel_height() -> float:
	return height * TILE_PX


## Draws every base-layer tile intersecting the camera rect.
func draw_base(canvas: CanvasItem, cam: Rect2) -> void:
	if layers.is_empty():
		return
	_draw_layer(canvas, cam, layers[0], false)


## Decoration layer, split into rows behind / in front of an entity Y.
func draw_deco_behind(canvas: CanvasItem, cam: Rect2, before_y: float) -> void:
	if layers.size() < 2:
		return
	_draw_deco(canvas, cam, layers[1], before_y, true)


func draw_deco_front(canvas: CanvasItem, cam: Rect2, after_y: float) -> void:
	if layers.size() < 2:
		return
	_draw_deco(canvas, cam, layers[1], after_y, false)


func _draw_deco(canvas: CanvasItem, cam: Rect2, cells: PackedInt32Array, split_y: float, behind: bool) -> void:
	var row_start := maxi(0, int(floor(cam.position.y / TILE_PX)))
	var row_end := mini(height - 1, int(ceil(cam.end.y / TILE_PX)))
	var col_start := maxi(0, int(floor(cam.position.x / TILE_PX)))
	var col_end := mini(width - 1, int(ceil(cam.end.x / TILE_PX)))
	for row in range(row_start, row_end + 1):
		var tile_bottom := (row + 1) * TILE_PX
		var row_behind := tile_bottom <= split_y
		if row_behind != behind:
			continue
		for col in range(col_start, col_end + 1):
			var n := cells[row * width + col]
			if n == 0:
				continue
			_draw_tile(canvas, n, col, row)


func _draw_layer(canvas: CanvasItem, cam: Rect2, cells: PackedInt32Array, skip_zero: bool) -> void:
	var row_start := maxi(0, int(floor(cam.position.y / TILE_PX)))
	var row_end := mini(height - 1, int(ceil(cam.end.y / TILE_PX)))
	var col_start := maxi(0, int(floor(cam.position.x / TILE_PX)))
	var col_end := mini(width - 1, int(ceil(cam.end.x / TILE_PX)))
	for row in range(row_start, row_end + 1):
		for col in range(col_start, col_end + 1):
			var n := cells[row * width + col]
			if skip_zero and n == 0:
				continue
			_draw_tile(canvas, n, col, row)


func _draw_tile(canvas: CanvasItem, n: int, col: int, row: int) -> void:
	if n < 0 or n >= tiles.size():
		return
	var tex: Texture2D = tiles[n]
	if tex == null:
		return
	canvas.draw_texture_rect(tex, Rect2(col * TILE_PX, row * TILE_PX, TILE_PX, TILE_PX), false)

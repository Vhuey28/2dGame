class_name CampaignScreen
extends Control
## Campaign world-map screen: terrain, settlements, roads, armies and caravans,
## plus the tabbed campaign panels and settlement/market/contract overlays.

signal exit_requested
signal tactical_battle_requested(context: Dictionary)

const W := 768.0
const H := 576.0
const MAP_RECT := Rect2(8, 48, 752, 292)
const TAB_BAR_RECT := Rect2(0, 344, 768, 22)
const PANEL_RECT := Rect2(8, 378, 752, 190)
const TERRAIN_PIXELS_PER_CELL := 24
const PROFILE_EMA_WEIGHT := 0.12
const CONTEXT_RECT := Rect2(430, 60, 326, 282)
const GOLD := Color("e1be69")
const PARCHMENT := Color("e8e8e0")
const MUTED := Color("aab4bc")
const INK := Color("0c1218")
const PANEL_FILL := Color(0.035, 0.06, 0.08, 0.94)
const PANEL_BORDER := Color("705b3c")
const TERRAIN_COLOURS := [
	Color("4f6b3d"), Color("2f4a30"), Color("5a5a3c"), Color("555555"),
	Color("2b4a63"), Color("3f5548"),
]
const TAB_NAMES := ["OVERVIEW", "PARTY", "INVENTORY", "CONTRACTS", "KINGDOM",
	"WAR", "FIEFS", "ECONOMY", "CRIME", "CODEX"]

var game: Node = null
var world: CampaignWorld
var camera_pos := Vector2(520, 320)
var zoom: float = 1.0
var speed: int = 1
var paused: bool = false
var active_tab: String = "OVERVIEW"
var selected_settlement_id: int = 0
var selected_army_id: int = 0
var selected_caravan_id: int = 0
var selected_person_id: int = 0
var context: String = ""
var market_good: String = "grain"
var market_qty: int = 1
var help_open: bool = false
var toast: String = ""
var toast_ticks: float = 0.0
var save_path: String = "user://campaign.ccq"

var _buttons: Array = []
var _hover: String = ""
var _dragging: bool = false
var _drag_last := Vector2.ZERO
var _drag_distance: float = 0.0
var _font: Font = ThemeDB.fallback_font
var _title_font: Font
var _time: float = 0.0
var _last_messages: Dictionary = {}
var _encounter_army_id: int = 0
var _terrain_texture: ImageTexture
var _terrain_cache_world: CampaignWorld
var _terrain_cache_cols: int = 0
var _terrain_cache_rows: int = 0
var _terrain_cache_cell_count: int = 0
var _profiling_enabled: bool = false
var _profile_sample_count: int = 0
var _profile_map_sample_count: int = 0
var _profile_panels_sample_count: int = 0
var _profile_draw_sample_count: int = 0
var _profile_avg_frame_ms: float = 0.0
var _profile_avg_update_ms: float = 0.0
var _profile_avg_map_ms: float = 0.0
var _profile_avg_panels_ms: float = 0.0
var _profile_avg_draw_ms: float = 0.0


func setup(p_world: CampaignWorld) -> void:
	world = p_world
	var p := world.player
	camera_pos = Vector2(float(p["x"]), float(p["y"]))
	selected_settlement_id = int(p["settlement_id"])
	active_tab = "OVERVIEW"
	context = ""
	_clamp_camera()
	_invalidate_terrain_cache()
	_ensure_terrain_cache()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Georgia", "Palatino", "Times New Roman", "Serif"])
	serif.font_weight = 700
	_title_font = serif
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	if world == null:
		return
	var update_started_us: int = 0
	if _profiling_enabled:
		update_started_us = Time.get_ticks_usec()
	if not paused:
		world.update(delta, speed)
		_check_encounters()
	if _profiling_enabled:
		var update_ms := float(Time.get_ticks_usec() - update_started_us) / 1000.0
		var frame_ms := delta * 1000.0
		_profile_avg_update_ms = _profile_average(_profile_avg_update_ms, update_ms)
		_profile_avg_frame_ms = _profile_average(_profile_avg_frame_ms, frame_ms)
		_profile_sample_count += 1
	if toast_ticks > 0.0:
		toast_ticks -= delta
		if toast_ticks <= 0.0:
			toast = ""
	_time += delta
	queue_redraw()


func _new_messages() -> void:
	for m in world.messages:
		var id := int(m["id"])
		if not _last_messages.has(id):
			_last_messages[id] = true
			toast = String(m["text"])
			toast_ticks = 4.0


func _toggle_profiling() -> void:
	_profiling_enabled = not _profiling_enabled
	_profile_sample_count = 0
	_profile_map_sample_count = 0
	_profile_panels_sample_count = 0
	_profile_draw_sample_count = 0
	_profile_avg_frame_ms = 0.0
	_profile_avg_update_ms = 0.0
	_profile_avg_map_ms = 0.0
	_profile_avg_panels_ms = 0.0
	_profile_avg_draw_ms = 0.0
	queue_redraw()


func _profile_average(previous: float, sample: float, sample_count: int = -1) -> float:
	if sample_count < 0:
		sample_count = _profile_sample_count
	if sample_count == 0:
		return sample
	return lerpf(previous, sample, PROFILE_EMA_WEIGHT)


func _draw_profiler() -> void:
	var rect := Rect2(MAP_RECT.position + Vector2(8, MAP_RECT.size.y - 72), Vector2(236, 64))
	draw_rect(rect, Color(0.015, 0.025, 0.035, 0.92), true)
	draw_rect(rect, Color(0.7, 0.58, 0.32, 0.9), false, 1.0)
	draw_string(_font, rect.position + Vector2(8, 12), "PERFORMANCE · F10 TO CLOSE",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 8, GOLD)
	var fps := 1000.0 / maxf(0.01, _profile_avg_frame_ms)
	draw_string(_font, rect.position + Vector2(8, 27), "Frame %.2f ms · %.1f FPS" % [
		_profile_avg_frame_ms, fps], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, PARCHMENT)
	draw_string(_font, rect.position + Vector2(8, 41), "World %.3f ms · Map %.3f ms" % [
		_profile_avg_update_ms, _profile_avg_map_ms], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, MUTED)
	draw_string(_font, rect.position + Vector2(8, 54), "Panels %.3f · Total %.3f ms" % [
		_profile_avg_panels_ms, _profile_avg_draw_ms], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, MUTED)


# ===========================================================================
#  MAP TRANSFORMS
# ===========================================================================

func _base_scale() -> float:
	return minf(MAP_RECT.size.x / world.bounds.size.x, MAP_RECT.size.y / world.bounds.size.y) * zoom


func _w2s(point: Vector2) -> Vector2:
	return MAP_RECT.get_center() + (point - camera_pos) * _base_scale()


func _s2w(point: Vector2) -> Vector2:
	return camera_pos + (point - MAP_RECT.get_center()) / maxf(0.01, _base_scale())


func _clamp_camera() -> void:
	var half := MAP_RECT.size / (2.0 * _base_scale())
	camera_pos.x = clampf(camera_pos.x, world.bounds.position.x + half.x * 0.25,
		world.bounds.end.x - half.x * 0.25)
	camera_pos.y = clampf(camera_pos.y, world.bounds.position.y + half.y * 0.25,
		world.bounds.end.y - half.y * 0.25)


func _settlement_screen(s: Dictionary) -> Vector2:
	return _w2s(Vector2(float(s["x"]), float(s["y"])))


func _player_pos() -> Vector2:
	return Vector2(float(world.player["x"]), float(world.player["y"]))


# Terrain does not change during a campaign; rebuild only when the world is replaced.
func _invalidate_terrain_cache() -> void:
	_terrain_texture = null
	_terrain_cache_world = null
	_terrain_cache_cols = 0
	_terrain_cache_rows = 0
	_terrain_cache_cell_count = 0


func _ensure_terrain_cache() -> bool:
	if world == null or world.terrain_cols <= 0 or world.terrain_rows <= 0:
		return false
	if _terrain_texture != null and _terrain_cache_world == world \
			and _terrain_cache_cols == world.terrain_cols \
			and _terrain_cache_rows == world.terrain_rows \
			and _terrain_cache_cell_count == world.terrain.size():
		return true
	var cols := world.terrain_cols
	var rows := world.terrain_rows
	var image := Image.create(cols * TERRAIN_PIXELS_PER_CELL,
		rows * TERRAIN_PIXELS_PER_CELL, true, Image.FORMAT_RGBA8)
	if image.is_empty():
		return false
	for row in range(rows):
		for col in range(cols):
			var terrain_index := row * cols + col
			var terrain_type := CampaignWorld.TERRAIN_PLAINS
			if terrain_index < world.terrain.size():
				terrain_type = int(world.terrain[terrain_index])
			terrain_type = clampi(terrain_type, 0, TERRAIN_COLOURS.size() - 1)
			var cell_colour: Color = TERRAIN_COLOURS[terrain_type]
			var shade := 0.94 + 0.06 * sin(float(row * 31 + col * 17))
			cell_colour = cell_colour.darkened(1.0 - shade)
			var cell_origin := Vector2i(col * TERRAIN_PIXELS_PER_CELL,
				row * TERRAIN_PIXELS_PER_CELL)
			image.fill_rect(Rect2i(cell_origin,
				Vector2i(TERRAIN_PIXELS_PER_CELL, TERRAIN_PIXELS_PER_CELL)), cell_colour)
			if terrain_type != CampaignWorld.TERRAIN_FOREST \
					and terrain_type != CampaignWorld.TERRAIN_MOUNTAINS:
				continue
			for pixel_y in range(TERRAIN_PIXELS_PER_CELL):
				var normalized_y := (float(pixel_y) + 0.5) / float(TERRAIN_PIXELS_PER_CELL)
				var mountain_left := 0.5
				var mountain_right := 0.5
				var mountain_row_visible := false
				if terrain_type == CampaignWorld.TERRAIN_MOUNTAINS \
						and normalized_y >= 0.18 and normalized_y <= 0.8:
					var mountain_progress := (normalized_y - 0.18) / 0.62
					mountain_left = 0.5 - mountain_progress * 0.35
					mountain_right = 0.5 + mountain_progress * 0.35
					mountain_row_visible = true
				for pixel_x in range(TERRAIN_PIXELS_PER_CELL):
					var normalized_x := (float(pixel_x) + 0.5) / float(TERRAIN_PIXELS_PER_CELL)
					var overlay := false
					var overlay_colour := Color(0.12, 0.22, 0.12)
					var overlay_strength := 0.8
					if terrain_type == CampaignWorld.TERRAIN_FOREST:
						var dx := normalized_x - 0.5
						var dy := normalized_y - 0.5
						overlay = dx * dx + dy * dy <= 0.16 * 0.16
					else:
						overlay = mountain_row_visible and normalized_x >= mountain_left \
							and normalized_x <= mountain_right
						overlay_colour = Color(0.32, 0.32, 0.34)
						overlay_strength = 0.9
				if overlay:
					image.set_pixel(cell_origin.x + pixel_x, cell_origin.y + pixel_y,
						cell_colour.lerp(overlay_colour, overlay_strength))
	image.generate_mipmaps()
	_terrain_texture = ImageTexture.create_from_image(image)
	_terrain_cache_world = world
	_terrain_cache_cols = cols
	_terrain_cache_rows = rows
	_terrain_cache_cell_count = world.terrain.size()
	return _terrain_texture != null


func _draw_cached_terrain() -> void:
	if not _ensure_terrain_cache():
		return
	var scale := _base_scale()
	var terrain_screen_rect := Rect2(_w2s(world.bounds.position), world.bounds.size * scale)
	var visible_rect := terrain_screen_rect.intersection(MAP_RECT)
	if visible_rect.size.x <= 0.0 or visible_rect.size.y <= 0.0:
		return
	var texture_size := Vector2(_terrain_texture.get_size())
	var source_scale := texture_size / terrain_screen_rect.size
	var source_rect := Rect2((visible_rect.position - terrain_screen_rect.position) * source_scale,
		visible_rect.size * source_scale)
	draw_texture_rect_region(_terrain_texture, visible_rect, source_rect, Color.WHITE)


func _pending_simulation_minutes() -> float:
	if paused or world == null:
		return 0.0
	return clampf(float(world._accumulator), 0.0, 1.0)


func _fractional_hour() -> float:
	if paused or world == null:
		return 0.0
	var minute_in_hour := float(world.minute % CampaignWorld.MINUTES_PER_HOUR)
	return (minute_in_hour + _pending_simulation_minutes()) / float(CampaignWorld.MINUTES_PER_HOUR)


func _visual_player_position() -> Vector2:
	var position := _player_pos()
	if paused or not bool(world.player.get("traveling", false)):
		return position
	var route: Array = world.player.get("travel_route", [])
	var index := int(world.player.get("travel_index", 0))
	if route.size() < 2 or index < 0 or index >= route.size() - 1:
		return position
	var a_id := int(route[index])
	var b_id := int(route[index + 1])
	var destination := position
	var distance := 0.0
	var road: Dictionary = {}
	if b_id < 0:
		destination = Vector2(float(world.player.get("travel_target_x", position.x)),
			float(world.player.get("travel_target_y", position.y)))
		distance = position.distance_to(destination)
	else:
		if not world.settlements.has(a_id) or not world.settlements.has(b_id):
			return position
		var a: Dictionary = world.settlements[a_id]
		var b: Dictionary = world.settlements[b_id]
		position = Vector2(float(a["x"]), float(a["y"]))
		destination = Vector2(float(b["x"]), float(b["y"]))
		distance = position.distance_to(destination)
		road = world.road_between(a_id, b_id)
		if not road.is_empty() and bool(road.get("blocked", false)):
			return _player_pos()
	var progress := float(world.player.get("travel_progress", 0.0))
	var step := world.travel_speed_per_hour() * 0.1 * _pending_simulation_minutes() \
		/ maxf(1.0, distance)
	if b_id >= 0 and not road.is_empty():
		step *= 1.0 - float(road.get("danger", 0.0)) * 0.35
	var visual_progress := progress + step
	if visual_progress >= 1.0:
		return destination
	return position.lerp(destination, clampf(visual_progress, 0.0, 1.0))


func _visual_army_position(army: Dictionary) -> Vector2:
	var position := Vector2(float(army.get("x", 0.0)), float(army.get("y", 0.0)))
	var army_id := int(army.get("id", 0))
	if army_id == int(world.player.get("commanded_army_id", 0)) \
			and bool(world.player.get("traveling", false)):
		return _visual_player_position()
	if bool(army.get("garrison", false)) or bool(army.get("player_commanded", false)) \
			or bool(army.get("routed", false)) or int(army.get("soldiers", 0)) <= 0:
		return position
	var route: Array = army.get("route", [])
	var index := int(army.get("route_index", 0))
	if route.size() < 2 or index < 0 or index >= route.size() - 1:
		return position
	var a_id := int(route[index])
	var b_id := int(route[index + 1])
	if not world.settlements.has(a_id) or not world.settlements.has(b_id):
		return position
	var a: Dictionary = world.settlements[a_id]
	var b: Dictionary = world.settlements[b_id]
	var a_pos := Vector2(float(a["x"]), float(a["y"]))
	var b_pos := Vector2(float(b["x"]), float(b["y"]))
	var distance := a_pos.distance_to(b_pos)
	var speed := 42.0 * (0.7 + float(army.get("morale", 0.5)) * 0.4) \
		/ maxf(1.0, float(army.get("soldiers", 0)) / 120.0)
	var progress := float(army.get("progress", 0.0)) \
		+ speed / maxf(24.0, distance) * _fractional_hour()
	return a_pos.lerp(b_pos, clampf(progress, 0.0, 1.0))


func _visual_caravan_position(caravan: Dictionary) -> Vector2:
	var position := Vector2(float(caravan.get("x", 0.0)), float(caravan.get("y", 0.0)))
	if String(caravan.get("state", "")) == "BLOCKED":
		return position
	var route: Array = caravan.get("route", [])
	var index := int(caravan.get("route_index", 0))
	if route.size() < 2 or index < 0 or index >= route.size() - 1:
		return position
	var a_id := int(route[index])
	var b_id := int(route[index + 1])
	if not world.settlements.has(a_id) or not world.settlements.has(b_id):
		return position
	var road: Dictionary = world.road_between(a_id, b_id)
	if not road.is_empty() and bool(road.get("blocked", false)):
		return position
	var a: Dictionary = world.settlements[a_id]
	var b: Dictionary = world.settlements[b_id]
	var a_pos := Vector2(float(a["x"]), float(a["y"]))
	var b_pos := Vector2(float(b["x"]), float(b["y"]))
	var distance := a_pos.distance_to(b_pos)
	var progress := float(caravan.get("progress", 0.0)) \
		+ 28.0 * _fractional_hour() / maxf(30.0, distance)
	return a_pos.lerp(b_pos, clampf(progress, 0.0, 1.0))


func _clip_line_to_map(start: Vector2, finish: Vector2) -> PackedVector2Array:
	var rect := MAP_RECT.grow(-1.0)
	var delta := finish - start
	var t_min := 0.0
	var t_max := 1.0
	var p_values := [-delta.x, delta.x, -delta.y, delta.y]
	var q_values := [start.x - rect.position.x, rect.end.x - start.x,
		start.y - rect.position.y, rect.end.y - start.y]
	for index in range(4):
		var p := float(p_values[index])
		var q := float(q_values[index])
		if is_zero_approx(p):
			if q < 0.0:
				return PackedVector2Array()
			continue
		var ratio := q / p
		if p < 0.0:
			t_min = maxf(t_min, ratio)
		else:
			t_max = minf(t_max, ratio)
		if t_min > t_max:
			return PackedVector2Array()
	return PackedVector2Array([start + delta * t_min, start + delta * t_max])


func _rect_inside_map(rect: Rect2) -> bool:
	return rect.position.x >= MAP_RECT.position.x and rect.position.y >= MAP_RECT.position.y \
		and rect.end.x <= MAP_RECT.end.x and rect.end.y <= MAP_RECT.end.y


# ===========================================================================
#  INPUT
# ===========================================================================

func _gui_input(event: InputEvent) -> void:
	if world == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(mb.position, 1.12)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(mb.position, 1.0 / 1.12)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_drag_last = mb.position
				_drag_distance = 0.0
				_dragging = not MAP_RECT.has_point(mb.position) or _hit_button(mb.position).is_empty()
				if not _dragging:
					pass
				var hit := _hit_button(mb.position)
				if not hit.is_empty():
					_on_button(String(hit["id"]), hit.get("data", null))
					get_viewport().set_input_as_handled()
					return
			else:
				if _dragging and _drag_distance < 5.0 and MAP_RECT.has_point(mb.position) \
						and not (context != "" and CONTEXT_RECT.has_point(mb.position)):
					_click_map(mb.position)
				_dragging = false
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if context != "":
				_close_context()
			else:
				selected_army_id = 0
				selected_caravan_id = 0
				selected_person_id = 0
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_hover = ""
		var hit := _hit_button(mm.position)
		if not hit.is_empty():
			_hover = String(hit["id"])
		if _dragging:
			var delta := mm.position - _drag_last
			_drag_last = mm.position
			_drag_distance += delta.length()
			camera_pos -= delta / maxf(0.01, _base_scale())
			_clamp_camera()
		else:
			_update_hover(mm.position)
	elif event is InputEventPanGesture:
		var pg := event as InputEventPanGesture
		camera_pos += pg.delta * 12.0 / maxf(0.01, _base_scale())
		_clamp_camera()
	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		_zoom_at(mg.position, mg.factor)


func _zoom_at(pos: Vector2, factor: float) -> void:
	var before := _s2w(pos)
	zoom = clampf(zoom * factor, 0.7, 4.0)
	var after := _s2w(pos)
	camera_pos += before - after
	_clamp_camera()


func _unhandled_input(event: InputEvent) -> void:
	if world == null or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := event as InputEventKey
	match key.keycode:
		KEY_ESCAPE:
			if help_open:
				help_open = false
			elif context != "":
				_close_context()
			else:
				exit_requested.emit()
			get_viewport().set_input_as_handled()
		KEY_TAB:
			_cycle_tab(1 if not key.shift_pressed else -1)
			get_viewport().set_input_as_handled()
		KEY_H:
			help_open = not help_open
			get_viewport().set_input_as_handled()
		KEY_SPACE:
			paused = not paused
			get_viewport().set_input_as_handled()
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			speed = clampi(speed * 2, 1, 8)
			paused = false
		KEY_MINUS, KEY_KP_SUBTRACT:
			speed = maxi(1, speed / 2)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0:
			var idx := key.keycode - KEY_1
			if key.keycode == KEY_0:
				idx = 9
			if idx < TAB_NAMES.size():
				active_tab = TAB_NAMES[idx]
		KEY_A, KEY_LEFT:
			camera_pos.x -= 24.0 / zoom
			_clamp_camera()
		KEY_D, KEY_RIGHT:
			camera_pos.x += 24.0 / zoom
			_clamp_camera()
		KEY_W, KEY_UP:
			camera_pos.y -= 24.0 / zoom
			_clamp_camera()
		KEY_S, KEY_DOWN:
			camera_pos.y += 24.0 / zoom
			_clamp_camera()
		KEY_F5:
			_save_game()
		KEY_F9:
			_load_game()
		KEY_F10:
			_toggle_profiling()
		KEY_F:
			_focus_player()
		KEY_ENTER, KEY_KP_ENTER:
			if selected_settlement_id != 0:
				_context_for_settlement(selected_settlement_id)
		KEY_T:
			if selected_settlement_id != 0:
				_travel_to(selected_settlement_id)
		_:
			return
	get_viewport().set_input_as_handled()


func _cycle_tab(delta: int) -> void:
	var idx := TAB_NAMES.find(active_tab)
	idx = wrapi(idx + delta, 0, TAB_NAMES.size())
	active_tab = TAB_NAMES[idx]


func _focus_player() -> void:
	camera_pos = _player_pos()
	_clamp_camera()


func _update_hover(pos: Vector2) -> void:
	if not MAP_RECT.has_point(pos):
		return
	for sid in world.settlements:
		var s: Dictionary = world.settlements[sid]
		if _settlement_screen(s).distance_to(pos) < 13.0:
			_hover = "settlement_%d" % int(sid)
			return
	for aid in world.armies:
		var a: Dictionary = world.armies[aid]
		if bool(a["garrison"]):
			continue
		if _w2s(Vector2(float(a["x"]), float(a["y"]))).distance_to(pos) < 11.0:
			_hover = "army_%d" % int(aid)
			return
	if _w2s(_player_pos()).distance_to(pos) < 11.0:
		_hover = "player"


func _hit_button(pos: Vector2) -> Dictionary:
	for i in range(_buttons.size() - 1, -1, -1):
		var b: Dictionary = _buttons[i]
		if (b["rect"] as Rect2).has_point(pos):
			return b
	return {}


func _button(rect: Rect2, label: String, id: String, data: Variant = null, enabled: bool = true,
		size: int = 11, accent: bool = false) -> void:
	var hovered := _hover == id
	var fill := Color(0.1, 0.15, 0.19, 0.96)
	var border := Color(0.42, 0.36, 0.25, 0.85)
	if accent:
		fill = Color(0.24, 0.2, 0.1, 0.98)
		border = GOLD
	if hovered and enabled:
		fill = Color(0.2, 0.28, 0.33, 1.0)
		border = GOLD
	if not enabled:
		fill = Color(0.08, 0.09, 0.1, 0.8)
		border = Color(0.25, 0.25, 0.25, 0.6)
	_panel(rect, fill, border, 5, 1)
	var col := PARCHMENT if enabled else Color(0.45, 0.47, 0.48)
	draw_string(_font, Vector2(rect.position.x + (rect.size.x - _tw(label, size)) * 0.5,
		rect.position.y + rect.size.y * 0.5 + size * 0.36), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	if enabled:
		_buttons.append({"id": id, "rect": rect, "data": data})


func _click_map(pos: Vector2) -> void:
	var clicked_settlement := 0
	for sid in world.settlements:
		var s: Dictionary = world.settlements[sid]
		if _settlement_screen(s).distance_to(pos) < 14.0:
			clicked_settlement = int(sid)
			break
	if clicked_settlement != 0:
		selected_settlement_id = clicked_settlement
		selected_army_id = 0
		selected_caravan_id = 0
		context = "settlement"
		return
	for aid in world.armies:
		var a: Dictionary = world.armies[aid]
		if bool(a["garrison"]):
			continue
		if _w2s(Vector2(float(a["x"]), float(a["y"]))).distance_to(pos) < 12.0:
			selected_army_id = int(aid)
			selected_caravan_id = 0
			context = "army"
			return
	for cid in world.caravans:
		var c: Dictionary = world.caravans[cid]
		if _w2s(Vector2(float(c["x"]), float(c["y"]))).distance_to(pos) < 9.0:
			selected_caravan_id = int(cid)
			context = "caravan"
			return
	if _w2s(_player_pos()).distance_to(pos) < 12.0:
		context = ""
		return
	# Cross-country move on empty map.
	if bool(world.player["traveling"]):
		world.cancel_travel()
	var target := _s2w(pos)
	world.begin_cross_country_to(target.x, target.y)
	context = ""


# ===========================================================================
#  ACTIONS
# ===========================================================================

func _on_button(id: String, data: Variant) -> void:
	if id.begins_with("tab_"):
		active_tab = id.substr(4)
		return
	if id.begins_with("settlement_"):
		selected_settlement_id = int(id.substr(11))
		context = "settlement"
		return
	if id.begins_with("army_"):
		selected_army_id = int(id.substr(5))
		context = "army"
		return
	if id.begins_with("caravan_"):
		selected_caravan_id = int(id.substr(8))
		context = "caravan"
		return
	match id:
		"speed_0":
			paused = true
		"speed_1":
			speed = 1
			paused = false
		"speed_2":
			speed = 2
			paused = false
		"speed_4":
			speed = 4
			paused = false
		"speed_8":
			speed = 8
			paused = false
		"help":
			help_open = true
		"exit":
			exit_requested.emit()
		"save":
			_save_game()
		"load":
			_load_game()
		"close_context":
			_close_context()
		"enter_settlement":
			_context_for_settlement(selected_settlement_id)
		"travel":
			if data != null:
				selected_settlement_id = int(data)
			_travel_to(selected_settlement_id)
		"market":
			if _require_at_settlement():
				context = "market"
		"notice":
			if _require_at_settlement():
				context = "notice"
		"people":
			if _require_at_settlement():
				context = "people"
		"inn":
			if _require_at_settlement():
				var r := world.rest_at_inn(8)
				_flash(String(r["message"]))
		"camp":
			var r := world.make_camp()
			_flash(String(r["message"]))
		"focus":
			_focus_player()
		"trade_good":
			if data != null:
				market_good = String(data)
		"market_buy":
			var r := world.buy_good(int(world.player["settlement_id"]), market_good, market_qty)
			_flash(String(r["message"]))
		"market_sell":
			var r := world.sell_good(int(world.player["settlement_id"]), market_good, market_qty)
			_flash(String(r["message"]))
		"qty_1":
			market_qty = 1
		"qty_5":
			market_qty = 5
		"qty_10":
			market_qty = 10
		"qty_max":
			market_qty = mini(99, world.affordable_quantity(int(world.player["settlement_id"]), market_good, int(world.player["coins"])))
			if market_qty < 1:
				market_qty = 1
		"accept_contract":
			if data != null:
				var r := world.accept_contract(int(data))
				_flash(String(r["message"]))
		"abandon_contract":
			if data != null:
				var c: Dictionary = world.contracts.get(int(data), {})
				if not c.is_empty() and String(c["status"]) == "ACTIVE":
					c["status"] = "FAILED"
					world.player["contracts"].erase(int(data))
					_flash("Contract abandoned.")
		"recruit":
			if data != null:
				var r := world.recruit_companion(int(data))
				_flash(String(r["message"]))
		"talk":
			if data != null:
				var p: Dictionary = world.people.get(int(data), {})
				if not p.is_empty():
					_flash("%s: \"%s\"" % [p["name"], _person_line(p)])
		"dismiss":
			if data != null:
				var r := world.dismiss_companion(int(data))
				_flash(String(r["message"]))
		"join_realm":
			if data != null:
				var r := world.join_kingdom(int(data), "MERCENARY")
				_flash(String(r["message"]))
		"leave_realm":
			var r := world.leave_kingdom()
			_flash(String(r["message"]))
		"raise_company":
			var r := world.raise_company(40)
			_flash(String(r["message"]))
		"relinquish":
			var r := world.relinquish_command()
			_flash(String(r["message"]))
		"add_law":
			if data != null:
				var realm := world.player_realm()
				if not realm.is_empty():
					var law: String = String(data)
					var level := int(realm["laws"].get(law, 1))
					realm["laws"][law] = clampi(level + 1, 0, 3)
					_flash("%s policy raised." % law.capitalize())
		"sub_law":
			if data != null:
				var realm := world.player_realm()
				if not realm.is_empty():
					var law: String = String(data)
					var level := int(realm["laws"].get(law, 1))
					realm["laws"][law] = clampi(level - 1, 0, 3)
					_flash("%s policy lowered." % law.capitalize())
		"declare_war":
			if data != null:
				var r := world.player_declare_war(int(data), "Conquest")
				_flash(String(r["message"]))
		"make_peace":
			if data != null:
				var r := world.make_peace(int(data))
				_flash(String(r["message"]))
		"army_order":
			if data is Dictionary:
				var r := world.issue_army_order(int(data.get("dest", 0)), String(data.get("order", "Patrol")))
				_flash(String(r["message"]))
		"engage":
			if data != null:
				paused = false
				_auto_resolve_battle(int(data))
		"fight_battle":
			if data != null:
				paused = false
				_start_tactical_battle(int(data))
		"take_command":
			if data != null:
				var r := world.take_command_of_army(int(data))
				_flash(String(r["message"]))
		"avoid":
			_encounter_army_id = 0
			context = ""
			paused = false
		"pay_ransom":
			var r := world.pay_ransom()
			_flash(String(r["message"]))
		"close_help":
			help_open = false
		"buy_1":
			pass


func _flash(text: String) -> void:
	toast = text
	toast_ticks = 3.2


func _close_context() -> void:
	if context == "encounter":
		_encounter_army_id = 0
		paused = false
	context = ""


func _person_line(p: Dictionary) -> String:
	var role := String(p.get("companion_role", ""))
	if role != "":
		return "%s, %s. %s" % [String(p.get("companion_trait", "Steady")).to_lower(), role.to_lower(),
			String(p.get("last_memory", "Looking for work."))]
	var title := String(p.get("title", p.get("type", "Citizen")))
	return "%s. %s" % [title, String(p.get("goal", "Making ends meet."))]


func _short_activity(person: Dictionary) -> String:
	var activity := world.person_activity(person)
	if activity.begins_with("Working at"):
		return "Working"
	if activity.begins_with("Travelling"):
		return "Travelling"
	if activity.begins_with("Trading"):
		return "At market"
	if activity.begins_with("Commanding"):
		return "On duty"
	if activity.begins_with("Holding"):
		return "At court"
	if activity.length() > 18:
		return activity.substr(0, 17) + "…"
	return activity


func _require_at_settlement() -> bool:
	if bool(world.player["traveling"]) or not bool(world.player["at_settlement"]):
		_flash("You must be inside a settlement.")
		return false
	return true


func _context_for_settlement(settlement_id: int) -> void:
	if settlement_id == 0:
		return
	if int(world.player["settlement_id"]) == settlement_id and bool(world.player["at_settlement"]):
		context = "settlement"
	elif bool(world.player["traveling"]):
		_flash("You are already travelling.")
	else:
		_travel_to(settlement_id)


func _travel_to(settlement_id: int) -> void:
	var r := world.begin_travel_to(settlement_id)
	_flash(String(r["message"]))
	context = ""
	if bool(r.get("ok", false)):
		selected_settlement_id = settlement_id


func _save_game() -> void:
	var data := world.save_dict()
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		_flash("Could not write the campaign save.")
		return
	file.store_string(JSON.stringify(data))
	file.close()
	_flash("Campaign saved.")


func _load_game() -> void:
	if not FileAccess.file_exists(save_path):
		_flash("No campaign save found.")
		return
	var file := FileAccess.open(save_path, FileAccess.READ)
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		_flash("Campaign save is corrupt.")
		return
	world = CampaignWorld.from_save_dict(parsed)
	_invalidate_terrain_cache()
	_ensure_terrain_cache()
	if game != null:
		game.campaign_world = world
	_last_messages.clear()
	_encounter_army_id = 0
	context = ""
	camera_pos = _player_pos()
	_clamp_camera()
	_flash("Campaign loaded.")


# ===========================================================================
#  ENCOUNTERS / BATTLES
# ===========================================================================

func _check_encounters() -> void:
	if _encounter_army_id != 0:
		return
	if not bool(world.player["traveling"]) and int(world.player["commanded_army_id"]) == 0:
		return
	var army := _hostile_army_near_player()
	if army.is_empty():
		return
	if int(army["soldiers"]) <= 0 or bool(army["garrison"]):
		return
	_encounter_army_id = int(army["id"])
	context = "encounter"
	paused = true


func _hostile_army_near_player() -> Dictionary:
	var realm_id := int(world.player["affiliated_realm_id"])
	var radius := 28.0
	if realm_id == 0:
		return {}
	var position := _player_pos()
	var best := {}
	var best_dist := radius
	for aid in world.armies:
		var army: Dictionary = world.armies[aid]
		if bool(army["garrison"]) or int(army["soldiers"]) <= 0:
			continue
		if int(army["realm_id"]) == realm_id:
			continue
		if not world.is_at_war(realm_id, int(army["realm_id"])):
			continue
		var dist := Vector2(float(army["x"]), float(army["y"])).distance_to(position)
		if dist < best_dist:
			best_dist = dist
			best = army
	return best


func _auto_resolve_battle(army_id: int) -> void:
	var army: Dictionary = world.armies.get(army_id, {})
	if army.is_empty():
		_encounter_army_id = 0
		context = ""
		return
	var mine := world.party_power()
	var commanded := int(world.player["commanded_army_id"])
	if commanded != 0 and world.armies.has(commanded):
		mine += int(world.armies[commanded]["soldiers"])
	var theirs := int(army["soldiers"]) * (0.6 + float(army["morale"]) * 0.6)
	var roll := world.rng.randf_range(0.75, 1.3)
	var win := float(mine) * roll >= float(theirs)
	var report := ""
	if win:
		var losses := maxi(1, int(float(army["soldiers"]) * 0.55))
		army["soldiers"] = maxi(0, int(army["soldiers"]) - losses)
		army["morale"] = clampf(float(army["morale"]) - 0.3, 0.0, 1.0)
		var loot := int(army["soldiers"]) * 2 + 15
		world.player["coins"] = int(world.player["coins"]) + loot
		world.award_battle_reputation(3)
		report = "You win the field, scatter %d soldiers and take %d coins." % [losses, loot]
		if int(army["soldiers"]) <= 8:
			world.armies.erase(army_id)
			report = "You break the enemy host. It disbands."
	else:
		var losses := maxi(1, mine / 4)
		if commanded != 0 and world.armies.has(commanded):
			var my_army: Dictionary = world.armies[commanded]
			my_army["soldiers"] = maxi(0, int(my_army["soldiers"]) - losses)
		world.resolve_player_defeat(int(army["realm_id"]))
		report = "You are driven from the field."
	world._post("SUCCESS" if win else "ERROR", report)
	_flash(report)
	_encounter_army_id = 0
	context = ""


func _start_tactical_battle(army_id: int) -> void:
	var army: Dictionary = world.armies.get(army_id, {})
	if army.is_empty():
		return
	var commanded: Dictionary = world.armies.get(int(world.player["commanded_army_id"]), {})
	var context_data := {
		"enemy_army_id": army_id,
		"enemy_realm": int(army["realm_id"]),
		"enemy_soldiers": int(army["soldiers"]),
		"enemy_name": String(army["name"]),
		"player_realm": int(world.player["affiliated_realm_id"]),
		"player_soldiers": int(commanded.get("soldiers", 0)),
	}
	_encounter_army_id = 0
	context = ""
	world._post("OBJECTIVE", "Battle joined against the %s!" % String(army["name"]))
	tactical_battle_requested.emit(context_data)


func record_tactical_result(context_data: Dictionary, victory: bool) -> void:
	var army_id := int(context_data.get("enemy_army_id", 0))
	if world.armies.has(army_id):
		var army: Dictionary = world.armies[army_id]
		if victory:
			army["soldiers"] = maxi(0, int(army["soldiers"]) - int(army["soldiers"]) / 2)
			var loot := int(army["soldiers"]) * 2 + 20
			world.player["coins"] = int(world.player["coins"]) + loot
			world.award_battle_reputation(4)
			world._post("SUCCESS", "Victory in the field! You take %d coins." % loot)
			if int(army["soldiers"]) <= 5:
				world.armies.erase(army_id)
		else:
			world.resolve_player_defeat(int(army["realm_id"]))
			world._post("ERROR", "Defeat. The enemy holds the field.")
	_flash("Battle resolved.")


# ===========================================================================
#  DRAW
# ===========================================================================

func _draw() -> void:
	if world == null:
		return
	var draw_started_us: int = 0
	if _profiling_enabled:
		draw_started_us = Time.get_ticks_usec()
	_buttons.clear()
	_new_messages()
	draw_rect(Rect2(0, 0, W, H), Color(0.035, 0.05, 0.062), true)
	_draw_top_bar()
	var map_started_us: int = 0
	if _profiling_enabled:
		map_started_us = Time.get_ticks_usec()
	_draw_map()
	if _profiling_enabled:
		var map_ms := float(Time.get_ticks_usec() - map_started_us) / 1000.0
		_profile_avg_map_ms = _profile_average(_profile_avg_map_ms, map_ms, _profile_map_sample_count)
		_profile_map_sample_count += 1
	var panels_started_us: int = 0
	if _profiling_enabled:
		panels_started_us = Time.get_ticks_usec()
	_draw_tab_bar()
	_draw_panel()
	if context == "market" or context == "notice" or context == "people"\
			or context == "army" or context == "caravan" or context == "encounter"\
			or context == "settlement":
		_draw_context_panel()
	if help_open:
		_draw_help()
	_draw_toast()
	if _profiling_enabled:
		var panels_ms := float(Time.get_ticks_usec() - panels_started_us) / 1000.0
		_profile_avg_panels_ms = _profile_average(_profile_avg_panels_ms,
			panels_ms, _profile_panels_sample_count)
		_profile_panels_sample_count += 1
		if not help_open:
			_draw_profiler()
		var draw_ms := float(Time.get_ticks_usec() - draw_started_us) / 1000.0
		_profile_avg_draw_ms = _profile_average(_profile_avg_draw_ms, draw_ms, _profile_draw_sample_count)
		_profile_draw_sample_count += 1


func _draw_top_bar() -> void:
	draw_rect(Rect2(0, 0, W, 44), Color(0.03, 0.05, 0.07, 1.0), true)
	draw_line(Vector2(0, 44), Vector2(W, 44), PANEL_BORDER, 1.0)
	var p := world.player
	var realm := world.player_realm()
	var title := "THE ADVENTURER"
	if not realm.is_empty():
		title = "%s · %s" % [String(realm["name"]).to_upper(), String(p["kingdom_role"]).to_upper()]
	draw_string(_title_font, Vector2(14, 21), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GOLD)
	var status := world.date_label()
	draw_string(_font, Vector2(14, 37), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, MUTED)
	draw_string(_font, Vector2(232, 20), "COINS", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, MUTED)
	draw_string(_font, Vector2(232, 36), "%d" % int(p["coins"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, GOLD)
	draw_string(_font, Vector2(296, 20), "CARGO", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, MUTED)
	draw_string(_font, Vector2(296, 36), "%d / %d" % [int(p["grain"]) + int(p["vegetables"]), int(p["cargo_capacity"])],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, PARCHMENT)
	draw_string(_font, Vector2(386, 20), "HEALTH", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, MUTED)
	draw_string(_font, Vector2(386, 36), "%d%%" % int(p["health"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
		Color("c94f45") if int(p["health"]) < 40 else Color("7fbf7f"))
	draw_string(_font, Vector2(452, 20), "PARTY", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, MUTED)
	draw_string(_font, Vector2(452, 36), "%d" % world.party_size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PARCHMENT)
	draw_string(_font, Vector2(500, 20), "REP", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, MUTED)
	draw_string(_font, Vector2(500, 36), "%d" % int(p["reputation"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PARCHMENT)

	# Travel status in the middle.
	var travel_text := ""
	if bool(p["traveling"]):
		var dest := int(p["travel_destination_id"])
		if dest != 0 and world.settlements.has(dest):
			travel_text = "→ %s  (%dh)" % [world.settlements[dest]["name"],
				int(ceil(world.travel_eta_minutes() / 60.0))]
		else:
			travel_text = "→ open country"
	elif bool(p["at_settlement"]):
		travel_text = "At %s" % world.current_settlement().get("name", "?")
	elif world.is_player_captive():
		travel_text = "CAPTIVE"
	draw_string(_font, Vector2(558, 20), travel_text, HORIZONTAL_ALIGNMENT_LEFT, 200, 10, Color("9fcfe8"))

	# Speed controls.
	var x := 558.0
	var labels := ["II", "1x", "2x", "4x", "8x"]
	var ids := ["speed_0", "speed_1", "speed_2", "speed_4", "speed_8"]
	var wanted := [0, 1, 2, 4, 8]
	for i in range(5):
		var active: bool = (i == 0 and paused) or (not paused and i > 0 and speed == int(wanted[i]))
		_button(Rect2(x + i * 28, 28, 26, 12), labels[i], ids[i], null, true, 8, active)
	_button(Rect2(700, 26, 26, 16), "?", "help", null, true, 10)
	_button(Rect2(730, 26, 30, 16), "EXIT", "exit", null, true, 8)


func _draw_map() -> void:
	draw_rect(MAP_RECT, Color("16202a"), true)
	_draw_cached_terrain()
	# Province names.
	for pid in world.provinces:
		var province: Dictionary = world.provinces[pid]
		var centre := Vector2.ZERO
		var count := 0
		for sid in province["settlement_ids"]:
			if world.settlements.has(sid):
				var s: Dictionary = world.settlements[sid]
				centre += Vector2(float(s["x"]), float(s["y"]))
				count += 1
		if count > 0:
			centre /= float(count)
			var label := String(province["name"]).to_upper()
			var label_pos := _w2s(centre) + Vector2(-40, -18)
			var label_width := minf(_tw(label, 9), 120.0)
			if _rect_inside_map(Rect2(label_pos + Vector2(0, -9), Vector2(label_width, 12))):
				draw_string(_font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, 120, 9,
					Color(0.85, 0.84, 0.72, 0.42))
	# Roads are clipped to the map viewport so they cannot leak into the tabs or panels.
	for road in world.roads:
		var a_id := int(road["a"])
		var b_id := int(road["b"])
		if not world.settlements.has(a_id) or not world.settlements.has(b_id):
			continue
		var a: Dictionary = world.settlements[a_id]
		var b: Dictionary = world.settlements[b_id]
		var pa := _w2s(Vector2(float(a["x"]), float(a["y"])))
		var pb := _w2s(Vector2(float(b["x"]), float(b["y"])))
		var clipped := _clip_line_to_map(pa, pb)
		if clipped.size() < 2:
			continue
		var danger := float(road["danger"])
		var col := Color(0.62, 0.56, 0.4, 0.55)
		if bool(road["blocked"]):
			col = Color(0.7, 0.25, 0.2, 0.65)
		elif danger > 0.1:
			col = Color(0.68, 0.5, 0.28, 0.6)
		draw_line(clipped[0], clipped[1], col, 2.0 if zoom > 0.9 else 1.0)
	# Armies (skip garrisons; they sit inside settlements).
	for aid in world.armies:
		var army: Dictionary = world.armies[aid]
		if bool(army.get("garrison", false)):
			continue
		var pos := _w2s(_visual_army_position(army))
		var size := 6.0
		if not _rect_inside_map(Rect2(pos - Vector2(14, 14), Vector2(28, 28))):
			continue
		var realm: Dictionary = world.realms.get(int(army.get("realm_id", 0)), {})
		if realm.is_empty():
			continue
		var colour: Color = realm["colour"]
		var hostile := int(army["realm_id"]) != int(world.player["affiliated_realm_id"]) \
			and world.is_at_war(int(world.player["affiliated_realm_id"]), int(army["realm_id"]))
		var pts := PackedVector2Array([pos + Vector2(0, -size), pos + Vector2(size, size * 0.7),
			pos + Vector2(-size, size * 0.7)])
		draw_colored_polygon(pts, colour)
		draw_line(pos + Vector2(0, -size), pos + Vector2(0, -size - 7), Color(0.85, 0.8, 0.65), 1.0)
		if hostile:
			draw_arc(pos, size + 4.0, 0, TAU, 14, Color(0.9, 0.3, 0.25, 0.8), 1.5)
		if selected_army_id == int(aid):
			draw_arc(pos, size + 7.0, 0, TAU, 18, GOLD, 2.0)
		if zoom > 1.4 or _hover == "army_%d" % int(aid):
			var soldiers := "%d" % int(army["soldiers"])
			var count_pos := pos + Vector2(9, 4)
			if _rect_inside_map(Rect2(count_pos + Vector2(0, -9), Vector2(_tw(soldiers, 9), 12))):
				draw_string(_font, count_pos, soldiers, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, PARCHMENT)
	# Caravans.
	for cid in world.caravans:
		var caravan: Dictionary = world.caravans[cid]
		var pos := _w2s(_visual_caravan_position(caravan))
		var marker_rect := Rect2(pos - Vector2(3, 2), Vector2(7, 5))
		if _rect_inside_map(marker_rect):
			draw_rect(marker_rect, Color(0.72, 0.58, 0.3), true)
	# Settlements.
	for sid in world.settlements:
		var s: Dictionary = world.settlements[sid]
		var pos := _settlement_screen(s)
		var realm: Dictionary = world.realms.get(int(s["realm_id"]), {})
		if realm.is_empty():
			continue
		var colour: Color = realm["colour"]
		var capital := int(realm["capital_settlement_id"]) == int(sid)
		var radius := 6.0
		match String(s["type"]):
			"Capital": radius = 9.0
			"City": radius = 7.5
			"Town": radius = 6.5
			"Fort": radius = 6.0
			_: radius = 4.5
		var outer_radius := radius
		if capital:
			outer_radius = maxf(outer_radius, radius + 4.0)
		if selected_settlement_id == int(sid):
			outer_radius = maxf(outer_radius, radius + 7.0)
		if not _rect_inside_map(Rect2(pos - Vector2(outer_radius, outer_radius),
			Vector2(outer_radius * 2.0, outer_radius * 2.0))):
			continue
		draw_circle(pos, radius + 2.0, Color(0.02, 0.03, 0.04, 0.8))
		draw_circle(pos, radius, colour)
		draw_circle(pos, radius * 0.45, Color(0.9, 0.84, 0.65, 0.9))
		if capital:
			draw_arc(pos, radius + 4.0, 0, TAU, 18, GOLD, 1.5)
		if selected_settlement_id == int(sid):
			draw_arc(pos, radius + 7.0, 0, TAU, 20, Color(1, 0.95, 0.7), 2.0)
		var label := String(s["name"])
		var tw := _tw(label, 10)
		var label_pos := pos + Vector2(-tw * 0.5, radius + 15)
		var label_rect := Rect2(label_pos + Vector2(-3, -9), Vector2(tw + 6, 12))
		if _rect_inside_map(label_rect):
			draw_rect(label_rect, Color(0.02, 0.03, 0.04, 0.55), true)
			draw_string(_font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
				PARCHMENT if selected_settlement_id == int(sid) else Color(0.82, 0.82, 0.76))
	# Player route and party marker are positioned continuously between world ticks.
	var player_position := _visual_player_position()
	var ppos := _w2s(player_position)
	if bool(world.player.get("traveling", false)):
		var dest := int(world.player.get("travel_destination_id", 0))
		if dest != 0 and world.settlements.has(dest):
			var s: Dictionary = world.settlements[dest]
			var target := _w2s(Vector2(float(s["x"]), float(s["y"])))
			var route_line := _clip_line_to_map(ppos, target)
			if route_line.size() >= 2:
				draw_dashed_line(route_line[0], route_line[1],
					Color(0.95, 0.82, 0.38, 0.55), 1.5, 6.0)
	if _rect_inside_map(Rect2(ppos - Vector2(10.5, 10.5), Vector2(21, 21))):
		draw_circle(ppos, 8.0, Color(0.05, 0.06, 0.07, 0.9))
		draw_circle(ppos, 6.0, Color(0.95, 0.82, 0.38))
		draw_arc(ppos, 9.0 + sin(_time * 3.0) * 1.2, 0, TAU, 22, Color(1, 0.9, 0.5, 0.7), 1.5)
	# Border and legend are fully contained by the map viewport.
	draw_rect(MAP_RECT, Color(0.42, 0.36, 0.24, 0.9), false, 1.0)
	var legend_rect := Rect2(MAP_RECT.position + Vector2(4, MAP_RECT.size.y - 20), Vector2(370, 16))
	draw_rect(legend_rect, Color(0.02, 0.03, 0.04, 0.58), true)
	draw_string(_font, MAP_RECT.position + Vector2(8, MAP_RECT.size.y - 8),
		"Drag to pan · Wheel to zoom · Click a settlement to travel · F to focus",
		HORIZONTAL_ALIGNMENT_LEFT, MAP_RECT.size.x - 16, 9, Color(0.75, 0.78, 0.72, 0.82))


func _draw_tab_bar() -> void:
	draw_rect(Rect2(0, TAB_BAR_RECT.end.y, W, PANEL_RECT.position.y - TAB_BAR_RECT.end.y),
		Color(0.03, 0.05, 0.07, 1.0), true)
	var tab_w := TAB_BAR_RECT.size.x / float(TAB_NAMES.size())
	for i in range(TAB_NAMES.size()):
		var name: String = TAB_NAMES[i]
		var rect := Rect2(TAB_BAR_RECT.position.x + i * tab_w,
			TAB_BAR_RECT.position.y, tab_w - 2, TAB_BAR_RECT.size.y)
		var active := active_tab == name
		var fill := Color(0.09, 0.13, 0.16, 0.98)
		if active:
			fill = Color(0.18, 0.22, 0.19, 1.0)
		_panel(rect, fill, GOLD if active else Color(0.33, 0.3, 0.23), 3, 1)
		draw_string(_font, Vector2(rect.position.x + (rect.size.x - _tw(name, 8)) * 0.5,
			rect.position.y + 15), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 8,
			GOLD if active else MUTED)
		_buttons.append({"id": "tab_%s" % name, "rect": rect, "data": null})


func _draw_panel() -> void:
	_panel(PANEL_RECT, PANEL_FILL, PANEL_BORDER, 6, 1)
	match active_tab:
		"OVERVIEW":
			_draw_overview()
		"PARTY":
			_draw_party()
		"INVENTORY":
			_draw_inventory()
		"CONTRACTS":
			_draw_contracts()
		"KINGDOM":
			_draw_kingdom()
		"WAR":
			_draw_war()
		"FIEFS":
			_draw_fiefs()
		"ECONOMY":
			_draw_economy()
		"CRIME":
			_draw_crime()
		"CODEX":
			_draw_codex()


func _draw_overview() -> void:
	var p := world.player
	var s: Dictionary = world.current_settlement()
	var x := PANEL_RECT.position.x + 14
	var y := PANEL_RECT.position.y + 20
	if bool(p["traveling"]):
		var dest := int(p["travel_destination_id"])
		var name := "the open country"
		if dest != 0 and world.settlements.has(dest):
			name = String(world.settlements[dest]["name"])
		_text("TRAVELLING TO %s" % name.to_upper(), Vector2(x, y), 12, GOLD)
		_text("ETA %d hours · %s pace · %s" % [int(ceil(world.travel_eta_minutes() / 60.0)),
			String(p["stance"]), String(p["travel_mode"]).capitalize()], Vector2(x, y + 18), 10, PARCHMENT)
		var cancel := Rect2(x + 470, y - 12, 118, 22)
		_button(cancel, "CANCEL TRAVEL", "close_context", null, true, 9)
	else:
		_text("AT %s" % String(s.get("name", "?")).to_upper(), Vector2(x, y), 12, GOLD)
		var realm: Dictionary = world.realms.get(int(s.get("realm_id", 0)), {})
		_text("%s · %s · pop. %d · %d troops · %d coins" % [String(realm.get("name", "?")),
			String(s.get("type", "?")), int(s.get("population", 0)), int(s.get("garrison", 0)),
			int(s.get("treasury", 0))], Vector2(x, y + 18), 10, PARCHMENT)
		_text("Food %d%% · Security %d%% · Unrest %d%% · Prosperity %d%%" % [
			int(float(s.get("food_security", 0)) * 100), int(float(s.get("security", 0)) * 100),
			int(float(s.get("unrest", 0)) * 100), int(float(s.get("prosperity", 0)) * 100)],
			Vector2(x, y + 34), 9, MUTED)
		var actions := [
			["MARKET", "market"], ["NOTICE BOARD", "notice"], ["PEOPLE", "people"], ["INN (8h)", "inn"],
		]
		for i in range(actions.size()):
			_button(Rect2(x + i * 108, y + 44, 100, 22), actions[i][0], actions[i][1], null, true, 9)
	# Right column: messages and objective.
	var rx := PANEL_RECT.position.x + 500
	_text("OBJECTIVE", Vector2(rx, y), 10, MUTED)
	_text(String(p["objective"]), Vector2(rx, y + 15), 9, PARCHMENT)
	_bar(Rect2(rx, y + 21, 226, 8), float(p["objective_progress"]), GOLD, "", "")
	_text("CHRONICLE", Vector2(rx, y + 46), 10, MUTED)
	var recent := world.events.slice(maxi(0, world.events.size() - 4))
	var ly := y + 60
	for e in recent:
		var line := "• " + String(e["text"])
		draw_string(_font, Vector2(rx, ly), line, HORIZONTAL_ALIGNMENT_LEFT, 236, 8, Color(0.8, 0.8, 0.72))
		ly += 12


func _draw_party() -> void:
	var p := world.player
	var x := PANEL_RECT.position.x + 14
	var y := PANEL_RECT.position.y + 18
	_text("THE ADVENTURER", Vector2(x, y), 10, GOLD)
	var leader: Dictionary = world.people.get(int(p["person_id"]), {})
	_text("%s · combat %d · guile %d · lore %d · %s" % [String(leader.get("name", "?")),
		int(leader.get("skills", {}).get("combat", 0)), int(leader.get("skills", {}).get("guile", 0)),
		int(leader.get("skills", {}).get("lore", 0)), String(p["stance"])], Vector2(x, y + 16), 9, PARCHMENT)
	_text("Party morale %d · power %d · %d companions" % [int(p["morale"]), world.party_power(),
		p["party"].size()], Vector2(x, y + 30), 9, MUTED)
	var row_y := y + 44
	if p["party"].is_empty():
		_text("No companions yet. Recruit them from settlement people.", Vector2(x, row_y + 8), 9, MUTED)
	for pid in p["party"]:
		var person: Dictionary = world.people.get(pid, {})
		if person.is_empty():
			continue
		_text("%s the %s" % [person["name"], String(person.get("companion_role", "Adventurer")).capitalize()],
			Vector2(x, row_y + 9), 9, PARCHMENT)
		_text("%s · loyalty %d · health %d" % [String(person.get("companion_trait", "")),
			int(person["loyalty"]), int(person["health"])], Vector2(x + 190, row_y + 9), 8, MUTED)
		_button(Rect2(x + 470, row_y - 4, 96, 18), "DISMISS", "dismiss", int(pid), true, 8)
		row_y += 20
		if row_y > PANEL_RECT.position.y + 140:
			break


func _draw_inventory() -> void:
	var p := world.player
	var x := PANEL_RECT.position.x + 14
	var y := PANEL_RECT.position.y + 18
	_text("COINS %d" % int(p["coins"]), Vector2(x, y), 12, GOLD)
	_text("Cargo %d / %d" % [int(p["grain"]) + int(p["vegetables"]), int(p["cargo_capacity"])],
		Vector2(x + 150, y), 10, PARCHMENT)
	_text("Health %d%%" % int(p["health"]), Vector2(x + 300, y), 10, PARCHMENT)
	_text("Grain  %d" % int(p["grain"]), Vector2(x, y + 22), 10, PARCHMENT)
	_text("Vegetables  %d" % int(p["vegetables"]), Vector2(x, y + 38), 10, PARCHMENT)
	var s: Dictionary = world.settlements.get(int(p["settlement_id"]), {})
	_text("Local prices", Vector2(x + 240, y + 22), 9, MUTED)
	var row := 0
	for good in ["grain", "vegetables", "meat", "timber", "iron", "cloth", "medicine"]:
		_text("%s: %d" % [CampaignWorld.GOOD_NAMES[good], world.buy_price(int(p["settlement_id"]), good)],
			Vector2(x + 240 + (row % 3) * 82, y + 38 + (row / 3) * 16), 8, PARCHMENT)
		row += 1
	_text("Only food travels with you on the road; other goods fund contracts and armies.",
		Vector2(x, y + 72), 8, MUTED)
	_button(Rect2(x, y + 86, 110, 22), "OPEN MARKET", "market", null, _at_home_settlement(), 9, true)
	_button(Rect2(x + 120, y + 86, 110, 22), "NOTICE BOARD", "notice", null, _at_home_settlement(), 9)


func _at_home_settlement() -> bool:
	return bool(world.player["at_settlement"]) and not bool(world.player["traveling"])


func _draw_contracts() -> void:
	var x := PANEL_RECT.position.x + 14
	var y := PANEL_RECT.position.y + 18
	_text("ACTIVE CONTRACTS", Vector2(x, y), 10, GOLD)
	var active := world.active_contracts()
	if active.is_empty():
		_text("No active contracts. Visit a notice board.", Vector2(x, y + 18), 9, MUTED)
	var row_y := y + 18
	for c in active:
		var dest: Dictionary = world.settlements[int(c["destination_id"])]
		var days := maxi(0, int(c["deadline"] - world.minute) / CampaignWorld.MINUTES_PER_DAY)
		_text(String(c["description"]), Vector2(x, row_y + 8), 8, PARCHMENT)
		_text("%s · %d coins · %d days left" % [dest["name"], int(c["reward"]), days],
			Vector2(x + 330, row_y + 8), 8, MUTED)
		_button(Rect2(x + 500, row_y - 3, 70, 16), "ABANDON", "abandon_contract", int(c["id"]), true, 7)
		row_y += 18
	# Open board preview.
	var open: Array = []
	for cid in world.contracts:
		var c: Dictionary = world.contracts[cid]
		if String(c["status"]) == "OPEN":
			open.append(c)
	open.sort_custom(func(a, b): return int(a["reward"]) > int(b["reward"]))
	var oy := y + 74
	_text("OPEN OFFERS NEARBY", Vector2(x + 380, y), 10, GOLD)
	for i in range(mini(3, open.size())):
		var c: Dictionary = open[i]
		var issuer: Dictionary = world.settlements[int(c["issuer_id"])]
		_text("%s · %s" % [issuer["name"], String(c["type"])], Vector2(x + 380, oy + 4 + i * 20), 8, PARCHMENT)
		_text("%d coins" % int(c["reward"]), Vector2(x + 560, oy + 4 + i * 20), 8, GOLD)


func _draw_kingdom() -> void:
	var x := PANEL_RECT.position.x + 14
	var y := PANEL_RECT.position.y + 18
	var realm := world.player_realm()
	if realm.is_empty():
		_text("NO CROWN", Vector2(x, y), 11, GOLD)
		_text("Join a realm to raise companies, hold fiefs and declare war.", Vector2(x, y + 18), 9, MUTED)
		var col := 0
		for rid in world.realms:
			var r: Dictionary = world.realms[rid]
			var rx := x + (col % 3) * 240
			var ry := y + 36 + (col / 3) * 34
			_text("%s" % r["name"], Vector2(rx, ry + 9), 9, PARCHMENT)
			_text("Treasury %d · stability %d%%" % [int(r["treasury"]), int(float(r["stability"]) * 100)],
				Vector2(rx, ry + 20), 8, MUTED)
			_button(Rect2(rx + 150, ry - 2, 70, 18), "SERVE", "join_realm", int(rid), true, 8)
			col += 1
		return
	var ruler: Dictionary = world.people.get(int(realm["ruler_person_id"]), {})
	_text(String(realm["name"]).to_upper(), Vector2(x, y), 11, GOLD)
	_text("Ruler: %s · role %s" % [String(ruler.get("name", "?")), String(world.player["kingdom_role"])],
		Vector2(x, y + 16), 9, PARCHMENT)
	_text("Treasury %d · stability %d%% · legitimacy %d%% · war exhaustion %d%%" % [
		int(realm["treasury"]), int(float(realm["stability"]) * 100), int(float(realm["legitimacy"]) * 100),
		int(float(realm["war_exhaustion"]) * 100)], Vector2(x, y + 30), 8, MUTED)
	_text("Strategy: %s — %s" % [String(realm["strategy"]), String(realm["strategy_reason"])],
		Vector2(x, y + 44), 8, PARCHMENT)
	# Laws.
	var laws := ["taxation", "levy", "justice", "trade"]
	for i in range(laws.size()):
		var law: String = laws[i]
		var lx := x + i * 128
		var level := int(realm["laws"].get(law, 1))
		_text("%s %d" % [law.capitalize(), level], Vector2(lx, y + 62), 8, PARCHMENT)
		_button(Rect2(lx + 58, y + 53, 16, 14), "-", "sub_law", law, int(world.player["kingdom_role"]) in ["LORD", "KING"], 8)
		_button(Rect2(lx + 76, y + 53, 16, 14), "+", "add_law", law, int(world.player["kingdom_role"]) in ["LORD", "KING"], 8)
	_button(Rect2(x, y + 74, 120, 20), "RAISE 40 TROOPS", "raise_company", null,
		int(world.player["coins"]) >= 120, 8, true)
	_button(Rect2(x + 128, y + 74, 90, 20), "LEAVE SERVICE", "leave_realm", null, true, 8)
	var army_id := int(world.player["commanded_army_id"])
	if army_id != 0 and world.armies.has(army_id):
		var army: Dictionary = world.armies[army_id]
		_text("Commanding: %s · %d soldiers · morale %d%%" % [army["name"], int(army["soldiers"]),
			int(float(army["morale"]) * 100)], Vector2(x + 240, y + 88), 8, PARCHMENT)
		_button(Rect2(x + 500, y + 74, 100, 20), "RELINQUISH", "relinquish", null, true, 8)


func _draw_war() -> void:
	var x := PANEL_RECT.position.x + 14
	var y := PANEL_RECT.position.y + 18
	_text("WARS AND SIEGES", Vector2(x, y), 10, GOLD)
	var row_y := y + 16
	var active_wars := 0
	for wid in world.wars:
		var war: Dictionary = world.wars[wid]
		if not bool(war["active"]):
			continue
		active_wars += 1
		var attacker: Dictionary = world.realms[int(war["attacker_id"])]
		var defender: Dictionary = world.realms[int(war["defender_id"])]
		_text("%s vs %s (%s)" % [attacker["name"], defender["name"], String(war["goal"])],
			Vector2(x, row_y + 8), 9, PARCHMENT)
		_text("Progress %d%% · exhaustion %d%% / %d%%" % [int(float(war["progress"]) * 100),
			int(float(war["attacker_exhaustion"]) * 100), int(float(war["defender_exhaustion"]) * 100)],
			Vector2(x + 260, row_y + 8), 8, MUTED)
		if int(world.player["kingdom_role"]) in ["LORD", "KING"]:
			_button(Rect2(x + 540, row_y - 2, 80, 16), "PEACE", "make_peace", int(wid), true, 7)
		row_y += 20
		if row_y > y + 70:
			break
	if active_wars == 0:
		_text("The realms are at peace — for now.", Vector2(x, row_y + 8), 9, MUTED)
	for siege_id in world.sieges:
		var siege: Dictionary = world.sieges[siege_id]
		if not bool(siege["active"]):
			continue
		var s: Dictionary = world.settlements[int(siege["settlement_id"])]
		_text("Siege of %s — %d%% · day %d" % [s["name"], int(float(siege["progress"]) * 100), int(siege["days"])],
			Vector2(x + 380, row_y + 8), 8, Color("e0a0a0"))
		row_y += 16
	# Player war declaration.
	var realm := world.player_realm()
	if not realm.is_empty() and int(world.player["kingdom_role"]) in ["LORD", "KING"]:
		var dy := PANEL_RECT.position.y + 140
		_text("DECLARE WAR:", Vector2(x, dy), 9, MUTED)
		var col := 0
		for rid in world.realms:
			if int(rid) == int(world.player["affiliated_realm_id"]):
				continue
			if world.is_at_war(int(realm["id"]), int(rid)):
				continue
			_button(Rect2(x + 84 + col * 108, dy - 13, 100, 18), world.realms[rid]["short_name"].to_upper(),
				"declare_war", int(rid), true, 8)
			col += 1


func _draw_fiefs() -> void:
	var x := PANEL_RECT.position.x + 14
	var y := PANEL_RECT.position.y + 18
	_text("TITLES AND HOLDINGS", Vector2(x, y), 10, GOLD)
	var titles := world.player_titles()
	if titles.is_empty():
		_text("You hold no titles. Serve a crown and win its trust.", Vector2(x, y + 16), 9, MUTED)
	else:
		for i in range(titles.size()):
			_text("• " + String(titles[i]), Vector2(x, y + 16 + i * 14), 9, PARCHMENT)
	var realm := world.player_realm()
	if realm.is_empty():
		return
	var ry := y + 46
	_text("%s SETTLEMENTS" % String(realm["name"]).to_upper(), Vector2(x, ry), 9, MUTED)
	ry += 12
	for sid in realm["settlement_ids"]:
		if not world.settlements.has(sid):
			continue
		var s: Dictionary = world.settlements[sid]
		var report := world.pressure_report(s)
		_text("%s · pop %d · prosperity %d%% · unrest %d%%" % [s["name"], int(s["population"]),
			int(float(s["prosperity"]) * 100), int(float(s["unrest"]) * 100)],
			Vector2(x, ry + 8), 8, PARCHMENT)
		_text("%s (%d%%)" % [report["outlook"], int(float(report["overall"]) * 100)],
			Vector2(x + 470, ry + 8), 8, Color("d8b449"))
		_button(Rect2(x + 570, ry - 1, 50, 14), "GO", "travel", int(sid), true, 7)
		ry += 16
		if ry > PANEL_RECT.position.y + 150:
			break


func _draw_economy() -> void:
	var sid := selected_settlement_id
	if not world.settlements.has(sid):
		sid = int(world.player["settlement_id"])
	var s: Dictionary = world.settlements.get(sid, {})
	if s.is_empty():
		return
	var x := PANEL_RECT.position.x + 14
	var y := PANEL_RECT.position.y + 18
	var employment := world.settlement_employment(sid)
	_text("ECONOMY OF %s" % String(s["name"]).to_upper(), Vector2(x, y), 10, GOLD)
	_text("Households %d · adults %d · employed %d · looking for work %d" % [
		int(employment["households"]), int(employment["adults"]), int(employment["employed"]),
		int(employment["unemployed"])], Vector2(x, y + 15), 8, PARCHMENT)
	_text("Average household wealth %.0f · food security %.0f%%" % [
		float(employment["avg_wealth"]), float(employment["avg_food"]) * 100.0],
		Vector2(x, y + 29), 8, MUTED)
	_text("Local stores: grain %d · vegetables %d · meat %d" % [
		int(s["stockpile"].get("grain", 0)), int(s["stockpile"].get("vegetables", 0)),
		int(s["stockpile"].get("meat", 0))], Vector2(x, y + 43), 8, PARCHMENT)
	_text("Food %d%% · prosperity %d%% · unrest %d%%" % [
		int(float(s["food_security"]) * 100), int(float(s["prosperity"]) * 100),
		int(float(s["unrest"]) * 100)], Vector2(x, y + 57), 8, MUTED)
	var households: Array = world.local_households(sid)
	households.sort_custom(func(a, b): return float(a.get("wealth", 0.0)) > float(b.get("wealth", 0.0)))
	_text("NOTABLE HOUSEHOLDS", Vector2(x, y + 76), 8, MUTED)
	for i in range(mini(3, households.size())):
		var household: Dictionary = households[i]
		_text("%s · %d members · %.0f coins" % [String(household.get("name", "?")),
			(household.get("member_ids", []) as Array).size(), float(household.get("wealth", 0.0))],
			Vector2(x, y + 89 + i * 13), 7, PARCHMENT)
	var here := int(world.player["settlement_id"]) == sid and bool(world.player["at_settlement"])
	if here:
		_button(Rect2(x, y + 132, 92, 20), "MARKET", "market", null, true, 8, true)
		_button(Rect2(x + 100, y + 132, 106, 20), "PEOPLE", "people", null, true, 8)
	else:
		_button(Rect2(x, y + 132, 120, 20), "TRAVEL HERE", "travel", sid,
			not bool(world.player["traveling"]), 8)
	# Workplace ledger.
	var tx := x + 238
	_text("WORKPLACES AND OUTPUT", Vector2(tx, y), 9, GOLD)
	_text("Workplace", Vector2(tx, y + 16), 7, MUTED)
	_text("Workers", Vector2(tx + 226, y + 16), 7, MUTED)
	_text("Yesterday", Vector2(tx + 282, y + 16), 7, MUTED)
	_text("State", Vector2(tx + 386, y + 16), 7, MUTED)
	var list: Array = world.local_workplaces(sid)
	var row_y := y + 29
	for i in range(mini(8, list.size())):
		var wp: Dictionary = list[i]
		var workers: Array = wp.get("workers", [])
		var status := "Working"
		if int(wp.get("disrupted_until", 0)) > world.minute:
			status = "Disrupted"
		elif workers.is_empty():
			status = "Unstaffed"
		elif float(wp.get("last_efficiency", 0.0)) <= 0.0:
			status = "Awaiting supplies"
		elif int(wp.get("wage_arrears", 0)) > 0:
			status = "Wages owed"
		_text(String(wp.get("name", "?")), Vector2(tx, row_y + 8), 7, PARCHMENT)
		_text("%d/%d" % [workers.size(), int(wp.get("capacity", 0))], Vector2(tx + 234, row_y + 8), 7, MUTED)
		_text(String(wp.get("last_output_text", "—")), Vector2(tx + 282, row_y + 8), 7, PARCHMENT)
		_text(status, Vector2(tx + 386, row_y + 8), 7,
			Color("e0a0a0") if status != "Working" else Color("a8c090"))
		row_y += 13
	if list.size() > 8:
		_text("+%d more workplaces" % (list.size() - 8), Vector2(tx, row_y + 8), 7, MUTED)
	else:
		_text("Daily yields are per worker and depend on inputs and terrain.", Vector2(tx, row_y + 8), 7, MUTED)


func _draw_crime() -> void:
	var x := PANEL_RECT.position.x + 14
	var y := PANEL_RECT.position.y + 18
	_text("LAW AND ORDER", Vector2(x, y), 10, GOLD)
	_text("Settlement", Vector2(x, y + 16), 8, MUTED)
	_text("Security", Vector2(x + 180, y + 16), 8, MUTED)
	_text("Unrest", Vector2(x + 260, y + 16), 8, MUTED)
	_text("Bounties", Vector2(x + 340, y + 16), 8, MUTED)
	var ry := y + 28
	var incidents := 0
	for sid in world.settlements:
		var s: Dictionary = world.settlements[sid]
		var unlocked := int(float(s["unrest"]) * 100)
		if unlocked > 40:
			incidents += 1
		_text(String(s["name"]), Vector2(x, ry + 8), 8, PARCHMENT)
		_text("%d%%" % int(float(s["security"]) * 100), Vector2(x + 180, ry + 8), 8, PARCHMENT)
		_text("%d%%" % int(float(s["unrest"]) * 100), Vector2(x + 260, ry + 8), 8,
			Color("e0a0a0") if float(s["unrest"]) > 0.5 else PARCHMENT)
		_text("%d" % (1 if unlocked > 50 else 0), Vector2(x + 340, ry + 8), 8, MUTED)
		ry += 14
		if ry > PANEL_RECT.position.y + 145:
			break
	_text("%d settlements show serious disorder. Bounty contracts appear in the notice board." % incidents,
		Vector2(x + 400, y + 30), 8, MUTED)
	_button(Rect2(x + 400, y + 46, 130, 20), "OPEN NOTICE BOARD", "notice", null, _at_home_settlement(), 8)


func _draw_codex() -> void:
	var x := PANEL_RECT.position.x + 14
	var y := PANEL_RECT.position.y + 18
	_text("PRICES & GOODS", Vector2(x, y), 10, GOLD)
	_text("Good", Vector2(x, y + 15), 8, MUTED)
	_text("Base", Vector2(x + 110, y + 15), 8, MUTED)
	_text("Local", Vector2(x + 160, y + 15), 8, MUTED)
	var sid := int(world.player["settlement_id"])
	for i in range(CampaignWorld.GOODS.size()):
		var good: String = CampaignWorld.GOODS[i]
		var ry := y + 30 + i * 13
		_text(CampaignWorld.GOOD_NAMES[good], Vector2(x, ry), 8, PARCHMENT)
		_text("%d" % int(CampaignWorld.GOOD_BASE[good]), Vector2(x + 110, ry), 8, MUTED)
		_text("%d" % world.buy_price(sid, good), Vector2(x + 160, ry), 8, PARCHMENT)
	_text("TERRAIN", Vector2(x + 260, y), 9, GOLD)
	var terrain_names := ["Plains", "Forest", "Hills", "Mountains", "Water", "Marsh"]
	for i in range(terrain_names.size()):
		var ry := y + 16 + i * 14
		draw_rect(Rect2(x + 260, ry - 8, 10, 10), TERRAIN_COLOURS[i], true)
		_text(terrain_names[i], Vector2(x + 276, ry), 8, PARCHMENT)
	_text("CONTROLS", Vector2(x + 400, y), 9, GOLD)
	var controls := [
		"Drag: pan · Wheel: zoom · F: focus",
		"Click settlement: travel / enter",
		"T: travel · Enter: open context",
		"Tab / 1-9: switch panel",
		"Space: pause · +/-: speed",
		"F5 / F9: save / load",
		"F10: performance overlay",
		"H: help · Esc: back",
	]
	for i in range(controls.size()):
		_text(controls[i], Vector2(x + 400, y + 16 + i * 13), 8, PARCHMENT)
	_text("Chronicle Conquest · campaign prototype", Vector2(x + 400, y + 106), 7, MUTED)


# ===========================================================================
#  CONTEXT OVERLAYS
# ===========================================================================

func _draw_context_panel() -> void:
	if context == "":
		return
	var rect := CONTEXT_RECT
	_panel(rect, Color(0.03, 0.05, 0.07, 0.97), PANEL_BORDER, 8, 1)
	_button(Rect2(rect.end.x - 34, rect.position.y + 6, 24, 18), "X", "close_context", null, true, 9)
	match context:
		"settlement":
			_draw_settlement_context(rect)
		"market":
			_draw_market(rect)
		"notice":
			_draw_notice(rect)
		"people":
			_draw_people(rect)
		"army":
			_draw_army_context(rect)
		"caravan":
			_draw_caravan_context(rect)
		"encounter":
			_draw_encounter(rect)


func _draw_settlement_context(rect: Rect2) -> void:
	var s: Dictionary = world.settlements.get(selected_settlement_id, {})
	if s.is_empty():
		return
	var x := rect.position.x + 14
	var y := rect.position.y + 22
	var realm: Dictionary = world.realms[int(s["realm_id"])]
	_text(String(s["name"]).to_upper(), Vector2(x, y), 14, GOLD)
	_text("%s · %s · %s" % [realm["name"], s["type"], world.provinces[s["province_id"]]["name"]],
		Vector2(x, y + 16), 9, MUTED)
	_text("Pop %d · %d households · %d workplaces · %d troops" % [int(s["population"]),
		world.local_households(selected_settlement_id).size(),
		world.local_workplaces(selected_settlement_id).size(), int(s["garrison"])],
		Vector2(x, y + 32), 9, PARCHMENT)
	var report := world.pressure_report(s)
	_text("Food %d%% · security %d%% · unrest %d%% · %s" % [
		int(float(s["food_security"]) * 100), int(float(s["security"]) * 100),
		int(float(s["unrest"]) * 100), report["outlook"]],
		Vector2(x, y + 48), 9, PARCHMENT)
	var here := int(world.player["settlement_id"]) == selected_settlement_id and bool(world.player["at_settlement"])
	if here:
		_button(Rect2(x, y + 60, 92, 22), "MARKET", "market", null, true, 9, true)
		_button(Rect2(x + 98, y + 60, 105, 22), "NOTICE BOARD", "notice", null, true, 9)
		_button(Rect2(x + 209, y + 60, 80, 22), "PEOPLE", "people", null, true, 9)
		_button(Rect2(x, y + 88, 92, 22), "INN 8h", "inn", null, true, 9)
		_button(Rect2(x + 98, y + 88, 105, 22), "MAKE CAMP", "camp", null, true, 9)
	else:
		_button(Rect2(x, y + 60, 130, 24), "TRAVEL HERE", "travel", null, not bool(world.player["traveling"]), 9, true)
		_text("Distance %d · ETA %d hours" % [int(Vector2(float(s["x"]), float(s["y"])).distance_to(_player_pos())),
			world._travel_estimate(selected_settlement_id)], Vector2(x, y + 84), 8, MUTED)
	# Armies present.
	var present := world.armies_at(selected_settlement_id)
	if not present.is_empty():
		_text("FORCES PRESENT", Vector2(x, y + 118), 8, MUTED)
		for i in range(mini(3, present.size())):
			var a: Dictionary = present[i]
			_text("%s · %d · %s" % [a["name"], int(a["soldiers"]), a["state"]],
				Vector2(x, y + 132 + i * 13), 8, PARCHMENT)
	# People.
	var people_here := world.settlement_people(selected_settlement_id)
	if not people_here.is_empty():
		_text("NOTABLES", Vector2(x + 170, y + 118), 8, MUTED)
		for i in range(mini(3, people_here.size())):
			var p: Dictionary = people_here[i]
			_text("%s · %s" % [p["name"], String(p.get("title", p["type"]))],
				Vector2(x + 170, y + 132 + i * 13), 8, PARCHMENT)


func _draw_market(rect: Rect2) -> void:
	var sid := int(world.player["settlement_id"])
	var s: Dictionary = world.settlements.get(sid, {})
	if s.is_empty():
		return
	var x := rect.position.x + 14
	var y := rect.position.y + 22
	_text("MARKET OF %s" % String(s["name"]).to_upper(), Vector2(x, y), 12, GOLD)
	_text("Coins %d · cargo %d/%d" % [int(world.player["coins"]),
		int(world.player["grain"]) + int(world.player["vegetables"]), int(world.player["cargo_capacity"])],
		Vector2(x, y + 16), 9, PARCHMENT)
	var row_y := y + 32
	for i in range(CampaignWorld.GOODS.size()):
		var good: String = CampaignWorld.GOODS[i]
		var gx := x + (i % 2) * 150
		var gy := row_y + (i / 2) * 20
		var selected := market_good == good
		var fill := Color(0.12, 0.17, 0.2, 0.9) if selected else Color(0.07, 0.1, 0.12, 0.85)
		_panel(Rect2(gx, gy, 144, 17), fill, GOLD if selected else Color(0.24, 0.22, 0.18), 3, 1)
		draw_string(_font, Vector2(gx + 5, gy + 12), "%s  %d" % [CampaignWorld.GOOD_NAMES[good],
			world.buy_price(sid, good)], HORIZONTAL_ALIGNMENT_LEFT, 90, 8, PARCHMENT)
		draw_string(_font, Vector2(gx + 105, gy + 12), "st %d" % world.stock_at(sid, good),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 7, MUTED)
		_buttons.append({"id": "trade_good", "rect": Rect2(gx, gy, 144, 17), "data": good})
	_text("SELECTED: %s — buy %d / sell %d" % [CampaignWorld.GOOD_NAMES[market_good],
		world.buy_price(sid, market_good), world.sell_price(sid, market_good)],
		Vector2(x, y + 162), 8, PARCHMENT)
	_button(Rect2(x, y + 172, 34, 20), "1", "qty_1", null, true, 9)
	_button(Rect2(x + 40, y + 172, 34, 20), "5", "qty_5", null, true, 9)
	_button(Rect2(x + 80, y + 172, 34, 20), "10", "qty_10", null, true, 9)
	_button(Rect2(x + 120, y + 172, 44, 20), "MAX", "qty_max", null, true, 9)
	var can_carry_good := CampaignWorld.PLAYER_CARGO_GOODS.has(market_good)
	_button(Rect2(x + 180, y + 172, 62, 20), "BUY", "market_buy", null, can_carry_good, 9, true)
	_button(Rect2(x + 248, y + 172, 62, 20), "SELL", "market_sell", null, can_carry_good, 9)
	_text("Grain and vegetables are the only cargo you can carry.", Vector2(x, y + 204), 7, MUTED)


func _draw_notice(rect: Rect2) -> void:
	var sid := int(world.player["settlement_id"])
	var x := rect.position.x + 14
	var y := rect.position.y + 22
	_text("NOTICE BOARD", Vector2(x, y), 12, GOLD)
	var board := world.notice_board(sid)
	if board.is_empty():
		_text("No open offers here. Check back tomorrow.", Vector2(x, y + 20), 9, MUTED)
	var row_y := y + 18
	for i in range(mini(5, board.size())):
		var c: Dictionary = board[i]
		_panel(Rect2(x, row_y, 296, 38), Color(0.07, 0.1, 0.12, 0.9), Color(0.24, 0.22, 0.18), 3, 1)
		_text(String(c["description"]), Vector2(x + 6, row_y + 13), 8, PARCHMENT)
		var dest: Dictionary = world.settlements[int(c["destination_id"])]
		_text("%s · reward %d · %d days" % [dest["name"], int(c["reward"]),
			int(c["deadline"] - world.minute) / CampaignWorld.MINUTES_PER_DAY],
			Vector2(x + 6, row_y + 27), 7, MUTED)
		_button(Rect2(x + 232, row_y + 8, 58, 22), "ACCEPT", "accept_contract", int(c["id"]), true, 8, true)
		row_y += 42
		if row_y > rect.position.y + 240:
			break


func _draw_people(rect: Rect2) -> void:
	var sid := int(world.player["settlement_id"])
	var x := rect.position.x + 14
	var y := rect.position.y + 22
	_text("PEOPLE OF %s" % String(world.settlements[sid]["name"]).to_upper(), Vector2(x, y), 11, GOLD)
	var candidates := world.companions_here(sid)
	var notables := world.settlement_people(sid)
	var row_y := y + 18
	_text("RECRUITABLE", Vector2(x, row_y), 8, MUTED)
	row_y += 12
	for i in range(mini(4, candidates.size())):
		var p: Dictionary = candidates[i]
		_text("%s · %s · %s" % [p["name"], String(p["companion_role"]).capitalize(), p["companion_trait"]],
			Vector2(x, row_y + 8), 8, PARCHMENT)
		_text("%d coins" % int(p["recruit_cost"]), Vector2(x + 180, row_y + 8), 8, GOLD)
		_button(Rect2(x + 232, row_y - 2, 64, 16), "RECRUIT", "recruit", int(p["id"]), true, 7, true)
		row_y += 18
	if candidates.is_empty():
		_text("No adventurers seeking work.", Vector2(x, row_y + 6), 8, MUTED)
		row_y += 16
	row_y += 6
	_text("NOTABLES", Vector2(x, row_y), 8, MUTED)
	row_y += 12
	for i in range(mini(3, notables.size())):
		var p: Dictionary = notables[i]
		var title := String(p.get("title", p.get("type", "")))
		if title.begins_with("Monarch of"):
			title = "Monarch"
		elif title.begins_with("Lord of"):
			title = "Lord"
		_text("%s · %s · %s" % [p["name"], title, _short_activity(p)],
			Vector2(x, row_y + 8), 8, PARCHMENT)
		_button(Rect2(x + 232, row_y - 2, 64, 16), "TALK", "talk", int(p["id"]), true, 7)
		row_y += 18


func _draw_army_context(rect: Rect2) -> void:
	var army: Dictionary = world.armies.get(selected_army_id, {})
	if army.is_empty():
		return
	var x := rect.position.x + 14
	var y := rect.position.y + 22
	var realm: Dictionary = world.realms[int(army["realm_id"])]
	_text(String(army["name"]).to_upper(), Vector2(x, y), 12, GOLD)
	_text("%s · %s · %s" % [realm["name"], army["order"], army["state"]], Vector2(x, y + 16), 9, MUTED)
	_text("%d / %d soldiers · morale %d%% · supply %d%%" % [int(army["soldiers"]), int(army["max_soldiers"]),
		int(float(army["morale"]) * 100), int(float(army["supply"]) * 100)], Vector2(x, y + 32), 9, PARCHMENT)
	var commander: Dictionary = world.people.get(int(army["commander_person_id"]), {})
	if not commander.is_empty():
		_text("Commander: %s" % commander["name"], Vector2(x, y + 48), 9, PARCHMENT)
	var player_realm := int(world.player["affiliated_realm_id"])
	var enemy := player_realm != 0 and int(army["realm_id"]) != player_realm \
		and world.is_at_war(player_realm, int(army["realm_id"]))
	if bool(army["player_commanded"]):
		_text("ORDERS", Vector2(x, y + 68), 8, MUTED)
		var orders := ["Patrol", "Defend", "Reinforce"]
		for i in range(orders.size()):
			_button(Rect2(x + i * 92, y + 74, 86, 20), orders[i].to_upper(), "army_order",
				{"order": orders[i], "dest": int(world.player["settlement_id"])}, true, 8)
		_button(Rect2(x + 276, y + 74, 24, 20), "<", "army_order",
			{"order": "Attack", "dest": _nearest_enemy_to_army(army)}, player_realm != 0, 8)
	elif enemy:
		_button(Rect2(x, y + 68, 130, 24), "ENGAGE (AUTO)", "engage", int(army["id"]), true, 9, true)
		_button(Rect2(x + 138, y + 68, 130, 24), "FIGHT IN FIELD", "fight_battle", int(army["id"]), true, 9)
		_text("Enemy of %s" % world.realms[player_realm]["name"], Vector2(x, y + 106), 8, Color("e0a0a0"))
	else:
		_text("This army is not hostile to you.", Vector2(x, y + 72), 8, MUTED)
	if int(world.player["affiliated_realm_id"]) == int(army["realm_id"]) and not bool(army["player_commanded"]):
		_button(Rect2(x, y + 106, 130, 22), "TAKE COMMAND", "take_command", int(army["id"]), true, 8)


func _nearest_enemy_to_army(army: Dictionary) -> int:
	var best := 0
	var best_dist := INF
	for sid in world.settlements:
		var s: Dictionary = world.settlements[sid]
		if int(s["realm_id"]) == int(army["realm_id"]):
			continue
		var d := Vector2(float(s["x"]), float(s["y"])).distance_to(
			Vector2(float(army["x"]), float(army["y"])))
		if d < best_dist:
			best_dist = d
			best = int(sid)
	return best


func _draw_caravan_context(rect: Rect2) -> void:
	var caravan: Dictionary = world.caravans.get(selected_caravan_id, {})
	if caravan.is_empty():
		return
	var x := rect.position.x + 14
	var y := rect.position.y + 22
	_text(String(caravan["name"]).to_upper(), Vector2(x, y), 12, GOLD)
	var here: Dictionary = world.settlements.get(int(caravan["current_settlement_id"]), {})
	var dest: Dictionary = world.settlements.get(int(caravan["destination_settlement_id"]), {})
	_text("Carrying %d %s" % [int(caravan["quantity"]), CampaignWorld.GOOD_NAMES[caravan["good"]]],
		Vector2(x, y + 18), 9, PARCHMENT)
	if not here.is_empty():
		_text("From %s → %s" % [here["name"], dest.get("name", "?")], Vector2(x, y + 34), 9, PARCHMENT)
	_text("State %s · trips %d · profit %d" % [caravan["state"], int(caravan["completed_trips"]),
		int(caravan["lifetime_profit"])], Vector2(x, y + 50), 9, MUTED)


func _draw_encounter(rect: Rect2) -> void:
	var army: Dictionary = world.armies.get(_encounter_army_id, {})
	if army.is_empty():
		return
	var x := rect.position.x + 14
	var y := rect.position.y + 24
	var realm: Dictionary = world.realms[int(army["realm_id"])]
	_text("HOSTILE ARMY", Vector2(x, y), 13, Color("e0a0a0"))
	_text("%s of %s" % [army["name"], realm["name"]], Vector2(x, y + 18), 10, PARCHMENT)
	_text("%d soldiers · morale %d%%" % [int(army["soldiers"]), int(float(army["morale"]) * 100)],
		Vector2(x, y + 34), 9, MUTED)
	_text("Your party power: %d" % world.party_power(), Vector2(x, y + 54), 9, PARCHMENT)
	_button(Rect2(x, y + 68, 120, 26), "FIGHT IN FIELD", "fight_battle", _encounter_army_id, true, 9, true)
	_button(Rect2(x + 128, y + 68, 110, 26), "AUTO-RESOLVE", "engage", _encounter_army_id, true, 9)
	_button(Rect2(x + 246, y + 68, 70, 26), "AVOID", "avoid", null, true, 9)


func _draw_help() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.62), true)
	var rect := Rect2(58, 40, 652, 492)
	_panel(rect, Color(0.04, 0.07, 0.09, 0.99), PANEL_BORDER, 10, 2)
	var x := rect.position.x + 22
	var y := rect.position.y + 28
	draw_string(_title_font, Vector2(x, y), "CAMPAIGN", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, GOLD)
	_text("The world runs in real time. Pause or change speed at any time.", Vector2(x, y + 18), 10, PARCHMENT)
	var lines := [
		"GOAL — Build a reputation, serve a crown, raise a company and carve out a place in the war.",
		"",
		"MAP",
		"  Drag to pan, wheel to zoom, F to centre on your party.",
		"  Click a settlement to travel there; click it again to open its actions.",
		"  Click the open country to strike out cross-country.",
		"",
		"TRAVEL AND SUPPLY",
		"  Travel consumes world time. Grain and vegetables are your road cargo.",
		"  Rest at inns to heal; make camp on the road. Watch food, morale and unrest.",
		"  Enemy armies can intercept you if you serve their enemy.",
		"",
		"SETTLEMENTS",
		"  Market — buy and sell food; prices react to local stock and terrain.",
		"  Notice board — accept contracts for coins and reputation.",
		"  People — recruit companions to strengthen your party.",
		"  Economy — households, workshops, employment and daily production.",
		"",
		"KINGDOM AND WAR",
		"  Serve a realm to raise troops and take command of its armies.",
		"  Lords and kings set laws, declare war, and make peace.",
		"  Battles can be auto-resolved or fought in the tactical field.",
		"",
		"KEYS — Tab/1-0 panels · Space pause · +/- speed · F10 performance · Esc back",
	]
	var ly := y + 38
	for line in lines:
		var col := PARCHMENT
		if String(line).begins_with("GOAL") or String(line).to_upper() == String(line) and line != "":
			col = GOLD
		draw_string(_font, Vector2(x, ly), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
		ly += 16
	_button(Rect2(rect.end.x - 104, rect.position.y + 10, 84, 24), "CLOSE", "close_help", null, true, 10, true)


func _draw_toast() -> void:
	if toast_ticks <= 0.0 or toast == "":
		return
	var tw := minf(560.0, _tw(toast, 11) + 36.0)
	var rect := Rect2((W - tw) * 0.5, 44, tw, 26)
	_panel(rect, Color(0.05, 0.08, 0.11, 0.96), Color(0.55, 0.45, 0.26, 0.9), 6, 1)
	draw_string(_font, Vector2(rect.position.x + 18, rect.position.y + 18), toast,
		HORIZONTAL_ALIGNMENT_LEFT, tw - 36, 11, Color("f2e2b6"))


# ===========================================================================
#  PRIMITIVES
# ===========================================================================

func _panel(rect: Rect2, fill: Color, border: Color, radius: int = 6, border_width: int = 1) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	draw_style_box(sb, rect)


func _text(text: String, pos: Vector2, size: int = 10, colour: Color = PARCHMENT) -> void:
	draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, colour)


func _tw(text: String, size: int = 10) -> float:
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _bar(rect: Rect2, ratio: float, colour: Color, label: String, value: String) -> void:
	draw_rect(rect, Color(0.08, 0.09, 0.1, 1.0), true)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(ratio, 0.0, 1.0), rect.size.y)), colour, true)
	if label != "":
		draw_string(_font, rect.position + Vector2(5, rect.size.y * 0.5 + 4), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 8, PARCHMENT)
	if value != "":
		var w := _tw(value, 8)
		draw_string(_font, Vector2(rect.end.x - w - 5, rect.position.y + rect.size.y * 0.5 + 4), value,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 8, PARCHMENT)

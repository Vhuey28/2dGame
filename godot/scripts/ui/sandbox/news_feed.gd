class_name NewsFeed
extends Control
## World news feed / chronicle UI.

const PANEL_WIDTH := 400.0
const PANEL_HEIGHT := 500.0
const PADDING := 16.0
const ENTRY_HEIGHT := 80.0

var campaign: Campaign
var scroll_offset: float = 0.0
var filter_types: Array = []  # Empty = all
var selected_entry: Dictionary = {}

const PANEL_BG := Color(0.02, 0.035, 0.05, 0.98)
const PANEL_BORDER := Color("705b3c")
const GOLD := Color("e1be69")
const PARCHMENT := Color("e8e8e0")
const MUTED := Color("aab4bc")
const BTN_BG := Color(0.06, 0.09, 0.12, 0.95)
const BTN_HOVER := Color(0.12, 0.18, 0.24, 0.95)
const BTN_ACTIVE := Color(0.18, 0.25, 0.15, 0.95)

var _hovered_filter: int = -1
var _hovered_entry: int = -1
var _filter_buttons: Array[Dictionary] = []
var _entry_buttons: Array[Dictionary] = []

const FILTER_TYPES := [
	{"id": "", "label": "All", "color": PARCHMENT},
	{"id": "war", "label": "War", "color": Color("c05040")},
	{"id": "politics", "label": "Politics", "color": Color("c0a040")},
	{"id": "battle", "label": "Battle", "color": Color("e06060")},
	{"id": "hero", "label": "Hero", "color": Color("60a0e0")},
	{"id": "economy", "label": "Economy", "color": Color("60c060")},
	{"id": "social", "label": "Social", "color": Color("c060c0")},
]

func _ready() -> void:
	campaign = SandboxHost.campaign
	hide()
	set_process_input(true)

func _process(delta: float) -> void:
	if visible:
		queue_redraw()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.pressed:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			var local_pos := get_local_mouse_position()
			_handle_click(local_pos)
			queue_redraw()
		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			_close()
			queue_redraw()
		elif mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll_offset = max(0.0, scroll_offset - 30.0)
			queue_redraw()
		elif mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var entries := _get_filtered_entries()
			var max_scroll: float = max(0.0, entries.size() * 85.0 - 380.0)
			scroll_offset = min(max_scroll, scroll_offset + 30.0)
			queue_redraw()
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event: InputEventKey = event
		if key_event.keycode == KEY_ESCAPE:
			_close()
			queue_redraw()

func open() -> void:
	scroll_offset = 0.0
	show()
	set_process_input(true)
	queue_redraw()

func _close() -> void:
	hide()
	set_process_input(false)
	queue_redraw()

func _handle_click(local_pos: Vector2) -> void:
	var panel_rect: Rect2 = _get_panel_rect()
	if not panel_rect.has_point(local_pos):
		_close()
		return
	
	# Filter buttons
	for i in range(FILTER_TYPES.size()):
		var filter_rect: Rect2 = _get_filter_rect(i, panel_rect)
		if filter_rect.has_point(local_pos):
			var filter: Dictionary = FILTER_TYPES[i]
			if filter.id == "":
				filter_types.clear()
			elif filter_types.has(filter.id):
				filter_types.erase(filter.id)
			else:
				filter_types.append(filter.id)
			queue_redraw()
			return
	
	# Entry clicks
	var entries := _get_filtered_entries()
	var list_start := _get_list_start(panel_rect)
	for i in range(entries.size()):
		var entry := entries[i]
		var entry_y := list_start.y - scroll_offset + i * ENTRY_HEIGHT
		var entry_rect := Rect2(list_start.x, entry_y, PANEL_WIDTH - 32, ENTRY_HEIGHT - 5.0)
		if entry_rect.has_point(local_pos):
			selected_entry = entry
			_show_entry_detail(entry)
			queue_redraw()
			return

func _get_filtered_entries() -> Array[Dictionary]:
	var world_log := campaign.get_behavior(&"world_log")
	if world_log == null:
		return []
	
	var all_entries: Array[Dictionary] = world_log.recent(200)
	var filtered: Array[Dictionary] = []
	
	for entry in all_entries:
		var entry_type: String = entry.get("type", "")
		if filter_types.size() > 0 and not filter_types.has(entry_type):
			continue
		filtered.append(entry)
	
	return filtered

func _show_entry_detail(entry: Dictionary) -> void:
	# Could show detail panel
	_show_status("Event: %s - %s" % [entry.get("type", ""), entry.get("text_key", "")])

func _show_status(text: String) -> void:
	if has_method("_show_status_global"):
		call("_show_status_global", text)

func _draw() -> void:
	if not visible:
		return
	var panel_rect := _get_panel_rect()
	draw_rect(panel_rect, PANEL_BG)
	draw_rect(panel_rect, PANEL_BORDER, false, 2.0)
	
	_draw_header(panel_rect)
	_draw_filters(panel_rect)
	_draw_entries(panel_rect)

func _get_panel_rect() -> Rect2:
	return Rect2(
		(size.x - PANEL_WIDTH) * 0.5,
		(size.y - PANEL_HEIGHT) * 0.5,
		PANEL_WIDTH,
		PANEL_HEIGHT
	)

func _draw_header(panel_rect: Rect2) -> void:
	var font := ThemeDB.fallback_font
	var y := panel_rect.position.y + 16
	draw_string(font, Vector2(panel_rect.position.x + 16, y), "WORLD NEWS", HORIZONTAL_ALIGNMENT_LEFT, PANEL_WIDTH - 32, 20, GOLD)
	y += 28
	draw_string(font, Vector2(panel_rect.position.x + 16, y), "Click filters to toggle  •  Wheel to scroll", HORIZONTAL_ALIGNMENT_LEFT, PANEL_WIDTH - 32, 12, MUTED)

func _draw_filters(panel_rect: Rect2) -> void:
	var font := ThemeDB.fallback_font
	var filter_y := panel_rect.position.y + 52
	var filter_h := 26.0
	var filter_width := 56.0
	var spacing := 4.0
	var start_x := panel_rect.position.x + 16
	
	draw_string(font, Vector2(start_x, filter_y - 4), "Filters:", HORIZONTAL_ALIGNMENT_LEFT, 60, 12, MUTED)
	
	for i in range(FILTER_TYPES.size()):
		var filter: Dictionary = FILTER_TYPES[i]
		var filter_rect := Rect2(
			start_x + i * (filter_width + spacing),
			filter_y,
			filter_width,
			filter_h
		)
		
		var is_active: bool = filter_types.is_empty() if filter.id == "" else filter_types.has(filter.id)
		var is_hovered: bool = i == _hovered_filter
		
		var bg_color := PANEL_BG
		if is_active:
			bg_color = filter.color
		elif is_hovered:
			bg_color = BTN_HOVER
		else:
			bg_color = BTN_BG
		
		draw_rect(filter_rect, bg_color)
		if is_active:
			draw_rect(filter_rect, filter.color, false, 2.0)
		
		var label_pos := filter_rect.position + Vector2(4, 16)
		draw_string(font, label_pos, filter.label, HORIZONTAL_ALIGNMENT_CENTER, filter_width - 8, 12, 
			PARCHMENT if is_active else MUTED)
		
		_filter_buttons[i] = {"rect": filter_rect, "index": i, "id": filter.id}

func _draw_entries(panel_rect: Rect2) -> void:
	var font := ThemeDB.fallback_font
	var entries: Array[Dictionary] = _get_filtered_entries()
	var list_start := _get_list_start(panel_rect)
	var clip_end := panel_rect.end.y - 20
	
	for i in range(entries.size()):
		var entry: Dictionary = entries[i]
		var entry_y := list_start.y - scroll_offset + i * ENTRY_HEIGHT
		
		# Skip if not visible
		if entry_y + ENTRY_HEIGHT < list_start.y or entry_y > clip_end:
			continue
		
		var entry_rect := Rect2(list_start.x, entry_y, PANEL_WIDTH - 32, ENTRY_HEIGHT - 5.0)
		var is_selected: bool = selected_entry == entry
		
		var bg_color := Color(0, 0, 0, 0)
		if is_selected:
			bg_color = BTN_ACTIVE
		elif i == _hovered_entry:
			bg_color = BTN_HOVER
		
		draw_rect(entry_rect, bg_color)
		if is_selected:
			draw_rect(entry_rect, GOLD, false, 1.0)
		
		# Date
		var day: int = entry.get("day", 0)
		var date_str: String = "Day %d" % day
		if campaign != null:
			var year: int = int(day / 84) + 1
			var day_in_year: int = day % 84
			var season_names: Array[String] = ["Spring", "Summer", "Autumn", "Winter"]
			var season_idx: int = int(day_in_year / 21)
			var season_day: int = (day_in_year % 21) + 1
			date_str = "Year %d, %s %d" % [year, season_names[season_idx], season_day]
		
		draw_string(font, entry_rect.position + Vector2(12, 8), date_str, HORIZONTAL_ALIGNMENT_LEFT, 100, 11, MUTED)
		
		# Type badge
		var entry_type: String = entry.get("type", "")
		var type_color: Color = PARCHMENT
		match entry_type:
			"war": type_color = Color("c05040")
			"politics": type_color = Color("c0a040")
			"battle": type_color = Color("e06060")
			"hero": type_color = Color("60a0e0")
			"economy": type_color = Color("60c060")
			"social": type_color = Color("c060c0")
		
		draw_rect(Rect2(entry_rect.position.x + 110, entry_rect.position.y + 6, 70, 18), type_color, true)
		draw_rect(Rect2(entry_rect.position.x + 110, entry_rect.position.y + 6, 70, 18), type_color, false, 1.0)
		draw_string(font, entry_rect.position + Vector2(114, 20), entry_type.capitalize(), HORIZONTAL_ALIGNMENT_CENTER, 62, 10, Color("101010"))
		
		# Title/Text
		var text_key: String = entry.get("text_key", "")
		var params: Dictionary = entry.get("params", {})
		var display_text: String = text_key
		if params.size() > 0:
			# Simple param substitution
			for key in params:
				display_text = display_text.replace("{%s}" % key, str(params[key]))
		draw_string(font, entry_rect.position + Vector2(12, 32), display_text, HORIZONTAL_ALIGNMENT_LEFT, PANEL_WIDTH - 56, 14, PARCHMENT)
		
		# Actors
		var actors: Array = entry.get("actors", [])
		if actors.size() > 0:
			var actor_text: String = ""
			for j in range(actors.size()):
				if j > 0:
					actor_text += ", "
				actor_text += str(actors[j])
			if actor_text.length() > 40:
				actor_text = actor_text.substr(0, 37) + "..."
			draw_string(font, entry_rect.position + Vector2(12, 52), actor_text, HORIZONTAL_ALIGNMENT_LEFT, PANEL_WIDTH - 56, 11, MUTED)
		
		_entry_buttons[i] = {"rect": entry_rect, "index": i, "entry": entry}

func _get_list_start(panel_rect: Rect2) -> Vector2:
	return Vector2(panel_rect.position.x + 16, panel_rect.position.y + 90)

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseMotion:
		_update_hover(event.position)
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll_offset = max(0.0, scroll_offset - 30.0)
			queue_redraw()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var entries: Array[Dictionary] = _get_filtered_entries()
			var max_scroll: float = max(0.0, entries.size() * 85.0 - 380.0)
			scroll_offset = min(max_scroll, scroll_offset + 30.0)
			queue_redraw()

func _update_hover(local_pos: Vector2) -> void:
	var panel_rect := _get_panel_rect()
	
	_hovered_filter = -1
	for i in range(FILTER_TYPES.size()):
		var filter_rect := _get_filter_rect(i, panel_rect)
		if filter_rect.has_point(local_pos):
			_hovered_filter = i
			break
	
	_hovered_entry = -1
	var entries := _get_filtered_entries()
	var list_start := _get_list_start(panel_rect)
	for i in range(entries.size()):
		var entry_y := list_start.y - scroll_offset + i * ENTRY_HEIGHT
		var entry_rect := Rect2(list_start.x, entry_y, PANEL_WIDTH - 32, ENTRY_HEIGHT - 5.0)
		if entry_rect.has_point(local_pos):
			_hovered_entry = i
			break

func _get_filter_rect(index: int, panel_rect: Rect2) -> Rect2:
	var filter_width := 56.0
	var spacing := 4.0
	var start_x := panel_rect.position.x + 16 + 60
	return Rect2(
		start_x + index * (filter_width + spacing),
		panel_rect.position.y + 52,
		filter_width,
		26.0
	)
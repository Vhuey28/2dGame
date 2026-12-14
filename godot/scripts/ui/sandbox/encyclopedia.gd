class_name Encyclopedia
extends Control
## Encyclopedia UI: heroes, clans, kingdoms, settlements, factions.

const PANEL_WIDTH := 600.0
const PANEL_HEIGHT := 600.0
const PADDING := 16.0
const ENTRY_HEIGHT := 28.0

signal entry_selected(entry_type, entry_id)

var campaign: Campaign
var current_category: String = "heroes"
var search_text: String = ""
var scroll_offset: float = 0.0
var selected_entry_id: StringName = &""

const CATEGORIES := [
	{"id": "heroes", "label": "Heroes", "icon": "👤"},
	{"id": "clans", "label": "Clans", "icon": "🏰"},
	{"id": "kingdoms", "label": "Kingdoms", "icon": "👑"},
	{"id": "settlements", "label": "Settlements", "icon": "🏙️"},
	{"id": "factions", "label": "Factions", "icon": "⚔️"},
]

const PANEL_BG := Color(0.02, 0.035, 0.05, 0.98)
const PANEL_BORDER := Color("705b3c")
const GOLD := Color("e1be69")
const PARCHMENT := Color("e8e8e0")
const MUTED := Color("aab4bc")
const BTN_BG := Color(0.06, 0.09, 0.12, 0.95)
const BTN_HOVER := Color(0.12, 0.18, 0.24, 0.95)
const BTN_ACTIVE := Color(0.18, 0.25, 0.15, 0.95)
const SEARCH_BG := Color(0.04, 0.06, 0.08, 0.95)

var _hovered_category: int = -1
var _hovered_entry: int = -1
var _category_buttons: Array[Dictionary] = []
var _entry_buttons: Array[Dictionary] = []
var _filtered_entries: Array[Dictionary] = []

func _ready() -> void:
	campaign = SandboxHost.campaign
	hide()
	set_process_input(true)
	_update_filtered_entries()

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
			var max_scroll: float = max(0.0, _filtered_entries.size() * 30.0 - 480.0)
			scroll_offset = min(max_scroll, scroll_offset + 30.0)
			queue_redraw()
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event: InputEventKey = event
		if key_event.keycode == KEY_ESCAPE:
			_close()
			queue_redraw()
		if key_event.keycode == KEY_BACKSPACE:
			if search_text.length() > 0:
				search_text = search_text.substr(0, search_text.length() - 1)
				_update_filtered_entries()
				scroll_offset = 0.0
				queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event: InputEventKey = event
		if key_event.unicode > 0 and key_event.unicode < 128:
			var char: String = String.chr(key_event.unicode)
			# Check if printable (not control character)
			if char.length() == 1 and char.to_lower() != char.to_upper() or char in "0123456789 ,.!?@#$%^&*()-_=+[]{}|;:'\"<>/\\":
				search_text += char.to_lower()
				_update_filtered_entries()
				scroll_offset = 0.0
				queue_redraw()

func open() -> void:
	current_category = "heroes"
	search_text = ""
	scroll_offset = 0.0
	selected_entry_id = &""
	_update_filtered_entries()
	show()
	set_process_input(true)
	queue_redraw()

func _close() -> void:
	hide()
	set_process_input(false)
	queue_redraw()

func _handle_click(local_pos: Vector2) -> void:
	var panel_rect := _get_panel_rect()
	if not panel_rect.has_point(local_pos):
		_close()
		return
	
	# Category tabs
	for i in range(CATEGORIES.size()):
		var cat_rect := _get_category_rect(i, panel_rect)
		if cat_rect.has_point(local_pos):
			current_category = CATEGORIES[i].id
			search_text = ""
			scroll_offset = 0.0
			_update_filtered_entries()
			queue_redraw()
			return
	
	# Search box
	var search_rect := _get_search_rect(panel_rect)
	if search_rect.has_point(local_pos):
		# Clicked in search - handled by keyboard
		return
	
	# Entry list
	var list_start := _get_list_start(panel_rect)
	for i in range(_filtered_entries.size()):
		var entry_rect := Rect2(
			list_start.x,
			list_start.y - scroll_offset + i * 30.0,
			panel_rect.size.x - 32.0,
			28.0
		)
		if entry_rect.has_point(local_pos):
			var entry := _filtered_entries[i]
			selected_entry_id = entry.id
			emit_signal("entry_selected", current_category, entry.id)
			_show_entry_detail(entry)
			queue_redraw()
			return

func _update_filtered_entries() -> void:
	_filtered_entries.clear()
	
	var entries: Array = []
	
	match current_category:
		"heroes":
			for raw_hero in campaign.heroes():
				var hero: CampaignHero = raw_hero
				if search_text != "" and not hero.name.to_lower().contains(search_text):
					continue
				var kingdom_name := ""
				if hero.kingdom_id != &"":
					var k: CampaignKingdom = campaign.get_kingdom(hero.kingdom_id)
					kingdom_name = k.name if k != null else ""
				entries.append({
					"id": hero.id,
					"name": hero.name,
					"sub": "%s  •  %s  •  %s" % [hero.culture, hero.occupation, kingdom_name],
					"data": hero
				})
		
		"clans":
			for raw_clan in campaign.clans():
				var clan: CampaignClan = raw_clan
				if search_text != "" and not clan.name.to_lower().contains(search_text):
					continue
				var kingdom_name := ""
				if clan.kingdom_id != &"":
					var k: CampaignKingdom = campaign.get_kingdom(clan.kingdom_id)
					kingdom_name = k.name if k != null else "Independent"
				entries.append({
					"id": clan.id,
					"name": clan.name,
					"sub": "Tier %d  •  %s  •  %d members" % [clan.tier, kingdom_name, clan.member_ids.size()],
					"data": clan
				})
		
		"kingdoms":
			for raw_kingdom in campaign.kingdoms():
				var kingdom: CampaignKingdom = raw_kingdom
				if search_text != "" and not kingdom.name.to_lower().contains(search_text):
					continue
				var ruler := campaign.get_hero(kingdom.ruler_hero_id)
				entries.append({
					"id": kingdom.id,
					"name": kingdom.name,
					"sub": "Ruler: %s  •  Fiefs: %d  •  Clans: %d" % [ruler.name if ruler != null else "Unknown", kingdom.settlement_ids.size(), kingdom.clan_ids.size()],
					"data": kingdom
				})
		
		"settlements":
			for raw_settlement in campaign.settlements():
				var settlement: CampaignSettlement = raw_settlement
				if search_text != "" and not settlement.name.to_lower().contains(search_text):
					continue
				var owner := campaign.get_clan(settlement.owner_clan_id)
				entries.append({
					"id": settlement.id,
					"name": settlement.name,
					"sub": "%s  •  %s  •  Pop: %d" % [settlement.kind.capitalize(), owner.name if owner != null else "None", settlement.population],
					"data": settlement
				})
		
		"factions":
			# Kingdoms + minor factions
			for raw_kingdom in campaign.kingdoms():
				var kingdom: CampaignKingdom = raw_kingdom
				if search_text != "" and not kingdom.name.to_lower().contains(search_text):
					continue
				var wars := 0
				for war_key in campaign.registry.wars:
					var war: CampaignWarState = campaign.registry.wars[war_key]
					if war.state == "WAR" and (war.faction_a == kingdom.id or war.faction_b == kingdom.id):
						wars += 1
				entries.append({
					"id": kingdom.id,
					"name": kingdom.name,
					"sub": "Kingdom  •  Wars: %d  •  Treasury: %d" % [wars, kingdom.treasury],
					"data": kingdom,
					"type": "kingdom"
				})
	
	_filtered_entries = entries

func _show_entry_detail(entry: Dictionary) -> void:
	# Could open a detail panel - for now just show status
	_show_status("Selected: %s" % entry.name)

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
	_draw_categories(panel_rect)
	_draw_search(panel_rect)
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
	draw_string(font, Vector2(panel_rect.position.x + 16, y), "ENCYCLOPEDIA", HORIZONTAL_ALIGNMENT_LEFT, PANEL_WIDTH - 32, 20, GOLD)
	y += 28
	draw_string(font, Vector2(panel_rect.position.x + 16, y), "Click entry for details  •  Type to search  •  Wheel to scroll", HORIZONTAL_ALIGNMENT_LEFT, PANEL_WIDTH - 32, 12, MUTED)

func _draw_categories(panel_rect: Rect2) -> void:
	var font := ThemeDB.fallback_font
	var cat_y := panel_rect.position.y + 52
	var cat_h := 28.0
	var cat_width := PANEL_WIDTH / CATEGORIES.size()
	
	for i in range(CATEGORIES.size()):
		var cat: Dictionary = CATEGORIES[i]
		var cat_rect := Rect2(
			panel_rect.position.x + i * cat_width,
			cat_y,
			cat_width,
			cat_h
		)
		
		var is_selected: bool = cat.id == current_category
		var is_hovered: bool = i == _hovered_category
		
		var bg_color := PANEL_BG
		if is_selected:
			bg_color = BTN_ACTIVE
		elif is_hovered:
			bg_color = BTN_HOVER
		else:
			bg_color = BTN_BG
		
		draw_rect(cat_rect, bg_color)
		if is_selected:
			draw_rect(cat_rect, GOLD, false, 2.0)
		
		var label_pos := cat_rect.position + Vector2(8, 18)
		draw_string(font, label_pos, "%s %s" % [cat.icon, cat.label], HORIZONTAL_ALIGNMENT_LEFT, cat_width - 16, 14, 
			GOLD if is_selected else PARCHMENT)
		
		_category_buttons[i] = {"rect": cat_rect, "index": i}

func _draw_search(panel_rect: Rect2) -> void:
	var font := ThemeDB.fallback_font
	var search_rect := _get_search_rect(panel_rect)
	draw_rect(search_rect, SEARCH_BG)
	draw_rect(search_rect, PANEL_BORDER, false, 1.0)
	
	var search_label := "Search: %s" % search_text
	if search_text.is_empty():
		search_label = "Search..."
	
	draw_string(font, search_rect.position + Vector2(12, 18), search_label, HORIZONTAL_ALIGNMENT_LEFT, search_rect.size.x - 24, 14, 
		PARCHMENT if search_text != "" else MUTED)

func _get_search_rect(panel_rect: Rect2) -> Rect2:
	return Rect2(
		panel_rect.position.x + 16,
		panel_rect.position.y + 86,
		PANEL_WIDTH - 32,
		28.0
	)

func _draw_entries(panel_rect: Rect2) -> void:
	var font := ThemeDB.fallback_font
	var list_start := _get_list_start(panel_rect)
	var clip_rect := Rect2(list_start.x, list_start.y, PANEL_WIDTH - 32, PANEL_HEIGHT - 140)
	
	# Draw clipping rect for scroll
	draw_rect(clip_rect, Color(0, 0, 0, 0), false, 1.0)  # Invisible clipping
	
	for i in range(_filtered_entries.size()):
		var entry: Dictionary = _filtered_entries[i]
		var entry_y := list_start.y - scroll_offset + i * 30.0
		
		# Skip if not visible
		if entry_y + 28.0 < clip_rect.position.y or entry_y > clip_rect.end.y:
			continue
		
		var entry_rect := Rect2(list_start.x, entry_y, PANEL_WIDTH - 32, 28.0)
		var is_selected: bool = entry.id == selected_entry_id
		
		var bg_color := Color(0, 0, 0, 0)
		if is_selected:
			bg_color = BTN_ACTIVE
		elif i == _hovered_entry:
			bg_color = BTN_HOVER
		
		draw_rect(entry_rect, bg_color)
		if is_selected:
			draw_rect(entry_rect, GOLD, false, 1.0)
		
		draw_string(font, entry_rect.position + Vector2(8, 18), entry.name, HORIZONTAL_ALIGNMENT_LEFT, entry_rect.size.x - 16, 14, 
			GOLD if is_selected else PARCHMENT)
		draw_string(font, entry_rect.position + Vector2(8 + 200, 18), entry.sub, HORIZONTAL_ALIGNMENT_LEFT, entry_rect.size.x - 216, 12, MUTED)
		
		_entry_buttons[i] = {"rect": entry_rect, "index": i, "id": entry.id}

func _get_list_start(panel_rect: Rect2) -> Vector2:
	return Vector2(panel_rect.position.x + 16, panel_rect.position.y + 120)

func _update_hover(local_pos: Vector2) -> void:
	var panel_rect := _get_panel_rect()
	
	_hovered_category = -1
	for i in range(CATEGORIES.size()):
		var cat_rect := _get_category_rect(i, panel_rect)
		if cat_rect.has_point(local_pos):
			_hovered_category = i
			break
	
	_hovered_entry = -1
	var list_start := _get_list_start(panel_rect)
	for i in range(_filtered_entries.size()):
		var entry_y := list_start.y - scroll_offset + i * 30.0
		var entry_rect := Rect2(list_start.x, entry_y, PANEL_WIDTH - 32, 28.0)
		if entry_rect.has_point(local_pos):
			_hovered_entry = i
			break

func _get_category_rect(index: int, panel_rect: Rect2) -> Rect2:
	var cat_width := PANEL_WIDTH / CATEGORIES.size()
	return Rect2(
		panel_rect.position.x + index * cat_width,
		panel_rect.position.y + 52,
		cat_width,
		28.0
	)
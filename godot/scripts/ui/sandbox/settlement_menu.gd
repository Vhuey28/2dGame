class_name SettlementMenu
extends Control
## Settlement interaction UI: trade, recruit, tavern, garrison, wait, etc.

const PANEL_WIDTH := 420.0
const PANEL_HEIGHT := 500.0
const BUTTON_HEIGHT := 38.0
const PADDING := 16.0

signal settlement_entered(settlement_id)
signal settlement_exited(settlement_id)

var campaign: Campaign
var current_settlement: CampaignSettlement
var selected_tab: String = "overview"
var sub_menu: Control = null

var _hovered_tab: int = -1
var _hovered_button: int = -1
var _tab_buttons: Array[Dictionary] = []
var _content_buttons: Array[Dictionary] = []

const TABS := [
	{"id": "overview", "label": "Overview", "icon": "🏛️"},
	{"id": "trade", "label": "Trade", "icon": "💰"},
	{"id": "recruit", "label": "Recruit", "icon": "⚔️"},
	{"id": "tavern", "label": "Tavern", "icon": "🍻"},
	{"id": "garrison", "label": "Garrison", "icon": "🏰"},
	{"id": "wait", "label": "Wait", "icon": "🕐"},
]

const PANEL_BG := Color(0.02, 0.035, 0.05, 0.98)
const PANEL_BORDER := Color("705b3c")
const GOLD := Color("e1be69")
const PARCHMENT := Color("e8e8e0")
const MUTED := Color("aab4bc")
const BTN_BG := Color(0.06, 0.09, 0.12, 0.95)
const BTN_HOVER := Color(0.12, 0.18, 0.24, 0.95)
const BTN_ACTIVE := Color(0.18, 0.25, 0.15, 0.95)

var _sub_menu: Control = null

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
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event: InputEventKey = event
		if key_event.keycode == KEY_ESCAPE:
			_close()
			queue_redraw()

func open_for(settlement: CampaignSettlement) -> void:
	current_settlement = settlement
	selected_tab = "overview"
	_sub_menu = null
	_hovered_tab = -1
	_hovered_button = -1
	show()
	emit_signal("settlement_entered", settlement.id)
	set_process_input(true)
	queue_redraw()

func _close() -> void:
	if current_settlement != null:
		emit_signal("settlement_exited", current_settlement.id)
	hide()
	current_settlement = null
	_sub_menu = null
	set_process_input(false)
	queue_redraw()

func _handle_click(local_pos: Vector2) -> void:
	var panel_rect := _get_panel_rect()
	if not panel_rect.has_point(local_pos):
		_close()
		return
	
	# Check tab clicks
	for i in range(TABS.size()):
		var tab_rect := _get_tab_rect(i, panel_rect)
		if tab_rect.has_point(local_pos):
			selected_tab = TABS[i].id
			_sub_menu = null
			queue_redraw()
			return
	
	# Check content buttons
	if _content_buttons.size() > 0:
		for i in range(_content_buttons.size()):
			var btn := _content_buttons[i]
			if btn.rect.has_point(local_pos):
				_handle_content_button(btn)
				return

func _handle_content_button(btn: Dictionary) -> void:
	match btn.action:
		"buy_item":
			_show_buy_dialog(btn.item_id)
		"sell_item":
			_show_sell_dialog(btn.item_id)
		"recruit_troop":
			_recruit_troop(btn.troop_id)
		"enter_tavern":
			selected_tab = "tavern"
			_sub_menu = btn.data
		"hire_companion":
			_hire_companion(btn.hero_id)
		"manage_garrison":
			selected_tab = "garrison"
			_sub_menu = btn.data
		"wait_hours":
			_wait(btn.hours)
		_:
			pass

func _show_buy_dialog(item_id: StringName) -> void:
	var market: CampaignMarket = campaign.get_market(current_settlement.id)
	if market == null:
		return
	var item: CampaignItemType = campaign.catalog.get_item(item_id)
	if item == null:
		return
	var price: int = market.get_buy_price(item_id)
	_show_confirmation("Buy %s for %d?" % [item.name, price], func(confirmed: bool) -> void:
		if confirmed:
			var result: Dictionary = campaign.buy_item(current_settlement.id, item_id, 1)
			if result.ok:
				_show_status("Purchased 1 %s." % item.name)
			else:
				_show_status("Failed: %s" % result.reason)
		queue_redraw()
	)

func _show_sell_dialog(item_id: StringName) -> void:
	var market: CampaignMarket = campaign.get_market(current_settlement.id)
	if market == null:
		return
	var item: CampaignItemType = campaign.catalog.get_item(item_id)
	if item == null:
		return
	var hero: CampaignHero = campaign.get_player_hero()
	var count: int = hero.items.get(item_id, 0) if hero != null else 0
	if count <= 0:
		_show_status("You have none to sell.")
		return
	var price: int = market.get_sell_price(item_id)
	_show_confirmation("Sell %s for %d?" % [item.name, price], func(confirmed: bool) -> void:
		if confirmed:
			var result: Dictionary = campaign.sell_item(current_settlement.id, item_id, 1)
			if result.ok:
				_show_status("Sold 1 %s." % item.name)
			else:
				_show_status("Failed: %s" % result.reason)
		queue_redraw()
	)

func _recruit_troop(troop_id: StringName) -> void:
	var troop: CampaignTroopType = campaign.catalog.get_troop(troop_id)
	if troop == null:
		return
	var result: Dictionary = campaign.recruit_from_settlement(current_settlement.id, 1, troop_id)
	if result.ok:
		_show_status("Recruited 1 %s." % troop.name)
	else:
		_show_status("Failed: %s" % result.reason)
	queue_redraw()

func _hire_companion(hero_id: StringName) -> void:
	var hero: CampaignHero = campaign.get_hero(hero_id)
	if hero == null:
		return
	var cost: int = 500 + 100 * _sum_skills(hero)
	var result: Dictionary = campaign.accept_contract(hero_id) # Reusing contract system for now
	if result.ok:
		_show_status("Hired %s for %d gold." % [hero.name, cost])
	else:
		_show_status("Failed to hire.")
	queue_redraw()

func _sum_skills(hero: CampaignHero) -> int:
	var sum: int = 0
	for skill_id in hero.skills:
		sum += hero.skills[skill_id]
	return sum

func _wait(hours: int) -> void:
	campaign.advance_hours(float(hours))
	_show_status("Waited %d hours." % hours)

func _show_status(text: String) -> void:
	if has_method("_show_status_global"):
		call("_show_status_global", text)

func _show_confirmation(text: String, callback: Callable) -> void:
	# Simple modal - in a real implementation this would be a proper dialog
	var confirmed := true # For now auto-confirm
	if confirmed:
		callback.call(true)

func _draw() -> void:
	if not visible or current_settlement == null:
		return
	var panel_rect := _get_panel_rect()
	draw_rect(panel_rect, PANEL_BG)
	draw_rect(panel_rect, PANEL_BORDER, false, 2.0)
	
	_draw_tabs(panel_rect)
	_draw_content(panel_rect)

func _get_panel_rect() -> Rect2:
	return Rect2(
		(size.x - PANEL_WIDTH) * 0.5,
		(size.y - PANEL_HEIGHT) * 0.5,
		PANEL_WIDTH,
		PANEL_HEIGHT
	)

func _draw_tabs(panel_rect: Rect2) -> void:
	var font := ThemeDB.fallback_font
	var tab_width: float = PANEL_WIDTH / TABS.size()
	var tab_y: float = panel_rect.position.y + PADDING
	var tab_h: float = 30.0
	
	for i in range(TABS.size()):
		var tab: Dictionary = TABS[i]
		var tab_rect := Rect2(
			panel_rect.position.x + i * tab_width,
			tab_y,
			tab_width,
			tab_h
		)
		
		var is_selected: bool = tab.id == selected_tab
		var is_hovered: bool = i == _hovered_tab
		
		var bg_color := PANEL_BG
		if is_selected:
			bg_color = BTN_ACTIVE
		elif is_hovered:
			bg_color = BTN_HOVER
		else:
			bg_color = BTN_BG
		
		draw_rect(tab_rect, bg_color)
		if is_selected:
			draw_rect(tab_rect, GOLD, false, 2.0)
		
		var label_pos := tab_rect.position + Vector2(8, 20)
		draw_string(font, label_pos, "%s %s" % [tab.icon, tab.label], HORIZONTAL_ALIGNMENT_LEFT, tab_width - 16, 14, 
			GOLD if is_selected else PARCHMENT)
		
		_tab_buttons[i] = {"rect": tab_rect, "index": i}

func _draw_content(panel_rect: Rect2) -> void:
	var font := ThemeDB.fallback_font
	var content_x := panel_rect.position.x + PADDING
	var content_y := panel_rect.position.y + 50
	var content_width := PANEL_WIDTH - PADDING * 2
	var line_height := 22.0
	
	_content_buttons.clear()
	
	match selected_tab:
		"overview":
			_draw_overview(content_x, content_y, content_width, line_height)
		"trade":
			_draw_trade(content_x, content_y, content_width, line_height)
		"recruit":
			_draw_recruit(content_x, content_y, content_width, line_height)
		"tavern":
			_draw_tavern(content_x, content_y, content_width, line_height)
		"garrison":
			_draw_garrison(content_x, content_y, content_width, line_height)
		"wait":
			_draw_wait(content_x, content_y, content_width, line_height)

func _draw_overview(x: float, y: float, width: float, line_h: float) -> void:
	var font := ThemeDB.fallback_font
	var s := current_settlement
	
	draw_string(font, Vector2(x, y), s.name, HORIZONTAL_ALIGNMENT_LEFT, width, 18, GOLD)
	y += line_h
	draw_string(font, Vector2(x, y), "%s  •  %s" % [s.kind.capitalize(), _get_realm_name(s.kingdom_id)], HORIZONTAL_ALIGNMENT_LEFT, width, 13, MUTED)
	y += line_h + 4
	
	var stats := [
		"Population: %d" % s.population,
		"Prosperity: %.0f" % s.prosperity,
		"Loyalty: %.0f" % s.loyalty,
		"Security: %.0f" % s.security,
		"Food Security: %.0f%%" % (s.food_security * 100),
		"Hearth: %.0f" % s.hearth,
	]
	for stat in stats:
		draw_string(font, Vector2(x, y), stat, HORIZONTAL_ALIGNMENT_LEFT, width, 13, PARCHMENT)
		y += line_h
	
	# Garrison info
	var garrison_party := s.garrison_party
	if garrison_party != null:
		y += 8
		draw_string(font, Vector2(x, y), "Garrison: %d troops" % garrison_party.troops.total_count(), HORIZONTAL_ALIGNMENT_LEFT, width, 13, PARCHMENT)
		y += line_h
		draw_string(font, Vector2(x, y), "Morale: %.0f" % garrison_party.morale, HORIZONTAL_ALIGNMENT_LEFT, width, 13, PARCHMENT)
	
	# Notable count
	var notable_count := 0
	var notable_behavior := campaign.get_behavior(&"notable")
	if notable_behavior != null:
		notable_count = notable_behavior.get_notables_in_settlement(s.id).size()
	draw_string(font, Vector2(x, y), "Notables: %d" % notable_count, HORIZONTAL_ALIGNMENT_LEFT, width, 13, MUTED)

func _draw_trade(x: float, y: float, width: float, line_h: float) -> void:
	var font := ThemeDB.fallback_font
	var market: CampaignMarket = campaign.get_market(current_settlement.id)
	var hero: CampaignHero = campaign.get_player_hero()
	
	if market == null:
		draw_string(font, Vector2(x, y), "No market here.", HORIZONTAL_ALIGNMENT_LEFT, width, 14, MUTED)
		return
	
	var gold: int = campaign.player_gold()
	draw_string(font, Vector2(x, y), "Your gold: %d" % gold, HORIZONTAL_ALIGNMENT_LEFT, width, 14, GOLD)
	y += line_h + 4
	
	draw_string(font, Vector2(x, y), "Market Items:", HORIZONTAL_ALIGNMENT_LEFT, width, 14, PARCHMENT)
	y += line_h
	
	var item_ids: Array = market.stock.keys()
	item_ids.sort()
	
	for item_id_str in item_ids:
		var item_id := StringName(item_id_str)
		var item: CampaignItemType = campaign.catalog.get_item(item_id)
		if item == null:
			continue
		var stock: int = market.get_stock(item_id)
		var demand: int = market.get_demand(item_id)
		var buy_price: int = market.get_buy_price(item_id)
		var sell_price: int = market.get_sell_price(item_id)
		
		var can_buy: bool = stock > 0 and gold >= buy_price
		var hero_count: int = hero.items.get(item_id, 0) if hero != null else 0
		var can_sell: bool = hero_count > 0
		
		var line := "%s  x%d  Buy: %d  Sell: %d" % [item.name, stock, buy_price, sell_price]
		var color := PARCHMENT
		if can_buy:
			color = Color("8ff0a0")
		elif can_sell:
			color = Color("f0c080")
		else:
			color = MUTED
		
		var btn_rect := Rect2(x, y, width, line_h)
		_content_buttons.append({"rect": btn_rect, "action": "buy_item", "item_id": item_id, "enabled": can_buy})
		
		draw_string(font, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, width, 12, color)
		y += line_h
		
		if y > 400:
			break

func _draw_recruit(x: float, y: float, width: float, line_h: float) -> void:
	var font := ThemeDB.fallback_font
	var economy: CampaignEconomyBehavior = campaign.economy
	if economy == null:
		draw_string(font, Vector2(x, y), "Economy not loaded.", HORIZONTAL_ALIGNMENT_LEFT, width, 14, MUTED)
		return
	
	var recruit_pool: Dictionary = economy.get_recruit_pool(current_settlement.id)
	if recruit_pool == null or recruit_pool.is_empty():
		draw_string(font, Vector2(x, y), "No recruits available.", HORIZONTAL_ALIGNMENT_LEFT, width, 14, MUTED)
		return
	
	var gold: int = campaign.player_gold()
	draw_string(font, Vector2(x, y), "Your gold: %d" % gold, HORIZONTAL_ALIGNMENT_LEFT, width, 14, GOLD)
	y += line_h + 4
	
	draw_string(font, Vector2(x, y), "Available Recruits:", HORIZONTAL_ALIGNMENT_LEFT, width, 14, PARCHMENT)
	y += line_h
	
	for troop_id_str in recruit_pool:
		var troop_id := StringName(troop_id_str)
		var troop: CampaignTroopType = campaign.catalog.get_troop(troop_id)
		if troop == null:
			continue
		var count: int = recruit_pool[troop_id_str]
		var cost: int = troop.recruit_cost
		var can_afford: bool = gold >= cost and count > 0
		
		var line := "%s  x%d  Cost: %d" % [troop.name, count, cost]
		var color := PARCHMENT if can_afford else MUTED
		
		var btn_rect := Rect2(x, y, width, line_h)
		_content_buttons.append({"rect": btn_rect, "action": "recruit_troop", "troop_id": troop_id, "enabled": can_afford})
		
		draw_string(font, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, width, 12, color)
		y += line_h
		
		if y > 400:
			break

func _draw_tavern(x: float, y: float, width: float, line_h: float) -> void:
	var font := ThemeDB.fallback_font
	var wanderer_behavior: CampaignWandererBehavior = campaign.get_behavior(&"wanderer")
	var companions: Array[CampaignHero] = []
	
	if wanderer_behavior != null:
		companions = wanderer_behavior.get_companions_at(current_settlement.id)
	
	if companions.is_empty():
		draw_string(font, Vector2(x, y), "No wanderers here today.", HORIZONTAL_ALIGNMENT_LEFT, width, 14, MUTED)
		y += line_h + 4
		draw_string(font, Vector2(x, y), "Check back later...", HORIZONTAL_ALIGNMENT_LEFT, width, 13, MUTED)
		return
	
	draw_string(font, Vector2(x, y), "Wanderers seeking employment:", HORIZONTAL_ALIGNMENT_LEFT, width, 14, PARCHMENT)
	y += line_h
	
	for hero in companions:
		var cost: int = 500 + 100 * _sum_skills(hero)
		var skills: Array[String] = []
		for skill_id in hero.skills:
			if hero.skills[skill_id] > 50:
				skills.append("%s %d" % [skill_id.capitalize(), hero.skills[skill_id]])
		var skill_text := ", ".join(skills)
		if skill_text.is_empty():
			skill_text = "No notable skills"
		
		var btn_rect := Rect2(x, y, width, line_h * 2)
		_content_buttons.append({"rect": btn_rect, "action": "hire_companion", "hero_id": hero.id})
		
		draw_string(font, Vector2(x, y), "%s  •  %d gold" % [hero.name, cost], HORIZONTAL_ALIGNMENT_LEFT, width, 13, GOLD)
		y += line_h
		draw_string(font, Vector2(x + 12, y), skill_text, HORIZONTAL_ALIGNMENT_LEFT, width - 12, 11, MUTED)
		y += line_h + 4
		
		if y > 380:
			break

func _draw_garrison(x: float, y: float, width: float, line_h: float) -> void:
	var font := ThemeDB.fallback_font
	var s: CampaignSettlement = current_settlement
	var player_hero: CampaignHero = campaign.get_player_hero()
	
	# Check if player owns this settlement
	var owns: bool = false
	if player_hero != null:
		var player_clan: CampaignClan = campaign.get_clan(player_hero.clan_id)
		if player_clan != null and player_clan.id == s.owner_clan_id:
			owns = true
	
	if not owns:
		draw_string(font, Vector2(x, y), "You do not own this settlement.", HORIZONTAL_ALIGNMENT_LEFT, width, 14, MUTED)
		y += line_h + 4
		draw_string(font, Vector2(x, y), "Capture it to manage the garrison.", HORIZONTAL_ALIGNMENT_LEFT, width, 13, MUTED)
		return
	
	var garrison_party: CampaignMobileParty = s.garrison_party
	if garrison_party == null:
		draw_string(font, Vector2(x, y), "No garrison assigned.", HORIZONTAL_ALIGNMENT_LEFT, width, 14, MUTED)
		return
	
	draw_string(font, Vector2(x, y), "Garrison: %s" % garrison_party.name, HORIZONTAL_ALIGNMENT_LEFT, width, 14, GOLD)
	y += line_h
	draw_string(font, Vector2(x, y), "Troops: %d  •  Morale: %.0f" % [garrison_party.troops.total_count(), garrison_party.morale], HORIZONTAL_ALIGNMENT_LEFT, width, 13, PARCHMENT)
	y += line_h
	
	# Troop composition
	draw_string(font, Vector2(x, y), "Composition:", HORIZONTAL_ALIGNMENT_LEFT, width, 13, PARCHMENT)
	y += line_h
	for raw_entry in garrison_party.troops.entries:
		var entry: Dictionary = raw_entry
		var troop_id := StringName(String(entry.get("troop_type", "")))
		var troop: CampaignTroopType = campaign.catalog.get_troop(troop_id)
		var count: int = int(entry.get("count", 0))
		var wounded: int = int(entry.get("wounded", 0))
		if troop != null and count > 0:
			var line := "%s  x%d" % [troop.name, count]
			if wounded > 0:
				line += "  (%d wounded)" % wounded
			draw_string(font, Vector2(x + 12, y), line, HORIZONTAL_ALIGNMENT_LEFT, width - 12, 12, PARCHMENT)
			y += line_h
	
	y += 8
	draw_string(font, Vector2(x, y), "Garrison management:", HORIZONTAL_ALIGNMENT_LEFT, width, 13, PARCHMENT)
	y += line_h
	
	var btn_rect := Rect2(x, y, width, BUTTON_HEIGHT)
	_content_buttons.append({"rect": btn_rect, "action": "manage_garrison", "data": "reinforce"})
	draw_rect(btn_rect, BTN_BG)
	draw_string(font, btn_rect.position + Vector2(8, 24), "Reinforce from party", HORIZONTAL_ALIGNMENT_LEFT, width, 13, PARCHMENT)
	y += BUTTON_HEIGHT + 4
	
	btn_rect = Rect2(x, y, width, BUTTON_HEIGHT)
	_content_buttons.append({"rect": btn_rect, "action": "manage_garrison", "data": "withdraw"})
	draw_rect(btn_rect, BTN_BG)
	draw_string(font, btn_rect.position + Vector2(8, 24), "Withdraw troops", HORIZONTAL_ALIGNMENT_LEFT, width, 13, PARCHMENT)

func _draw_wait(x: float, y: float, width: float, line_h: float) -> void:
	var font := ThemeDB.fallback_font
	
	draw_string(font, Vector2(x, y), "Wait and rest your party.", HORIZONTAL_ALIGNMENT_LEFT, width, 14, PARCHMENT)
	y += line_h + 8
	
	var wait_options := [
		{"hours": 6, "label": "6 hours (Dawn/Dusk)"},
		{"hours": 12, "label": "12 hours (Half day)"},
		{"hours": 24, "label": "24 hours (Full day)"},
		{"hours": 72, "label": "72 hours (3 days)"},
	]
	
	for opt in wait_options:
		var btn_rect := Rect2(x, y, width, BUTTON_HEIGHT)
		_content_buttons.append({"rect": btn_rect, "action": "wait_hours", "hours": opt.hours})
		
		var can_afford := true # Always can wait
		var color := PARCHMENT if can_afford else MUTED
		
		draw_rect(btn_rect, BTN_BG)
		draw_string(font, btn_rect.position + Vector2(8, 24), opt.label, HORIZONTAL_ALIGNMENT_LEFT, width, 13, color)
		y += BUTTON_HEIGHT + 4

func _get_realm_name(kingdom_id: StringName) -> String:
	if kingdom_id == &"":
		return "Independent"
	var kingdom := campaign.get_kingdom(kingdom_id)
	return kingdom.name if kingdom != null else String(kingdom_id)

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseMotion:
		_update_hover(event.position)
		queue_redraw()

func _update_hover(local_pos: Vector2) -> void:
	var panel_rect := _get_panel_rect()
	if not panel_rect.has_point(local_pos):
		_hovered_tab = -1
		_hovered_button = -1
		return
	
	_hovered_tab = -1
	for i in range(TABS.size()):
		var tab_rect := _get_tab_rect(i, panel_rect)
		if tab_rect.has_point(local_pos):
			_hovered_tab = i
			break
	
	_hovered_button = -1
	for i in range(_content_buttons.size()):
		var btn := _content_buttons[i]
		if btn.rect.has_point(local_pos):
			_hovered_button = i
			break

func _get_tab_rect(index: int, panel_rect: Rect2) -> Rect2:
	var tab_width := PANEL_WIDTH / TABS.size()
	return Rect2(
		panel_rect.position.x + index * tab_width,
		panel_rect.position.y + PADDING,
		tab_width,
		30.0
	)
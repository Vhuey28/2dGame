extends Control
## Minimal Phase 2 sandbox view: terrain, pooled parties, date, speed controls,
## player movement, save/load, and an explained party-speed tooltip.
##
## This is deliberately separate from the legacy campaign screen. It is the
## first runnable surface for the new Campaign root and the place where later
## UI work can be tested without destabilising the existing campaign UI.

signal exit_requested

const MAP_BOUNDS := Rect2(0, 0, 1280, 800)
const MAP_MARGIN := 28.0
const TOP_BAR := 72.0
const BOTTOM_BAR := 52.0

const GOLD := Color("e1be69")
const PARCHMENT := Color("e8e8e0")
const MUTED := Color("aab4bc")
const INK := Color("0c1218")
const PANEL := Color(0.035, 0.06, 0.08, 0.94)
const PANEL_BORDER := Color("705b3c")

var campaign: Campaign
var visual_pool: CampaignPartyVisualPool
var settlement_menu: SettlementMenu
var encounter_menu: EncounterMenu
var kingdom_menu: KingdomMenu
var encyclopedia: Encyclopedia
var news_feed: NewsFeed
var selected_settlement_id: StringName = &""
var status_message: String = ""
var status_timer: float = 0.0


func _ready() -> void:
	campaign = SandboxHost.ensure_campaign()
	_ensure_visual_pool()
	_ensure_settlement_menu()
	_ensure_encounter_menu()
	_ensure_kingdom_menu()
	_ensure_encyclopedia()
	_ensure_news_feed()
	
	# Connect tactical battle signal
	if campaign != null and campaign.events != null:
		campaign.events.tactical_battle_requested.connect(_on_tactical_battle_requested)
	
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	if campaign != null:
		campaign.advance_real(delta)
		if visual_pool != null:
			var player_party := campaign.get_player_party()
			var focus := player_party.position if player_party != null else Vector2(640, 400)
			visual_pool.update_view(_map_rect(), focus)
	if status_timer > 0.0:
		status_timer -= delta
		if status_timer <= 0.0:
			status_message = ""
	queue_redraw()


func _ensure_visual_pool() -> void:
	if visual_pool == null:
		visual_pool = CampaignPartyVisualPool.new()
		visual_pool.name = "PartyVisualPool"
		add_child(visual_pool)
	visual_pool.configure(campaign)


func _ensure_settlement_menu() -> void:
	if settlement_menu == null:
		settlement_menu = SettlementMenu.new()
		settlement_menu.name = "SettlementMenu"
		settlement_menu.settlement_entered.connect(_on_settlement_entered)
		settlement_menu.settlement_exited.connect(_on_settlement_exited)
		add_child(settlement_menu)


func _ensure_encounter_menu() -> void:
	if encounter_menu == null:
		encounter_menu = EncounterMenu.new()
		encounter_menu.name = "EncounterMenu"
		encounter_menu.encounter_resolved.connect(_on_encounter_resolved)
		add_child(encounter_menu)


func _ensure_kingdom_menu() -> void:
	if kingdom_menu == null:
		kingdom_menu = KingdomMenu.new()
		kingdom_menu.name = "KingdomMenu"
		kingdom_menu.decision_voted.connect(_on_decision_voted)
		kingdom_menu.contract_accepted.connect(_on_contract_accepted)
		kingdom_menu.policy_proposed.connect(_on_policy_proposed)
		add_child(kingdom_menu)


func _ensure_encyclopedia() -> void:
	if encyclopedia == null:
		encyclopedia = Encyclopedia.new()
		encyclopedia.name = "Encyclopedia"
		encyclopedia.entry_selected.connect(_on_encyclopedia_entry_selected)
		add_child(encyclopedia)


func _ensure_news_feed() -> void:
	if news_feed == null:
		news_feed = NewsFeed.new()
		news_feed.name = "NewsFeed"
		add_child(news_feed)


func _unhandled_input(event: InputEvent) -> void:
	# Let settlement menu handle input if open
	if settlement_menu != null and settlement_menu.visible:
		return
	
	# Let encounter menu handle input if open
	if encounter_menu != null and encounter_menu.visible:
		return
	
	# Let kingdom menu handle input if open
	if kingdom_menu != null and kingdom_menu.visible:
		return
	
	# Let encyclopedia handle input if open
	if encyclopedia != null and encyclopedia.visible:
		return
	
	# Let news feed handle input if open
	if news_feed != null and news_feed.visible:
		return
	
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event: InputEventKey = event
		match key_event.keycode:
			KEY_ESCAPE:
				emit_signal("exit_requested")
			KEY_SPACE:
				campaign.clock.toggle_pause()
			KEY_0:
				campaign.clock.set_speed(0)
			KEY_1:
				campaign.clock.set_speed(1)
			KEY_2:
				campaign.clock.set_speed(2)
			KEY_3:
				campaign.clock.set_speed(3)
			KEY_4:
				campaign.clock.set_speed(4)
			KEY_K:
				if kingdom_menu != null:
					if kingdom_menu.visible:
						kingdom_menu.hide()
						kingdom_menu.set_process_input(false)
					else:
						kingdom_menu.show()
						kingdom_menu.set_process_input(true)
			KEY_E:
				if encyclopedia != null:
					if encyclopedia.visible:
						encyclopedia.hide()
						encyclopedia.set_process_input(false)
					else:
						encyclopedia.show()
						encyclopedia.set_process_input(true)
			KEY_F:
				if news_feed != null:
					if news_feed.visible:
						news_feed.hide()
						news_feed.set_process_input(false)
					else:
						news_feed.show()
						news_feed.set_process_input(true)
					queue_redraw()
			KEY_F5:
				var save_error := campaign.save_to_file(SandboxHost.save_path)
				_show_status("Saved." if save_error == OK else "Save failed (%d)." % save_error)
			KEY_F9:
				var load_error := SandboxHost.load_campaign()
				if load_error == OK:
					campaign = SandboxHost.campaign
					_ensure_visual_pool()
					_show_status("Loaded.")
				else:
					_show_status("Load failed (%d)." % load_error)
			KEY_N:
				campaign = SandboxHost.new_campaign(campaign.seed + 1)
				_ensure_visual_pool()
				_show_status("New campaign seed %d." % campaign.seed)
		queue_redraw()
	if event is InputEventMouseButton and event.pressed:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			_select_at(get_local_mouse_position())
			queue_redraw()
		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			_order_player_at(get_local_mouse_position())
			queue_redraw()


func _show_status(text: String) -> void:
	status_message = text
	status_timer = 4.0


func _show_status_global(text: String) -> void:
	_show_status(text)


func _on_settlement_entered(settlement_id: StringName) -> void:
	selected_settlement_id = settlement_id
	queue_redraw()


func _on_settlement_exited(settlement_id: StringName) -> void:
	if selected_settlement_id == settlement_id:
		selected_settlement_id = &""
	queue_redraw()


func _on_tactical_battle_requested(context: Dictionary) -> void:
	if encounter_menu != null:
		encounter_menu.open_for(null, context)


func _on_encounter_resolved(result: Dictionary) -> void:
	# Encounter resolved - menu will close itself
	_show_status("Battle resolved: %s" % result.get("mode", "unknown"))


func _on_decision_voted(decision_id: StringName, option: String, influence_spent: float) -> void:
	_show_status("Voted '%s' with %.0f influence." % [option, influence_spent])


func _on_contract_accepted(contract_type: String, target_id: StringName) -> void:
	var target_name := ""
	if contract_type == "vassalage":
		var kingdom := campaign.get_kingdom(target_id)
		target_name = kingdom.name if kingdom != null else String(target_id)
		_show_status("Fealty sworn to %s!" % target_name)
	elif contract_type == "mercenary":
		var kingdom := campaign.get_kingdom(target_id)
		target_name = kingdom.name if kingdom != null else String(target_id)
		_show_status("Mercenary contract accepted with %s!" % target_name)


func _on_policy_proposed(policy_id: StringName) -> void:
	var policy: CampaignPolicy = campaign.catalog.get_policy(policy_id)
	_show_status("Policy proposed: %s" % (policy.name if policy != null else String(policy_id)))


func _on_encyclopedia_entry_selected(entry_type: String, entry_id: StringName) -> void:
	_show_status("Encyclopedia: %s %s" % [entry_type.capitalize(), String(entry_id)])


func _select_at(local_position: Vector2) -> void:
	if campaign == null:
		return
	var best_id: StringName = &""
	var best_distance := 24.0
	for raw_settlement in campaign.settlements():
		var settlement: CampaignSettlement = raw_settlement
		var screen_position := _world_to_screen(settlement.position)
		var distance := local_position.distance_to(screen_position)
		if distance < best_distance:
			best_distance = distance
			best_id = settlement.id
	selected_settlement_id = best_id
	
	# If player party is at this settlement, open the settlement menu
	if best_id != &"":
		var player_party := campaign.get_player_party()
		if player_party != null and player_party.current_settlement_id == best_id:
			var settlement := campaign.get_settlement(best_id)
			if settlement != null:
				settlement_menu.open_for(settlement)


func _order_player_at(local_position: Vector2) -> void:
	if campaign == null or not _map_rect().has_point(local_position):
		return
	var player_party := campaign.get_player_party()
	if player_party == null:
		return
	var target_world := _screen_to_world(local_position)
	var target_settlement_id: StringName = &""
	var best_distance := 22.0
	for raw_settlement in campaign.settlements():
		var settlement: CampaignSettlement = raw_settlement
		var distance := local_position.distance_to(_world_to_screen(settlement.position))
		if distance < best_distance:
			best_distance = distance
			target_settlement_id = settlement.id
			target_world = settlement.position
	var ordered := false
	if target_settlement_id != &"":
		ordered = campaign.order_party_to_settlement(player_party.id, target_settlement_id)
	else:
		ordered = campaign.order_party(player_party.id, target_world)
	if ordered:
		var destination := String(target_settlement_id)
		if destination.is_empty():
			destination = "map position"
		_show_status("Moving to %s." % destination)
	else:
		_show_status("No route to that destination.")


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("101820"))
	if campaign == null:
		return
	_draw_top_bar()
	_draw_map()
	_draw_bottom_bar()
	_draw_selected_panel()
	_draw_speed_tooltip()


func _draw_top_bar() -> void:
	draw_rect(Rect2(0, 0, size.x, TOP_BAR), PANEL)
	draw_line(Vector2(0, TOP_BAR), Vector2(size.x, TOP_BAR), PANEL_BORDER, 2.0)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(18, 28), "CHRONICLE CONQUEST — SANDBOX", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, GOLD)
	draw_string(font, Vector2(18, 54), "%s  •  %s" % [campaign.clock.date_label(), campaign.clock.time_label()], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, PARCHMENT)
	var speed_text := "SPEED: " + campaign.clock.speed_label()
	if campaign.clock.speed_index == 0:
		speed_text = "PAUSED"
	draw_string(font, Vector2(size.x - 240, 28), speed_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD)
	var visible_count := visual_pool.visual_count() if visual_pool != null else 0
	draw_string(font, Vector2(size.x - 240, 52), "Parties %d  •  Visible %d" % [campaign.party_count(), visible_count], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, MUTED)


func _draw_map() -> void:
	var rect := _map_rect()
	draw_rect(rect, Color("1b2a24"))
	if campaign.terrain != null and campaign.terrain.texture != null:
		draw_texture_rect(campaign.terrain.texture, rect, false)
	draw_rect(rect, PANEL_BORDER, false, 2.0)
	_draw_road_links()
	for raw_settlement in campaign.settlements():
		var settlement: CampaignSettlement = raw_settlement
		_draw_settlement(settlement)
	var player_party := campaign.get_player_party()
	if player_party != null:
		var position := _world_to_screen(player_party.position)
		draw_string(ThemeDB.fallback_font, position + Vector2(16, 5), "YOU", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	_draw_legend(rect)


func _draw_road_links() -> void:
	for raw_link in campaign.road_links:
		if not (raw_link is Dictionary):
			continue
		var link: Dictionary = raw_link
		var a := campaign.get_settlement(StringName(String(link.get("a", ""))))
		var b := campaign.get_settlement(StringName(String(link.get("b", ""))))
		if a == null or b == null:
			continue
		draw_line(_world_to_screen(a.position), _world_to_screen(b.position), Color(0.55, 0.48, 0.33, 0.55), 1.5)


func _draw_settlement(settlement: CampaignSettlement) -> void:
	var position := _world_to_screen(settlement.position)
	var color := _realm_color(settlement.kingdom_id)
	if settlement.is_hideout:
		color = Color("7d3d3d")
	var radius := 8.0
	if settlement.kind == CampaignSettlement.KIND_TOWN:
		radius = 12.0
	elif settlement.kind == CampaignSettlement.KIND_CASTLE:
		radius = 10.0
	draw_circle(position, radius + 2.0, Color(0.02, 0.03, 0.04, 0.85))
	draw_circle(position, radius, color)
	if settlement.id == selected_settlement_id:
		draw_arc(position, radius + 6.0, 0.0, TAU, 28, GOLD, 2.0)
	var label := settlement.name
	draw_string(ThemeDB.fallback_font, position + Vector2(radius + 6.0, 5.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PARCHMENT)


func _draw_legend(rect: Rect2) -> void:
	var origin := Vector2(rect.position.x + 14, rect.end.y - 72)
	draw_circle(origin + Vector2(6, 0), 7.0, _realm_color(&"kingdom_arden"))
	draw_string(ThemeDB.fallback_font, origin + Vector2(20, 5), "Arden", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PARCHMENT)
	draw_circle(origin + Vector2(96, 0), 7.0, _realm_color(&"kingdom_balor"))
	draw_string(ThemeDB.fallback_font, origin + Vector2(110, 5), "Balor", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PARCHMENT)
	draw_circle(origin + Vector2(186, 0), 7.0, _realm_color(&"kingdom_kestrel"))
	draw_string(ThemeDB.fallback_font, origin + Vector2(200, 5), "Kestrel", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PARCHMENT)
	draw_circle(origin + Vector2(296, 0), 7.0, Color("7d3d3d"))
	draw_string(ThemeDB.fallback_font, origin + Vector2(310, 5), "Hideout", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PARCHMENT)
	var party_origin := origin + Vector2(0, 22)
	draw_circle(party_origin + Vector2(4, 0), 3.0, Color("f4d35e"))
	draw_string(ThemeDB.fallback_font, party_origin + Vector2(14, 5), "You", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, PARCHMENT)
	draw_circle(party_origin + Vector2(64, 0), 3.0, Color("d7b35a"))
	draw_string(ThemeDB.fallback_font, party_origin + Vector2(74, 5), "Caravan", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, PARCHMENT)
	draw_circle(party_origin + Vector2(144, 0), 3.0, Color("c35a4d"))
	draw_string(ThemeDB.fallback_font, party_origin + Vector2(154, 5), "Bandit", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, PARCHMENT)
	draw_circle(party_origin + Vector2(216, 0), 3.0, Color("75a9d6"))
	draw_string(ThemeDB.fallback_font, party_origin + Vector2(226, 5), "Lord", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, PARCHMENT)


func _draw_bottom_bar() -> void:
	var top := size.y - BOTTOM_BAR
	draw_rect(Rect2(0, top, size.x, BOTTOM_BAR), PANEL)
	draw_line(Vector2(0, top), Vector2(size.x, top), PANEL_BORDER, 2.0)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(18, top + 21), "SPACE pause  •  0-4 speed  •  Right-click move  •  Click settlement  •  F5 save  •  F9 load  •  N new", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, MUTED)
	if not status_message.is_empty():
		draw_string(font, Vector2(18, top + 41), status_message, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, GOLD)


func _draw_speed_tooltip() -> void:
	if campaign == null:
		return
	var player_party := campaign.get_player_party()
	if player_party == null:
		return
	var mouse := get_local_mouse_position()
	var player_screen := _world_to_screen(player_party.position)
	if mouse.distance_to(player_screen) > 22.0:
		return
	var breakdown := campaign.party_speed_breakdown(player_party.id)
	var panel_width := 330.0
	var panel_height := 46.0 + float(breakdown.lines.size()) * 18.0
	var origin := mouse + Vector2(18, 18)
	if origin.x + panel_width > size.x - 8.0:
		origin.x = size.x - panel_width - 8.0
	if origin.y + panel_height > size.y - BOTTOM_BAR - 8.0:
		origin.y = mouse.y - panel_height - 18.0
	var panel := Rect2(origin, Vector2(panel_width, panel_height))
	draw_rect(panel, Color(0.02, 0.04, 0.055, 0.97))
	draw_rect(panel, PANEL_BORDER, false, 2.0)
	var font := ThemeDB.fallback_font
	var x := panel.position.x + 12.0
	var y := panel.position.y + 24.0
	draw_string(font, Vector2(x, y), "PARTY SPEED  %.2f" % breakdown.result(), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD)
	y += 20.0
	draw_string(font, Vector2(x, y), "Base %.2f, then adds and percentage factors" % breakdown.base, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, MUTED)
	y += 18.0
	for raw_line in breakdown.lines:
		var line: Dictionary = raw_line
		var value := float(line.get("value", 0.0))
		var text := String(line.get("label", ""))
		var suffix := ""
		if bool(line.get("is_factor", false)):
			suffix = "%+.0f%%" % (value * 100.0)
		else:
			suffix = "%+.2f" % value
		draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, panel_width - 96.0, 13, PARCHMENT)
		draw_string(font, Vector2(panel.end.x - 76.0, y), suffix, HORIZONTAL_ALIGNMENT_RIGHT, 64.0, 13, GOLD)
		y += 18.0


func _draw_selected_panel() -> void:
	if selected_settlement_id == &"":
		return
	var settlement := campaign.get_settlement(selected_settlement_id)
	if settlement == null:
		return
	var panel := Rect2(size.x - 286, TOP_BAR + 14, 268, 184)
	draw_rect(panel, PANEL)
	draw_rect(panel, PANEL_BORDER, false, 2.0)
	var font := ThemeDB.fallback_font
	var x := panel.position.x + 12
	var y := panel.position.y + 24
	draw_string(font, Vector2(x, y), settlement.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GOLD)
	y += 24
	draw_string(font, Vector2(x, y), "%s  •  %s" % [settlement.kind.capitalize(), _realm_name(settlement.kingdom_id)], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, MUTED)
	y += 24
	draw_string(font, Vector2(x, y), "Population: %d" % settlement.population, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, PARCHMENT)
	y += 20
	draw_string(font, Vector2(x, y), "Prosperity: %.0f" % settlement.prosperity, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, PARCHMENT)
	y += 20
	draw_string(font, Vector2(x, y), "Security: %.0f" % settlement.security, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, PARCHMENT)
	y += 20
	draw_string(font, Vector2(x, y), "Garrison: %d" % settlement.garrison, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, PARCHMENT)


func _map_rect() -> Rect2:
	var available := Vector2(size.x - MAP_MARGIN * 2.0, size.y - TOP_BAR - BOTTOM_BAR - MAP_MARGIN * 2.0)
	var scale_factor := minf(available.x / MAP_BOUNDS.size.x, available.y / MAP_BOUNDS.size.y)
	var map_size := MAP_BOUNDS.size * scale_factor
	var position := Vector2((size.x - map_size.x) * 0.5, TOP_BAR + MAP_MARGIN + (available.y - map_size.y) * 0.5)
	return Rect2(position, map_size)


func _world_to_screen(world_position: Vector2) -> Vector2:
	var rect := _map_rect()
	var normalized := Vector2(world_position.x / MAP_BOUNDS.size.x, world_position.y / MAP_BOUNDS.size.y)
	return rect.position + normalized * rect.size


func _screen_to_world(screen_position: Vector2) -> Vector2:
	var rect := _map_rect()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return Vector2.ZERO
	var normalized := (screen_position - rect.position) / rect.size
	return Vector2(
		clampf(normalized.x, 0.0, 1.0) * MAP_BOUNDS.size.x,
		clampf(normalized.y, 0.0, 1.0) * MAP_BOUNDS.size.y
	)


func _realm_color(kingdom_id: StringName) -> Color:
	match String(kingdom_id):
		"kingdom_arden":
			return Color("4f7fae")
		"kingdom_balor":
			return Color("a6544a")
		"kingdom_kestrel":
			return Color("6f9a5a")
		_:
			return Color("8a7f6a")


func _realm_name(kingdom_id: StringName) -> String:
	if kingdom_id == &"":
		return "No realm"
	var kingdom := campaign.get_kingdom(kingdom_id)
	return kingdom.name if kingdom != null else String(kingdom_id)

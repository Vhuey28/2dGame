class_name KingdomMenu
extends Control
## Kingdom management UI: decisions, vassalage, mercenary contracts, policies.

const PANEL_WIDTH := 520.0
const PANEL_HEIGHT := 580.0
const BUTTON_HEIGHT := 38.0
const PADDING := 16.0

signal decision_voted(decision_id, option, influence_spent)
signal contract_accepted(contract_type, target_id)
signal policy_proposed(policy_id)

var campaign: Campaign
var current_tab: String = "overview"
var sub_menu: Control = null
var selected_decision_id: StringName = &""

const TABS := [
	{"id": "overview", "label": "Overview", "icon": "🏛️"},
	{"id": "decisions", "label": "Decisions", "icon": "📜"},
	{"id": "vassalage", "label": "Vassalage", "icon": "🤝"},
	{"id": "mercenary", "label": "Mercenary", "icon": "⚔️"},
	{"id": "policies", "label": "Policies", "icon": "📋"},
]

const PANEL_BG := Color(0.02, 0.035, 0.05, 0.98)
const PANEL_BORDER := Color("705b3c")
const GOLD := Color("e1be69")
const PARCHMENT := Color("e8e8e0")
const MUTED := Color("aab4bc")
const BTN_BG := Color(0.06, 0.09, 0.12, 0.95)
const BTN_HOVER := Color(0.12, 0.18, 0.24, 0.95)
const BTN_ACTIVE := Color(0.18, 0.25, 0.15, 0.95)
const INFLUENCE_COLOR := Color("c0a040")
const BTN_DANGER := Color("c05040")

var _hovered_tab: int = -1
var _hovered_button: int = -1
var _sub_menu: Control = null
var _selected_decision_id: StringName = &""
var _tab_buttons: Array[Dictionary] = []
var _content_buttons: Array[Dictionary] = []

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

func open() -> void:
	current_tab = "overview"
	_sub_menu = null
	_hovered_tab = -1
	_hovered_button = -1
	_selected_decision_id = &""
	show()
	set_process_input(true)
	queue_redraw()

func _close() -> void:
	hide()
	_sub_menu = null
	set_process_input(false)
	queue_redraw()

func _handle_click(local_pos: Vector2) -> void:
	var panel_rect := _get_panel_rect()
	if not panel_rect.has_point(local_pos):
		_close()
		return
	
	for i in range(TABS.size()):
		var tab_rect := _get_tab_rect(i, panel_rect)
		if tab_rect.has_point(local_pos):
			current_tab = TABS[i].id
			_sub_menu = null
			_selected_decision_id = &""
			queue_redraw()
			return
	
	if _content_buttons.size() > 0:
		for i in range(_content_buttons.size()):
			var btn := _content_buttons[i]
			if btn.rect.has_point(local_pos):
				_handle_content_button(btn)
				return

func _handle_content_button(btn: Dictionary) -> void:
	match btn.action:
		"vote_decision":
			_show_vote_dialog(btn.decision_id, btn.option)
		"propose_decision":
			_propose_decision(btn.decision_type)
		"swear_fealty":
			_swear_fealty(btn.kingdom_id)
		"renounce_fealty":
			_renounce_fealty()
		"offer_mercenary":
			_offer_mercenary(btn.kingdom_id)
		"propose_policy":
			_propose_policy(btn.policy_id)
		_:
			pass

func _show_vote_dialog(decision_id: StringName, option: String) -> void:
	# Show influence spending dialog
	var clan := _get_player_clan()
	if clan == null:
		return
	
	var max_influence: float = clan.influence
	var spend: float = min(50.0, max_influence * 0.5)
	
	# For now auto-vote with moderate influence
	var result := campaign.vote_on_decision(decision_id, clan.id, option, spend)
	if result:
		emit_signal("decision_voted", decision_id, option, spend)
		_show_status("Voted '%s' with %.0f influence." % [option, spend])
	else:
		_show_status("Vote failed.")
	queue_redraw()

func _propose_decision(decision_type: String) -> void:
	var clan := _get_player_clan()
	var kingdom := _get_player_kingdom()
	if clan == null or kingdom == null:
		_show_status("You must be in a kingdom.")
		return
	
	# For now, just show a status
	_show_status("Decision proposal: %s (not fully implemented)" % decision_type)

func _swear_fealty(kingdom_id: StringName) -> void:
	var clan := _get_player_clan()
	if clan == null:
		return
	
	var result := campaign.propose_decision(kingdom_id, "DECLARE_WAR", &"", clan.id, ["Swear fealty", "Remain independent"])
	if result != null:
		emit_signal("contract_accepted", "vassalage", kingdom_id)
		_show_status("Fealty proposal sent to %s." % campaign.get_kingdom(kingdom_id).name)
	else:
		_show_status("Failed to propose fealty.")
	queue_redraw()

func _renounce_fealty() -> void:
	var clan := _get_player_clan()
	if clan == null or clan.kingdom_id == &"":
		_show_status("You are not a vassal.")
		return
	
	var result := campaign.propose_decision(clan.kingdom_id, "EXPEL_CLAN", clan.id, clan.id, ["Allow departure", "Retain clan"])
	if result != null:
		_show_status("Renunciation proposal sent.")
	else:
		_show_status("Failed to propose renunciation.")
	queue_redraw()

func _offer_mercenary(kingdom_id: StringName) -> void:
	var clan := _get_player_clan()
	if clan == null:
		return
	
	var result := campaign.propose_decision(kingdom_id, "DECLARE_WAR", &"", clan.id, ["Hire as mercenaries", "Decline"])
	if result != null:
		emit_signal("contract_accepted", "mercenary", kingdom_id)
		_show_status("Mercenary contract offered to %s." % campaign.get_kingdom(kingdom_id).name)
	else:
		_show_status("Failed to offer services.")
	queue_redraw()

func _propose_policy(policy_id: StringName) -> void:
	var clan: CampaignClan = _get_player_clan()
	var kingdom: CampaignKingdom = _get_player_kingdom()
	if clan == null or kingdom == null:
		return
	
	var policy: CampaignPolicy = campaign.catalog.get_policy(policy_id)
	if policy == null:
		return
	
	var result := campaign.propose_policy_decision(kingdom.id, policy, clan.id)
	if result != null:
		emit_signal("policy_proposed", policy_id)
		_show_status("Policy proposal submitted: %s" % policy.name)
	else:
		_show_status("Failed to propose policy.")
	queue_redraw()

func _get_player_clan() -> CampaignClan:
	var hero := campaign.get_player_hero()
	if hero == null or hero.clan_id == &"":
		return null
	return campaign.get_clan(hero.clan_id)

func _get_player_kingdom() -> CampaignKingdom:
	var clan := _get_player_clan()
	if clan == null or clan.kingdom_id == &"":
		return null
	return campaign.get_kingdom(clan.kingdom_id)

func _show_status(text: String) -> void:
	if has_method("_show_status_global"):
		call("_show_status_global", text)

func _draw() -> void:
	if not visible:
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
	var tab_width := PANEL_WIDTH / TABS.size()
	var tab_y := panel_rect.position.y + PADDING
	var tab_h := 30.0
	
	for i in range(TABS.size()):
		var tab: Dictionary = TABS[i]
		var tab_rect := Rect2(
			panel_rect.position.x + i * tab_width,
			tab_y,
			tab_width,
			tab_h
		)
		
		var is_selected: bool = tab.id == current_tab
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
	
	match current_tab:
		"overview":
			_draw_overview(content_x, content_y, content_width, line_height)
		"decisions":
			_draw_decisions(content_x, content_y, content_width, line_height)
		"vassalage":
			_draw_vassalage(content_x, content_y, content_width, line_height)
		"mercenary":
			_draw_mercenary(content_x, content_y, content_width, line_height)
		"policies":
			_draw_policies(content_x, content_y, content_width, line_height)

func _draw_overview(x: float, y: float, width: float, line_h: float) -> void:
	var font := ThemeDB.fallback_font
	var clan: CampaignClan = _get_player_clan()
	var kingdom: CampaignKingdom = _get_player_kingdom()
	
	if clan == null:
		draw_string(font, Vector2(x, y), "No clan data.", HORIZONTAL_ALIGNMENT_LEFT, width, 14, MUTED)
		return
	
	draw_string(font, Vector2(x, y), "%s" % clan.name, HORIZONTAL_ALIGNMENT_LEFT, width, 18, GOLD)
	y += line_h
	draw_string(font, Vector2(x, y), "Tier %d  •  Renown %d" % [clan.tier, clan.renown], HORIZONTAL_ALIGNMENT_LEFT, width, 13, MUTED)
	y += line_h
	draw_string(font, Vector2(x, y), "Gold: %d  •  Influence: %.1f" % [clan.gold, clan.influence], HORIZONTAL_ALIGNMENT_LEFT, width, 13, INFLUENCE_COLOR)
	y += line_h + 8
	
	if kingdom != null:
		draw_string(font, Vector2(x, y), "Vassal of: %s" % kingdom.name, HORIZONTAL_ALIGNMENT_LEFT, width, 14, PARCHMENT)
		y += line_h
		draw_string(font, Vector2(x, y), "Ruler: %s" % (campaign.get_hero(kingdom.ruler_hero_id).name if campaign.get_hero(kingdom.ruler_hero_id) != null else "Unknown"), HORIZONTAL_ALIGNMENT_LEFT, width, 13, MUTED)
		y += line_h
		draw_string(font, Vector2(x, y), "Fiefs: %d  •  Clans: %d" % [kingdom.settlement_ids.size(), kingdom.clan_ids.size()], HORIZONTAL_ALIGNMENT_LEFT, width, 13, MUTED)
		y += line_h
		
		# Wars
		var wars := []
		for war_key in campaign.registry.wars:
			var war: CampaignWarState = campaign.registry.wars[war_key]
			if war.state == "WAR" and (war.faction_a == kingdom.id or war.faction_b == kingdom.id):
				var enemy_id := war.faction_a if war.faction_b == kingdom.id else war.faction_b
				var enemy := campaign.get_kingdom(enemy_id)
				if enemy != null:
					wars.append(enemy.name)
		
		if wars.size() > 0:
			draw_string(font, Vector2(x, y), "At war with: %s" % ", ".join(wars), HORIZONTAL_ALIGNMENT_LEFT, width, 13, Color("c05040"))
		else:
			draw_string(font, Vector2(x, y), "At peace", HORIZONTAL_ALIGNMENT_LEFT, width, 13, Color("60a050"))
	else:
		draw_string(font, Vector2(x, y), "Independent clan", HORIZONTAL_ALIGNMENT_LEFT, width, 14, PARCHMENT)
		y += line_h
		draw_string(font, Vector2(x, y), "No liege lord", HORIZONTAL_ALIGNMENT_LEFT, width, 13, MUTED)

func _draw_decisions(x: float, y: float, width: float, line_h: float) -> void:
	var font := ThemeDB.fallback_font
	var clan: CampaignClan = _get_player_clan()
	var kingdom: CampaignKingdom = _get_player_kingdom()
	
	if kingdom == null:
		draw_string(font, Vector2(x, y), "You must be in a kingdom to participate in decisions.", HORIZONTAL_ALIGNMENT_LEFT, width, 14, MUTED)
		return
	
	draw_string(font, Vector2(x, y), "Active Decisions in %s:" % kingdom.name, HORIZONTAL_ALIGNMENT_LEFT, width, 14, PARCHMENT)
	y += line_h + 4
	
	var has_decisions := false
	for raw_decision in campaign.registry.kingdom_decisions.values():
		var decision: CampaignKingdomDecision = raw_decision
		if decision.kingdom_id != kingdom.id or decision.status != "PENDING":
			continue
		
		has_decisions = true
		
		var days_left := decision.conclude_day - campaign.clock.day_index()
		draw_string(font, Vector2(x, y), "%s (ends in %d days)" % [decision.kind, days_left], HORIZONTAL_ALIGNMENT_LEFT, width, 13, GOLD)
		y += line_h
		draw_string(font, Vector2(x + 12, y), "Proposer: %s" % (campaign.get_clan(decision.proposer_clan_id).name if campaign.get_clan(decision.proposer_clan_id) != null else "Unknown"), HORIZONTAL_ALIGNMENT_LEFT, width - 12, 12, MUTED)
		y += line_h
		
		for option in decision.options:
			var btn_rect := Rect2(x + 12, y, width - 24, BUTTON_HEIGHT)
			_content_buttons.append({"rect": btn_rect, "action": "vote_decision", "decision_id": decision.id, "option": option})
			
			var is_leading: bool = decision.leading_option() == option
			var color := PARCHMENT
			if is_leading:
				color = GOLD
			
			draw_rect(btn_rect, BTN_BG)
			if is_leading:
				draw_rect(btn_rect, GOLD, false, 1.0)
			draw_string(font, btn_rect.position + Vector2(8, 24), "  %s" % option, HORIZONTAL_ALIGNMENT_LEFT, width, 13, color)
			y += BUTTON_HEIGHT + 4
		
		y += 8
		if y > 400:
			break
	
	if not has_decisions:
		draw_string(font, Vector2(x, y), "No active decisions.", HORIZONTAL_ALIGNMENT_LEFT, width, 14, MUTED)

func _draw_vassalage(x: float, y: float, width: float, line_h: float) -> void:
	var font := ThemeDB.fallback_font
	var clan: CampaignClan = _get_player_clan()
	var kingdom: CampaignKingdom = _get_player_kingdom()
	
	if clan == null:
		return
	
	if kingdom != null:
		draw_string(font, Vector2(x, y), "Currently a vassal of %s" % kingdom.name, HORIZONTAL_ALIGNMENT_LEFT, width, 14, PARCHMENT)
		y += line_h + 4
		
		var btn_rect := Rect2(x, y, width, BUTTON_HEIGHT)
		_content_buttons.append({"rect": btn_rect, "action": "renounce_fealty"})
		draw_rect(btn_rect, BTN_DANGER)
		draw_string(font, btn_rect.position + Vector2(8, 24), "Renounce Fealty", HORIZONTAL_ALIGNMENT_LEFT, width, 13, Color("f08080"))
		y += BUTTON_HEIGHT + 16
		
		draw_string(font, Vector2(x, y), "Other kingdoms you could join:", HORIZONTAL_ALIGNMENT_LEFT, width, 13, MUTED)
		y += line_h
	else:
		draw_string(font, Vector2(x, y), "Independent clan - no liege lord", HORIZONTAL_ALIGNMENT_LEFT, width, 14, PARCHMENT)
		y += line_h + 4
		
		draw_string(font, Vector2(x, y), "Kingdoms you could swear fealty to:", HORIZONTAL_ALIGNMENT_LEFT, width, 13, MUTED)
		y += line_h
	
	# List available kingdoms
	for raw_kingdom in campaign.kingdoms():
		var k: CampaignKingdom = raw_kingdom
		if k == null or k.is_eliminated or k == kingdom:
			continue
		
		var ruler := campaign.get_hero(k.ruler_hero_id)
		var relation := 0
		var rumor_behavior := campaign.get_behavior(&"rumor")
		if rumor_behavior != null and rumor_behavior.get_relation_table() != null and k.ruler_clan_id != &"":
			relation = rumor_behavior.get_relation_table().get_relation(clan.id, k.ruler_clan_id)
		
		var rel_color := PARCHMENT
		if relation > 20:
			rel_color = Color("60a050")
		elif relation < -20:
			rel_color = Color("c05040")
		
		var btn_rect := Rect2(x, y, width, BUTTON_HEIGHT * 1.5)
		_content_buttons.append({"rect": btn_rect, "action": "swear_fealty", "kingdom_id": k.id})
		
		draw_rect(btn_rect, BTN_BG)
		draw_string(font, btn_rect.position + Vector2(8, 18), "%s (Ruler: %s)" % [k.name, ruler.name if ruler != null else "Unknown"], HORIZONTAL_ALIGNMENT_LEFT, width, 13, PARCHMENT)
		draw_string(font, btn_rect.position + Vector2(8, 38), "Relation with ruler: %d" % relation, HORIZONTAL_ALIGNMENT_LEFT, width, 12, rel_color)
		y += BUTTON_HEIGHT * 1.5 + 4
		
		if y > 420:
			break

func _draw_mercenary(x: float, y: float, width: float, line_h: float) -> void:
	var font := ThemeDB.fallback_font
	var clan: CampaignClan = _get_player_clan()
	
	if clan == null:
		return
	
	if clan.is_mercenary:
		draw_string(font, Vector2(x, y), "Currently a mercenary clan", HORIZONTAL_ALIGNMENT_LEFT, width, 14, PARCHMENT)
		if clan.mercenary_contract != null and clan.mercenary_contract.employer_kingdom_id != &"":
			var employer := campaign.get_kingdom(clan.mercenary_contract.employer_kingdom_id)
			y += line_h
			draw_string(font, Vector2(x, y), "Employed by: %s" % (employer.name if employer != null else "Unknown"), HORIZONTAL_ALIGNMENT_LEFT, width, 13, PARCHMENT)
			y += line_h
			draw_string(font, Vector2(x, y), "Pay: %d gold per influence" % clan.mercenary_contract.gold_per_influence, HORIZONTAL_ALIGNMENT_LEFT, width, 13, INFLUENCE_COLOR)
			y += line_h
			draw_string(font, Vector2(x, y), "Contract ends: Day %d" % clan.mercenary_contract.end_day, HORIZONTAL_ALIGNMENT_LEFT, width, 13, MUTED)
	else:
		draw_string(font, Vector2(x, y), "Not currently a mercenary clan", HORIZONTAL_ALIGNMENT_LEFT, width, 14, PARCHMENT)
		y += line_h + 4
		
		draw_string(font, Vector2(x, y), "Kingdoms hiring mercenaries:", HORIZONTAL_ALIGNMENT_LEFT, width, 13, MUTED)
		y += line_h
		
		for raw_kingdom in campaign.kingdoms():
			var k: CampaignKingdom = raw_kingdom
			if k == null or k.is_eliminated:
				continue
			
			# Check if at war and potentially hiring
			var at_war := false
			var losing := false
			for war_key in campaign.registry.wars:
				var war: CampaignWarState = campaign.registry.wars[war_key]
				if war.state == "WAR" and (war.faction_a == k.id or war.faction_b == k.id):
					at_war = true
					if (war.faction_a == k.id and war.war_score_a < 0.0) or (war.faction_b == k.id and war.war_score_b < 0.0):
						losing = true
					break
			
			if not at_war:
				continue
			
			var btn_rect := Rect2(x, y, width, BUTTON_HEIGHT * 1.5)
			_content_buttons.append({"rect": btn_rect, "action": "offer_mercenary", "kingdom_id": k.id})
			
			draw_rect(btn_rect, BTN_BG)
			draw_string(font, btn_rect.position + Vector2(8, 18), "%s %s" % [k.name, "(Losing)" if losing else ""], HORIZONTAL_ALIGNMENT_LEFT, width, 13, PARCHMENT)
			draw_string(font, btn_rect.position + Vector2(8, 38), "Treasury: %d  •  Pay: ~%d/inf" % [k.treasury, 100 + 50 * clan.tier], HORIZONTAL_ALIGNMENT_LEFT, width, 12, INFLUENCE_COLOR)
			y += BUTTON_HEIGHT * 1.5 + 4
			
			if y > 420:
				break

func _draw_policies(x: float, y: float, width: float, line_h: float) -> void:
	var font := ThemeDB.fallback_font
	var clan: CampaignClan = _get_player_clan()
	var kingdom: CampaignKingdom = _get_player_kingdom()
	
	if kingdom == null:
		draw_string(font, Vector2(x, y), "You must be in a kingdom to view policies.", HORIZONTAL_ALIGNMENT_LEFT, width, 14, MUTED)
		return
	
	var policies := campaign.get_policies_for_kingdom(kingdom.id)
	
	if policies.is_empty():
		draw_string(font, Vector2(x, y), "No active policies.", HORIZONTAL_ALIGNMENT_LEFT, width, 14, MUTED)
		return
	
	draw_string(font, Vector2(x, y), "Active Policies in %s:" % kingdom.name, HORIZONTAL_ALIGNMENT_LEFT, width, 14, PARCHMENT)
	y += line_h + 4
	
	for policy in policies:
		draw_string(font, Vector2(x, y), "%s (%s)" % [policy.name, policy.category], HORIZONTAL_ALIGNMENT_LEFT, width, 13, GOLD)
		y += line_h
		draw_string(font, Vector2(x + 12, y), "Effect: %s" % policy.effect.to_json(), HORIZONTAL_ALIGNMENT_LEFT, width - 12, 12, PARCHMENT)
		y += line_h + 4
	
	y += 16
	draw_string(font, Vector2(x, y), "Available Policies to Propose:", HORIZONTAL_ALIGNMENT_LEFT, width, 13, MUTED)
	y += line_h
	
	# Show all policies from catalog that aren't already active
	var all_policies: Array[CampaignPolicy] = campaign.catalog.get_all_policies()
	for policy in all_policies:
		var already_active := false
		for active in policies:
			if active.id == policy.id:
				already_active = true
				break
		
		if already_active:
			continue
		
		var btn_rect := Rect2(x, y, width, BUTTON_HEIGHT)
		_content_buttons.append({"rect": btn_rect, "action": "propose_policy", "policy_id": policy.id})
		
		draw_rect(btn_rect, BTN_BG)
		draw_string(font, btn_rect.position + Vector2(8, 24), "%s (%s)" % [policy.name, policy.category], HORIZONTAL_ALIGNMENT_LEFT, width, 13, PARCHMENT)
		y += BUTTON_HEIGHT + 4
		
		if y > 450:
			break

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
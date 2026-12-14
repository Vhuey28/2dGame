class_name EncounterMenu
extends Control
## Encounter interaction UI: battle modes, parley, surrender, flee.

const PANEL_WIDTH := 480.0
const PANEL_HEIGHT := 380.0
const BUTTON_HEIGHT := 50.0
const PADDING := 20.0

signal encounter_resolved(result: Dictionary)

var campaign: Campaign
var current_event: CampaignMapEvent
var player_party: CampaignMobileParty
var enemy_name: String = ""
var is_attacker: bool = false
var player_troops: int = 0
var enemy_troops: int = 0
var strength_ratio: float = 1.0

const PANEL_BG := Color(0.02, 0.035, 0.05, 0.98)
const PANEL_BORDER := Color("705b3c")
const GOLD := Color("e1be69")
const PARCHMENT := Color("e8e8e0")
const MUTED := Color("aab4bc")
const RED := Color("c05040")
const GREEN := Color("60a050")
const BTN_BG := Color(0.06, 0.09, 0.12, 0.95)
const BTN_HOVER := Color(0.12, 0.18, 0.24, 0.95)
const BTN_DANGER := Color(0.2, 0.08, 0.08, 0.95)
const BTN_DANGER_HOVER := Color(0.3, 0.12, 0.12, 0.95)

var _hovered_button: int = -1
var _buttons: Array = []

func _ready() -> void:
	campaign = SandboxHost.campaign
	hide()
	set_process_input(true)

func _process(delta: float) -> void:
	if visible:
		queue_redraw()

func _input(event: InputEvent) -> bool:
	if not visible:
		return false
	if event is InputEventMouseButton and event.pressed:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			var local_pos := get_local_mouse_position()
			_handle_click(local_pos)
			queue_redraw()
			return true
		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			_close()
			queue_redraw()
			return true
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event: InputEventKey = event
		if key_event.keycode == KEY_ESCAPE:
			_close()
			queue_redraw()
			return true
	return false

func open_for(event: CampaignMapEvent, context: Dictionary) -> void:
	current_event = event
	player_party = campaign.get_player_party()
	enemy_name = context.get("enemy_name", "Enemy")
	is_attacker = context.get("is_attacker", false)
	player_troops = context.get("player_troops", 0)
	enemy_troops = context.get("enemy_troops", 0)
	
	if enemy_troops > 0:
		strength_ratio = float(player_troops) / float(enemy_troops)
	else:
		strength_ratio = 999.0
	
	_hovered_button = -1
	show()
	set_process_input(true)
	queue_redraw()

func _close() -> void:
	hide()
	current_event = null
	player_party = null
	set_process_input(false)
	queue_redraw()

func _handle_click(local_pos: Vector2) -> void:
	var panel_rect := _get_panel_rect()
	if not panel_rect.has_point(local_pos):
		return
	
	for i in range(_buttons.size()):
		var btn := _buttons[i]
		if btn.rect.has_point(local_pos) and btn.enabled:
			_handle_button_action(btn.action)
			return

func _handle_button_action(action: String) -> void:
	match action:
		"hero_mode":
			_resolve_with_mode("hero")
		"commander_mode":
			_resolve_with_mode("commander")
		"auto_resolve":
			_resolve_with_mode("auto")
		"retreat":
			_resolve_with_mode("retreat")
		"parley":
			_open_parley()
		_:
			pass

func _resolve_with_mode(mode: String) -> void:
	if current_event == null or campaign == null:
		return
	
	var result: Dictionary = {}
	result.mode = mode
	result.event_id = current_event.id
	
	match mode:
		"hero":
			campaign.events.tactical_battle_requested.emit({
				"event_id": String(current_event.id),
				"mode": "hero",
				"player_troops": player_troops,
				"enemy_troops": enemy_troops,
				"is_attacker": is_attacker,
				"enemy_name": enemy_name,
			})
			_show_status("Entering tactical battle as hero...")
		"commander":
			campaign.events.tactical_battle_requested.emit({
				"event_id": String(current_event.id),
				"mode": "commander",
				"player_troops": player_troops,
				"enemy_troops": enemy_troops,
				"is_attacker": is_attacker,
				"enemy_name": enemy_name,
			})
			_show_status("Entering tactical battle as commander...")
		"auto":
			campaign.encounter.player_choose_battle_mode(current_event.id, "auto")
			_show_status("Auto-resolving battle...")
		"retreat":
			campaign.encounter.player_choose_battle_mode(current_event.id, "retreat")
			_show_status("Retreating from battle...")
	
	emit_signal("encounter_resolved", result)
	_close()

func _open_parley() -> void:
	# Parley - attempt to negotiate
	var success_chance := 0.3
	if strength_ratio > 2.0:
		success_chance = 0.6
	elif strength_ratio < 0.5:
		success_chance = 0.1
	
	# Modify by traits
	var player_hero := campaign.get_player_hero()
	if player_hero != null:
		var mercy := player_hero.traits.get("mercy", 0)
		var guile := player_hero.traits.get("guile", 0)
		success_chance += mercy * 0.05
		success_chance += guile * 0.03
	
	success_chance = clampf(success_chance, 0.05, 0.9)
	
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var success := rng.randf() < success_chance
	
	if success:
		_show_status("Parley successful! Enemy agrees to withdraw.")
		# Create a "parley success" result
		var result: Dictionary = {}
		result.mode = "parley_success"
		result.event_id = current_event.id
		emit_signal("encounter_resolved", result)
		# The encounter behavior should handle ending the event
		campaign.encounter.player_choose_battle_mode(current_event.id, "retreat")
	else:
		_show_status("Parley failed! Enemy attacks!")
		_resolve_with_mode("auto")

func _show_status(text: String) -> void:
	if has_method("_show_status_global"):
		call("_show_status_global", text)

func _draw() -> void:
	if not visible or current_event == null:
		return
	var panel_rect := _get_panel_rect()
	draw_rect(panel_rect, PANEL_BG)
	draw_rect(panel_rect, PANEL_BORDER, false, 2.0)
	
	_draw_header(panel_rect)
	_draw_force_comparison(panel_rect)
	_draw_buttons(panel_rect)

func _get_panel_rect() -> Rect2:
	return Rect2(
		(size.x - PANEL_WIDTH) * 0.5,
		(size.y - PANEL_HEIGHT) * 0.5,
		PANEL_WIDTH,
		PANEL_HEIGHT
	)

func _draw_header(panel_rect: Rect2) -> void:
	var font := ThemeDB.fallback_font
	var y := panel_rect.position.y + PADDING
	
	var title := "ENCOUNTER: %s" % enemy_name
	if is_attacker:
		title += " (You are attacking)"
	else:
		title += " (You are defending)"
	
	draw_string(font, Vector2(panel_rect.position.x + PADDING, y), title, HORIZONTAL_ALIGNMENT_LEFT, PANEL_WIDTH - PADDING * 2, 18, GOLD)
	y += 30
	
	# Strength assessment
	var assessment := ""
	var assessment_color := PARCHMENT
	if strength_ratio >= 2.0:
		assessment = "OVERWHELMING ADVANTAGE"
		assessment_color = GREEN
	elif strength_ratio >= 1.5:
		assessment = "Clear Advantage"
		assessment_color = Color("8ff0a0")
	elif strength_ratio >= 1.1:
		assessment = "Slight Advantage"
		assessment_color = Color("e0c060")
	elif strength_ratio >= 0.9:
		assessment = "Evenly Matched"
		assessment_color = PARCHMENT
	elif strength_ratio >= 0.67:
		assessment = "Slight Disadvantage"
		assessment_color = Color("f0a060")
	elif strength_ratio >= 0.5:
		assessment = "Clear Disadvantage"
		assessment_color = Color("f08060")
	else:
		assessment = "OVERWHELMING DISADVANTAGE"
		assessment_color = RED
	
	draw_string(font, Vector2(panel_rect.position.x + PADDING, y), assessment, HORIZONTAL_ALIGNMENT_LEFT, PANEL_WIDTH - PADDING * 2, 16, assessment_color)

func _draw_force_comparison(panel_rect: Rect2) -> void:
	var font := ThemeDB.fallback_font
	var y := panel_rect.position.y + 100
	var bar_width := PANEL_WIDTH - PADDING * 2 - 100
	var bar_height := 18.0
	var x_start := panel_rect.position.x + PADDING + 80
	
	draw_string(font, Vector2(panel_rect.position.x + PADDING, y), "Your Forces:", HORIZONTAL_ALIGNMENT_LEFT, 80, 14, PARCHMENT)
	
	var player_pct := 1.0
	if enemy_troops > 0:
		player_pct = float(player_troops) / float(player_troops + enemy_troops)
	
	draw_rect(Rect2(x_start, y + 2, bar_width * player_pct, bar_height), GREEN)
	draw_rect(Rect2(x_start, y + 2, bar_width, bar_height), PANEL_BORDER, false, 1.0)
	draw_string(font, Vector2(x_start + bar_width + 8, y + 2), "%d" % player_troops, HORIZONTAL_ALIGNMENT_LEFT, 60, 13, PARCHMENT)
	
	y += bar_height + 8
	draw_string(font, Vector2(panel_rect.position.x + PADDING, y), "Enemy Forces:", HORIZONTAL_ALIGNMENT_LEFT, 80, 14, PARCHMENT)
	
	draw_rect(Rect2(x_start, y + 2, bar_width * (1.0 - player_pct), bar_height), RED)
	draw_rect(Rect2(x_start, y + 2, bar_width, bar_height), PANEL_BORDER, false, 1.0)
	draw_string(font, Vector2(x_start + bar_width + 8, y + 2), "%d" % enemy_troops, HORIZONTAL_ALIGNMENT_LEFT, 60, 13, PARCHMENT)
	
	y += bar_height + 20
	
	# Casualty estimate
	var casualty_estimate := _estimate_casualties()
	draw_string(font, Vector2(panel_rect.position.x + PADDING, y), "Estimated casualties: ~%d friendly, ~%d enemy" % [casualty_estimate.friendly, casualty_estimate.enemy], HORIZONTAL_ALIGNMENT_LEFT, PANEL_WIDTH - PADDING * 2, 13, MUTED)

func _estimate_casualties() -> Dictionary:
	# Rough estimate based on strength ratio
	var base_casualties := min(player_troops, enemy_troops) * 0.3
	var friendly := 0
	var enemy := 0
	
	if strength_ratio >= 2.0:
		friendly = int(base_casualties * 0.2)
		enemy = int(base_casualties * 0.8)
	elif strength_ratio >= 1.5:
		friendly = int(base_casualties * 0.3)
		enemy = int(base_casualties * 0.7)
	elif strength_ratio >= 1.1:
		friendly = int(base_casualties * 0.4)
		enemy = int(base_casualties * 0.6)
	elif strength_ratio >= 0.9:
		friendly = int(base_casualties * 0.5)
		enemy = int(base_casualties * 0.5)
	elif strength_ratio >= 0.67:
		friendly = int(base_casualties * 0.6)
		enemy = int(base_casualties * 0.4)
	elif strength_ratio >= 0.5:
		friendly = int(base_casualties * 0.7)
		enemy = int(base_casualties * 0.3)
	else:
		friendly = int(base_casualties * 0.8)
		enemy = int(base_casualties * 0.2)
	
	return {"friendly": friendly, "enemy": enemy}

func _draw_buttons(panel_rect: Rect2) -> void:
	var font := ThemeDB.fallback_font
	var y := panel_rect.end.y - PADDING - BUTTON_HEIGHT * 2 - 8
	var x_start := panel_rect.position.x + PADDING
	var btn_width := (PANEL_WIDTH - PADDING * 2 - 8) * 0.5
	
	_buttons.clear()
	
	# Row 1: Hero / Commander
	_draw_button(x_start, y, btn_width, BUTTON_HEIGHT, "HERO MODE", "Lead from the front", "hero_mode", GREEN)
	_draw_button(x_start + btn_width + 8, y, btn_width, BUTTON_HEIGHT, "COMMANDER", "Direct troops tactically", "commander_mode", Color("4f7fae"))
	
	y += BUTTON_HEIGHT + 8
	
	# Row 2: Auto / Retreat
	_draw_button(x_start, y, btn_width, BUTTON_HEIGHT, "AUTO-RESOLVE", "Quick simulation", "auto_resolve", GOLD)
	_draw_button(x_start + btn_width + 8, y, btn_width, BUTTON_HEIGHT, "RETREAT", "Flee (costs morale/gold)", "retreat", RED)
	
	y += BUTTON_HEIGHT + 16
	
	# Row 3: Parley
	var parley_width := PANEL_WIDTH - PADDING * 2
	_draw_button(x_start, y, parley_width, BUTTON_HEIGHT, "PARLEY", "Negotiate (chance: %d%%)" % _get_parley_chance(), "parley", Color("a080f0"))

func _get_parley_chance() -> int:
	var chance := 30
	if strength_ratio > 2.0:
		chance = 60
	elif strength_ratio < 0.5:
		chance = 10
	
	var player_hero := campaign.get_player_hero()
	if player_hero != null:
		var mercy := player_hero.traits.get("mercy", 0)
		var guile := player_hero.traits.get("guile", 0)
		chance += mercy * 5
		chance += guile * 3
	
	return clampi(chance, 5, 90)

func _draw_button(x: float, y: float, width: float, height: float, label: String, subtitle: String, action: String, accent_color: Color) -> void:
	var is_hovered := false
	for btn in _buttons:
		if btn.action == action and btn.rect.has_point(get_local_mouse_position()):
			is_hovered = true
			break
	
	var bg_color := BTN_BG
	if is_hovered:
		if accent_color == RED:
			bg_color = BTN_DANGER_HOVER
		else:
			bg_color = BTN_HOVER
	
	draw_rect(Rect2(x, y, width, height), bg_color)
	draw_rect(Rect2(x, y, width, height), accent_color, false, 2.0)
	
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(x + 12, y + 18), label, HORIZONTAL_ALIGNMENT_LEFT, width - 24, 16, accent_color)
	draw_string(font, Vector2(x + 12, y + 34), subtitle, HORIZONTAL_ALIGNMENT_LEFT, width - 24, 11, MUTED)
	
	_buttons.append({"rect": Rect2(x, y, width, height), "action": action, "enabled": true})

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseMotion:
		queue_redraw()
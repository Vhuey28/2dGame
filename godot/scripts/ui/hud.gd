extends Control
## Chronicle Conquest — HUD, start menu, pause/death/power-up overlays.
##
## All screens are drawn with Control primitives at the 768x576 design
## resolution. Buttons work with both mouse and keyboard (the game handles
## menu keys and forwards the selection index).

const W := 768.0
const H := 576.0
const GOLD := Color("e1be69")
const PARCHMENT := Color("e8e8e0")
const MUTED := Color("aab4bc")
const INK := Color("0c1218")

var game: Node = null
var controls_open: bool = false
var _buttons: Array = []
var _hover_id: String = ""
var _font: Font = ThemeDB.fallback_font
var _title_font: Font
var _box_cache: Dictionary = {}


func _ready() -> void:
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Georgia", "Palatino", "Times New Roman", "Serif"])
	serif.font_weight = 700
	_title_font = serif
	_font = ThemeDB.fallback_font
	if Bindings != null:
		Bindings.bindings_changed.connect(queue_redraw)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func _process(_delta: float) -> void:
	if game != null and game.started and not game.paused and not game.death_menu_open \
			and not game.survival_powerup_open:
		queue_redraw()


# ===========================================================================
#  DRAW
# ===========================================================================

func _draw() -> void:
	if game == null:
		return
	_buttons.clear()
	if not game.started:
		_draw_start_menu()
		return
	_draw_world_hud()
	if game.paused:
		if controls_open or game.controls_open:
			_draw_controls()
		else:
			_draw_pause()
	if game.survival_powerup_open:
		_draw_powerups()
	if game.death_menu_open:
		_draw_death()


# --- primitives ------------------------------------------------------------

func _box(fill: Color, border: Color, radius: int = 10, border_width: int = 1) -> StyleBoxFlat:
	var key := "%s|%s|%d|%d" % [fill.to_html(), border.to_html(), radius, border_width]
	if _box_cache.has(key):
		return _box_cache[key]
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	_box_cache[key] = sb
	return sb


func _panel(rect: Rect2, fill: Color, border: Color, radius: int = 12, border_width: int = 1) -> void:
	draw_style_box(_box(fill, border, radius, border_width), rect)


func _text(text: String, pos: Vector2, size: int = 13, color: Color = PARCHMENT, font: Font = null) -> void:
	draw_string(font if font != null else _font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _center(text: String, y: float, size: int = 13, color: Color = PARCHMENT, font: Font = null, width: float = W) -> void:
	draw_string(font if font != null else _font, Vector2(0, y), text,
		HORIZONTAL_ALIGNMENT_CENTER, width, size, color)


func _center_in(x: float, width: float, text: String, y: float, size: int = 13,
		color: Color = PARCHMENT, font: Font = null) -> void:
	draw_string(font if font != null else _font, Vector2(x, y), text,
		HORIZONTAL_ALIGNMENT_CENTER, width, size, color)


func _tw(text: String, size: int = 13, font: Font = null) -> float:
	return (font if font != null else _font).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _button(rect: Rect2, label: String, id: String, index: int = -1, size: int = 14,
		kind: String = "normal") -> void:
	var hovered := _hover_id == id
	var selected: bool = game != null and not game.started and index >= 0 and int(game.menu_index) == index
	var fill := Color(0.18, 0.24, 0.29, 0.96)
	var border := Color(0.6, 0.5, 0.32, 0.95)
	if kind == "card":
		fill = Color(0.13, 0.18, 0.23, 0.98)
	if hovered or selected:
		fill = Color(0.27, 0.34, 0.40, 1.0)
		border = GOLD
	_panel(rect, fill, border, 10, 2 if (hovered or selected) else 1)
	# Center the label inside the button rather than the whole screen.
	var w := _tw(label, size)
	draw_string(_font, Vector2(rect.position.x + (rect.size.x - w) * 0.5,
		rect.position.y + rect.size.y * 0.5 + size * 0.36), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE if hovered else PARCHMENT)
	_buttons.append({"rect": rect, "id": id, "index": index})


func _bar(rect: Rect2, ratio: float, fill: Color, label: String, value: String) -> void:
	_panel(rect, Color(0.04, 0.07, 0.09, 0.9), Color(0.4, 0.45, 0.5, 0.5), 4, 1)
	var inner := Rect2(rect.position + Vector2(2, 2), Vector2((rect.size.x - 4) * clampf(ratio, 0.0, 1.0), rect.size.y - 4))
	draw_rect(inner, fill, true)
	_text(label, rect.position + Vector2(8, rect.size.y - 4), 11, Color(1, 1, 1, 0.94))
	var w := _tw(value, 11)
	_text(value, rect.position + Vector2(rect.size.x - w - 8, rect.size.y - 4), 11, Color(1, 1, 1, 0.94))


# ===========================================================================
#  START MENU
# ===========================================================================

func _draw_start_menu() -> void:
	# Deep blue-to-ember gradient.
	draw_polygon(
		PackedVector2Array([Vector2(0, 0), Vector2(W, 0), Vector2(W, H), Vector2(0, H)]),
		PackedColorArray([Color("08121d"), Color("141a22"), Color("231612"), Color("08121d")]))
	for i in range(6):
		draw_arc(Vector2(W * 0.5, 210), 170.0 + i * 26.0, PI * 0.08, PI * 0.92, 48,
			Color(0.83, 0.64, 0.28, 0.055), 1.0)
	draw_line(Vector2(80, 470), Vector2(W - 80, 470), Color(0.83, 0.64, 0.28, 0.16), 1.0)

	_center("CHRONICLE CONQUEST", 86, 42, GOLD, _title_font)
	_center("A tactical action-RPG of banners, blades and broken crowns", 112, 12, MUTED)

	_panel(Rect2(118, 145, 532, 248), Color(0.04, 0.07, 0.10, 0.9), Color(0.44, 0.36, 0.24, 0.9), 18, 1)

	match game.menu_stage:
		Config.MenuStage.MODE_SELECT:
			_center("CHOOSE YOUR EXPERIENCE", 180, 18, PARCHMENT, _title_font)
			var labels: Array = game.menu_entries()
			for i in range(labels.size()):
				_button(Rect2(34 + i * 240, 270, 220, 58), labels[i], "menu_%d" % i, i, 15)
			var captions := ["Explore, recruit, and fight", "Fight endless waves", "Create your own legend"]
			for i in range(3):
				_center_in(34 + i * 240, 220, captions[i], 350, 11, Color(0.66, 0.70, 0.73))

		Config.MenuStage.ALLY_YES_NO:
			_center("BEGIN SURVIVAL WITH ALLIED TROOPS?", 184, 18, PARCHMENT, _title_font)
			_button(Rect2(184, 270, 175, 54), "BRING ALLIES", "menu_0", 0, 13)
			_button(Rect2(409, 270, 175, 54), "FIGHT ALONE", "menu_1", 1, 13)
			_button(Rect2(20, 516, 110, 36), "BACK", "menu_2", 2, 12)
			_center("Allies are free and scale with each wave.", 350, 11, MUTED)

		Config.MenuStage.ALLY_TYPE:
			_center("CHOOSE YOUR STARTING FORMATION", 184, 18, PARCHMENT, _title_font)
			_button(Rect2(159, 270, 140, 54), "MELEE", "menu_0", 0, 13)
			_button(Rect2(314, 270, 140, 54), "ARCHERS", "menu_1", 1, 13)
			_button(Rect2(469, 270, 140, 54), "BALANCED", "menu_2", 2, 13)
			_button(Rect2(20, 516, 110, 36), "BACK", "menu_3", 3, 12)
			_center("Melee hold the line · Archers volley from range", 350, 11, MUTED)

		Config.MenuStage.HERO_CHOICE:
			_center("CHOOSE A PLAYABLE HERO OR COMPANION", 184, 17, PARCHMENT, _title_font)
			var labels: Array = game.menu_entries()
			for i in range(mini(5, labels.size())):
				_button(Rect2(45 + i * 137, 258, 125, 48), labels[i], "menu_%d" % i, i, 10)
			_button(Rect2(20, 516, 110, 36), "BACK", "menu_5", 5, 12)
			_center("Companions fight beside you. Playable heroes use 4 / 5 / 6 for abilities.", 350, 11, MUTED)

		Config.MenuStage.READY:
			var mode_name: String = Config.mode_name(game.mode)
			_center("%s SELECTED" % mode_name.to_upper(), 188, 24, GOLD, _title_font)
			var detail := ""
			if game.mode == Config.GameMode.SURVIVAL:
				detail = "Allies: %s    Hero: %s" % [
					Config.ally_choice_label(game.ally_choice),
					Config.hero_choice_label(game.hero_choice)]
			elif game.mode == Config.GameMode.CAMPAIGN:
				detail = "A living world of roads, markets, wars and contracts awaits."
			else:
				detail = "Greenfield awaits. Recruit Vince and Fel, then push outward."
			_center(detail, 228, 12, MUTED)
			_button(Rect2(W * 0.5 - 110, 280, 220, 54), "BEGIN", "menu_0", 0, 16)
			_button(Rect2(20, 516, 110, 36), "BACK", "menu_1", 1, 12)
			_center("Press ENTER or click BEGIN", 360, 11, Color(0.66, 0.70, 0.73))

	_panel(Rect2(120, 424, 528, 96), Color(0.05, 0.08, 0.11, 0.82), Color(0.34, 0.30, 0.22, 0.8), 14, 1)
	_text("WASD  Move      SPACE  Attack      1/2/3  Hero abilities      E  Dodge", Vector2(144, 452), 12, Color(0.82, 0.86, 0.89))
	_text("B  Recruit troop      C / V / X  Troop orders      F  Interact", Vector2(144, 476), 12, Color(0.82, 0.86, 0.89))
	_text("Q  Switch hero      M  Map      P  Pause", Vector2(144, 500), 12, Color(0.82, 0.86, 0.89))
	_center("GODOT PORT · BETA BUILD", 552, 10, Color(0.48, 0.52, 0.56))


# ===========================================================================
#  WORLD HUD
# ===========================================================================

func _draw_world_hud() -> void:
	var p = game.player
	# --- stats panel ---
	_panel(Rect2(14, 14, 262, 138), Color(0.03, 0.06, 0.08, 0.82), Color(0.36, 0.32, 0.23, 0.8), 10, 1)
	var who := "ADVENTURER"
	if game.active_hero != null:
		who = "%s · %s" % [String(game.active_hero.hero_name).to_upper(), String(game.active_hero.class_label()).to_upper()]
	_text(who, Vector2(26, 34), 12, GOLD)
	_bar(Rect2(26, 44, 238, 21), float(p.health) / maxf(1.0, float(p.max_health)), Color("c94f45"),
		"HEALTH", "%d / %d" % [p.health, p.max_health])
	_bar(Rect2(26, 70, 238, 18), float(p.stamina) / maxf(1.0, float(p.max_stamina)), Color("d8b449"),
		"STAMINA", "%d" % p.stamina)
	var mana_shown: int = p.mana
	var max_mana_shown: int = p.max_mana
	if game.active_hero != null:
		mana_shown = game.active_hero.mana
		max_mana_shown = game.active_hero.max_mana
	_bar(Rect2(26, 93, 238, 18), float(mana_shown) / maxf(1.0, float(max_mana_shown)), Color("4a86c9"),
		"MANA", "%d / %d" % [mana_shown, max_mana_shown])

	_text("GOLD", Vector2(26, 130), 11, MUTED)
	_text("%d" % game.gold, Vector2(62, 130), 13, GOLD)
	_text("KILLS", Vector2(116, 130), 11, MUTED)
	_text("%d" % p.total_kills, Vector2(162, 130), 13, PARCHMENT)
	_text("TROOPS", Vector2(208, 130), 11, MUTED)
	_text("%d" % game.troops.size(), Vector2(258, 130), 13, PARCHMENT)

	# --- centre status ---
	_panel(Rect2(288, 14, 200, 54), Color(0.03, 0.06, 0.08, 0.8), Color(0.36, 0.32, 0.23, 0.7), 9, 1)
	var standing := 0
	for e in game.enemies:
		if e != null and e.is_targetable_in_battle():
			standing += 1
	_text("ENEMIES  %d" % standing, Vector2(300, 34), 12, Color("e0a0a0"))
	if game.mode == Config.GameMode.SURVIVAL:
		_text("WAVE  %d" % game.wave_number, Vector2(300, 54), 12, GOLD)
	else:
		_text("ALLIES  %d" % game.troops.size(), Vector2(300, 54), 12, Color("9fcfe8"))

	# --- minimap ---
	if game.minimap_visible:
		_draw_minimap(Rect2(560, 14, 194, 140))

	# --- hero abilities ---
	if game.started:
		_draw_ability_bar()

	# --- hints ---
	_panel(Rect2(14, 528, 470, 36), Color(0.03, 0.06, 0.08, 0.72), Color(0.36, 0.32, 0.23, 0.6), 8, 1)
	var hint := "WASD move · SPACE attack · 1/2/3 hero abilities · E dodge · B shop · F recruit · Q hero · P pause"
	if game.in_shop():
		hint = "SHOP: B = soldier (5 gold) · SHIFT+B = archer (5 gold)"
	elif game.in_wave_zone():
		hint = "WAVE ZONE: press B to call 10 soldiers and a commander"
	_text(hint, Vector2(24, 550), 10, Color(0.78, 0.83, 0.86))

	# --- message banner ---
	if game.message_timer > 0 and not game.message.is_empty():
		var w := minf(W - 60, _tw(game.message, 13) + 42)
		var x := (W - w) * 0.5
		_panel(Rect2(x, 484, w, 32), Color(0.05, 0.09, 0.12, 0.92), Color(0.55, 0.45, 0.26, 0.9), 8, 1)
		_center(game.message, 505, 13, Color("f2e2b6"))

	# --- power-up stack ---
	if not game.active_powerups.is_empty():
		_text("POWER-UPS: " + ", ".join(game.active_powerups), Vector2(24, 518), 10, Color(0.72, 0.62, 0.92))

	# --- wave cleared hint ---
	if game.survival_powerup_open:
		pass


func _draw_minimap(rect: Rect2) -> void:
	_panel(rect, Color(0.02, 0.05, 0.07, 0.9), Color(0.36, 0.32, 0.23, 0.9), 10, 1)
	_text("MAP", rect.position + Vector2(10, 16), 10, GOLD)
	_text("[M]", rect.position + Vector2(rect.size.x - 34, 16), 9, MUTED)
	var inner := Rect2(rect.position + Vector2(10, 24), rect.size - Vector2(20, 34))
	var tm = game.tile_manager
	var cols: int = maxi(1, tm.width)
	var rows: int = maxi(1, tm.height)
	var step: int = maxi(1, int(ceil(maxf(float(cols) / 64.0, float(rows) / 46.0))))
	var cell := Vector2(inner.size.x / float(ceil(float(cols) / step)),
		inner.size.y / float(ceil(float(rows) / step)))
	draw_rect(inner, Color(0.06, 0.09, 0.08, 1.0), true)
	var r := 0
	while r < rows:
		var c := 0
		while c < cols:
			var n: int = tm.tile_at(c, r, 0)
			var col := Color(0.15, 0.23, 0.16)
			if n == 1:
				col = Color(0.30, 0.31, 0.32)
			elif n == 2:
				col = Color(0.12, 0.26, 0.45)
			elif n == 0:
				col = Color(0.13, 0.20, 0.14)
			draw_rect(Rect2(inner.position + Vector2(c / step, r / step) * cell, cell.max(Vector2(1, 1))), col, true)
			c += step
		r += step
	if tm.layers.size() >= 2:
		r = 0
		while r < rows:
			var c := 0
			while c < cols:
				if tm.tile_at(c, r, 1) != 0:
					draw_rect(Rect2(inner.position + Vector2(c / step, r / step) * cell, cell.max(Vector2(1, 1))),
						Color(0.09, 0.28, 0.14), true)
				c += step
			r += step

	var scale := Vector2(inner.size.x / float(maxi(1, tm.width)), inner.size.y / float(maxi(1, tm.height)))
	for e in game.enemies:
		if e == null or not e.is_targetable_in_battle():
			continue
		draw_rect(Rect2(inner.position + Vector2(e.x / Config.TILE_SIZE, e.y / Config.TILE_SIZE) * scale,
			Vector2(3, 3)), Color("d9554d"), true)
	for t in game.troops:
		if t == null or t.health <= 0:
			continue
		draw_rect(Rect2(inner.position + Vector2(t.x / Config.TILE_SIZE, t.y / Config.TILE_SIZE) * scale,
			Vector2(2, 2)), Color("62c7e8"), true)
	for h in game.heroes:
		if h != null and not h.is_recruited:
			draw_rect(Rect2(inner.position + Vector2(h.x / Config.TILE_SIZE, h.y / Config.TILE_SIZE) * scale,
				Vector2(3, 3)), Color("f0d36b"), true)
	var pp: Vector2 = inner.position + Vector2(game.player.x / Config.TILE_SIZE, game.player.y / Config.TILE_SIZE) * scale
	draw_circle(pp, 3.0, Color("ffe7a0"))
	draw_arc(pp, 5.0, 0, TAU, 10, Color(1, 1, 1, 0.7), 1.0)


func _draw_ability_bar() -> void:
	var hero = game.ability_caster()
	if hero == null:
		return
	var base := Vector2(586, 516)
	_panel(Rect2(base + Vector2(-8, -10), Vector2(182, 54)), Color(0.03, 0.06, 0.08, 0.82), Color(0.36, 0.32, 0.23, 0.7), 8, 1)
	for i in range(3):
		var r := Rect2(base + Vector2(i * 58, 0), Vector2(52, 36))
		var ready: bool = hero.ability_cooldowns[i] <= 0
		_panel(r, Color(0.12, 0.19, 0.24, 0.95) if ready else Color(0.09, 0.10, 0.12, 0.95),
			GOLD if ready else Color(0.3, 0.3, 0.32), 5, 1)
		_text(str(i + 1), r.position + Vector2(4, 11), 8, MUTED)
		var remaining: int = hero.ability_cooldowns[i]
		if remaining > 0:
			var cd := "%ds" % int(ceil(remaining / 60.0))
			var cw := _tw(cd, 8)
			_text(cd, r.position + Vector2(r.size.x - cw - 4, 11), 8, Color(0.9, 0.62, 0.55))
		var lines := _wrap(String(hero.ability_name(i)), r.size.x - 8, 8)
		for j in range(mini(lines.size(), 2)):
			var lw := _tw(lines[j], 8)
			_text(lines[j], r.position + Vector2((r.size.x - lw) * 0.5, 23 + j * 9), 8,
				Color("f0e0b0") if ready else Color(0.62, 0.64, 0.66))


# ===========================================================================
#  PAUSE / CONTROLS / DEATH
# ===========================================================================

func _draw_pause() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.01, 0.02, 0.03, 0.78), true)
	_panel(Rect2(144, 86, 480, 404), Color(0.10, 0.14, 0.18, 0.98), Color(0.62, 0.51, 0.32, 0.95), 20, 2)
	_center("GAME PAUSED", 148, 34, Color("e6cd91"), _title_font)
	_center("The world is waiting for your return", 176, 12, MUTED)
	_button(Rect2(214, 208, 340, 46), "RESUME GAME", "resume", -1, 14)
	_button(Rect2(214, 266, 340, 46), "CONTROLS & BINDINGS", "controls", -1, 14)
	_button(Rect2(214, 324, 340, 46), "RETURN TO MAIN MENU", "menu", -1, 14)
	_panel(Rect2(174, 396, 420, 56), Color(0.04, 0.06, 0.08, 0.7), Color(0.28, 0.25, 0.19, 0.7), 8, 1)
	_center("WASD move · SPACE attack · 1/2/3 hero abilities · E dodge", 419, 11, Color(0.78, 0.82, 0.85))
	_center("P or ESC resumes", 441, 11, GOLD)


func _draw_controls() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.01, 0.02, 0.03, 0.9), true)
	_panel(Rect2(44, 28, 680, 520), Color(0.08, 0.11, 0.14, 0.99), Color(0.62, 0.51, 0.32, 0.95), 18, 2)
	_center("CONTROLS & BINDINGS", 62, 26, Color("e6cd91"), _title_font)
	_center("Click a row, then press the key you want. ESC cancels.", 86, 11, MUTED)

	var actions: Array = Bindings.ACTIONS
	var rows := int(ceil(actions.size() / 2.0))
	for i in range(actions.size()):
		var col := i / rows
		var row := i % rows
		var action: String = actions[i]
		var r := Rect2(66 + col * 328, 104 + row * 34, 308, 28)
		var binding := Bindings.key_label(action)
		var waiting: bool = Bindings.rebinding_action == action
		_panel(r, Color(0.13, 0.17, 0.21, 0.95) if not waiting else Color(0.30, 0.24, 0.12, 0.98),
			GOLD if waiting else Color(0.28, 0.31, 0.34, 0.8), 5, 1)
		_text(String(Bindings.LABELS.get(action, action)), r.position + Vector2(8, 19), 11, PARCHMENT)
		var key_text := "PRESS A KEY..." if waiting else binding
		var kw := _tw(key_text, 11)
		_text(key_text, r.position + Vector2(r.size.x - kw - 8, 19), 11, GOLD if waiting else Color("cfe0ea"))
		_buttons.append({"rect": r, "id": "bind_" + action, "index": i})

	if not Bindings.rebinding_action.is_empty():
		_center("Press a key for %s" % String(Bindings.LABELS.get(Bindings.rebinding_action, "")),
			508, 12, GOLD)
	_button(Rect2(314, 508, 140, 32), "DONE", "controls_done", -1, 12)


func _draw_death() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.08, 0.01, 0.01, 0.86), true)
	_panel(Rect2(144, 118, 480, 340), Color(0.24, 0.08, 0.08, 0.98), Color(0.81, 0.27, 0.35, 0.95), 20, 2)
	_center("YOU DIED", 190, 40, Color("e6bebe"), _title_font)
	_center("Your run has ended. The chronicle remembers.", 224, 13, Color(0.72, 0.67, 0.67))
	_center("Kills: %d    Gold: %d" % [game.player.total_kills, game.gold], 250, 12, GOLD)
	_button(Rect2(214, 286, 340, 46), "START AGAIN", "restart", -1, 14)
	_button(Rect2(214, 344, 340, 46), "MAIN MENU", "menu", -1, 14)
	_center("ENTER restarts · ESC returns to menu", 422, 11, MUTED)


# ===========================================================================
#  SURVIVAL POWER-UPS
# ===========================================================================

func _draw_powerups() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.04, 0.08, 0.82), true)
	_panel(Rect2(48, 74, 672, 402), Color(0.08, 0.11, 0.16, 0.99), Color(0.55, 0.45, 0.30, 0.95), 20, 2)
	_center("WAVE %d CLEARED" % game.wave_number, 126, 30, Color("efe0b0"), _title_font)
	_center("Choose one power-up. It stacks for the rest of the run.", 156, 12, MUTED)

	for i in range(game.powerup_choices.size()):
		var r := Rect2(74 + i * 212, 196, 196, 116)
		var chosen := _hover_id == "power_%d" % i
		_panel(r, Color(0.16, 0.21, 0.27, 1.0) if chosen else Color(0.11, 0.15, 0.20, 1.0),
			GOLD if chosen else Color(0.34, 0.39, 0.43), 10, 2 if chosen else 1)
		_center("[%d]" % (i + 1), r.position.y + 26, 11, MUTED)
		var label := String(game.powerup_choices[i])
		var lines := _wrap(label, 168, 15)
		for j in range(lines.size()):
			_center_in(r.position.x, r.size.x, lines[j], r.position.y + 58 + j * 19, 15, PARCHMENT)
		_text(_powerup_hint(label), r.position + Vector2(16, 104), 9, Color(0.63, 0.69, 0.73))
		_buttons.append({"rect": r, "id": "power_%d" % i, "index": i})

	_text("ACTIVE: " + ", ".join(game.active_powerups), Vector2(76, 350), 11, Color(0.74, 0.66, 0.94))
	_center("Click a card or press 1 / 2 / 3", 382, 12, GOLD)
	_text("The next wave begins when you step into the portal.", Vector2(76, 418), 10, MUTED)


func _powerup_hint(name: String) -> String:
	match name:
		"Damage Up": return "+3 melee, +2 projectile damage"
		"Speed Up": return "+0.4 movement speed"
		"Max Health Up": return "+20 max health, healed"
		"Faster Regen": return "Stamina and mana recover faster"
		"Extra Dodge Range": return "+8 dodge distance"
		"Attack Speed Up": return "Faster attack cooldown"
	return ""


func _wrap(text: String, max_width: float, size: int) -> Array:
	var words := text.split(" ", false)
	var out: Array = []
	var line := ""
	for word in words:
		var test := word if line.is_empty() else line + " " + word
		if _tw(test, size) > max_width and not line.is_empty():
			out.append(line)
			line = word
		else:
			line = test
	if not line.is_empty():
		out.append(line)
	return out


# ===========================================================================
#  INPUT
# ===========================================================================

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover_id = _hit(Vector2(event.position))
		queue_redraw()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var pos := Vector2(event.position)
		_hover_id = _hit(pos)
		for b in _buttons:
			if (b["rect"] as Rect2).has_point(pos):
				_activate(String(b["id"]), int(b["index"]))
				accept_event()
				return
		queue_redraw()


func _hit(pos: Vector2) -> String:
	for b in _buttons:
		if (b["rect"] as Rect2).has_point(pos):
			return String(b["id"])
	return ""


func _activate(id: String, index: int) -> void:
	if game == null:
		return
	if id.begins_with("menu_"):
		game.menu_choose(index)
		return
	if id.begins_with("power_"):
		game.choose_powerup(index)
		return
	if id.begins_with("bind_"):
		Bindings.begin_rebind(id.substr(5))
		queue_redraw()
		return
	match id:
		"resume":
			game.paused = false
		"controls":
			controls_open = true
			game.controls_open = true
		"controls_done":
			controls_open = false
			game.controls_open = false
			Bindings.rebinding_action = ""
		"menu":
			game.return_to_menu()
		"restart":
			game.start_run()
	queue_redraw()

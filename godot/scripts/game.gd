extends Node2D
## Chronicle Conquest — main game controller.
##
## Port of my2Dgame/GamePanel.java for the tactical layer: map setup, spawning,
## the 60 Hz update loop, shop/wave zones, portals, hero recruitment, survival
## waves and the state that the HUD reads. Campaign simulation lives in a
## separate phase-2 module; for now the campaign entry shows a world-map stub.

const HUD_SCRIPT := preload("res://scripts/ui/hud.gd")
const START_GOLD := 100
const SHOP_COST := 5

const SHOP_TILES := Rect2(2, 2, 3, 3)
const WAVE_TILES := Rect2(12, 2, 6, 4)

const POWERUPS := [
	"Damage Up", "Speed Up", "Max Health Up",
	"Faster Regen", "Extra Dodge Range", "Attack Speed Up",
]

const SURVIVAL_MAP_POOL := ["map1.txt", "mapA.txt", "forest.tmx", "home.txt"]

# --- persistent references -------------------------------------------------
var tile_manager: TileManager
var player: Player
var camera: Camera2D
var hud: Control
var ui_layer: CanvasLayer

# --- world state -----------------------------------------------------------
var enemies: Array = []
var troops: Array = []
var heroes: Array = []
var coins: Array = []
var map_links: Array = []
var survival_portal: Dictionary = {}
var ally_squad := Squad.new()
var enemy_squad := Squad.new()

var current_map: String = "map1.txt"
var gold: int = START_GOLD
var portal_cooldown: int = 0
var message: String = ""
var message_timer: int = 0
var wave_message_timer: int = 0
var debug_overlay: bool = false
var minimap_visible: bool = true
var _down_announced: Dictionary = {}

# --- menu / session state --------------------------------------------------
var mode: int = Config.GameMode.SANDBOX
var layer: int = Config.GameLayer.OVERWORLD
var menu_stage: int = Config.MenuStage.MODE_SELECT
var menu_index: int = 0
var ally_choice: int = Config.AllyChoice.NONE
var hero_choice: int = Config.SurvivalHeroChoice.NONE

var started: bool = false
var paused: bool = false
var death_menu_open: bool = false
var campaign_screen: CampaignScreen = null
var campaign_world: CampaignWorld = null
var campaign_battle_active: bool = false
var campaign_battle_context: Dictionary = {}
var controls_open: bool = false

# --- survival state --------------------------------------------------------
var wave_active: bool = false
var wave_number: int = 0
var enemies_for_wave: int = 10
var survival_powerup_open: bool = false
var powerup_choices: Array = []
var active_powerups: Array = []

# --- hero switching --------------------------------------------------------
var active_hero: Hero = null
## Ability kit used while no companion is controlled (the player is the Adventurer).
var adventurer_kit: Hero = null
var stored_player: Dictionary = {}

# --- timing ----------------------------------------------------------------
var tick_count: int = 0
var _total_kills_at_start: int = 0

var _font: Font = ThemeDB.fallback_font


func _ready() -> void:
	randomize()
	tile_manager = TileManager.new()
	player = Player.new(self)
	player.reset_for_new_run()

	camera = Camera2D.new()
	camera.name = "GameCamera"
	camera.zoom = Vector2.ONE
	add_child(camera)
	camera.make_current()

	ui_layer = CanvasLayer.new()
	ui_layer.name = "UI"
	add_child(ui_layer)
	hud = HUD_SCRIPT.new()
	hud.name = "HUD"
	hud.game = self
	hud.focus_mode = Control.FOCUS_NONE
	ui_layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_STOP
	hud.queue_redraw()

	_setup_menu_background()


func _setup_menu_background() -> void:
	# Load the starting map early so the first frame after ENTER is instant.
	tile_manager.load_map("map1.txt")
	_update_camera()


# ===========================================================================
#  MENU FLOW
# ===========================================================================

func menu_entries() -> Array:
	match menu_stage:
		Config.MenuStage.MODE_SELECT:
			return ["SANDBOX", "SURVIVAL", "CAMPAIGN"]
		Config.MenuStage.SANDBOX_CHOICE:
			return ["NEW SANDBOX PREVIEW", "LEGACY SANDBOX", "LEGACY CAMPAIGN", "BACK"]
		Config.MenuStage.ALLY_YES_NO:
			return ["BRING ALLIES", "FIGHT ALONE", "BACK"]
		Config.MenuStage.ALLY_TYPE:
			return ["MELEE", "ARCHERS", "BALANCED", "BACK"]
		Config.MenuStage.HERO_CHOICE:
			return ["PLAY ADVENTURER", "PLAY WARRIOR", "PLAY MAGE", "WARRIOR ALLY", "MAGE ALLY", "BACK"]
		Config.MenuStage.READY:
			return ["BEGIN", "BACK"]
	return []


func menu_choose(index: int) -> void:
	var entries := menu_entries()
	if entries.is_empty():
		return
	menu_index = clampi(index, 0, entries.size() - 1)
	var label: String = entries[menu_index]
	if label == "BACK":
		menu_back()
		return

	match menu_stage:
		Config.MenuStage.MODE_SELECT:
			if menu_index == 0:
				mode = Config.GameMode.SANDBOX
				menu_stage = Config.MenuStage.SANDBOX_CHOICE
			elif menu_index == 1:
				mode = Config.GameMode.SURVIVAL
				menu_stage = Config.MenuStage.ALLY_YES_NO
			else:
				mode = Config.GameMode.CAMPAIGN
				menu_stage = Config.MenuStage.READY
		Config.MenuStage.SANDBOX_CHOICE:
			if menu_index == 0:
				# New Sandbox Preview
				_start_new_sandbox()
				return
			elif menu_index == 1:
				# Legacy Sandbox (tactical layer)
				menu_stage = Config.MenuStage.READY
			elif menu_index == 2:
				# Legacy Campaign
				mode = Config.GameMode.CAMPAIGN
				menu_stage = Config.MenuStage.READY
		Config.MenuStage.ALLY_YES_NO:
			if menu_index == 0:
				menu_stage = Config.MenuStage.ALLY_TYPE
			else:
				ally_choice = Config.AllyChoice.NONE
				menu_stage = Config.MenuStage.HERO_CHOICE
		Config.MenuStage.ALLY_TYPE:
			ally_choice = [Config.AllyChoice.MELEE_ONLY, Config.AllyChoice.ARCHER_ONLY, Config.AllyChoice.BOTH][menu_index]
			menu_stage = Config.MenuStage.HERO_CHOICE
		Config.MenuStage.HERO_CHOICE:
			hero_choice = menu_index
			menu_stage = Config.MenuStage.READY
		Config.MenuStage.READY:
			start_run()
			return
	menu_index = 0
	hud.queue_redraw()


func menu_back() -> void:
	match menu_stage:
		Config.MenuStage.MODE_SELECT:
			return
		Config.MenuStage.SANDBOX_CHOICE:
			menu_stage = Config.MenuStage.MODE_SELECT
		Config.MenuStage.ALLY_YES_NO:
			menu_stage = Config.MenuStage.MODE_SELECT
		Config.MenuStage.ALLY_TYPE:
			menu_stage = Config.MenuStage.ALLY_YES_NO
		Config.MenuStage.HERO_CHOICE:
			menu_stage = Config.MenuStage.ALLY_YES_NO if ally_choice != Config.AllyChoice.NONE else Config.MenuStage.ALLY_YES_NO
		Config.MenuStage.READY:
			menu_stage = Config.MenuStage.MODE_SELECT
	menu_index = 0
	hud.queue_redraw()


func menu_move(delta: int) -> void:
	var count := menu_entries().size()
	if count <= 0:
		return
	menu_index = wrapi(menu_index + delta, 0, count)
	hud.queue_redraw()


func return_to_menu() -> void:
	started = false
	paused = false
	death_menu_open = false
	campaign_battle_active = false
	campaign_battle_context.clear()
	if campaign_screen != null:
		campaign_screen.queue_free()
		campaign_screen = null
	campaign_world = null
	survival_powerup_open = false
	controls_open = false
	wave_active = false
	menu_stage = Config.MenuStage.MODE_SELECT
	menu_index = 0
	mode = Config.GameMode.SANDBOX
	ally_choice = Config.AllyChoice.NONE
	hero_choice = Config.SurvivalHeroChoice.NONE
	enemies.clear()
	troops.clear()
	heroes.clear()
	coins.clear()
	map_links.clear()
	survival_portal = {}
	active_hero = null
	if hud != null:
		hud.visible = true
		hud.controls_open = false
		hud.queue_redraw()
	queue_redraw()


# ===========================================================================
#  STARTING A RUN
# ===========================================================================

func start_run() -> void:
	started = true
	paused = false
	death_menu_open = false
	if campaign_screen != null:
		campaign_screen.queue_free()
		campaign_screen = null
	campaign_world = null
	campaign_battle_active = false
	if hud != null:
		hud.visible = true
	survival_powerup_open = false
	controls_open = false
	wave_active = false
	survival_portal = {}
	map_links.clear()
	enemies.clear()
	troops.clear()
	coins.clear()
	ally_squad = Squad.new()
	enemy_squad = Squad.new()
	heroes.clear()
	active_hero = null
	adventurer_kit = null
	stored_player.clear()
	powerup_choices.clear()
	active_powerups.clear()
	wave_number = 0
	enemies_for_wave = 10
	gold = START_GOLD
	message = ""
	message_timer = 0
	wave_message_timer = 0
	portal_cooldown = 0
	tick_count = 0

	# Fresh body for every run (keeps reference cleanup simple).
	player = Player.new(self)
	player.reset_for_new_run()
	_total_kills_at_start = player.total_kills

	if mode == Config.GameMode.CAMPAIGN:
		_start_campaign()
		return

	heroes = heroes.filter(func(h): return h != null and h.is_recruited)

	if mode == Config.GameMode.SURVIVAL:
		wave_number = 1
		enemies_for_wave = 10
		_setup_map("forest.tmx")
		_teleport_player("forest.tmx", true)
		_spawn_selected_survival_hero()
		_spawn_survival_wave(enemies_for_wave)
		_show_message("Survive the waves. Clear a wave to choose a power-up.")
	else:
		_setup_map("map1.txt")
		_teleport_player("map1.txt", false)
		_show_message("Walk near a marker and press F. B buys troops in the shop.")

	_sync_hero_positions()
	_update_camera()
	hud.queue_redraw()
	queue_redraw()


func _start_new_sandbox() -> void:
	# Load the new sandbox preview scene
	var sandbox_scene := preload("res://scenes/sandbox_preview.tscn")
	var sandbox_instance = sandbox_scene.instantiate()
	ui_layer.add_child(sandbox_instance)
	# Hide the HUD since sandbox has its own UI
	if hud != null:
		hud.visible = false
	# Clean up existing game state
	started = true
	paused = false
	death_menu_open = false
	if campaign_screen != null:
		campaign_screen.queue_free()
		campaign_screen = null
	campaign_world = null
	campaign_battle_active = false
	campaign_battle_context.clear()
	# Connect exit signal on the script attached to the sandbox instance
	var sandbox_script = sandbox_instance.get_script()
	if sandbox_script != null:
		sandbox_instance.connect("exit_requested", _on_sandbox_exit_requested)
	_show_message("New Sandbox Preview loaded. Press ESC to return to menu.")


func _on_sandbox_exit_requested() -> void:
	# Clean up sandbox instance and return to main menu
	return_to_menu()


func _start_campaign() -> void:
	campaign_world = CampaignWorld.new(randi())
	campaign_screen = CampaignScreen.new()
	campaign_screen.game = self
	campaign_screen.setup(campaign_world)
	campaign_screen.exit_requested.connect(return_to_menu)
	campaign_screen.tactical_battle_requested.connect(_start_campaign_battle)
	campaign_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	campaign_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_layer.add_child(campaign_screen)
	campaign_battle_active = false
	if hud != null:
		hud.visible = false
	campaign_screen.queue_redraw()
	queue_redraw()


func _start_campaign_battle(context: Dictionary) -> void:
	if campaign_screen == null or campaign_world == null:
		return
	campaign_battle_context = context.duplicate()
	campaign_battle_active = true
	campaign_screen.visible = false
	campaign_screen.set_process(false)
	campaign_screen.set_process_unhandled_input(false)
	if hud != null:
		hud.visible = true
	# Fresh tactical field.
	enemies.clear()
	troops.clear()
	coins.clear()
	map_links.clear()
	survival_portal = {}
	ally_squad = Squad.new()
	enemy_squad = Squad.new()
	heroes.clear()
	active_hero = null
	player = Player.new(self)
	player.reset_for_new_run()
	wave_active = false
	survival_powerup_open = false
	death_menu_open = false
	paused = false
	tick_count = 0
	current_map = "map1.txt"
	tile_manager.load_map(current_map)
	_teleport_player(current_map, false)
	_spawn_campaign_battle_forces(campaign_battle_context)
	_update_camera()
	_show_message("Battle! Defeat the %s." % String(context.get("enemy_name", "enemy")), 240)
	if hud != null:
		hud.queue_redraw()


func _spawn_campaign_battle_forces(context: Dictionary) -> void:
	var tile := Config.TILE_SIZE
	var enemy_soldiers := int(context.get("enemy_soldiers", 40))
	var player_soldiers := int(context.get("player_soldiers", 0))
	var party_bonus := 0
	if campaign_world != null:
		party_bonus = campaign_world.player["party"].size()
	var enemy_count := clampi(enemy_soldiers / 9, 3, 12)
	var base_y := float(_map_bottom_spawn_row() * tile)
	for i in range(enemy_count):
		var kind := Enemy.Kind.TROOP
		if i == 0 and enemy_soldiers >= 60:
			kind = Enemy.Kind.COMMANDER
		elif i % 3 == 2:
			kind = Enemy.Kind.ARCHER
		var enemy := _new_enemy(kind)
		enemy.max_health = clampi(24 + enemy_soldiers / 8, 24, 95)
		enemy.health = enemy.max_health
		enemy.gold_drop = 2 + enemy_soldiers / 20
		var point := _spawn_point(Vector2(float(tile * 4 + randi_range(0, tile * 18)), base_y))
		enemy.x = point.x
		enemy.y = point.y
		enemy.set_spawn_anchor(point.x, point.y)
		_add_enemy(enemy, kind == Enemy.Kind.COMMANDER)
	var troop_count := clampi(player_soldiers / 8 + party_bonus, 0, 9)
	for i in range(troop_count):
		var role := Troop.Role.ARCHER if i % 4 == 3 else Troop.Role.MELEE
		var offset := Vector2(float((i % 3 - 1) * 40), float((i / 3) * 40 + 30))
		var point := _spawn_point(player.center() + offset)
		var troop := Troop.new(self, point.x, point.y, role)
		troops.append(troop)
		ally_squad.add_member(troop)


func _finish_campaign_battle(victory: bool) -> void:
	campaign_battle_active = false
	enemies.clear()
	troops.clear()
	coins.clear()
	death_menu_open = false
	paused = false
	if campaign_world != null:
		campaign_world.player["health"] = clampi(int(player.health), 10, 100)
	if campaign_screen != null:
		campaign_screen.visible = true
		campaign_screen.set_process(true)
		campaign_screen.set_process_unhandled_input(true)
		campaign_screen.record_tactical_result(campaign_battle_context, victory)
		campaign_screen.camera_pos = Vector2(float(campaign_world.player["x"]), float(campaign_world.player["y"]))
		campaign_screen.queue_redraw()
	if hud != null:
		hud.visible = false


func _show_message(text: String, ticks: int = 240) -> void:
	message = text
	message_timer = ticks


func map_title(map_name: String) -> String:
	var entry: Variant = Config.MAPS.get(map_name, null)
	if entry is Dictionary:
		return String(entry.get("title", map_name))
	return map_name


# ===========================================================================
#  MAP SETUP + SPAWNING
# ===========================================================================

func _setup_map(map_name: String) -> void:
	current_map = map_name
	tile_manager.load_map(map_name)
	enemies.clear()
	troops.clear()
	ally_squad.members.clear()
	enemy_squad.members.clear()
	enemy_squad.commander = null
	coins.clear()
	map_links.clear()
	survival_portal = {}
	portal_cooldown = 30
	_down_announced.clear()

	_spawn_enemies_for_map(map_name)
	_initialize_map_links(map_name)
	_initialize_heroes(map_name)
	_sync_hero_positions()


func _map_bottom_spawn_row() -> int:
	return maxi(2, tile_manager.height - 3)


func _spawn_enemies_for_map(map_name: String) -> void:
	var tile := Config.TILE_SIZE
	var map_h := maxi(1, tile_manager.height)
	var map_w := maxi(1, tile_manager.width)
	var base_y := float((map_h - 3) * tile)

	match map_name:
		"map1.txt":
			for i in range(4):
				var e := _new_enemy(Enemy.Kind.ARCHER if i == 1 else Enemy.Kind.TROOP)
				var p := _spawn_point(Vector2(float(tile * 4 + randi_range(0, tile * 6)), base_y))
				e.x = p.x
				e.y = p.y
				e.set_spawn_anchor(p.x, p.y)
				_add_enemy(e)
		"mapA.txt":
			for i in range(5):
				var e := _new_enemy(Enemy.Kind.TROOP)
				var p := _spawn_point(Vector2(float(tile * 6 + randi_range(0, tile * 12)), tile * 15.0))
				e.x = p.x
				e.y = p.y
				e.set_spawn_anchor(p.x, p.y)
				_add_enemy(e)
			var c := _new_enemy(Enemy.Kind.COMMANDER)
			c.max_health = 70
			c.health = 70
			c.gold_drop = 15
			var cp := _spawn_point(Vector2(tile * 18.0, tile * 10.0))
			c.x = cp.x
			c.y = cp.y
			c.set_spawn_anchor(cp.x, cp.y)
			_add_enemy(c, true)
		"forest.tmx":
			for i in range(6):
				var e := _new_enemy(Enemy.Kind.TROOP if i % 2 == 0 else Enemy.Kind.ARCHER)
				var p := _spawn_point(Vector2(
					randf_range(tile * 2.0, maxf(tile * 3.0, (map_w - 3) * tile)),
					randf_range(tile * 2.0, maxf(tile * 3.0, (map_h - 3) * tile))))
				e.x = p.x
				e.y = p.y
				e.set_spawn_anchor(p.x, p.y)
				_add_enemy(e)
			var c := _new_enemy(Enemy.Kind.COMMANDER)
			c.max_health = 80
			c.health = 80
			c.gold_drop = 20
			var cp := _spawn_point(Vector2(minf(tile * 40.0, (map_w - 3) * tile), minf(tile * 15.0, (map_h - 3) * tile)))
			c.x = cp.x
			c.y = cp.y
			c.set_spawn_anchor(cp.x, cp.y)
			_add_enemy(c, true)
		"home.txt":
			for i in range(8):
				var e := _new_enemy(Enemy.Kind.TROOP)
				var p := _spawn_point(Vector2(float(tile * 50 + randi_range(0, tile * 100)), tile * 100.0))
				e.x = p.x
				e.y = p.y
				e.set_spawn_anchor(p.x, p.y)
				_add_enemy(e)
			var c := _new_enemy(Enemy.Kind.COMMANDER)
			c.max_health = 100
			c.health = 100
			c.gold_drop = 25
			var cp := _spawn_point(Vector2(tile * 150.0, tile * 80.0))
			c.x = cp.x
			c.y = cp.y
			c.set_spawn_anchor(cp.x, cp.y)
			_add_enemy(c, true)
		_:
			for i in range(3):
				var e := _new_enemy(Enemy.Kind.TROOP)
				var p := _spawn_point(Vector2(float(tile * 4 + randi_range(0, tile * 8)), base_y))
				e.x = p.x
				e.y = p.y
				e.set_spawn_anchor(p.x, p.y)
				_add_enemy(e)
			var c := _new_enemy(Enemy.Kind.COMMANDER)
			var cp := _spawn_point(Vector2(tile * 20.0, base_y))
			c.x = cp.x
			c.y = cp.y
			c.set_spawn_anchor(cp.x, cp.y)
			_add_enemy(c, true)


func _new_enemy(kind: int) -> Enemy:
	return Enemy.new(self, kind)


func _add_enemy(enemy: Enemy, commander: bool = false) -> void:
	enemies.append(enemy)
	enemy_squad.add_member(enemy)
	if commander:
		enemy_squad.set_commander(enemy)


func _initialize_map_links(map_name: String) -> void:
	var tile := Config.TILE_SIZE
	var w := tile_manager.width
	var h := tile_manager.height
	if mode == Config.GameMode.SURVIVAL:
		return

	match map_name:
		"map1.txt":
			map_links.append(_link(_portal_rect(7, 1), "map2.txt", "Forest Road"))
			map_links.append(_link(_portal_rect(7, h - 2), "map3.txt", "Cave Mouth"))
			map_links.append(_link(_portal_rect(1, 5), "map4.txt", "Old Ruins"))
			map_links.append(_link(_portal_rect(1, 7), "home.txt", "Home"))
			map_links.append(_link(_portal_rect(w - 2, 5), "map5.txt", "Tower"))
			map_links.append(_link(_portal_rect(1, 10), "mapA.txt", "Settlement"))
			map_links.append(_link(_portal_rect(w - 2, 10), "forest.tmx", "Deep Forest"))
		_:
			map_links.append(_link(_portal_rect(7, 1), "map1.txt", "Return"))


## Places a portal on the first walkable tile near (col,row) so links are
## always reachable, even on maps whose outer rows are solid wall.
func _portal_rect(col: int, row: int) -> Rect2:
	var tile := Config.TILE_SIZE
	for radius in range(0, 10):
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var c: int = clampi(col + dx, 0, tile_manager.width - 1)
				var r: int = clampi(row + dy, 0, tile_manager.height - 1)
				if not tile_manager.is_blocked(c, r):
					return Rect2(c * tile, r * tile, tile, tile)
	return Rect2(col * tile, row * tile, tile, tile)


func _link(rect: Rect2, target: String, label: String) -> Dictionary:
	return {"rect": rect, "target": target, "label": label}


func _initialize_heroes(map_name: String) -> void:
	heroes = heroes.filter(func(h): return h != null and is_instance_valid(h) and h.is_recruited)
	if mode == Config.GameMode.SURVIVAL:
		return
	var tile := Config.TILE_SIZE
	match map_name:
		"map1.txt":
			_add_recruitable("Vince", "WARRIOR", Vector2(tile * 4.0, tile * 10.0))
			_add_recruitable("Fel", "MAGE", Vector2(tile * 12.0, tile * 10.0))
		"home.txt":
			_add_recruitable("Sylas", "ARCHER", Vector2(tile * 15.0, tile * 15.0))
			_add_recruitable("Sister Mara", "CLERIC", Vector2(tile * 17.0, tile * 15.0))
			_add_recruitable("Kira", "ROGUE", Vector2(tile * 19.0, tile * 15.0))


func _add_recruitable(hero_name: String, hero_class: String, at: Vector2) -> void:
	for h in heroes:
		if h.is_recruited and h.hero_name.to_lower() == hero_name.to_lower():
			return
		if not h.is_recruited and h.hero_name == hero_name:
			return
	var p := _spawn_point(at)
	heroes.append(Hero.new(self, hero_name, hero_class, p.x, p.y))


func _sync_hero_positions() -> void:
	var tile := Config.TILE_SIZE
	var index := 0
	for h in heroes:
		if h == null or not h.is_recruited or h == active_hero:
			continue
		index += 1
		var p := _spawn_point(Vector2(player.x + tile * (0.9 + 0.7 * index), player.y + tile * 0.8))
		h.x = p.x
		h.y = p.y


func _spawn_point(at: Vector2) -> Vector2:
	return find_open_spawn_space(int(at.x), int(at.y))


# ===========================================================================
#  TELEPORTS
# ===========================================================================

func _teleport_player(map_name: String, survival: bool) -> void:
	var tile := Config.TILE_SIZE
	var target := Vector2(tile_manager.pixel_width() * 0.5, tile_manager.pixel_height() * 0.5)
	if not survival:
		match map_name:
			"map1.txt": target = Vector2(tile * 4.0, tile * 7.0)
			"map2.txt": target = Vector2(tile * 7.0, tile * 2.0)
			"map3.txt": target = Vector2(tile * 7.0, tile * 2.0)
			"map4.txt": target = Vector2(tile * 1.0, tile * 2.0)
			"map5.txt": target = Vector2(tile * 2.0, tile * 0.0)
			"mapA.txt": target = Vector2(tile * 3.0, tile * 12.0)
			"forest.tmx": target = Vector2(tile * 3.0, tile * 12.0)
			"home.txt": target = Vector2(tile * 10.0, tile * 10.0)
	var p := _spawn_point(target)
	player.x = p.x
	player.y = p.y
	player.reset_death_state()
	portal_cooldown = 60


# ===========================================================================
#  UPDATE LOOP
# ===========================================================================

func _physics_process(_delta: float) -> void:
	if campaign_screen != null and not campaign_battle_active:
		return
	if not started:
		return
	if paused or death_menu_open or survival_powerup_open:
		return
	tick()
	tick_count += 1
	queue_redraw()
	if hud != null:
		hud.queue_redraw()


func tick() -> void:
	if portal_cooldown > 0:
		portal_cooldown -= 1
	if message_timer > 0:
		message_timer -= 1
	if wave_message_timer > 0:
		wave_message_timer -= 1

	player.update()

	var caster: Hero = ability_caster()
	if caster != null:
		caster.tick_cooldowns()
		if caster == adventurer_kit:
			caster.mana = player.mana
			caster.max_mana = player.max_mana

	for enemy in enemies.duplicate():
		enemy.update(player)
		var eid: int = enemy.get_instance_id()
		if enemy.health <= 0 and not _down_announced.has(eid):
			_down_announced[eid] = true
			_on_enemy_down(enemy)
		if enemy.death_complete or enemy.escaped:
			enemies.erase(enemy)
			enemy_squad.remove_member(enemy)

	for troop in troops.duplicate():
		troop.update(player)
		if troop.health <= 0:
			ally_squad.remove_member(troop)
			troops.erase(troop)

	for hero in heroes.duplicate():
		if hero == active_hero:
			continue
		hero.update(player)

	for coin in coins.duplicate():
		coin.update(player)
		if coin.collides_with(player):
			gold += coin.value
			coins.erase(coin)
			continue
		if coin.life <= 0:
			coins.erase(coin)

	if active_hero != null:
		active_hero.x = player.x
		active_hero.y = player.y
		active_hero.health = player.health
		active_hero.mana = player.mana
		active_hero.max_mana = player.max_mana

	_check_portals()

	if mode == Config.GameMode.SURVIVAL and wave_active and not survival_powerup_open:
		var standing := enemies.filter(func(e): return e != null and e.is_targetable_in_battle())
		if standing.is_empty():
			_on_survival_wave_cleared()

	if campaign_battle_active:
		var standing := enemies.filter(func(e): return e != null and e.is_targetable_in_battle())
		if standing.is_empty() and tick_count > 40:
			_finish_campaign_battle(true)
			return
	if player.is_dead and not death_menu_open:
		if campaign_battle_active:
			_finish_campaign_battle(false)
			return
		death_menu_open = true
		paused = false
		hud.queue_redraw()

	_update_camera()


func _on_enemy_down(enemy: Enemy) -> void:
	var reach := Config.TILE_SIZE * 8.0
	for other in enemies:
		if other == enemy or other == null or not other.is_targetable_in_battle():
			continue
		other.morale.on_ally_died_nearby(enemy.center().distance_to(other.center()), reach)
	if enemy_squad.commander == enemy:
		enemy_squad.commander = null
		for other in enemies:
			if other != null and other.is_targetable_in_battle():
				other.morale.boost(-22.0)
		_show_message("Enemy commander has fallen!", 180)
	# Mage life steal: a cursed enemy that dies drains its life back into the caster.
	if enemy.died_cursed:
		_drain_cursed_kill(enemy)


## Heals the mage that cursed a dying enemy and plays the pixelfx life-steal beam
## from the corpse to the caster.
func _drain_cursed_kill(enemy: Enemy) -> void:
	var caster: Player = enemy.death_curse_source
	if caster == null:
		return
	var heal := maxi(8, int(caster.max_health * 0.1))
	var before := caster.health
	caster.health = mini(caster.max_health, caster.health + heal)
	var gained := caster.health - before
	var frames := Assets.effect_frames("shadow/life_steal")
	if not frames.is_empty():
		var from := enemy.center()
		# pixelfx life-steal: 184x100, beam flows left-to-right. Anchor at the
		# left edge so the effect starts on the corpse and reaches for the mage.
		var area := AreaEffect.new(from.x, from.y, 8, maxi(1, frames.size() * 2),
			AreaEffect.Type.STUN_AND_DAMAGE, false, caster)
		area.anim_frames = frames
		area.anim_anchor = Vector2(0, 50)
		area.anim_scale = 1.0
		area.anim_speed = 2
		area.anim_rotation = (caster.center() - from).angle()
		area.stun_window = 0
		caster.areas.append(area)
	if gained > 0:
		_show_message("Life steal! +%d HP" % gained, 90)


func _check_portals() -> void:
	if portal_cooldown > 0 or player.is_dying():
		return
	var pr := player.rect()
	for link in map_links:
		if pr.intersects(link["rect"]):
			_setup_map(link["target"])
			_teleport_player(link["target"], false)
			_sync_hero_positions()
			_show_message("Entered %s" % map_title(link["target"]))
			hud.queue_redraw()
			return
	if not survival_portal.is_empty() and pr.intersects(survival_portal["rect"]):
		_advance_survival_wave(String(survival_portal["target"]))


func _update_camera() -> void:
	if camera == null or player == null:
		return
	var half := Vector2(Config.SCREEN_WIDTH, Config.SCREEN_HEIGHT) * 0.5
	var w := maxf(tile_manager.pixel_width(), Config.SCREEN_WIDTH)
	var h := maxf(tile_manager.pixel_height(), Config.SCREEN_HEIGHT)
	camera.position = Vector2(
		clampf(player.center().x, half.x, w - half.x),
		clampf(player.center().y, half.y, h - half.y))


func view_rect() -> Rect2:
	var center := camera.position if camera != null else Vector2.ZERO
	return Rect2(center - Vector2(Config.SCREEN_WIDTH, Config.SCREEN_HEIGHT) * 0.5,
		Vector2(Config.SCREEN_WIDTH, Config.SCREEN_HEIGHT))


# ===========================================================================
#  COLLISION + SPAWN HELPERS
# ===========================================================================

func can_move_to(next_pos: Vector2, _entity: Object = null) -> bool:
	var tile := Config.TILE_SIZE
	if next_pos.x < 0.0 or next_pos.y < 0.0:
		return false
	var w := tile_manager.pixel_width()
	var h := tile_manager.pixel_height()
	if next_pos.x + tile > w or next_pos.y + tile > h:
		return false
	const PAD := 3.0
	var points := [
		next_pos + Vector2(PAD, PAD),
		next_pos + Vector2(tile - PAD, PAD),
		next_pos + Vector2(PAD, tile - PAD),
		next_pos + Vector2(tile - PAD, tile - PAD),
		next_pos + Vector2(tile * 0.5, tile * 0.5),
	]
	for p in points:
		if tile_manager.is_blocked_world(p.x, p.y):
			return false
	return true


func find_open_spawn_space(start_x: int, start_y: int, max_radius: int = 150) -> Vector2:
	var tile := Config.TILE_SIZE
	var w := maxi(tile, tile_manager.pixel_width())
	var h := maxi(tile, tile_manager.pixel_height())
	var sx := clampi(start_x, 0, int(w) - tile)
	var sy := clampi(start_y, 0, int(h) - tile)

	if _space_is_open(Vector2(sx, sy)):
		return Vector2(sx, sy)

	var step := 8
	for r in range(step, max_radius + 1, step):
		for dx in range(-r, r + 1, step):
			for dy in range(-r, r + 1, step):
				if absi(dx) != r and absi(dy) != r:
					continue
				var test := Vector2(sx + dx, sy + dy)
				if test.x < 0.0 or test.y < 0.0 or test.x + tile > w or test.y + tile > h:
					continue
				if _space_is_open(test):
					return test
	return Vector2(sx, sy)


func _space_is_open(pos: Vector2) -> bool:
	if not can_move_to(pos):
		return false
	var r := Rect2(pos + Vector2(4, 4), Vector2(Config.TILE_SIZE - 8, Config.TILE_SIZE - 8))
	if player != null and player.rect().intersects(r):
		return false
	for e in enemies:
		if e != null and not e.dead and e.rect().intersects(r):
			return false
	for t in troops:
		if t != null and t.health > 0 and t.rect().intersects(r):
			return false
	for h in heroes:
		if h != null and h.rect().intersects(r):
			return false
	return true


func spawn_coins(x: int, y: int, count: int) -> void:
	if mode == Config.GameMode.SURVIVAL:
		return
	for i in range(count):
		var coin := CoinItem.new(x + randi_range(0, Config.TILE_SIZE) - Config.TILE_SIZE * 0.5,
			y + randi_range(0, Config.TILE_SIZE) - Config.TILE_SIZE * 0.5)
		coins.append(coin)


# ===========================================================================
#  SHOP / WAVE ZONES
# ===========================================================================

func shop_area() -> Rect2:
	return Rect2(SHOP_TILES.position * Config.TILE_SIZE, SHOP_TILES.size * Config.TILE_SIZE)


func wave_area() -> Rect2:
	return Rect2(WAVE_TILES.position * Config.TILE_SIZE, WAVE_TILES.size * Config.TILE_SIZE)


func in_shop() -> bool:
	return player != null and player.rect().intersects(shop_area())


func in_wave_zone() -> bool:
	return player != null and player.rect().intersects(wave_area())


func buy_troop(archer: bool) -> void:
	if not in_shop():
		_show_message("Find the green shop area to recruit troops.")
		return
	if gold < SHOP_COST:
		_show_message("Not enough gold (need %d)." % SHOP_COST)
		return
	gold -= SHOP_COST
	var role := Troop.Role.ARCHER if archer else Troop.Role.MELEE
	var p := find_open_spawn_space(int(player.x + Config.TILE_SIZE), int(player.y))
	var troop := Troop.new(self, p.x, p.y, role)
	troops.append(troop)
	ally_squad.add_member(troop)
	_show_message("%s recruited for %d gold." % ["Archer" if archer else "Soldier", SHOP_COST], 150)


func spawn_wave_enemies() -> void:
	if not in_wave_zone():
		return
	var tile := Config.TILE_SIZE
	var base_y := float((tile_manager.height - 3) * tile)
	for i in range(10):
		var e := _new_enemy(Enemy.Kind.TROOP)
		var p := find_open_spawn_space(tile * 4 + randi_range(0, tile * 36), int(base_y))
		e.x = p.x
		e.y = p.y
		e.set_spawn_anchor(p.x, p.y)
		_add_enemy(e)
	var c := _new_enemy(Enemy.Kind.COMMANDER)
	c.max_health = 80
	c.health = 80
	c.gold_drop = 12
	var cp := find_open_spawn_space(tile * 20, int(base_y))
	c.x = cp.x
	c.y = cp.y
	c.set_spawn_anchor(cp.x, cp.y)
	_add_enemy(c, true)
	wave_active = true
	wave_message_timer = 60
	_show_message("Wave spawned!", 120)


# ===========================================================================
#  HEROES
# ===========================================================================

func heroes_recruited() -> Array:
	return heroes.filter(func(h): return h != null and h.is_recruited and not h.dead)


func interact_with_nearby_hero() -> void:
	if player.is_dying():
		return
	var reach := Config.TILE_SIZE * 2.0
	for h in heroes:
		if h == null or h.is_recruited or h.dead:
			continue
		if h.center().distance_to(player.center()) < reach:
			h.recruit()
			_show_message("%s joined your party. Press Q to play as a companion." % h.hero_name, 240)
			return
	for h in heroes:
		if h == null or not h.is_recruited or h == active_hero or h.dead:
			continue
		if h.center().distance_to(player.center()) < reach:
			_show_message("%s is following you. Press Q to switch." % h.hero_name, 180)
			return
	_show_message("Nothing to interact with here.", 120)


func switch_active_hero() -> void:
	if player.is_dying():
		return
	var recruited := heroes_recruited()
	if recruited.is_empty():
		set_active_hero(null)
		return
	if active_hero == null:
		set_active_hero(recruited[0])
		return
	var index := recruited.find(active_hero)
	if index < 0 or index + 1 >= recruited.size():
		set_active_hero(null)
	else:
		set_active_hero(recruited[index + 1])


func set_active_hero(hero: Hero) -> void:
	if hero == active_hero:
		return
	if active_hero != null:
		active_hero.health = player.health
		active_hero.x = player.x
		active_hero.y = player.y
		active_hero.is_active_player = false
	else:
		stored_player = {
			"max_health": player.max_health,
			"health": player.health,
			"melee": player.melee_damage,
			"projectile": player.projectile_damage,
			"max_mana": player.max_mana,
			"mana": player.mana,
		}
	active_hero = hero

	if hero != null:
		hero.is_active_player = true
		player.max_health = hero.max_health
		player.health = maxi(1, hero.health)
		player.melee_damage = hero.attack
		player.projectile_damage = maxi(6, hero.attack)
		player.max_mana = hero.max_mana
		player.mana = hero.mana
		player.is_mage = hero.hero_class == "MAGE"
		player.sprite_asset = hero.asset
		player.active_hero_name = hero.hero_name
		_show_message("Now playing %s the %s." % [hero.hero_name, hero.class_label()], 150)
	else:
		player.max_health = int(stored_player.get("max_health", 100))
		player.health = clampi(int(stored_player.get("health", player.max_health)), 1, player.max_health)
		player.melee_damage = int(stored_player.get("melee", 12))
		player.projectile_damage = int(stored_player.get("projectile", 8))
		player.max_mana = int(stored_player.get("max_mana", 100))
		player.mana = int(stored_player.get("mana", player.max_mana))
		player.is_mage = false
		player.sprite_asset = "sword_animations"
		player.active_hero_name = ""
		_show_message("Back to the adventurer.", 120)
	player.reset_death_state()


func use_hero_ability(index: int) -> void:
	var caster: Hero = ability_caster()
	if caster == null:
		return
	if caster == adventurer_kit:
		# The Adventurer shares the player's mana pool.
		caster.mana = player.mana
		caster.max_mana = player.max_mana
	var result: String = caster.use_ability(index, player)
	player.mana = caster.mana
	if not result.is_empty():
		_show_message(result, 120)


## The hero (or the Adventurer) whose ability kit keys 1/2/3 drive.
func ability_caster() -> Hero:
	if active_hero != null:
		return active_hero
	if adventurer_kit == null and player != null:
		adventurer_kit = Hero.new(self, "Adventurer", "ADVENTURER", player.x, player.y)
		adventurer_kit.recruit()
		adventurer_kit.max_mana = player.max_mana
		adventurer_kit.mana = player.mana
	return adventurer_kit


func _spawn_selected_survival_hero() -> void:
	if hero_choice == Config.SurvivalHeroChoice.NONE:
		return
	var mage := hero_choice == Config.SurvivalHeroChoice.MAGE or hero_choice == Config.SurvivalHeroChoice.MAGE_ALLY
	var playable := hero_choice == Config.SurvivalHeroChoice.WARRIOR or hero_choice == Config.SurvivalHeroChoice.MAGE
	var p := find_open_spawn_space(int(player.x + Config.TILE_SIZE), int(player.y))
	var hero: Hero = Hero.new(self, "Fel" if mage else "Vince", "MAGE" if mage else "WARRIOR", p.x, p.y)
	hero.recruit()
	heroes.append(hero)
	if playable:
		set_active_hero(hero)


# ===========================================================================
#  SURVIVAL
# ===========================================================================

func _spawn_survival_wave(enemy_count: int) -> void:
	enemies.clear()
	enemy_squad.members.clear()
	enemy_squad.commander = null
	var tile := Config.TILE_SIZE
	for i in range(enemy_count):
		var e := _new_enemy(Enemy.Kind.ARCHER if i % 5 == 0 else Enemy.Kind.TROOP)
		var angle := randf() * TAU
		var dist := float(tile * 8 + randi_range(0, tile * 6))
		var p := find_open_spawn_space(
			int(player.center().x + cos(angle) * dist - tile * 0.5),
			int(player.center().y + sin(angle) * dist - tile * 0.5),
			60)
		e.x = p.x
		e.y = p.y
		e.set_spawn_anchor(p.x, p.y)
		_add_enemy(e)

	var c := _new_enemy(Enemy.Kind.COMMANDER)
	c.max_health = 60 + wave_number * 10
	c.health = c.max_health
	c.gold_drop = 0
	var cp := find_open_spawn_space(int(player.x + tile * 6), int(player.y))
	c.x = cp.x
	c.y = cp.y
	c.set_spawn_anchor(cp.x, cp.y)
	_add_enemy(c, true)

	_spawn_survival_allies(enemy_count)
	wave_active = true
	survival_powerup_open = false
	wave_message_timer = 60
	_show_message("Wave %d — %d enemies" % [wave_number, enemies.size()], 180)


func _spawn_survival_allies(enemy_count: int) -> void:
	if ally_choice == Config.AllyChoice.NONE:
		return
	var ally_count := enemy_count / 2
	var tile := Config.TILE_SIZE
	for i in range(ally_count):
		var role := Troop.Role.MELEE
		if ally_choice == Config.AllyChoice.ARCHER_ONLY:
			role = Troop.Role.ARCHER
		elif ally_choice == Config.AllyChoice.BOTH:
			role = Troop.Role.MELEE if i % 2 == 0 else Troop.Role.ARCHER
		var p := find_open_spawn_space(
			int(player.x + tile * (i % 4)), int(player.y + tile))
		var troop := Troop.new(self, p.x, p.y, role)
		troops.append(troop)
		ally_squad.add_member(troop)


func _on_survival_wave_cleared() -> void:
	wave_active = false
	if player.is_dying():
		return
	survival_powerup_open = true
	paused = false
	powerup_choices = _roll_powerups()
	_show_message("Wave %d cleared!" % wave_number, 240)
	hud.queue_redraw()


func _roll_powerups() -> Array:
	var pool := POWERUPS.duplicate()
	pool.shuffle()
	var out: Array = []
	for i in range(mini(3, pool.size())):
		out.append(pool[i])
	return out


func choose_powerup(index: int) -> void:
	if not survival_powerup_open or index < 0 or index >= powerup_choices.size():
		return
	var choice: String = powerup_choices[index]
	active_powerups.append(choice)
	_apply_powerup(choice)
	survival_powerup_open = false
	_spawn_survival_portal()
	_show_message("%s! Find the portal to continue." % choice, 240)
	hud.queue_redraw()


func _apply_powerup(name: String) -> void:
	match name:
		"Damage Up":
			player.melee_damage += 3
			player.projectile_damage += 2
		"Speed Up":
			player.speed += 0.4
		"Max Health Up":
			player.max_health += 20
			player.health += 20
		"Faster Regen":
			player.stamina_regen_bonus += 2
			player.mana_regen_bonus += 3
		"Extra Dodge Range":
			player.dodge_range += 8.0
		"Attack Speed Up":
			player.attack_cooldown_base = maxi(6, player.attack_cooldown_base - 2)


func _spawn_survival_portal() -> void:
	var tile := Config.TILE_SIZE
	var target: String = SURVIVAL_MAP_POOL[randi_range(0, SURVIVAL_MAP_POOL.size() - 1)]
	var angle := randf() * TAU
	var dist := float(tile * 5 + randi_range(0, tile * 3))
	var p := find_open_spawn_space(
		int(player.center().x + cos(angle) * dist),
		int(player.center().y + sin(angle) * dist))
	survival_portal = {
		"rect": Rect2(p.x - tile * 0.5, p.y - tile * 0.5, tile, tile),
		"target": target,
		"label": "Next Wave: " + map_title(target),
	}


func _advance_survival_wave(target_map: String) -> void:
	wave_number += 1
	enemies_for_wave += 15
	survival_portal = {}
	map_links.clear()
	enemies.clear()
	troops.clear()
	coins.clear()
	ally_squad.members.clear()
	enemy_squad.members.clear()
	enemy_squad.commander = null
	player.projectiles.clear()
	player.areas.clear()

	current_map = target_map
	tile_manager.load_map(target_map)
	_teleport_player(target_map, true)
	_sync_hero_positions()
	_spawn_survival_wave(enemies_for_wave)
	_show_message("Wave %d — %s" % [wave_number, map_title(target_map)], 240)
	_update_camera()
	hud.queue_redraw()


# ===========================================================================
#  INPUT
# ===========================================================================

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := event as InputEventKey

	if campaign_screen != null and not campaign_battle_active:
		return
	if not started:
		_handle_menu_key(key)
		return
	if death_menu_open:
		if key.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_R]:
			start_run()
			get_viewport().set_input_as_handled()
		elif key.keycode == KEY_ESCAPE:
			return_to_menu()
			get_viewport().set_input_as_handled()
		return
	if survival_powerup_open:
		if key.keycode in [KEY_1, KEY_KP_1]:
			choose_powerup(0)
		elif key.keycode in [KEY_2, KEY_KP_2]:
			choose_powerup(1)
		elif key.keycode in [KEY_3, KEY_KP_3]:
			choose_powerup(2)
		get_viewport().set_input_as_handled()
		return
	if paused:
		if key.keycode == KEY_ESCAPE or event.is_action_pressed("pause"):
			if controls_open:
				controls_open = false
				hud.controls_open = false
			else:
				paused = false
			hud.queue_redraw()
			get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("pause"):
		paused = true
		hud.queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_F3:
		debug_overlay = not debug_overlay
		hud.queue_redraw()
		return
	if event.is_action_pressed("minimap_toggle"):
		minimap_visible = not minimap_visible
		hud.queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("buy_troop"):
		if in_wave_zone():
			spawn_wave_enemies()
		else:
			buy_troop(Input.is_action_pressed("archer_modifier"))
		hud.queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("troop_charge"):
		for t in troops:
			t.begin_charge()
		_show_message("Troops: charge!", 90)
		return
	if event.is_action_pressed("troop_defend"):
		for t in troops:
			t.mode = Troop.Mode.DEFEND
		_show_message("Troops: defend!", 90)
		return
	if event.is_action_pressed("troop_roam_toggle"):
		for t in troops:
			t.mode = Troop.Mode.FOLLOW if t.mode == Troop.Mode.ROAM else Troop.Mode.ROAM
		_show_message("Troops: follow / roam toggled.", 90)
		return
	if event.is_action_pressed("interact"):
		interact_with_nearby_hero()
		hud.queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("switch_hero"):
		switch_active_hero()
		hud.queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ability_1"):
		use_hero_ability(0)
		return
	if event.is_action_pressed("ability_2"):
		use_hero_ability(1)
		return
	if event.is_action_pressed("ability_3"):
		use_hero_ability(2)
		return


func _handle_menu_key(key: InputEventKey) -> void:
	if key.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		menu_choose(menu_index)
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_ESCAPE:
		menu_back()
		get_viewport().set_input_as_handled()
		return
	if key.keycode in [KEY_UP, KEY_W, KEY_LEFT, KEY_A]:
		menu_move(-1)
		get_viewport().set_input_as_handled()
		return
	if key.keycode in [KEY_DOWN, KEY_S, KEY_RIGHT, KEY_D]:
		menu_move(1)
		get_viewport().set_input_as_handled()
		return


# ===========================================================================
#  WORLD RENDERING
# ===========================================================================

func _draw() -> void:
	if not started:
		return
	if campaign_screen != null and not campaign_battle_active:
		return
	var cam := view_rect()
	draw_rect(cam.grow(8.0), Color("070d12"), true)
	tile_manager.draw_base(self, cam)
	tile_manager.draw_deco_behind(self, cam, player.y + Config.TILE_SIZE * 0.5)

	for coin in coins:
		var bob := sin(coin.bob) * 2.0
		draw_circle(Vector2(coin.x, coin.y + bob), 5.0, Color("e6c35c"))
		draw_arc(Vector2(coin.x, coin.y + bob), 5.0, 0.0, TAU, 12, Color("7a6320"), 1.0)

	for enemy in enemies:
		if enemy.dead and enemy.death_complete:
			continue
		enemy.draw(self)

	player.draw_projectiles(self)

	for troop in troops:
		troop.draw(self)

	for hero in heroes:
		if hero == active_hero:
			continue
		hero.draw(self)
		if not hero.is_recruited:
			var prompt := "[F] Recruit %s" % hero.hero_name
			var width := _font.get_string_size(prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_string(_font, Vector2(hero.center().x - width * 0.5, hero.y - 6.0), prompt,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("f2d06b"))

	player.draw(self)
	tile_manager.draw_deco_front(self, cam, player.y + Config.TILE_SIZE * 0.5)

	_draw_zones()
	_draw_map_links()
	_draw_world_labels()


func _draw_zones() -> void:
	var shop := shop_area()
	draw_rect(shop, Color(0.08, 0.62, 0.18, 0.22), true)
	draw_rect(shop, Color(0.2, 0.9, 0.3, 0.8), false, 2.0)
	draw_string(_font, shop.position + Vector2(8, 18), "SHOP", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("9ef0a8"))
	draw_string(_font, shop.position + Vector2(8, 34), "B = soldier   Shift+B = archer", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("cfe9d4"))

	var wave := wave_area()
	draw_rect(wave, Color(0.9, 0.82, 0.1, 0.13), true)
	draw_rect(wave, Color(0.95, 0.88, 0.2, 0.7), false, 2.0)
	draw_string(_font, wave.position + Vector2(8, 18), "WAVE ZONE — B to spawn", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("f4e58a"))


func _draw_map_links() -> void:
	for link in map_links:
		var r: Rect2 = link["rect"]
		draw_rect(r, Color(0.1, 0.65, 0.95, 0.35), true)
		draw_rect(r, Color(0.35, 0.9, 1.0, 0.9), false, 2.0)
		draw_string(_font, r.position + Vector2(6, -6), String(link["label"]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("8fe4ff"))

	if not survival_portal.is_empty():
		var pr: Rect2 = survival_portal["rect"]
		var pulse := 0.5 + 0.35 * sin(Time.get_ticks_msec() / 220.0)
		draw_circle(pr.get_center(), 30.0, Color(0.55, 0.25, 0.9, 0.28))
		draw_arc(pr.get_center(), 28.0, 0.0, TAU, 32, Color(0.78, 0.55, 1.0, pulse), 3.0)
		draw_string(_font, pr.position + Vector2(-6, -10), String(survival_portal["label"]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("d9b8ff"))


func _draw_world_labels() -> void:
	var title := map_title(current_map)
	draw_string(_font, view_rect().position + Vector2(Config.SCREEN_WIDTH - 12, 18), title,
		HORIZONTAL_ALIGNMENT_RIGHT, 160, 11, Color(0.68, 0.75, 0.8, 0.85))

	if debug_overlay:
		var origin := view_rect().position + Vector2(12, 150)
		var lines := [
			"map: %s  size: %dx%d tiles" % [current_map, tile_manager.width, tile_manager.height],
			"player tile: %d,%d" % [int(player.x / Config.TILE_SIZE), int(player.y / Config.TILE_SIZE)],
			"enemies: %d  troops: %d  heroes: %d  coins: %d" % [enemies.size(), troops.size(), heroes.size(), coins.size()],
			"mode: %s  wave: %d  tick: %d" % [Config.mode_name(mode), wave_number, tick_count],
		]
		for i in range(lines.size()):
			draw_string(_font, origin + Vector2(0, i * 15), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("9ff0b0"))

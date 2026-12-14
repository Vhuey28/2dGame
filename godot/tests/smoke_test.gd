extends Node
## Headless smoke test for the Chronicle Conquest Godot port.
##
## Run with:
##   Godot --headless --path godot res://tests/smoke_test.tscn
##
## Exits 0 when every check passes, 1 on the first failure (after printing a
## summary), so it can gate CI merges.

const MAIN_SCENE := "res://scenes/main.tscn"

var game: Node
var failures: int = 0
var checks: int = 0
var finished: bool = false
var _frames: int = 0


func _ready() -> void:
	await _run()


func _process(_delta: float) -> void:
	_frames += 1
	if not finished and _frames > 3600:
		printerr("SMOKE TEST TIMEOUT")
		finished = true
		get_tree().quit(1)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("  PASS  %s" % label)
	else:
		failures += 1
		printerr("  FAIL  %s" % label)


func _check_eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s (got %s, expected %s)" % [label, actual, expected])


func _fail() -> void:
	printerr("\nSMOKE TEST FAILED — %d/%d checks failed" % [failures, checks])
	finished = true
	get_tree().quit(1)


func _run() -> void:
	print("== Chronicle Conquest smoke test ==")
	await get_tree().process_frame

	var packed: PackedScene = load(MAIN_SCENE)
	_check(packed != null, "main scene loads")
	if packed == null:
		_fail()
		return
	game = packed.instantiate()
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	_check(game != null, "game node instantiated")
	if game == null:
		_fail()
		return

	# Keep the run deterministic: no automatic ticking while we drive it.
	game.set_physics_process(false)

	# --- content loading ---------------------------------------------------
	_check(game.tile_manager != null, "tile manager exists")
	_check_eq(game.tile_manager.width, 58, "map1 width")
	_check_eq(game.tile_manager.height, 21, "map1 height")
	_check(game.tile_manager.pixel_width() > 0, "map1 pixel width")
	_check(not game.tile_manager.is_blocked(4, 7), "map1 spawn tile walkable")
	_check(game.tile_manager.is_blocked(0, 0) or not game.tile_manager.is_blocked(4, 7), "collision query runs")
	_check(Assets.hero_walk("vince", "down").size() > 0, "hero walk frames load")
	_check(Assets.effect_frames("fireball").size() > 0, "effect frames load")
	_check(InputMap.has_action("move_up"), "input actions built")
	_check(Bindings.key_label("move_up") != "", "input labels resolve")

	for map_name in Config.MAPS.keys():
		var loaded: bool = game.tile_manager.load_map(String(map_name))
		_check(loaded and game.tile_manager.width > 0 and game.tile_manager.height > 0,
			"map loads: %s (%dx%d)" % [map_name, game.tile_manager.width, game.tile_manager.height])
	game.tile_manager.load_map("map1.txt")

	# --- menu flow: sandbox ------------------------------------------------
	_check_eq(game.menu_stage, Config.MenuStage.MODE_SELECT, "starts on mode select")
	_check_eq(game.menu_entries().size(), 3, "three game modes offered")
	game.menu_choose(0)
	_check_eq(game.menu_stage, Config.MenuStage.READY, "sandbox -> ready")
	game.menu_choose(0)
	_check(game.started, "sandbox run started")
	_check_eq(game.mode, Config.GameMode.SANDBOX, "sandbox mode active")
	_check_eq(game.current_map, "map1.txt", "sandbox loads map1")
	_check_eq(game.enemies.size(), 4, "map1 enemy count")
	_check(game.player != null, "player created")
	_check(game.heroes.size() >= 2, "map1 has recruitable heroes")
	_check(not game.map_links.is_empty(), "map1 portals registered")

	# --- movement ----------------------------------------------------------
	var start_x: float = game.player.x
	game.player.direction = "right"
	Input.action_press("move_right")
	game.player.update()
	Input.action_release("move_right")
	_check(game.player.x > start_x or not game.can_move_to(Vector2(start_x + 5.0, game.player.y)),
		"player moves right (or is wall-blocked)")
	_check(game.view_rect().size.x > 0, "camera view rect valid")
	_check(game.camera.position.x >= Config.SCREEN_WIDTH * 0.5 - 0.01, "camera clamped")

	# --- combat ------------------------------------------------------------
	game.player.x = 4 * Config.TILE_SIZE
	game.player.y = 7 * Config.TILE_SIZE
	game.player.health = game.player.max_health
	game.player.stamina = 100
	game.player.attack_cooldown = 0
	var target: Enemy = null
	for e in game.enemies:
		if e != null and e.is_targetable_in_battle():
			target = e
			break
	_check(target != null, "a targetable enemy exists")
	if target != null:
		target.x = game.player.x + Config.TILE_SIZE * 0.8
		target.y = game.player.y
		target.health = 20
		target.morale.current = 100.0
		game.player.direction = "right"
		Input.action_press("melee")
		game.player.update()
		Input.action_release("melee")
		_check(target.health < 20, "melee attack damages enemy")
		_check(game.player.last_attack_hits > 0, "melee registers a hit")

	# --- hero recruitment + switching -------------------------------------
	var recruit: Hero = null
	for h in game.heroes:
		if h != null and not h.is_recruited:
			recruit = h
			break
	_check(recruit != null, "a recruitable hero exists")
	if recruit != null:
		game.player.x = recruit.x
		game.player.y = recruit.y
		game.interact_with_nearby_hero()
		_check(recruit.is_recruited, "hero recruited on interact")
		game.switch_active_hero()
		_check(game.active_hero == recruit, "Q switches to recruited hero")
		_check_eq(game.player.max_health, recruit.max_health, "hero stats applied to player")
		game.active_hero.mana = game.active_hero.max_mana
		var mana_before: int = game.active_hero.mana
		game.use_hero_ability(0)
		_check(game.active_hero.mana < mana_before, "hero ability spends mana")
		game.switch_active_hero()
		_check(game.active_hero != recruit, "Q cycles back off the hero")

	# --- shop + troop purchase --------------------------------------------
	game.player.x = 3 * Config.TILE_SIZE
	game.player.y = 3 * Config.TILE_SIZE
	var gold_before: int = game.gold
	game.buy_troop(false)
	_check_eq(game.gold, gold_before - 5, "buying a troop spends 5 gold")
	_check(game.troops.size() >= 1, "troop spawned in the shop")
	game.player.x = 20 * Config.TILE_SIZE
	game.player.y = 15 * Config.TILE_SIZE
	var troops_before: int = game.troops.size()
	game.buy_troop(false)
	_check_eq(game.troops.size(), troops_before, "cannot buy troops outside the shop")
	game.tick()
	_check(game.tick_count == 0, "manual tick does not advance frame counter")

	# --- menu back-navigation ---------------------------------------------
	game.return_to_menu()
	_check(not game.started, "return to menu stops the run")
	_check_eq(game.menu_stage, Config.MenuStage.MODE_SELECT, "menu resets to mode select")
	_check(game.enemies.is_empty(), "world state cleared on menu return")

	# --- survival menu chain ----------------------------------------------
	game.menu_choose(1)
	_check_eq(game.menu_stage, Config.MenuStage.ALLY_YES_NO, "survival -> ally choice")
	game.menu_choose(0)
	_check_eq(game.menu_stage, Config.MenuStage.ALLY_TYPE, "ally yes -> ally type")
	game.menu_choose(2)
	_check_eq(game.ally_choice, Config.AllyChoice.BOTH, "balanced allies selected")
	_check_eq(game.menu_stage, Config.MenuStage.HERO_CHOICE, "ally type -> hero choice")
	game.menu_choose(1)
	_check_eq(game.hero_choice, Config.SurvivalHeroChoice.WARRIOR, "playable warrior selected")
	_check_eq(game.menu_stage, Config.MenuStage.READY, "hero choice -> ready")
	game.menu_choose(0)
	_check(game.started, "survival run started")
	_check_eq(game.mode, Config.GameMode.SURVIVAL, "survival mode active")
	_check_eq(game.wave_number, 1, "survival starts on wave 1")
	_check_eq(game.enemies.size(), 11, "wave 1 enemy count includes commander")
	_check(game.active_hero != null, "playable survival hero spawned")
	_check(game.troops.size() > 0, "survival allies spawned")
	_check(game.wave_active, "survival wave active")

	# --- wave clear -> power-up -------------------------------------------
	for e in game.enemies:
		if e != null:
			e.health = 0
	game.tick()
	_check(game.survival_powerup_open, "clearing the wave opens power-ups")
	_check_eq(game.powerup_choices.size(), 3, "three power-up choices offered")
	var powerup: String = String(game.powerup_choices[0])
	game.choose_powerup(0)
	_check(not game.survival_powerup_open, "power-up choice closes the picker")
	_check(game.active_powerups.has(powerup), "power-up recorded")
	_check(not game.survival_portal.is_empty(), "portal spawns after power-up")

	# --- portal advances the wave -----------------------------------------
	var portal_rect: Rect2 = game.survival_portal["rect"]
	game.player.x = portal_rect.position.x
	game.player.y = portal_rect.position.y
	game.portal_cooldown = 0
	var next_target: String = String(game.survival_portal["target"])
	game.tick()
	_check_eq(game.wave_number, 2, "portal advances to wave 2")
	_check_eq(game.current_map, next_target, "portal loads its target map")
	_check_eq(game.enemies_for_wave, 25, "wave enemy budget grows by 15")
	_check(game.wave_active, "next wave starts active")

	# --- death -------------------------------------------------------------
	game.player.health = 0
	game.player.start_death_animation()
	for i in range(90):
		game.tick()
	_check(game.death_menu_open, "death opens the death menu")
	game.return_to_menu()
	_check(not game.death_menu_open, "death menu closes on return")

	# --- campaign ----------------------------------------------------------
	game.menu_choose(2)
	_check_eq(game.mode, Config.GameMode.CAMPAIGN, "campaign mode selected")
	_check_eq(game.menu_stage, Config.MenuStage.READY, "campaign -> ready")
	game.menu_choose(0)
	_check(game.started and game.campaign_screen != null, "campaign world map opens")
	_check(game.campaign_world != null and game.campaign_world.settlements.size() == 6,
		"campaign world generated")
	_check(not game.hud.visible, "tactical HUD hidden on the world map")
	var screen = game.campaign_screen
	_check(screen.is_inside_tree(), "campaign screen is attached to the UI")
	_check(screen.game == game and screen.world == game.campaign_world,
		"campaign screen is connected to the live game and generated world")
	_check(screen.world.date_label() != "", "campaign date label resolves")
	_check(screen._w2s(Vector2(150, 150)) != Vector2.ZERO, "campaign map transform works")
	# Travel to the issuer of an open contract.
	var start_id: int = int(game.campaign_world.player["settlement_id"])
	var dest_id: int = game.campaign_world._nearest_other_settlement(start_id)
	var contract_here: int = 0
	for cid in game.campaign_world.contracts:
		var c: Dictionary = game.campaign_world.contracts[cid]
		if String(c["status"]) == "OPEN" and int(c["issuer_id"]) != start_id:
			dest_id = int(c["issuer_id"])
			contract_here = int(cid)
			break
	var travel: Dictionary = game.campaign_world.begin_travel_to(dest_id)
	_check(bool(travel["ok"]), "campaign travel starts")
	for i in range(120):
		game.campaign_world.advance_minutes(60)
		if not bool(game.campaign_world.player["traveling"]):
			break
	_check(bool(game.campaign_world.player["at_settlement"]), "campaign travel arrives")
	# Market.
	var coins_before: int = int(game.campaign_world.player["coins"])
	var buy: Dictionary = game.campaign_world.buy_good(int(game.campaign_world.player["settlement_id"]), "grain", 1)
	_check(bool(buy["ok"]) and int(game.campaign_world.player["coins"]) < coins_before, "campaign market trade works")
	# Screen tabs, overlays and speed.
	screen._on_button("tab_PARTY", null)
	_check(screen.active_tab == "PARTY", "campaign tabs switch")
	screen._on_button("tab_ECONOMY", null)
	_check(screen.active_tab == "ECONOMY", "campaign economy tab switches")
	_check(not screen.world.local_workplaces(int(screen.world.player["settlement_id"])).is_empty(),
		"campaign economy has local workplaces")
	screen._on_button("tab_OVERVIEW", null)
	screen._on_button("speed_4", null)
	_check(screen.speed == 4 and not screen.paused, "campaign speed control works")
	screen._on_button("speed_0", null)
	_check(screen.paused, "campaign pause control works")
	screen._on_button("speed_1", null)
	screen.context = "market"
	screen.market_good = "grain"
	screen.market_qty = 1
	var grain_before: int = int(screen.world.player["grain"])
	screen._on_button("market_buy", null)
	_check(int(screen.world.player["grain"]) > grain_before, "campaign market overlay buys goods")
	screen._on_button("close_context", null)
	_check(screen.context == "", "campaign overlay closes")
	# Contracts.
	var open_contract: int = contract_here
	if open_contract == 0:
		for cid in screen.world.contracts:
			if String(screen.world.contracts[cid]["status"]) == "OPEN":
				open_contract = int(cid)
				break
	if open_contract != 0:
		var accepted: int = screen.world.player["contracts"].size()
		screen._on_button("accept_contract", open_contract)
		_check(screen.world.player["contracts"].size() == accepted + 1, "campaign accepts a contract")
	# Save / load through the UI.
	screen.save_path = "user://campaign_ui_test.ccq"
	var saved_coins: int = int(screen.world.player["coins"])
	screen._on_button("save", null)
	screen.world.player["coins"] = 1
	screen._on_button("load", null)
	_check(int(screen.world.player["coins"]) == saved_coins, "campaign UI save/load round trips")
	_check(game.campaign_world == screen.world, "loaded world replaces the active campaign")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(screen.save_path))
	# Battle bridge.
	screen.tactical_battle_requested.emit({
		"enemy_army_id": 0, "enemy_realm": 0, "enemy_soldiers": 40,
		"enemy_name": "Test Host", "player_realm": 0, "player_soldiers": 0,
	})
	_check(game.campaign_battle_active, "campaign launches a tactical battle")
	_check(not screen.visible, "campaign screen hides during battle")
	_check(game.enemies.size() > 0, "campaign battle spawns enemies")
	for e in game.enemies:
		if e != null:
			e.health = 0
	game.tick_count = 60
	game.tick()
	_check(not game.campaign_battle_active and screen.visible, "campaign battle resolves and returns")
	screen._on_button("exit", null)
	_check(game.campaign_screen == null and game.hud.visible, "campaign exit action restores the menu")

	# --- summary -----------------------------------------------------------
	finished = true
	if failures == 0:
		print("\nSMOKE TEST PASSED — %d checks" % checks)
		get_tree().quit(0)
	else:
		_fail()

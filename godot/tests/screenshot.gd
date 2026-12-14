extends Node
## Windowed visual-capture harness. Loads the real game, drives it through a few
## screens and saves PNGs so the layout can be reviewed without a live display.
##
## Run with:
##   Godot --path godot res://tests/screenshot.tscn -- --out=/tmp/cc
##
## Uses the rendering viewport, so it needs a real (non-headless) display driver.

const MAIN_SCENE := "res://scenes/main.tscn"

var game: Node
var out_dir: String = "/tmp/cc_shots"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	await _run()
	get_tree().quit(0)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [out_dir, name]
	var err := image.save_png(path)
	print("shot %s -> %s (%s)" % [name, path, "ok" if err == OK else str(err)])


func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().process_frame


func _run() -> void:
	var packed: PackedScene = load(MAIN_SCENE)
	game = packed.instantiate()
	add_child(game)
	await _frames(4)
	await _shot("01_menu")

	# Sandbox: ready screen, then live gameplay.
	game.menu_choose(0)
	await _frames(2)
	await _shot("02_ready")
	game.menu_choose(0)
	await _frames(90)
	await _shot("03_sandbox")

	# Move next to the first recruitable hero and recruit for the HUD panel.
	var recruit: Hero = null
	for h in game.heroes:
		if h != null and not h.is_recruited:
			recruit = h
			break
	if recruit != null:
		game.player.x = recruit.x
		game.player.y = recruit.y - Config.TILE_SIZE
		game.interact_with_nearby_hero()
		game.switch_active_hero()
	await _frames(30)
	await _shot("04_hero_hud")

	# Controls overlay (pause screen with the bindings panel).
	game.controls_open = true
	game.hud.controls_open = true
	game.paused = true
	game.hud.queue_redraw()
	await _frames(4)
	await _shot("05_controls")
	game.controls_open = false
	game.hud.controls_open = false
	game.hud.queue_redraw()
	await _frames(4)

	# Pause menu.
	game.paused = true
	game.hud.queue_redraw()
	await _frames(4)
	await _shot("06_pause")
	game.paused = false

	# Survival power-up screen.
	game.return_to_menu()
	await _frames(2)
	game.menu_choose(1)
	game.menu_choose(0)
	game.menu_choose(2)
	game.menu_choose(1)
	game.menu_choose(0)
	await _frames(30)
	for e in game.enemies:
		if e != null:
			e.health = 0
	game.tick()
	await _frames(4)
	await _shot("07_survival_powerup")

	# Campaign world map.
	game.return_to_menu()
	await _frames(2)
	game.menu_choose(2)
	game.menu_choose(0)
	await _frames(8)
	var screen = game.campaign_screen
	screen.paused = true
	await _frames(2)
	await _shot("08_campaign_overview")

	# Recruit a companion and join a realm so the panels have content.
	var here: Array = screen.world.companions_here(int(screen.world.player["settlement_id"]))
	if not here.is_empty():
		screen.world.recruit_companion(int(here[0]["id"]))
	screen.world.join_kingdom(1)
	screen.active_tab = "PARTY"
	await _frames(2)
	await _shot("09_campaign_party")

	# Market overlay.
	screen.active_tab = "OVERVIEW"
	screen.context = "market"
	screen.selected_settlement_id = int(screen.world.player["settlement_id"])
	screen.market_good = "grain"
	screen.market_qty = 5
	await _frames(2)
	await _shot("10_campaign_market")

	# Contracts.
	screen.context = ""
	screen.active_tab = "CONTRACTS"
	await _frames(2)
	await _shot("11_campaign_contracts")

	# Local economy: households, workshops and output.
	screen.active_tab = "ECONOMY"
	screen.selected_settlement_id = int(screen.world.player["settlement_id"])
	await _frames(2)
	await _shot("12_campaign_economy")

	# Kingdom and war.
	screen.active_tab = "KINGDOM"
	await _frames(2)
	await _shot("13_campaign_kingdom")
	screen.active_tab = "WAR"
	await _frames(2)
	await _shot("14_campaign_war")

	# Help overlay.
	screen.help_open = true
	await _frames(2)
	await _shot("15_campaign_help")
	screen.help_open = false

	# Tactical battle launched from the campaign.
	screen.paused = false
	game._start_campaign_battle({
		"enemy_army_id": 0, "enemy_realm": 2, "enemy_soldiers": 60,
		"enemy_name": "Balor Vanguard", "player_realm": 1, "player_soldiers": 40,
	})
	await _frames(20)
	await _shot("16_campaign_battle")
	for e in game.enemies:
		if e != null:
			e.health = 0
	game.tick_count = 60
	game.tick()
	await _frames(4)
	await _shot("17_campaign_after_battle")

	# Phase 2 sandbox preview: terrain, pooled parties, and a player move order.
	game.queue_free()
	await _frames(2)
	SandboxHost.new_campaign(20261102)
	var preview: Control = load("res://scenes/sandbox_preview.tscn").instantiate()
	add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	SandboxHost.campaign.clock.set_speed(2)
	await _frames(30)
	await _shot("18_sandbox_terrain_parties")
	var preview_party := SandboxHost.campaign.get_player_party()
	if preview_party != null:
		SandboxHost.campaign.order_party_to_settlement(preview_party.id, &"settlement_eastwatch")
	await _frames(60)
	await _shot("19_sandbox_moving")

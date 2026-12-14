extends Node
## Temporary headless verification for the mage ability kit.

var game: Node
var failures: int = 0
var checks: int = 0


func _ready() -> void:
	await _run()


func check(cond: bool, label: String) -> void:
	checks += 1
	if cond:
		print("  PASS  ", label)
	else:
		failures += 1
		printerr("  FAIL  ", label)


func clear_enemies() -> void:
	for e in game.enemies.duplicate():
		game.enemy_squad.remove_member(e)
		game.enemies.erase(e)


func add_enemy(offset: Vector2, hp: int = 200) -> Enemy:
	var base: Vector2 = game.player.center()
	var e := Enemy.new(game, Enemy.Kind.BASIC)
	e.x = base.x + offset.x
	e.y = base.y + offset.y
	e.max_health = hp
	e.health = hp
	e.chase_range = 0.0
	e.set_spawn_anchor(e.x, e.y)
	game._add_enemy(e)
	return e


func tick(n: int) -> void:
	for i in range(n):
		game.tick()


func _run() -> void:
	await get_tree().process_frame
	var packed: PackedScene = load("res://scenes/main.tscn")
	game = packed.instantiate()
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame
	game.set_physics_process(false)

	var player: Player = game.player
	var hero := Hero.new(game, "Mage", "MAGE", player.x, player.y)
	hero.recruit()

	check(Assets.effect_frames("arcane/arcane_missiles").size() > 0, "arcane missiles frames load")
	check(Assets.effect_frames("shadow/life_steal").size() > 0, "life steal frames load")

	# --- ability 1: bouncing orb -------------------------------------------
	clear_enemies()
	var e1 := add_enemy(Vector2(90, 0))
	var e2 := add_enemy(Vector2(0, 170))
	var msg: String = hero.use_ability(0, player)
	check(msg == "Arcane orb!", "orb casts (%s)" % msg)
	check(player.projectiles.size() > 0, "orb projectile spawned")
	tick(90)
	check(e1.is_cursed(), "first target cursed")
	check(e2.is_cursed(), "orb bounced to second target")
	check(e1.health < e1.max_health and e2.health < e2.max_health, "both targets took damage")
	check(is_equal_approx(e1.move_speed(), e1.speed * Enemy.CURSE_SLOW_MULT), "cursed target is slowed")

	# cursed vulnerability: 100 damage becomes 135
	var vulnerable := e1.take_damage(100)
	check(vulnerable == 135, "cursed takes 1.35x damage (got %d)" % vulnerable)

	# --- ability 2: eclipse (auto-targets even when facing away) ------------
	clear_enemies()
	player.direction = "left"
	var target := add_enemy(Vector2(150, 0))
	var before := target.health
	msg = hero.use_ability(1, player)
	check(msg == "Eclipse!", "eclipse casts (%s)" % msg)
	tick(90)
	check(target.health < before, "eclipse auto-targets a behind-facing enemy")
	check(target.is_cursed(), "eclipse cursed the target")

	# --- basic attack (auto-targets even when facing away) ------------------
	clear_enemies()
	player.direction = "left"
	player.is_mage = true
	var fan_target := add_enemy(Vector2(110, 0))
	var fan_hp := fan_target.health
	player._start_basic_attack()
	tick(30)
	check(fan_target.health < fan_hp, "basic attack auto-targets a behind-facing enemy")

	# --- ability 3: aurora --------------------------------------------------
	clear_enemies()
	var a := add_enemy(Vector2(120, 0))
	var b := add_enemy(Vector2(-120, 60))
	msg = hero.use_ability(2, player)
	check(msg == "Aurora!", "aurora casts (%s)" % msg)
	check(a.is_cursed() and b.is_cursed(), "aurora cursed every enemy")
	var dot_before := a.health
	tick(35)
	check(a.health < dot_before, "aurora deals damage over time (%d -> %d)" % [dot_before, a.health])

	# --- cursed kill heals the mage ----------------------------------------
	clear_enemies()
	var victim := add_enemy(Vector2(40, 0), 5)
	player.health = player.max_health - 40
	var hp_before: int = player.health
	victim.apply_curse(600, player)
	victim.take_damage(99)
	check(victim.died_cursed, "cursed death is flagged")
	tick(2)
	check(player.health > hp_before, "cursed kill healed the mage (%d -> %d)" % [hp_before, player.health])

	print("\nMAGE KIT: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)

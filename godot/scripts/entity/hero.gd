class_name Hero
extends GameEntity
## Compact port of entity/Hero.java: identity, stats, recruitment, companion
## follow/auto-attack and the active-hero ability kit used by keys 1/2/3.

const CLASS_DATA := {
	"WARRIOR": {"health": 200, "mana": 70, "attack": 25, "asset": "vince", "colour": Color("d9c07a")},
	"MAGE": {"health": 70, "mana": 200, "attack": 10, "asset": "fel", "colour": Color("9b7fd4")},
	"ARCHER": {"health": 80, "mana": 20, "attack": 15, "asset": "vince", "colour": Color("7fbf7f")},
	"CLERIC": {"health": 90, "mana": 50, "attack": 12, "asset": "fel", "colour": Color("e8e0a0")},
	"ROGUE": {"health": 75, "mana": 10, "attack": 18, "asset": "vince", "colour": Color("c98f8f")},
	"ADVENTURER": {"health": 100, "mana": 100, "attack": 12, "asset": "sword_animations", "colour": Color("d0d0d0")},
}

## Preloaded so the mage kit resolves even when the editor's global class cache
## has not picked up these newer class_name scripts yet.
const ArcaneOrbScript := preload("res://scripts/entity/arcane_orb.gd")
const EclipseProjectileScript := preload("res://scripts/entity/eclipse_projectile.gd")

## Aurora weather damage-over-time: 5 damage every 30 ticks for 600 ticks.
const AURORA_DOT_DAMAGE := 5
const AURORA_DOT_TICKS := 600

var game: Node = null
var hero_name: String = ""
var hero_class: String = "WARRIOR"
var asset: String = "vince"
var colour := Color.WHITE
var level: int = 1
var max_health: int = 120
var health: int = 120
var max_mana: int = 70
var mana: int = 70
var attack: int = 20
var defense: int = 5
var crit_chance: int = 5
var is_recruited: bool = false
var is_active_player: bool = false
var is_attacking: bool = false
var attack_counter: int = 0
var attack_frame: int = 0
var attack_len: int = 6
var dying_state: bool = false
var death_counter: int = 0
var death_frame: int = 1
var dead: bool = false
var companion_ai_tick: int = 0
var follow_distance: float = 60.0
var recruit_lines: Array = []
var walk_index: int = 0
var walk_timer: int = 0
var _walk_cache: Dictionary = {}
var _attack_cache: Dictionary = {}
var _hurt_cache: Array = []
var ability_cooldowns: Array = [0, 0, 0]


func _init(p_game: Node = null, p_name: String = "Hero", p_class: String = "WARRIOR",
		px: float = 0.0, py: float = 0.0) -> void:
	game = p_game
	hero_name = p_name
	hero_class = p_class
	x = px
	y = py
	speed = 3.0
	direction = "down"
	var data: Dictionary = CLASS_DATA.get(p_class, CLASS_DATA["WARRIOR"])
	max_health = int(data["health"])
	health = max_health
	max_mana = int(data["mana"])
	mana = max_mana
	attack = int(data["attack"])
	asset = String(data["asset"])
	colour = data["colour"]
	recruit_lines = [
		"%s: \"The road ahead is perilous. My blade is yours.\"" % p_name,
		"%s: \"Let me join your cause.\"" % p_name,
	]


func class_label() -> String:
	return hero_class.capitalize()


func recruit() -> void:
	is_recruited = true


func update(player: Player) -> void:
	for i in range(ability_cooldowns.size()):
		if ability_cooldowns[i] > 0:
			ability_cooldowns[i] -= 1

	if is_attacking:
		attack_counter += 1
		if attack_counter > 4:
			attack_counter = 0
			attack_frame += 1
			if attack_frame >= attack_len:
				attack_frame = 0
				is_attacking = false
				walk_index = 0

	if health <= 0 and not dying_state:
		dying_state = true
		dead = true
		death_counter = 0
		death_frame = 1
		is_attacking = false
	if dying_state:
		death_counter += 1
		if death_counter > 6:
			death_counter = 0
			death_frame = mini(6, death_frame + 1)
		return
	if not is_recruited:
		# Idle recruits breathe, and face the player when close.
		if center().distance_to(player.center()) < Config.TILE_SIZE * 2.0:
			var d := player.center() - center()
			_face(d)
		return

	companion_ai_tick += 1
	if companion_ai_tick < 2:
		_update_frame_anim()
		return
	companion_ai_tick = 0

	var to_player := Vector2(player.x - x, player.y - y)
	if to_player.length() > follow_distance:
		var move := to_player.normalized() * speed
		_face(move)
		var moved := false
		if move.x != 0.0 and game.can_move_to(Vector2(x + move.x, y), self):
			x += move.x
			moved = true
		if move.y != 0.0 and game.can_move_to(Vector2(x, y + move.y), self):
			y += move.y
			moved = true
		if moved:
			walk_timer += 1
			if walk_timer > 11:
				walk_timer = 0
				walk_index = (walk_index + 1) % 9
		else:
			walk_index = 0
	else:
		walk_index = 0

	# Auto-attack the closest target inside two tiles.
	if hero_class != "CLERIC":
		var target := _nearest_enemy()
		if target != null and not is_attacking and center().distance_to(target.center()) < Config.TILE_SIZE * 2.0:
			attack_target(target)
	elif health < max_health * 0.7 and mana >= 10:
		heal_player(player)


func _update_frame_anim() -> void:
	if not is_attacking:
		walk_index = 0


func _nearest_enemy() -> Enemy:
	var best: Enemy = null
	var shortest := INF
	for e: Enemy in game.enemies:
		if e == null or not e.is_targetable_in_battle():
			continue
		var d := center().distance_squared_to(e.center())
		if d < shortest:
			shortest = d
			best = e
	return best


func attack_target(target: Enemy) -> void:
	_face(target.center() - center())
	is_attacking = true
	attack_counter = 0
	attack_frame = 0
	attack_len = 6
	var dmg := attack + randi_range(0, 3)
	if randi_range(0, 99) < crit_chance:
		dmg = int(dmg * 1.6)
	var dealt := target.take_damage(dmg)
	target.show_health_counter = 60
	target.threat_table.add_threat(self, dealt)
	target.morale.on_damage_taken(dealt)


func heal_player(player: Player) -> void:
	if mana < 10:
		return
	mana -= 10
	player.health = mini(player.max_health, player.health + 12)
	is_attacking = true
	attack_counter = 0
	attack_frame = 0


## Ability kit for keys 1/2/3 when this hero is the controlled one.
func use_ability(index: int, player: Player) -> String:
	if index < 0 or index > 2:
		return ""
	if ability_cooldowns[index] > 0:
		return "%s is not ready (%.1fs)" % [_ability_name(index), ability_cooldowns[index] / 60.0]
	var cost := _ability_cost(index)
	if mana < cost:
		return "Not enough mana."
	if hero_class == "ADVENTURER" and index == 0 and _nearest_enemy_to(player) == null:
		return "No enemy to strike."
	if hero_class == "MAGE" and index == 0 and _nearest_enemy_within(player, ArcaneOrbScript.SEARCH_RANGE) == null:
		return "No enemy to curse."
	mana -= cost
	ability_cooldowns[index] = _ability_cooldown(index)

	match hero_class:
		"WARRIOR":
			if index == 0:
				_fire_tornado(player)
				return "Fire tornado!"
			elif index == 1:
				_meteor(player)
				return "Meteor!"
			else:
				_nuke(player)
				return "Nuke!"
		"MAGE":
			if index == 0:
				_arcane_orb(player)
				return "Arcane orb!"
			elif index == 1:
				_eclipse(player)
				return "Eclipse!"
			else:
				_aurora(player)
				return "Aurora!"
		"ARCHER":
			if index == 0:
				_volley(player, 5)
				return "Arrow volley!"
			elif index == 1:
				player.apply_ability_aura(240, 5, 0)
				return "Steady aim!"
			else:
				_damage_around(player, 4.0, 14)
				return "Rain of arrows!"
		"CLERIC":
			if index == 0:
				player.health = mini(player.max_health, player.health + 35)
				player.apply_ability_aura(240, 0, 8)
				return "Blessing!"
			elif index == 1:
				player.health = mini(player.max_health, player.health + 15)
				player.apply_ability_aura(300, 2, 12)
				return "Sanctuary!"
			else:
				_damage_around(player, 3.0, 18)
				return "Radiance!"
		"ROGUE":
			if index == 0:
				_damage_around(player, 2.2, 30)
				return "Shadow strike!"
			elif index == 1:
				_stun_around(player, 2.5, 30)
				return "Smoke bomb!"
			else:
				_damage_around(player, 1.6, 45)
				return "Backstab!"
		"ADVENTURER":
			if index == 0:
				return _lightning_strike(player)
			elif index == 1:
				_damage_around(player, 2.5, 35)
				_burst_effect(player, "thunderclap")
				return "Thunderclap!"
			else:
				_storm_cloud(player)
				return "Storm cloud!"
		_:
			_damage_around(player, 2.6, 16)
			return "Strike!"


func _ability_name(index: int) -> String:
	match hero_class:
		"WARRIOR":
			return ["Fire Tornado", "Meteor", "Nuke"][index]
		"MAGE":
			return ["Arcane Orb", "Eclipse", "Aurora"][index]
		"ARCHER":
			return ["Arrow Volley", "Steady Aim", "Rain of Arrows"][index]
		"CLERIC":
			return ["Blessing", "Sanctuary", "Radiance"][index]
		"ROGUE":
			return ["Shadow Strike", "Smoke", "Backstab"][index]
		"ADVENTURER":
			return ["Lightning Strike", "Thunderclap", "Storm Cloud"][index]
	return "Strike"


## Public label used by the HUD ability bar.
func ability_name(index: int) -> String:
	return _ability_name(clampi(index, 0, 2))


## Advance this hero's ability cooldowns by one game tick.
func tick_cooldowns() -> void:
	for i in range(ability_cooldowns.size()):
		if ability_cooldowns[i] > 0:
			ability_cooldowns[i] -= 1


func _ability_cost(index: int) -> int:
	return [10, 15, 20][index]


func _ability_cooldown(index: int) -> int:
	match hero_class:
		"WARRIOR":
			return [0, 0, 0][index]
		"ADVENTURER":
			return [0, 0, 0][index]
		"MAGE":
			# Orb / Eclipse / Aurora: 240=4s / 480=8s / 900=15s.
			return [0, 0, 0][index]
		_:
			return [180, 360, 300][index]


func _damage_around(player: Player, radius_tiles: float, dmg: int) -> void:
	var origin := player.center()
	for enemy: Enemy in game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		if origin.distance_to(enemy.center()) <= Config.TILE_SIZE * radius_tiles:
			var dealt := enemy.take_damage(dmg)
			enemy.show_health_counter = 60
			enemy.threat_table.add_threat(player, dealt)
			enemy.morale.on_damage_taken(dealt)


func _stun_around(player: Player, radius_tiles: float, ticks: int) -> void:
	var origin := player.center()
	for enemy: Enemy in game.enemies:
		if enemy != null and enemy.is_targetable_in_battle() and origin.distance_to(enemy.center()) <= Config.TILE_SIZE * radius_tiles:
			enemy.stun_timer = maxi(enemy.stun_timer, ticks)
			enemy.show_health_counter = 60


func _pull_nearby(player: Player) -> void:
	var origin := player.center()
	for enemy: Enemy in game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		var d: Vector2 = origin - enemy.center()
		if d.length() < Config.TILE_SIZE * 4.0 and d.length() > 1.0:
			enemy.apply_knockback(d.normalized(), 24.0)


func _burst_effect(player: Player, effect_name: String) -> void:
	var area := AreaEffect.new(player.center().x, player.center().y, int(Config.TILE_SIZE * 3.5), 40,
		AreaEffect.Type.STUN_AND_DAMAGE, false, player)
	area.anim_frames = Assets.effect_frames(effect_name)
	if effect_name == "thunderclap":
		# pixelfx sheet: 288x156, caster origin at (144, 124), reach 104px, 30fps.
		area.anim_anchor = Vector2(144, 124)
		area.anim_scale = float(area.radius) / 104.0
		area.anim_speed = 2
		area.stun_window = area.duration
		area.stun_ticks = 90
		area.duration = maxi(area.duration, area.anim_frames.size() * area.anim_speed)
	player.areas.append(area)


func _nearest_enemy_to(player: Player) -> Enemy:
	var best: Enemy = null
	var shortest := INF
	for enemy: Enemy in game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		var d := player.center().distance_squared_to(enemy.center())
		if d < shortest:
			shortest = d
			best = enemy
	return best


## Ability 1: a lightning strike on the nearest enemy. No cooldown, so it can be
## chained as fast as the player's mana allows.
func _lightning_strike(player: Player) -> String:
	var target := _nearest_enemy_to(player)
	if target == null:
		return "No enemy to strike."
	var dmg := 30
	var dealt := target.take_damage(dmg)
	target.show_health_counter = 60
	target.threat_table.add_threat(player, dealt)
	target.morale.on_damage_taken(dealt)
	var feet := target.center() + Vector2(0, Config.TILE_SIZE * 0.5)
	_spawn_strike_effect(player, feet)
	return "Lightning strike!"


func _spawn_strike_effect(player: Player, at: Vector2) -> void:
	var frames := Assets.effect_frames("lightning_strike")
	var area := AreaEffect.new(at.x, at.y, 24, maxi(1, frames.size()),
		AreaEffect.Type.STUN_AND_DAMAGE, false, player)
	area.anim_frames = frames
	area.stun_window = 0
	area.anim_anchor = Vector2(120, 228)
	area.anim_scale = 0.9
	area.anim_speed = 1
	player.areas.append(area)


## Ability 3: a storm cloud at the caster's feet that damages enemies, and heals
## and hastes the caster while they stay inside it.
func _storm_cloud(player: Player) -> void:
	var radius := int(Config.TILE_SIZE * 8.5)
	var cloud := StormCloud.new(player.center().x, player.center().y, radius, 600, player)
	cloud.anim_frames = Assets.effect_frames("storm_cloud")
	cloud.anim_anchor = Vector2(84, 164)
	cloud.anim_scale = 5.25
	player.areas.append(cloud)


## Warrior ability 1: a wandering fire tornado that drags in and burns enemies.
func _fire_tornado(player: Player) -> void:
	var tornado := FireTornado.new(player.center().x, player.center().y, player)
	tornado.anim_frames = Assets.effect_frames("fire/fire_tornado")
	player.areas.append(tornado)


## Warrior ability 2: a meteor on the nearest enemy (or ahead of the caster),
## leaving a flame pillar at the impact point.
func _meteor(player: Player) -> void:
	var target := _nearest_enemy_within(player, Config.TILE_SIZE * 10.0)
	var at := player.center() + player.facing_vector() * Config.TILE_SIZE * 3.0
	if target != null:
		at = target.center() + Vector2(0, Config.TILE_SIZE * 0.5)
	var meteor := MeteorStrike.new(at.x, at.y, player)
	meteor.configure(Assets.effect_frames("fire/meteor"), Assets.effect_frames("fire/flame_pillar"))
	player.areas.append(meteor)


## Warrior ability 3: a nuke centred on the caster that blasts enemies away,
## deals heavy damage and sets survivors alight.
func _nuke(player: Player) -> void:
	var origin := player.center()
	var radius := Config.TILE_SIZE * 9.0
	var dmg := 120
	for enemy: Enemy in game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		var offset: Vector2 = enemy.center() - origin
		if offset.length() > radius:
			continue
		# Launch first, while the enemy is still targetable, then apply damage.
		if offset.length() > 1.0:
			enemy.apply_knockback(offset.normalized(), 220.0)
		var dealt := enemy.take_damage(dmg)
		enemy.show_health_counter = 60
		enemy.threat_table.add_threat(player, dealt)
		enemy.morale.on_damage_taken(dealt)
		if enemy.health > 0:
			enemy.apply_burn(360, 5, player)
	var frames := Assets.effect_frames("explosions/nuke")
	var area := AreaEffect.new(origin.x, origin.y, int(radius), maxi(1, frames.size() * 2),
		AreaEffect.Type.STUN_AND_DAMAGE, false, player)
	area.anim_frames = frames
	area.anim_speed = 2
	area.anim_anchor = Vector2(200, 284)
	area.anim_scale = 1.75
	area.stun_window = 0
	player.areas.append(area)


func _nearest_enemy_within(player: Player, max_distance: float) -> Enemy:
	var best: Enemy = null
	var shortest := max_distance
	for enemy: Enemy in game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		var d := player.center().distance_to(enemy.center())
		if d <= shortest:
			shortest = d
			best = enemy
	return best


## Mage ability 1: a bouncing arcane orb that curses every enemy it touches.
func _arcane_orb(player: Player) -> void:
	var orb: GameProjectile = ArcaneOrbScript.new(player.center().x, player.center().y, game, player)
	player.projectiles.append(orb)


## Mage ability 2: fire a black sun that explodes and curses enemies on contact.
## Auto-targets the nearest enemy in range, otherwise fires where the mage faces.
func _eclipse(player: Player) -> void:
	var f := player.facing_vector()
	var target := _nearest_enemy_within(player, Config.TILE_SIZE * 10.0)
	if target != null:
		var offset: Vector2 = target.center() - player.center()
		if offset.length() > 1.0:
			f = offset.normalized()
	var sun: GameProjectile = EclipseProjectileScript.new(player.center().x, player.center().y, f, game, player)
	player.projectiles.append(sun)


## Mage ability 3: change the weather, cursing every enemy on the field while
## the aurora plays across the screen.
func _aurora(player: Player) -> void:
	var frames := Assets.effect_frames("weather/aurora")
	if not frames.is_empty():
		var area := AreaEffect.new(player.center().x, player.center().y, Config.SCREEN_WIDTH,
			maxi(1, frames.size() * 6), AreaEffect.Type.STUN_AND_DAMAGE, true, player)
		area.anim_frames = frames
		area.anim_speed = 6
		area.anim_anchor = Vector2(160, 90)
		area.anim_scale = 3.2
		area.stun_window = 0
		player.areas.append(area)
	for enemy: Enemy in game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		enemy.apply_curse(600, player)
		enemy.apply_aurora(AURORA_DOT_TICKS, AURORA_DOT_DAMAGE, player)


func _volley(player: Player, count: int) -> void:
	var target := _nearest_enemy()
	if target == null:
		return
	var base := (target.center() - player.center()).angle()
	for i in range(count):
		var angle := base + deg_to_rad(-18 + i * 9)
		var p := GameProjectile.new(player.center().x, player.center().y, cos(angle), sin(angle), 7, 6, Color.CYAN)
		p.friendly = true
		p.damage = 8
		player.projectiles.append(p)


func _face(delta: Vector2) -> void:
	if absf(delta.x) > absf(delta.y):
		direction = "left" if delta.x < 0 else "right"
	else:
		direction = "up" if delta.y < 0 else "down"


func current_frame() -> Texture2D:
	if dying_state:
		if _hurt_cache.is_empty():
			_hurt_cache = Assets.hero_hurt(asset)
		if _hurt_cache.size() > 0:
			return _hurt_cache[clampi(death_frame - 1, 0, _hurt_cache.size() - 1)]
		return null
	if is_attacking:
		var key := "atk|" + direction
		if not _attack_cache.has(key):
			_attack_cache[key] = Assets.hero_attack(asset, direction)
		var frames: Array = _attack_cache[key]
		if frames.size() > 0:
			return frames[clampi(attack_frame, 0, frames.size() - 1)]
	var wkey := "walk|" + direction
	if not _walk_cache.has(wkey):
		_walk_cache[wkey] = Assets.hero_walk(asset, direction)
	var walk: Array = _walk_cache[wkey]
	if walk.is_empty():
		return null
	return walk[clampi(walk_index, 0, walk.size() - 1)]


func draw(canvas: CanvasItem) -> void:
	var size := Config.TILE_SIZE * (2.8 if is_attacking else (0.9 if dying_state else 1.5))
	var pos := Vector2(x + (Config.TILE_SIZE - size) * 0.5, y + (Config.TILE_SIZE - size) * 0.5)
	var tex := current_frame()
	if tex != null:
		canvas.draw_texture_rect(tex, Rect2(pos, Vector2(size, size)), false)
	else:
		canvas.draw_rect(Rect2(pos, Vector2(size, size)), colour, true)
	if not is_recruited:
		# Recruitable marker: a soft golden ring and floating name.
		canvas.draw_arc(Vector2(x + Config.TILE_SIZE * 0.5, y + Config.TILE_SIZE * 0.5), 30.0, 0, TAU, 24, Color(0.88, 0.74, 0.41, 0.7), 2.0)
	elif health < max_health and not dead:
		var ratio := clampf(float(health) / float(max_health), 0.0, 1.0)
		var bar := Rect2(pos.x, pos.y - 8, size, 5)
		canvas.draw_rect(bar, Color(0.1, 0.1, 0.1, 0.85), true)
		canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), Color(0.35, 0.8, 0.45), true)

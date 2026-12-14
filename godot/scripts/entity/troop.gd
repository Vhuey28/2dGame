class_name Troop
extends GameEntity
## Port of entity/Troop.java — allied melee/archer troops. Orders: follow,
## charge, defend and roam, with formation slots around the player.

enum Role { MELEE, ARCHER }
enum Mode { IDLE, FOLLOW, CHARGE, DEFEND, ROAM }

const ARCHER_MIN_RANGE_TILES := 5.0
const ARCHER_PREFERRED_RANGE_TILES := 8.0
const ARCHER_MAX_RANGE_TILES := 12.0
const ROAM_RADIUS := 150.0

var game: Node = null
var role: Role = Role.MELEE
var mode: Mode = Mode.ROAM
var squad: Squad = null
var max_health: int = 120
var health: int = 120
var shoot_cooldown: int = 0
var attack_cooldown: int = 0
var ability_aura_ticks: int = 0
var ability_damage_bonus: int = 0
var ability_defense_bonus: int = 0
var threat_table := ThreatTable.new()
var morale := Morale.new()
var path: Array = []
var path_index: int = 0
var path_timer: int = 0
var projectiles: Array = []
var spawn_anchor: Vector2 = Vector2.ZERO

var roam_target: Vector2 = Vector2(-1, -1)
var roam_wait: int = 0

var is_attacking: bool = false
var attack_counter: int = 0
var attack_frame: int = 0
var attack_len: int = 6
var dying_state: bool = false
var death_counter: int = 0
var death_frame: int = 1
var dead: bool = false

var anim_index: int = 0
var anim_timer: int = 0
var _walk_cache: Dictionary = {}
var _attack_cache: Dictionary = {}


func _init(p_game: Node = null, px: float = 0.0, py: float = 0.0, p_role: Role = Role.MELEE) -> void:
	game = p_game
	role = p_role
	x = px
	y = py
	spawn_anchor = Vector2(px, py)
	speed = 3.0
	direction = "down"
	path_timer = randi_range(0, 45)
	if role == Role.MELEE:
		max_health = 120
		health = 120
		attack_len = 6
	else:
		max_health = 30
		health = 30
		attack_len = 13


func begin_charge() -> void:
	mode = Mode.CHARGE
	path = []
	path_index = 0
	path_timer = 0


func apply_ability_aura(ticks: int, damage_bonus: int, defense_bonus: int) -> void:
	ability_aura_ticks = maxi(ability_aura_ticks, ticks)
	ability_damage_bonus = maxi(ability_damage_bonus, damage_bonus)
	ability_defense_bonus = maxi(ability_defense_bonus, defense_bonus)


func take_damage(amount: int) -> void:
	var reduced := maxi(1, amount - (ability_defense_bonus if ability_aura_ticks > 0 else 0))
	health = maxi(0, health - reduced)


func update(player: Player) -> void:
	if ability_aura_ticks > 0:
		ability_aura_ticks -= 1
		if ability_aura_ticks == 0:
			ability_damage_bonus = 0
			ability_defense_bonus = 0

	if is_attacking:
		attack_counter += 1
		if attack_counter > 4:
			attack_counter = 0
			attack_frame += 1
			if attack_frame >= attack_len:
				attack_frame = 0
				is_attacking = false
				anim_index = 0

	var target := _combat_target()
	if health <= 0 and not dying_state:
		_begin_death()
	if dying_state:
		_update_death()
		return
	if dead:
		return

	var move := Vector2.ZERO
	match mode:
		Mode.FOLLOW, Mode.DEFEND:
			if squad != null and squad.members.has(self):
				var slot := squad.formation.slot_position(squad.members.find(self), player.x, player.y, _player_facing_angle(player))
				move = slot - Vector2(x, y)
			else:
				move = Vector2(player.x - 100 - x, player.y - y)
		Mode.CHARGE:
			if target == null:
				mode = Mode.IDLE
			else:
				target = _combat_target()
				var to_target := Vector2(target.x - x, target.y - y)
				var target_distance := to_target.length()
				if role == Role.ARCHER and target_distance <= Config.TILE_SIZE * ARCHER_MAX_RANGE_TILES:
					if target_distance < Config.TILE_SIZE * ARCHER_MIN_RANGE_TILES and target_distance > 0:
						move = -to_target
				else:
					var aim := Vector2(target.x, target.y)
					if role == Role.ARCHER and target_distance > 0:
						aim = Vector2(target.x, target.y) - to_target / target_distance * Config.TILE_SIZE * ARCHER_PREFERRED_RANGE_TILES
					path_timer -= 1
					if path.is_empty() or path_index >= path.size() or path_timer <= 0:
						path = AStarPathfinder.find_path(game.tile_manager, Vector2(x, y), aim)
						path_index = 0
						path_timer = randi_range(45, 64)
					if path_index < path.size():
						var wp: Vector2 = path[path_index]
						move = wp - center()
						if move.length() < 8.0:
							path_index += 1
					else:
						move = aim - Vector2(x, y)
		Mode.ROAM:
			roam_wait -= 1
			var need_target := roam_target.x < 0 or roam_wait <= 0
			if not need_target and Vector2(roam_target.x - x, roam_target.y - y).length() < 4.0:
				need_target = true
			if need_target:
				var angle := randf() * TAU
				roam_target = spawn_anchor + Vector2(cos(angle), sin(angle)) * ROAM_RADIUS * randf()
				path = AStarPathfinder.find_path(game.tile_manager, Vector2(x, y), roam_target)
				path_index = 0
				roam_wait = randi_range(120, 240)
			elif path_index < path.size():
				var wp: Vector2 = path[path_index]
				move = wp - center()
				if move.length() < 8.0:
					path_index += 1
		_:
			move = Vector2.ZERO

	if move.length() > 0.0:
		move = move.normalized() * speed
		_face(move)
		var moved := false
		if move.x != 0.0 and game.can_move_to(Vector2(x + move.x, y), self):
			x += move.x
			moved = true
		if move.y != 0.0 and game.can_move_to(Vector2(x, y + move.y), self):
			y += move.y
			moved = true
		if moved:
			anim_timer += 1
			if anim_timer > 11:
				anim_timer = 0
				anim_index = (anim_index + 1) % 9
	else:
		anim_index = 0

	if role == Role.ARCHER:
		if shoot_cooldown > 0:
			shoot_cooldown -= 1
		if shoot_cooldown == 0 and target != null and is_instance_valid(target):
			_shoot(target)
	else:
		if attack_cooldown > 0:
			attack_cooldown -= 1
		if target != null and is_instance_valid(target) and attack_cooldown == 0:
			var distance := center().distance_to(target.center())
			if distance < Config.TILE_SIZE + 8:
				_melee(target)

	_update_projectiles()
	threat_table.decay()
	morale.tick()


func _combat_target() -> Enemy:
	if mode == Mode.IDLE:
		return null
	if role == Role.ARCHER and mode == Mode.FOLLOW:
		pass
	var nearest: Enemy = null
	var shortest := INF
	for enemy in game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		var d := center().distance_squared_to(enemy.center())
		if d < shortest:
			shortest = d
			nearest = enemy
	# Allies only engage inside a sensible radius unless charging.
	if mode != Mode.CHARGE and nearest != null and sqrt(shortest) > Config.TILE_SIZE * 10:
		return null
	return nearest


func _melee(target: Enemy) -> void:
	_face(target.center() - center())
	is_attacking = true
	attack_counter = 0
	attack_frame = 0
	attack_len = 6
	var dmg := 9 + (ability_damage_bonus if ability_aura_ticks > 0 else 0)
	var dealt := target.take_damage(dmg)
	target.show_health_counter = 60
	target.threat_table.add_threat(self, 10)
	target.morale.on_damage_taken(dealt)
	attack_cooldown = 45


func _shoot(target: Enemy) -> void:
	var d := target.center() - center()
	if d.length() < 0.001:
		return
	_face(d)
	var p := GameProjectile.new(center().x, center().y, d.normalized().x, d.normalized().y, 5, 6, Color.CYAN)
	p.friendly = true
	p.damage = 6 + (ability_damage_bonus if ability_aura_ticks > 0 else 0)
	projectiles.append(p)
	is_attacking = true
	attack_counter = 0
	attack_frame = 0
	attack_len = 13
	shoot_cooldown = 90


func _update_projectiles() -> void:
	for p in projectiles:
		p.update()
		if p.dead:
			continue
		for enemy: Enemy in game.enemies:
			if enemy == null or not enemy.is_targetable_in_battle():
				continue
			if p.hits_rect(enemy.rect()):
				var dealt: int = enemy.take_damage(p.damage)
				enemy.show_health_counter = 60
				enemy.threat_table.add_threat(self, 10)
				enemy.morale.on_damage_taken(dealt)
				p.dead = true
				break
	projectiles = projectiles.filter(func(p): return not p.dead)


func _begin_death() -> void:
	dying_state = true
	dead = true
	death_counter = 0
	death_frame = 1
	is_attacking = false


func _update_death() -> void:
	death_counter += 1
	if death_counter > 6:
		death_counter = 0
		death_frame += 1
		if death_frame > 6:
			death_frame = 6
			x = -1000
			y = -1000


func _face(delta: Vector2) -> void:
	if absf(delta.x) > absf(delta.y):
		direction = "left" if delta.x < 0 else "right"
	else:
		direction = "up" if delta.y < 0 else "down"


func _player_facing_angle(player: Player) -> float:
	match player.direction:
		"right": return 0.0
		"left": return PI
		"up": return -PI / 2
		"down": return PI / 2
		"upRight": return -PI / 4
		"upLeft": return -3 * PI / 4
		"downRight": return PI / 4
		"downLeft": return 3 * PI / 4
	return 0.0


func current_frame() -> Texture2D:
	var asset := "allyFootTroop" if role == Role.MELEE else "allyArchers"
	if dying_state:
		if role == Role.MELEE:
			var ready := Assets.hero_hurt(asset)
			return ready[clampi(death_frame - 1, 0, ready.size() - 1)] if ready.size() > 0 else null
		var hurt := Assets.enemy_frames(asset, "hurt", direction)
		return hurt[clampi(death_frame - 1, 0, hurt.size() - 1)] if hurt.size() > 0 else null
	if is_attacking:
		var kind := "shoot" if role == Role.ARCHER else "slash"
		var key := kind + "|" + direction
		if not _attack_cache.has(key):
			if role == Role.ARCHER:
				_attack_cache[key] = Assets.enemy_frames(asset, "shoot", direction)
			else:
				_attack_cache[key] = Assets.frames("res://assets/player/" + asset + "/custom/slash_oversize/" + _cardinal(direction) + "/", 6)
		var frames: Array = _attack_cache[key]
		if frames.size() > 0:
			return frames[clampi(attack_frame, 0, frames.size() - 1)]
	var wkey := "walk|" + direction
	if not _walk_cache.has(wkey):
		_walk_cache[wkey] = Assets.enemy_frames(asset, "walk", direction)
	var walk: Array = _walk_cache[wkey]
	if walk.is_empty():
		return null
	return walk[clampi(anim_index, 0, walk.size() - 1)]


func _cardinal(direction_name: String) -> String:
	match direction_name:
		"upLeft", "downLeft", "left":
			return "left"
		"upRight", "downRight", "right":
			return "rig1ht"
		"up":
			return "up"
	return "down"


func draw_size() -> float:
	if role == Role.MELEE:
		return Config.TILE_SIZE * (1.5 if is_attacking else (1.5 if dying_state else 2.0))
	return Config.TILE_SIZE * (1.5 if dying_state else 2.0)


func draw(canvas: CanvasItem) -> void:
	var size := draw_size()
	var pos := Vector2(x + (Config.TILE_SIZE - size) * 0.5, y + (Config.TILE_SIZE - size) * 0.5)
	var tex := current_frame()
	if tex != null:
		canvas.draw_texture_rect(tex, Rect2(pos, Vector2(size, size)), false)
	else:
		canvas.draw_rect(Rect2(pos, Vector2(size, size)), Color.CYAN, true)
	for p in projectiles:
		p.draw(canvas)
	if health < max_health and not dead:
		var ratio := clampf(float(health) / float(max_health), 0.0, 1.0)
		var bar := Rect2(pos.x, pos.y - 8, size, 5)
		canvas.draw_rect(bar, Color(0.1, 0.1, 0.1, 0.85), true)
		canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), Color(0.25, 0.75, 0.95), true)

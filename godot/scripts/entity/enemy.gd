class_name Enemy
extends GameEntity
## Port of entity/Enemy.java. Handles the four enemy kinds, aggro/pathing,
## melee and archer attacks, morale rout/surrender and death animations.

enum Kind { BASIC, ARCHER, COMMANDER, TROOP }

## Ticks between burn damage ticks.
const BURN_INTERVAL := 30
## Ticks between aurora (weather) damage-over-time ticks.
const AURORA_INTERVAL := 30
## Cursed enemies move slower and take extra damage from every source.
const CURSE_DAMAGE_MULT := 1.35
const CURSE_SLOW_MULT := 0.55

var game: Node = null
var kind: Kind = Kind.BASIC
var max_health: int = 20
var health: int = 20
var show_health_counter: int = 0
var gold_drop: int = 2
var damage: int = 5
var chase_range: float = Config.CHASE_RANGE
var dead: bool = false
var routed: bool = false
var surrendered: bool = false
var escaped: bool = false

var threat_table := ThreatTable.new()
var morale := Morale.new()

var spawn_anchor: Vector2 = Vector2.ZERO
var path: Array = []
var path_index: int = 0
var path_timer: int = 0
var attack_cooldown: int = 0
var stun_timer: int = 0
var shoot_cooldown: int = 0

## Burn status: damage over time plus the burning visual.
var burn_ticks: int = 0
var burn_damage: int = 0
var burn_tick_timer: int = 0
var burn_source: Player = null

## Aurora weather damage-over-time left behind by the mage's third ability.
var aurora_ticks: int = 0
var aurora_damage: int = 0
var aurora_tick_timer: int = 0
var aurora_source: Player = null

## Cursed status: slow + damage vulnerability plus the pixelfx curse overlay.
var curse_ticks: int = 0
var curse_source: Player = null
var died_cursed: bool = false
var death_curse_source: Player = null

var is_attacking: bool = false
var attack_anim_counter: int = 0
var attack_anim_frame: int = 0
var attack_anim_len: int = 6

var dying_state: bool = false
var death_counter: int = 0
var death_frame: int = 1
var death_complete: bool = false
var loot_dropped: bool = false

var roam_target: Vector2 = Vector2(-1, -1)
var roam_wait: int = 0
const ROAM_RADIUS := 200.0

var anim_index: int = 0
var anim_timer: int = 0
var projectiles: Array = []

var _asset: String = ""
var _walk_cache: Dictionary = {}
var _attack_cache: Dictionary = {}
var _hurt_cache: Array = []
var _rout_ticks: int = 0
var _rout_start: Vector2 = Vector2.ZERO
var _facing_updated: bool = false
var _burn_frames: Array = []
var _burn_anim_counter: int = 0
var _burn_anim_frame: int = 0
var _curse_frames: Array = []
var _curse_anim_counter: int = 0
var _curse_anim_frame: int = 0


func _init(p_game: Node = null, p_kind: Kind = Kind.BASIC) -> void:
	game = p_game
	kind = p_kind
	speed = 2.0
	direction = "down"
	x = Config.TILE_SIZE * 20.0
	y = Config.TILE_SIZE * 10.0
	_apply_kind()
	spawn_anchor = Vector2(x, y)


func _apply_kind() -> void:
	match kind:
		Kind.COMMANDER:
			_asset = "enemyCommander_animations"
			max_health = 60
			speed = 1.5
			damage = 12
			gold_drop = 10
			attack_anim_len = 8
		Kind.ARCHER:
			_asset = "enemyArchers"
			max_health = 30
			speed = 1.5
			damage = 8
			gold_drop = 5
			attack_anim_len = 13
		Kind.TROOP:
			_asset = "enemyTroops"
			max_health = 40
			speed = 1.5
			damage = 10
			gold_drop = 8
			attack_anim_len = 6
		_:
			_asset = ""
			max_health = 20
			speed = 2.0
			damage = 5
			gold_drop = 2
			attack_anim_len = 6
	health = max_health


func set_spawn_anchor(px: float, py: float) -> void:
	spawn_anchor = Vector2(px, py)


func is_targetable_in_battle() -> bool:
	return not dead and health > 0 and not surrendered and not escaped


func is_standing_to_fight() -> bool:
	return is_targetable_in_battle() and not routed


func should_show_health_bar() -> bool:
	return show_health_counter > 0 or health < max_health


func begin_rout() -> void:
	if not is_targetable_in_battle():
		return
	routed = true
	surrendered = false
	_rout_ticks = 0
	_rout_start = Vector2(x, y)
	_stop_battle_actions()


func surrender() -> void:
	if dead or health <= 0 or escaped:
		return
	surrendered = true
	routed = false
	_stop_battle_actions()
	projectiles.clear()


func mark_escaped() -> void:
	escaped = true
	routed = false
	surrendered = false
	_stop_battle_actions()
	projectiles.clear()
	x = -1000
	y = -1000


func _stop_battle_actions() -> void:
	is_attacking = false
	attack_cooldown = 0
	shoot_cooldown = 0
	path = []
	path_index = 0


func apply_knockback(dir: Vector2, distance: float) -> void:
	if not is_targetable_in_battle() or distance <= 0.0:
		return
	var d := dir.normalized()
	var steps := maxi(1, int(round(distance / 2.0)))
	for i in range(steps):
		var moved := false
		if game.can_move_to(Vector2(x + d.x * 2, y + d.y * 2), self):
			x += d.x * 2
			y += d.y * 2
			moved = true
		else:
			if d.x != 0.0 and game.can_move_to(Vector2(x + d.x * 2, y), self):
				x += d.x * 2
				moved = true
			if d.y != 0.0 and game.can_move_to(Vector2(x, y + d.y * 2), self):
				y += d.y * 2
				moved = true
		if not moved:
			break
	path = []
	path_index = 0


## Applies damage after the cursed vulnerability bonus and returns the damage
## actually dealt. Every damage source routes through here so curses work
## everywhere and cursed kills can be credited back to the caster.
func take_damage(amount: int) -> int:
	if amount <= 0:
		return 0
	var dmg := amount
	if curse_ticks > 0:
		dmg = int(ceil(float(amount) * CURSE_DAMAGE_MULT))
	var was_alive := health > 0
	health = maxi(0, health - dmg)
	if was_alive and health <= 0 and curse_ticks > 0:
		died_cursed = true
		death_curse_source = curse_source
	return dmg


## Movement speed after the cursed slow is applied.
func move_speed() -> float:
	return speed * (CURSE_SLOW_MULT if curse_ticks > 0 else 1.0)


## Apply/refresh the cursed status. Cursed enemies move slower, take extra
## damage and show the pixelfx violet smoke/skull overlay.
func apply_curse(ticks: int, source: Player) -> void:
	if not is_targetable_in_battle() or health <= 0:
		return
	curse_ticks = maxi(curse_ticks, ticks)
	curse_source = source
	if _curse_frames.is_empty():
		_curse_frames = Assets.effect_frames("status/cursed")


func is_cursed() -> bool:
	return curse_ticks > 0


func _tick_curse() -> void:
	if curse_ticks <= 0:
		return
	curse_ticks -= 1
	if not _curse_frames.is_empty():
		_curse_anim_counter += 1
		if _curse_anim_counter >= 4:
			_curse_anim_counter = 0
			_curse_anim_frame = (_curse_anim_frame + 1) % _curse_frames.size()
	if curse_ticks <= 0:
		curse_source = null
		_curse_anim_frame = 0
		_curse_anim_counter = 0


## Apply/refresh the burn status. Burning deals `damage` every BURN_INTERVAL
## ticks for `ticks` ticks, and plays the pixelfx burning flames.
func apply_burn(ticks: int, damage: int, source: Player) -> void:
	if not is_targetable_in_battle() or health <= 0:
		return
	burn_ticks = maxi(burn_ticks, ticks)
	burn_damage = maxi(burn_damage, damage)
	burn_source = source
	if _burn_frames.is_empty():
		_burn_frames = Assets.effect_frames("status/burning")


func _tick_burn() -> void:
	if burn_ticks <= 0:
		return
	burn_ticks -= 1
	if not _burn_frames.is_empty():
		_burn_anim_counter += 1
		if _burn_anim_counter >= 2:
			_burn_anim_counter = 0
			_burn_anim_frame = (_burn_anim_frame + 1) % _burn_frames.size()
	burn_tick_timer += 1
	if burn_tick_timer >= BURN_INTERVAL:
		burn_tick_timer = 0
		if burn_damage > 0:
			var dmg := take_damage(burn_damage)
			show_health_counter = 60
			if burn_source != null:
				threat_table.add_threat(burn_source, dmg)
			morale.on_damage_taken(dmg)
	if burn_ticks <= 0:
		burn_damage = 0
		burn_source = null
		_burn_anim_frame = 0
		_burn_anim_counter = 0


## Apply/refresh the aurora damage-over-time left behind by the mage's weather
## change. It deals `damage` every AURORA_INTERVAL ticks for `ticks` ticks.
func apply_aurora(ticks: int, damage: int, source: Player) -> void:
	if not is_targetable_in_battle() or health <= 0:
		return
	aurora_ticks = maxi(aurora_ticks, ticks)
	aurora_damage = maxi(aurora_damage, damage)
	aurora_source = source


func _tick_aurora() -> void:
	if aurora_ticks <= 0:
		return
	aurora_ticks -= 1
	aurora_tick_timer += 1
	if aurora_tick_timer >= AURORA_INTERVAL:
		aurora_tick_timer = 0
		if aurora_damage > 0:
			var dmg := take_damage(aurora_damage)
			show_health_counter = 60
			if aurora_source != null:
				threat_table.add_threat(aurora_source, dmg)
			morale.on_damage_taken(dmg)
	if aurora_ticks <= 0:
		aurora_damage = 0
		aurora_source = null


func _draw_burn(canvas: CanvasItem) -> void:
	if burn_ticks <= 0 or _burn_frames.is_empty():
		return
	var tex: Texture2D = _burn_frames[_burn_anim_frame]
	if tex == null:
		return
	# pixelfx burning: 72x80 with the actor's feet at (36, 70). Scale with the
	# enemy so the flames also cover commanders, capped to keep them readable.
	var scale := clampf(draw_size() / float(Config.TILE_SIZE) * 1.25, 1.0, 2.0)
	var feet := center() + Vector2(0, Config.TILE_SIZE * 0.5)
	var draw_pos := feet - Vector2(36, 70) * scale
	canvas.draw_texture_rect(tex, Rect2(draw_pos, Vector2(tex.get_width(), tex.get_height()) * scale), false)


func _draw_curse(canvas: CanvasItem) -> void:
	if curse_ticks <= 0 or _curse_frames.is_empty():
		return
	var tex: Texture2D = _curse_frames[_curse_anim_frame]
	if tex == null:
		return
	# pixelfx cursed: 64x84 with the actor's feet at (32, 76). Drawn behind the
	# enemy sprite so the stained body is hidden and the violet smoke, skull and
	# floor stain read as an aura around the enemy.
	var scale := clampf(draw_size() / float(Config.TILE_SIZE) * 1.25, 1.0, 2.0)
	var feet := center() + Vector2(0, Config.TILE_SIZE * 0.5)
	var draw_pos := feet - Vector2(32, 76) * scale
	canvas.draw_texture_rect(tex, Rect2(draw_pos, Vector2(tex.get_width(), tex.get_height()) * scale), false)


func update(player: Player) -> void:
	if player == null:
		return
	if health <= 0 and not dead:
		_begin_death()
	if dying_state:
		_update_death(player)
		return
	if dead or escaped:
		return
	_tick_curse()
	_tick_burn()
	_tick_aurora()
	if health <= 0:
		return
	if surrendered:
		_update_surrendered()
		return
	if routed:
		_update_routed(player)
		return

	var target: Object = threat_table.highest_target()
	if target == null:
		target = player
	var target_pos := _target_position(target, player)
	var target_center := target_pos + Vector2(Config.TILE_SIZE * 0.5, Config.TILE_SIZE * 0.5)
	var my_center := center()
	var dist_to_target := my_center.distance_to(target_center)
	var dist_to_player := my_center.distance_to(player.center())

	path_timer -= 1
	if path.is_empty() or path_index >= path.size() or path_timer <= 0:
		path = AStarPathfinder.find_path(game.tile_manager, Vector2(x, y), target_pos)
		path_index = 0
		path_timer = randi_range(48, 64)

	if stun_timer == 0 and dist_to_player < chase_range:
		_face_towards(target_center - my_center)
		_follow_path(target_center)
	elif stun_timer == 0 and kind != Kind.ARCHER:
		_roam()

	if kind == Kind.ARCHER and stun_timer == 0 and dist_to_player < chase_range and shoot_cooldown <= 0:
		_shoot_at_player(player)
	if (kind == Kind.COMMANDER or kind == Kind.TROOP) and stun_timer == 0 and attack_cooldown <= 0 and dist_to_target < Config.TILE_SIZE + 6:
		_melee_target(target, player)

	if is_attacking:
		attack_anim_counter += 1
		if attack_anim_counter > 4:
			attack_anim_counter = 0
			attack_anim_frame += 1
			if attack_anim_frame >= attack_anim_len:
				attack_anim_frame = 0
				is_attacking = false
				anim_index = 0

	_update_own_projectiles(player)
	_check_player_effects(player)

	threat_table.decay()
	morale.tick()
	if attack_cooldown > 0:
		attack_cooldown -= 1
	if stun_timer > 0:
		stun_timer -= 1
	if shoot_cooldown > 0:
		shoot_cooldown -= 1
	if show_health_counter > 0:
		show_health_counter -= 1

	for troop in game.troops:
		if troop == null or troop.health <= 0:
			continue
		threat_table.add_proximity_threat(troop, center().distance_to(troop.center()), chase_range)


func _target_position(target: Object, player: Player) -> Vector2:
	if target != null and is_instance_valid(target) and target != player:
		if target is GameEntity:
			return target.center() - Vector2(Config.TILE_SIZE * 0.5, Config.TILE_SIZE * 0.5)
	return Vector2(player.x, player.y)


func _face_towards(delta: Vector2) -> void:
	if delta.length() < 0.001:
		return
	if delta.y < -0.707 and delta.x < -0.707:
		direction = "upLeft"
	elif delta.y < -0.707 and delta.x > 0.707:
		direction = "upRight"
	elif delta.y > 0.707 and delta.x < -0.707:
		direction = "downLeft"
	elif delta.y > 0.707 and delta.x > 0.707:
		direction = "downRight"
	elif absf(delta.x) > absf(delta.y):
		direction = "left" if delta.x < 0 else "right"
	else:
		direction = "up" if delta.y < 0 else "down"


func _follow_path(target_center: Vector2) -> void:
	var move := Vector2.ZERO
	if path_index < path.size():
		var wp: Vector2 = path[path_index]
		var to_wp := wp - center()
		if to_wp.length() < 10.0:
			path_index += 1
			return
		move = to_wp.normalized() * move_speed()
	else:
		var d := target_center - center()
		if d.length() > 4.0:
			move = d.normalized() * move_speed()

	if move == Vector2.ZERO:
		return
	var moved := false
	if move.x != 0.0 and game.can_move_to(Vector2(x + move.x, y), self):
		x += move.x
		moved = true
	if move.y != 0.0 and game.can_move_to(Vector2(x, y + move.y), self):
		y += move.y
		moved = true
	if moved:
		anim_timer += 1
		if anim_timer > 9:
			anim_timer = 0
			anim_index = (anim_index + 1) % 9
	else:
		anim_timer = 0
		anim_index = 0


func _melee_target(target: Object, player: Player) -> void:
	var target_center := player.center()
	if target != null and is_instance_valid(target) and target != player and target is GameEntity:
		target_center = target.center()
	_face_towards(target_center - center())
	is_attacking = true
	attack_anim_counter = 0
	attack_anim_frame = 0
	if target == player or target == null:
		player.take_damage(damage)
	elif target is Troop:
		target.take_damage(damage)
	elif target is Player:
		target.take_damage(damage)
	attack_cooldown = 40 if kind == Kind.COMMANDER else 30


func _shoot_at_player(player: Player) -> void:
	var d := player.center() - center()
	if d.length() < 0.001:
		return
	_face_towards(d)
	var dir := d.normalized()
	var p := GameProjectile.new(center().x, center().y, dir.x, dir.y, 4, 8, Color.MAGENTA)
	p.friendly = false
	p.damage = damage
	projectiles.append(p)
	is_attacking = true
	attack_anim_counter = 0
	attack_anim_frame = 0
	attack_anim_len = 13
	shoot_cooldown = 50


func _roam() -> void:
	if roam_target.x < 0 or roam_wait <= 0:
		if roam_wait > 0:
			roam_wait -= 1
			return
		for attempt in range(8):
			var angle := randf() * TAU
			var radius := randf() * ROAM_RADIUS
			var candidate := spawn_anchor + Vector2(cos(angle), sin(angle)) * radius
			if not game.tile_manager.is_blocked_world(candidate.x, candidate.y):
				roam_target = candidate
				break
		roam_wait = randi_range(90, 200)
		path = AStarPathfinder.find_path(game.tile_manager, Vector2(x, y), roam_target)
		path_index = 0
	if path_index < path.size():
		var wp: Vector2 = path[path_index]
		var to_wp := wp - center()
		if to_wp.length() < 10.0:
			path_index += 1
			return
		var move := to_wp.normalized() * move_speed() * 0.45
		if game.can_move_to(Vector2(x + move.x, y), self):
			x += move.x
		if game.can_move_to(Vector2(x, y + move.y), self):
			y += move.y


func _update_own_projectiles(player: Player) -> void:
	for p in projectiles:
		p.update()
		if not p.dead and p.hits_rect(player.rect()):
			player.take_damage(p.damage)
			p.dead = true
	projectiles = projectiles.filter(func(p): return not p.dead)


func _check_player_effects(player: Player) -> void:
	for p in player.projectiles:
		if p.dead:
			continue
		if p.hits_rect(rect()):
			if p.on_hit(self, player):
				p.dead = true
	for a in player.areas:
		if not a.contains(center()):
			continue
		if a.type == AreaEffect.Type.STUN_AND_DAMAGE and a.is_stunning():
			show_health_counter = 60
			stun_timer = maxi(stun_timer, a.stun_ticks)


func _begin_death() -> void:
	dead = true
	dying_state = true
	death_counter = 0
	death_frame = 1
	death_complete = false
	loot_dropped = false
	speed = 0.0
	damage = 0
	is_attacking = false
	_stop_battle_actions()


func _update_death(player: Player) -> void:
	death_counter += 1
	if death_counter > 6:
		death_counter = 0
		death_frame += 1
		if death_frame > 6:
			death_frame = 6
			death_complete = true
			if not loot_dropped:
				game.spawn_coins(int(center().x), int(center().y), gold_drop)
				loot_dropped = true
			x = -1000
			y = -1000


func _update_surrendered() -> void:
	_stop_battle_actions()
	if show_health_counter > 0:
		show_health_counter -= 1
	if stun_timer > 0:
		stun_timer -= 1
	threat_table.decay()
	morale.tick()
	for p in projectiles:
		p.update()
	projectiles.clear()


func _update_routed(player: Player) -> void:
	_rout_ticks += 1
	_check_player_effects(player)
	if health <= 0:
		return
	if stun_timer > 0:
		stun_timer -= 1
		return
	var away := center() - player.center()
	var home := spawn_anchor - Vector2(x, y)
	var steer := away.normalized() * 1.35 + home.normalized() * 0.45
	if steer.length() > 0.001:
		steer = steer.normalized()
		var flee_speed := maxf(1.2, move_speed() * 1.32)
		var move := steer * flee_speed
		var moved := false
		if game.can_move_to(Vector2(x + move.x, y), self):
			x += move.x
			moved = true
		if game.can_move_to(Vector2(x, y + move.y), self):
			y += move.y
			moved = true
		direction = ("left" if move.x < 0 else "right") if absf(move.x) > absf(move.y) else ("up" if move.y < 0 else "down")
		if moved:
			anim_timer += 1
			if anim_timer > 10:
				anim_timer = 0
				anim_index = (anim_index + 1) % 9
	if show_health_counter > 0:
		show_health_counter -= 1
	threat_table.decay()
	morale.tick()
	var player_distance := center().distance_to(player.center())
	var fled := Vector2(x, y).distance_to(_rout_start)
	var map_w: int = game.tile_manager.width
	var map_h: int = game.tile_manager.height
	var near_edge := x <= Config.TILE_SIZE * 1.2 or y <= Config.TILE_SIZE * 1.2 \
		or x >= (map_w - 2.2) * Config.TILE_SIZE or y >= (map_h - 2.2) * Config.TILE_SIZE
	if (_rout_ticks > 180 and near_edge) \
			or (fled > Config.TILE_SIZE * 14 and player_distance > Config.TILE_SIZE * 7) \
			or (_rout_ticks > 960 and player_distance > Config.TILE_SIZE * 7):
		mark_escaped()


func draw_size() -> float:
	match kind:
		Kind.COMMANDER:
			if is_attacking:
				return Config.TILE_SIZE * 2.8
			if dying_state:
				return Config.TILE_SIZE
			return Config.TILE_SIZE * 2.0
		Kind.ARCHER:
			if is_attacking:
				return Config.TILE_SIZE
			if dying_state:
				return Config.TILE_SIZE * 1.5
			return Config.TILE_SIZE * 2.0
		Kind.TROOP:
			if is_attacking:
				return Config.TILE_SIZE * 2.5
			if dying_state:
				return Config.TILE_SIZE * 1.5
			return Config.TILE_SIZE * 2.0
	return Config.TILE_SIZE


func current_frame() -> Texture2D:
	if _asset.is_empty():
		return null
	if dying_state:
		if _hurt_cache.is_empty():
			_hurt_cache = Assets.enemy_frames(_asset, "hurt", direction)
		if _hurt_cache.size() > 0:
			return _hurt_cache[clampi(death_frame - 1, 0, _hurt_cache.size() - 1)]
		return null
	if is_attacking:
		var kind_name := "shoot" if kind == Kind.ARCHER else ("thrust" if kind == Kind.COMMANDER else "slash")
		var key := kind_name + "|" + direction
		if not _attack_cache.has(key):
			_attack_cache[key] = Assets.enemy_frames(_asset, kind_name, direction)
		var frames: Array = _attack_cache[key]
		if frames.size() > 0:
			return frames[clampi(attack_anim_frame, 0, frames.size() - 1)]
	var wkey := "walk|" + direction
	if not _walk_cache.has(wkey):
		_walk_cache[wkey] = Assets.enemy_frames(_asset, "walk", direction)
	var walk: Array = _walk_cache[wkey]
	if walk.is_empty():
		return null
	return walk[clampi(anim_index, 0, walk.size() - 1)]


func draw(canvas: CanvasItem) -> void:
	_draw_curse(canvas)
	var size := draw_size()
	var pos := Vector2(x + (Config.TILE_SIZE - size) * 0.5, y + (Config.TILE_SIZE - size) * 0.5)
	var tex := current_frame()
	if tex != null:
		canvas.draw_texture_rect(tex, Rect2(pos, Vector2(size, size)), false)
	else:
		var col := Color.ORANGE if kind == Kind.BASIC else Color.CYAN
		canvas.draw_rect(Rect2(pos, Vector2(size, size)), col, true)
		canvas.draw_rect(Rect2(pos, Vector2(size, size)), Color.BLACK, false, 2.0)

	_draw_burn(canvas)

	for p in projectiles:
		p.draw(canvas)

	if should_show_health_bar():
		var ratio := clampf(float(health) / float(max_health), 0.0, 1.0)
		var bar := Rect2(pos.x, pos.y - 9, size, 6)
		canvas.draw_rect(bar, Color(0.55, 0.08, 0.06, 0.9), true)
		canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), Color(0.86, 0.22, 0.16), true)
		canvas.draw_rect(bar, Color(0.95, 0.95, 0.95, 0.8), false, 1.0)
	if not escaped and (routed or surrendered):
		var cx := pos.x + size * 0.5
		var fy := pos.y - 22
		canvas.draw_line(Vector2(cx, fy), Vector2(cx, fy + 14), Color(0.25, 0.25, 0.25), 2.0)
		var flag_col := Color.WHITE if surrendered else Color(1.0, 0.8, 0.3)
		canvas.draw_colored_polygon(PackedVector2Array([
			Vector2(cx, fy), Vector2(cx + 12, fy + 4), Vector2(cx, fy + 8)
		]), flag_col)

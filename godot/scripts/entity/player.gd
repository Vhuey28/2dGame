class_name Player
extends GameEntity
## Port of entity/Player.java: movement, stamina/mana, wide melee cleave,
## dodge and death. Hero abilities (keys 1/2/3) live in Hero. Rendering uses the
## original PNG animation sets.

const ATTACK_COOLDOWN_BASE := 16
const MELEE_DAMAGE := 12
const PROJECTILE_DAMAGE := 8
const DODGE_RANGE := 24.0

var game: Node = null

var max_health: int = 100
var health: int = 100
var max_stamina: int = 100
var stamina: int = 100
var max_mana: int = 100
var mana: int = 100
var stamina_regen_timer: int = 0
var mana_regen_timer: int = 0
var attack_cooldown: int = 0
var attack_cooldown_base: int = ATTACK_COOLDOWN_BASE
var melee_damage: int = MELEE_DAMAGE
var projectile_damage: int = PROJECTILE_DAMAGE
var dodge_range: float = DODGE_RANGE
var total_kills: int = 0
var stamina_regen_bonus: int = 0
var mana_regen_bonus: int = 0
var last_attack_hits: int = 0
var last_attack_kills: int = 0
var last_attack_exhausted: bool = false
var ability_aura_ticks: int = 0
var ability_damage_bonus: int = 0
var ability_defense_bonus: int = 0
## Temporary movement buff (the storm cloud's electrified speed boost).
## Refreshed while standing in the storm; the remaining time keeps running
## after the player steps out.
var speed_buff_ticks: int = 0
var speed_buff_mult: float = 1.0
var electrified_frames: Array = []
var electrified_frame: int = 0
var electrified_counter: int = 0

var is_attacking: bool = false
var attack_animation_counter: int = 0
var attack_animation_frame: int = 0
var attack_animation_ticks: int = 0

var is_dead: bool = false
var death_started: bool = false
var death_complete: bool = false
var death_counter: int = 0
var death_frame: int = 1
const DEATH_SPEED := 6
const DEATH_MAX_FRAME := 6
const DEATH_SCALE := 0.75

var is_mage: bool = false
var active_hero_name: String = ""
var sprite_asset: String = "sword_animations"
var attack_draw_scale: float = 2.8
var idle_draw_scale: float = 1.0

var projectiles: Array = []
var areas: Array = []
var inventory: Array = []

var _walk_timer: int = 0
var _walk_index: int = 0
var _attack_timer: int = 0
var _attack_index: int = 0


func _init(p_game: Node = null) -> void:
	game = p_game
	reset_for_new_run()


func reset_for_new_run() -> void:
	x = 100.0
	y = 100.0
	speed = Config.PLAYER_SPEED
	direction = "up"
	health = max_health
	stamina = max_stamina
	mana = max_mana
	stamina_regen_bonus = 0
	mana_regen_bonus = 0
	speed_buff_ticks = 0
	speed_buff_mult = 1.0
	electrified_frame = 0
	electrified_counter = 0
	attack_cooldown = 0
	is_attacking = false
	attack_animation_counter = 0
	attack_animation_frame = 0
	is_dead = false
	death_started = false
	death_complete = false
	death_counter = 0
	death_frame = 1
	projectiles.clear()
	areas.clear()
	_walk_timer = 0
	_walk_index = 0


func update() -> void:
	if health <= 0 or death_started or is_dead:
		_update_death_animation()
		return

	if ability_aura_ticks > 0:
		ability_aura_ticks -= 1
		if ability_aura_ticks == 0:
			ability_damage_bonus = 0
			ability_defense_bonus = 0

	if speed_buff_ticks > 0:
		speed_buff_ticks -= 1
		if electrified_frames.size() > 0:
			electrified_counter += 1
			if electrified_counter >= 2:
				electrified_counter = 0
				electrified_frame = (electrified_frame + 1) % electrified_frames.size()
		if speed_buff_ticks == 0:
			speed_buff_mult = 1.0
			electrified_frame = 0
			electrified_counter = 0

	var move := Vector2.ZERO
	if Input.is_action_pressed("move_up"):
		move.y -= 1.0
	if Input.is_action_pressed("move_down"):
		move.y += 1.0
	if Input.is_action_pressed("move_left"):
		move.x -= 1.0
	if Input.is_action_pressed("move_right"):
		move.x += 1.0
	if move != Vector2.ZERO:
		move = move.normalized()
		_update_direction(move)

	var moved := false
	var step := speed * speed_buff_mult
	if move.x != 0.0 and game.can_move_to(Vector2(x + move.x * step, y), self):
		x += move.x * step
		moved = true
	if move.y != 0.0 and game.can_move_to(Vector2(x, y + move.y * step), self):
		y += move.y * step
		moved = true

	if moved:
		_walk_timer += 1
		if _walk_timer >= 8:
			_walk_timer = 0
			_walk_index = (_walk_index + 1) % 9
	else:
		_walk_timer = 0
		_walk_index = 0

	stamina_regen_timer += 1
	if stamina_regen_timer > 10:
		stamina = mini(max_stamina, stamina + 3 + stamina_regen_bonus)
		stamina_regen_timer = 0
	mana_regen_timer += 1
	if mana_regen_timer > 30:
		mana = mini(max_mana, mana + 10 + mana_regen_bonus)
		mana_regen_timer = 0

	if is_attacking:
		_attack_timer += 1
		if _attack_timer > 2:
			_attack_timer = 0
			_attack_index += 1
			if _attack_index >= 6:
				_attack_index = 0
				is_attacking = false
				_walk_index = 0
	if attack_cooldown > 0:
		attack_cooldown -= 1

	if Input.is_action_pressed("melee") and BattlefieldRules.can_basic_attack(health, attack_cooldown):
		_start_basic_attack()
	if Input.is_action_just_pressed("dodge") and stamina >= 20:
		_dodge()

	_update_projectiles()
	_update_areas()


func _update_direction(move: Vector2) -> void:
	if move.y < 0 and move.x < 0:
		direction = "upLeft"
	elif move.y < 0 and move.x > 0:
		direction = "upRight"
	elif move.y > 0 and move.x < 0:
		direction = "downLeft"
	elif move.y > 0 and move.x > 0:
		direction = "downRight"
	elif move.y < 0:
		direction = "up"
	elif move.y > 0:
		direction = "down"
	elif move.x < 0:
		direction = "left"
	else:
		direction = "right"


func facing_vector() -> Vector2:
	match direction:
		"up": return Vector2(0, -1)
		"upRight": return Vector2(0.7071, -0.7071)
		"right": return Vector2(1, 0)
		"downRight": return Vector2(0.7071, 0.7071)
		"down": return Vector2(0, 1)
		"downLeft": return Vector2(-0.7071, 0.7071)
		"left": return Vector2(-1, 0)
		"upLeft": return Vector2(-0.7071, -0.7071)
	return Vector2(0, 1)


func _start_basic_attack() -> void:
	last_attack_exhausted = stamina < 10
	stamina = maxi(0, stamina - (stamina if last_attack_exhausted else 6))
	attack_cooldown = BattlefieldRules.attack_cooldown_ticks(attack_cooldown_base, stamina)
	last_attack_hits = 0
	last_attack_kills = 0
	is_attacking = true
	_attack_timer = 0
	_attack_index = 0
	if is_mage:
		_fire_mage_fan()
	else:
		_perform_melee_attack()


## Wide cleave port: nearest target full damage, up to six targets, knockback.
func _perform_melee_attack() -> void:
	var facing := facing_vector()
	var pc := center()
	var reach := Config.TILE_SIZE * 1.95
	var targets: Array = []
	var distances: Dictionary = {}
	for enemy in game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		var d: Vector2 = enemy.center() - pc
		var distance := d.length()
		if distance > reach:
			continue
		var dot := 1.0 if distance <= 0.01 else d.dot(facing) / distance
		if distance > Config.TILE_SIZE * 0.95 and dot < 0.34:
			continue
		targets.append(enemy)
		distances[enemy] = distance
	targets.sort_custom(func(a, b): return distances[a] < distances[b])

	var stamina_for_damage := 0 if last_attack_exhausted else maxi(10, stamina)
	var base_damage := melee_damage + (ability_damage_bonus if ability_aura_ticks > 0 else 0)
	var hits := mini(6, targets.size())
	for i in range(hits):
		var enemy: Enemy = targets[i]
		var was_alive: bool = enemy.health > 0
		var dmg: int = enemy.take_damage(BattlefieldRules.cleave_damage(base_damage, i, stamina_for_damage))
		enemy.show_health_counter = 60
		enemy.threat_table.add_threat(self, dmg)
		enemy.morale.on_damage_taken(dmg)
		var offset: Vector2 = enemy.center() - pc
		var length := maxf(1.0, offset.length())
		enemy.apply_knockback(offset / length, 13.0 if i == 0 else 9.0)
		last_attack_hits += 1
		if was_alive and enemy.health <= 0:
			last_attack_kills += 1
			total_kills += 1


func _fire_mage_fan() -> void:
	var pc := center()
	var base := facing_vector()
	# Auto-target: snap the volley onto the closest enemy in range.
	var target := _nearest_enemy_within(Config.TILE_SIZE * 4.0)
	if target != null:
		var offset: Vector2 = target.center() - pc
		if offset.length() > 1.0:
			base = offset.normalized()
			_update_direction(offset)
	var base_angle := base.angle()
	# The fan still handles the actual hits; the pixelfx arcane missile volley
	# is the visual, so the tiny straight-line projectiles are invisible.
	for i in range(-2, 3):
		var angle := base_angle + deg_to_rad(12.0 * i)
		var p := GameProjectile.new(pc.x, pc.y, cos(angle), sin(angle), 6, 12, Color(0, 0, 0, 0))
		p.friendly = true
		p.damage = projectile_damage
		p.rotate_to_direction = false
		projectiles.append(p)
	_spawn_arcane_missiles(base)


## Nearest living enemy within `max_distance` pixels, used for auto-aiming.
func _nearest_enemy_within(max_distance: float) -> Enemy:
	var best: Enemy = null
	var shortest := max_distance
	var pc := center()
	for enemy: Enemy in game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		var d := pc.distance_to(enemy.center())
		if d <= shortest:
			shortest = d
			best = enemy
	return best


## One-shot pixelfx arcane missile volley, rotated to the aim direction.
## The effect's caster feet sit at (26, 88) in the 240x116 sheet.
func _spawn_arcane_missiles(aim: Vector2) -> void:
	var frames := Assets.effect_frames("arcane/arcane_missiles")
	if frames.is_empty():
		return
	var feet := center() + Vector2(0, Config.TILE_SIZE * 0.5)
	var area := AreaEffect.new(feet.x, feet.y, 8, maxi(1, frames.size() * 2),
		AreaEffect.Type.STUN_AND_DAMAGE, false, self)
	area.anim_frames = frames
	area.anim_anchor = Vector2(26, 88)
	area.anim_scale = 1.0
	area.anim_speed = 2
	area.anim_rotation = aim.angle()
	area.stun_window = 0
	areas.append(area)


func _cast_fireball() -> void:
	mana -= 15
	var f := facing_vector()
	var p := GameProjectile.new(center().x, center().y, f.x, f.y, 6, 8, Color.RED)
	p.damage = projectile_damage
	p.friendly = true
	p.anim_frames = Assets.effect_frames("fireball")
	projectiles.append(p)


func _cast_conquer() -> void:
	mana -= 25
	var area := AreaEffect.new(center().x, center().y, Config.TILE_SIZE * 3, 120,
		AreaEffect.Type.STUN_AND_DAMAGE, true, self)
	area.anim_frames = Assets.effect_frames("conquer")
	areas.append(area)


func _cast_heal() -> void:
	mana -= 20
	var area := AreaEffect.new(center().x, center().y, Config.TILE_SIZE * 3, 180,
		AreaEffect.Type.HEAL, false, self)
	area.anim_frames = Assets.effect_frames("heal")
	areas.append(area)


func _dodge() -> void:
	stamina -= 3
	var f := facing_vector()
	var next_pos := Vector2(x + f.x * dodge_range, y + f.y * dodge_range)
	if game.can_move_to(next_pos, self):
		x = next_pos.x
		y = next_pos.y


func _update_projectiles() -> void:
	for p in projectiles:
		p.update()
	projectiles = projectiles.filter(func(p): return not p.dead)


func _update_areas() -> void:
	for a in areas:
		a.update()
		if a.type == AreaEffect.Type.HEAL:
			if a.duration % 6 == 0:
				if a.contains(center()):
					health = mini(max_health, health + 1)
				for troop in game.troops:
					if troop != null and troop.health > 0 and a.contains(troop.center()):
						troop.health = mini(troop.max_health, troop.health + 1)
	areas = areas.filter(func(a): return not a.dead)


func apply_ability_aura(ticks: int, damage_bonus: int, defense_bonus: int) -> void:
	ability_aura_ticks = maxi(ability_aura_ticks, ticks)
	ability_damage_bonus = maxi(ability_damage_bonus, damage_bonus)
	ability_defense_bonus = maxi(ability_defense_bonus, defense_bonus)


func take_damage(amount: int) -> void:
	if health <= 0:
		return
	var reduced := maxi(1, amount - (ability_defense_bonus if ability_aura_ticks > 0 else 0))
	health = maxi(0, health - reduced)
	if health == 0:
		start_death_animation()


func start_death_animation() -> void:
	if death_started or death_complete or is_dead:
		return
	health = 0
	death_started = true
	death_counter = 0
	death_frame = 1
	is_attacking = false
	projectiles.clear()
	areas.clear()


func _update_death_animation() -> void:
	if health <= 0 and not death_started:
		start_death_animation()
	if not death_started or death_complete:
		return
	death_counter += 1
	if death_counter > DEATH_SPEED:
		death_counter = 0
		death_frame += 1
		if death_frame >= DEATH_MAX_FRAME:
			death_frame = DEATH_MAX_FRAME
			death_complete = true
			death_started = false
			is_dead = true


func reset_death_state() -> void:
	is_dead = false
	death_started = false
	death_complete = false
	death_counter = 0
	death_frame = 1
	is_attacking = false


func is_dying() -> bool:
	return health <= 0 or death_started or death_complete or is_dead


func current_frame() -> Texture2D:
	if is_dying():
		var death_frames := Assets.hero_hurt(sprite_asset)
		return death_frames[clampi(death_frame - 1, 0, death_frames.size() - 1)] if death_frames.size() > 0 else null
	if is_attacking:
		var attack_frames := Assets.hero_attack(sprite_asset, direction)
		if attack_frames.size() > 0:
			return attack_frames[clampi(_attack_index, 0, attack_frames.size() - 1)]
	var walk := Assets.hero_walk(sprite_asset, direction)
	if walk.is_empty():
		return null
	return walk[clampi(_walk_index, 0, walk.size() - 1)]


func draw(canvas: CanvasItem) -> void:
	var tex := current_frame()
	if tex == null:
		return
	var draw_size := Config.TILE_SIZE * idle_draw_scale
	if is_attacking:
		draw_size = Config.TILE_SIZE * attack_draw_scale
	elif is_dying():
		draw_size = Config.TILE_SIZE * DEATH_SCALE
	var pos := Vector2(x + (Config.TILE_SIZE - draw_size) * 0.5, y + (Config.TILE_SIZE - draw_size) * 0.5)
	canvas.draw_texture_rect(tex, Rect2(pos, Vector2(draw_size, draw_size)), false)
	_draw_storm_buff(canvas)


## Electrified aura that keeps playing for the whole storm-cloud buff,
## including after the player leaves the cloud's radius.
func _draw_storm_buff(canvas: CanvasItem) -> void:
	if speed_buff_ticks <= 0 or electrified_frames.is_empty():
		return
	var aura: Texture2D = electrified_frames[electrified_frame]
	if aura == null:
		return
	# pixelfx electrified: 108x92 with the actor's feet at (54, 76).
	var feet := center() + Vector2(0, Config.TILE_SIZE * 0.5)
	var aura_pos := feet - Vector2(54, 76)
	canvas.draw_texture_rect(aura, Rect2(aura_pos, Vector2(aura.get_width(), aura.get_height())), false)


## Called by the storm cloud each tick the player stands inside it.
func apply_storm_buff(ticks: int, mult: float) -> void:
	speed_buff_ticks = maxi(speed_buff_ticks, ticks)
	speed_buff_mult = mult
	if electrified_frames.is_empty():
		electrified_frames = Assets.effect_frames("electrified")


func draw_projectiles(canvas: CanvasItem) -> void:
	for p in projectiles:
		p.draw(canvas)
	for a in areas:
		a.draw(canvas)

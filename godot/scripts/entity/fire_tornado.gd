class_name FireTornado
extends AreaEffect
## The Warrior's fire tornado. A wandering flame funnel that drags nearby enemies
## toward it, burns and damages anything caught inside, and relocates every few
## seconds.

const MOVE_INTERVAL := 180        # 3 seconds at 60 ticks/s
const GLIDE_TICKS := 120          # 2 seconds to drift to the next spot
const MOVE_MIN_TILES := 1.5
const MOVE_MAX_TILES := 3.0
const PULL_INTERVAL := 8
const PULL_DISTANCE := 14.0
const PULL_RADIUS_TILES := 3.5
const DAMAGE_INTERVAL := 20
const DAMAGE_AMOUNT := 7
const BURN_TICKS := 300
const BURN_DAMAGE := 4

var game: Node = null
var move_timer: int = 0
var glide_from: Vector2 = Vector2.ZERO
var glide_to: Vector2 = Vector2.ZERO
var glide_ticks: int = 0
var glide_total: int = 0
var pull_timer: int = 0
var damage_timer: int = 0
var pull_radius: float = Config.TILE_SIZE * PULL_RADIUS_TILES


func _init(px: float, py: float, p_owner: Player) -> void:
	super._init(px, py, int(Config.TILE_SIZE * 1.5), 720, AreaEffect.Type.STUN_AND_DAMAGE, false, p_owner)
	anim_speed = 2
	anim_anchor = Vector2(60, 136)
	anim_scale = 1.0
	# Damage/pull are handled here; never let the generic area stun run.
	stun_window = 0
	game = p_owner.game if p_owner != null else null


func update() -> void:
	if owner == null:
		dead = true
		return
	duration -= 1
	elapsed += 1
	if anim_frames.size() > 0:
		frame_counter += 1
		if frame_counter >= anim_speed:
			frame_counter = 0
			current_frame = (current_frame + 1) % anim_frames.size()

	move_timer += 1
	if move_timer >= MOVE_INTERVAL:
		move_timer = 0
		_begin_glide()
	_update_glide()

	pull_timer += 1
	if pull_timer >= PULL_INTERVAL:
		pull_timer = 0
		_pull_enemies()

	damage_timer += 1
	if damage_timer >= DAMAGE_INTERVAL:
		damage_timer = 0
		_damage_enemies()

	if duration <= 0:
		dead = true


func _begin_glide() -> void:
	var target := _pick_move_target()
	if target.is_equal_approx(Vector2(x, y)):
		return
	glide_from = Vector2(x, y)
	glide_to = target
	glide_ticks = 0
	glide_total = GLIDE_TICKS


func _update_glide() -> void:
	if glide_total <= 0:
		return
	glide_ticks += 1
	var t := clampf(float(glide_ticks) / float(glide_total), 0.0, 1.0)
	# Smoothstep gives the funnel a soft start and stop as it drifts.
	var eased := t * t * (3.0 - 2.0 * t)
	x = lerpf(glide_from.x, glide_to.x, eased)
	y = lerpf(glide_from.y, glide_to.y, eased)
	if glide_ticks >= glide_total:
		glide_total = 0
		x = glide_to.x
		y = glide_to.y


func _pick_move_target() -> Vector2:
	if game == null:
		return Vector2(x, y)
	var half := Config.TILE_SIZE * 0.5
	for attempt in range(10):
		var angle := randf() * TAU
		var dist := randf_range(Config.TILE_SIZE * MOVE_MIN_TILES, Config.TILE_SIZE * MOVE_MAX_TILES)
		var nx := x + cos(angle) * dist
		var ny := y + sin(angle) * dist
		if game.can_move_to(Vector2(nx - half, ny - half), null):
			return Vector2(nx, ny)
	return Vector2(x, y)


func _pull_enemies() -> void:
	if game == null:
		return
	for enemy: Enemy in game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		var to_center: Vector2 = Vector2(x, y) - enemy.center()
		if to_center.length() <= pull_radius and to_center.length() > 1.0:
			enemy.apply_knockback(to_center.normalized(), PULL_DISTANCE)


func _damage_enemies() -> void:
	if game == null:
		return
	for enemy: Enemy in game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		if not contains(enemy.center()):
			continue
		var dealt := enemy.take_damage(DAMAGE_AMOUNT)
		enemy.show_health_counter = 60
		enemy.threat_table.add_threat(owner, dealt)
		enemy.morale.on_damage_taken(dealt)
		enemy.apply_burn(BURN_TICKS, BURN_DAMAGE, owner)

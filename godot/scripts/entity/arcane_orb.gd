class_name ArcaneOrb
extends GameProjectile
## Mage ability 1. A pixelfx arcane orb that hops between nearby enemies,
## damaging and cursing each one it touches. Cursed kills heal the caster.

const SEARCH_RANGE := Config.TILE_SIZE * 12.0
const ORB_SPEED := 9.0
const HIT_RADIUS := 18.0
const MAX_BOUNCES := 5
const DAMAGE := 26
const CURSE_TICKS := 480
const LIFETIME := 600

var game: Node = null
var source: Player = null
var target: Enemy = null
var hit_enemies: Array = []
var bounces_left: int = MAX_BOUNCES
var age: int = 0


func _init(px: float, py: float, p_game: Node, p_owner: Player) -> void:
	super._init(px, py, 0.0, 0.0, 0, 14, Color("9b7fd4"))
	game = p_game
	source = p_owner
	damage = DAMAGE
	anim_frames = Assets.effect_frames("arcane/arcane_orb")
	anim_speed = 4
	bounces_left = MAX_BOUNCES
	_pick_target()


func update() -> void:
	if dead:
		return
	age += 1
	if age > LIFETIME:
		dead = true
		return
	if anim_frames.size() > 0:
		frame_counter += 1
		if frame_counter >= anim_speed:
			frame_counter = 0
			current_frame = (current_frame + 1) % anim_frames.size()
	if target == null or not is_instance_valid(target) or not target.is_targetable_in_battle() or hit_enemies.has(target):
		_pick_target()
		if target == null:
			return
	var goal := target.center()
	var to_goal := goal - Vector2(x, y)
	var distance := to_goal.length()
	if distance <= maxf(ORB_SPEED, HIT_RADIUS):
		x = goal.x
		y = goal.y
		_apply_hit(target)
		return
	var step := to_goal / distance * ORB_SPEED
	x += step.x
	y += step.y


## The enemy collision pass calls this when the orb touches a target. The orb
## keeps flying while it has bounces left.
func on_hit(enemy: Enemy, _player: Player) -> bool:
	if dead or enemy == null or hit_enemies.has(enemy):
		return false
	_apply_hit(enemy)
	return dead


func _pick_target() -> void:
	target = null
	if game == null:
		dead = true
		return
	var best: Enemy = null
	var shortest := SEARCH_RANGE
	for enemy in game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		if hit_enemies.has(enemy):
			continue
		var d: float = Vector2(x, y).distance_to(enemy.center())
		if d <= shortest:
			shortest = d
			best = enemy
	target = best
	if target == null:
		dead = true


func _apply_hit(enemy: Enemy) -> void:
	if enemy == null or hit_enemies.has(enemy):
		return
	hit_enemies.append(enemy)
	# Curse first so this hit also benefits from the vulnerability multiplier.
	enemy.apply_curse(CURSE_TICKS, source)
	var dealt := enemy.take_damage(DAMAGE)
	enemy.show_health_counter = 60
	if source != null:
		enemy.threat_table.add_threat(source, dealt)
	enemy.morale.on_damage_taken(dealt)
	if enemy.health <= 0 and source != null:
		source.total_kills += 1
	bounces_left -= 1
	if bounces_left <= 0:
		dead = true
		return
	_pick_target()


func draw(canvas: CanvasItem) -> void:
	if anim_frames.is_empty() or anim_frames[current_frame] == null:
		canvas.draw_circle(Vector2(x, y), 7.0, Color("9b7fd4"))
		return
	var tex: Texture2D = anim_frames[current_frame]
	var scale := 0.7
	var draw_size := Vector2(tex.get_width(), tex.get_height()) * scale
	var draw_pos := Vector2(x, y) - draw_size * 0.5
	canvas.draw_texture_rect(tex, Rect2(draw_pos, draw_size), false)

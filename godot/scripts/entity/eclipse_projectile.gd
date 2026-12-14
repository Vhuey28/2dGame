class_name EclipseProjectile
extends GameProjectile
## Mage ability 2. A pixelfx black sun that flies forward and explodes on the
## first enemy or wall it touches, cursing everything caught in the blast.

const SPEED := 3
const LIFE := 50
const DAMAGE := 45
const CURSE_TICKS := 360
const EXPLOSION_RADIUS_TILES := 2.8
const EXPLOSION_ANIM_SPEED := 4

var game: Node = null
var source: Player = null
var exploded: bool = false


func _init(px: float, py: float, dir: Vector2, p_game: Node, p_owner: Player) -> void:
	super._init(px, py, dir.x, dir.y, SPEED, 16, Color("1a0f2e"))
	game = p_game
	source = p_owner
	damage = DAMAGE
	life = LIFE
	anim_frames = Assets.effect_frames("shadow/eclipse")
	anim_speed = 4
	rotate_to_direction = false


func update() -> void:
	super.update()
	if exploded:
		return
	if life <= 0:
		_explode()
		return
	if game != null and game.tile_manager.is_blocked_world(x, y):
		_explode()


func on_hit(_enemy: Enemy, _player: Player) -> bool:
	if exploded:
		return true
	_explode()
	return true


func _explode() -> void:
	if exploded:
		return
	exploded = true
	dead = true
	if game == null or source == null:
		return
	var impact := Vector2(x, y)
	var radius := Config.TILE_SIZE * EXPLOSION_RADIUS_TILES
	for enemy: Enemy in game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		if impact.distance_to(enemy.center()) > radius:
			continue
		# Curse first so the blast itself gets the vulnerability bonus.
		enemy.apply_curse(CURSE_TICKS, source)
		var dealt: int = enemy.take_damage(DAMAGE)
		enemy.show_health_counter = 60
		enemy.threat_table.add_threat(source, dealt)
		enemy.morale.on_damage_taken(dealt)
		if enemy.health <= 0:
			source.total_kills += 1
	var frames := Assets.effect_frames("shadow/dark_explosion")
	if frames.is_empty():
		return
	var area := AreaEffect.new(impact.x, impact.y, int(radius), frames.size() * EXPLOSION_ANIM_SPEED,
		AreaEffect.Type.STUN_AND_DAMAGE, false, source)
	area.anim_frames = frames
	area.anim_speed = EXPLOSION_ANIM_SPEED
	area.anim_anchor = Vector2(140, 206)
	area.anim_scale = 0.8
	area.stun_window = 0
	source.areas.append(area)


func draw(canvas: CanvasItem) -> void:
	if anim_frames.is_empty() or anim_frames[current_frame] == null:
		canvas.draw_circle(Vector2(x, y), 12.0, Color("1a0f2e"))
		return
	var tex: Texture2D = anim_frames[current_frame]
	var scale := 0.55
	var draw_size := Vector2(tex.get_width(), tex.get_height()) * scale
	var draw_pos := Vector2(x, y) - draw_size * 0.5
	canvas.draw_texture_rect(tex, Rect2(draw_pos, draw_size), false)

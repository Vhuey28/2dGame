class_name MeteorStrike
extends AreaEffect
## The Warrior's meteor. A burning rock slams into the target point, then a
## flame pillar erupts from the crater and keeps damaging/burning enemies.

const IMPACT_FRAME := 9          # pixelfx meteor hits at 0.62s; exported at 15fps
const METEOR_RADIUS_TILES := 2.5
const METEOR_DAMAGE := 60
const METEOR_BURN_TICKS := 300
const METEOR_BURN_DAMAGE := 4
const PILLAR_RADIUS_TILES := 1.5
const PILLAR_DAMAGE := 12
const PILLAR_INTERVAL := 45
const PILLAR_BURN_TICKS := 240
const PILLAR_BURN_DAMAGE := 4
## The pillar plays at the sheet's native 15fps so the flame column lingers
## for about 5 seconds (roughly 2 seconds longer than the old 2x playback).
const PILLAR_ANIM_SPEED := 4
const PILLAR_ANCHOR := Vector2(92, 232)
const PILLAR_SCALE := 0.8

var game: Node = null
var pillar_frames: Array = []
var pillar_speed: int = PILLAR_ANIM_SPEED
var impacted: bool = false
var pillar_elapsed: int = 0
var pillar_frame: int = 0
var pillar_counter: int = 0
var pillar_damage_timer: int = 0


func _init(px: float, py: float, p_owner: Player) -> void:
	super._init(px, py, int(Config.TILE_SIZE * METEOR_RADIUS_TILES), 200,
		AreaEffect.Type.STUN_AND_DAMAGE, false, p_owner)
	anim_speed = 2
	anim_anchor = Vector2(150, 208)
	anim_scale = 0.8
	stun_window = 0
	game = p_owner.game if p_owner != null else null


func configure(meteor_frames: Array, flame_frames: Array) -> void:
	anim_frames = meteor_frames
	pillar_frames = flame_frames
	duration = impact_tick() + pillar_frames.size() * pillar_speed


func impact_tick() -> int:
	return IMPACT_FRAME * anim_speed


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
			current_frame = mini(current_frame + 1, anim_frames.size() - 1)

	if not impacted and elapsed >= impact_tick():
		impacted = true
		_impact()

	if impacted:
		pillar_elapsed += 1
		if pillar_frames.size() > 0:
			pillar_counter += 1
			if pillar_counter >= pillar_speed:
				pillar_counter = 0
				pillar_frame = mini(pillar_frame + 1, pillar_frames.size() - 1)
		pillar_damage_timer += 1
		if pillar_damage_timer >= PILLAR_INTERVAL:
			pillar_damage_timer = 0
			_damage_pillar()

	if duration <= 0:
		dead = true


func _impact() -> void:
	if game == null:
		return
	var radius := Config.TILE_SIZE * METEOR_RADIUS_TILES
	for enemy: Enemy in game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		if Vector2(x, y).distance_to(enemy.center()) > radius:
			continue
		var dealt := enemy.take_damage(METEOR_DAMAGE)
		enemy.show_health_counter = 60
		enemy.threat_table.add_threat(owner, dealt)
		enemy.morale.on_damage_taken(dealt)
		if enemy.health > 0:
			enemy.apply_burn(METEOR_BURN_TICKS, METEOR_BURN_DAMAGE, owner)


func _damage_pillar() -> void:
	if game == null:
		return
	var radius := Config.TILE_SIZE * PILLAR_RADIUS_TILES
	for enemy: Enemy in game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		if Vector2(x, y).distance_to(enemy.center()) > radius:
			continue
		var dealt := enemy.take_damage(PILLAR_DAMAGE)
		enemy.show_health_counter = 60
		enemy.threat_table.add_threat(owner, dealt)
		enemy.morale.on_damage_taken(dealt)
		if enemy.health > 0:
			enemy.apply_burn(PILLAR_BURN_TICKS, PILLAR_BURN_DAMAGE, owner)


func draw(canvas: CanvasItem) -> void:
	super.draw(canvas)
	if not impacted or pillar_frames.is_empty():
		return
	var tex: Texture2D = pillar_frames[pillar_frame]
	if tex == null:
		return
	var draw_pos := Vector2(x, y) - PILLAR_ANCHOR * PILLAR_SCALE
	var draw_size := Vector2(tex.get_width(), tex.get_height()) * PILLAR_SCALE
	canvas.draw_texture_rect(tex, Rect2(draw_pos, draw_size), false)

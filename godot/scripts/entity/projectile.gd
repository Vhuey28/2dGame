class_name GameProjectile
extends RefCounted
## Port of entity/Projectile.java — straight-line projectile used by the
## player's fireball and enemy archers.

var x: float
var y: float
var dx: float
var dy: float
var speed: int = 6
var life: int = 60
var size: int = 8
var color: Color = Color.RED
var friendly: bool = true
var damage: int = 0
var anim_frames: Array = []
var frame_counter: int = 0
var current_frame: int = 0
var anim_speed: int = 4
var rotate_to_direction: bool = true
var dead: bool = false


func _init(px: float = 0.0, py: float = 0.0, dir_x: float = 1.0, dir_y: float = 0.0,
		p_speed: int = 6, p_size: int = 8, p_color: Color = Color.RED) -> void:
	x = px
	y = py
	dx = dir_x
	dy = dir_y
	speed = p_speed
	size = p_size
	color = p_color


func update() -> void:
	x += dx * (speed + 10)
	y += dy * (speed + 10)
	life -= 1
	if anim_frames.size() > 0:
		frame_counter += 1
		if frame_counter >= anim_speed:
			frame_counter = 0
			current_frame = (current_frame + 1) % anim_frames.size()
	if life <= 0:
		dead = true


func hits_rect(rect: Rect2) -> bool:
	return rect.has_point(Vector2(x, y))


## Called when this projectile touches an enemy. Returns true when the hit
## consumes the projectile. Subclasses override this to bounce or explode.
func on_hit(enemy: Enemy, source: Player) -> bool:
	if enemy == null or damage <= 0:
		return true
	var was_alive := enemy.health > 0
	var dealt := enemy.take_damage(damage)
	enemy.show_health_counter = 60
	enemy.threat_table.add_threat(source, dealt)
	enemy.morale.on_damage_taken(dealt)
	if was_alive and enemy.health <= 0 and source != null:
		source.total_kills += 1
	return true


func draw(canvas: CanvasItem) -> void:
	if anim_frames.size() > 0 and anim_frames[current_frame] != null:
		var tex: Texture2D = anim_frames[current_frame]
		var draw_size := size * 2
		var angle := atan2(dy, dx)
		if rotate_to_direction:
			canvas.draw_set_transform(Vector2(x, y), angle, Vector2.ONE)
			canvas.draw_texture_rect(tex, Rect2(-draw_size * 0.5, -draw_size * 0.5, draw_size, draw_size), false)
			canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			canvas.draw_texture_rect(tex, Rect2(x - draw_size * 0.5, y - draw_size * 0.5, draw_size, draw_size), false)
	else:
		var pts := PackedVector2Array([
			Vector2(x, y + size),
			Vector2(x + size, y + size),
			Vector2(x + size * 0.5, y),
		])
		canvas.draw_colored_polygon(pts, color)

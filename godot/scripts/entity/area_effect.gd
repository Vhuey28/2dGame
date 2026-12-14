class_name AreaEffect
extends RefCounted
## Port of entity/AreaEffect.java — stun/damage or heal circle.

enum Type { STUN_AND_DAMAGE, HEAL }

var x: float
var y: float
var radius: int
var duration: int
var type: Type = Type.STUN_AND_DAMAGE
var follows_player: bool = false
var owner: Player = null
var anim_frames: Array = []
var frame_counter: int = 0
var current_frame: int = 0
var anim_speed: int = 5
## Optional pixel anchor inside the frame (e.g. the caster's feet) and uniform scale.
## When unset the frame is stretched to the effect diameter.
var anim_anchor: Vector2 = Vector2(-1, -1)
var anim_scale: float = 0.0
## Optional rotation (radians) around the anchor, for directional effects like
## the mage's arcane missile volley.
var anim_rotation: float = 0.0
## Ticks the area stuns for; -1 means "as long as the area lives".
var stun_window: int = -1
## How many ticks each enemy caught in the area is stunned for.
var stun_ticks: int = 30
var elapsed: int = 0
var blink_counter: int = 0
var dead: bool = false


func _init(px: float = 0.0, py: float = 0.0, p_radius: int = 120, p_duration: int = 120,
		p_type: Type = Type.STUN_AND_DAMAGE, p_follows: bool = false, p_owner: Player = null) -> void:
	x = px
	y = py
	radius = p_radius
	duration = p_duration
	type = p_type
	follows_player = p_follows
	owner = p_owner


func update() -> void:
	if follows_player and owner != null:
		x = owner.center().x
		y = owner.center().y
	duration -= 1
	elapsed += 1
	blink_counter += 1
	if anim_frames.size() > 0:
		frame_counter += 1
		if frame_counter >= anim_speed:
			frame_counter = 0
			current_frame = (current_frame + 1) % anim_frames.size()
	if duration <= 0:
		dead = true


func contains(point: Vector2) -> bool:
	return point.distance_to(Vector2(x, y)) < radius


func is_stunning() -> bool:
	return stun_window < 0 or elapsed < stun_window


func draw(canvas: CanvasItem) -> void:
	if anim_frames.size() > 0 and anim_frames[current_frame] != null:
		var tex: Texture2D = anim_frames[current_frame]
		if anim_scale > 0.0 and anim_anchor.x >= 0.0:
			var draw_size := Vector2(tex.get_width(), tex.get_height()) * anim_scale
			if anim_rotation != 0.0:
				canvas.draw_set_transform(Vector2(x, y), anim_rotation, Vector2(anim_scale, anim_scale))
				canvas.draw_texture_rect(tex, Rect2(-anim_anchor, Vector2(tex.get_width(), tex.get_height())), false)
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				var draw_pos := Vector2(x, y) - anim_anchor * anim_scale
				canvas.draw_texture_rect(tex, Rect2(draw_pos, draw_size), false)
		else:
			canvas.draw_texture_rect(tex, Rect2(x - radius, y - radius, radius * 2, radius * 2), false)
		return
	var col: Color
	if type == Type.STUN_AND_DAMAGE:
		col = Color(0.86, 0.0, 0.0, 0.55 if (blink_counter / 8) % 2 == 0 else 0.24) if follows_player \
			else Color(0.0, 0.78, 0.0, 0.39)
	else:
		col = Color(0.78, 0.78, 0.0, 0.39)
	canvas.draw_circle(Vector2(x, y), radius, col)

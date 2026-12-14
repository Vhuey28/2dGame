class_name Formation
extends RefCounted
## Formation slot maths, ported from entity/Formation.java.

enum Type { LINE, WEDGE, CIRCLE, SCATTERED }

var type: Type = Type.WEDGE
var spacing: float = 60.0


func _init(p_type: Type = Type.WEDGE, p_spacing: float = 60.0) -> void:
	type = p_type
	spacing = p_spacing


func slot_position(member_index: int, leader_x: float, leader_y: float, facing: float) -> Vector2:
	var local := Vector2.ZERO
	match type:
		Type.LINE:
			var row := int(member_index / 2) + 1
			var side := -1.0 if member_index % 2 == 0 else 1.0
			local = Vector2(-row * spacing, side * row * spacing * 0.5)
		Type.CIRCLE:
			var total := maxi(6, member_index + 1)
			var angle := (TAU / total) * member_index
			local = Vector2(cos(angle), sin(angle)) * spacing
		Type.SCATTERED:
			var pseudo := fmod(member_index * 137.5, 360.0)
			var rad := deg_to_rad(pseudo)
			var dist := spacing * (0.6 + 0.4 * ((member_index * 53) % 10) / 10.0)
			local = Vector2(cos(rad), sin(rad)) * dist
		_:
			var row := int(member_index / 2) + 1
			var side := -1.0 if member_index % 2 == 0 else 1.0
			local = Vector2(-row * spacing * 0.8, side * row * spacing * 0.6)
	var rotated := Vector2(
		local.x * cos(facing) - local.y * sin(facing),
		local.x * sin(facing) + local.y * cos(facing))
	return Vector2(leader_x + rotated.x, leader_y + rotated.y)

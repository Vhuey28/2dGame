class_name GameEntity
extends RefCounted
## Shared combat-entity state (entity/Entity.java).

var x: float = 0.0
var y: float = 0.0
var speed: float = 2.0
var direction: String = "down"
var sprite_counter: int = 0
var sprite_num: int = 1
var velocity: Vector2 = Vector2.ZERO
var source_person_id: int = -1
var source_regiment_id: int = -1
var source_army_id: int = -1


func center() -> Vector2:
	return Vector2(x + Config.TILE_SIZE * 0.5, y + Config.TILE_SIZE * 0.5)


func rect() -> Rect2:
	return Rect2(x, y, Config.TILE_SIZE, Config.TILE_SIZE)

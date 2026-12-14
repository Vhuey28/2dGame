class_name CoinItem
extends RefCounted
## Coin dropped by dying enemies, matching GamePanel.spawnCoins behaviour.

var x: float
var y: float
var vx: float = 0.0
var vy: float = 0.0
var value: int = 1
var life: int = 60 * 30
var bob: float = 0.0
var collected: bool = false


func _init(px: float = 0.0, py: float = 0.0) -> void:
	x = px
	y = py
	var angle := randf() * TAU
	var speed := randf_range(0.4, 1.6)
	vx = cos(angle) * speed
	vy = sin(angle) * speed
	bob = randf() * TAU


func update(player: Player) -> void:
	bob += 0.12
	# Coins drift toward the player once they're close enough to notice.
	var dx := player.center().x - x
	var dy := player.center().y - y
	var dist := sqrt(dx * dx + dy * dy)
	if dist < Config.TILE_SIZE * 2.2 and dist > 0.01:
		x += dx / dist * 2.4
		y += dy / dist * 2.4
	else:
		x += vx
		y += vy
		vx *= 0.92
		vy *= 0.92
	life -= 1


func collides_with(player: Player) -> bool:
	var dx := player.center().x - x
	var dy := player.center().y - y
	return dx * dx + dy * dy < 26.0 * 26.0

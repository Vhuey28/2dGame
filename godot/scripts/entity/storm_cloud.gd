class_name StormCloud
extends AreaEffect
## The Adventurer's storm cloud. A stationary storm that damages enemies inside it,
## heals and hastes the caster while they stand in the radius, and pauses its own
## countdown for as long as they stay. The haste (and its electrified aura) keeps
## running for its full duration after the player leaves the cloud.

const DAMAGE_INTERVAL := 30
const DAMAGE_AMOUNT := 12
const HEAL_INTERVAL := 30
const HEAL_AMOUNT := 6
const SPEED_MULT := 1.5
## 5 seconds at 60 ticks/s. Refreshed while inside, then keeps ticking outside.
const SPEED_TICKS := 300

var max_duration: int = 600
var damage_timer: int = 0
var heal_timer: int = 0
var player_inside: bool = false


func _init(px: float, py: float, p_radius: int, p_duration: int, p_owner: Player) -> void:
	super._init(px, py, p_radius, p_duration, AreaEffect.Type.STUN_AND_DAMAGE, false, p_owner)
	max_duration = p_duration
	anim_speed = 2
	# The cloud damages on its own timer; never let the generic area stun run.
	stun_window = 0


func update() -> void:
	if owner == null:
		dead = true
		return

	player_inside = contains(owner.center())
	if player_inside:
		# Standing in the storm keeps it alive and refreshes the player's buff.
		duration = max_duration
		owner.apply_storm_buff(SPEED_TICKS, SPEED_MULT)
		heal_timer += 1
		if heal_timer >= HEAL_INTERVAL:
			heal_timer = 0
			owner.health = mini(owner.max_health, owner.health + HEAL_AMOUNT)
	else:
		duration -= 1

	if anim_frames.size() > 0:
		frame_counter += 1
		if frame_counter >= anim_speed:
			frame_counter = 0
			current_frame = (current_frame + 1) % anim_frames.size()

	damage_timer += 1
	if damage_timer >= DAMAGE_INTERVAL:
		damage_timer = 0
		_damage_enemies()

	if duration <= 0:
		dead = true


func _damage_enemies() -> void:
	if owner == null or owner.game == null:
		return
	for enemy: Enemy in owner.game.enemies:
		if enemy == null or not enemy.is_targetable_in_battle():
			continue
		if not contains(enemy.center()):
			continue
		var dealt := enemy.take_damage(DAMAGE_AMOUNT)
		enemy.show_health_counter = 60
		enemy.threat_table.add_threat(owner, dealt)
		enemy.morale.on_damage_taken(dealt)

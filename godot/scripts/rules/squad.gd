class_name Squad
extends RefCounted
## Lightweight squad bookkeeping, ported from entity/Squad.java. The local
## battle mostly uses it for formation slots and the commander reference.

enum Order { HOLD, ADVANCE, RETREAT, FOCUS_FIRE, DEFEND_HEALERS, CALL_REINFORCEMENTS }

var members: Array = []
var commander: Object = null
var formation := Formation.new(Formation.Type.WEDGE, 60.0)
var current_order: Order = Order.ADVANCE
var focus_fire_target: Object = null
var reinforcement_cooldown: int = 0
var retreat_health_ratio: float = 0.3
var reinforce_health_ratio: float = 0.25
var focus_fire_ratio: float = 0.35


func add_member(unit: Object) -> void:
	if not members.has(unit):
		members.append(unit)


func remove_member(unit: Object) -> void:
	members.erase(unit)


func set_commander(unit: Object) -> void:
	commander = unit
	add_member(unit)


func update_commander_ai() -> void:
	if reinforcement_cooldown > 0:
		reinforcement_cooldown -= 1
	members = members.filter(func(m): return is_instance_valid(m))
	if members.is_empty():
		return
	var avg := average_health_ratio()
	if avg <= retreat_health_ratio:
		current_order = Order.RETREAT
		return
	if commander != null and is_instance_valid(commander) and health_ratio(commander) <= reinforce_health_ratio and reinforcement_cooldown == 0:
		current_order = Order.CALL_REINFORCEMENTS
		reinforcement_cooldown = 600
		return
	if focus_fire_target != null and is_instance_valid(focus_fire_target) and health_ratio(focus_fire_target) <= focus_fire_ratio:
		current_order = Order.FOCUS_FIRE
		return
	current_order = Order.ADVANCE


func average_health_ratio() -> float:
	var total := 0.0
	var count := 0
	for m in members:
		if is_instance_valid(m):
			total += health_ratio(m)
			count += 1
	return total / maxf(1.0, count)


func health_ratio(unit: Object) -> float:
	if unit == null:
		return 1.0
	var max_hp: float = float(unit.max_health)
	if max_hp <= 0.0:
		return 1.0
	return clampf(float(unit.health) / max_hp, 0.0, 1.0)

class_name BattlefieldRules
extends RefCounted
## Pure combat/morale rules, ported 1:1 from entity/BattlefieldRules.java so
## local skirmishes and the campaign projection agree.


static func can_basic_attack(health: int, attack_cooldown: int) -> bool:
	return health > 0 and attack_cooldown <= 0


static func attack_cooldown_ticks(base_cooldown: int, stamina: int) -> int:
	var base := maxi(4, base_cooldown)
	if stamina < 10:
		return maxi(6, int(round(base * 1.45)))
	if stamina < 30:
		return base
	return maxi(6, int(round(base * 0.88)))


static func cleave_damage(base_damage: int, target_index: int, stamina: int) -> int:
	var damage := float(maxi(1, base_damage))
	if target_index > 0:
		damage *= maxf(0.55, 0.85 - target_index * 0.05)
	if stamina < 10:
		damage *= 0.72
	return maxi(1, int(round(damage)))


static func should_enemy_break(initial_enemies: int, standing_enemies: int, starting_morale: float,
		commander_down: bool, player_kills: int, opposing_standing: int) -> bool:
	if initial_enemies <= 0 or standing_enemies <= 0:
		return false
	var loss_fraction := 1.0 - standing_enemies / float(initial_enemies)
	var pressure: float = loss_fraction * 72.0 \
		+ maxf(0.0, 62.0 - starting_morale) * 0.32 \
		+ (30.0 if commander_down else 0.0) \
		+ minf(20.0, maxf(0, player_kills) * 2.0)
	if commander_down and loss_fraction >= 0.18:
		return true
	if loss_fraction >= 0.35 and pressure >= 55.0:
		return true
	return standing_enemies <= maxi(1, initial_enemies / 4) \
		and opposing_standing >= maxi(2, standing_enemies * 2)


static func surrender_accepted(initial_enemies: int, remaining_enemies: int, starting_morale: float,
		commander_down: bool, player_kills: int, opposing_standing: int) -> bool:
	if initial_enemies <= 0 or remaining_enemies <= 0:
		return false
	var remaining_fraction := remaining_enemies / float(initial_enemies)
	var hopelessness: float = (1.0 - remaining_fraction) * 55.0 \
		+ maxf(0.0, 65.0 - starting_morale) * 0.35 \
		+ (25.0 if commander_down else 0.0) \
		+ minf(15.0, maxf(0, player_kills) * 1.5) \
		+ maxf(0, opposing_standing - remaining_enemies) * 2.0
	return remaining_fraction <= 0.55 and hopelessness >= 48.0


static func remaining_force_result(first_power: float, second_power: float) -> int:
	var strongest := maxf(first_power, second_power)
	if strongest <= 0.0:
		return 0
	if absf(first_power - second_power) / strongest < 0.08:
		return 0
	return 1 if first_power > second_power else -1

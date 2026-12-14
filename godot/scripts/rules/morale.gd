class_name Morale
extends RefCounted
## Per-unit morale, ported from entity/Morale.java.

enum State { STEADY, WAVERING, ROUTED }

var current: float = 100.0
var max_value: float = 100.0
var regen_per_tick: float = 0.05
var damage_penalty_ratio: float = 0.4
var ally_death_penalty: float = 25.0
var wav_threshold: float = 40.0
var rout_threshold: float = 15.0
var routed_recovery_cooldown: int = 0

const ROUTED_RECOVERY_DELAY := 180


func on_damage_taken(amount: float) -> void:
	current -= amount * damage_penalty_ratio
	_clamp()
	if state() == State.ROUTED:
		routed_recovery_cooldown = ROUTED_RECOVERY_DELAY


func on_ally_died() -> void:
	current -= ally_death_penalty
	_clamp()
	routed_recovery_cooldown = ROUTED_RECOVERY_DELAY


func on_ally_died_nearby(distance: float, max_relevant_distance: float) -> void:
	if distance >= max_relevant_distance:
		return
	var factor := 1.0 - distance / max_relevant_distance
	current -= ally_death_penalty * factor
	_clamp()
	routed_recovery_cooldown = ROUTED_RECOVERY_DELAY


func boost(amount: float) -> void:
	current += amount
	_clamp()


func tick() -> void:
	if routed_recovery_cooldown > 0:
		routed_recovery_cooldown -= 1
		return
	current += regen_per_tick
	_clamp()


func state() -> State:
	if current <= rout_threshold:
		return State.ROUTED
	if current <= wav_threshold:
		return State.WAVERING
	return State.STEADY


func ratio() -> float:
	return current / max_value


func _clamp() -> void:
	current = clampf(current, 0.0, max_value)

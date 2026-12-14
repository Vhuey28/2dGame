class_name ThreatTable
extends RefCounted
## Per-unit aggro table, ported from entity/ThreatTable.java. Keys are object
## references (player/enemies/troops); Godot dictionaries accept Objects.

var threat: Dictionary = {}
var decay_rate: float = 0.15
var decay_multiplier: float = 0.999
const HEALER_MULTIPLIER := 1.5


func add_threat(source: Object, amount: float) -> void:
	if source == null:
		return
	threat[source] = float(threat.get(source, 0.0)) + amount


func add_healer_threat(source: Object, amount: float) -> void:
	add_threat(source, amount * HEALER_MULTIPLIER)


func add_proximity_threat(source: Object, distance: float, max_distance: float) -> void:
	if source == null or distance >= max_distance:
		return
	var proximity := 1.0 - distance / max_distance
	add_threat(source, proximity * 0.5)


func highest_target() -> Object:
	var best: Object = null
	var best_value := -1.0
	for key in threat.keys():
		if not is_instance_valid(key):
			threat.erase(key)
			continue
		if float(threat[key]) > best_value:
			best_value = float(threat[key])
			best = key
	return best


func get_threat(source: Object) -> float:
	return float(threat.get(source, 0.0))


func decay() -> void:
	for key in threat.keys():
		var value: float = maxf(0.0, float(threat[key]) * decay_multiplier - decay_rate)
		if value <= 0.01:
			threat.erase(key)
		else:
			threat[key] = value


func clear_target(source: Object) -> void:
	threat.erase(source)


func clear_all() -> void:
	threat.clear()

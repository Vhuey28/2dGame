class_name CampaignRng
extends RefCounted
## Named deterministic random streams.
##
## Adding a roll in one system must not reshuffle every other system, so each
## domain asks for its own stream.

var master_seed: int = 0
var _streams: Dictionary = {}


func _init(p_seed: int = 0) -> void:
	master_seed = p_seed


func stream(name: StringName) -> RandomNumberGenerator:
	var key := String(name)
	if not _streams.has(key):
		var generator := RandomNumberGenerator.new()
		generator.seed = _seed_for(key)
		_streams[key] = generator
	return _streams[key]


func _seed_for(name: String) -> int:
	return int(master_seed) ^ int(hash(name)) ^ 0x5f3759df


func reseed(p_seed: int) -> void:
	master_seed = p_seed
	_streams.clear()


func randi_range(name: StringName, low: int, high: int) -> int:
	return stream(name).randi_range(low, high)


func randf(name: StringName) -> float:
	return stream(name).randf()


func randf_range(name: StringName, low: float, high: float) -> float:
	return stream(name).randf_range(low, high)


func pick(name: StringName, items: Array) -> Variant:
	if items.is_empty():
		return null
	var generator := stream(name)
	return items[generator.randi_range(0, items.size() - 1)]


func save_state() -> Dictionary:
	var state: Dictionary = {"master_seed": master_seed, "streams": {}}
	var streams: Dictionary = state["streams"]
	var keys: Array = _streams.keys()
	keys.sort()
	for key in keys:
		var generator: RandomNumberGenerator = _streams[key]
		streams[key] = generator.state
	return state


func load_state(data: Dictionary) -> void:
	master_seed = int(data.get("master_seed", master_seed))
	_streams.clear()
	var raw_streams: Variant = data.get("streams", {})
	if not (raw_streams is Dictionary):
		return
	var streams: Dictionary = raw_streams
	for key in streams:
		var generator := RandomNumberGenerator.new()
		# Set seed first (derived from master_seed), then restore state
		generator.seed = _seed_for(String(key))
		generator.state = int(streams[key])
		_streams[String(key)] = generator

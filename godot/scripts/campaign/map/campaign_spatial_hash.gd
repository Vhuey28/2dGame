class_name CampaignSpatialHash
extends RefCounted
## Uniform-grid broadphase for nearby-party and encounter queries.
##
## Rebuilt from the party registry after each movement tick. The grid stores only
## StringName IDs, so it never extends the lifetime of a party.

var cell_size: float = 120.0
var cells: Dictionary = {}
var _last_count: int = 0


func _init(p_cell_size: float = 120.0) -> void:
	cell_size = maxf(1.0, p_cell_size)


func rebuild(parties: Array) -> void:
	cells.clear()
	_last_count = parties.size()
	for raw_party in parties:
		var party: CampaignMobileParty = raw_party
		if party == null or not party.is_active:
			continue
		_insert(party.id, party.position)


func insert(party_id: StringName, world_position: Vector2) -> void:
	_insert(party_id, world_position)


func _insert(party_id: StringName, world_position: Vector2) -> void:
	var key := _key(world_position)
	var bucket: Variant = cells.get(key)
	if bucket == null:
		cells[key] = [party_id]
	elif bucket is Array:
		(bucket as Array).append(party_id)


func query(world_position: Vector2, radius: float) -> Array:
	var result: Array = []
	var min_cell := _key(world_position - Vector2(radius, radius))
	var max_cell := _key(world_position + Vector2(radius, radius))
	for y in range(min_cell.y, max_cell.y + 1):
		for x in range(min_cell.x, max_cell.x + 1):
			var bucket: Variant = cells.get(Vector2i(x, y))
			if bucket is Array:
				for raw_id in bucket:
					result.append(raw_id)
	return result


func count() -> int:
	var total := 0
	for raw_bucket in cells.values():
		if raw_bucket is Array:
			total += (raw_bucket as Array).size()
	return total


func occupied_cell_count() -> int:
	return cells.size()


func last_party_count() -> int:
	return _last_count


func clear() -> void:
	cells.clear()
	_last_count = 0


func _key(world_position: Vector2) -> Vector2i:
	return Vector2i(
		int(floor(world_position.x / cell_size)),
		int(floor(world_position.y / cell_size))
	)

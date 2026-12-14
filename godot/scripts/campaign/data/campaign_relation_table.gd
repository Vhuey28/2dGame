class_name CampaignRelationTable
extends RefCounted
## Sparse symmetric relation matrix for hero-to-hero relations.
## Range: -100 (hate) to +100 (love). Default 0.
##
## Stored as flat dictionary keyed by "min_id:max_id" for O(1) lookup.
## Clan relations are derived from clan leaders, not stored separately.

var _relations: Dictionary = {}
var _dirty_pairs: Array = []  # Pairs changed this tick for event emission


func _init() -> void:
	pass


func get_relation(a: StringName, b: StringName) -> int:
	if a == b:
		return 100
	var key: String = _key(a, b)
	return int(_relations.get(key, 0))


func _key(a: StringName, b: StringName) -> String:
	var sa: String = String(a)
	var sb: String = String(b)
	if sa < sb:
		return "%s:%s" % [sa, sb]
	else:
		return "%s:%s" % [sb, sa]


func set_relation(a: StringName, b: StringName, value: int) -> void:
	if a == b:
		return
	var clamped: int = clampi(value, -100, 100)
	var key: String = _key(a, b)
	_relations[key] = clamped
	_dirty_pairs.append([String(a), String(b), clamped])


func change(a: StringName, b: StringName, delta: int, reason: String = "") -> int:
	if a == b:
		return 100
	var current: int = get_relation(a, b)
	var new_val: int = clampi(current + delta, -100, 100)
	if new_val != current:
		set_relation(a, b, new_val)
		# Note: event emission handled by caller via CampaignEvents
	return new_val


func get_all_for(hero_id: StringName) -> Dictionary:
	var result: Dictionary = {}
	var hid: String = String(hero_id)
	for key in _relations:
		var parts: Array = key.split(":")
		if parts.size() != 2:
			continue
		var other_id: String = ""
		if parts[0] == hid:
			other_id = parts[1]
		elif parts[1] == hid:
			other_id = parts[0]
		if other_id != "":
			result[StringName(other_id)] = int(_relations[key])
	return result


func get_friends(hero_id: StringName, threshold: int = 20) -> Array:
	var result: Array = []
	var all_rels: Dictionary = get_all_for(hero_id)
	for other_id in all_rels:
		if int(all_rels[String(other_id)]) >= threshold:
			result.append(other_id)
	return result


func get_rivals(hero_id: StringName, threshold: int = -20) -> Array:
	var result: Array = []
	var all_rels: Dictionary = get_all_for(hero_id)
	for other_id in all_rels:
		if int(all_rels[String(other_id)]) <= threshold:
			result.append(other_id)
	return result


func get_clan_relation(clan_a: CampaignClan, clan_b: CampaignClan) -> int:
	# Derived from leaders
	if clan_a == null or clan_b == null or clan_a.leader_hero_id == &"" or clan_b.leader_hero_id == &"":
		return 0
	return get_relation(clan_a.leader_hero_id, clan_b.leader_hero_id)


func flush_dirty(campaign_events: CampaignEvents) -> void:
	for pair in _dirty_pairs:
		var a: StringName = StringName(pair[0])
		var b: StringName = StringName(pair[1])
		var val: int = pair[2]
		campaign_events.relation_changed.emit(a, b, val, "")
	_dirty_pairs.clear()


func to_dict() -> Dictionary:
	return {
		"relations": _relations.duplicate(true),
	}


static func from_dict(data: Dictionary) -> CampaignRelationTable:
	var table := CampaignRelationTable.new()
	var raw: Variant = data.get("relations", {})
	if raw is Dictionary:
		for key in raw:
			table._relations[key] = int(raw[key])
	return table


func size() -> int:
	return _relations.size()
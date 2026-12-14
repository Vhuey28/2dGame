class_name CampaignItemRoster
extends RefCounted
## A party's carried goods, provision, and trade goods.

var entries: Array = []


func add(item_type: StringName, count: int, weight: float = 1.0, value: float = 1.0, food: float = 0.0) -> void:
	if count <= 0:
		return
	var key := String(item_type)
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		if String(entry.get("item_type", "")) == key:
			entry["count"] = int(entry.get("count", 0)) + count
			return
	entries.append({
		"item_type": key,
		"count": count,
		"weight": weight,
		"value": value,
		"food": food,
	})


func count_of(item_type: StringName) -> int:
	var key := String(item_type)
	var total := 0
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		if String(entry.get("item_type", "")) == key:
			total += int(entry.get("count", 0))
	return total


func total_count() -> int:
	var total := 0
	for raw_entry in entries:
		total += int((raw_entry as Dictionary).get("count", 0))
	return total


func total_weight() -> float:
	var total := 0.0
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		total += float(entry.get("count", 0)) * float(entry.get("weight", 1.0))
	return total


func total_value() -> float:
	var total := 0.0
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		total += float(entry.get("count", 0)) * float(entry.get("value", 1.0))
	return total


func total_food() -> float:
	var total := 0.0
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		total += float(entry.get("count", 0)) * float(entry.get("food", 0.0))
	return total


func food_kind_count() -> int:
	var kinds := 0
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		if int(entry.get("count", 0)) > 0 and float(entry.get("food", 0.0)) > 0.0:
			kinds += 1
	return kinds


func consume_food(food_units: float) -> float:
	if food_units <= 0.0:
		return 0.0
	var remaining := food_units
	var consumed := 0.0
	for index in range(entries.size() - 1, -1, -1):
		var entry: Dictionary = entries[index]
		var per_unit := float(entry.get("food", 0.0))
		if per_unit <= 0.0:
			continue
		var available := int(entry.get("count", 0))
		if available <= 0:
			continue
		var take := mini(available, int(ceil(remaining / per_unit)))
		if take <= 0:
			continue
		entry["count"] = available - take
		var gained := float(take) * per_unit
		consumed += gained
		remaining -= gained
		if int(entry["count"]) <= 0:
			entries.remove_at(index)
		if remaining <= 0.0001:
			break
	return consumed


func remove(item_type: StringName, count: int) -> int:
	if count <= 0:
		return 0
	var key := String(item_type)
	var remaining := count
	for index in range(entries.size() - 1, -1, -1):
		var entry: Dictionary = entries[index]
		if String(entry.get("item_type", "")) != key:
			continue
		var available := int(entry.get("count", 0))
		var removed := mini(available, remaining)
		entry["count"] = available - removed
		remaining -= removed
		if int(entry["count"]) <= 0:
			entries.remove_at(index)
		if remaining <= 0:
			break
	return count - remaining


func to_dict() -> Dictionary:
	return {"entries": entries.duplicate(true)}


static func from_dict(data: Dictionary) -> CampaignItemRoster:
	var roster := CampaignItemRoster.new()
	var raw_entries: Variant = data.get("entries", [])
	if raw_entries is Array:
		for raw_entry in raw_entries:
			if raw_entry is Dictionary:
				roster.entries.append((raw_entry as Dictionary).duplicate(true))
	return roster

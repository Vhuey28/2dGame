class_name CampaignTroopRoster
extends RefCounted
## A party's troops, including wounded men and experience per troop type.
##
## Entries are deliberately dictionaries so roster data round-trips through JSON
## without depending on the catalog. The catalog supplies power/mounted/ranged
## values when a troop is added.

var entries: Array = []


func add(
	troop_type: StringName,
	count: int,
	wounded: int = 0,
	xp: int = 0,
	power: float = 1.0,
	mounted: bool = false,
	ranged: bool = false
) -> void:
	if count <= 0:
		return
	var key := String(troop_type)
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		if String(entry.get("troop_type", "")) == key:
			entry["count"] = int(entry.get("count", 0)) + count
			entry["wounded"] = int(entry.get("wounded", 0)) + clampi(wounded, 0, count)
			entry["xp"] = int(entry.get("xp", 0)) + xp
			return
	entries.append({
		"troop_type": key,
		"count": count,
		"wounded": clampi(wounded, 0, count),
		"xp": xp,
		"power": power,
		"mounted": mounted,
		"ranged": ranged,
	})


func total_count() -> int:
	var total := 0
	for raw_entry in entries:
		total += int((raw_entry as Dictionary).get("count", 0))
	return total


func healthy_count() -> int:
	var total := 0
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		total += maxi(0, int(entry.get("count", 0)) - int(entry.get("wounded", 0)))
	return total


func wounded_count() -> int:
	var total := 0
	for raw_entry in entries:
		total += int((raw_entry as Dictionary).get("wounded", 0))
	return total


func mounted_count() -> int:
	var total := 0
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		if bool(entry.get("mounted", false)):
			total += int(entry.get("count", 0))
	return total


func mounted_ratio() -> float:
	var total := total_count()
	if total <= 0:
		return 0.0
	return float(mounted_count()) / float(total)


func wounded_ratio() -> float:
	var total := total_count()
	if total <= 0:
		return 0.0
	return float(wounded_count()) / float(total)


func strength() -> float:
	var total := 0.0
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		total += float(entry.get("count", 0)) * float(entry.get("power", 1.0))
	return total


func has_troop(troop_type: StringName) -> bool:
	var key := String(troop_type)
	for raw_entry in entries:
		if String((raw_entry as Dictionary).get("troop_type", "")) == key:
			return true
	return false


func count_of(troop_type: StringName) -> int:
	var key := String(troop_type)
	var total := 0
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		if String(entry.get("troop_type", "")) == key:
			total += int(entry.get("count", 0))
	return total


func remove(troop_type: StringName, count: int) -> int:
	if count <= 0:
		return 0
	var key := String(troop_type)
	var remaining := count
	for index in range(entries.size() - 1, -1, -1):
		var entry: Dictionary = entries[index]
		if String(entry.get("troop_type", "")) != key:
			continue
		var available := int(entry.get("count", 0))
		var removed := mini(available, remaining)
		entry["count"] = available - removed
		entry["wounded"] = mini(int(entry.get("wounded", 0)), int(entry["count"]))
		remaining -= removed
		if int(entry["count"]) <= 0:
			entries.remove_at(index)
		if remaining <= 0:
			break
	return count - remaining


func wound(troop_type: StringName, count: int) -> int:
	if count <= 0:
		return 0
	var key := String(troop_type)
	var remaining := count
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		if String(entry.get("troop_type", "")) != key:
			continue
		var healthy := int(entry.get("count", 0)) - int(entry.get("wounded", 0))
		var wounded_now := mini(healthy, remaining)
		entry["wounded"] = int(entry.get("wounded", 0)) + wounded_now
		remaining -= wounded_now
		if remaining <= 0:
			break
	return count - remaining


func upgrade_pass() -> int:
	var upgraded := 0
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		if int(entry.get("xp", 0)) >= 100:
			entry["xp"] = int(entry.get("xp", 0)) - 100
			upgraded += 1
	return upgraded


func gain_xp(amount: int) -> void:
	if amount <= 0:
		return
	for raw_entry in entries:
		var entry: Dictionary = raw_entry
		if int(entry.get("count", 0)) > 0:
			entry["xp"] = int(entry.get("xp", 0)) + amount


func heal_wounded(amount: int) -> int:
	if amount <= 0:
		return 0
	var remaining := amount
	var healed := 0
	for raw_entry in entries:
		if remaining <= 0:
			break
		var entry: Dictionary = raw_entry
		var wounded := int(entry.get("wounded", 0))
		if wounded <= 0:
			continue
		var heal := mini(wounded, remaining)
		entry["wounded"] = wounded - heal
		remaining -= heal
		healed += heal
	return healed


func clear() -> void:
	entries.clear()


func to_dict() -> Dictionary:
	return {"entries": entries.duplicate(true)}


static func from_dict(data: Dictionary) -> CampaignTroopRoster:
	var roster := CampaignTroopRoster.new()
	var raw_entries: Variant = data.get("entries", [])
	if raw_entries is Array:
		for raw_entry in raw_entries:
			if raw_entry is Dictionary:
				roster.entries.append((raw_entry as Dictionary).duplicate(true))
	return roster

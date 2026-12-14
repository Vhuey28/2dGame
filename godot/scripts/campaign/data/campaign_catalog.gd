class_name CampaignCatalog
extends RefCounted
## Cultures, troop trees and trade goods loaded from authored JSON content.
##
## Catalog data lives in `res://content/catalogs/` rather than GDScript. The
## loader only builds typed lookup tables and validates references. Content
## values stay data-driven so later scenarios can replace the catalog without
## changing party or roster code.

const CONTENT_CATEGORY := "catalogs"
const CONTENT_ID := "catalog.phase2"

var cultures: Dictionary = {}
var troop_types: Dictionary = {}
var item_types: Dictionary = {}


func load_from_content(content: CampaignContentDatabase) -> bool:
	cultures.clear()
	troop_types.clear()
	item_types.clear()
	if content == null:
		return false
	var data: Dictionary = content.get_item(CONTENT_CATEGORY, CONTENT_ID)
	if data.is_empty():
		return false
	_load_items(data.get("item_types", []))
	_load_troops(data.get("troop_types", []))
	_load_cultures(data.get("cultures", []))
	return not troop_types.is_empty() and not cultures.is_empty()


func get_culture(culture_id: StringName) -> CampaignCulture:
	var value: Variant = cultures.get(culture_id)
	return value as CampaignCulture


func get_troop(troop_id: StringName) -> CampaignTroopType:
	var value: Variant = troop_types.get(troop_id)
	return value as CampaignTroopType


func get_item(item_id: StringName) -> CampaignItemType:
	var value: Variant = item_types.get(item_id)
	return value as CampaignItemType


func troop_types_for_culture(culture_id: StringName) -> Array:
	var culture := get_culture(culture_id)
	if culture == null:
		return []
	var result: Array = []
	for raw_id in culture.troop_type_ids:
		var troop := get_troop(StringName(String(raw_id)))
		if troop != null:
			result.append(troop)
	return result


func validate() -> Array:
	var errors: Array = []
	for raw_culture in cultures.values():
		var culture: CampaignCulture = raw_culture
		if culture.troop_type_ids.is_empty():
			errors.append("culture %s has no troops" % culture.id)
		for raw_troop_id in culture.troop_type_ids:
			if not troop_types.has(StringName(String(raw_troop_id))):
				errors.append("culture %s references missing troop %s" % [culture.id, raw_troop_id])
		for raw_item_id in culture.item_type_ids:
			if not item_types.has(StringName(String(raw_item_id))):
				errors.append("culture %s references missing item %s" % [culture.id, raw_item_id])
	for raw_troop in troop_types.values():
		var troop: CampaignTroopType = raw_troop
		for raw_target in troop.upgrade_targets:
			if not troop_types.has(StringName(String(raw_target))):
				errors.append("troop %s upgrades to missing troop %s" % [troop.id, raw_target])
	return errors


func _load_items(raw_items: Variant) -> void:
	if not (raw_items is Array):
		return
	for raw in raw_items:
		if not (raw is Dictionary):
			continue
		var data: Dictionary = raw
		var item := CampaignItemType.new()
		item.id = StringName(String(data.get("id", "")))
		if item.id == &"":
			continue
		item.name = String(data.get("name", String(item.id)))
		item.category = String(data.get("category", "GOODS"))
		item.base_value = float(data.get("base_value", 1.0))
		item.weight = float(data.get("weight", 1.0))
		item.food_value = float(data.get("food_value", 0.0))
		item.perishable = bool(data.get("perishable", false))
		item_types[item.id] = item


func _load_troops(raw_troops: Variant) -> void:
	if not (raw_troops is Array):
		return
	for raw in raw_troops:
		if not (raw is Dictionary):
			continue
		var data: Dictionary = raw
		var troop := CampaignTroopType.new()
		troop.id = StringName(String(data.get("id", "")))
		if troop.id == &"":
			continue
		troop.name = String(data.get("name", String(troop.id)))
		troop.culture = StringName(String(data.get("culture", "")))
		troop.tier = int(data.get("tier", 1))
		troop.is_mounted = bool(data.get("is_mounted", false))
		troop.is_ranged = bool(data.get("is_ranged", false))
		troop.base_wage = int(data.get("base_wage", 1))
		troop.recruit_cost = int(data.get("recruit_cost", 10))
		troop.power = float(data.get("power", 1.0))
		troop.upgrade_xp = int(data.get("upgrade_xp", 100))
		troop.upgrade_cost = int(data.get("upgrade_cost", 0))
		var raw_targets: Variant = data.get("upgrade_targets", [])
		if raw_targets is Array:
			for raw_target in raw_targets:
				troop.upgrade_targets.append(StringName(String(raw_target)))
		troop_types[troop.id] = troop


func _load_cultures(raw_cultures: Variant) -> void:
	if not (raw_cultures is Array):
		return
	for raw in raw_cultures:
		if not (raw is Dictionary):
			continue
		var data: Dictionary = raw
		var culture := CampaignCulture.new()
		culture.id = StringName(String(data.get("id", "")))
		if culture.id == &"":
			continue
		culture.name = String(data.get("name", String(culture.id)))
		var raw_troops: Variant = data.get("troop_type_ids", [])
		if raw_troops is Array:
			for raw_troop in raw_troops:
				culture.troop_type_ids.append(StringName(String(raw_troop)))
		var raw_items: Variant = data.get("item_type_ids", [])
		if raw_items is Array:
			for raw_item in raw_items:
				culture.item_type_ids.append(StringName(String(raw_item)))
		if culture.item_type_ids.is_empty():
			for raw_item_id in item_types.keys():
				culture.item_type_ids.append(StringName(String(raw_item_id)))
		cultures[culture.id] = culture

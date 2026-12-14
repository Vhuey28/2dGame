class_name CampaignEconomyCatalog
extends RefCounted
## Authored workshop recipes, building definitions and contract settings.
##
## Numeric economy content lives in `res://content/economy/`; the loader only
## validates references and turns dictionaries into lookup tables.

const CONTENT_CATEGORY := "economy"
const CONTENT_ID := "economy.workshops"

var recipes: Dictionary = {}
var buildings: Dictionary = {}
var contract_items: Array = []
var contract_quantity: Array = [6, 18]
var contract_reward_multiplier: float = 1.7
var errors: Array = []


func load_from_content(content: CampaignContentDatabase, catalog: CampaignCatalog) -> bool:
	recipes.clear()
	buildings.clear()
	contract_items.clear()
	errors.clear()
	if content == null:
		errors.append("content database is missing")
		return false
	var data: Dictionary = content.get_item(CONTENT_CATEGORY, CONTENT_ID)
	if data.is_empty():
		errors.append("missing %s/%s" % [CONTENT_CATEGORY, CONTENT_ID])
		return false
	_load_recipes(data.get("recipes", []), catalog)
	_load_buildings(data.get("buildings", []))
	var raw_contract_items: Variant = data.get("contract_items", [])
	if raw_contract_items is Array:
		for raw_item in raw_contract_items:
			var item_id := StringName(String(raw_item))
			if catalog != null and catalog.get_item(item_id) != null:
				contract_items.append(item_id)
			else:
				errors.append("contract item references missing item %s" % item_id)
	var raw_quantity: Variant = data.get("contract_quantity", [])
	if raw_quantity is Array and raw_quantity.size() >= 2:
		contract_quantity = [int(raw_quantity[0]), int(raw_quantity[1])]
	contract_reward_multiplier = float(data.get("contract_reward_multiplier", 1.7))
	return errors.is_empty() and not recipes.is_empty()


func recipe(recipe_id: StringName) -> Dictionary:
	var value: Variant = recipes.get(String(recipe_id), {})
	return value if value is Dictionary else {}


func recipes_for_kind(kind: String) -> Array:
	var result: Array = []
	for raw_recipe in recipes.values():
		var recipe: Dictionary = raw_recipe
		var kinds: Variant = recipe.get("allowed_kinds", [])
		if kinds is Array and (kinds as Array).has(kind):
			result.append(recipe)
	return result


func _load_recipes(raw_recipes: Variant, catalog: CampaignCatalog) -> void:
	if not (raw_recipes is Array):
		errors.append("recipes must be an array")
		return
	for raw in raw_recipes:
		if not (raw is Dictionary):
			continue
		var data: Dictionary = raw
		var recipe_id := String(data.get("id", ""))
		if recipe_id.is_empty():
			errors.append("recipe has no id")
			continue
		var output_id := StringName(String(data.get("output", "")))
		if catalog == null or catalog.get_item(output_id) == null:
			errors.append("recipe %s references missing output %s" % [recipe_id, output_id])
			continue
		var inputs: Dictionary = {}
		var raw_inputs: Variant = data.get("inputs", {})
		if raw_inputs is Dictionary:
			for raw_item_id in raw_inputs:
				var item_id := StringName(String(raw_item_id))
				if catalog.get_item(item_id) == null:
					errors.append("recipe %s references missing input %s" % [recipe_id, item_id])
				else:
					inputs[String(item_id)] = float((raw_inputs as Dictionary)[raw_item_id])
		var allowed: Array = []
		var raw_allowed: Variant = data.get("allowed_kinds", [])
		if raw_allowed is Array:
			for kind in raw_allowed:
				allowed.append(String(kind))
		recipes[recipe_id] = {
			"id": recipe_id,
			"name": String(data.get("name", recipe_id)),
			"output": String(output_id),
			"inputs": inputs,
			"base_output": float(data.get("base_output", 1.0)),
			"base_wage": float(data.get("base_wage", 1.0)),
			"purchase_cost": int(data.get("purchase_cost", 0)),
			"purchasable": bool(data.get("purchasable", false)),
			"allowed_kinds": allowed,
			"manager_wage": float(data.get("manager_wage", 0.0)),
		}


func _load_buildings(raw_buildings: Variant) -> void:
	if not (raw_buildings is Array):
		return
	for raw in raw_buildings:
		if not (raw is Dictionary):
			continue
		var data: Dictionary = raw
		var building_id := String(data.get("id", ""))
		if building_id.is_empty():
			continue
		buildings[building_id] = {
			"id": building_id,
			"name": String(data.get("name", building_id)),
			"cost": int(data.get("cost", 100)),
			"prosperity": float(data.get("prosperity", 0.0)),
			"food": float(data.get("food", 0.0)),
			"security": float(data.get("security", 0.0)),
			"loyalty": float(data.get("loyalty", 0.0)),
			"militia": float(data.get("militia", 0.0)),
			"description": String(data.get("description", "")),
		}


func building(building_id: String) -> Dictionary:
	var value: Variant = buildings.get(building_id, {})
	return value if value is Dictionary else {}

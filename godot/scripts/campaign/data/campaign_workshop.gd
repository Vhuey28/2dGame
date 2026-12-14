class_name CampaignWorkshop
extends RefCounted
## A producing workshop or village holding owned by a clan or the player.

var id: StringName = &""
var settlement_id: StringName = &""
var recipe_id: StringName = &""
var name: String = ""
var output_item: StringName = &""
var inputs: Dictionary = {}
var base_output: float = 0.0
var base_wage: float = 0.0
var owner_clan_id: StringName = &""
var owner_hero_id: StringName = &""
var level: int = 1
var employed: int = 1
var purchase_cost: int = 0
var purchasable: bool = false
var manager_hired: bool = false
var manager_wage: float = 0.0
var last_output: float = 0.0
var last_profit: float = 0.0
var days_idle: int = 0


func display_name() -> String:
	return name if not name.is_empty() else String(recipe_id)


func owner_is_player(campaign: Campaign) -> bool:
	return campaign != null and owner_hero_id != &"" and owner_hero_id == campaign.player_hero_id


func manager_bonus() -> float:
	return 0.2 if manager_hired else 0.0


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"settlement_id": String(settlement_id),
		"recipe_id": String(recipe_id),
		"name": name,
		"output_item": String(output_item),
		"inputs": inputs.duplicate(true),
		"base_output": base_output,
		"base_wage": base_wage,
		"owner_clan_id": String(owner_clan_id),
		"owner_hero_id": String(owner_hero_id),
		"level": level,
		"employed": employed,
		"purchase_cost": purchase_cost,
		"purchasable": purchasable,
		"manager_hired": manager_hired,
		"manager_wage": manager_wage,
		"last_output": last_output,
		"last_profit": last_profit,
		"days_idle": days_idle,
	}


static func from_dict(data: Dictionary) -> CampaignWorkshop:
	var workshop := CampaignWorkshop.new()
	workshop.id = StringName(String(data.get("id", "")))
	workshop.settlement_id = StringName(String(data.get("settlement_id", "")))
	workshop.recipe_id = StringName(String(data.get("recipe_id", "")))
	workshop.name = String(data.get("name", ""))
	workshop.output_item = StringName(String(data.get("output_item", "")))
	var raw_inputs: Variant = data.get("inputs", {})
	if raw_inputs is Dictionary:
		for key in raw_inputs:
			workshop.inputs[String(key)] = float((raw_inputs as Dictionary)[key])
	workshop.base_output = float(data.get("base_output", 0.0))
	workshop.base_wage = float(data.get("base_wage", 0.0))
	workshop.owner_clan_id = StringName(String(data.get("owner_clan_id", "")))
	workshop.owner_hero_id = StringName(String(data.get("owner_hero_id", "")))
	workshop.level = int(data.get("level", 1))
	workshop.employed = int(data.get("employed", 1))
	workshop.purchase_cost = int(data.get("purchase_cost", 0))
	workshop.purchasable = bool(data.get("purchasable", false))
	workshop.manager_hired = bool(data.get("manager_hired", false))
	workshop.manager_wage = float(data.get("manager_wage", 0.0))
	workshop.last_output = float(data.get("last_output", 0.0))
	workshop.last_profit = float(data.get("last_profit", 0.0))
	workshop.days_idle = int(data.get("days_idle", 0))
	return workshop

class_name CampaignTroopType
extends Resource
## Immutable catalog entry for a recruitable troop type.
##
## Rosters store copies of the values that matter in hot simulation paths
## (power, mounted/ranged flags), so a saved party survives a catalog reload.

@export var id: StringName = &""
@export var name: String = ""
@export var culture: StringName = &""
@export var tier: int = 1
@export var is_mounted: bool = false
@export var is_ranged: bool = false
@export var base_wage: int = 1
@export var recruit_cost: int = 10
@export var power: float = 1.0
@export var upgrade_targets: Array[StringName] = []
@export var upgrade_xp: int = 100
@export var upgrade_cost: int = 0


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"name": name,
		"culture": String(culture),
		"tier": tier,
		"is_mounted": is_mounted,
		"is_ranged": is_ranged,
		"base_wage": base_wage,
		"recruit_cost": recruit_cost,
		"power": power,
		"upgrade_targets": upgrade_targets.duplicate(),
		"upgrade_xp": upgrade_xp,
		"upgrade_cost": upgrade_cost,
	}

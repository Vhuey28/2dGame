class_name CampaignItemType
extends Resource
## Immutable catalog entry for a tradeable or consumable item.

@export var id: StringName = &""
@export var name: String = ""
@export var category: String = "GOODS"
@export var base_value: float = 1.0
@export var weight: float = 1.0
@export var food_value: float = 0.0
@export var perishable: bool = false


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"name": name,
		"category": category,
		"base_value": base_value,
		"weight": weight,
		"food_value": food_value,
		"perishable": perishable,
	}

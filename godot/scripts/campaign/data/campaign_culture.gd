class_name CampaignCulture
extends Resource
## A culture groups a troop tree and the names used by its parties.

@export var id: StringName = &""
@export var name: String = ""
@export var troop_type_ids: Array[StringName] = []
@export var item_type_ids: Array[StringName] = []


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"name": name,
		"troop_type_ids": troop_type_ids.duplicate(),
		"item_type_ids": item_type_ids.duplicate(),
	}

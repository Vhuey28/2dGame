class_name CampaignPolicy
extends RefCounted
## A kingdom policy with a simple effect dictionary.
##
## Policies are intentionally data-only: the policy behavior applies the effect
## to the kingdom or economy routines, while the UI reads the policy name and
## category. This keeps it lightweight and save-friendly.

var id: StringName = &""
var name: String = ""
var category: String = "tax"
var effect: Dictionary = {}


func _init(p_id: StringName = &"", p_name: String = "", p_category: String = "tax") -> void:
	id = p_id
	name = p_name
	category = p_category


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"name": name,
		"category": category,
		"effect": effect.duplicate(true),
	}


static func from_dict(data: Dictionary) -> CampaignPolicy:
	var policy := CampaignPolicy.new(
		StringName(String(data.get("id", ""))),
		String(data.get("name", "")),
		String(data.get("category", "tax"))
	)
	var raw_effect: Variant = data.get("effect", {})
	policy.effect = (raw_effect as Dictionary).duplicate(true) if raw_effect is Dictionary else {}
	return policy

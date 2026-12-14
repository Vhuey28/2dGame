class_name CampaignModelRegistry
extends RefCounted
## Holds the swappable formulas used by behaviors.

var _models: Dictionary = {}


func register(model_id: StringName, model: Variant) -> void:
	_models[String(model_id)] = model


func get_model(model_id: StringName) -> Variant:
	return _models.get(String(model_id))


func has_model(model_id: StringName) -> bool:
	return _models.has(String(model_id))


func model_ids() -> Array:
	return _models.keys()

class_name CampaignBehavior
extends RefCounted
## Base class for modular campaign systems.
##
## Behaviors own their state, connect to the event bus, and save/load only their
## own data. The campaign root owns the ordered list.

var _campaign_ref: WeakRef = null
var _behavior_id: StringName = &"behavior"


func _init(behavior_id: StringName = &"behavior") -> void:
	_behavior_id = behavior_id


func behavior_id() -> StringName:
	return _behavior_id


func bind_campaign(p_campaign: Campaign) -> void:
	# A strong back-reference would create a RefCounted cycle:
	# Campaign -> behavior -> Campaign. Behaviors use the weak reference instead.
	_campaign_ref = weakref(p_campaign)


func get_campaign() -> Campaign:
	if _campaign_ref == null:
		return null
	return _campaign_ref.get_ref() as Campaign


func register_events(_events: CampaignEvents) -> void:
	pass


func on_campaign_start() -> void:
	pass


func on_campaign_loaded() -> void:
	pass


func save_data() -> Dictionary:
	return {}


func load_data(_data: Dictionary) -> void:
	pass

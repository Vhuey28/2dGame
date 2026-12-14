class_name CampaignPolicyBehavior
extends CampaignBehavior
## Tracks kingdom-level policies and applies their effect dictionary.

var campaign: Campaign
var policies_by_kingdom: Dictionary = {}  # kingdom_id -> Dictionary(policy_id -> CampaignPolicy)


func _init() -> void:
	super(&"policy")


func on_campaign_start() -> void:
	campaign = get_campaign()
	_rebuild_kingdom_policy_lists()


func on_campaign_loaded() -> void:
	campaign = get_campaign()
	_rebuild_kingdom_policy_lists()


func add_policy(kingdom_id: StringName, policy: CampaignPolicy) -> bool:
	if campaign == null or policy == null:
		return false
	var kingdom_policy_map: Dictionary = policies_by_kingdom.get(kingdom_id, {})
	var key := String(policy.id)
	if key.is_empty():
		return false
	if kingdom_policy_map.has(key):
		return false
	kingdom_policy_map[key] = policy
	policies_by_kingdom[kingdom_id] = kingdom_policy_map
	var kingdom := campaign.get_kingdom(kingdom_id)
	if kingdom != null:
		if not kingdom.add_policy(policy):
			for existing in kingdom.policies:
				if existing is CampaignPolicy and (existing as CampaignPolicy).id == policy.id:
					break
		kingdom.policy_effects = apply_policy_effects(kingdom_id)
	if campaign.events != null:
		campaign.events.policy_added.emit(kingdom_id, policy.id)
	return true


func remove_policy(kingdom_id: StringName, policy_id: StringName) -> void:
	var kingdom_policy_map: Dictionary = policies_by_kingdom.get(kingdom_id, {})
	if not kingdom_policy_map.has(String(policy_id)):
		return
	kingdom_policy_map.erase(String(policy_id))
	if kingdom_policy_map.is_empty():
		policies_by_kingdom.erase(kingdom_id)
	else:
		policies_by_kingdom[kingdom_id] = kingdom_policy_map
	var kingdom := campaign.get_kingdom(kingdom_id) if campaign != null else null
	if kingdom != null:
		kingdom.remove_policy(policy_id)
		kingdom.policy_effects = apply_policy_effects(kingdom_id)
	if campaign != null and campaign.events != null:
		campaign.events.policy_removed.emit(kingdom_id, policy_id)


func get_policies_for_kingdom(kingdom_id: StringName) -> Array:
	var kingdom_policy_map: Dictionary = policies_by_kingdom.get(kingdom_id, {})
	var result: Array = []
	for raw_policy in kingdom_policy_map.values():
		if raw_policy is CampaignPolicy:
			result.append(raw_policy)
	return result


func policy_count(kingdom_id: StringName) -> int:
	return get_policies_for_kingdom(kingdom_id).size()


func apply_policy_effects(kingdom_id: StringName) -> Dictionary:
	if campaign == null:
		return {}
	var kingdom := campaign.get_kingdom(kingdom_id)
	if kingdom == null:
		return {}
	var merged: Dictionary = {}
	for raw_policy in get_policies_for_kingdom(kingdom_id):
		if not (raw_policy is CampaignPolicy):
			continue
		var policy: CampaignPolicy = raw_policy as CampaignPolicy
		for key in policy.effect:
			var value: Variant = policy.effect[key]
			if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
				continue
			var numeric_value := float(value)
			var current_value: Variant = merged.get(key, 0.0)
			if typeof(current_value) == TYPE_INT or typeof(current_value) == TYPE_FLOAT:
				merged[key] = float(current_value) + numeric_value
			else:
				merged[key] = numeric_value
	kingdom.policy_effects = merged.duplicate(true)
	return merged


func save_data() -> Dictionary:
	var payload: Dictionary = {}
	for kingdom_id in policies_by_kingdom:
		var kingdom_map: Dictionary = policies_by_kingdom[kingdom_id]
		var entries: Array = []
		for raw_policy in kingdom_map.values():
			if raw_policy is CampaignPolicy:
				entries.append((raw_policy as CampaignPolicy).to_dict())
		payload[String(kingdom_id)] = entries
	return {"policies_by_kingdom": payload}


func load_data(data: Dictionary) -> void:
	policies_by_kingdom.clear()
	var payload: Variant = data.get("policies_by_kingdom", {})
	if not (payload is Dictionary):
		return
	for kingdom_key in payload:
		var kingdom_id: StringName = StringName(String(kingdom_key))
		var entries: Variant = (payload as Dictionary)[kingdom_key]
		if not (entries is Array):
			continue
		var kingdom_policy_map: Dictionary = {}
		for raw_entry in entries:
			if raw_entry is Dictionary:
				var policy := CampaignPolicy.from_dict(raw_entry)
				if policy.id != &"":
					kingdom_policy_map[String(policy.id)] = policy
		if not kingdom_policy_map.is_empty():
			policies_by_kingdom[kingdom_id] = kingdom_policy_map
	# _rebuild_kingdom_policy_lists() removed from load_data to preserve determinism;
	# kingdoms already have policies from registry load, and on_campaign_start handles sync.


func _rebuild_kingdom_policy_lists() -> void:
	if campaign == null:
		return
	for raw_kingdom in campaign.kingdoms():
		var kingdom: CampaignKingdom = raw_kingdom
		kingdom.policies.clear()
		for raw_policy in get_policies_for_kingdom(kingdom.id):
			if raw_policy is CampaignPolicy:
				kingdom.add_policy(raw_policy as CampaignPolicy)
		kingdom.policy_effects = apply_policy_effects(kingdom.id)

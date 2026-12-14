class_name CampaignKingdom
extends RefCounted

var id: StringName = &""
var name: String = ""
var culture: StringName = &""
var ruler_hero_id: StringName = &""
var ruler_clan_id: StringName = &""
var clan_ids: Array = []
var settlement_ids: Array = []
var policies: Array = []
var policy_effects: Dictionary = {}
var allies: Array = []
var non_aggression_pacts: Array = []
var treasury: int = 0
var is_eliminated: bool = false


func _init(p_id: StringName = &"", p_name: String = "") -> void:
	id = p_id
	name = p_name


func add_policy(policy: CampaignPolicy) -> bool:
	if policy == null:
		return false
	for existing in policies:
		if existing is CampaignPolicy and (existing as CampaignPolicy).id == policy.id:
			return false
	policies.append(policy)
	return true


func remove_policy(policy_id: StringName) -> bool:
	for index in range(policies.size() - 1, -1, -1):
		var policy: Variant = policies[index]
		if policy is CampaignPolicy and (policy as CampaignPolicy).id == policy_id:
			policies.remove_at(index)
			return true
	return false


func get_policy(policy_id: StringName) -> CampaignPolicy:
	for policy in policies:
		if policy is CampaignPolicy and (policy as CampaignPolicy).id == policy_id:
			return policy as CampaignPolicy
	return null


func add_alliance(kingdom_id: StringName) -> bool:
	if kingdom_id == &"" or kingdom_id == id:
		return false
	if not allies.has(kingdom_id):
		allies.append(kingdom_id)
		return true
	return false


func remove_alliance(kingdom_id: StringName) -> bool:
	if allies.has(kingdom_id):
		allies.erase(kingdom_id)
		return true
	return false


func add_non_aggression_pact(kingdom_id: StringName) -> bool:
	if kingdom_id == &"" or kingdom_id == id:
		return false
	if not non_aggression_pacts.has(kingdom_id):
		non_aggression_pacts.append(kingdom_id)
		return true
	return false


func remove_non_aggression_pact(kingdom_id: StringName) -> bool:
	if non_aggression_pacts.has(kingdom_id):
		non_aggression_pacts.erase(kingdom_id)
		return true
	return false


func has_alliance_with(kingdom_id: StringName) -> bool:
	return allies.has(kingdom_id)


func has_non_aggression_pact_with(kingdom_id: StringName) -> bool:
	return non_aggression_pacts.has(kingdom_id)


func get_total_strength(campaign: Campaign = null) -> float:
	"""Compute total military strength of all clans in this kingdom."""
	var strength: float = 0.0
	if campaign == null:
		# Approximation based on settlements and clans
		for clan_id in clan_ids:
			var clan: CampaignClan = campaign.get_clan(clan_id) if campaign != null else null
			if clan != null:
				strength += clan.tier * 100 + clan.renown * 0.1
		for settlement_id in settlement_ids:
			var settlement: CampaignSettlement = campaign.get_settlement(settlement_id) if campaign != null else null
			if settlement != null:
				strength += settlement.garrison * 0.5 + settlement.militia * 0.3 + settlement.prosperity * 0.01
	else:
		for clan_id in clan_ids:
			var clan: CampaignClan = campaign.get_clan(clan_id)
			if clan != null:
				strength += clan.tier * 100 + clan.renown * 0.1
		for settlement_id in settlement_ids:
			var settlement: CampaignSettlement = campaign.get_settlement(settlement_id)
			if settlement != null:
				strength += settlement.garrison * 0.5 + settlement.militia * 0.3 + settlement.prosperity * 0.01
	return strength


func to_dict() -> Dictionary:
	var serialized_policies: Array = []
	for policy in policies:
		if policy is CampaignPolicy:
			serialized_policies.append((policy as CampaignPolicy).to_dict())
	return {
		"id": String(id),
		"name": name,
		"culture": String(culture),
		"ruler_hero_id": String(ruler_hero_id),
		"ruler_clan_id": String(ruler_clan_id),
		"clan_ids": clan_ids.duplicate(),
		"settlement_ids": settlement_ids.duplicate(),
		"policies": serialized_policies,
		"policy_effects": policy_effects.duplicate(true),
		"allies": allies.duplicate(),
		"non_aggression_pacts": non_aggression_pacts.duplicate(),
		"treasury": treasury,
		"is_eliminated": is_eliminated,
	}


static func from_dict(data: Dictionary) -> CampaignKingdom:
	var kingdom := CampaignKingdom.new(
		StringName(String(data.get("id", ""))),
		String(data.get("name", ""))
	)
	kingdom.culture = StringName(String(data.get("culture", "")))
	kingdom.ruler_hero_id = StringName(String(data.get("ruler_hero_id", "")))
	kingdom.ruler_clan_id = StringName(String(data.get("ruler_clan_id", "")))
	var raw_clans: Variant = data.get("clan_ids", [])
	kingdom.clan_ids = (raw_clans as Array).duplicate() if raw_clans is Array else []
	var raw_settlements: Variant = data.get("settlement_ids", [])
	kingdom.settlement_ids = (raw_settlements as Array).duplicate() if raw_settlements is Array else []
	var raw_policies: Variant = data.get("policies", [])
	if raw_policies is Array:
		for raw_policy in raw_policies:
			if raw_policy is Dictionary:
				var policy := CampaignPolicy.from_dict(raw_policy)
				if policy.id != &"":
					kingdom.policies.append(policy)
	var raw_effects: Variant = data.get("policy_effects", {})
	kingdom.policy_effects = (raw_effects as Dictionary).duplicate(true) if raw_effects is Dictionary else {}
	var raw_allies: Variant = data.get("allies", [])
	if raw_allies is Array:
		for ally in raw_allies:
			kingdom.add_alliance(StringName(String(ally)))
	var raw_pacts: Variant = data.get("non_aggression_pacts", [])
	if raw_pacts is Array:
		for pact in raw_pacts:
			kingdom.add_non_aggression_pact(StringName(String(pact)))
	kingdom.treasury = int(data.get("treasury", 0))
	kingdom.is_eliminated = bool(data.get("is_eliminated", false))
	return kingdom

class_name CampaignClan
extends RefCounted

var id: StringName = &""
var name: String = ""
var culture: StringName = &""
var kingdom_id: StringName = &""
var leader_id: StringName = &""
var member_ids: Array = []
var tier: int = 0
var renown: int = 0
var influence: float = 0.0
var gold: int = 0
var debt: float = 0.0
var daily_income: int = 0
var daily_expense: int = 0
var last_finance_day: int = -1
var is_solvent: bool = true
var is_player_clan: bool = false
var is_ruling_clan: bool = false
var is_minor_faction: bool = false
var is_rebel_clan: bool = false
var is_mercenary: bool = false
var mercenary_contract: Dictionary = {}
var daily_influence_earned: float = 0.0
var home_settlement_id: StringName = &""

## Party limit based on clan tier (Bannerlord-style)
## Tier 0-1: 1 party, Tier 2: 2, Tier 3: 3, Tier 4: 4, Tier 5: 5, Tier 6: 6
var war_party_limit: int = 1


func get_war_party_limit() -> int:
	# Base from tier, minimum 1
	return max(1, tier + (1 if tier >= 4 else 0))


func _init(p_id: StringName = &"", p_name: String = "") -> void:
	id = p_id
	name = p_name


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"name": name,
		"culture": String(culture),
		"kingdom_id": String(kingdom_id),
		"leader_id": String(leader_id),
		"member_ids": member_ids.duplicate(),
		"tier": tier,
		"renown": renown,
		"influence": influence,
		"gold": gold,
		"debt": debt,
		"daily_income": daily_income,
		"daily_expense": daily_expense,
		"last_finance_day": last_finance_day,
		"is_solvent": is_solvent,
		"is_player_clan": is_player_clan,
		"is_ruling_clan": is_ruling_clan,
		"is_minor_faction": is_minor_faction,
		"is_rebel_clan": is_rebel_clan,
		"is_mercenary": is_mercenary,
		"mercenary_contract": mercenary_contract.duplicate(true),
		"daily_influence_earned": daily_influence_earned,
		"home_settlement_id": String(home_settlement_id),
		"war_party_limit": war_party_limit,
	}


static func from_dict(data: Dictionary) -> CampaignClan:
	var clan := CampaignClan.new(
		StringName(String(data.get("id", ""))),
		String(data.get("name", ""))
	)
	clan.culture = StringName(String(data.get("culture", "")))
	clan.kingdom_id = StringName(String(data.get("kingdom_id", "")))
	clan.leader_id = StringName(String(data.get("leader_id", "")))
	var raw_members: Variant = data.get("member_ids", [])
	clan.member_ids = (raw_members as Array).duplicate() if raw_members is Array else []
	clan.tier = int(data.get("tier", 0))
	clan.renown = int(data.get("renown", 0))
	clan.influence = float(data.get("influence", 0.0))
	clan.gold = int(data.get("gold", 0))
	clan.debt = float(data.get("debt", 0.0))
	clan.daily_income = int(data.get("daily_income", 0))
	clan.daily_expense = int(data.get("daily_expense", 0))
	clan.last_finance_day = int(data.get("last_finance_day", -1))
	clan.is_solvent = bool(data.get("is_solvent", true))
	clan.is_player_clan = bool(data.get("is_player_clan", false))
	clan.is_ruling_clan = bool(data.get("is_ruling_clan", false))
	clan.is_minor_faction = bool(data.get("is_minor_faction", false))
	clan.is_rebel_clan = bool(data.get("is_rebel_clan", false))
	clan.is_mercenary = bool(data.get("is_mercenary", false))
	var raw_contract: Variant = data.get("mercenary_contract", {})
	clan.mercenary_contract = (raw_contract as Dictionary).duplicate(true) if raw_contract is Dictionary else {}
	clan.daily_influence_earned = float(data.get("daily_influence_earned", 0.0))
	clan.home_settlement_id = StringName(String(data.get("home_settlement_id", "")))
	clan.war_party_limit = int(data.get("war_party_limit", clan.get_war_party_limit()))
	return clan

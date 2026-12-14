class_name AiContext
extends RefCounted
## Context provided to AI actions during decision making.
##
## Contains precomputed world state to avoid redundant queries.

var campaign: Campaign
var party: CampaignMobileParty
var rng: RandomNumberGenerator

# Precomputed caches
var _nearby_parties: Dictionary = {}  # party_id -> {distance, relationship, strength}
var _nearby_settlements: Dictionary = {}  # settlement_id -> {distance, type, owner, prosperity}
var _wars: Array = []  # list of {attacker_faction, defender_faction, war_score_a, war_score_b}
var _party_strength: float = 0.0
var _party_strength_ratio: Dictionary = {}  # faction -> strength ratio vs us

# Personality/traits of leader
var leader_skills: Dictionary = {}
var leader_traits: Dictionary = {}
var is_lord: bool = false
var is_player: bool = false

func _init(p_campaign: Campaign = null, p_party: CampaignMobileParty = null, p_rng: RandomNumberGenerator = null) -> void:
	campaign = p_campaign
	party = p_party
	rng = p_rng
	if party != null:
		_refresh_caches()


func _refresh_caches() -> void:
	if campaign == null or party == null:
		return

	# Party strength
	_party_strength = party.troops.strength()

	# Leader skills/traits
	if party.leader_hero_id != &"":
		var leader := campaign.get_hero(party.leader_hero_id)
		if leader != null:
			leader_skills = leader.skills.duplicate(true)
			leader_traits = leader.traits.duplicate(true)

	# Nearby parties (within perception radius)
	var nearby := campaign.movement.perceive(party.id, 500.0)
	for p in nearby:
		var other_party := campaign.get_party(StringName(p.party_id))
		if other_party != null:
			_nearby_parties[String(p.party_id)] = {
				"distance": p.distance,
				"party": other_party,
				"strength": other_party.troops.strength(),
				"relationship": _get_relationship(other_party),
				"is_hostile": _is_hostile(other_party),
			}

	# Nearby settlements
	var settlement_ids := campaign.registry.settlements.keys()
	for raw_id in settlement_ids:
		var s: CampaignSettlement = campaign.registry.settlements[raw_id]
		if s == null or s.is_hideout:
			continue
		var dist := party.position.distance_to(s.position)
		if dist <= 800.0:
			_nearby_settlements[String(s.id)] = {
				"distance": dist,
				"settlement": s,
				"type": s.kind,
				"owner": s.owner_clan_id,
				"prosperity": s.prosperity,
				"loyalty": s.loyalty,
				"security": s.security,
			}

	# Wars
	if campaign.registry.wars != null:
		for war_key in campaign.registry.wars:
			var war: CampaignWarState = campaign.registry.wars[war_key]
			if war.state == "WAR":
				_wars.append({
					"attacker_faction": war.faction_a,
					"defender_faction": war.faction_b,
					"war_score_a": war.war_score_a,
					"war_score_b": war.war_score_b,
					"casualties_a": war.casualties_a,
					"casualties_b": war.casualties_b,
				})


func _get_relationship(other_party: CampaignMobileParty) -> int:
	if party.owner_clan_id != &"" and other_party.owner_clan_id != &"":
		var rumor_behavior := campaign.get_behavior(&"rumor")
		if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
			return rumor_behavior.get_relation_table().get_relation(party.owner_clan_id, other_party.owner_clan_id)
	return 0


func _is_hostile(other_party: CampaignMobileParty) -> bool:
	# Same kingdom = not hostile (unless rebellion)
	if party.kingdom_id != &"" and party.kingdom_id == other_party.kingdom_id:
		return false
	# Bandits hostile to everyone except bandits
	if party.party_kind == CampaignMobileParty.KIND_BANDIT:
		return other_party.party_kind != CampaignMobileParty.KIND_BANDIT
	if other_party.party_kind == CampaignMobileParty.KIND_BANDIT:
		return true
	# Rebels hostile to kingdom parties
	if party.party_kind == CampaignMobileParty.KIND_REBEL:
		return other_party.kingdom_id != &""
	if other_party.party_kind == CampaignMobileParty.KIND_REBEL:
		return party.kingdom_id != &""
	# Different kingdoms = hostile
	if party.kingdom_id != other_party.kingdom_id:
		return true
	return false


func get_nearby_hostile_parties() -> Array:
	var result: Array = []
	for data in _nearby_parties.values():
		if data.is_hostile:
			result.append(data.party)
	return result


func get_nearby_friendly_parties() -> Array:
	var result: Array = []
	for data in _nearby_parties.values():
		if not data.is_hostile:
			result.append(data.party)
	return result


func get_nearby_settlements_by_type(kind: String) -> Array:
	var result: Array = []
	for data in _nearby_settlements.values():
		if data.type == kind:
			result.append(data.settlement)
	return result


func get_weakest_hostile_party() -> CampaignMobileParty:
	var weakest: CampaignMobileParty = null
	var min_strength := INF
	for data in _nearby_parties.values():
		if data.is_hostile and data.strength < min_strength:
			min_strength = data.strength
			weakest = data.party
	return weakest


func get_strongest_hostile_party() -> CampaignMobileParty:
	var strongest: CampaignMobileParty = null
	var max_strength := -1.0
	for data in _nearby_parties.values():
		if data.is_hostile and data.strength > max_strength:
			max_strength = data.strength
			strongest = data.party
	return strongest


func get_nearest_hostile_settlement() -> CampaignSettlement:
	var nearest: CampaignSettlement = null
	var min_dist := INF
	for data in _nearby_settlements.values():
		var s: CampaignSettlement = data.settlement
		var rel := _get_settlement_relationship(s)
		if rel < 0 and data.distance < min_dist:
			min_dist = data.distance
			nearest = s
	return nearest


func get_nearest_friendly_settlement() -> CampaignSettlement:
	var nearest: CampaignSettlement = null
	var min_dist := INF
	for data in _nearby_settlements.values():
		var s: CampaignSettlement = data.settlement
		var rel := _get_settlement_relationship(s)
		if rel >= 0 and data.distance < min_dist:
			min_dist = data.distance
			nearest = s
	return nearest


func _get_settlement_relationship(settlement: CampaignSettlement) -> int:
	if party.kingdom_id != &"" and settlement.kingdom_id != &"":
		if settlement.kingdom_id == party.kingdom_id:
			return 1
		return -1
	if party.owner_clan_id != &"" and settlement.owner_clan_id != &"":
		var rumor_behavior := campaign.get_behavior(&"rumor")
		if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
			return rumor_behavior.get_relation_table().get_relation(party.owner_clan_id, settlement.owner_clan_id)
	return 0


func get_party_strength_ratio(other_party: CampaignMobileParty) -> float:
	var their_strength := other_party.troops.strength()
	if their_strength <= 0.0:
		return 999.0
	return _party_strength / their_strength


func get_war_score(faction: StringName) -> float:
	for war in _wars:
		if war.attacker_faction == faction:
			return war.war_score_a - war.war_score_b
		if war.defender_faction == faction:
			return war.war_score_b - war.war_score_a
	return 0.0


func is_at_war_with(faction: StringName) -> bool:
	for war in _wars:
		if war.attacker_faction == faction or war.defender_faction == faction:
			return true
	return false


func get_threat_level() -> float:
	var threat := 0.0
	for data in _nearby_parties.values():
		if data.is_hostile:
			threat += data.strength / maxf(1.0, _party_strength)
	return threat
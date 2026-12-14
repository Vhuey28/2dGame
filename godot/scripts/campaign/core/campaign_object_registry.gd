class_name CampaignObjectRegistry
extends RefCounted
## Owns every persistent campaign object and its stable StringName ID.

var heroes: Dictionary = {}
var clans: Dictionary = {}
var kingdoms: Dictionary = {}
var settlements: Dictionary = {}
var background_cohorts: Dictionary = {}
var parties: Dictionary = {}
var armies: Dictionary = {}
var wars: Dictionary = {}
var kingdom_decisions: Dictionary = {}

var _counters: Dictionary = {}


func clear() -> void:
	heroes.clear()
	clans.clear()
	kingdoms.clear()
	settlements.clear()
	background_cohorts.clear()
	parties.clear()
	armies.clear()
	wars.clear()
	kingdom_decisions.clear()
	_counters.clear()


func new_id(prefix: String) -> StringName:
	var count := int(_counters.get(prefix, 0)) + 1
	_counters[prefix] = count
	return StringName("%s_%04d" % [prefix, count])


func add_hero(hero: CampaignHero) -> CampaignHero:
	heroes[hero.id] = hero
	return hero


func add_clan(clan: CampaignClan) -> CampaignClan:
	clans[clan.id] = clan
	return clan


func add_kingdom(kingdom: CampaignKingdom) -> CampaignKingdom:
	kingdoms[kingdom.id] = kingdom
	return kingdom


func add_settlement(settlement: CampaignSettlement) -> CampaignSettlement:
	settlements[settlement.id] = settlement
	return settlement


func add_background_cohort(cohort: CampaignBackgroundCohort) -> CampaignBackgroundCohort:
	background_cohorts[cohort.id] = cohort
	return cohort


func add_party(party: CampaignMobileParty) -> CampaignMobileParty:
	parties[party.id] = party
	return party


func add_army(army: CampaignArmy) -> CampaignArmy:
	armies[army.id] = army
	return army


func add_war(war: CampaignWarState) -> CampaignWarState:
	wars[war.id] = war
	return war


func add_kingdom_decision(decision: CampaignKingdomDecision) -> CampaignKingdomDecision:
	kingdom_decisions[decision.id] = decision
	return decision


func get_hero(id: StringName) -> CampaignHero:
	var value: Variant = heroes.get(id)
	return value as CampaignHero


func get_clan(id: StringName) -> CampaignClan:
	var value: Variant = clans.get(id)
	return value as CampaignClan


func get_kingdom(id: StringName) -> CampaignKingdom:
	var value: Variant = kingdoms.get(id)
	return value as CampaignKingdom


func get_settlement(id: StringName) -> CampaignSettlement:
	var value: Variant = settlements.get(id)
	return value as CampaignSettlement


func get_background_cohort(id: StringName) -> CampaignBackgroundCohort:
	var value: Variant = background_cohorts.get(id)
	return value as CampaignBackgroundCohort


func get_party(id: StringName) -> CampaignMobileParty:
	var value: Variant = parties.get(id)
	return value as CampaignMobileParty


func get_army(id: StringName) -> CampaignArmy:
	var value: Variant = armies.get(id)
	return value as CampaignArmy


func get_war(faction_a: StringName, faction_b: StringName) -> CampaignWarState:
	var value: Variant = wars.get(CampaignWarState.make_id(faction_a, faction_b))
	return value as CampaignWarState


func get_kingdom_decision(id: StringName) -> CampaignKingdomDecision:
	var value: Variant = kingdom_decisions.get(id)
	return value as CampaignKingdomDecision


func armies_for_kingdom(kingdom_id: StringName) -> Array:
	var result: Array = []
	for raw_army in armies.values():
		var army: CampaignArmy = raw_army
		if army.kingdom == kingdom_id:
			result.append(army)
	return result


func remove_army(id: StringName) -> void:
	armies.erase(id)


func remove_hero(id: StringName) -> void:
	heroes.erase(id)


func hero_count() -> int:
	return heroes.size()


func background_population() -> int:
	var total := 0
	for raw_cohort in background_cohorts.values():
		var cohort: CampaignBackgroundCohort = raw_cohort
		total += cohort.count
	return total


func named_population() -> int:
	return heroes.size()


func total_population() -> int:
	return named_population() + background_population()


func heroes_in_settlement(settlement_id: StringName) -> Array:
	var result: Array = []
	for raw_hero in heroes.values():
		var hero: CampaignHero = raw_hero
		if hero.settlement_id == settlement_id:
			result.append(hero)
	return result


func clans_for_kingdom(kingdom_id: StringName) -> Array:
	var result: Array = []
	for raw_clan in clans.values():
		var clan: CampaignClan = raw_clan
		if clan.kingdom_id == kingdom_id:
			result.append(clan)
	return result


func settlements_for_kingdom(kingdom_id: StringName) -> Array:
	var result: Array = []
	for raw_settlement in settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement.kingdom_id == kingdom_id:
			result.append(settlement)
	return result


func to_dict() -> Dictionary:
	return {
		"counters": _counters.duplicate(true),
		"heroes": _objects_to_array(heroes),
		"clans": _objects_to_array(clans),
		"kingdoms": _objects_to_array(kingdoms),
		"settlements": _objects_to_array(settlements),
		"background_cohorts": _objects_to_array(background_cohorts),
		"parties": _objects_to_array(parties),
		"armies": _objects_to_array(armies),
		"wars": _objects_to_array(wars),
		"kingdom_decisions": _objects_to_array(kingdom_decisions),
	}


func from_dict(data: Dictionary) -> void:
	clear()
	var raw_counters: Variant = data.get("counters", {})
	if raw_counters is Dictionary:
		for key in raw_counters:
			_counters[String(key)] = int((raw_counters as Dictionary)[key])

	_load_heroes(data.get("heroes", []))
	_load_clans(data.get("clans", []))
	_load_kingdoms(data.get("kingdoms", []))
	_load_settlements(data.get("settlements", []))
	_load_background_cohorts(data.get("background_cohorts", []))
	_load_parties(data.get("parties", []))
	_load_armies(data.get("armies", []))
	_load_wars(data.get("wars", []))
	_load_kingdom_decisions(data.get("kingdom_decisions", []))


func _objects_to_array(source: Dictionary) -> Array:
	var result: Array = []
	var keys: Array = source.keys()
	keys.sort()
	for key in keys:
		var value: Variant = source[key]
		if value is Dictionary:
			result.append((value as Dictionary).duplicate(true))
		elif value != null and value.has_method("to_dict"):
			result.append(value.to_dict())
	return result


func _load_heroes(raw: Variant) -> void:
	if not (raw is Array):
		return
	for raw_item in raw:
		if raw_item is Dictionary:
			var hero := CampaignHero.from_dict(raw_item)
			heroes[hero.id] = hero


func _load_clans(raw: Variant) -> void:
	if not (raw is Array):
		return
	for raw_item in raw:
		if raw_item is Dictionary:
			var clan := CampaignClan.from_dict(raw_item)
			clans[clan.id] = clan


func _load_kingdoms(raw: Variant) -> void:
	if not (raw is Array):
		return
	for raw_item in raw:
		if raw_item is Dictionary:
			var kingdom := CampaignKingdom.from_dict(raw_item)
			kingdoms[kingdom.id] = kingdom


func _load_settlements(raw: Variant) -> void:
	if not (raw is Array):
		return
	for raw_item in raw:
		if raw_item is Dictionary:
			var settlement := CampaignSettlement.from_dict(raw_item)
			settlements[settlement.id] = settlement


func _load_background_cohorts(raw: Variant) -> void:
	if not (raw is Array):
		return
	for raw_item in raw:
		if raw_item is Dictionary:
			var cohort := CampaignBackgroundCohort.from_dict(raw_item)
			background_cohorts[cohort.id] = cohort


func _load_parties(raw: Variant) -> void:
	if not (raw is Array):
		return
	for raw_item in raw:
		if raw_item is Dictionary:
			var party := CampaignMobileParty.from_dict(raw_item)
			parties[party.id] = party


func _load_untyped(raw: Variant, target: Dictionary) -> void:
	# Kept for forward-compatible payloads that have no typed model yet.
	if not (raw is Array):
		return
	for raw_item in raw:
		if raw_item is Dictionary:
			var item: Dictionary = raw_item
			var id := StringName(String(item.get("id", "")))
			if id != &"":
				target[id] = item.duplicate(true)


func _load_armies(raw: Variant) -> void:
	if not (raw is Array):
		return
	for raw_item in raw:
		if raw_item is Dictionary:
			var army := CampaignArmy.from_dict(raw_item)
			if army.id != &"":
				armies[army.id] = army


func _load_wars(raw: Variant) -> void:
	if not (raw is Array):
		return
	for raw_item in raw:
		if raw_item is Dictionary:
			var war := CampaignWarState.from_dict(raw_item)
			if war.id != &"":
				wars[war.id] = war


func _load_kingdom_decisions(raw: Variant) -> void:
	if not (raw is Array):
		return
	for raw_item in raw:
		if raw_item is Dictionary:
			var decision := CampaignKingdomDecision.from_dict(raw_item)
			if decision.id != &"":
				kingdom_decisions[decision.id] = decision

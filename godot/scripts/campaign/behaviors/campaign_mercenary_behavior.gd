class_name CampaignMercenaryBehavior
extends CampaignBehavior
## Mercenary minor factions: clans that hire out their armies to kingdoms at war.
##
## Mercenary clans offer services. Kingdoms at war hire them when they're losing
## or short on manpower. Contract: kingdom pays gold_per_influence each day based
## on influence the mercenary clan earns. Contracts expire or end at peace;
## mercenaries leave if unpaid or if their employer is collapsing.

const MERCENARY_CONTRACT_BASE_PAY := 100      # Base gold per influence per day
const MERCENARY_HIRE_THRESHOLD := 0.4         # War desire threshold to consider hiring
const MERCENARY_LEAVE_THRESHOLD := 0.3        # War desire threshold to consider leaving
const MERCENARY_CONTRACT_MIN_DAYS := 30
const MERCENARY_CONTRACT_MAX_DAYS := 90

var campaign: Campaign
var enabled: bool = true

func _init() -> void:
	super(&"mercenary")
	enabled = true


func register_events(events: CampaignEvents) -> void:
	events.daily_tick.connect(_on_daily_tick)
	events.war_declared.connect(_on_war_declared)
	events.war_ended.connect(_on_war_ended)


func on_campaign_start() -> void:
	campaign = get_campaign()


func on_campaign_loaded() -> void:
	campaign = get_campaign()


func set_enabled(value: bool) -> void:
	enabled = value


func _on_daily_tick(day_index: int) -> void:
	if campaign == null or not enabled:
		return
	_process_mercenary_contracts(day_index)
	_maybe_hire_mercenaries(day_index)


func _on_war_declared(faction_a, faction_b) -> void:
	# When war starts, evaluate if kingdoms should hire mercenaries
	if campaign == null:
		return
	_maybe_hire_mercenaries_for_war(faction_a, faction_b)


func _on_war_ended(faction_a, faction_b, tribute_from, tribute_gold_per_day) -> void:
	# End mercenary contracts between these factions
	if campaign == null:
		return
	_end_mercenary_contracts_between(faction_a, faction_b)


func _process_mercenary_contracts(day_index: int) -> void:
	if campaign == null:
		return
	
	var rng := campaign.rng.stream(&"mercenary")
	
	for raw_clan in campaign.registry.clans.values():
		var clan: CampaignClan = raw_clan
		if clan == null or not clan.is_mercenary:
			continue
		
		# Check if clan has an active contract
		if clan.mercenary_contract == null or clan.mercenary_contract.is_empty():
			continue
		
		var contract: Dictionary = clan.mercenary_contract
		var employer_kingdom_id: StringName = StringName(String(contract.get("kingdom", "")))
		var gold_per_influence: float = float(contract.get("gold_per_influence", MERCENARY_CONTRACT_BASE_PAY))
		var end_day: int = int(contract.get("end_day", 0))
		
		# Check if contract expired
		if day_index >= end_day:
			_end_mercenary_contract(clan, "expired")
			continue
		
		# Check if employer kingdom still exists and is at war
		var employer_kingdom := campaign.get_kingdom(employer_kingdom_id)
		if employer_kingdom == null or employer_kingdom.is_eliminated:
			_end_mercenary_contract(clan, "employer_destroyed")
			continue
		
		# Check if employer is still at war (contract ends at peace)
		var still_at_war := false
		for raw_war in campaign.registry.wars.values():
			var war: CampaignWarState = raw_war
			if war.state == "WAR" and (war.faction_a == employer_kingdom_id or war.faction_b == employer_kingdom_id):
				still_at_war = true
				break
		
		if not still_at_war:
			_end_mercenary_contract(clan, "peace")
			continue
		
		# Pay daily wages: influence earned * gold_per_influence
		# Mercenary clans earn influence from battles while contracted
		var daily_pay := clan.daily_influence_earned * gold_per_influence
		if daily_pay > 0:
			employer_kingdom.gold = max(0, employer_kingdom.gold - int(daily_pay))
			clan.gold += int(daily_pay)
		
		# Check if employer can't pay
		if employer_kingdom.gold < int(daily_pay) * 7:  # Can't pay for a week
			if rng.randf() < 0.1:  # 10% chance per day to leave if unpaid
				_end_mercenary_contract(clan, "unpaid")
				continue
		
		# Check if employer is losing badly (war fatigue)
		var war_fatigue := _get_war_fatigue(employer_kingdom_id)
		if war_fatigue > 0.7 and rng.randf() < 0.05:
			_end_mercenary_contract(clan, "employer_losing")
			continue


func _maybe_hire_mercenaries(day_index: int) -> void:
	if campaign == null:
		return
	
	var rng := campaign.rng.stream(&"mercenary")
	
	# Check each kingdom at war
	for raw_kingdom in campaign.registry.kingdoms.values():
		var kingdom: CampaignKingdom = raw_kingdom
		if kingdom == null or kingdom.is_eliminated:
			continue
		
		# Count active wars
		var war_count := 0
		for raw_war in campaign.registry.wars.values():
			var war: CampaignWarState = raw_war
			if war.state == "WAR" and (war.faction_a == kingdom.id or war.faction_b == kingdom.id):
				war_count += 1
		
		if war_count == 0:
			continue
		
		# Check if kingdom is losing (low war score average)
		var avg_war_score := _get_average_war_score(kingdom.id)
		if avg_war_score < 0.4:  # Losing
			_try_hire_mercenaries(kingdom, rng)


func _maybe_hire_mercenaries_for_war(faction_a, faction_b) -> void:
	if campaign == null:
		return
	
	var rng := campaign.rng.stream(&"mercenary")
	
	for faction_id in [faction_a, faction_b]:
		var kingdom := campaign.get_kingdom(faction_id)
		if kingdom != null and not kingdom.is_eliminated:
			_try_hire_mercenaries(kingdom, rng)


func _try_hire_mercenaries(kingdom: CampaignKingdom, rng: RandomNumberGenerator) -> void:
	if campaign == null:
		return
	
	# Find available mercenary clans (not already hired by this kingdom)
	var available_mercs: Array = []
	for raw_clan in campaign.registry.clans.values():
		var clan: CampaignClan = raw_clan
		if clan == null or not clan.is_mercenary:
			continue
		if clan.mercenary_contract != null and not clan.mercenary_contract.is_empty():
			var current_employer := StringName(String(clan.mercenary_contract.get("kingdom", "")))
			if current_employer == kingdom.id:
				continue  # Already hired
		available_mercs.append(clan)
	
	if available_mercs.is_empty():
		return
	
	# Hire up to 2 mercenary clans
	var to_hire: int = min(2, available_mercs.size())
	for i in range(to_hire):
		var merc_clan: CampaignClan = available_mercs[rng.randi_range(0, available_mercs.size() - 1)]
		available_mercs.erase(merc_clan)
		
		# Calculate pay based on clan tier and kingdom wealth
		var gold_per_influence: float = MERCENARY_CONTRACT_BASE_PAY + merc_clan.tier * 50
		var contract_days: int = rng.randi_range(MERCENARY_CONTRACT_MIN_DAYS, MERCENARY_CONTRACT_MAX_DAYS)
		
		_establish_mercenary_contract(merc_clan, kingdom, gold_per_influence, contract_days)


func _establish_mercenary_contract(clan: CampaignClan, kingdom: CampaignKingdom, gold_per_influence: float, contract_days: int) -> void:
	if campaign == null:
		return
	
	var day_index := campaign.clock.day_index()
	clan.mercenary_contract = {
		"kingdom": String(kingdom.id),
		"gold_per_influence": gold_per_influence,
		"start_day": day_index,
		"end_day": day_index + contract_days,
	}
	clan.kingdom_id = kingdom.id
	
	# Move mercenary parties toward employer's territory
	_move_mercenary_parties_to_employer(clan, kingdom)
	
	if campaign.events != null:
		campaign.events.chronicle_entry.emit({
			"day": day_index,
			"type": "mercenary_hired",
			"actors": [String(clan.id)],
			"location": String(kingdom.id),
			"text_key": "mercenary_hired",
			"params": {"clan": clan.name, "kingdom": kingdom.name, "pay": gold_per_influence, "days": contract_days},
		})


func _move_mercenary_parties_to_employer(clan: CampaignClan, kingdom: CampaignKingdom) -> void:
	if campaign == null or campaign.movement == null:
		return
	
	# Find a settlement owned by the kingdom
	var target_settlement: CampaignSettlement = null
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement != null and settlement.kingdom_id == kingdom.id and settlement.kind == "TOWN":
			target_settlement = settlement
			break
	
	if target_settlement == null:
		return
	
	for raw_party in campaign.registry.parties.values():
		var party: CampaignMobileParty = raw_party
		if party != null and party.owner_clan_id == clan.id and party.party_kind == CampaignMobileParty.KIND_LORD:
			campaign.movement.order_party_to_settlement(party.id, target_settlement.id)


func _end_mercenary_contract(clan: CampaignClan, reason: String) -> void:
	if campaign == null:
		return
	
	var old_kingdom_id: StringName = &""
	if clan.mercenary_contract != null and not clan.mercenary_contract.is_empty():
		old_kingdom_id = StringName(String(clan.mercenary_contract.get("kingdom", "")))
	
	clan.mercenary_contract = {}
	clan.kingdom_id = &""
	
	if campaign.events != null:
		campaign.events.chronicle_entry.emit({
			"day": campaign.clock.day_index(),
			"type": "mercenary_contract_ended",
			"actors": [String(clan.id)],
			"location": String(old_kingdom_id),
			"text_key": "mercenary_contract_ended",
			"params": {"clan": clan.name, "reason": reason},
		})


func _end_mercenary_contracts_between(faction_a, faction_b) -> void:
	if campaign == null:
		return
	
	for raw_clan in campaign.registry.clans.values():
		var clan: CampaignClan = raw_clan
		if clan == null or not clan.is_mercenary:
			continue
		if clan.mercenary_contract != null and not clan.mercenary_contract.is_empty():
			var employer := StringName(String(clan.mercenary_contract.get("kingdom", "")))
			if employer == faction_a or employer == faction_b:
				_end_mercenary_contract(clan, "peace")


func _get_war_fatigue(kingdom_id: StringName) -> float:
	if campaign == null:
		return 0.0
	
	var total_fatigue: float = 0.0
	var war_count: int = 0
	
	for raw_war in campaign.registry.wars.values():
		var war: CampaignWarState = raw_war
		if war.state == "WAR" and (war.faction_a == kingdom_id or war.faction_b == kingdom_id):
			# Fatigue from duration, casualties, fiefs lost
			var duration_days: int = campaign.clock.day_index() - war.since_day
			var fatigue: float = min(1.0, duration_days / 365.0)  # Max fatigue after a year
			fatigue += war.casualties_a + war.casualties_b * 0.001
			fatigue += war.fiefs_lost_a + war.fiefs_lost_b * 0.1
			total_fatigue += fatigue
			war_count += 1
	
	return total_fatigue / war_count if war_count > 0 else 0.0


func _get_average_war_score(kingdom_id: StringName) -> float:
	if campaign == null:
		return 1.0
	
	var total_score: float = 0.0
	var war_count: int = 0
	
	for raw_war in campaign.registry.wars.values():
		var war: CampaignWarState = raw_war
		if war.state == "WAR" and (war.faction_a == kingdom_id or war.faction_b == kingdom_id):
			var is_a := war.faction_a == kingdom_id
			var score := war.war_score_a if is_a else war.war_score_b
			var max_score := war.war_score_a + war.war_score_b
			if max_score > 0:
				total_score += score / max_score
			war_count += 1
	
	return total_score / war_count if war_count > 0 else 1.0


func save_data() -> Dictionary:
	return {
		"enabled": enabled,
	}


func load_data(data: Dictionary) -> void:
	enabled = bool(data.get("enabled", true))
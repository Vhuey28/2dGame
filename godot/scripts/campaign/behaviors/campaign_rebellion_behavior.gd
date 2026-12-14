class_name CampaignRebellionBehavior
extends CampaignBehavior
## Rebellion system: settlements with low loyalty can rebel.
##
## When a town/castle's loyalty drops below 25, rebellion chance rises.
## On trigger: militia rises against garrison (auto-resolve).
## If rebels win: settlement becomes owned by a new rebel clan of the settlement's culture.

const LOYALTY_THRESHOLD := 25
const BASE_REBELLION_CHANCE := 0.005
const LOYALTY_FACTOR := 0.002
const GARRISON_FACTOR := 0.01

var campaign: Campaign
var enabled: bool = false

func _init() -> void:
	super(&"rebellion")
	enabled = false


func register_events(events: CampaignEvents) -> void:
	events.daily_tick.connect(_on_daily_tick)


func on_campaign_start() -> void:
	campaign = get_campaign()


func on_campaign_loaded() -> void:
	campaign = get_campaign()


func set_enabled(value: bool) -> void:
	enabled = value


func _on_daily_tick(_day_index: int) -> void:
	if campaign == null or not enabled:
		return
	_check_rebellions()


func _check_rebellions() -> void:
	if campaign == null:
		return
	
	var rng := campaign.rng.stream(&"rebellion")
	
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement == null or settlement.is_hideout:
			continue
		if settlement.kind != "TOWN" and settlement.kind != "CASTLE":
			continue
		if settlement.loyalty >= LOYALTY_THRESHOLD:
			continue
		if settlement.is_rebelling:
			continue
		
		# Calculate rebellion chance
		var loyalty_deficit := LOYALTY_THRESHOLD - settlement.loyalty
		var chance := BASE_REBELLION_CHANCE + loyalty_deficit * LOYALTY_FACTOR
		
		# Garrison reduces chance
		var garrison_strength := settlement.garrison + settlement.militia
		chance *= max(0.1, 1.0 - garrison_strength * GARRISON_FACTOR)
		
		chance = clampf(chance, 0.0, 0.1)
		
		if rng.randf() < chance:
			_start_rebellion(settlement, rng)


func _start_rebellion(settlement: CampaignSettlement, rng: RandomNumberGenerator) -> void:
	if campaign == null:
		return
	
	settlement.is_rebelling = true
	
	# Create rebel clan
	var rebel_clan := _create_rebel_clan(settlement, rng)
	if rebel_clan == null:
		settlement.is_rebelling = false
		return
	
	# Create rebel party from militia + some garrison defectors
	var rebel_party := _create_rebel_party(settlement, rebel_clan, rng)
	if rebel_party == null:
		settlement.is_rebelling = false
		return
	
	# Defending party (garrison)
	var garrison_party := _create_garrison_party(settlement)
	if garrison_party == null:
		# No garrison - rebels win automatically
		_resolve_rebellion_victory(settlement, rebel_clan, rebel_party)
		return
	
	# Create encounter between rebels and garrison
	var event := CampaignMapEvent.new(campaign.registry.new_id("event"))
	event.event_type = CampaignMapEvent.TYPE_ENCOUNTER
	event.attacker_parties = [rebel_party.id]
	event.defender_parties = [garrison_party.id]
	event.location = settlement.position
	event.state = CampaignMapEvent.STATE_JOINING
	event.attacker_faction = rebel_clan.id
	event.defender_faction = settlement.owner_clan_id
	event.created_day = campaign.clock.day_index()
	
	# Add to encounter behavior
	if campaign.encounter != null:
		campaign.encounter.map_events[String(event.id)] = event
	
	# Schedule resolution
	# The encounter system will auto-resolve this
	
	if campaign.events != null:
		campaign.events.chronicle_entry.emit({
			"day": campaign.clock.day_index(),
			"type": "rebellion_started",
			"actors": [String(rebel_clan.id)],
			"location": String(settlement.id),
			"text_key": "rebellion_started",
			"params": {"settlement": settlement.name, "rebel_clan": rebel_clan.name},
		})
		campaign.events.rebellion_started.emit(settlement.id)


func _create_rebel_clan(settlement: CampaignSettlement, rng: RandomNumberGenerator) -> CampaignClan:
	if campaign == null:
		return null
	
	var clan := CampaignClan.new(campaign.registry.new_id("clan"), "%s Rebels" % settlement.name)
	clan.culture = settlement.culture
	clan.kingdom_id = &""  # Independent
	clan.tier = 1
	clan.renown = 50
	clan.influence = 10.0
	clan.gold = 1000
	clan.is_minor_faction = false
	clan.is_rebel_clan = true
	
	# Create clan leader from a notable or new hero
	var leader := _create_rebel_leader(settlement, rng)
	if leader != null:
		clan.leader_id = leader.id
		clan.member_ids.append(leader.id)
		leader.clan_id = clan.id
		leader.is_lord = true
		leader.title = "Rebel Leader"
	
	campaign.registry.add_clan(clan)
	return clan


func _create_rebel_leader(settlement: CampaignSettlement, rng: RandomNumberGenerator) -> CampaignHero:
	if campaign == null:
		return null
	
	# Try to find a notable in the settlement to become leader
	var notable := _find_notable_in_settlement(settlement)
	if notable != null:
		notable.is_lord = true
		notable.title = "Rebel Leader"
		notable.occupation = "LORD"
		notable.is_notable = false
		return notable
	
	# Create new hero
	var leader := CampaignHero.new(campaign.registry.new_id("hero"), "%s the Rebel" % settlement.name)
	leader.culture = settlement.culture
	leader.gender = "MALE" if rng.randf() < 0.5 else "FEMALE"
	leader.birth_day = campaign.clock.day_index() - rng.randi_range(18 * 365, 50 * 365)  # Age 18-50
	leader.is_lord = true
	leader.title = "Rebel Leader"
	leader.occupation = "LORD"
	leader.traits = {
		"honor": rng.randi_range(-1, 1),
		"mercy": rng.randi_range(-1, 1),
		"valor": rng.randi_range(0, 2),
		"calculating": rng.randi_range(-1, 1),
		"generosity": rng.randi_range(-1, 1),
	}
	leader.skills = {
		"leadership": rng.randi_range(2, 5),
		"tactics": rng.randi_range(2, 5),
		"steward": rng.randi_range(1, 3),
		"trade": rng.randi_range(1, 3),
		"scouting": rng.randi_range(1, 3),
		"riding": rng.randi_range(1, 3),
		"combat": rng.randi_range(3, 6),
		"guile": rng.randi_range(1, 3),
		"lore": rng.randi_range(0, 2),
		"craft": rng.randi_range(0, 2),
		"survival": rng.randi_range(1, 3),
	}
	
	campaign.registry.add_hero(leader)
	return leader


func _find_notable_in_settlement(settlement: CampaignSettlement) -> CampaignHero:
	if campaign == null:
		return null
	
	# Look for notable heroes in the settlement
	for raw_hero in campaign.registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if hero == null or not hero.is_alive:
			continue
		if hero.settlement_id == settlement.id and hero.is_notable:
			return hero
	
	return null


func _create_rebel_party(settlement: CampaignSettlement, clan: CampaignClan, rng: RandomNumberGenerator) -> CampaignMobileParty:
	if campaign == null:
		return null
	
	var party := CampaignMobileParty.new(campaign.registry.new_id("party"))
	party.name = "%s Rebels" % settlement.name
	party.party_kind = CampaignMobileParty.KIND_REBEL
	party.owner_clan_id = clan.id
	party.leader_hero_id = clan.leader_id
	party.home_settlement_id = settlement.id
	party.current_settlement_id = settlement.id
	party.position = settlement.position
	party.target_position = settlement.position
	party.gold = 0
	party.morale = 70
	party.is_active = true
	
	# Troops: militia + some garrison defectors
	var militia_count := settlement.militia
	var defectors := settlement.garrison / 3
	
	# Add militia troops (use culture's base troops)
	var militia_troop := campaign.catalog.get_troop(settlement.culture + "_militia")
	var base_troop_id: StringName = militia_troop.id if militia_troop != null else &""
	if base_troop_id == &"":
		var recruit_troop := campaign.catalog.get_troop(settlement.culture + "_recruit")
		base_troop_id = recruit_troop.id if recruit_troop != null else &""
	if base_troop_id != &"":
		party.troops.add(base_troop_id, militia_count + defectors)
	
	campaign.registry.add_party(party)
	return party


func _create_garrison_party(settlement: CampaignSettlement) -> CampaignMobileParty:
	if campaign == null:
		return null
	
	if settlement.garrison <= 0 and settlement.militia <= 0:
		return null
	
	var party := CampaignMobileParty.new(campaign.registry.new_id("party"))
	party.name = "%s Garrison" % settlement.name
	party.party_kind = CampaignMobileParty.KIND_GARRISON
	party.owner_clan_id = settlement.owner_clan_id
	party.home_settlement_id = settlement.id
	party.current_settlement_id = settlement.id
	party.position = settlement.position
	party.target_position = settlement.position
	party.gold = 0
	party.morale = 50
	party.is_active = true
	
	# Add garrison troops
	var garrison_troop := campaign.catalog.get_troop(settlement.culture + "_garrison")
	var base_troop_id: StringName = garrison_troop.id if garrison_troop != null else &""
	if base_troop_id == &"":
		var recruit_troop := campaign.catalog.get_troop(settlement.culture + "_recruit")
		base_troop_id = recruit_troop.id if recruit_troop != null else &""
	if base_troop_id != &"":
		party.troops.add(base_troop_id, settlement.garrison + settlement.militia)
	
	campaign.registry.add_party(party)
	return party


func _resolve_rebellion_victory(settlement: CampaignSettlement, rebel_clan: CampaignClan, rebel_party: CampaignMobileParty) -> void:
	if campaign == null:
		return
	
	# Rebels win - settlement changes ownership
	var old_owner_clan := campaign.get_clan(settlement.owner_clan_id)
	settlement.owner_clan_id = rebel_clan.id
	settlement.kingdom_id = &""  # Independent initially
	settlement.is_rebelling = false
	settlement.loyalty = 30  # Low but not critical
	settlement.security = 20
	
	# Apply rebellion penalties
	settlement.prosperity *= 0.7
	settlement.garrison = 0
	settlement.militia = 0
	
	# Move rebel party into settlement
	if rebel_party != null:
		rebel_party.current_settlement_id = settlement.id
		rebel_party.position = settlement.position
	
	if campaign.events != null:
		campaign.events.rebellion_ended.emit(settlement.id, true)
		campaign.events.settlement_owner_changed.emit(settlement.id, old_owner_clan.id if old_owner_clan != null else &"", rebel_clan.id, "rebellion")
		campaign.events.chronicle_entry.emit({
			"day": campaign.clock.day_index(),
			"type": "rebellion_victory",
			"actors": [String(rebel_clan.id)],
			"location": String(settlement.id),
			"text_key": "rebellion_victory",
			"params": {"settlement": settlement.name, "rebel_clan": rebel_clan.name},
		})


func save_data() -> Dictionary:
	return {
		"enabled": enabled,
	}


func load_data(data: Dictionary) -> void:
	enabled = bool(data.get("enabled", true))
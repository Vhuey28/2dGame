class_name CampaignPrisonerBehavior
extends CampaignBehavior
## Prisoner management: escape, ransom, release at peace, recruitment.
##
## Handles lord prisoners (escape chance, ransom) and regular troop prisoners
## (sell at towns, recruit over time).

const ESCAPE_BASE_CHANCE_PARTY := 0.05    # 5% per day in a party
const ESCAPE_BASE_CHANCE_SETTLEMENT := 0.02  # 2% per day in settlement dungeon
const ESCAPE_SECURITY_FACTOR := 0.0015     # Security reduces escape chance
const RANSOM_BASE := 500                   # Base ransom gold
const RANSOM_PER_TIER := 300               # Additional per clan tier
const RANSOM_PER_RENOWN := 2               # Additional per renown point
const RECRUIT_PRISONER_CHANCE := 0.01      # 1% chance per prisoner per day to be recruitable
const RECRUIT_COST_FACTOR := 0.5           # Recruiting a prisoner costs 50% of recruit_cost

var campaign: Campaign
var enabled: bool = true

func _init() -> void:
	super(&"prisoner")


func register_events(events: CampaignEvents) -> void:
	events.daily_tick.connect(_on_daily_tick)
	events.war_ended.connect(_on_war_ended)
	events.hero_died.connect(_on_hero_died)


func on_campaign_start() -> void:
	campaign = get_campaign()


func on_campaign_loaded() -> void:
	campaign = get_campaign()


func _on_daily_tick(_day_index: int) -> void:
	if campaign == null:
		return
	_process_prisoner_escapes()
	_process_prisoner_ransom()
	_process_troop_prisoner_recruitment()
	_process_prisoner_execution()


func _on_war_ended(faction_a, faction_b, tribute_from, tribute_gold_per_day) -> void:
	# Release all lords held between the two kingdoms
	_release_prisoners_between_factions(faction_a, faction_b)


func _on_hero_died(hero_id: StringName, _cause: String) -> void:
	# Remove dead hero from any prisoner lists
	_remove_hero_from_prisoners(hero_id)


func _process_prisoner_escapes() -> void:
	if campaign == null:
		return
	var rng := campaign.rng.stream(&"prisoner")
	
	# Check heroes who are prisoners
	for raw_hero in campaign.registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if hero == null or hero.is_alive == false:
			continue
		if hero.location_state != "PRISONER" or hero.captor == &"":
			continue
		
		var escape_chance := _calculate_escape_chance(hero)
		if rng.randf() < escape_chance:
			_hero_escapes(hero, rng)


func _calculate_escape_chance(hero: CampaignHero) -> float:
	var base_chance := ESCAPE_BASE_CHANCE_PARTY
	
	# Check if captor is a party or settlement
	var captor_party := campaign.get_party(hero.captor)
	if captor_party != null:
		# In a party - base 5%
		base_chance = ESCAPE_BASE_CHANCE_PARTY
	else:
		var captor_settlement := campaign.get_settlement(hero.captor)
		if captor_settlement != null:
			# In settlement dungeon - base 2%, modified by security
			base_chance = ESCAPE_BASE_CHANCE_SETTLEMENT * (1.0 - captor_settlement.security * ESCAPE_SECURITY_FACTOR)
	
	# Hero traits affect escape chance
	var cunning_bonus: float = hero.skills.get("guile", 0) * 0.001
	var valor_penalty: float = hero.traits.get("valor", 0) * 0.0005
	
	return clampf(base_chance + cunning_bonus - valor_penalty, 0.001, 0.2)


func _hero_escapes(hero: CampaignHero, rng: RandomNumberGenerator) -> void:
	hero.location_state = "IN_SETTLEMENT"
	hero.captor = &""
	
	# Find a friendly settlement nearby
	var friendly_settlement := _find_friendly_settlement(hero)
	if friendly_settlement != null:
		hero.settlement_id = friendly_settlement.id
	else:
		# Default to home settlement or clan home
		var clan := campaign.get_clan(hero.clan_id)
		if clan != null and clan.home_settlement != &"":
			hero.settlement_id = clan.home_settlement
	
	if campaign.events != null:
		campaign.events.hero_escaped.emit(hero.id)
		campaign.events.chronicle_entry.emit({
			"day": campaign.clock.day_index(),
			"type": "escape",
			"actors": [String(hero.id)],
			"location": String(hero.settlement_id),
			"text_key": "hero_escaped",
			"params": {"hero": hero.name},
		})


func _find_friendly_settlement(hero: CampaignHero) -> CampaignSettlement:
	if campaign == null:
		return null
	var best_settlement: CampaignSettlement = null
	var best_dist := INF
	
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement == null or settlement.is_hideout:
			continue
		# Friendly if same kingdom or same clan
		if settlement.kingdom_id == hero.kingdom_id or settlement.owner_clan_id == hero.clan_id:
			var dist := settlement.position.distance_to(hero.position if hero.position != Vector2.ZERO else Vector2.ZERO)
			if dist < best_dist:
				best_dist = dist
				best_settlement = settlement
	
	return best_settlement


func _process_prisoner_ransom() -> void:
	if campaign == null:
		return
	
	var rng := campaign.rng.stream(&"ransom")
	
	# Check each lord prisoner for ransom offer
	for raw_hero in campaign.registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if hero == null or not hero.is_alive:
			continue
		if hero.location_state != "PRISONER" or hero.captor == &"":
			continue
		
		# Daily chance for ransom offer (increases over time)
		var days_captive: int = campaign.clock.day_index() - (hero.pregnancy_day if hero.pregnancy_day > 0 else campaign.clock.day_index())
		var ransom_chance: float = 0.005 + min(0.02, days_captive * 0.0005)
		
		if rng.randf() < ransom_chance:
			_attempt_ransom(hero)


func _attempt_ransom(hero: CampaignHero) -> void:
	if campaign == null:
		return
	
	var ransom_amount := _calculate_ransom(hero)
	var captor_party := campaign.get_party(hero.captor)
	var captor_settlement := campaign.get_settlement(hero.captor)
	
	var payer_clan: CampaignClan = campaign.get_clan(hero.clan_id)
	var captor_clan: CampaignClan = null
	var captor_hero: CampaignHero = null
	
	if captor_party != null:
		captor_clan = campaign.get_clan(captor_party.owner_clan_id)
		if captor_party.leader_hero_id != &"":
			captor_hero = campaign.get_hero(captor_party.leader_hero_id)
	elif captor_settlement != null:
		captor_clan = campaign.get_clan(captor_settlement.owner_clan_id)
	
	if payer_clan == null or captor_clan == null:
		return
	
	# Check if captor accepts ransom
	var accept: bool = false
	if captor_hero != null:
		# Hero captor decision based on traits
		var mercy: int = captor_hero.traits.get("mercy", 0)
		var calculating: int = captor_hero.traits.get("calculating", 0)
		var gold_need: bool = captor_clan.gold < captor_clan.daily_expense * 30
		accept = (mercy > 0) or (calculating > 0 and gold_need) or (captor_clan.gold < ransom_amount)
	else:
		# Clan-level decision
		accept = captor_clan.gold < ransom_amount * 2 or captor_clan.traits.get("mercy", 0) > 0
	
	if not accept:
		return
	
	# Check if payer can afford
	if payer_clan.gold < ransom_amount:
		return
	
	# Transfer gold and release
	payer_clan.gold -= ransom_amount
	captor_clan.gold += ransom_amount
	
	hero.location_state = "IN_SETTLEMENT"
	hero.captor = &""
	
	# Move to friendly settlement
	var friendly := _find_friendly_settlement(hero)
	if friendly != null:
		hero.settlement_id = friendly.id
	
	if campaign.events != null:
		campaign.events.hero_released.emit(hero.id, "ransom")
		campaign.events.chronicle_entry.emit({
			"day": campaign.clock.day_index(),
			"type": "ransom",
			"actors": [String(hero.id)],
			"location": String(hero.settlement_id),
			"text_key": "hero_ransomed",
			"params": {"hero": hero.name, "gold": ransom_amount},
		})


func _calculate_ransom(hero: CampaignHero) -> int:
	var clan: CampaignClan = campaign.get_clan(hero.clan_id)
	var tier_bonus: int = 0
	if clan != null:
		tier_bonus = clan.tier * RANSOM_PER_TIER
	var renown_bonus: int = hero.renown * RANSOM_PER_RENOWN
	return RANSOM_BASE + tier_bonus + renown_bonus


func _process_troop_prisoner_recruitment() -> void:
	if campaign == null:
		return
	
	var rng := campaign.rng.stream(&"prisoner")
	
	# Each party can recruit from their troop prisoners
	for raw_party in campaign.registry.parties.values():
		var party: CampaignMobileParty = raw_party
		if party == null or not party.is_active:
			continue
		if party.owner_clan_id == &"":
			continue
		
		var prisoners := party.prisoners
		if prisoners.total_count() <= 0:
			continue
		
		# Try to recruit prisoners
		for raw_entry in prisoners.entries:
			var entry: Dictionary = raw_entry
			var count := int(entry.get("count", 0))
			if count <= 0:
				continue
			
			var troop_id := StringName(String(entry.get("troop_type", "")))
			var recruited := 0
			
			for i in range(count):
				if rng.randf() < RECRUIT_PRISONER_CHANCE:
					recruited += 1
			
			if recruited > 0:
				# Remove from prisoners
				entry["count"] = count - recruited
				# Add to party troops (as wounded initially)
				party.troops.add(troop_id, recruited)
				# Mark recruited troops as wounded
				party.troops.wound(troop_id, recruited)
				
				# Pay recruitment cost
				var troop_type := campaign.catalog.get_troop(troop_id)
				var cost := int(float(troop_type.recruit_cost if troop_type != null else 20) * RECRUIT_COST_FACTOR * recruited)
				var clan := campaign.get_clan(party.owner_clan_id)
				if clan != null:
					clan.gold = max(0, clan.gold - cost)


func _release_prisoners_between_factions(faction_a, faction_b) -> void:
	if campaign == null:
		return
	
	for raw_hero in campaign.registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if hero == null or not hero.is_alive:
			continue
		if hero.location_state != "PRISONER" or hero.captor == &"":
			continue
		
		var captor_party := campaign.get_party(hero.captor)
		var captor_settlement := campaign.get_settlement(hero.captor)
		
		var captor_faction := &""
		if captor_party != null:
			if captor_party.kingdom_id != &"":
				captor_faction = captor_party.kingdom_id
			else:
				captor_faction = captor_party.owner_clan_id
		elif captor_settlement != null:
			if captor_settlement.kingdom_id != &"":
				captor_faction = captor_settlement.kingdom_id
			else:
				captor_faction = captor_settlement.owner_clan_id
		
		var hero_clan_kingdom_id := &""
		if hero.clan_id != &"":
			var hero_clan := campaign.get_clan(hero.clan_id)
			if hero_clan != null:
				hero_clan_kingdom_id = hero_clan.kingdom_id
		
		if (captor_faction == faction_a and (hero.kingdom_id == faction_b or hero_clan_kingdom_id == faction_b)) or \
		   (captor_faction == faction_b and (hero.kingdom_id == faction_a or hero_clan_kingdom_id == faction_a)):
			hero.location_state = "IN_SETTLEMENT"
			hero.captor = &""
			
			var friendly := _find_friendly_settlement(hero)
			if friendly != null:
				hero.settlement_id = friendly.id
			
			if campaign.events != null:
				campaign.events.hero_released.emit(hero.id, "peace")


func _remove_hero_from_prisoners(hero_id: StringName) -> void:
	# If a hero dies while captured, they're removed from captor's prisoner list automatically
	# The hero's location_state will be DEAD, so they won't be processed
	pass


func _process_prisoner_execution() -> void:
	if campaign == null:
		return
	
	var rng := campaign.rng.stream(&"prisoner")
	
	# Check each lord prisoner for execution
	for raw_hero in campaign.registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if hero == null or not hero.is_alive:
			continue
		if hero.location_state != "PRISONER" or hero.captor == &"":
			continue
		
		# Get captor
		var captor_party := campaign.get_party(hero.captor)
		var captor_settlement := campaign.get_settlement(hero.captor)
		
		var captor_hero: CampaignHero = null
		if captor_party != null and captor_party.leader_hero_id != &"":
			captor_hero = campaign.get_hero(captor_party.leader_hero_id)
		elif captor_settlement != null:
			# Settlement owner or governor
			var owner_clan := campaign.get_clan(captor_settlement.owner_clan_id)
			if owner_clan != null and owner_clan.leader_id != &"":
				captor_hero = campaign.get_hero(owner_clan.leader_id)
		
		if captor_hero == null:
			continue
		
		# Execution conditions: mercy <= -1 AND very low relation
		var mercy: int = captor_hero.traits.get("mercy", 0)
		if mercy > -1:
			continue
		
		# Check relation between captor and prisoner
		var relation := 0
		var rumor_behavior: CampaignRumorBehavior = campaign.get_behavior(&"rumor")
		if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
			var rt: CampaignRelationTable = rumor_behavior.get_relation_table()
			if captor_hero.clan_id != &"" and hero.clan_id != &"":
				relation = rt.get_relation(captor_hero.clan_id, hero.clan_id)
		
		if relation > -50:  # Very low relation required
			continue
		
		# Small daily chance for execution
		if rng.randf() > 0.001:
			continue
		
		# Execute the prisoner
		_execute_prisoner(hero, captor_hero)


func _execute_prisoner(prisoner: CampaignHero, executioner: CampaignHero) -> void:
	if campaign == null:
		return
	
	prisoner.is_alive = false
	prisoner.death_day = campaign.clock.day_index()
	prisoner.death_cause = "executed"
	prisoner.captor = &""
	
	# Relation penalties
	var rumor_behavior: CampaignRumorBehavior = campaign.get_behavior(&"rumor")
	if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
		var rt: CampaignRelationTable = rumor_behavior.get_relation_table()
		
		# Large penalty with victim's clan
		if prisoner.clan_id != &"":
			rt.change(executioner.clan_id, prisoner.clan_id, -30, "execution")
		
		# Penalty with honorable lords across the world
		for raw_hero in campaign.registry.heroes.values():
			var h: CampaignHero = raw_hero
			if h == null or not h.is_alive or h == executioner or h == prisoner:
				continue
			if h.traits.get("honor", 0) > 0:
				if h.clan_id != &"" and executioner.clan_id != &"":
					rt.change(executioner.clan_id, h.clan_id, -10, "execution_witness")
	
	if campaign.events != null:
		campaign.events.hero_died.emit(prisoner.id, "executed")
		campaign.events.chronicle_entry.emit({
			"day": campaign.clock.day_index(),
			"type": "execution",
			"actors": [String(prisoner.id), String(executioner.id)],
			"location": String(prisoner.settlement_id),
			"text_key": "hero_executed",
			"params": {"victim": prisoner.name, "executioner": executioner.name},
		})


func save_data() -> Dictionary:
	return {
		"enabled": enabled,
	}


func load_data(data: Dictionary) -> void:
	enabled = bool(data.get("enabled", true))
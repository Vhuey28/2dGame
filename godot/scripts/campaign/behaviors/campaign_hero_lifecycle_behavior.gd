class_name CampaignHeroLifecycleBehavior
extends CampaignBehavior
## A minimal lifecycle pass for adult transitions, marriage, pregnancy, and births.
##
## This intentionally stays bounded and deterministic: it does not try to model a
## full society simulator, but it does cover the Bannerlord-style lifecycle hooks
## the campaign spec expects to exist.

var campaign: Campaign
var enabled: bool = false
var _last_day_processed: int = -1
var _respawn_queue: Dictionary = {}  # hero_id -> {respawn_day, settlement_id}


# --- Public API ---

func on_lord_party_destroyed(hero_id: StringName, cause: String = "battle") -> void:
	"""Call when a lord's party is destroyed. Hero goes into respawn queue."""
	if campaign == null:
		campaign = get_campaign()
	if campaign == null:
		return
	
	var hero := campaign.get_hero(hero_id)
	if hero == null or not hero.is_alive:
		return
	
	# Hero becomes unassigned
	hero.party_id = &""
	hero.location_state = "IN_SETTLEMENT"
	
	# Determine respawn delay (2-5 days)
	var rng := campaign.rng.stream(&"lifecycle")
	var delay := rng.randi_range(2, 5)
	var respawn_day := campaign.clock.day_index() + delay
	
	# Find a friendly settlement for respawn
	var settlement_id := _find_respawn_settlement(hero)
	
	_respawn_queue[String(hero_id)] = {
		"respawn_day": respawn_day,
		"settlement_id": String(settlement_id) if settlement_id != &"" else "",
		"cause": cause,
	}
	
	if campaign.events != null:
		campaign.events.chronicle_entry.emit({
			"day": campaign.clock.day_index(),
			"type": "party_destroyed",
			"actors": [String(hero_id)],
			"location": String(settlement_id),
			"text_key": "party_destroyed",
			"params": {"hero": hero.name, "cause": cause, "respawn_day": respawn_day},
		})


func _find_respawn_settlement(hero: CampaignHero) -> StringName:
	# Prefer clan's home settlement, then any friendly settlement
	var clan := campaign.get_clan(hero.clan_id)
	if clan != null and clan.home_settlement_id != &"":
		return clan.home_settlement_id
	
	# Find nearest friendly settlement
	var best_id: StringName = &""
	var best_dist := INF
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement == null or settlement.is_hideout:
			continue
		if settlement.kingdom_id == hero.kingdom_id or settlement.owner_clan_id == hero.clan_id:
			var dist := settlement.position.distance_to(hero.position if hero.position != Vector2.ZERO else Vector2.ZERO)
			if dist < best_dist:
				best_dist = dist
				best_id = settlement.id
	
	return best_id


func _process_respawn_queue(day_index: int) -> void:
	if _respawn_queue.is_empty():
		return
	
	var to_remove := []
	for hero_id_str in _respawn_queue:
		var entry: Dictionary = _respawn_queue[hero_id_str]
		if entry.respawn_day <= day_index:
			_respawn_hero(StringName(hero_id_str), entry)
			to_remove.append(hero_id_str)
	
	for id in to_remove:
		_respawn_queue.erase(id)


func _respawn_hero(hero_id: StringName, entry: Dictionary) -> void:
	if campaign == null:
		return
	
	var hero := campaign.get_hero(hero_id)
	if hero == null or not hero.is_alive:
		return
	
	# Find settlement
	var settlement_id: StringName = StringName(String(entry.get("settlement_id", "")))
	var settlement: CampaignSettlement = campaign.get_settlement(settlement_id)
	if settlement == null:
		# Fallback
		settlement_id = _find_respawn_settlement(hero)
		settlement = campaign.get_settlement(settlement_id)
		if settlement == null:
			return
	
	# Create new party for hero
	var clan := campaign.get_clan(hero.clan_id)
	var party := _create_starter_party(hero, settlement, clan)
	if party == null:
		return
	
	hero.party_id = party.id
	hero.location_state = "IN_PARTY"
	hero.settlement_id = &""
	
	if campaign.events != null:
		campaign.events.chronicle_entry.emit({
			"day": campaign.clock.day_index(),
			"type": "party_raised",
			"actors": [String(hero_id)],
			"location": String(settlement_id),
			"text_key": "party_raised",
			"params": {"hero": hero.name, "party": party.name},
		})


func _create_starter_party(hero: CampaignHero, settlement: CampaignSettlement, clan: CampaignClan) -> CampaignMobileParty:
	if campaign == null or clan == null:
		return null
	
	# Check party limit
	var current_parties := 0
	for raw_party in campaign.registry.parties.values():
		var p: CampaignMobileParty = raw_party
		if p != null and p.owner_clan_id == clan.id and p.party_kind == CampaignMobileParty.KIND_LORD:
			current_parties += 1
	
	if current_parties >= clan.get_war_party_limit():
		return null  # No slot available
	
	# Create party
	var party := CampaignMobileParty.new(campaign.registry.new_id("party"))
	party.name = "%s's Party" % hero.name
	party.party_kind = CampaignMobileParty.KIND_LORD
	party.owner_clan_id = clan.id
	party.leader_hero_id = hero.id
	party.home_settlement_id = settlement.id
	party.current_settlement_id = settlement.id
	party.position = settlement.position
	party.target_position = settlement.position
	party.gold = 0  # Lords draw from clan
	party.morale = 50
	party.is_active = true
	
	# Add starter troops from settlement's recruit pool
	var budget := 200  # Gold budget for starter troops
	var rng := campaign.rng.stream(&"lifecycle")
	
	for troop_id in settlement.recruit_pool:
		var count: int = settlement.recruit_pool[troop_id]
		if count <= 0 or budget <= 0:
			continue
		var troop_type := campaign.catalog.get_troop(troop_id)
		if troop_type == null:
			continue
		var cost: int = troop_type.recruit_cost
		var max_affordable: int = budget / cost
		var take: int = min(count, max_affordable, rng.randi_range(3, 8))
		if take > 0:
			party.troops.add(troop_id, take)
			settlement.recruit_pool[troop_id] = count - take
			budget -= cost * take
	
	if party.troops.total_count() <= 0:
		# Add minimal troops if none recruited
		var base_troop := campaign.catalog.get_troop(settlement.culture + "_recruit")
		if base_troop != null:
			party.troops.add(base_troop.id, 5)
	
	campaign.registry.add_party(party)
	hero.party_id = party.id
	
	return party


func _init() -> void:
	super(&"hero_lifecycle")
	
	# Respawn configuration
	var respawn_delay_min: int = 2
	var respawn_delay_max: int = 5
	var starter_troop_budget: int = 200  # Gold budget for starter troops


func on_campaign_start() -> void:
	campaign = get_campaign()


func on_campaign_loaded() -> void:
	campaign = get_campaign()
	# Events already connected in add_behavior(), do not re-register


func register_events(events: CampaignEvents) -> void:
	events.daily_tick_hero.connect(_on_daily_tick_hero)
	events.daily_tick.connect(_on_daily_tick_respawn)


func save_data() -> Dictionary:
	return {
		"enabled": enabled,
		"last_day_processed": _last_day_processed,
		"respawn_queue": _respawn_queue,
	}


func load_data(data: Dictionary) -> void:
	enabled = bool(data.get("enabled", false))
	_last_day_processed = int(data.get("last_day_processed", -1))
	_respawn_queue = data.get("respawn_queue", {})


func set_enabled(value: bool) -> void:
	enabled = value


func process_hero_for_day(hero_id: StringName, day_index: int, force_age_death: bool = false) -> void:
	if campaign == null:
		campaign = get_campaign()
	if campaign == null:
		return

	var hero: CampaignHero = campaign.get_hero(hero_id)
	if hero == null or not hero.is_alive:
		return

	var age := hero.age_on(day_index)
	if hero.is_child and age >= 18:
		hero.is_child = false
		if campaign.events != null:
			campaign.events.hero_came_of_age.emit(hero.id)
		return

	if age >= 62:
		var rng := campaign.rng.stream(&"lifecycle")
		var death_chance := clampf(float(age - 55) * 0.0007, 0.0, 0.025)
		if force_age_death or age >= 64 or rng.randf() < death_chance:
			_kill_hero(hero, "old_age")
			return

	if hero.spouse_id == &"" and age >= 18 and age < 60:
		var spouse := _find_marriage_candidate(hero, day_index)
		if spouse != null:
			var rng := campaign.rng.stream(&"lifecycle")
			if rng.randf() < 0.003:
				marry_heroes(hero.id, spouse.id)
				return

	if hero.gender == "FEMALE" and hero.spouse_id != &"":
		var spouse: CampaignHero = campaign.get_hero(hero.spouse_id)
		if spouse != null and spouse.is_alive and spouse.gender == "MALE":
			if hero.is_pregnant:
				if day_index >= hero.pregnancy_day:
					create_child_for_couple(hero.id, spouse.id, day_index)
					return
			if age >= 18 and age <= 45:
				var rng := campaign.rng.stream(&"lifecycle")
				var chance: float = 0.002 + clamp(float(45 - age) * 0.0003, 0.0, 0.006)
				if rng.randf() < chance:
					hero.is_pregnant = true
					hero.pregnancy_day = day_index + 36
					return


func marry_heroes(hero_a_id: StringName, hero_b_id: StringName) -> bool:
	if campaign == null:
		campaign = get_campaign()
	if campaign == null:
		return false

	var a: CampaignHero = campaign.get_hero(hero_a_id)
	var b: CampaignHero = campaign.get_hero(hero_b_id)
	if a == null or b == null:
		return false
	if a.id == b.id or not a.is_alive or not b.is_alive:
		return false
	if a.spouse_id == b.id and b.spouse_id == a.id:
		return true
	if a.spouse_id != &"" or b.spouse_id != &"":
		return false
	if a.age_on(campaign.clock.day_index()) < 18 or b.age_on(campaign.clock.day_index()) < 18:
		return false
	if a.gender == b.gender:
		return false

	a.spouse_id = b.id
	b.spouse_id = a.id
	if campaign.events != null:
		campaign.events.hero_married.emit(a.id, b.id)
		campaign.events.chronicle_entry.emit({
			"day": campaign.clock.day_index(),
			"type": "marriage",
			"actors": [String(a.id), String(b.id)],
			"location": String(a.settlement_id if a.settlement_id != &"" else b.settlement_id),
			"text_key": "marriage",
			"params": {"hero_a": a.name, "hero_b": b.name},
		})
	return true


func create_child_for_couple(mother_id: StringName, father_id: StringName, day_index: int) -> CampaignHero:
	if campaign == null:
		campaign = get_campaign()
	if campaign == null:
		return null

	var mother: CampaignHero = campaign.get_hero(mother_id)
	var father: CampaignHero = campaign.get_hero(father_id)
	if mother == null or father == null:
		return null
	if mother.spouse_id != father.id or father.spouse_id != mother.id:
		return null
	if not mother.is_alive or not father.is_alive:
		return null

	var rng := campaign.rng.stream(&"lifecycle")
	var child_name := "%s %s" % [mother.name, str(rng.randi_range(1, 9999))]
	var child := CampaignHero.new(campaign.registry.new_id("hero"), child_name)
	child.gender = "MALE" if rng.randf() < 0.5 else "FEMALE"
	child.birth_day = day_index
	child.culture = mother.culture if mother.culture != &"" else father.culture
	child.father_id = father.id
	child.mother_id = mother.id
	child.clan_id = mother.clan_id if mother.clan_id != &"" else father.clan_id
	child.kingdom_id = mother.kingdom_id if mother.kingdom_id != &"" else father.kingdom_id
	child.settlement_id = mother.settlement_id if mother.settlement_id != &"" else father.settlement_id
	child.is_child = true
	child.occupation = "CHILD"
	child.goal = "Grow strong"
	mother.child_ids.append(child.id)
	father.child_ids.append(child.id)
	if child.clan_id != &"":
		var clan: CampaignClan = campaign.get_clan(child.clan_id)
		if clan != null and not clan.member_ids.has(child.id):
			clan.member_ids.append(child.id)
	campaign.registry.add_hero(child)
	mother.is_pregnant = false
	mother.pregnancy_day = -1
	if campaign.events != null:
		campaign.events.child_born.emit(mother.id, father.id, child.id)
		campaign.events.chronicle_entry.emit({
			"day": day_index,
			"type": "birth",
			"actors": [String(mother.id), String(father.id), String(child.id)],
			"location": String(child.settlement_id),
			"text_key": "birth",
			"params": {"child": child.name, "mother": mother.name},
		})
	return child


func _find_marriage_candidate(hero: CampaignHero, day_index: int) -> CampaignHero:
	if campaign == null:
		return null
	var candidates: Array = []
	for raw_hero in campaign.heroes():
		var other: CampaignHero = raw_hero
		if other.id == hero.id or not other.is_alive:
			continue
		if other.is_child:
			continue
		if other.spouse_id != &"":
			continue
		if other.age_on(day_index) < 18:
			continue
		if other.gender == hero.gender:
			continue
		if hero.clan_id != &"" and other.clan_id == hero.clan_id:
			continue
		if hero.kingdom_id != &"" and other.kingdom_id == hero.kingdom_id:
			candidates.append(other)
		elif hero.culture != &"" and other.culture == hero.culture:
			candidates.append(other)
		else:
			candidates.append(other)
	if candidates.is_empty():
		return null
	candidates.sort_custom(func(a, b):
		var a_hero: CampaignHero = a as CampaignHero
		var b_hero: CampaignHero = b as CampaignHero
		var a_score := 0
		var b_score := 0
		if a_hero.kingdom_id == hero.kingdom_id:
			a_score += 10
		if b_hero.kingdom_id == hero.kingdom_id:
			b_score += 10
		if a_hero.culture == hero.culture:
			a_score += 5
		if b_hero.culture == hero.culture:
			b_score += 5
		if a_hero.settlement_id == hero.settlement_id:
			a_score += 3
		if b_hero.settlement_id == hero.settlement_id:
			b_score += 3
		return a_score > b_score
	)
	return candidates[0] as CampaignHero


func _kill_hero(hero: CampaignHero, cause: String) -> void:
	if hero == null or not hero.is_alive:
		return
	hero.is_alive = false
	hero.death_day = campaign.clock.day_index()
	hero.death_cause = cause
	if hero.spouse_id != &"":
		var spouse: CampaignHero = campaign.get_hero(hero.spouse_id)
		if spouse != null and spouse.spouse_id == hero.id:
			spouse.spouse_id = &""
		hero.spouse_id = &""
	if campaign.events != null:
		campaign.events.hero_died.emit(hero.id, cause)
		campaign.events.chronicle_entry.emit({
			"day": campaign.clock.day_index(),
			"type": "death",
			"actors": [String(hero.id)],
			"location": String(hero.settlement_id),
			"text_key": "death",
			"params": {"hero": hero.name, "cause": cause},
		})


func _on_daily_tick_respawn(day_index: int) -> void:
	if not enabled:
		return
	if campaign == null:
		campaign = get_campaign()
	if campaign == null:
		return
	_process_respawn_queue(day_index)


func _on_daily_tick_hero(hero_id: StringName, day_index: int) -> void:
	if not enabled:
		return
	if campaign == null:
		campaign = get_campaign()
	if campaign == null:
		return
	process_hero_for_day(hero_id, day_index)

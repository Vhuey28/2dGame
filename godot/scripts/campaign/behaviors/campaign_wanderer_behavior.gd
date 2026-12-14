class_name CampaignWandererBehavior
extends CampaignBehavior
## Wanderer/Companion system: heroes without clans who can be hired.
##
## Wanderers spawn in taverns, move between towns weekly, and can be hired
## by the player (and optionally by AI clans to fill leadership gaps).

const SPAWN_CHANCE_PER_TOWN := 0.1
const MAX_WANDERERS := 20
const MOVE_INTERVAL_DAYS := 7
const HIRE_COST_BASE := 500
const HIRE_COST_PER_LEVEL := 100

var campaign: Campaign
var enabled: bool = false
var _last_spawn_check: int = -1
var _last_move_check: int = -1

func _init() -> void:
	super(&"wanderer")
	enabled = false


func register_events(events: CampaignEvents) -> void:
	events.daily_tick.connect(_on_daily_tick)


func on_campaign_start() -> void:
	campaign = get_campaign()


func on_campaign_loaded() -> void:
	campaign = get_campaign()


func set_enabled(value: bool) -> void:
	enabled = value


func _on_daily_tick(day_index: int) -> void:
	if campaign == null or not enabled:
		return
	
	# Spawn new wanderers in towns with taverns
	if day_index != _last_spawn_check:
		_spawn_wanderers(day_index)
		_last_spawn_check = day_index
	
	# Move wanderers between towns
	if day_index % MOVE_INTERVAL_DAYS == 0 and day_index != _last_move_check:
		_move_wanderers(day_index)
		_last_move_check = day_index
	
	# Process wanderer daily life (skill training, etc.)
	_process_wanderer_daily(day_index)


func _spawn_wanderers(day_index: int) -> void:
	if campaign == null:
		return
	
	# Count current wanderers
	var wanderer_count := 0
	for raw_hero in campaign.registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if hero != null and hero.is_alive and hero.occupation == "WANDERER":
			wanderer_count += 1
	
	if wanderer_count >= MAX_WANDERERS:
		return
	
	var rng := campaign.rng.stream(&"wanderer")
	
	# Try to spawn in each town
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement == null or settlement.kind != "TOWN":
			continue
		if wanderer_count >= MAX_WANDERERS:
			break
		
		if rng.randf() < SPAWN_CHANCE_PER_TOWN:
			var wanderer := _create_wanderer(settlement, rng)
			if wanderer != null:
				wanderer_count += 1
				if campaign.events != null:
					campaign.events.chronicle_entry.emit({
						"day": day_index,
						"type": "wanderer_spawned",
						"actors": [String(wanderer.id)],
						"location": String(settlement.id),
						"text_key": "wanderer_arrives",
						"params": {"wanderer": wanderer.name, "town": settlement.name},
					})


func _create_wanderer(settlement: CampaignSettlement, rng: RandomNumberGenerator) -> CampaignHero:
	if campaign == null:
		return null
	
	var hero := CampaignHero.new(campaign.registry.new_id("hero"), "%s the Wanderer" % settlement.name)
	hero.culture = settlement.culture
	hero.gender = "MALE" if rng.randf() < 0.5 else "FEMALE"
	hero.birth_day = campaign.clock.day_index() - rng.randi_range(20 * 365, 55 * 365)
	hero.is_wanderer = true
	hero.occupation = "WANDERER"
	hero.settlement_id = settlement.id
	hero.position = settlement.position
	
	# Skills focused on utility/combat
	hero.skills = {
		"leadership": rng.randi_range(1, 4),
		"tactics": rng.randi_range(2, 5),
		"steward": rng.randi_range(1, 3),
		"trade": rng.randi_range(1, 3),
		"scouting": rng.randi_range(2, 5),
		"riding": rng.randi_range(2, 5),
		"combat": rng.randi_range(3, 7),
		"guile": rng.randi_range(1, 4),
		"lore": rng.randi_range(1, 4),
		"craft": rng.randi_range(1, 3),
		"survival": rng.randi_range(2, 5),
	}
	
	# Random traits
	hero.traits = {
		"honor": rng.randi_range(-1, 1),
		"mercy": rng.randi_range(-1, 1),
		"valor": rng.randi_range(0, 2),
		"calculating": rng.randi_range(-1, 1),
		"generosity": rng.randi_range(-1, 1),
	}
	
	hero.goal = "Seek fortune and glory"
	
	campaign.registry.add_hero(hero)
	return hero


func _move_wanderers(day_index: int) -> void:
	if campaign == null:
		return
	
	var rng := campaign.rng.stream(&"wanderer")
	var towns: Array = []
	
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement != null and settlement.kind == "TOWN":
			towns.append(settlement)
	
	if towns.is_empty():
		return
	
	for raw_hero in campaign.registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if hero == null or not hero.is_alive:
			continue
		if hero.occupation != "WANDERER":
			continue
		
		# Pick a new town
		var current_town: CampaignSettlement = campaign.get_settlement(hero.settlement_id)
		if towns.is_empty():
			continue
		var new_town: CampaignSettlement = towns[rng.randi_range(0, towns.size() - 1)]
		if current_town != null and current_town.id == new_town.id:
			continue
		
		hero.settlement_id = new_town.id
		hero.position = new_town.position
		
		if campaign.events != null:
			campaign.events.chronicle_entry.emit({
				"day": day_index,
				"type": "wanderer_moved",
				"actors": [String(hero.id)],
				"location": String(new_town.id),
				"text_key": "wanderer_moves",
				"params": {"wanderer": hero.name, "from": current_town.name if current_town != null else "unknown", "to": new_town.name},
			})


func _process_wanderer_daily(day_index: int) -> void:
	if campaign == null:
		return
	
	var rng := campaign.rng.stream(&"wanderer")
	
	for raw_hero in campaign.registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if hero == null or not hero.is_alive:
			continue
		if hero.occupation != "WANDERER":
			continue
		
		# Small skill gain
		var skill_keys := hero.skills.keys()
		for skill in skill_keys:
			if rng.randf() < 0.001:
				hero.skills[skill] = min(10, hero.skills[skill] + 1)
		
		# Occasionally offer services to AI clans (fill leadership gaps)
		if rng.randf() < 0.0005:
			_offer_services_to_ai(hero)


func _offer_services_to_ai(hero: CampaignHero) -> void:
	if campaign == null:
		return
	
	# Find clans that need leaders (no parties, or lost leader)
	for raw_clan in campaign.registry.clans.values():
		var clan: CampaignClan = raw_clan
		if clan == null or clan.is_minor_faction:
			continue
		
		# Check if clan has free party slot and no suitable leader
		var current_parties := 0
		for raw_party in campaign.registry.parties.values():
			var party: CampaignMobileParty = raw_party
			if party != null and party.owner_clan_id == clan.id and party.party_kind == CampaignMobileParty.KIND_LORD:
				current_parties += 1
		
		if current_parties >= clan.get_war_party_limit():
			continue
		
		# Check if clan has an adult lord without a party
		var has_free_lord := false
		for member_id in clan.member_ids:
			var member := campaign.get_hero(StringName(String(member_id)))
			if member != null and member.is_alive and member.is_lord and member.party_id == &"":
				has_free_lord = true
				break
		
		if has_free_lord:
			continue
		
		# Hire the wanderer
		hero.is_wanderer = false
		hero.is_lord = true
		hero.occupation = "LORD"
		hero.clan_id = clan.id
		hero.kingdom_id = clan.kingdom_id
		hero.settlement_id = clan.home_settlement_id
		clan.member_ids.append(hero.id)
		
		# Create party for them
		if campaign.hero_lifecycle != null and campaign.hero_lifecycle.has_method("_create_starter_party"):
			var settlement := campaign.get_settlement(clan.home_settlement_id)
			if settlement != null:
				campaign.hero_lifecycle._create_starter_party(hero, settlement, clan)
		
		if campaign.events != null:
			campaign.events.chronicle_entry.emit({
				"day": campaign.clock.day_index(),
				"type": "wanderer_hired",
				"actors": [String(hero.id)],
				"location": String(clan.home_settlement_id),
				"text_key": "wanderer_hired_by_clan",
				"params": {"wanderer": hero.name, "clan": clan.name},
			})
		break


# --- Player-facing API ---

func get_wanderers_in_settlement(settlement_id: StringName) -> Array:
	if campaign == null:
		return []
	
	var result: Array = []
	for raw_hero in campaign.registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if hero != null and hero.is_alive and hero.occupation == "WANDERER" and hero.settlement_id == settlement_id:
			result.append({
				"hero_id": String(hero.id),
				"name": hero.name,
				"skills": hero.skills.duplicate(true),
				"traits": hero.traits.duplicate(true),
				"hire_cost": _calculate_hire_cost(hero),
			})
	return result


func _calculate_hire_cost(hero: CampaignHero) -> int:
	var base := HIRE_COST_BASE
	var skill_bonus := 0
	for skill in hero.skills.values():
		skill_bonus += int(skill) * HIRE_COST_PER_LEVEL
	return base + skill_bonus


func hire_wanderer(hero_id: StringName, player_hero_id: StringName) -> Dictionary:
	if campaign == null:
		return {"ok": false, "reason": "no campaign"}
	
	var hero := campaign.get_hero(hero_id)
	var player := campaign.get_hero(player_hero_id)
	if hero == null or player == null:
		return {"ok": false, "reason": "hero not found"}
	if not hero.is_alive or hero.occupation != "WANDERER":
		return {"ok": false, "reason": "not a wanderer"}
	
	var cost := _calculate_hire_cost(hero)
	if player.gold < cost:
		return {"ok": false, "reason": "insufficient gold"}
	
	player.gold -= cost
	hero.is_wanderer = false
	hero.is_lord = true
	hero.occupation = "COMPANION"
	hero.clan_id = player.clan_id
	hero.kingdom_id = player.kingdom_id
	
	# Add to player's party or create companion party
	var player_party := campaign.get_player_party()
	if player_party != null:
		# Add as companion (not leading own party)
		# In Bannerlord, companions are part of the player's party
		pass
	
	if campaign.events != null:
		campaign.events.chronicle_entry.emit({
			"day": campaign.clock.day_index(),
			"type": "companion_hired",
			"actors": [String(hero.id), String(player_hero_id)],
			"location": String(hero.settlement_id),
			"text_key": "companion_hired",
			"params": {"companion": hero.name, "cost": cost},
		})
	
	return {"ok": true, "cost": cost}


func save_data() -> Dictionary:
	return {
		"enabled": enabled,
		"last_spawn_check": _last_spawn_check,
		"last_move_check": _last_move_check,
	}


func load_data(data: Dictionary) -> void:
	enabled = bool(data.get("enabled", true))
	_last_spawn_check = int(data.get("last_spawn_check", -1))
	_last_move_check = int(data.get("last_move_check", -1))
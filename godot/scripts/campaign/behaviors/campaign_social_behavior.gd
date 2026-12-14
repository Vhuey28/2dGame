class_name CampaignSocialBehavior
extends CampaignBehavior
## Social encounters and schedule-driven interactions.
##
## Heroes follow daily schedules and can have social encounters when
## in the same location. Handles feasts, conversations, court sessions.

const ENCOUNTER_CHANCE: float = 0.15
const FEAST_THRESHOLD: int = 50  # Prosperity needed for feasts
const COURT_RADIUS: float = 20.0

var campaign: Campaign
var _last_daily_tick: int = -1


func _init() -> void:
	super(&"social")


func register_events(events: CampaignEvents) -> void:
	events.daily_tick.connect(_on_daily_tick)
	events.daily_tick_settlement.connect(_on_daily_tick_settlement)
	events.daily_tick_hero.connect(_on_daily_tick_hero)


func on_campaign_start() -> void:
	campaign = get_campaign()


func on_campaign_loaded() -> void:
	campaign = get_campaign()


func save_data() -> Dictionary:
	return {
		"last_daily_tick": _last_daily_tick,
	}


func load_data(data: Dictionary) -> void:
	_last_daily_tick = int(data.get("last_daily_tick", -1))


func _on_daily_tick(day_index: int) -> void:
	if campaign == null:
		return
	if day_index <= _last_daily_tick:
		return
	_last_daily_tick = day_index

	# Process scheduled social events
	_process_feasts(day_index)
	_process_court_sessions(day_index)


func _on_daily_tick_settlement(settlement_id: StringName, day_index: int) -> void:
	# Settlement-level social processing
	# Feasts, festivals, market days
	if campaign == null:
		return
	var settlement := campaign.get_settlement(settlement_id)
	if settlement == null:
		return

	# Daily market day social mixing
	_market_day_encounters(settlement, day_index)


func _on_daily_tick_hero(hero_id: StringName, day_index: int) -> void:
	# Individual hero schedule
	if campaign == null:
		return
	var hero: CampaignHero = campaign.get_hero(hero_id)
	if hero == null or not hero.is_alive:
		return

	# Skip if imprisoned or fugitive
	if hero.location_state in ["PRISONER", "FUGITIVE", "DEAD"]:
		return

	# Process hero's daily schedule
	_process_hero_schedule(hero, day_index)


func _process_feasts(day_index: int) -> void:
	if campaign == null:
		return
	var rng := campaign.rng.stream(&"social")

	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement == null or settlement.is_hideout:
			continue
		if settlement.kind != "TOWN" and settlement.kind != "CASTLE":
			continue

		# Feasts happen at prosperous towns/castles
		if settlement.prosperity < FEAST_THRESHOLD:
			continue

		# Chance for feast
		if rng.randf() < 0.05:  # ~1-2 feasts per month per settlement
			_start_feast(settlement, day_index)


func _start_feast(settlement: CampaignSettlement, day_index: int) -> void:
	if campaign == null:
		return
	var rng := campaign.rng.stream(&"social")

	# Invite local nobles and notables
	var attendees: Array = []
	for raw_hero in campaign.registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if not hero.is_alive:
			continue
		if hero.settlement_id != settlement.id and hero.party_id == &"":
			continue
		if hero.occupation in ["LORD", "NOTABLE_HEADMAN", "NOTABLE_MERCHANT", "NOTABLE_ARTISAN", "NOTABLE_GANG"]:
			attendees.append(hero.id)

	if attendees.size() < 3:
		return

	# Create social event fact
	var rumor_behavior := campaign.get_behavior(&"rumor")
	if rumor_behavior != null and rumor_behavior.get_knowledge_base() != null:
		var kb: CampaignKnowledgeBase = rumor_behavior.get_knowledge_base()
		var fact: CampaignFact = kb.add_fact(
			settlement.id,
			"feast_held",
			{"host": settlement.owner_clan_id, "day": day_index, "attendees": attendees.size()},
			&"system",
			0,
			6,
			["feast", "social"]
		)
		fact.created_day = day_index

		# All attendees learn about the feast
		for attendee_id in attendees:
			kb.hero_learns(attendee_id, fact.id, 1.0, &"observation")

		# Relation improvements among attendees
		var feast_relation_table: Variant = rumor_behavior.get_relation_table()
		if feast_relation_table != null:
			for i in range(attendees.size()):
				for j in range(i + 1, attendees.size()):
					var delta: int = rng.randi_range(1, 3)
					feast_relation_table.change(attendees[i], attendees[j], delta, "feast")

	campaign.events.chronicle_entry.emit({
		"day": day_index,
		"type": "feast",
		"actors": _actors_to_strings(attendees),
		"location": String(settlement.id),
		"text_key": "feast_held",
		"params": {"settlement": settlement.name}
	})


func _process_court_sessions(day_index: int) -> void:
	# Lords hold court at their settlements
	if campaign == null:
		return

	for raw_hero in campaign.registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if not hero.is_alive or not hero.is_lord:
			continue
		if hero.settlement_id == &"":
			continue

		var settlement := campaign.get_settlement(hero.settlement_id)
		if settlement == null:
			continue

		# Court session chance based on steward skill
		var steward: int = int(hero.skills.get("steward", 0))
		var chance: float = 0.1 + float(steward) / 2000.0

		var rng := campaign.rng.stream(&"social")
		if rng.randf() >= chance:
			continue

		# Hold court - petitioners come forward
		_hold_court(hero, settlement, day_index)


func _hold_court(hero: CampaignHero, settlement: CampaignSettlement, day_index: int) -> void:
	if campaign == null:
		return

	var rng := campaign.rng.stream(&"social")
	var petitioners: Array = []
	for raw_h in campaign.registry.heroes.values():
		var h: CampaignHero = raw_h
		if not h.is_alive:
			continue
		if h.settlement_id != settlement.id:
			continue
		if h.id == hero.id:
			continue
		if h.occupation in ["CITIZEN", "NOTABLE_HEADMAN", "NOTABLE_MERCHANT", "NOTABLE_ARTISAN"]:
			petitioners.append(h.id)

	if petitioners.is_empty():
		return

	var rumor_behavior := campaign.get_behavior(&"rumor")
	if rumor_behavior != null and rumor_behavior.get_knowledge_base() != null:
		var kb: CampaignKnowledgeBase = rumor_behavior.get_knowledge_base()

		# Record court session
		var fact: CampaignFact = kb.add_fact(
			hero.id,
			"held_court",
			{"settlement": String(settlement.id), "petitioners": petitioners.size(), "day": day_index},
			hero.id,
			0,
			4,
			["court", "politics"]
		)
		fact.created_day = day_index

		# Lord learns petitioners' concerns
		for p_id in petitioners:
			kb.hero_learns(p_id, fact.id, 1.0, &"observation")
			kb.hero_learns(hero.id, fact.id, 0.8, &"observation")

			# Relation change based on petitioner's relation
			var relation_table: Variant = rumor_behavior.get_relation_table()
			if relation_table == null:
				continue
			var rel: int = relation_table.get_relation(hero.id, p_id)
			var delta: int = rng.randi_range(-2, 3) - int(rel / 50)
			relation_table.change(hero.id, p_id, delta, "court_petition")


func _market_day_encounters(settlement: CampaignSettlement, day_index: int) -> void:
	# Heroes in the same settlement may meet
	if campaign == null:
		return

	var heroes_here: Array = []
	for raw_hero in campaign.registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if not hero.is_alive:
			continue
		if hero.settlement_id != settlement.id and hero.party_id == &"":
			continue
		heroes_here.append(hero.id)

	if heroes_here.size() < 2:
		return

	var rng := campaign.rng.stream(&"social")
	var rumor_behavior := campaign.get_behavior(&"rumor")

	for i in range(heroes_here.size()):
		for j in range(i + 1, heroes_here.size()):
			if rng.randf() >= ENCOUNTER_CHANCE:
				continue

			var a: StringName = heroes_here[i]
			var b: StringName = heroes_here[j]

			var market_relation_table: Variant = rumor_behavior.get_relation_table() if rumor_behavior != null else null
			if market_relation_table != null:
				var delta: int = rng.randi_range(-1, 1)
				market_relation_table.change(a, b, delta, "market_encounter")


func _process_hero_schedule(hero: CampaignHero, day_index: int) -> void:
	# Individual daily activities based on occupation
	var rng := campaign.rng.stream(&"social")

	match hero.occupation:
		"LORD":
			# Lords: govern, hold court, visit vassals
			if rng.randf() < 0.3:
				_lord_visit_vassal(hero, day_index)
		"NOTABLE_HEADMAN":
			# Headmen: manage village, resolve disputes
			if rng.randf() < 0.2:
				_headman_manage(hero, day_index)
		"NOTABLE_MERCHANT":
			# Merchants: trade, negotiate
			if rng.randf() < 0.25:
				_merchant_trade(hero, day_index)
		"NOTABLE_ARTISAN":
			# Artisans: craft, train apprentices
			if rng.randf() < 0.2:
				_artisan_craft(hero, day_index)
		"NOTABLE_GANG":
			# Gang leaders: extort, recruit
			if rng.randf() < 0.3:
				_gang_extort(hero, day_index)
		"WANDERER":
			# Wanderers: explore, seek work
			if rng.randf() < 0.4:
				_wanderer_explore(hero, day_index)
		"COMPANION":
			# Companions: train, serve
			if rng.randf() < 0.3:
				_companion_serve(hero, day_index)
		_:
			# Citizens: work, rest
			pass


func _lord_visit_vassal(hero: CampaignHero, day_index: int) -> void:
	# Lord visits a vassal or neighboring settlement
	if campaign == null:
		return
	var settlement: CampaignSettlement = campaign.get_settlement(hero.settlement_id)
	if settlement == null:
		return

	var targets: Array = []
	for raw_s in campaign.registry.settlements.values():
		var s: CampaignSettlement = raw_s
		if s == null or s == settlement:
			continue
		if s.owner_clan_id == hero.clan_id:
			targets.append(s)

	if targets.is_empty():
		return

	var rng := campaign.rng.stream(&"social")
	var target: CampaignSettlement = targets[rng.randi_range(0, targets.size() - 1)]

	# Issue travel order
	var party_id := ""
	for raw_party in campaign.registry.parties.values():
		var p: CampaignMobileParty = raw_party
		if p.leader_hero_id == hero.id:
			party_id = String(p.id)
			break
	if party_id != "":
		var party := campaign.get_party(StringName(party_id))
		if party != null and not party.is_moving():
			campaign.order_party_to_settlement(StringName(party_id), target.id)


func _headman_manage(hero: CampaignHero, day_index: int) -> void:
	# Village headman manages local affairs
	# Creates "village_managed" fact
	if campaign == null:
		return
	var rumor_behavior := campaign.get_behavior(&"rumor")
	if rumor_behavior != null:
		var kb: CampaignKnowledgeBase = rumor_behavior.get_knowledge_base()
		if kb != null:
			kb.add_fact(hero.id, "village_managed", {"day": day_index}, hero.id, 0, 2, ["management"])


func _merchant_trade(hero: CampaignHero, day_index: int) -> void:
	if campaign == null or hero == null:
		return
	var settlement := campaign.get_settlement(hero.settlement_id)
	if settlement == null:
		return
	var rng := campaign.rng.stream(&"social")
	var profit := rng.randi_range(5, 18)
	hero.gold += profit
	if campaign.events != null:
		campaign.events.chronicle_entry.emit({
			"day": day_index,
			"type": "merchant_trade",
			"actors": [String(hero.id)],
			"location": String(settlement.id),
			"text_key": "merchant_trade",
			"params": {"hero": hero.name, "profit": profit},
		})


func _artisan_craft(hero: CampaignHero, day_index: int) -> void:
	if campaign == null or hero == null:
		return
	var settlement := campaign.get_settlement(hero.settlement_id)
	if settlement == null:
		return
	var rng := campaign.rng.stream(&"social")
	var gain := rng.randi_range(1, 4)
	settlement.prosperity = clampf(settlement.prosperity + float(gain) * 0.5, 0.0, 100.0)
	settlement.loyalty = clampf(settlement.loyalty + 0.4, 0.0, 100.0)
	hero.gold += gain
	if campaign.events != null:
		campaign.events.chronicle_entry.emit({
			"day": day_index,
			"type": "artisan_craft",
			"actors": [String(hero.id)],
			"location": String(settlement.id),
			"text_key": "artisan_craft",
			"params": {"hero": hero.name, "gain": gain},
		})


func _gang_extort(hero: CampaignHero, day_index: int) -> void:
	if campaign == null or hero == null:
		return
	var settlement := campaign.get_settlement(hero.settlement_id)
	if settlement == null:
		return
	var rng := campaign.rng.stream(&"social")
	var take := rng.randi_range(6, 22)
	hero.gold += take
	settlement.prosperity = clampf(settlement.prosperity - 1.2, 0.0, 100.0)
	settlement.loyalty = clampf(settlement.loyalty - 2.0, 0.0, 100.0)
	if campaign.events != null:
		campaign.events.chronicle_entry.emit({
			"day": day_index,
			"type": "extortion",
			"actors": [String(hero.id)],
			"location": String(settlement.id),
			"text_key": "extortion",
			"params": {"hero": hero.name, "take": take},
		})


func _wanderer_explore(hero: CampaignHero, day_index: int) -> void:
	if campaign == null or hero == null:
		return
	var candidates: Array = []
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement == null or settlement.is_hideout:
			continue
		if hero.culture != &"" and settlement.culture == hero.culture:
			candidates.append(settlement)
		elif hero.kingdom_id != &"" and settlement.kingdom_id == hero.kingdom_id:
			candidates.append(settlement)
		else:
			candidates.append(settlement)
	if candidates.is_empty():
		return
	var rng := campaign.rng.stream(&"social")
	var target: CampaignSettlement = candidates[rng.randi_range(0, candidates.size() - 1)]
	hero.settlement_id = target.id
	hero.goal = "Explore %s" % target.name
	if campaign.events != null:
		campaign.events.chronicle_entry.emit({
			"day": day_index,
			"type": "wanderer_explore",
			"actors": [String(hero.id)],
			"location": String(target.id),
			"text_key": "wanderer_explore",
			"params": {"hero": hero.name, "settlement": target.name},
		})


func _companion_serve(hero: CampaignHero, day_index: int) -> void:
	if campaign == null or hero == null:
		return
	var settlement := campaign.get_settlement(hero.settlement_id)
	if settlement == null:
		return
	var rng := campaign.rng.stream(&"social")
	var mentor: CampaignHero = null
	for raw_hero in campaign.registry.heroes.values():
		var candidate: CampaignHero = raw_hero
		if candidate == null or candidate.id == hero.id or not candidate.is_alive:
			continue
		if candidate.is_lord and candidate.settlement_id == settlement.id:
			mentor = candidate
			break
	if mentor != null:
		hero.power = maxi(hero.power, mentor.power / 2)
		hero.skills["combat"] = int(hero.skills.get("combat", 0)) + rng.randi_range(1, 3)
		if campaign.events != null:
			campaign.events.chronicle_entry.emit({
				"day": day_index,
				"type": "companion_service",
				"actors": [String(hero.id), String(mentor.id)],
				"location": String(settlement.id),
				"text_key": "companion_service",
				"params": {"hero": hero.name, "mentor": mentor.name},
			})


func _actors_to_strings(actors: Array) -> Array:
	var result: Array = []
	for a in actors:
		result.append(String(a))
	return result
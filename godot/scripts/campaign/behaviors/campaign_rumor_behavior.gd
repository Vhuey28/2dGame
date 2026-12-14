class_name CampaignRumorBehavior
extends CampaignBehavior
## Rumor propagation between heroes.
##
## Runs weekly. Heroes share facts they know with nearby heroes.
## Rumors distort as they spread.

const MAX_RUMORS_PER_HERO_PER_TICK: int = 3
const BASE_SPREAD_CHANCE: float = 0.4
const DISTORTION_CHANCE: float = 0.25
const GOSSIP_RADIUS: float = 50.0  # World units

var campaign: Campaign
var knowledge_base: CampaignKnowledgeBase
var relation_table: CampaignRelationTable
var _last_spread_week: int = -1


func _init() -> void:
	super(&"rumor")


func register_events(events: CampaignEvents) -> void:
	events.weekly_tick.connect(_on_weekly_tick)


func on_campaign_start() -> void:
	campaign = get_campaign()
	if campaign != null:
		knowledge_base = CampaignKnowledgeBase.new()
		relation_table = CampaignRelationTable.new()


func on_campaign_loaded() -> void:
	campaign = get_campaign()


func save_data() -> Dictionary:
	return {
		"knowledge_base": knowledge_base.to_dict() if knowledge_base != null else {},
		"relations": relation_table.to_dict() if relation_table != null else {},
		"last_spread_week": _last_spread_week,
	}


func load_data(data: Dictionary) -> void:
	if data.has("knowledge_base"):
		knowledge_base = CampaignKnowledgeBase.from_dict(data["knowledge_base"])
	if data.has("relations"):
		relation_table = CampaignRelationTable.from_dict(data["relations"])
	_last_spread_week = int(data.get("last_spread_week", -1))


func _on_weekly_tick(week_index: int) -> void:
	if campaign == null:
		return
	if week_index <= _last_spread_week:
		return
	_last_spread_week = week_index

	_spread_rumors()
	knowledge_base.prune_expired(campaign.clock.day_index())
	relation_table.flush_dirty(campaign.events)


func _spread_rumors() -> void:
	if campaign == null or knowledge_base == null:
		return

	var rng := campaign.rng.stream(&"rumor")
	var heroes := campaign.registry.heroes.values()

	# Build spatial index of alive, non-imprisoned heroes
	var hero_positions: Dictionary = {}  # hero_id -> position
	for raw_hero in heroes:
		var hero: CampaignHero = raw_hero
		if not hero.is_alive:
			continue
		if hero.location_state in ["PRISONER", "FUGITIVE", "DEAD", "NOT_SPAWNED"]:
			continue
		# Find hero's position
		var pos: Vector2 = Vector2.ZERO
		if hero.party_id != &"":
			var party := campaign.get_party(hero.party_id)
			if party != null:
				pos = party.position
		elif hero.settlement_id != &"":
			var settlement := campaign.get_settlement(hero.settlement_id)
			if settlement != null:
				pos = settlement.position
		hero_positions[String(hero.id)] = pos

	# For each hero, try to spread rumors to nearby heroes
	for hero_a_id in hero_positions:
		var hero_a: CampaignHero = campaign.get_hero(StringName(hero_a_id))
		if hero_a == null:
			continue

		var pos_a: Vector2 = hero_positions[hero_a_id]
		var rumors_spread: int = 0

		# Find nearby heroes
		for hero_b_id in hero_positions:
			if hero_a_id == hero_b_id:
				continue
			if rumors_spread >= MAX_RUMORS_PER_HERO_PER_TICK:
				break

			var hero_b: CampaignHero = campaign.get_hero(StringName(hero_b_id))
			if hero_b == null:
				continue

			var pos_b: Vector2 = hero_positions[hero_b_id]
			if pos_a.distance_to(pos_b) > GOSSIP_RADIUS:
				continue

			# Relationship affects spread chance
			var rel: int = relation_table.get_relation(hero_a.id, hero_b.id)
			var spread_chance: float = BASE_SPREAD_CHANCE * (1.0 + rel / 200.0)
			spread_chance = clampf(spread_chance, 0.05, 0.8)

			if rng.randf() >= spread_chance:
				continue

			# Pick a fact hero_a knows to share
			var known_facts: Array = knowledge_base.get_known_facts(hero_a.id, 0.4)
			if known_facts.is_empty():
				continue

			# Prefer recent, important facts
			known_facts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var ka: float = a.knowledge.confidence * a.fact.importance
				var kb: float = b.knowledge.confidence * b.fact.importance
				return ka > kb
			)

			var fact_to_share: CampaignFact = known_facts[0].fact
			if fact_to_share == null:
				continue

			# Spread
			knowledge_base.spread_rumor(fact_to_share, hero_a.id, hero_b.id, rng, DISTORTION_CHANCE)

			# Also create a rumor fact if important enough
			if fact_to_share.importance >= 5 and rng.randf() < 0.3:
				var rumor_fact: CampaignFact = knowledge_base.create_rumor_from_fact(fact_to_share, hero_a.id, rng)
				rumor_fact.created_day = campaign.clock.day_index()

			rumors_spread += 1

			# Social encounter - slight relation change
			var delta: int = rng.randi_range(-1, 1)
			if delta != 0:
				relation_table.change(hero_a.id, hero_b.id, delta, "social_encounter")


func get_relation_table() -> CampaignRelationTable:
	return relation_table


func get_knowledge_base() -> CampaignKnowledgeBase:
	return knowledge_base
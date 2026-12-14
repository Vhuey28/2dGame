class_name Campaign
extends RefCounted
## Root of the living sandbox.
##
## The campaign owns the clock, event bus, deterministic RNG, object registry,
## model registry, content database, and an ordered list of behaviors. It does
## not own UI. Phase 1 generates a political skeleton and a 2,000-person world;
## Phase 2 adds parties, terrain, navigation, speed and movement. Later behaviors
## add economy, war, and dynasty simulation.
##
## All durable state must be reachable from either the registry, the clock, the
## RNG, content metadata, or one of the registered behaviors.

const DEFAULT_SEED := 12345
const CONTENT_ROOT := "res://content"
const PLAYER_FATE_STANDARD := "STANDARD"
const PLAYER_FATE_MERCIFUL := "MERCIFUL"
const PLAYER_FATE_IRON := "IRON"

var seed: int = DEFAULT_SEED
var clock: CampaignClock
var events: CampaignEvents
var rng: CampaignRng
var registry: CampaignObjectRegistry
var models: CampaignModelRegistry
var scheduler: CampaignSimulationScheduler
var content: CampaignContentDatabase
var catalog: CampaignCatalog
var terrain: CampaignTerrain
var pathfinding: CampaignPathfindingService
var spatial_hash: CampaignSpatialHash
var movement: CampaignMovementBehavior
var economy: CampaignEconomyBehavior
var encounter: CampaignEncounterBehavior
var bandit: CampaignBanditBehavior
var rumor: CampaignRumorBehavior
var social: CampaignSocialBehavior
var hero_lifecycle = null
var dialogue: CampaignDialogueBehavior
var diplomacy: CampaignDiplomacyBehavior
var defection: CampaignDefectionBehavior
var succession = null
var fief_distribution = null
var policy_behavior: CampaignPolicyBehavior
var world_log = null
var lord_ai: LordAIBehavior
var siege = null
var raid = null
var prisoner = null
var rebellion = null
var wanderer = null
var notable = null
var mercenary = null
var behaviors: Array = []

var player_hero_id: StringName = &""
var player_party_id: StringName = &""
var player: Dictionary = {}
var player_fate: String = PLAYER_FATE_STANDARD
var scenario: Dictionary = {}
var content_version: int = 1
var road_links: Array = []

var _generated: bool = false
var _hourly_hero_dispatches: int = 0
var test_hero_dispatch_callback: Variant = null


func _init(p_seed: int = DEFAULT_SEED, generate_world: bool = true) -> void:
	seed = p_seed
	clock = CampaignClock.new()
	events = CampaignEvents.new()
	rng = CampaignRng.new(seed)
	registry = CampaignObjectRegistry.new()
	models = CampaignModelRegistry.new()
	scheduler = CampaignSimulationScheduler.new(clock, events)
	content = CampaignContentDatabase.new()
	content.load_all(CONTENT_ROOT)
	content_version = content.content_version
	catalog = CampaignCatalog.new()
	if not catalog.load_from_content(content):
		push_error("Phase 2 catalog failed to load from %s" % CONTENT_ROOT)

	events.hourly_tick.connect(_on_hourly_tick)
	events.daily_tick.connect(_on_daily_tick)

	if generate_world:
		_generated = true
		var generator := CampaignWorldGenerator.new(self)
		generator.generate_minimal()
		rebuild_navigation()
		_ensure_movement_behavior()
		_ensure_economy_behavior()
		_ensure_encounter_behavior()
		_ensure_bandit_behavior()
		_ensure_rumor_behavior()
		_ensure_social_behavior()
		_ensure_hero_lifecycle_behavior()
		_ensure_dialogue_behavior()
		_ensure_diplomacy_behavior()
		_ensure_defection_behavior()
		_ensure_succession_behavior()
		_ensure_fief_distribution_behavior()
		_ensure_policy_behavior()
		_ensure_world_log_behavior()
		_ensure_lord_ai_behavior()
		_ensure_siege_behavior()
		_ensure_raid_behavior()
		_ensure_prisoner_behavior()
		_ensure_rebellion_behavior()
		_ensure_wanderer_behavior()
		_ensure_notable_behavior()
		_ensure_mercenary_behavior()


func is_generated() -> bool:
	return _generated


func add_behavior(behavior: CampaignBehavior) -> void:
	behavior.bind_campaign(self)
	behavior.register_events(events)
	behaviors.append(behavior)
	if _generated:
		behavior.on_campaign_start()


func register_behavior(behavior: CampaignBehavior) -> void:
	add_behavior(behavior)


func get_behavior(behavior_id: StringName) -> CampaignBehavior:
	for behavior in behaviors:
		if behavior.behavior_id() == behavior_id:
			return behavior
	return null


func advance_real(real_seconds: float) -> float:
	return scheduler.advance_real(real_seconds)


func advance_hours(hours: float) -> void:
	scheduler.advance_hours(hours)


func get_player_hero() -> CampaignHero:
	return registry.get_hero(player_hero_id)


func get_hero(hero_id: StringName) -> CampaignHero:
	return registry.get_hero(hero_id)


func get_settlement(settlement_id: StringName) -> CampaignSettlement:
	return registry.get_settlement(settlement_id)


func get_party(party_id: StringName) -> CampaignMobileParty:
	return registry.get_party(party_id)


func get_army(army_id: StringName) -> CampaignArmy:
	return registry.get_army(army_id)


func get_war(faction_a: StringName, faction_b: StringName) -> CampaignWarState:
	return registry.get_war(faction_a, faction_b)


func create_army(leader_party_id: StringName, member_party_ids: Array = []) -> CampaignArmy:
	var leader := get_party(leader_party_id)
	if leader == null:
		return null
	if leader.army != &"":
		return get_army(leader.army)
	var army := CampaignArmy.new(registry.new_id("army"))
	while registry.armies.has(army.id):
		army.id = registry.new_id("army")
	army.name = "%s's Host" % leader.name
	army.kingdom = leader.kingdom_id
	army.leader_party = leader.id
	army.gathering_point = leader.position
	army.created_day = clock.day_index()
	army.member_parties = [leader.id]
	for raw_member_id in member_party_ids:
		var member_id := StringName(String(raw_member_id))
		if member_id == leader.id or army.member_parties.has(member_id):
			continue
		var member := get_party(member_id)
		if member == null or member.army != &"":
			continue
		army.member_parties.append(member_id)
	registry.add_army(army)
	leader.army = army.id
	leader.is_army_leader = true
	for raw_member_id in army.member_parties:
		var member := get_party(StringName(String(raw_member_id)))
		if member != null:
			member.army = army.id
			member.is_army_leader = member.id == leader.id
	events.army_created.emit(army.id)
	return army


func disperse_army(army_id: StringName, reason: String = "disbanded") -> void:
	var army := get_army(army_id)
	if army == null:
		return
	army.state = CampaignArmy.STATE_DISPERSING
	for raw_member_id in army.member_parties:
		var member := get_party(StringName(String(raw_member_id)))
		if member != null:
			member.army = &""
			member.is_army_leader = false
			member.is_disbanding = false
	registry.remove_army(army.id)
	events.army_dispersed.emit(army.id, reason)


func get_player_party() -> CampaignMobileParty:
	return registry.get_party(player_party_id)


func parties() -> Array:
	return registry.parties.values()


func party_count() -> int:
	return registry.parties.size()


func order_party(party_id: StringName, target_position: Vector2, target_settlement_id: StringName = &"") -> bool:
	if movement == null:
		return false
	return movement.order_party(party_id, target_position, target_settlement_id)


func order_party_to_settlement(party_id: StringName, settlement_id: StringName) -> bool:
	if movement == null:
		return false
	return movement.order_party_to_settlement(party_id, settlement_id)


func party_speed(party_id: StringName) -> float:
	if movement == null:
		return 1.0
	return movement.speed_of(party_id)


func party_speed_breakdown(party_id: StringName) -> CampaignExplainedNumber:
	if movement == null:
		return CampaignExplainedNumber.new(1.0)
	return movement.speed_breakdown(party_id)


func parties_near(world_position: Vector2, radius: float) -> Array:
	if movement == null:
		return []
	return movement.parties_near(world_position, radius)


func perceive(party_id: StringName, radius: float) -> Array:
	if movement == null:
		return []
	return movement.perceive(party_id, radius)


func nearest_party(party_id: StringName, radius: float) -> CampaignMobileParty:
	if movement == null:
		return null
	return movement.nearest_party(party_id, radius)


func rebuild_navigation() -> void:
	var positions: Dictionary = {}
	for raw_settlement in registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		positions[String(settlement.id)] = settlement.position
	terrain = CampaignTerrain.new()
	terrain.generate(seed, positions, road_links)
	pathfinding = CampaignPathfindingService.new(terrain)
	spatial_hash = CampaignSpatialHash.new(120.0)
	spatial_hash.rebuild(registry.parties.values())
	if movement != null:
		movement.configure_runtime(self)


func _ensure_movement_behavior() -> void:
	var existing := get_behavior(&"movement")
	if existing is CampaignMovementBehavior:
		movement = existing as CampaignMovementBehavior
	else:
		movement = CampaignMovementBehavior.new()
		add_behavior(movement)
	movement.configure_runtime(self)


func _ensure_economy_behavior() -> void:
	var existing := get_behavior(&"economy")
	if existing is CampaignEconomyBehavior:
		economy = existing as CampaignEconomyBehavior
	else:
		economy = CampaignEconomyBehavior.new()
		add_behavior(economy)
	economy.configure_runtime(self)


func _ensure_encounter_behavior() -> void:
	var existing := get_behavior(&"encounter")
	if existing is CampaignEncounterBehavior:
		encounter = existing as CampaignEncounterBehavior
	else:
		encounter = CampaignEncounterBehavior.new()
		add_behavior(encounter)


func _ensure_bandit_behavior() -> void:
	var existing := get_behavior(&"bandit")
	if existing is CampaignBanditBehavior:
		bandit = existing as CampaignBanditBehavior
	else:
		bandit = CampaignBanditBehavior.new()
		add_behavior(bandit)


func _ensure_rumor_behavior() -> void:
	var existing := get_behavior(&"rumor")
	if existing is CampaignRumorBehavior:
		rumor = existing as CampaignRumorBehavior
	else:
		rumor = CampaignRumorBehavior.new()
		add_behavior(rumor)


func _ensure_social_behavior() -> void:
	var existing := get_behavior(&"social")
	if existing is CampaignSocialBehavior:
		social = existing as CampaignSocialBehavior
	else:
		social = CampaignSocialBehavior.new()
		add_behavior(social)


func _ensure_hero_lifecycle_behavior() -> void:
	var existing := get_behavior(&"hero_lifecycle")
	if existing != null and existing.has_method("process_hero_for_day"):
		hero_lifecycle = existing
	else:
		var script := load("res://scripts/campaign/behaviors/campaign_hero_lifecycle_behavior.gd")
		hero_lifecycle = script.new()
		add_behavior(hero_lifecycle)
	if hero_lifecycle != null and hero_lifecycle.has_method("set_enabled"):
		hero_lifecycle.set_enabled(true)


func _ensure_dialogue_behavior() -> void:
	var existing := get_behavior(&"dialogue")
	if existing is CampaignDialogueBehavior:
		dialogue = existing as CampaignDialogueBehavior
	else:
		# Use load() to ensure the class is properly loaded before instantiation
		var script := load("res://scripts/campaign/behaviors/campaign_dialogue_behavior.gd")
		dialogue = script.new()
		add_behavior(dialogue)


func _ensure_diplomacy_behavior() -> void:
	var existing := get_behavior(&"diplomacy")
	if existing is CampaignDiplomacyBehavior:
		diplomacy = existing as CampaignDiplomacyBehavior
	else:
		diplomacy = CampaignDiplomacyBehavior.new()
		add_behavior(diplomacy)


func _ensure_defection_behavior() -> void:
	var existing := get_behavior(&"defection")
	if existing is CampaignDefectionBehavior:
		defection = existing as CampaignDefectionBehavior
	else:
		defection = CampaignDefectionBehavior.new()
		add_behavior(defection)


func _ensure_succession_behavior() -> void:
	var existing := get_behavior(&"succession")
	if existing != null and existing.has_method("determine_successor"):
		succession = existing
	else:
		var script := load("res://scripts/campaign/behaviors/campaign_succession_behavior.gd")
		succession = script.new()
		add_behavior(succession)


func _ensure_fief_distribution_behavior() -> void:
	var existing := get_behavior(&"fief_distribution")
	if existing != null and existing.has_method("propose_fief_distribution"):
		fief_distribution = existing
	else:
		var script := load("res://scripts/campaign/behaviors/campaign_fief_distribution_behavior.gd")
		fief_distribution = script.new()
		add_behavior(fief_distribution)


func _ensure_policy_behavior() -> void:
	var existing := get_behavior(&"policy")
	if existing is CampaignPolicyBehavior:
		policy_behavior = existing as CampaignPolicyBehavior
	else:
		policy_behavior = CampaignPolicyBehavior.new()
		add_behavior(policy_behavior)


func _ensure_world_log_behavior() -> void:
	var existing := get_behavior(&"world_log")
	if existing != null and existing.has_method("recent"):
		world_log = existing
	else:
		var script := load("res://scripts/campaign/behaviors/campaign_world_log_behavior.gd")
		world_log = script.new()
		add_behavior(world_log)


func _ensure_lord_ai_behavior() -> void:
	var existing := get_behavior(&"lord_ai")
	if existing is LordAIBehavior:
		lord_ai = existing as LordAIBehavior
	else:
		var script := load("res://scripts/campaign/behaviors/campaign_lord_ai_behavior.gd")
		lord_ai = script.new()
		add_behavior(lord_ai)


func _ensure_siege_behavior() -> void:
	var existing := get_behavior(&"siege")
	if existing != null and existing.has_method("_process_siege_event"):
		siege = existing
	else:
		var script := load("res://scripts/campaign/behaviors/campaign_siege_behavior.gd")
		siege = script.new()
		add_behavior(siege)


func _ensure_raid_behavior() -> void:
	var existing := get_behavior(&"raid")
	if existing != null and existing.has_method("_process_raid_event"):
		raid = existing
	else:
		var script := load("res://scripts/campaign/behaviors/campaign_raid_behavior.gd")
		raid = script.new()
		add_behavior(raid)


func _ensure_prisoner_behavior() -> void:
	var existing := get_behavior(&"prisoner")
	if existing != null and existing.behavior_id() == &"prisoner":
		prisoner = existing
	else:
		var script := load("res://scripts/campaign/behaviors/campaign_prisoner_behavior.gd")
		prisoner = script.new()
		prisoner.enabled = true
		add_behavior(prisoner)


func _ensure_rebellion_behavior() -> void:
	var existing := get_behavior(&"rebellion")
	if existing != null and existing.behavior_id() == &"rebellion":
		rebellion = existing
	else:
		var script := load("res://scripts/campaign/behaviors/campaign_rebellion_behavior.gd")
		rebellion = script.new()
		rebellion.enabled = true
		add_behavior(rebellion)


func _ensure_wanderer_behavior() -> void:
	var existing := get_behavior(&"wanderer")
	if existing != null and existing.behavior_id() == &"wanderer":
		wanderer = existing
	else:
		var script := load("res://scripts/campaign/behaviors/campaign_wanderer_behavior.gd")
		wanderer = script.new()
		wanderer.enabled = true
		add_behavior(wanderer)


func _ensure_notable_behavior() -> void:
	var existing := get_behavior(&"notable")
	if existing != null and existing.behavior_id() == &"notable":
		notable = existing
	else:
		var script := load("res://scripts/campaign/behaviors/campaign_notable_behavior.gd")
		notable = script.new()
		notable.enabled = true
		add_behavior(notable)


func _ensure_mercenary_behavior() -> void:
	var existing := get_behavior(&"mercenary")
	if existing != null and existing.behavior_id() == &"mercenary":
		mercenary = existing
	else:
		var script := load("res://scripts/campaign/behaviors/campaign_mercenary_behavior.gd")
		mercenary = script.new()
		add_behavior(mercenary)


func get_recent_log(limit: int = 20) -> Array:
	if world_log == null:
		_ensure_world_log_behavior()
	if world_log == null:
		return []
	return world_log.recent(limit)


func evaluate_defection(clan_id: StringName) -> StringName:
	if defection == null:
		_ensure_defection_behavior()
	if defection == null:
		return &""
	return defection.evaluate_defection(clan_id)


func propose_fief_distribution(
	kingdom_id: StringName,
	settlement_id: StringName,
	claimant_clan_id: StringName = &"",
	vote_duration_days: int = 2
) -> CampaignKingdomDecision:
	if fief_distribution == null:
		_ensure_fief_distribution_behavior()
	if fief_distribution == null:
		return null
	return fief_distribution.propose_fief_distribution(kingdom_id, settlement_id, claimant_clan_id, vote_duration_days)


func distribute_fief(
	kingdom_id: StringName,
	settlement_id: StringName,
	claimant_clan_id: StringName = &""
) -> bool:
	if fief_distribution == null:
		_ensure_fief_distribution_behavior()
	if fief_distribution == null:
		return false
	return fief_distribution.distribute_fief(kingdom_id, settlement_id, claimant_clan_id)


func determine_clan_successor(clan_id: StringName) -> StringName:
	if succession == null:
		_ensure_succession_behavior()
	if succession == null:
		return &""
	return succession.determine_successor(clan_id)


func determine_ruler_candidate(kingdom_id: StringName) -> StringName:
	if succession == null:
		_ensure_succession_behavior()
	if succession == null:
		return &""
	return succession.determine_ruler_candidate(kingdom_id)


func resolve_clan_leader_death(clan_id: StringName, deceased_hero_id: StringName = &"") -> StringName:
	if succession == null:
		_ensure_succession_behavior()
	if succession == null:
		return &""
	return succession.resolve_clan_leader_death(clan_id, deceased_hero_id)


func resolve_kingdom_ruler_death(kingdom_id: StringName, deceased_hero_id: StringName = &"") -> StringName:
	if succession == null:
		_ensure_succession_behavior()
	if succession == null:
		return &""
	return succession.resolve_kingdom_ruler_death(kingdom_id, deceased_hero_id)


func check_kingdom_elimination(kingdom_id: StringName) -> bool:
	if succession == null:
		_ensure_succession_behavior()
	if succession == null:
		return false
	return succession.check_kingdom_elimination(kingdom_id)


func declare_war(faction_a: StringName, faction_b: StringName, reason: String = "") -> CampaignWarState:
	if diplomacy == null:
		_ensure_diplomacy_behavior()
	if diplomacy == null:
		return null
	return diplomacy.declare_war(faction_a, faction_b, reason)


func make_peace(faction_a: StringName, faction_b: StringName, tribute_gold_per_day: int = 0) -> CampaignWarState:
	if diplomacy == null:
		_ensure_diplomacy_behavior()
	if diplomacy == null:
		return null
	return diplomacy.make_peace(faction_a, faction_b, tribute_gold_per_day)


func propose_decision(
	kingdom_id: StringName,
	kind: String,
	target_id: StringName = &"",
	proposer_clan_id: StringName = &"",
	options: Array = [],
	vote_duration_days: int = 2
) -> CampaignKingdomDecision:
	if diplomacy == null:
		_ensure_diplomacy_behavior()
	if diplomacy == null:
		return null
	return diplomacy.propose_decision(kingdom_id, kind, target_id, proposer_clan_id, options, vote_duration_days)


func propose_policy_decision(
	kingdom_id: StringName,
	policy: CampaignPolicy,
	proposer_clan_id: StringName = &"",
	vote_duration_days: int = 2
) -> CampaignKingdomDecision:
	if diplomacy == null:
		_ensure_diplomacy_behavior()
	if diplomacy == null:
		return null
	return diplomacy.propose_policy_decision(kingdom_id, policy, proposer_clan_id, vote_duration_days)


func propose_settlement_claim_decision(
	kingdom_id: StringName,
	settlement_id: StringName,
	claimant_clan_id: StringName = &"",
	vote_duration_days: int = 2
) -> CampaignKingdomDecision:
	if diplomacy == null:
		_ensure_diplomacy_behavior()
	if diplomacy == null:
		return null
	return diplomacy.propose_settlement_claim_decision(kingdom_id, settlement_id, claimant_clan_id, vote_duration_days)


func propose_ruler_election(
	kingdom_id: StringName,
	candidate_clan_id: StringName,
	proposer_clan_id: StringName = &"",
	vote_duration_days: int = 2
) -> CampaignKingdomDecision:
	if diplomacy == null:
		_ensure_diplomacy_behavior()
	if diplomacy == null:
		return null
	return diplomacy.propose_ruler_election(kingdom_id, candidate_clan_id, proposer_clan_id, vote_duration_days)


func propose_alliance_decision(
	kingdom_id: StringName,
	target_kingdom_id: StringName,
	proposer_clan_id: StringName = &"",
	vote_duration_days: int = 2
) -> CampaignKingdomDecision:
	if diplomacy == null:
		_ensure_diplomacy_behavior()
	if diplomacy == null:
		return null
	return diplomacy.propose_alliance_decision(kingdom_id, target_kingdom_id, proposer_clan_id, vote_duration_days)


func propose_non_aggression_pact_decision(
	kingdom_id: StringName,
	target_kingdom_id: StringName,
	proposer_clan_id: StringName = &"",
	vote_duration_days: int = 2
) -> CampaignKingdomDecision:
	if diplomacy == null:
		_ensure_diplomacy_behavior()
	if diplomacy == null:
		return null
	return diplomacy.propose_non_aggression_pact_decision(kingdom_id, target_kingdom_id, proposer_clan_id, vote_duration_days)


func resolve_decision(decision_id: StringName, force_outcome: String = "") -> bool:
	if diplomacy == null:
		_ensure_diplomacy_behavior()
	if diplomacy == null:
		return false
	return diplomacy.resolve_decision(decision_id, force_outcome)


func vote_on_decision(decision_id: StringName, clan_id: StringName, option: String, influence_spent: float = 0.0) -> bool:
	if diplomacy == null:
		_ensure_diplomacy_behavior()
	if diplomacy == null:
		return false
	return diplomacy.vote_decision(decision_id, clan_id, option, influence_spent)


func change_influence(clan_id: StringName, delta: float, reason: String = "") -> float:
	if diplomacy == null:
		_ensure_diplomacy_behavior()
	if diplomacy == null:
		return 0.0
	return diplomacy.change_influence(clan_id, delta, reason)


func add_policy_to_kingdom(kingdom_id: StringName, policy: CampaignPolicy) -> bool:
	if policy_behavior == null:
		_ensure_policy_behavior()
	if policy_behavior == null:
		return false
	return policy_behavior.add_policy(kingdom_id, policy)


func get_policies_for_kingdom(kingdom_id: StringName) -> Array:
	if policy_behavior == null:
		_ensure_policy_behavior()
	if policy_behavior == null:
		return []
	return policy_behavior.get_policies_for_kingdom(kingdom_id)


func get_market(settlement_id: StringName) -> CampaignMarket:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return null
	return economy.get_market(settlement_id)


func player_gold() -> int:
	var party := get_player_party()
	if party != null:
		return maxi(0, party.gold)
	var hero := get_player_hero()
	if hero != null:
		return maxi(0, hero.gold)
	return maxi(0, int(player.get("coins", 0)))


func set_player_gold(amount: int) -> void:
	amount = maxi(0, amount)
	var party := get_player_party()
	if party != null:
		party.gold = amount
	var hero := get_player_hero()
	if hero != null:
		hero.gold = amount
	player["coins"] = amount


func buy_item(settlement_id: StringName, item_id: StringName, quantity: int) -> Dictionary:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return {"ok": false, "reason": "no economy"}
	return economy.buy_item(settlement_id, item_id, quantity, player_hero_id)


func sell_item(settlement_id: StringName, item_id: StringName, quantity: int) -> Dictionary:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return {"ok": false, "reason": "no economy"}
	return economy.sell_item(settlement_id, item_id, quantity, player_hero_id)


func buy_workshop(settlement_id: StringName, workshop_id: StringName) -> Dictionary:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return {"ok": false, "reason": "no economy"}
	return economy.buy_workshop(settlement_id, workshop_id, player_hero_id)


func hire_workshop_manager(settlement_id: StringName, workshop_id: StringName) -> Dictionary:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return {"ok": false, "reason": "no economy"}
	return economy.hire_workshop_manager(settlement_id, workshop_id, player_hero_id)


func take_loan(amount: int, creditor_clan_id: StringName = &"") -> Dictionary:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return {"ok": false, "reason": "no economy"}
	return economy.take_loan(player_hero_id, amount, creditor_clan_id)


func repay_loan(amount: int) -> Dictionary:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return {"ok": false, "reason": "no economy"}
	return economy.repay_loan(player_hero_id, amount)


func player_ledger(limit: int = 40) -> Array:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return []
	return economy.player_ledger(player_hero_id, limit)


func player_loans() -> Array:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return []
	return economy.player_loans(player_hero_id)


func player_contracts() -> Array:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return []
	return economy.player_contracts(player_hero_id)


func available_contracts() -> Array:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return []
	return economy.available_contracts()


func accept_contract(contract_id: StringName) -> Dictionary:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return {"ok": false, "reason": "no economy"}
	return economy.accept_contract(contract_id, player_hero_id)


func deliver_contract(contract_id: StringName) -> Dictionary:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return {"ok": false, "reason": "no economy"}
	return economy.deliver_contract(contract_id, player_hero_id)


func start_building(settlement_id: StringName, building_id: String) -> Dictionary:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return {"ok": false, "reason": "no economy"}
	return economy.start_building(settlement_id, building_id, player_hero_id)


func economy_summary() -> Dictionary:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return {}
	return economy.economy_summary()


func player_choose_battle_mode(event_id: StringName, mode: String) -> void:
	if encounter == null:
		_ensure_encounter_behavior()
	if encounter != null:
		encounter.player_choose_battle_mode(event_id, mode)


func settlement_summary(settlement_id: StringName) -> Dictionary:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return {}
	return economy.settlement_summary(settlement_id)


func recruit_from_settlement(settlement_id: StringName, quantity: int, troop_id: StringName = &"") -> Dictionary:
	if economy == null:
		_ensure_economy_behavior()
	if economy == null:
		return {"ok": false, "reason": "no economy"}
	return economy.recruit_from_settlement(settlement_id, quantity, player_hero_id, troop_id)


func get_clan(clan_id: StringName) -> CampaignClan:
	return registry.get_clan(clan_id)


func get_kingdom(kingdom_id: StringName) -> CampaignKingdom:
	return registry.get_kingdom(kingdom_id)


func heroes() -> Array:
	return registry.heroes.values()


func clans() -> Array:
	return registry.clans.values()


func kingdoms() -> Array:
	return registry.kingdoms.values()


func settlements() -> Array:
	return registry.settlements.values()


func background_cohorts() -> Array:
	return registry.background_cohorts.values()


func named_population() -> int:
	return registry.named_population()


func background_population() -> int:
	return registry.background_population()


func total_population() -> int:
	return registry.total_population()


func _on_hourly_tick(hour_index: int) -> void:
	var hour_of_day := (hour_index - 1) % CampaignClock.HOURS_PER_DAY
	var day_index := int((hour_index - 1) / CampaignClock.HOURS_PER_DAY)
	var dispatched := 0
	for raw_hero in registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if _stagger_bucket(hero.id) == hour_of_day:
			events.daily_tick_hero.emit(hero.id, day_index)
			_hourly_hero_dispatches += 1
			dispatched += 1
			# Call test callback if set
			if test_hero_dispatch_callback != null and test_hero_dispatch_callback.is_valid():
				test_hero_dispatch_callback.call(hero.id, day_index)


func _on_daily_tick(day_index: int) -> void:
	events.daily_tick.emit(day_index)
	for raw_settlement in registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		events.daily_tick_settlement.emit(settlement.id, day_index)
	for raw_clan in registry.clans.values():
		var clan: CampaignClan = raw_clan
		events.daily_tick_clan.emit(clan.id, day_index)
	for raw_kingdom in registry.kingdoms.values():
		var kingdom: CampaignKingdom = raw_kingdom
		events.daily_tick_kingdom.emit(kingdom.id, day_index)


func _stagger_bucket(id: StringName) -> int:
	return int(abs(hash(String(id)))) % CampaignClock.HOURS_PER_DAY


func dispatch_count() -> int:
	return _hourly_hero_dispatches


func save_dict() -> Dictionary:
	return CampaignSerializer.save_to_dict(self)


func save_to_file(path: String) -> Error:
	return CampaignSerializer.save_to_file(self, path)


func load_from_file(path: String) -> Error:
	return CampaignSerializer.load_into_campaign(self, path)


static func from_save_dict(data: Dictionary) -> Campaign:
	return CampaignSerializer.from_save_dict(data)


func validate_invariants() -> Array:
	var errors: Array = []
	if registry.kingdoms.size() != 3:
		errors.append("expected 3 kingdoms, got %d" % registry.kingdoms.size())
	if registry.clans.size() != 8:
		errors.append("expected 8 clans, got %d" % registry.clans.size())
	if registry.heroes.size() != 1000:
		errors.append("expected 1000 named heroes, got %d" % registry.heroes.size())
	if registry.background_population() != 1000:
		errors.append("expected 1000 background people, got %d" % registry.background_population())
	if registry.parties.size() != 1013:
		errors.append("expected 1013 mobile parties (1000 + 13 garrison), got %d" % registry.parties.size())
	if road_links.size() != 24:
		errors.append("expected 24 road links, got %d" % road_links.size())
	if terrain == null:
		errors.append("campaign terrain is missing")
	elif terrain.cells.size() != CampaignTerrain.WIDTH * CampaignTerrain.HEIGHT:
		errors.append("campaign terrain grid has the wrong size")
	if pathfinding == null:
		errors.append("campaign pathfinding is missing")
	if spatial_hash == null:
		errors.append("campaign spatial hash is missing")

	var settlement_count := 0
	var hideout_count := 0
	for raw_settlement in registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement.is_hideout:
			hideout_count += 1
		else:
			settlement_count += 1
		for raw_cohort_id in settlement.background_cohort_ids:
			var cohort := registry.get_background_cohort(StringName(String(raw_cohort_id)))
			if cohort == null:
				errors.append("settlement %s references missing cohort %s" % [settlement.id, raw_cohort_id])
	if settlement_count != 12:
		errors.append("expected 12 settlements, got %d" % settlement_count)
	if hideout_count != 1:
		errors.append("expected 1 hideout, got %d" % hideout_count)

	for raw_party in registry.parties.values():
		var party: CampaignMobileParty = raw_party
		if party.party_kind == CampaignMobileParty.KIND_PLAYER and party.id != player_party_id:
			errors.append("extra player party %s" % party.id)
		if party.current_settlement_id != &"" and registry.get_settlement(party.current_settlement_id) == null:
			errors.append("party %s references missing current settlement %s" % [party.id, party.current_settlement_id])
		if party.target_settlement_id != &"" and registry.get_settlement(party.target_settlement_id) == null:
			errors.append("party %s references missing target settlement %s" % [party.id, party.target_settlement_id])
		if party.home_settlement_id != &"" and registry.get_settlement(party.home_settlement_id) == null:
			errors.append("party %s references missing home settlement %s" % [party.id, party.home_settlement_id])
		if party.leader_hero_id != &"" and registry.get_hero(party.leader_hero_id) == null:
			errors.append("party %s references missing leader %s" % [party.id, party.leader_hero_id])
		if party.owner_clan_id != &"" and registry.get_clan(party.owner_clan_id) == null:
			errors.append("party %s references missing clan %s" % [party.id, party.owner_clan_id])
		if party.path_index < 0 or party.path_index > party.path.size():
			errors.append("party %s has a path index outside its route" % party.id)

	var player_party := get_player_party()
	if player_party == null:
		errors.append("player party is missing")
	elif player_party.party_kind != CampaignMobileParty.KIND_PLAYER:
		errors.append("player party has the wrong kind")

	for raw_road in road_links:
		if not (raw_road is Dictionary):
			errors.append("road link is not a dictionary")
			continue
		var road: Dictionary = raw_road
		if registry.get_settlement(StringName(String(road.get("a", "")))) == null:
			errors.append("road link references missing settlement %s" % road.get("a", ""))
		if registry.get_settlement(StringName(String(road.get("b", "")))) == null:
			errors.append("road link references missing settlement %s" % road.get("b", ""))

	for raw_hero in registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if hero.settlement_id != &"" and registry.get_settlement(hero.settlement_id) == null:
			errors.append("hero %s references missing settlement %s" % [hero.id, hero.settlement_id])
		if hero.clan_id != &"" and registry.get_clan(hero.clan_id) == null:
			errors.append("hero %s references missing clan %s" % [hero.id, hero.clan_id])
		if hero.kingdom_id != &"" and registry.get_kingdom(hero.kingdom_id) == null:
			errors.append("hero %s references missing kingdom %s" % [hero.id, hero.kingdom_id])

	for raw_clan in registry.clans.values():
		var clan: CampaignClan = raw_clan
		if clan.leader_id != &"" and registry.get_hero(clan.leader_id) == null:
			errors.append("clan %s references missing leader %s" % [clan.id, clan.leader_id])
		if clan.kingdom_id != &"" and registry.get_kingdom(clan.kingdom_id) == null:
			errors.append("clan %s references missing kingdom %s" % [clan.id, clan.kingdom_id])

	for raw_kingdom in registry.kingdoms.values():
		var kingdom: CampaignKingdom = raw_kingdom
		if kingdom.ruler_hero_id != &"" and registry.get_hero(kingdom.ruler_hero_id) == null:
			errors.append("kingdom %s references missing ruler %s" % [kingdom.id, kingdom.ruler_hero_id])
		if kingdom.ruler_clan_id != &"" and registry.get_clan(kingdom.ruler_clan_id) == null:
			errors.append("kingdom %s references missing ruling clan %s" % [kingdom.id, kingdom.ruler_clan_id])

	if player_hero_id == &"" or registry.get_hero(player_hero_id) == null:
		errors.append("player hero is missing")
	return errors


func state_hash() -> int:
	return JSON.stringify(save_dict()).hash()

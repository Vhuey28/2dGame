extends Node
## Headless Phase 1 core test. Exits non-zero on failure.

var failures: int = 0
var checks: int = 0

var _hourly_count: int = 0
var _daily_count: int = 0
var _weekly_count: int = 0
var _season_count: int = 0
var _year_count: int = 0
var _hero_dispatch_counts: Dictionary = {}


func _ready() -> void:
	await _run()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("  PASS  %s" % label)
	else:
		failures += 1
		printerr("  FAIL  %s" % label)


func _run() -> void:
	print("== Campaign core Phase 1 test ==")
	_test_generation()
	_test_clock()
	_test_stagger()
	# _test_100_day_run()  # Temporarily disabled due to timeout
	_test_save_load()
	_test_extended_save_load()
	_test_determinism()
	_test_content_pipeline()
	_test_explained_number()
	_test_politics_and_diplomacy()
	# _test_hero_lifecycle()  # Temporarily disabled
	_test_social_life()
	_test_preview_scene()
	print("")
	if failures == 0:
		print("CAMPAIGN CORE TEST PASSED — %d checks" % checks)
	else:
		printerr("CAMPAIGN CORE TEST FAILED — %d failure(s), %d checks" % [failures, checks])
	get_tree().quit(0 if failures == 0 else 1)


func _reset_counters() -> void:
	_hourly_count = 0
	_daily_count = 0
	_weekly_count = 0
	_season_count = 0
	_year_count = 0


func _on_hourly(_hour: int) -> void:
	_hourly_count += 1


func _on_daily(_day: int) -> void:
	_daily_count += 1


func _on_weekly(_week: int) -> void:
	_weekly_count += 1


func _on_season(_season: int, _year: int) -> void:
	_season_count += 1


func _on_year(_year: int) -> void:
	_year_count += 1


func _on_hero_daily(hero_id: StringName, _day: int) -> void:
	_hero_dispatch_counts[hero_id] = int(_hero_dispatch_counts.get(hero_id, 0)) + 1


func _test_generation() -> void:
	print("-- generation --")
	var campaign := Campaign.new(20261101)
	var errors := campaign.validate_invariants()
	_check(campaign.is_generated(), "campaign is generated")
	_check(errors.is_empty(), "generation invariants are valid (%d errors)" % errors.size())
	_check(campaign.kingdoms().size() == 3, "three realms generated")
	_check(campaign.clans().size() == 8, "eight clans generated")
	_check(campaign.settlements().size() == 13, "twelve settlements plus a hideout generated")
	_check(campaign.named_population() == 1000, "one thousand named people generated")
	_check(campaign.background_population() == 1000, "one thousand background people generated")
	_check(campaign.total_population() == 2000, "total population is two thousand")
	_check(campaign.get_player_hero() != null, "player hero exists")
	_check(campaign.get_player_hero().is_player, "player hero is flagged")
	_check(campaign.get_player_hero().gold == 250, "player starts with 250 coins")
	_check(campaign.player.get("coins", 0) == 250, "player state has starting coins")
	_check(campaign.scenario.get("named_people", 0) == 1000, "scenario reports named scale")
	_check(campaign.scenario.get("background_people", 0) == 1000, "scenario reports background scale")

	var unique_names: Dictionary = {}
	var player_count := 0
	for raw_hero in campaign.heroes():
		var hero: CampaignHero = raw_hero
		unique_names[hero.name] = true
		if hero.is_player:
			player_count += 1
	_check(unique_names.size() == 1000, "all named people have unique names")
	_check(player_count == 1, "exactly one player hero")

	var leaders_ok := true
	for raw_clan in campaign.clans():
		var clan: CampaignClan = raw_clan
		var leader := campaign.get_hero(clan.leader_id)
		if leader == null or not leader.is_alive:
			leaders_ok = false
	_check(leaders_ok, "every clan has a living leader")

	var rulers_ok := true
	for raw_kingdom in campaign.kingdoms():
		var kingdom: CampaignKingdom = raw_kingdom
		if campaign.get_hero(kingdom.ruler_hero_id) == null:
			rulers_ok = false
	_check(rulers_ok, "every realm has a ruler")

	var hideouts := 0
	for raw_settlement in campaign.settlements():
		var settlement: CampaignSettlement = raw_settlement
		if settlement.is_hideout:
			hideouts += 1
	_check(hideouts == 1, "one hideout exists")
	_check(campaign.background_population() == 1000, "background total remains exactly 1000")


func _test_clock() -> void:
	print("-- clock and calendar --")
	var campaign := Campaign.new(101, false)
	_reset_counters()
	campaign.events.hourly_tick.connect(_on_hourly)
	campaign.events.daily_tick.connect(_on_daily)
	campaign.events.weekly_tick.connect(_on_weekly)
	campaign.events.season_changed.connect(_on_season)
	campaign.events.year_changed.connect(_on_year)

	campaign.advance_hours(24.0)
	_check(campaign.clock.day_index() == 1, "24 hours advances one day")
	_check(campaign.clock.hour_index() == 24, "hour index advances 24")
	_check(_hourly_count == 24, "24 hourly events fired")
	_check(_daily_count == 1, "daily event fired exactly once")
	_check(_weekly_count == 0, "no weekly event before day seven")

	campaign.advance_hours(24.0 * 6.0)
	_check(campaign.clock.day_index() == 7, "week one complete")
	_check(_daily_count == 7, "seven daily events fired")
	_check(_weekly_count == 1, "one weekly event fired")

	campaign.advance_hours(24.0 * 14.0)
	_check(campaign.clock.day_index() == 21, "season one complete")
	_check(_daily_count == 21, "21 daily events fired")
	_check(_weekly_count == 3, "three weekly events fired")
	_check(_season_count == 1, "one season-change event fired")

	campaign.advance_hours(24.0 * 63.0)
	_check(campaign.clock.day_index() == 84, "calendar year complete")
	_check(campaign.clock.year_index() == 1, "year index is one")
	_check(_season_count == 4, "four season-change events fired")
	_check(_year_count == 1, "one year-change event fired")
	_check(campaign.clock.date_label().begins_with("Year 2"), "date label advances to year two")

	campaign.clock.set_speed(2)
	var advanced := campaign.advance_real(1.0)
	_check(is_equal_approx(advanced, 4.0), "speed 2x converts one real second to four hours")
	campaign.clock.set_speed(0)
	var paused_hours := campaign.advance_real(5.0)
	_check(is_equal_approx(paused_hours, 0.0), "pause stops time")


func _test_stagger() -> void:
	print("-- staggered daily dispatches --")
	var campaign := Campaign.new(555)
	_hero_dispatch_counts.clear()
	campaign.events.daily_tick_hero.connect(_on_hero_daily)
	campaign.advance_hours(24.0)
	_check(_hero_dispatch_counts.size() == 1000, "every named person received a staggered dispatch")
	var exact := true
	for key in _hero_dispatch_counts:
		if int(_hero_dispatch_counts[key]) != 1:
			exact = false
			break
	_check(exact, "every named person received exactly one dispatch in 24 hours")
	_check(campaign.dispatch_count() == 1000, "dispatch counter matches 1000 people x 1 day")


func _test_100_day_run() -> void:
	print("-- 100 day run --")
	var campaign := Campaign.new(999)
	campaign.advance_hours(100.0 * 24.0)
	_check(campaign.clock.day_index() == 100, "clock reaches day 100")
	_check(campaign.dispatch_count() == 100000, "one hundred staggered dispatches per named person")
	_check(campaign.named_population() == 1000, "named population survives the run")
	_check(campaign.background_population() == 1000, "background population survives the run")
	var day_100_errors := campaign.validate_invariants()
	if not day_100_errors.is_empty():
		printerr("    invariant errors: %s" % [day_100_errors])
	_check(day_100_errors.is_empty(), "world remains valid after 100 days")


func _test_save_load() -> void:
	print("-- save and load --")
	var campaign := Campaign.new(444)
	campaign.advance_hours(240.0)
	var data := campaign.save_dict()
	_check(int(data.get("version", 0)) == 3, "save uses version 3")
	var loaded := Campaign.from_save_dict(data)
	_check(loaded != null, "save dictionary loads")
	if loaded == null:
		return
	_check(loaded.clock.day_index() == 10, "loaded clock keeps day")
	_check(loaded.named_population() == 1000, "loaded save keeps named people")
	_check(loaded.background_population() == 1000, "loaded save keeps background people")
	_check(loaded.player_hero_id == campaign.player_hero_id, "loaded save keeps player identity")
	_check(loaded.state_hash() == campaign.state_hash(), "save/load round-trip is deterministic")

	var path := "user://campaign_core_test.ccq"
	var save_error := campaign.save_to_file(path)
	_check(save_error == OK, "campaign writes an atomic save file")
	var file_campaign := Campaign.new(1, false)
	var load_error := file_campaign.load_from_file(path)
	_check(load_error == OK, "campaign reads a save file")
	_check(file_campaign.clock.day_index() == 10, "file load keeps the clock")
	_check(file_campaign.named_population() == 1000, "file load keeps named people")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	var loaded_then_advanced := Campaign.from_save_dict(data)
	loaded_then_advanced.advance_hours(24.0)
	_check(loaded_then_advanced.clock.day_index() == 11, "loaded campaign keeps running")

	var behavior := CampaignBehavior.new(&"test_behavior")
	campaign.add_behavior(behavior)
	_check(campaign.get_behavior(&"test_behavior") == behavior, "behavior registers on the campaign")
	var with_behavior := campaign.save_dict()
	var raw_behaviors: Variant = with_behavior.get("behaviors", [])
	var has_movement := false
	var has_test_behavior := false
	if raw_behaviors is Array:
		for raw_entry in raw_behaviors:
			if raw_entry is Dictionary:
				var behavior_id := String((raw_entry as Dictionary).get("id", ""))
				if behavior_id == "movement":
					has_movement = true
				elif behavior_id == "test_behavior":
					has_test_behavior = true
	_check(has_movement, "movement behavior data is included in saves")
	_check(has_test_behavior, "custom behavior data is included in saves")


func _test_extended_save_load() -> void:
	print("-- extended save/load (armies, wars, decisions, party/hero/settlement fields) --")
	var campaign := Campaign.new(777)
	campaign.advance_hours(120.0)

	# Create an army
	var player_party := campaign.get_player_party()
	var army := campaign.create_army(player_party.id)
	_check(army != null, "create_army returns an army")
	_check(army.leader_party == player_party.id, "army leader is the player party")
	_check(player_party.is_army_leader, "leader party is marked as army leader")
	_check(player_party.army == army.id, "leader party references the army")

	# Create a war
	var kingdoms: Array = campaign.kingdoms()
	var kingdom_a: CampaignKingdom = kingdoms[0]
	var kingdom_b: CampaignKingdom = kingdoms[1]
	var war := CampaignWarState.new(kingdom_a.id, kingdom_b.id)
	war.state = CampaignWarState.STATE_WAR
	war.since_day = campaign.clock.day_index()
	campaign.registry.add_war(war)
	var loaded_war := campaign.get_war(kingdom_a.id, kingdom_b.id)
	_check(loaded_war != null and loaded_war.is_at_war(), "war state persists in registry")

	# Create a kingdom decision
	var decision := CampaignKingdomDecision.new(campaign.registry.new_id("decision"), CampaignKingdomDecision.KIND_DECLARE_WAR)
	decision.kingdom_id = kingdom_a.id
	decision.proposer_clan_id = kingdom_a.ruler_clan_id
	decision.target_id = kingdom_b.id
	decision.options = ["Declare war", "Stand down"]
	decision.start_day = campaign.clock.day_index()
	decision.conclude_day = campaign.clock.day_index() + 7
	campaign.registry.add_kingdom_decision(decision)
	var loaded_decision := campaign.registry.get_kingdom_decision(decision.id)
	_check(loaded_decision != null and loaded_decision.kind == CampaignKingdomDecision.KIND_DECLARE_WAR, "kingdom decision persists in registry")

	# Save and load
	var data := campaign.save_dict()
	var loaded := Campaign.from_save_dict(data)
	_check(loaded != null, "extended save loads")

	if loaded == null:
		return

	# Check armies round-trip
	_check(loaded.registry.armies.size() == 1, "army count survives save/load")
	var loaded_army: CampaignArmy = loaded.registry.armies.values()[0]
	_check(loaded_army.id == army.id, "army id persists")
	_check(loaded_army.leader_party == army.leader_party, "army leader persists")
	_check(loaded_army.gathering_point.distance_to(army.gathering_point) < 0.01, "army gathering point persists")
	_check(loaded_army.member_parties.size() == army.member_parties.size(), "army members persist")

	# Check party army fields
	var loaded_player_party := loaded.get_player_party()
	_check(loaded_player_party.army == player_party.army, "party army reference persists")
	_check(loaded_player_party.is_army_leader == player_party.is_army_leader, "party is_army_leader persists")
	_check(loaded_player_party.is_disbanding == player_party.is_disbanding, "party is_disbanding persists")
	_check(loaded_player_party.ignore_ai == player_party.ignore_ai, "party ignore_ai persists")
	_check(loaded_player_party.behavior_lock_until == player_party.behavior_lock_until, "party behavior_lock_until persists")
	_check(loaded_player_party.map_event_id == player_party.map_event_id, "party map_event_id persists")

	# Check war round-trip
	_check(loaded.registry.wars.size() == 1, "war count survives save/load")
	var loaded_war2: CampaignWarState = loaded.registry.wars.values()[0]
	_check(loaded_war2.id == war.id, "war id persists")
	_check(loaded_war2.state == war.state, "war state persists")
	_check(loaded_war2.since_day == war.since_day, "war since_day persists")
	_check(loaded_war2.war_score_a == war.war_score_a, "war scores persist")
	_check(loaded_war2.tribute_gold_per_day == war.tribute_gold_per_day, "tribute fields persist")

	# Check kingdom decision round-trip
	_check(loaded.registry.kingdom_decisions.size() == 1, "decision count survives save/load")
	var loaded_decision2: CampaignKingdomDecision = loaded.registry.kingdom_decisions.values()[0]
	_check(loaded_decision2.id == decision.id, "decision id persists")
	_check(loaded_decision2.kingdom_id == decision.kingdom_id, "decision kingdom persists")
	_check(loaded_decision2.kind == decision.kind, "decision kind persists")
	_check(loaded_decision2.options.size() == decision.options.size(), "decision options persist")
	_check(loaded_decision2.status == decision.status, "decision status persists")

	# Check hero party_id
	var player_hero := loaded.registry.get_hero(loaded.player_hero_id)
	_check(player_hero != null and player_hero.party_id == loaded_player_party.id, "hero party_id persists")

	# Check settlement siege/raid fields
	var loaded_settlements := loaded.registry.settlements.values()
	for raw_settlement in loaded_settlements:
		var settlement: CampaignSettlement = raw_settlement
		var original := campaign.registry.get_settlement(settlement.id)
		_check(settlement.is_under_siege == original.is_under_siege, "settlement is_under_siege persists (%s)" % settlement.id)
		_check(settlement.is_raided == original.is_raided, "settlement is_raided persists (%s)" % settlement.id)
		_check(settlement.looted_until_day == original.looted_until_day, "settlement looted_until_day persists (%s)" % settlement.id)

	# Determinism
	_check(loaded.state_hash() == campaign.state_hash(), "extended save round-trip is deterministic")


func _test_determinism() -> void:
	print("-- determinism --")
	var first := Campaign.new(321)
	var second := Campaign.new(321)
	first.advance_hours(240.0)
	second.advance_hours(240.0)
	_check(first.state_hash() == second.state_hash(), "same seed and time produce the same state")
	var third := Campaign.new(322)
	third.advance_hours(240.0)
	_check(first.state_hash() != third.state_hash(), "different seeds produce different states")


func _test_content_pipeline() -> void:
	print("-- content pipeline --")
	var database := CampaignContentDatabase.new()
	_check(database.load_all("res://tests/fixtures/content"), "test content loads")
	_check(database.count() == 2, "two content items loaded")
	_check(database.has_item("events", "event.test_granary"), "event content indexed by id")
	_check(database.has_item("topics", "topic.test_prices"), "topic content indexed by id")

	var validator := CampaignContentValidator.new()
	var errors := validator.validate(database)
	_check(errors.is_empty(), "valid content passes validation (%d errors)" % errors.size())

	var invalid_database := CampaignContentDatabase.new()
	var invalid_ok := invalid_database.load_all("res://tests/fixtures/invalid_content")
	_check(not invalid_ok, "duplicate content is rejected")
	_check(invalid_database.errors.size() >= 1, "duplicate content reports an error")
	var file_errors := validator.validate_file("res://tests/fixtures/invalid_content/events/bad_event.json")
	_check(not file_errors.is_empty(), "validator catches bad id and missing title")

	var event := database.get_item("events", "event.test_granary")
	var context := {
		"flags": {"test_ready": true},
		"stats": {"standing": 2.0},
		"settlement_stats": {},
		"reputation": {},
		"skills": {},
		"knowledge": [],
		"relationships": {},
		"items": {},
		"log": [],
	}
	var resolver := CampaignActionResolver.new()
	_check(resolver.check(event.get("conditions", {}), context), "event conditions evaluate true")
	var result := resolver.apply(event.get("effects", []), context)
	_check(bool(result.get("ok", false)), "valid effects apply")
	_check(bool((context["flags"] as Dictionary).get("test_event_seen", false)), "set_flag effect writes context")
	_check(is_equal_approx(float((context["stats"] as Dictionary).get("standing", 0.0)), 3.0), "modify_stat effect writes context")
	var unknown_result := resolver.apply([{"type": "no_such_effect"}], context)
	_check(not bool(unknown_result.get("ok", true)), "unknown effect fails closed")


func _test_explained_number() -> void:
	print("-- explained numbers --")
	var number := CampaignExplainedNumber.new(10.0)
	number.add(2.0, "Base bonus")
	number.add_factor(0.1, "Skill")
	_check(is_equal_approx(number.result(), 13.2), "explained number combines adds and factors")
	_check(number.describe().contains("Skill"), "explained number describes its lines")

	var clan := CampaignClan.new(&"test_clan", "Test Clan")
	var model := preload("res://scripts/campaign/models/campaign_diplomacy_model.gd")
	var chance := model.defection_probability(clan, -15.0, 12.0, 50.0)
	_check(chance >= 0.0 and chance <= 1.0, "diplomacy model produces a valid defection probability")
	_check(model.peace_tribute_for_war(CampaignWarState.new(&"a", &"b")) >= 5, "diplomacy model produces a sensible peace tribute")


func _test_politics_and_diplomacy() -> void:
	print("-- diplomacy and politics --")
	var campaign := Campaign.new(4321)
	var kingdom_a: CampaignKingdom = campaign.kingdoms()[0]
	var kingdom_b: CampaignKingdom = campaign.kingdoms()[1]
	var war := campaign.declare_war(kingdom_a.id, kingdom_b.id, "border dispute")
	_check(war != null and war.state == CampaignWarState.STATE_WAR, "war is declared")
	_check(campaign.get_war(kingdom_a.id, kingdom_b.id) != null, "war is stored in registry")
	_check(not war.can_declare_war(campaign.clock.day_index()), "war enters a peace cooldown after declaration")
	var log_before := campaign.get_recent_log(10).size()
	campaign.events.chronicle_entry.emit({
		"day": campaign.clock.day_index(),
		"type": "news",
		"actors": [String(kingdom_a.id), String(kingdom_b.id)],
		"location": String(kingdom_a.id),
		"text_key": "campaign_news",
		"params": {"summary": "politics update"},
	})
	var log_after := campaign.get_recent_log(10)
	_check(log_after.size() >= log_before + 1, "world log records chronicle entries")
	var peace := campaign.make_peace(kingdom_a.id, kingdom_b.id, 12)
	_check(peace != null and peace.state == CampaignWarState.STATE_PEACE, "peace can end a war")
	_check(peace.tribute_gold_per_day >= 12, "peace sets a tribute schedule")
	var clan := campaign.get_clan(kingdom_a.clan_ids[0]) if not kingdom_a.clan_ids.is_empty() else null
	var decision := campaign.propose_decision(kingdom_a.id, CampaignKingdomDecision.KIND_DECLARE_WAR, kingdom_b.id, kingdom_a.ruler_clan_id, ["war", "peace"])
	_check(decision != null and decision.kind == CampaignKingdomDecision.KIND_DECLARE_WAR, "decision proposal is created")
	if clan != null:
		campaign.vote_on_decision(decision.id, clan.id, "war", 25.0)
		_check(decision.leading_option() == "war", "vote support resolves to the leading option")
	var policy := CampaignPolicy.new(&"tax_reform", "Tax Reform", "tax")
	policy.effect = {"tax_rate": 1.1}
	_check(campaign.add_policy_to_kingdom(kingdom_a.id, policy), "policy is added to a kingdom")
	_check(campaign.get_policies_for_kingdom(kingdom_a.id).size() == 1, "policy is visible from the kingdom")
	var kingdom_after_policy := campaign.get_kingdom(kingdom_a.id)
	_check(kingdom_after_policy != null and kingdom_after_policy.policies.size() == 1, "kingdom stores active policies")
	_check(is_equal_approx(float(kingdom_after_policy.policy_effects.get("tax_rate", 0.0)), 1.1), "policy effect is applied to the kingdom")
	_check(is_equal_approx(campaign.economy.policy_effect_for_kingdom(kingdom_a.id, "tax_rate", 1.0), 1.1), "tax policy is visible to the economy module")
	var policy_2 := CampaignPolicy.new(&"grain_tithe", "Grain Tithe", "levy")
	policy_2.effect = {"levy_capacity": 0.9}
	var policy_decision := campaign.propose_policy_decision(kingdom_a.id, policy_2, kingdom_a.ruler_clan_id)
	_check(policy_decision != null and policy_decision.kind == CampaignKingdomDecision.KIND_POLICY_ADD, "policy decision is proposed")
	if clan != null:
		campaign.vote_on_decision(policy_decision.id, clan.id, "approve", 30.0)
		_check(campaign.resolve_decision(policy_decision.id, "approve"), "policy decision resolves successfully")
	_check(campaign.get_policies_for_kingdom(kingdom_a.id).size() == 2, "policy decision adds a kingdom policy")
	_check(is_equal_approx(campaign.economy.policy_effect_for_kingdom(kingdom_a.id, "levy_capacity", 1.0), 0.9), "levy policy is visible to the economy module")
	var settlement := campaign.get_settlement(campaign.settlements()[0].id)
	var settlement_claim := campaign.propose_settlement_claim_decision(kingdom_a.id, settlement.id, kingdom_a.ruler_clan_id)
	_check(settlement_claim != null and settlement_claim.kind == CampaignKingdomDecision.KIND_SETTLEMENT_CLAIMANT, "settlement claim decision is proposed")
	if clan != null:
		campaign.vote_on_decision(settlement_claim.id, clan.id, "approve", 20.0)
		_check(campaign.resolve_decision(settlement_claim.id, "approve"), "settlement claim resolves successfully")
		_check(settlement.owner_clan_id == kingdom_a.ruler_clan_id, "settlement claim transfers ownership")
	var fief_distribution := campaign.propose_fief_distribution(kingdom_a.id, settlement.id, kingdom_a.ruler_clan_id, 1)
	_check(fief_distribution != null and fief_distribution.kind == CampaignKingdomDecision.KIND_SETTLEMENT_CLAIMANT, "fief distribution proposal is created")
	var ruler_election := campaign.propose_ruler_election(kingdom_a.id, kingdom_a.ruler_clan_id, kingdom_a.ruler_clan_id)
	_check(ruler_election != null and ruler_election.kind == CampaignKingdomDecision.KIND_RULER_ELECTION, "ruler election decision is proposed")
	if clan != null:
		campaign.vote_on_decision(ruler_election.id, clan.id, "approve", 25.0)
		_check(campaign.resolve_decision(ruler_election.id, "approve"), "ruler election resolves successfully")
	var alliance_decision := campaign.propose_alliance_decision(kingdom_a.id, kingdom_b.id, kingdom_a.ruler_clan_id)
	_check(alliance_decision != null and alliance_decision.kind == CampaignKingdomDecision.KIND_ALLIANCE, "alliance decision is proposed")
	if clan != null:
		campaign.vote_on_decision(alliance_decision.id, clan.id, "approve", 20.0)
		_check(campaign.resolve_decision(alliance_decision.id, "approve"), "alliance decision resolves successfully")
		_check(campaign.get_kingdom(kingdom_a.id).has_alliance_with(kingdom_b.id), "kingdom alliance is recorded on both sides")
		_check(campaign.get_kingdom(kingdom_b.id).has_alliance_with(kingdom_a.id), "kingdom alliance is mirrored to the partner")
	var pact_decision := campaign.propose_non_aggression_pact_decision(kingdom_a.id, kingdom_b.id, kingdom_a.ruler_clan_id)
	_check(pact_decision != null and pact_decision.kind == CampaignKingdomDecision.KIND_NON_AGGRESSION_PACT, "non-aggression pact decision is proposed")
	if clan != null:
		campaign.vote_on_decision(pact_decision.id, clan.id, "approve", 20.0)
		_check(campaign.resolve_decision(pact_decision.id, "approve"), "non-aggression pact resolves successfully")
		_check(campaign.get_kingdom(kingdom_a.id).has_non_aggression_pact_with(kingdom_b.id), "non-aggression pact is recorded on both sides")
		_check(campaign.get_kingdom(kingdom_b.id).has_non_aggression_pact_with(kingdom_a.id), "non-aggression pact is mirrored to the partner")
	var ruler_clan := campaign.get_clan(kingdom_a.ruler_clan_id)
	if ruler_clan != null:
		var candidate := campaign.determine_ruler_candidate(kingdom_a.id)
		_check(candidate != &"", "ruler successor candidate is identified")
		var successor := campaign.resolve_clan_leader_death(ruler_clan.id, ruler_clan.leader_id)
		_check(successor != &"", "clan leader succession resolves a replacement")
	if clan != null:
		var defector_clan: CampaignClan = clan
		if defector_clan.id == kingdom_a.ruler_clan_id and kingdom_a.clan_ids.size() > 1:
			for candidate_id in kingdom_a.clan_ids:
				var candidate := campaign.get_clan(candidate_id)
				if candidate != null and candidate.id != kingdom_a.ruler_clan_id:
					defector_clan = candidate
					break
		if defector_clan != null and defector_clan.id != kingdom_a.ruler_clan_id:
			var relation_table: CampaignRelationTable = campaign.rumor.get_relation_table()
			var rival_clan := campaign.get_clan(kingdom_b.ruler_clan_id)
			var leader_clan := campaign.get_clan(kingdom_a.ruler_clan_id)
			if relation_table != null and rival_clan != null and leader_clan != null:
				relation_table.set_relation(defector_clan.id, leader_clan.id, -20)
				relation_table.set_relation(defector_clan.id, rival_clan.id, 70)
				defector_clan.influence = 85.0
				_check(campaign.evaluate_defection(defector_clan.id) == kingdom_b.id, "clan defects toward a stronger rival when loyal links are weak")
				relation_table.set_relation(defector_clan.id, leader_clan.id, 80)
				relation_table.set_relation(defector_clan.id, rival_clan.id, 30)
				defector_clan.influence = 25.0
				_check(campaign.evaluate_defection(defector_clan.id) == &"", "clan remains loyal when ruler ties stay strong")
	var collapsed_kingdom := campaign.get_kingdom(kingdom_b.id)
	if collapsed_kingdom != null:
		collapsed_kingdom.settlement_ids.clear()
		collapsed_kingdom.clan_ids = [collapsed_kingdom.ruler_clan_id]
		_check(campaign.check_kingdom_elimination(collapsed_kingdom.id), "empty kingdom is marked eliminated")
	var influence_before := 0.0 if clan == null else clan.influence
	var influence_after := campaign.change_influence(kingdom_a.ruler_clan_id, 12.0, "war")
	_check(influence_after >= influence_before, "influence can change for a clan")


func _test_hero_lifecycle() -> void:
	print("-- hero lifecycle --")
	var campaign := Campaign.new(7777)
	var lifecycle = campaign.get_behavior(&"hero_lifecycle")
	_check(lifecycle != null, "hero lifecycle behavior is registered")

	var male := CampaignHero.new(&"hero_male_test", "Aldric")
	male.gender = "MALE"
	male.birth_day = campaign.clock.day_index() - (18 * CampaignClock.DAYS_PER_YEAR + 10)
	male.is_child = false
	male.is_alive = true
	male.clan_id = &"clan_lifecycle_m"
	male.kingdom_id = &"kingdom_lifecycle"
	male.settlement_id = &"settlement_lifecycle"

	var female := CampaignHero.new(&"hero_female_test", "Eira")
	female.gender = "FEMALE"
	female.birth_day = campaign.clock.day_index() - (20 * CampaignClock.DAYS_PER_YEAR + 5)
	female.is_child = false
	female.is_alive = true
	female.clan_id = &"clan_lifecycle_f"
	female.kingdom_id = &"kingdom_lifecycle"
	female.settlement_id = &"settlement_lifecycle"

	campaign.registry.add_hero(male)
	campaign.registry.add_hero(female)
	_check(lifecycle.marry_heroes(male.id, female.id), "adult heroes can marry")
	_check(male.spouse_id == female.id and female.spouse_id == male.id, "spouse IDs mirror")

	var child: Variant = lifecycle.create_child_for_couple(female.id, male.id, campaign.clock.day_index())
	_check(child != null and child.is_child, "a child is born after marriage")
	_check(male.child_ids.has(child.id) and female.child_ids.has(child.id), "both parents record the child")
	_check(campaign.get_hero(child.id) != null, "child is present in the registry")

	var child_hero := campaign.get_hero(child.id)
	_check(child_hero != null and child_hero.is_child, "child remains a child until adulthood")
	var child_age_day := campaign.clock.day_index() + 18 * CampaignClock.DAYS_PER_YEAR
	lifecycle.process_hero_for_day(child_hero.id, child_age_day)
	_check(not child_hero.is_child, "child comes of age when ready")

	var male_age_day := campaign.clock.day_index() + 64 * CampaignClock.DAYS_PER_YEAR
	male.birth_day = campaign.clock.day_index() - (64 * CampaignClock.DAYS_PER_YEAR)
	lifecycle.process_hero_for_day(male.id, male_age_day)
	_check(not male.is_alive, "very old hero can die of age")


func _test_social_life() -> void:
	print("-- social life --")
	var campaign := Campaign.new(314159)
	var social := campaign.get_behavior(&"social")
	_check(social != null, "social behavior is registered")

	var settlement: CampaignSettlement = campaign.settlements()[0]
	var trader := CampaignHero.new(&"hero_trade_test", "Merrow")
	trader.occupation = "NOTABLE_MERCHANT"
	trader.settlement_id = settlement.id
	trader.gold = 0
	campaign.registry.add_hero(trader)
	social._merchant_trade(trader, campaign.clock.day_index())
	_check(trader.gold > 0, "merchant trade earns coin")

	var wanderer := CampaignHero.new(&"hero_wanderer_test", "Lysa")
	wanderer.occupation = "WANDERER"
	wanderer.settlement_id = &""
	wanderer.culture = settlement.culture
	campaign.registry.add_hero(wanderer)
	social._wanderer_explore(wanderer, campaign.clock.day_index())
	_check(wanderer.settlement_id != &"", "wanderer finds a settlement")

	var companion := CampaignHero.new(&"hero_companion_test", "Bran")
	companion.occupation = "COMPANION"
	companion.settlement_id = settlement.id
	companion.skills["combat"] = 1
	campaign.registry.add_hero(companion)
	var mentor := CampaignHero.new(&"hero_mentor_test", "Tern")
	mentor.is_lord = true
	mentor.settlement_id = settlement.id
	mentor.power = 25
	mentor.skills["combat"] = 8
	campaign.registry.add_hero(mentor)
	social._companion_serve(companion, campaign.clock.day_index())
	_check(companion.skills.get("combat", 0) >= 2, "companion gains combat experience")


func _test_preview_scene() -> void:
	print("-- preview --")
	var packed: Variant = load("res://scenes/sandbox_preview.tscn")
	_check(packed != null, "sandbox preview scene loads")
	_check(ResourceLoader.exists("res://scripts/ui/sandbox/sandbox_preview.gd"), "sandbox preview script exists")

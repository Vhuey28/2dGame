extends Node
## Phase 4 auto-resolve acceptance checks.

const SIMULATIONS := 1000

var failures: int = 0
var checks: int = 0
var _model := CampaignAutoResolveModel.new()


func _ready() -> void:
	_test_equal_forces()
	_test_two_to_one_advantage()
	_test_preexisting_wounds()
	_test_hero_casualty_results()
	_test_battle_result_application()
	_test_multi_party_resolution()
	_test_loot_application()
	_test_allied_parties_join()
	_test_flee_speed_is_bounded()
	if failures == 0:
		print("CAMPAIGN COMBAT TEST PASSED — %d checks" % checks)
		get_tree().quit(0)
	else:
		printerr("CAMPAIGN COMBAT TEST FAILED — %d/%d checks failed" % [failures, checks])
		get_tree().quit(1)


func _test_equal_forces() -> void:
	var attacker_wins := 0
	var casualties_valid := true
	for index in range(SIMULATIONS):
		var result := _simulate(40, 40, index + 10000)
		if result["winner_side"] == "attacker":
			attacker_wins += 1
		casualties_valid = casualties_valid and _casualties_within_bound(result, 40, 40)
	var win_rate := float(attacker_wins) / float(SIMULATIONS)
	_check(win_rate >= 0.45 and win_rate <= 0.55, "Equal-force win rate stays within 45-55%% (%.3f)" % win_rate)
	_check(casualties_valid, "Equal-force casualties stay non-negative and within starting strength")


func _test_two_to_one_advantage() -> void:
	var attacker_wins := 0
	var casualties_valid := true
	for index in range(SIMULATIONS):
		var result := _simulate(100, 50, index + 20000)
		if result["winner_side"] == "attacker":
			attacker_wins += 1
		casualties_valid = casualties_valid and _casualties_within_bound(result, 100, 50)
	var win_rate := float(attacker_wins) / float(SIMULATIONS)
	_check(win_rate > 0.85, "Two-to-one force wins exceed 85%% (%.3f)" % win_rate)
	_check(casualties_valid, "Two-to-one casualties stay non-negative and within starting strength")


func _test_preexisting_wounds() -> void:
	var casualties_valid := true
	for index in range(100):
		var attacker := _make_party(&"wounded_attacker", 40, 0)
		var defender := _make_party(&"wounded_defender", 40, 0)
		attacker.troops.wound(&"test_infantry", 10)
		defender.troops.wound(&"test_infantry", 10)
		var rng := RandomNumberGenerator.new()
		rng.seed = index + 30000
		var result := _model.simulate(attacker, defender, rng)
		casualties_valid = casualties_valid and _casualties_within_bound(result, 30, 30)
	_check(casualties_valid, "Pre-existing wounded troops are excluded from battle casualties")


func _test_hero_casualty_results() -> void:
	var attacker := _make_party(&"hero_test_attacker", 40, 100)
	var defender := _make_party(&"hero_test_defender", 40, 80)
	attacker.leader_hero_id = &"attacker_hero"
	defender.leader_hero_id = &"defender_hero"
	var rng := RandomNumberGenerator.new()
	rng.seed = 789123
	var result := _model.simulate(attacker, defender, rng)
	var losing_side := "defender" if result["winner_side"] == "attacker" else "attacker"
	var winning_side := "attacker" if losing_side == "defender" else "defender"
	var losing_heroes: Array = result["%s_hero_casualties" % losing_side]
	var winning_heroes: Array = result["%s_hero_casualties" % winning_side]
	var expected_hero := defender.leader_hero_id if losing_side == "defender" else attacker.leader_hero_id
	_check(
		losing_heroes.size() == 1
		and losing_heroes[0].get("hero_id", "") == String(expected_hero)
		and losing_heroes[0].get("outcome", "") in ["wounded", "captured", "killed"]
		and winning_heroes.is_empty(),
		"Only the losing leader receives a valid hero casualty outcome"
	)
	var expected_loot := 24 if losing_side == "defender" else 30
	_check(result["loot"] == expected_loot, "Auto-resolve reports loot without mutating party purses")
	_check(attacker.gold == 100 and defender.gold == 80, "Auto-resolve leaves party gold unchanged")


func _test_loot_application() -> void:
	var campaign := Campaign.new(4567)
	var encounter := CampaignEncounterBehavior.new()
	encounter.campaign = campaign
	var winner_a := CampaignMobileParty.new(&"loot_winner_a")
	winner_a.party_kind = CampaignMobileParty.KIND_BANDIT
	var winner_b := CampaignMobileParty.new(&"loot_winner_b")
	var loser := CampaignMobileParty.new(&"loot_loser")
	winner_a.gold = 50
	winner_b.gold = 70
	loser.gold = 100
	campaign.registry.add_party(winner_a)
	campaign.registry.add_party(winner_b)
	campaign.registry.add_party(loser)
	var event := CampaignMapEvent.new(&"loot_event")
	event.add_attacker(winner_a.id)
	event.add_attacker(winner_b.id)
	event.add_defender(loser.id)
	encounter._apply_loot(event, {"loot": 31}, "attacker")
	_check(
		loser.gold == 69 and winner_a.gold == 66 and winner_b.gold == 85,
		"Loot is removed from the loser and distributed exactly once"
	)
	_check(
		int(winner_a.ai_state.get("bandit_loot_gold", 0)) == 16,
		"Bandit parties track recovered battle loot"
	)


func _test_allied_parties_join() -> void:
	var campaign := Campaign.new(3210)
	var encounter := CampaignEncounterBehavior.new()
	encounter.campaign = campaign
	var attacker := CampaignMobileParty.new(&"join_attacker")
	attacker.kingdom_id = &"kingdom_a"
	var defender := CampaignMobileParty.new(&"join_defender")
	defender.kingdom_id = &"kingdom_b"
	var ally := CampaignMobileParty.new(&"join_ally")
	ally.kingdom_id = &"kingdom_a"
	ally.position = Vector2(100010, 100000)
	var neutral := CampaignMobileParty.new(&"join_neutral")
	neutral.kingdom_id = &"kingdom_c"
	neutral.position = Vector2(100020, 100000)
	for party in [attacker, defender, ally, neutral]:
		campaign.registry.add_party(party)

	var event := CampaignMapEvent.new(&"join_event", CampaignMapEvent.TYPE_ENCOUNTER, Vector2(100000, 100000))
	event.attacker_faction = &"kingdom_a"
	event.defender_faction = &"kingdom_b"
	event.add_attacker(attacker.id)
	event.add_defender(defender.id)
	encounter._try_join_nearby_parties(event)
	_check(
		event.attacker_parties.has(ally.id)
		and not event.get_all_parties().has(neutral.id)
		and ally.ai_state.get("map_event_id", "") == String(event.id),
		"Nearby allies join the matching side while neutral parties stay out"
	)


func _test_flee_speed_is_bounded() -> void:
	var campaign := Campaign.new(6543)
	var encounter := CampaignEncounterBehavior.new()
	encounter.campaign = campaign
	var party := CampaignMobileParty.new(&"fleeing_party")
	party.speed = 12.0
	campaign.registry.add_party(party)
	encounter._start_fleeing(party, Vector2(-100, 0))
	encounter._process_fleeing_parties(1.0)
	encounter._process_fleeing_parties(1.0)
	var fleeing_speed := party.speed
	party.position = Vector2(801, 0)
	encounter._process_fleeing_parties(1.0)
	_check(
		is_equal_approx(fleeing_speed, 18.0)
		and not party.ai_state.get("fleeing", false)
		and is_equal_approx(party.speed, 12.0),
		"Fleeing applies one speed boost and restores normal speed on escape"
	)


func _test_multi_party_resolution() -> void:
	var campaign := Campaign.new(8765)
	var encounter := CampaignEncounterBehavior.new()
	encounter.campaign = campaign
	var attackers: Array[CampaignMobileParty] = []
	var defenders: Array[CampaignMobileParty] = []
	for index in range(2):
		var attacker := _make_party(StringName("group_attacker_%d" % index), 40, 100)
		var defender := _make_party(StringName("group_defender_%d" % index), 40, 100)
		attacker.leader_hero_id = StringName("group_attacker_hero_%d" % index)
		defender.leader_hero_id = StringName("group_defender_hero_%d" % index)
		attackers.append(attacker)
		defenders.append(defender)
		campaign.registry.add_party(attacker)
		campaign.registry.add_party(defender)
	var event := CampaignMapEvent.new(&"group_event", CampaignMapEvent.TYPE_ENCOUNTER, Vector2(640, 400))
	for party in attackers:
		event.add_attacker(party.id)
	for party in defenders:
		event.add_defender(party.id)

	encounter._resolve_event_auto(event)
	var result: Dictionary = event.battle_result
	var attacker_casualties: Dictionary = result.get("attacker_casualties", {})
	var defender_casualties: Dictionary = result.get("defender_casualties", {})
	var attacker_allocations: Dictionary = result.get("attacker_party_casualties", {})
	var defender_allocations: Dictionary = result.get("defender_party_casualties", {})
	_check(
		attacker_allocations.size() == attackers.size() and defender_allocations.size() == defenders.size(),
		"Combined battles produce participant-specific casualty allocations"
	)
	_check(
		_casualty_totals_match(attacker_casualties, attacker_allocations)
		and _casualty_totals_match(defender_casualties, defender_allocations),
		"Participant casualty allocations preserve each side's totals"
	)
	var losing_side := "defender" if result.get("winner_side", "") == "attacker" else "attacker"
	var expected_loser_heroes: Array[StringName] = []
	var losing_parties: Array[CampaignMobileParty] = defenders if losing_side == "defender" else attackers
	for party in losing_parties:
		expected_loser_heroes.append(party.leader_hero_id)
	var hero_casualties: Array = result.get("%s_hero_casualties" % losing_side, [])
	var recorded_hero_ids: Array[StringName] = []
	for raw_casualty in hero_casualties:
		var casualty: Dictionary = raw_casualty
		recorded_hero_ids.append(StringName(String(casualty.get("hero_id", ""))))
	_check(
		hero_casualties.size() == expected_loser_heroes.size()
		and recorded_hero_ids.has(expected_loser_heroes[0])
		and recorded_hero_ids.has(expected_loser_heroes[1]),
		"Combined battles resolve hero casualties for every losing participant leader"
	)

	var winner_side := String(result.get("winner_side", ""))
	var winner_gold_before := _party_gold_total(attackers if winner_side == "attacker" else defenders)
	var loser_gold_before := _party_gold_total(defenders if winner_side == "attacker" else attackers)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9876
	encounter._apply_event_result(event, rng)
	var winner_gold_after := _party_gold_total(attackers if winner_side == "attacker" else defenders)
	var loser_gold_after := _party_gold_total(defenders if winner_side == "attacker" else attackers)
	_check(
		winner_gold_after - winner_gold_before == int(result.get("loot", 0))
		and loser_gold_before - loser_gold_after == int(result.get("loot", 0)),
		"Multi-party loot transfers the reported total exactly once"
	)


func _casualty_totals_match(totals: Dictionary, allocations: Dictionary) -> bool:
	var allocated := {"killed": 0, "wounded": 0, "captured": 0}
	for raw_party_casualties in allocations.values():
		var party_casualties: Dictionary = raw_party_casualties
		for kind in allocated:
			allocated[kind] = int(allocated[kind]) + int(party_casualties.get(kind, 0))
	for kind in allocated:
		if int(allocated[kind]) != int(totals.get(kind, 0)):
			return false
	return true


func _party_gold_total(parties: Array) -> int:
	var total := 0
	for party in parties:
		total += (party as CampaignMobileParty).gold
	return total


func _test_battle_result_application() -> void:
	var campaign := Campaign.new(7654)
	var encounter := CampaignEncounterBehavior.new()
	encounter.campaign = campaign
	var attacker := _make_party(&"result_attacker", 20, 0)
	var defender := _make_party(&"result_defender", 20, 0)
	campaign.registry.add_party(attacker)
	campaign.registry.add_party(defender)
	var event := CampaignMapEvent.new(&"result_event")
	event.add_attacker(attacker.id)
	event.add_defender(defender.id)
	var rng := RandomNumberGenerator.new()
	rng.seed = 24680
	event.battle_result = {
		"winner_side": "attacker",
		"attacker_casualties": {"killed": 2, "wounded": 3, "captured": 0},
		"defender_casualties": {"killed": 4, "wounded": 5, "captured": 2},
	}
	encounter._apply_event_result(event, rng)
	_check(
		attacker.troops.total_count() == 18 and attacker.troops.wounded_count() == 3,
		"Battle aftermath applies casualties to the winning side"
	)
	_check(
		defender.troops.total_count() == 14 and defender.troops.wounded_count() == 5,
		"Battle aftermath applies casualties to the losing side"
	)
	_check(
		attacker.prisoners.total_count() == 2,
		"Captured wounded troops transfer to the winning party as prisoners"
	)


func _simulate(attacker_count: int, defender_count: int, seed: int) -> Dictionary:
	var attacker := _make_party(&"test_attacker", attacker_count, 0)
	var defender := _make_party(&"test_defender", defender_count, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return _model.simulate(attacker, defender, rng)


func _make_party(party_id: StringName, troop_count: int, gold: int) -> CampaignMobileParty:
	var party := CampaignMobileParty.new(party_id)
	party.gold = gold
	party.troops.add(&"test_infantry", troop_count, 0, 0, 1.0, false, false)
	return party


func _casualties_within_bound(result: Dictionary, attacker_start: int, defender_start: int) -> bool:
	return (
		_side_casualties_valid(result.get("attacker_casualties", {}), attacker_start)
		and _side_casualties_valid(result.get("defender_casualties", {}), defender_start)
	)


func _side_casualties_valid(raw_casualties: Variant, starting_count: int) -> bool:
	if not (raw_casualties is Dictionary):
		return false
	var casualties: Dictionary = raw_casualties
	var killed := int(casualties.get("killed", 0))
	var wounded := int(casualties.get("wounded", 0))
	var captured := int(casualties.get("captured", 0))
	return killed >= 0 and wounded >= 0 and captured >= 0 and killed + wounded + captured <= starting_count


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("  PASS  %s" % label)
	else:
		failures += 1
		printerr("  FAIL  %s" % label)

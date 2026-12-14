extends Node
## Phase 4 bandit hideout and hunting regressions.

var failures := 0
var checks := 0


func _ready() -> void:
	_test_bandit_hunts_weaker_parties()
	_test_bandit_returns_from_stronger_threats()
	_test_bandit_delivers_prisoners_and_loot()
	if failures == 0:
		print("CAMPAIGN BANDIT TEST PASSED — %d checks" % checks)
		get_tree().quit(0)
	else:
		printerr("CAMPAIGN BANDIT TEST FAILED — %d/%d checks failed" % [failures, checks])
		get_tree().quit(1)


func _test_bandit_hunts_weaker_parties() -> void:
	var campaign := _new_campaign(8811)
	var hideout := campaign.get_settlement(&"settlement_bandit_hollow")
	var bandit := _make_party(&"test_bandit", CampaignMobileParty.KIND_BANDIT, hideout.position + Vector2(250, 0), 40)
	var prey := _make_party(&"test_prey", CampaignMobileParty.KIND_CARAVAN, hideout.position + Vector2(350, 0), 5)
	campaign.registry.add_party(bandit)
	campaign.registry.add_party(prey)
	campaign.spatial_hash.rebuild(campaign.registry.parties.values())

	campaign.bandit._think_party(bandit, 0)
	_check(
		bandit.ai_state.get("bandit_mode", "") == "hunting"
		and bandit.ai_state.get("bandit_target_id", "") == String(prey.id),
		"Bandits pursue a weaker nearby party"
	)


func _test_bandit_returns_from_stronger_threats() -> void:
	var campaign := _new_campaign(8812)
	var hideout := campaign.get_settlement(&"settlement_bandit_hollow")
	var bandit := _make_party(&"retreating_bandit", CampaignMobileParty.KIND_BANDIT, hideout.position + Vector2(400, 0), 10)
	var threat := _make_party(&"strong_threat", CampaignMobileParty.KIND_LORD, hideout.position + Vector2(450, 0), 50)
	campaign.registry.add_party(bandit)
	campaign.registry.add_party(threat)
	campaign.spatial_hash.rebuild(campaign.registry.parties.values())

	campaign.bandit._think_party(bandit, 0)
	_check(
		bandit.ai_state.get("bandit_mode", "") == "returning"
		and bandit.target_settlement_id == hideout.id,
		"Bandits retreat toward their hideout when outmatched"
	)


func _test_bandit_delivers_prisoners_and_loot() -> void:
	var campaign := _new_campaign(8813)
	var hideout := campaign.get_settlement(&"settlement_bandit_hollow")
	var bandit := _make_party(&"loaded_bandit", CampaignMobileParty.KIND_BANDIT, hideout.position, 30)
	bandit.home_settlement_id = hideout.id
	bandit.gold = 10
	bandit.ai_state["bandit_loot_gold"] = 40
	bandit.prisoners.add(&"test_troop", 3)
	campaign.registry.add_party(bandit)

	campaign.bandit._think_party(bandit, 0)
	_check(
		bandit.prisoners.total_count() == 0
		and bandit.gold == 85
		and int(bandit.ai_state.get("bandit_loot_gold", -1)) == 0
		and bandit.ai_state.get("bandit_mode", "") == "resting",
		"Bandits ransom prisoners and clear returned loot at the hideout",
		"prisoners=%d gold=%d loot=%d mode=%s"
		% [
			bandit.prisoners.total_count(),
			bandit.gold,
			int(bandit.ai_state.get("bandit_loot_gold", -1)),
			String(bandit.ai_state.get("bandit_mode", "")),
		]
	)


func _new_campaign(seed: int) -> Campaign:
	var campaign := Campaign.new(seed)
	for raw_party in campaign.parties():
		(raw_party as CampaignMobileParty).is_active = false
	return campaign


func _make_party(
	party_id: StringName,
	kind: String,
	position: Vector2,
	troop_count: int
) -> CampaignMobileParty:
	var party := CampaignMobileParty.new(party_id)
	party.party_kind = kind
	party.position = position
	party.troops.add(&"test_troop", troop_count, 0, 0, 1.0, false, false)
	return party


func _check(condition: bool, label: String, details: String = "") -> void:
	checks += 1
	if condition:
		print("  PASS  %s" % label)
	else:
		failures += 1
		printerr("  FAIL  %s %s" % [label, details])

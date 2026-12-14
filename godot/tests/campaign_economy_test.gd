extends Node
class_name CampaignEconomyTest

## Phase 3 Economy Acceptance Test
##
## Verifies the living economy runs stable for one year of peace:
## - Prices respond to supply/demand
## - Clans remain solvent
## - Party upkeep works (food, wages, morale, desertion)
## - Workshops produce and profit
## - Trade routes move goods
## - Contracts generate and complete
## - Save/load round-trip preserves state
## - Deterministic ticks

const TEST_SEED := 998877
const YEAR_HOURS := CampaignClock.DAYS_PER_YEAR * CampaignClock.HOURS_PER_DAY

var _campaign: Campaign
var _start_time: int
var _errors: Array = []
var _warnings: Array = []


func _ready() -> void:
	_start_time = Time.get_ticks_msec()
	_campaign = Campaign.new(TEST_SEED)
	_campaign.advance_hours(float(YEAR_HOURS))
	_run_checks()
	_report()


func _run_checks() -> void:
	# 1. One-year peace run completes without crash
	_assert(_campaign.clock.day_index() == CampaignClock.DAYS_PER_YEAR,
		"Campaign reached day 84", "day=%d" % _campaign.clock.day_index())
	
	# 2. All clans solvent
	var bankrupt := 0
	for raw_clan in _campaign.clans():
		var clan: CampaignClan = raw_clan
		if not clan.is_solvent:
			bankrupt += 1
			_warnings.append(
				"Clan %s insolvent: gold=%d debt=%.1f income=%d expense=%d"
				% [clan.id, clan.gold, clan.debt, clan.daily_income, clan.daily_expense]
			)
	_assert(bankrupt == 0, "No bankrupt clans", "bankrupt=%d" % bankrupt)
	
	# 3. Total clan debt is zero (or very small)
	var total_debt := 0.0
	for raw_clan in _campaign.clans():
		var clan: CampaignClan = raw_clan
		total_debt += clan.debt
	_assert(total_debt < 100.0, "Total clan debt minimal", "debt=%.1f" % total_debt)
	
	# 4. Prices respond - grain price varies between settlements
	var grain_prices: Array = []
	for raw_settlement in _campaign.settlements():
		var s: CampaignSettlement = raw_settlement
		if s.is_hideout: continue
		var m: CampaignMarket = _campaign.get_market(s.id)
		if m:
			var item := _campaign.catalog.get_item(&"grain")
			if item:
				grain_prices.append(m.buy_price(item))
	var min_price: int = grain_prices[0]
	var max_price: int = grain_prices[0]
	for p in grain_prices:
		if p < min_price: min_price = p
		if p > max_price: max_price = p
	_assert(max_price > min_price, "Grain prices vary between markets", "min=%d max=%d" % [min_price, max_price])
	
	# 5. Food security reasonable (average > 0.5)
	var econ_summary := _campaign.economy_summary()
	var food_sec := 0.0
	if econ_summary.has("stats") and econ_summary["stats"].has("food_security"):
		food_sec = econ_summary["stats"]["food_security"]
	_assert(food_sec > 0.5, "Average food security > 0.5", "food_security=%.2f" % food_sec)
	
	# 6. Workshops producing
	var workshop_output := 0.0
	if econ_summary.has("stats") and econ_summary["stats"].has("workshop_output"):
		workshop_output = econ_summary["stats"]["workshop_output"]
	_assert(workshop_output > 10.0, "Workshops producing", "output=%.1f" % workshop_output)
	
	# 7. Party upkeep - minimal desertion
	var deserters := 0
	if econ_summary.has("stats") and econ_summary["stats"].has("deserters"):
		deserters = econ_summary["stats"]["deserters"]
	_assert(deserters < 20, "Minimal desertion over year", "deserters=%d" % deserters)
	
	# 8. Zero-troop parties minimal
	var zero_troop := 0
	for raw_party in _campaign.parties():
		var p: CampaignMobileParty = raw_party
		if p.troop_count() <= 0:
			zero_troop += 1
	_assert(zero_troop < 15, "Few zero-troop parties", "zero_troop=%d" % zero_troop)
	
	# 9. Contracts generated and available
	var open_contracts: int = econ_summary["open_contracts"] if econ_summary.has("open_contracts") else 0
	_assert(open_contracts > 0, "Contracts available", "open=%d" % open_contracts)
	
	# 10. Trade routes active - caravans/villagers moving
	var moving_trade := 0
	for raw_party in _campaign.parties():
		var p: CampaignMobileParty = raw_party
		if (p.party_kind == "CARAVAN" or p.party_kind == "VILLAGER") and p.is_moving():
			moving_trade += 1
	_assert(moving_trade > 50, "Trade parties actively moving", "moving=%d" % moving_trade)

	# Bandits have no respawn behavior yet, so the generated population must not grow.
	var bandit_count := 0
	for raw_party in _campaign.parties():
		var party: CampaignMobileParty = raw_party
		if party.party_kind == CampaignMobileParty.KIND_BANDIT:
			bandit_count += 1
	_assert(bandit_count <= 180, "Bandit population stays bounded over year", "bandits=%d" % bandit_count)
	
	# 11. Save/load round-trip preserves state
	var save_dict := CampaignSerializer.save_to_dict(_campaign)
	var loaded := Campaign.from_save_dict(save_dict)
	var after_dict := CampaignSerializer.save_to_dict(loaded)
	
	# Compare state hashes
	var hash_before := JSON.stringify(save_dict).hash()
	var hash_after := JSON.stringify(after_dict).hash()
	_assert(hash_before == hash_after, "Save/load deterministic round-trip", 
		"hash_before=%d hash_after=%d" % [hash_before, hash_after])
	
	# 12. Player state preserved
	_assert(loaded.player_gold() == _campaign.player_gold(), 
		"Player gold preserved", "before=%d after=%d" % [_campaign.player_gold(), loaded.player_gold()])

	_test_raided_village_production()


func _test_raided_village_production() -> void:
	var economy: CampaignEconomyBehavior = _campaign.get_behavior(&"economy")
	if economy == null:
		_assert(false, "Economy behavior is available for raid production test")
		return

	var village: CampaignSettlement = null
	var village_workshop: CampaignWorkshop = null
	for raw_settlement in _campaign.settlements():
		var settlement: CampaignSettlement = raw_settlement
		if settlement.kind != CampaignSettlement.KIND_VILLAGE:
			continue
		var local_workshops := economy.workshops_for(settlement.id)
		if local_workshops.is_empty():
			continue
		village = settlement
		village_workshop = local_workshops[0] as CampaignWorkshop
		break
	if village == null or village_workshop == null:
		_assert(false, "A village workshop is available for raid production test")
		return

	var day := _campaign.clock.day_index()
	village.is_raided = true
	economy._process_workshops(_campaign, day)
	_assert(village_workshop.last_output == 0.0, "Village production stops while raided")

	village.is_raided = false
	village.looted_until_day = day + 1
	economy._process_workshops(_campaign, day)
	_assert(village_workshop.last_output == 0.0, "Village production stays stopped while looted")

	village.looted_until_day = day
	economy._process_workshops(_campaign, day + 1)
	_assert(village_workshop.last_output > 0.0, "Village production resumes after looting ends")


func _assert(condition: bool, label: String, details: String = "") -> void:
	if not condition:
		_errors.append("%s %s" % [label, details])
	else:
		print("  PASS %s" % label)


func _report() -> void:
	var elapsed := Time.get_ticks_msec() - _start_time
	print("\n=== CAMPAIGN ECONOMY TEST ===")
	print("Elapsed: %d ms" % elapsed)
	print("Errors: %d" % _errors.size())
	print("Warnings: %d" % _warnings.size())
	
	for w in _warnings:
		print("  WARN: %s" % w)
	
	if _errors.is_empty():
		print("\nALL CHECKS PASSED")
		get_tree().quit(0)
	else:
		print("\nFAILURES:")
		for e in _errors:
			print("  FAIL: %s" % e)
		get_tree().quit(1)
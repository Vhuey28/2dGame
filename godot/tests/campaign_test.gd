extends Node
## Headless campaign simulation test. Exits non-zero on failure.

var failures: int = 0
var checks: int = 0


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
	print("== Campaign world smoke test ==")
	var world := CampaignWorld.new(12345)
	_check(world._terrain_for_sample(-0.5, 0.5) == CampaignWorld.TERRAIN_MARSH,
		"marsh threshold is checked before the broader forest threshold")
	_check(world._terrain_for_sample(-0.4, 0.5) == CampaignWorld.TERRAIN_FOREST,
		"forest terrain retains its expected noise range")
	_check(world.realms.size() == 2, "two realms generated")
	_check(world.settlements.size() == 6, "six settlements generated")
	_check(world.roads.size() == 8, "road network generated")
	_check(world.people.size() >= 300, "population generated (%d)" % world.people.size())
	_check(world.households.size() >= 50, "households generated (%d)" % world.households.size())
	_check(world.workplaces.size() >= 30, "workplaces generated (%d)" % world.workplaces.size())
	var households_linked := true
	var employed := 0
	for pid in world.people:
		var person: Dictionary = world.people[pid]
		if int(person["id"]) == int(world.player["person_id"]):
			continue
		if int(person.get("household_id", 0)) == 0:
			households_linked = false
		if String(person.get("employment", "Unemployed")) not in ["Unemployed", "Child"]:
			employed += 1
	_check(households_linked, "every resident belongs to a household")
	_check(employed > 50, "residents have jobs (%d employed)" % employed)
	_check(world.person_activity(world.people[int(world.player["person_id"])]) != "",
		"person activity resolves")
	_check(world.settlement_employment(int(world.player["settlement_id"]))["employed"] > 0,
		"local settlement has employed residents")
	_check(world.player["coins"] == 250, "player starts with 250 coins")
	_check(bool(world.player["at_settlement"]), "player starts in a settlement")
	_check(world.current_settlement()["name"] == "Arden Vale", "player starts in Arden Vale")

	var all_priced := true
	var all_stocked := true
	for sid in world.settlements:
		var s: Dictionary = world.settlements[sid]
		for good in CampaignWorld.GOODS:
			if int(s["prices"][good]) <= 0:
				all_priced = false
			if int(s["stockpile"][good]) < 0:
				all_stocked = false
	_check(all_priced, "all goods priced")
	_check(all_stocked, "no negative stockpiles")
	var delivery_goods_valid := true
	for raw_contract in world.contracts.values():
		var contract: Dictionary = raw_contract
		if String(contract.get("type", "")) == "Deliver Goods" \
				and not CampaignWorld.PLAYER_CARGO_GOODS.has(String(contract.get("good", ""))):
			delivery_goods_valid = false
	_check(delivery_goods_valid, "generated delivery contracts only request carriable goods")

	var target_id := 0
	for sid in world.settlements:
		if String(world.settlements[sid]["name"]) == "Balor's Rest":
			target_id = int(sid)
	var path := world.road_path(int(world.player["settlement_id"]), target_id)
	_check(path.size() >= 2, "road path to Balor's Rest exists (%s)" % str(path))

	# Trading.
	var coins_before: int = int(world.player["coins"])
	var buy := world.buy_good(int(world.player["settlement_id"]), "grain", 5)
	_check(bool(buy["ok"]) and int(world.player["coins"]) < coins_before, "buy grain spends coins")
	var grain_now: int = int(world.player["grain"])
	var sell := world.sell_good(int(world.player["settlement_id"]), "grain", 3)
	_check(bool(sell["ok"]) and int(world.player["grain"]) == grain_now - 3, "sell grain moves cargo")

	# Unsupported market goods must fail without taking the player's money.
	var home_id := int(world.player["settlement_id"])
	var home: Dictionary = world.settlements[home_id]
	home["stockpile"]["iron"] = 5
	var coins_before_unsupported_buy := int(world.player["coins"])
	var unsupported_buy := world.buy_good(home_id, "iron", 1)
	_check(not bool(unsupported_buy["ok"])
		and int(world.player["coins"]) == coins_before_unsupported_buy
		and int(home["stockpile"]["iron"]) == 5,
		"unsupported non-food purchase does not charge coins or remove stock")
	var unknown_good_buy := world.buy_good(home_id, "not_a_good", 1)
	_check(not bool(unknown_good_buy["ok"])
		and int(world.player["coins"]) == coins_before_unsupported_buy,
		"unknown market goods are rejected safely")
	var unknown_settlement_buy := world.buy_good(-1, "grain", 1)
	_check(not bool(unknown_settlement_buy["ok"]), "unknown market settlements are rejected safely")

	# A delivery consumes the requested cargo item, not always grain.
	var delivery_contract_id := world.next_id()
	var delivery_contract: Dictionary = {
		"id": delivery_contract_id,
		"type": "Deliver Goods",
		"issuer_id": home_id,
		"destination_id": target_id,
		"good": "vegetables",
		"quantity": 2,
		"status": "OPEN",
		"taker": 0,
		"reward": 0,
		"penalty": 0,
		"deadline": world.minute + CampaignWorld.MINUTES_PER_DAY * 10,
		"description": "Test vegetable delivery",
	}
	world.contracts[delivery_contract_id] = delivery_contract
	var accepted_delivery := world.accept_contract(delivery_contract_id)
	_check(bool(accepted_delivery["ok"]), "vegetable delivery contract can be accepted")
	world.player["vegetables"] = 2
	var grain_before_delivery := int(world.player["grain"])

	# Travel to the other realm.
	var travel := world.begin_travel_to(target_id)
	_check(bool(travel["ok"]), "travel begins")
	var eta := world.travel_eta_minutes()
	_check(eta > 0 and eta < 24 * 60, "travel has a same-day ETA (%d min)" % eta)
	for i in range(200):
		world.advance_minutes(30)
		if not bool(world.player["traveling"]):
			break
	_check(bool(world.player["at_settlement"]), "travel arrives")
	_check(int(world.player["settlement_id"]) == target_id, "arrived at Balor's Rest")
	_check(String(delivery_contract["status"]) == "COMPLETED",
		"vegetable delivery completes on arrival")
	_check(not world.player["contracts"].has(delivery_contract_id),
		"completed delivery leaves the active contract list")
	_check(int(world.player["vegetables"]) == 0
		and int(world.player["grain"]) == grain_before_delivery,
		"delivery consumes only the requested cargo")

	# Recruitment.
	var recruit_id := 0
	for pid in world.people:
		var p: Dictionary = world.people[pid]
		if bool(p.get("recruitable", false)) and int(p["settlement_id"]) == target_id:
			recruit_id = int(pid)
			break
	if recruit_id == 0:
		# Move to any settlement with a companion.
		for pid in world.people:
			var p: Dictionary = world.people[pid]
			if bool(p.get("recruitable", false)):
				var sid := int(p["settlement_id"])
				world.player["settlement_id"] = sid
				world.player["x"] = float(world.settlements[sid]["x"])
				world.player["y"] = float(world.settlements[sid]["y"])
				recruit_id = int(pid)
				break
	var recruit := world.recruit_companion(recruit_id)
	_check(bool(recruit["ok"]), "companion recruited")
	_check(world.party_size() == 2, "party size includes companion")

	# Kingdom + army.
	var realm_id := int(world.settlements[int(world.player["settlement_id"])]["realm_id"])
	var join := world.join_kingdom(realm_id, "MERCENARY")
	_check(bool(join["ok"]), "player joins a kingdom")
	var company := world.raise_company(20)
	_check(bool(company["ok"]), "player raises a company")
	_check(int(world.player["commanded_army_id"]) != 0, "company is player-commanded")
	var army_id := int(world.player["commanded_army_id"])
	var other_id := world._nearest_other_settlement(int(world.player["settlement_id"]))
	var order := world.issue_army_order(other_id, "Patrol")
	_check(bool(order["ok"]), "army order issued")
	_check(int(world.armies[army_id]["destination_settlement_id"]) == other_id, "army destination set")

	# Contracts.
	var board: Array = world.notice_board(int(world.player["settlement_id"]))
	_check(board.size() >= 0, "notice board query runs")
	var any_contract := 0
	for cid in world.contracts:
		if String(world.contracts[cid]["status"]) == "OPEN" \
				and int(world.contracts[cid]["issuer_id"]) == int(world.player["settlement_id"]):
			any_contract = int(cid)
			break
	if any_contract != 0:
		var accept := world.accept_contract(any_contract)
		_check(bool(accept["ok"]), "contract accepted")
		_check(world.active_contracts().size() == 1, "contract tracked as active")

	# Long-run stability (30 days).
	world.advance_minutes(CampaignWorld.MINUTES_PER_DAY * 30)
	var ok := true
	for sid in world.settlements:
		var s: Dictionary = world.settlements[sid]
		if int(s["population"]) <= 0 or int(s["treasury"]) < 0:
			ok = false
		for good in CampaignWorld.GOODS:
			if int(s["prices"][good]) <= 0 or int(s["stockpile"][good]) < 0:
				ok = false
	for aid in world.armies:
		var a: Dictionary = world.armies[aid]
		if int(a["soldiers"]) < 0 or not is_finite(float(a["x"])) or not is_finite(float(a["y"])):
			ok = false
	_check(ok, "world stays valid after 30 days")
	_check(world.minute >= CampaignWorld.MINUTES_PER_DAY * 30, "clock advanced")
	_check(world.events.size() > 0, "chronicle has events")
	var producing := 0
	for wid in world.workplaces:
		var wp: Dictionary = world.workplaces[wid]
		if int(wp.get("last_output", 0)) > 0:
			producing += 1
	_check(producing > 0, "workplaces report daily output (%d active)" % producing)
	var world_events := 0
	for event in world.events:
		if String(event.get("type", "")) == "event":
			world_events += 1
	_check(world_events > 0, "random world events fire (%d)" % world_events)
	# Save / load round trip through JSON like the campaign UI does.
	var json := JSON.stringify(world.save_dict())
	var parsed: Variant = JSON.parse_string(json)
	_check(parsed is Dictionary, "campaign serialises to JSON")
	_check(String(parsed.get("rng_state", "")) == str(world.rng.state),
		"save records the full random-number-generator state")
	var loaded := CampaignWorld.from_save_dict(parsed)
	_check(loaded.minute == world.minute, "save keeps the clock")
	_check(loaded.rng.state == world.rng.state, "load restores the random-number-generator state")
	var original_next_roll := world._ri(0, 100000)
	var loaded_next_roll := loaded._ri(0, 100000)
	_check(original_next_roll == loaded_next_roll,
		"loaded campaign continues the same random sequence")
	_check(loaded.settlements.size() == world.settlements.size(), "save keeps settlements")
	_check(loaded.households.size() == world.households.size(), "save keeps households")
	_check(loaded.workplaces.size() == world.workplaces.size(), "save keeps workplaces")
	_check(int(loaded.player["coins"]) == int(world.player["coins"]), "save keeps the player purse")
	var legacy := world.save_dict().duplicate(true)
	legacy.erase("households")
	legacy.erase("workplaces")
	legacy.erase("rng_state")
	legacy["version"] = 1
	var legacy_delivery_id := int(legacy.get("id_counter", 0)) + 1
	legacy["id_counter"] = legacy_delivery_id
	legacy["contracts"][legacy_delivery_id] = {
		"id": legacy_delivery_id,
		"type": "Deliver Goods",
		"issuer_id": int(world.player["settlement_id"]),
		"destination_id": target_id,
		"good": "iron",
		"quantity": 2,
		"status": "OPEN",
		"taker": 0,
		"reward": 20,
		"penalty": 8,
		"description": "Legacy iron delivery",
	}
	var migrated := CampaignWorld.from_save_dict(legacy)
	_check(not migrated.households.is_empty(), "legacy save rebuilds households")
	_check(not migrated.workplaces.is_empty(), "legacy save rebuilds workplaces")
	_check(String(migrated.contracts[legacy_delivery_id]["good"]) == "grain",
		"legacy impossible delivery contracts migrate to carriable goods")
	var road: Dictionary = loaded.roads[0]
	_check(loaded.road_path(int(road["a"]), int(road["b"])).size() >= 2, "save rebuilds the road graph")
	loaded.advance_minutes(CampaignWorld.MINUTES_PER_DAY)
	_check(loaded.minute > world.minute, "loaded campaign keeps running")
	loaded.advance_minutes(CampaignWorld.MINUTES_PER_DAY * 120)
	var long_ok := true
	for sid in loaded.settlements:
		var s: Dictionary = loaded.settlements[sid]
		if int(s["population"]) <= 0:
			printerr("    settlement %s population %s" % [s["name"], s["population"]])
			long_ok = false
		if int(s["treasury"]) < 0:
			printerr("    settlement %s treasury %s" % [s["name"], s["treasury"]])
			long_ok = false
		if not is_finite(float(s["security"])) or not is_finite(float(s["unrest"])):
			printerr("    settlement %s security %s unrest %s" % [s["name"], s["security"], s["unrest"]])
			long_ok = false
	for aid in loaded.armies:
		var a: Dictionary = loaded.armies[aid]
		if int(a["soldiers"]) < 0:
			printerr("    army %s soldiers %s" % [a["name"], a["soldiers"]])
			long_ok = false
		if not is_finite(float(a["x"])) or not is_finite(float(a["y"])):
			printerr("    army %s position %s,%s" % [a["name"], a["x"], a["y"]])
			long_ok = false
	for hid in loaded.households:
		var household: Dictionary = loaded.households[hid]
		if int(household.get("settlement_id", 0)) == 0 or not is_finite(float(household.get("wealth", 0.0))):
			printerr("    household %s invalid" % household.get("name", hid))
			long_ok = false
	for wid in loaded.workplaces:
		var workplace: Dictionary = loaded.workplaces[wid]
		if int(workplace.get("settlement_id", 0)) == 0 \
				or not (workplace.get("workers", []) is Array):
			printerr("    workplace %s invalid" % workplace.get("name", wid))
			long_ok = false
	for cid in loaded.contracts:
		var c: Dictionary = loaded.contracts[cid]
		if not (String(c["status"]) in ["OPEN", "ACTIVE", "COMPLETED", "FAILED", "EXPIRED"]):
			printerr("    contract %s status %s" % [cid, c["status"]])
			long_ok = false
	_check(long_ok, "loaded world stays valid through another four months")
	print("  INFO  %d sims, %d soldiers in field, %d wars, %d contracts" % [
		world.armies.size(), _field_soldiers(world), world.wars.size(), world.contracts.size()])

	if failures == 0:
		print("\nCAMPAIGN TEST PASSED — %d checks" % checks)
		get_tree().quit(0)
	else:
		printerr("\nCAMPAIGN TEST FAILED — %d/%d checks failed" % [failures, checks])
		get_tree().quit(1)


func _field_soldiers(world: CampaignWorld) -> int:
	var total := 0
	for aid in world.armies:
		if not bool(world.armies[aid]["garrison"]):
			total += int(world.armies[aid]["soldiers"])
	return total

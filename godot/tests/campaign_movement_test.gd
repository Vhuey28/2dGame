extends Node
## Headless Phase 2 test: parties, terrain, pathfinding, speed, movement,
## spatial queries, save/load, and the 1,000-party 4x logic budget.

var failures: int = 0
var checks: int = 0

# Ensure Campaign class is loaded before use
static var _Campaign_class_loaded: bool = false

func _ensure_campaign_class_loaded() -> void:
	if not _Campaign_class_loaded:
		if not ClassDB.class_exists("Campaign"):
			load("res://scripts/campaign/campaign.gd")
		_Campaign_class_loaded = true


func _ready() -> void:
	_ensure_campaign_class_loaded()
	await _run()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("  PASS  %s" % label)
	else:
		failures += 1
		printerr("  FAIL  %s" % label)


func _run() -> void:
	print("== Campaign Phase 2 movement test ==")
	_test_generation()
	_test_navigation()
	_test_speed_explanation()
	_test_player_order()
	_test_spatial_hash()
	_test_save_load_after_movement()
	_test_party_performance()
	_test_invalid_orders()
	print("")
	if failures == 0:
		print("CAMPAIGN MOVEMENT TEST PASSED — %d checks" % checks)
	else:
		printerr("CAMPAIGN MOVEMENT TEST FAILED — %d failure(s), %d checks" % [failures, checks])
	get_tree().quit(0 if failures == 0 else 1)


func _test_generation() -> void:
	print("-- parties and catalog --")
	var campaign := Campaign.new(20261102)
	_check(campaign.party_count() == 1000, "one thousand mobile parties generated")
	_check(campaign.validate_invariants().is_empty(), "party generation invariants are valid")

	var player_party := campaign.get_player_party()
	_check(player_party != null, "player party exists")
	if player_party != null:
		_check(player_party.party_kind == CampaignMobileParty.KIND_PLAYER, "player party has PLAYER kind")
		_check(player_party.leader_hero_id == campaign.player_hero_id, "player party is led by the player")
		_check(player_party.troop_count() > 0, "player party has troops")
		_check(player_party.current_settlement_id == &"settlement_arden_vale", "player party starts in Arden Vale")
		_check(campaign.player.get("party_id", "") == String(player_party.id), "player state links to the party")

	var kinds: Dictionary = {}
	for raw_party in campaign.parties():
		var party: CampaignMobileParty = raw_party
		kinds[party.party_kind] = int(kinds.get(party.party_kind, 0)) + 1
	_check(int(kinds.get(CampaignMobileParty.KIND_LORD, 0)) == 108, "108 lord retinues generated")
	_check(int(kinds.get(CampaignMobileParty.KIND_BANDIT, 0)) == 180, "180 bandit parties generated")
	_check(int(kinds.get(CampaignMobileParty.KIND_CARAVAN, 0)) == 100, "100 caravan parties generated")

	_check(campaign.catalog.cultures.size() == 4, "four cultures are in the catalog")
	_check(campaign.catalog.troop_types.size() == 20, "four five-step troop trees are in the catalog")
	_check(campaign.catalog.item_types.size() >= 10, "trade item catalog is populated")
	_check(campaign.catalog.validate().is_empty(), "catalog references are internally consistent")
	var catalog_source := String(campaign.content.get_item("catalogs", "catalog.phase2").get("_source", ""))
	_check(catalog_source.ends_with("catalog.phase2.json"), "catalog data loads from authored content")
	_check(campaign.content.errors.is_empty(), "campaign content loads without structural errors")
	_check(campaign.road_links.size() == 24, "twenty-four road links connect the map")
	_check(campaign.scenario.get("parties", 0) == 1000, "scenario reports party scale")


func _test_navigation() -> void:
	print("-- terrain and pathfinding --")
	var campaign := Campaign.new(20261103)
	_check(campaign.terrain != null, "campaign terrain exists")
	_check(campaign.pathfinding != null, "pathfinding service exists")
	_check(campaign.terrain.texture != null, "terrain texture is generated")
	_check(campaign.terrain.cells.size() == CampaignTerrain.WIDTH * CampaignTerrain.HEIGHT, "terrain grid has the expected size")

	var settlements_passable := true
	for raw_settlement in campaign.settlements():
		var settlement: CampaignSettlement = raw_settlement
		if not campaign.terrain.is_passable_world(settlement.position):
			settlements_passable = false
			printerr("    %s is impassable" % settlement.name)
	_check(settlements_passable, "every settlement stands on passable terrain")

	var arden := campaign.get_settlement(&"settlement_arden_vale")
	var balor := campaign.get_settlement(&"settlement_balors_rest")
	var path := campaign.pathfinding.request(arden.position, balor.position)
	_check(not path.is_empty(), "a path exists between Arden Vale and Balor's Rest")
	_check(path[0].distance_to(arden.position) < 0.01, "path starts at the requested position")
	_check(path[path.size() - 1].distance_to(balor.position) < 0.01, "path ends at the requested position")
	var avoids_impassable := true
	for point in path:
		if not campaign.terrain.is_passable_world(point):
			avoids_impassable = false
			break
	_check(avoids_impassable, "path avoids impassable terrain")

	var all_reachable := true
	for raw_settlement in campaign.settlements():
		var settlement: CampaignSettlement = raw_settlement
		if campaign.pathfinding.request(arden.position, settlement.position).is_empty():
			all_reachable = false
			printerr("    no route from Arden Vale to %s" % settlement.name)
	_check(all_reachable, "every settlement is reachable from Arden Vale")

	campaign.pathfinding.clear_cache()
	var first := campaign.pathfinding.request(arden.position, balor.position)
	var after_first := campaign.pathfinding.cache_size()
	var second := campaign.pathfinding.request(arden.position, balor.position)
	_check(after_first == 1, "first path request fills the cache")
	_check(campaign.pathfinding.cache_size() == after_first, "repeated path request uses the cache")
	_check(first.size() == second.size(), "cached path matches the first path")

	var free_path := campaign.pathfinding.request(Vector2(200, 200), Vector2(700, 300))
	_check(not free_path.is_empty(), "free movement across open terrain finds a path")

	var road_count := 0
	for y in range(campaign.terrain.height):
		for x in range(campaign.terrain.width):
			if campaign.terrain.is_road_cell(Vector2i(x, y)):
				road_count += 1
	_check(road_count > 0, "roads are carved into the navigation grid")


func _test_speed_explanation() -> void:
	print("-- speed model --")
	var campaign := Campaign.new(20261104)
	var player_party := campaign.get_player_party()
	var breakdown := campaign.party_speed_breakdown(player_party.id)
	var description := breakdown.describe()
	_check(campaign.party_speed(player_party.id) > 0.0, "player party has positive speed")
	_check(breakdown.result() > 0.0, "speed breakdown produces a positive result")
	_check(description.contains("Troops"), "speed breakdown explains troop count")
	_check(description.contains("Cargo"), "speed breakdown explains cargo")
	_check(description.contains("Terrain"), "speed breakdown explains terrain")
	_check(description.contains("Scouting"), "speed breakdown explains leadership")


func _test_player_order() -> void:
	print("-- player movement --")
	var campaign := Campaign.new(20261105)
	var player_party := campaign.get_player_party()
	var start := player_party.position
	var eastwatch := campaign.get_settlement(&"settlement_eastwatch")
	var arrivals: Array = []
	campaign.events.party_arrived.connect(func(party_id, settlement_id):
		if String(party_id) == String(player_party.id):
			arrivals.append([party_id, settlement_id])
	)

	_check(campaign.order_party_to_settlement(player_party.id, eastwatch.id), "player can be ordered to Eastwatch")
	_check(player_party.is_moving(), "ordered party has a path")
	_check(player_party.current_settlement_id == &"", "ordered party leaves its current settlement")
	campaign.advance_hours(1.0)
	_check(player_party.position.distance_to(start) > 0.0, "party moves along its path")
	campaign.advance_hours(100.0)
	_check(player_party.position.distance_to(eastwatch.position) < 0.01, "party arrives at Eastwatch")
	_check(player_party.current_settlement_id == eastwatch.id, "party records its arrival settlement")
	_check(not player_party.is_moving(), "arrived party stops moving")
	_check(arrivals.size() == 1, "party_arrived fires exactly once")
	_check(String(arrivals[0][1]) == String(eastwatch.id), "arrival event carries the settlement")

	_check(campaign.order_party(player_party.id, Vector2(640, 400)), "player can be ordered to a free map position")
	campaign.advance_hours(100.0)
	_check(player_party.position.distance_to(Vector2(640, 400)) < 0.01, "party reaches a free map position")
	_check(player_party.current_settlement_id == &"", "free movement does not set a settlement")


func _test_spatial_hash() -> void:
	print("-- spatial hash --")
	var campaign := Campaign.new(20261106)
	var player_party := campaign.get_player_party()
	campaign.spatial_hash.rebuild(campaign.parties())
	_check(campaign.spatial_hash.count() == 1000, "spatial hash indexes every active party")
	var nearby := campaign.parties_near(player_party.position, 260.0)
	_check(nearby.size() > 0, "nearby query finds parties")
	var found_player := false
	for raw_party in nearby:
		if (raw_party as CampaignMobileParty).id == player_party.id:
			found_player = true
	_check(found_player, "nearby query includes the player party")
	_check(campaign.parties_near(Vector2(1270, 790), 20.0).size() < 1000, "far query is selective")
	var perceived := campaign.perceive(player_party.id, 320.0)
	_check(not perceived.is_empty(), "perception returns nearby parties")
	if not perceived.is_empty():
		_check((perceived[0] as Dictionary).has("distance"), "perception entries carry distance")
		_check(campaign.nearest_party(player_party.id, 320.0) != null, "nearest party query returns a party")

	var pool := CampaignPartyVisualPool.new()
	add_child(pool)
	pool.configure(campaign)
	pool.update_view(Rect2(0, 0, 800, 500), player_party.position)
	_check(pool.visual_count() > 0, "party visual pool selects nearby markers")
	_check(pool.visual_count() <= pool.max_visuals + 1, "party visual pool caps marker count")
	pool.queue_free()


func _test_save_load_after_movement() -> void:
	print("-- save and load movement --")
	var campaign := Campaign.new(20261107)
	var player_party := campaign.get_player_party()
	var target := campaign.get_settlement(&"settlement_stonecross")
	campaign.order_party_to_settlement(player_party.id, target.id)
	campaign.advance_hours(4.0)
	var data := campaign.save_dict()
	_check(int(data.get("version", 0)) == 3, "movement save keeps version 3")
	_check(String(data.get("player_party_id", "")) == String(player_party.id), "save records the player party id")

	var loaded := Campaign.from_save_dict(data)
	_check(loaded != null, "movement save loads")
	if loaded == null:
		return
	var loaded_party := loaded.get_player_party()
	_check(loaded.party_count() == 1000, "loaded save keeps all parties")
	_check(loaded_party != null, "loaded save keeps the player party")
	if loaded_party == null:
		return
	_check(loaded_party.position.distance_to(player_party.position) < 0.01, "loaded party keeps its position")
	_check(loaded_party.path.size() == player_party.path.size(), "loaded party keeps its path")
	_check(loaded.player_party_id == campaign.player_party_id, "loaded save keeps the player party id")
	_check(loaded.state_hash() == campaign.state_hash(), "movement save round-trip is deterministic")
	var loaded_target := loaded.get_settlement(&"settlement_stonecross")
	loaded.advance_hours(200.0)
	_check(loaded_party.position.distance_to(loaded_target.position) < 0.01, "loaded party completes its journey")


func _test_party_performance() -> void:
	print("-- 1,000 parties at 4x --")
	var campaign := Campaign.new(20261108)
	campaign.clock.set_speed(3)
	var settlements := campaign.settlements()
	var parties := campaign.parties()
	var orders := 0
	var order_start := Time.get_ticks_usec()
	for index in range(parties.size()):
		var party: CampaignMobileParty = parties[index]
		var target: CampaignSettlement = settlements[index % settlements.size()]
		if campaign.order_party_to_settlement(party.id, target.id):
			orders += 1
	var order_ms := float(Time.get_ticks_usec() - order_start) / 1000.0
	_check(orders == 1000, "all 1,000 parties accept an order")
	_check(campaign.pathfinding.cache_size() <= 1000, "path cache shares routes between parties")

	var frame_count := 240
	var frame_start := Time.get_ticks_usec()
	for frame in range(frame_count):
		campaign.advance_real(1.0 / 60.0)
	var elapsed_ms := float(Time.get_ticks_usec() - frame_start) / 1000.0
	var average_ms := elapsed_ms / float(frame_count)
	print("    orders: %.1f ms, simulation: %.1f ms over %d frames (%.2f ms/frame)" % [order_ms, elapsed_ms, frame_count, average_ms])
	_check(average_ms < 33.0, "1,000 parties at 4x stay under a 30 fps logic budget")
	_check(campaign.spatial_hash.count() == 1000, "spatial hash still indexes all parties after simulation")
	_check(campaign.party_count() == 1000, "all parties survive the stress run")


func _test_invalid_orders() -> void:
	print("-- invalid orders --")
	var campaign := Campaign.new(20261109)
	var player_party := campaign.get_player_party()
	_check(not campaign.order_party_to_settlement(&"party_missing", &"settlement_eastwatch"), "unknown party order is rejected")
	_check(not campaign.order_party_to_settlement(player_party.id, &"settlement_missing"), "unknown settlement order is rejected")
	_check(not campaign.order_party(player_party.id, Vector2(5000, 5000)), "out-of-bounds order is rejected")

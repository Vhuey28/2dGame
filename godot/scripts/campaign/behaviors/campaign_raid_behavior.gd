class_name CampaignRaidBehavior
extends CampaignBehavior
## Manages village raid MapEvents: raiding parties looting villages, militia defense, and village recovery.

const RAID_DURATION_HOURS := 8      # Hours to fully raid a village
const RAID_LOOT_PER_HOUR := 0.15    # Fraction of village hearth looted per hour
const RAID_MILITIA_RESISTANCE := 0.3 # Militia strength multiplier vs raiders
const VILLAGE_LOOTED_DAYS := 10     # Days village stays LOOTED after raid
const RAID_RELATION_PENALTY := -10  # Relation change with village owner clan

var campaign: Campaign
var auto_resolve_model: CampaignAutoResolveModel
var _active_raids: Dictionary = {}  # settlement_id -> raid_data

func _init() -> void:
	super(&"raid")

func register_events(events: CampaignEvents) -> void:
	events.daily_tick.connect(_on_daily_tick)
	events.hourly_tick.connect(_on_hourly_tick)
	events.battle_ended.connect(_on_battle_ended)
	events.party_arrived.connect(_on_party_arrived)

func on_campaign_start() -> void:
	campaign = get_campaign()
	if campaign != null:
		auto_resolve_model = CampaignAutoResolveModel.new()

func on_campaign_loaded() -> void:
	campaign = get_campaign()
	if campaign != null:
		auto_resolve_model = CampaignAutoResolveModel.new()
		_rebuild_active_raids()

func _rebuild_active_raids() -> void:
	_active_raids.clear()
	for raw_event in campaign.encounter.map_events.values():
		var event: CampaignMapEvent = raw_event
		if event.event_type == CampaignMapEvent.TYPE_RAID and event.is_active():
			var village_id := event.defender_parties[0] if not event.defender_parties.is_empty() else ""
			if village_id != "":
				_active_raids[String(village_id)] = {
					"event_id": event.id,
					"village_id": village_id,
					"raider_parties": event.attacker_parties.duplicate(),
					"progress": 0.0,
					"hours_elapsed": 0,
					"loot_gained": {},
				}

func save_data() -> Dictionary:
	var raids_data: Array = []
	for key in _active_raids:
		var raid: Dictionary = _active_raids[key]
		raids_data.append({
			"village_id": String(raid.village_id),
			"event_id": String(raid.event_id),
			"raider_parties": _string_array(raid.raider_parties),
			"progress": raid.progress,
			"hours_elapsed": raid.hours_elapsed,
			"loot_gained": raid.loot_gained,
		})
	return {"active_raids": raids_data}

func load_data(data: Dictionary) -> void:
	_active_raids.clear()
	var raw_raids: Variant = data.get("active_raids", [])
	if raw_raids is Array:
		for raw in raw_raids:
			if raw is Dictionary:
				var raid: Dictionary = raw
				_active_raids[String(raid.get("village_id", ""))] = {
					"event_id": StringName(String(raid.get("event_id", ""))),
					"village_id": StringName(String(raid.get("village_id", ""))),
					"raider_parties": _stringname_array(raid.get("raider_parties", [])),
					"progress": float(raid.get("progress", 0.0)),
					"hours_elapsed": int(raid.get("hours_elapsed", 0)),
					"loot_gained": raid.get("loot_gained", {}),
				}

func _on_hourly_tick(hour_index: int) -> void:
	if campaign == null:
		return
	var to_remove: Array = []
	for raid_key in _active_raids:
		var raid: Dictionary = _active_raids[raid_key]
		var event: CampaignMapEvent = campaign.encounter.get_event(StringName(String(raid.event_id)))
		if event == null or not event.is_active():
			to_remove.append(raid_key)
			continue
		_process_raid_hour(raid, event)
	for key in to_remove:
		_active_raids.erase(key)

func _process_raid_event(event: CampaignMapEvent, dt_hours: float) -> void:
	# Called hourly from encounter behavior for active raid events
	if campaign == null:
		return

	# Sync with _active_raids
	var village_id := String(event.defender_parties[0]) if not event.defender_parties.is_empty() else ""
	if village_id == "":
		return

	var raid: Dictionary = _active_raids.get(village_id)
	if raid == null:
		# Create new raid data from event
		raid = {
			"event_id": event.id,
			"village_id": StringName(village_id),
			"raider_parties": event.attacker_parties.duplicate(),
			"progress": 0.0,
			"hours_elapsed": 0,
			"loot_gained": {},
		}
		_active_raids[village_id] = raid

	# Update raider parties list from event
	raid.raider_parties = event.attacker_parties.duplicate()

	# Process raid hour (but only once per hour)
	var settlement := campaign.get_settlement(StringName(village_id))
	if settlement == null:
		return

	# Process the hour - delegate to existing logic
	_process_raid_hour(raid, event)

	# Check if raid ended
	if event.state == CampaignMapEvent.STATE_ENDED:
		_active_raids.erase(village_id)

func _on_daily_tick(day_index: int) -> void:
	if campaign == null:
		return
	# Check for village recovery from LOOTED state
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement == null or settlement.kind != CampaignSettlement.KIND_VILLAGE:
			continue
		if settlement.state == CampaignSettlement.STATE_LOOTED:
			if day_index >= settlement.looted_until_day:
				_recover_village(settlement, day_index)

func _process_raid_hour(raid: Dictionary, event: CampaignMapEvent) -> void:
	var campaign_ref := campaign
	if campaign_ref == null:
		return

	var settlement := campaign_ref.get_settlement(StringName(String(raid.village_id)))
	if settlement == null or settlement.kind != CampaignSettlement.KIND_VILLAGE:
		_end_raid(raid, event, "village_invalid")
		return

	raid.hours_elapsed += 1

	# First hour: militia engagement
	if raid.hours_elapsed == 1:
		_resolve_militia_battle(raid, settlement, event)

	# Subsequent hours: looting
	if raid.hours_elapsed > 1:
		_loot_village(raid, settlement)

	# Check if raid duration complete
	if raid.hours_elapsed >= RAID_DURATION_HOURS:
		_complete_raid(raid, settlement, event)
		return

	# Check if raiders still present and active
	var raiders_active := false
	for raw_party_id in raid.raider_parties:
		var party := campaign_ref.get_party(StringName(String(raw_party_id)))
		if party != null and party.is_active and event.get_side(party.id) == "attacker":
			raiders_active = true
			break
	if not raiders_active:
		_end_raid(raid, event, "raiders_fled")

	# Check for relief (bound town militia/parties)
	_check_for_raid_relief(raid, settlement, event)

func _resolve_militia_battle(raid: Dictionary, settlement: CampaignSettlement, event: CampaignMapEvent) -> void:
	var campaign_ref := campaign
	if campaign_ref == null:
		return

	# Combine raider parties
	var attacker := _combine_raiders(raid)
	# Village militia as defender
	var defender := _create_militia_party(settlement)

	if attacker.troops.healthy_count() <= 0 or defender.troops.healthy_count() <= 0:
		# No battle possible
		if attacker.troops.healthy_count() <= 0:
			_end_raid(raid, event, "no_attackers")
		return

	# Simulate militia battle
	var rng := campaign_ref.rng.stream(&"battle")
	var result: Dictionary = auto_resolve_model.simulate(
		attacker, defender, rng,
		1.0, 1.0,  # terrain_mod, siege_mod
		_get_highest_tactics(raid.raider_parties), 0.0,  # militia has no tactics
		campaign_ref.catalog,
		_party_leader_hero_ids(raid.raider_parties),
		[]
	)

	# Apply casualties
	_distribute_raid_casualties(raid, settlement, result, true)

	# If militia destroyed, raiders can proceed to loot
	var winner := result.get("winner_side", "defender")
	if winner == "defender":
		# Militia won - raiders must retreat or fight again
		raid.progress = 0.0
		# Raiders take morale hit
		for raw_party_id in raid.raider_parties:
			var party := campaign_ref.get_party(StringName(String(raw_party_id)))
			if party != null:
				party.morale = maxf(0.0, party.morale - 15.0)
				# Chance to flee
				if party.morale < 30:
					_start_raider_flee(party, settlement.position)

func _loot_village(raid: Dictionary, settlement: CampaignSettlement) -> void:
	var campaign_ref := campaign
	if campaign_ref == null:
		return

	# Calculate loot based on village production and hearth
	var hearth := settlement.hearth
	var loot_value := int(hearth * RAID_LOOT_PER_HOUR * 100)  # Base value

	# Loot primary product
	var primary_product := settlement.primary_product
	if primary_product != &"" and campaign_ref.catalog.has_item(primary_product):
		var item := campaign_ref.catalog.get_item(primary_product)
		var qty := int(hearth * RAID_LOOT_PER_HOUR * 0.5)
		if qty > 0:
			# Distribute to raider parties
			_distribute_loot_to_raiders(raid, primary_product, qty, item.base_value)
			raid.loot_gained[String(primary_product)] = raid.loot_gained.get(String(primary_product), 0) + qty

	# Loot food
	var food_items := ["grain", "meat", "cheese", "bread"]
	for food_id_str in food_items:
		var food_id := StringName(food_id_str)
		if campaign_ref.catalog.has_item(food_id):
			var item := campaign_ref.catalog.get_item(food_id)
			var qty := int(hearth * RAID_LOOT_PER_HOUR * 0.2)
			if qty > 0:
				_distribute_loot_to_raiders(raid, food_id, qty, item.base_value)
				raid.loot_gained[String(food_id)] = raid.loot_gained.get(String(food_id), 0) + qty

	# Gold loot
	var gold_loot := int(hearth * RAID_LOOT_PER_HOUR * 50)
	if gold_loot > 0:
		_distribute_gold_to_raiders(raid, gold_loot)
		raid.loot_gained["gold"] = raid.loot_gained.get("gold", 0) + gold_loot

	# Reduce village hearth
	settlement.hearth = maxf(0.0, settlement.hearth - hearth * RAID_LOOT_PER_HOUR)

	# Reduce bound town prosperity/food
	if settlement.bound_settlement_ids.size() > 0:
		var bound_id := StringName(String(settlement.bound_settlement_ids[0]))
		var bound_town := campaign_ref.get_settlement(bound_id)
		if bound_town != null:
			bound_town.prosperity = maxf(10.0, bound_town.prosperity - 1.0)
			bound_town.food_stocks = maxf(0, bound_town.food_stocks - int(hearth * RAID_LOOT_PER_HOUR * 5))

	raid.progress = raid.hours_elapsed / float(RAID_DURATION_HOURS)

func _complete_raid(raid: Dictionary, settlement: CampaignSettlement, event: CampaignMapEvent) -> void:
	var campaign_ref := campaign
	if campaign_ref == null:
		return

	# Mark village as LOOTED
	settlement.state = CampaignSettlement.STATE_LOOTED
	settlement.looted_until_day = campaign_ref.clock.day_index() + VILLAGE_LOOTED_DAYS
	settlement.is_raided = false

	# Relation penalty with village owner clan
	if settlement.owner_clan_id != &"":
		campaign_ref.rumor.get_relation_table().change(
			raid.raider_parties[0], settlement.owner_clan_id,
			RAID_RELATION_PENALTY, "village_raid"
		)

	# War score for raider faction
	var raider_faction := raid.raider_parties[0]
	var raider_party := campaign_ref.get_party(raider_faction)
	if raider_party != null:
		var raider_kingdom := raider_party.kingdom_id
		var victim_kingdom := settlement.kingdom_id
		if raider_kingdom != &"" and victim_kingdom != &"" and raider_kingdom != victim_kingdom:
			var war := campaign_ref.get_war(raider_kingdom, victim_kingdom)
			if war != null and war.is_at_war():
				war.raids_a += 1
				war.war_score_a += 5.0

	# End raid event
	event.state = CampaignMapEvent.STATE_ENDED
	event.ended_day = campaign_ref.clock.day_index()
	_active_raids.erase(String(raid.village_id))

	# Release raiders
	for raw_party_id in raid.raider_parties:
		var party := campaign_ref.get_party(StringName(String(raw_party_id)))
		if party != null:
			party.ai_state.erase("map_event_id")
			party.ai_state.erase("event_role")
			party.ai_state["raiding_complete"] = true

	campaign_ref.events.village_raided.emit(settlement.id, raider_faction)
	campaign_ref.events.raid_ended.emit(event.id, settlement.id, raid.loot_gained)

func _end_raid(raid: Dictionary, event: CampaignMapEvent, reason: String) -> void:
	var campaign_ref := campaign
	if campaign_ref == null:
		return

	# Release raiders
	for raw_party_id in raid.raider_parties:
		var party := campaign_ref.get_party(StringName(String(raw_party_id)))
		if party != null:
			party.ai_state.erase("map_event_id")
			party.ai_state.erase("event_role")
			if reason == "raiders_fled":
				var village := campaign_ref.get_settlement(StringName(String(raid.village_id)))
				var flee_from_pos := village.position if village != null else Vector2.ZERO
				_start_raider_flee(party, flee_from_pos)

	event.state = CampaignMapEvent.STATE_ENDED
	event.ended_day = campaign_ref.clock.day_index()
	_active_raids.erase(String(raid.village_id))

	campaign_ref.events.raid_ended.emit(event.id, StringName(String(raid.village_id)), {})

func _check_for_raid_relief(raid: Dictionary, settlement: CampaignSettlement, event: CampaignMapEvent) -> void:
	# Bound town may send militia/patrols
	if settlement.bound_settlement_ids.is_empty():
		return
	var bound_id := StringName(String(settlement.bound_settlement_ids[0]))
	var bound_town := campaign.get_settlement(bound_id)
	if bound_town == null:
		return

	# Check for nearby friendly parties
	var parties := campaign.registry.parties.values()
	for raw_party in parties:
		var party: CampaignMobileParty = raw_party
		if party == null or not party.is_active or party.current_settlement_id != &"":
			continue
		var party_faction := party.kingdom_id if party.kingdom_id != &"" else party.owner_clan_id
		var settlement_faction := settlement.kingdom_id if settlement.kingdom_id != &"" else settlement.owner_clan_id
		if party_faction != settlement_faction:
			continue
		var dist := party.position.distance_to(settlement.position)
		if dist < 300.0:  # Relief range
			# Check if strong enough to engage raiders
			var raider_strength := _get_raider_strength(raid)
			var relief_strength := party.troops.strength()
			if relief_strength >= raider_strength * 0.8:
				# Trigger relief battle
				_create_raid_relief_battle(raid, settlement, party, event)
				return

func _create_raid_relief_battle(raid: Dictionary, settlement: CampaignSettlement, relief_party: CampaignMobileParty, event: CampaignMapEvent) -> void:
	var relief_event := CampaignMapEvent.new(
		campaign.encounter._event_counter + 1,
		CampaignMapEvent.TYPE_ENCOUNTER,
		settlement.position
	)
	campaign.encounter._event_counter += 1
	relief_event.state = CampaignMapEvent.STATE_JOINING
	relief_event.add_attacker(relief_party.id)
	relief_party.ai_state["map_event_id"] = String(relief_event.id)
	relief_party.ai_state["event_role"] = "attacker"
	relief_party.stop()

	# Add raiders as defenders
	for raw_raider_id in raid.raider_parties:
		var raider := campaign.get_party(StringName(String(raw_raider_id)))
		if raider != null:
			relief_event.add_defender(raider.id)
			raider.ai_state["map_event_id"] = String(relief_event.id)
			raider.ai_state["event_role"] = "defender"
			raider.stop()

	relief_event.attacker_faction = relief_party.kingdom_id if relief_party.kingdom_id != &"" else relief_party.owner_clan_id
	relief_event.defender_faction = event.attacker_faction
	relief_event.created_day = campaign.clock.day_index()
	relief_event.created_hour = campaign.clock.hour_index()
	campaign.encounter.map_events[String(relief_event.id)] = relief_event

	campaign.events.encounter_started.emit(relief_event.id, relief_party.id, raid.raider_parties[0])

func _recover_village(settlement: CampaignSettlement, day_index: int) -> void:
	settlement.state = CampaignSettlement.STATE_NORMAL
	settlement.looted_until_day = 0
	# Hearth recovers slowly
	settlement.hearth = settlement.hearth * 1.1  # 10% recovery per day after looted period ends
	campaign.events.village_recovered.emit(settlement.id)

func _combine_raiders(raid: Dictionary) -> CampaignMobileParty:
	var combined := CampaignMobileParty.new(&"raid_attacker")
	for raw_party_id in raid.raider_parties:
		var party := campaign.get_party(StringName(String(raw_party_id)))
		if party == null:
			continue
		if combined.kingdom_id == &"":
			combined.kingdom_id = party.kingdom_id
			combined.owner_clan_id = party.owner_clan_id
		if combined.leader_hero_id == &"" and party.leader_hero_id != &"":
			combined.leader_hero_id = party.leader_hero_id
		combined.gold += party.gold
		for raw_entry in party.troops.entries:
			var entry: Dictionary = raw_entry
			var troop_id := StringName(String(entry.get("troop_type", "")))
			var troop := campaign.catalog.get_troop(troop_id)
			combined.troops.add(
				troop_id,
				int(entry.get("count", 0)),
				int(entry.get("wounded", 0)),
				int(entry.get("xp", 0)),
				troop.power if troop != null else float(entry.get("power", 1.0)),
				bool(entry.get("mounted", false)),
				bool(entry.get("ranged", false))
			)
	return combined

func _create_militia_party(settlement: CampaignSettlement) -> CampaignMobileParty:
	var combined := CampaignMobileParty.new(&"raid_defender")
	combined.kingdom_id = settlement.kingdom_id
	combined.owner_clan_id = settlement.owner_clan_id
	# Village militia as basic troops
	if settlement.militia > 0:
		var militia_troop := campaign.catalog.get_troop(&"militia")
		if militia_troop == null:
			militia_troop = campaign.catalog.get_troop(&"peasant")
		if militia_troop != null:
			combined.troops.add(militia_troop.id, int(settlement.militia * RAID_MILITIA_RESISTANCE), 0, 0, militia_troop.power, false, false)
	return combined

func _distribute_raid_casualties(raid: Dictionary, settlement: CampaignSettlement, result: Dictionary, is_militia_battle: bool) -> void:
	var campaign_ref := campaign
	if campaign_ref == null:
		return

	# Apply casualties to raider parties
	for raw_party_id in raid.raider_parties:
		var party := campaign_ref.get_party(StringName(String(raw_party_id)))
		if party == null:
			continue
		var casualties := result.get("attacker_party_casualties", {}).get(String(raw_party_id), result.get("attacker_casualties", {}))
		_apply_casualties_to_party(party, casualties)

	# Militia casualties (reduce village militia)
	if is_militia_battle:
		var militia_killed := int(result.get("defender_casualties", {}).get("killed", 0))
		var militia_wounded := int(result.get("defender_casualties", {}).get("wounded", 0))
		settlement.militia = maxf(0.0, settlement.militia - militia_killed - militia_wounded * 0.5)

func _apply_casualties_to_party(party: CampaignMobileParty, casualties: Dictionary) -> void:
	var killed := int(casualties.get("killed", 0))
	var wounded := int(casualties.get("wounded", 0))
	var captured := int(casualties.get("captured", 0))
	if killed > 0:
		_remove_troops(party, killed)
	_wound_random_troops(party, wounded + captured)

func _remove_troops(party: CampaignMobileParty, count: int) -> void:
	var removed := 0
	for raw_entry in party.troops.entries:
		var entry: Dictionary = raw_entry
		var available := int(entry.get("count", 0)) - int(entry.get("wounded", 0))
		if available <= 0:
			continue
		var take := min(available, count - removed)
		entry["count"] = int(entry.get("count", 0)) - take
		removed += take
		if removed >= count:
			break

func _wound_random_troops(party: CampaignMobileParty, count: int) -> void:
	var wounded := 0
	while wounded < count and party.troops.healthy_count() > 0:
		for raw_entry in party.troops.entries:
			var entry: Dictionary = raw_entry
			var healthy := int(entry.get("count", 0)) - int(entry.get("wounded", 0))
			if healthy <= 0:
				continue
			var wound_count := min(healthy, count - wounded)
			var troop_id := StringName(String(entry.get("troop_type", "")))
			party.troops.wound(troop_id, wound_count)
			wounded += wound_count
			if wounded >= count:
				break

func _distribute_loot_to_raiders(raid: Dictionary, item_id: StringName, total_qty: int, base_value: int) -> void:
	if raid.raider_parties.is_empty():
		return
	var qty_per_party := total_qty / raid.raider_parties.size()
	var remainder := total_qty % raid.raider_parties.size()
	for index in range(raid.raider_parties.size()):
		var party_id := raid.raider_parties[index]
		var party := campaign.get_party(StringName(String(party_id)))
		if party != null:
			var party_qty := qty_per_party + (1 if index < remainder else 0)
			party.items.add(item_id, party_qty, 0, base_value, 0)

func _distribute_gold_to_raiders(raid: Dictionary, total_gold: int) -> void:
	if raid.raider_parties.is_empty():
		return
	var gold_per_party := total_gold / raid.raider_parties.size()
	var remainder := total_gold % raid.raider_parties.size()
	for index in range(raid.raider_parties.size()):
		var party_id := raid.raider_parties[index]
		var party := campaign.get_party(StringName(String(party_id)))
		if party != null:
			var party_gold := gold_per_party + (1 if index < remainder else 0)
			party.gold += party_gold

func _get_raider_strength(raid: Dictionary) -> float:
	var total := 0.0
	for raw_party_id in raid.raider_parties:
		var party := campaign.get_party(StringName(String(raw_party_id)))
		if party != null:
			total += party.troops.strength()
	return total

func _get_highest_tactics(party_ids: Array) -> float:
	var max_tactics := 0.0
	for raw_party_id in party_ids:
		var party := campaign.get_party(StringName(String(raw_party_id)))
		if party != null and party.leader_hero_id != &"":
			var hero := campaign.get_hero(party.leader_hero_id)
			if hero != null:
				var tactics := float(hero.skills.get("tactics", 0)) / 1000.0
				if tactics > max_tactics:
					max_tactics = tactics
	return max_tactics

func _start_raider_flee(party: CampaignMobileParty, from_position: Vector2) -> void:
	if campaign == null:
		return
	if not party.ai_state.get("fleeing", false):
		party.ai_state["flee_base_speed"] = party.speed
	party.speed = float(party.ai_state.get("flee_base_speed", party.speed)) * 1.5
	var flee_dir := (party.position - from_position).normalized()
	if flee_dir.length() < 0.001:
		flee_dir = Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized()
	var target_pos := party.position + flee_dir * 500.0
	if campaign.terrain != null:
		var cell := campaign.terrain.nearest_passable_cell(target_pos)
		if cell.x >= 0:
			target_pos = campaign.terrain.cell_to_world(cell)
	party.ai_state["fleeing"] = true
	party.ai_state["flee_from"] = {"x": from_position.x, "y": from_position.y}
	campaign.order_party(party.id, target_pos, &"")

func _party_leader_hero_ids(party_ids: Array) -> Array[StringName]:
	var hero_ids: Array[StringName] = []
	for raw_party_id in party_ids:
		var party := campaign.get_party(StringName(String(raw_party_id)))
		if party != null and party.leader_hero_id != &"":
			hero_ids.append(party.leader_hero_id)
	return hero_ids

static func _string_array(arr: Array) -> Array:
	var result: Array = []
	for p in arr:
		result.append(String(p))
	return result

static func _stringname_array(arr: Array) -> Array:
	var result: Array = []
	for p in arr:
		result.append(StringName(String(p)))
	return result
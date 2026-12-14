class_name CampaignEncounterBehavior
extends CampaignBehavior
## Detects hostile party encounters, manages MapEvents, handles joining,
## fleeing, and battle resolution (auto-resolve or player tactical bridge).

const ENCounter_RADIUS := 120.0
const JOIN_RADIUS := 300.0
const FLEE_SPEED_MULT := 1.5
const BATTLE_TIMEOUT_HOURS := 24

var campaign: Campaign
var auto_resolve_model: CampaignAutoResolveModel
var map_events: Dictionary = {}  # event_id -> CampaignMapEvent
var _event_counter: int = 0


func _init() -> void:
	super(&"encounter")
	auto_resolve_model = CampaignAutoResolveModel.new()


func register_events(events: CampaignEvents) -> void:
	events.movement_tick.connect(_on_movement_tick)
	events.hourly_tick.connect(_on_hourly_tick)
	events.daily_tick.connect(_on_daily_tick)
	events.party_arrived.connect(_on_party_arrived)


func on_campaign_start() -> void:
	campaign = get_campaign()
	if campaign != null:
		auto_resolve_model = CampaignAutoResolveModel.new()


func on_campaign_loaded() -> void:
	campaign = get_campaign()


func save_data() -> Dictionary:
	var events_data: Array = []
	for event_id in map_events:
		var event: CampaignMapEvent = map_events[event_id]
		events_data.append(event.to_dict())
	return {
		"map_events": events_data,
		"event_counter": _event_counter,
	}


func load_data(data: Dictionary) -> void:
	map_events.clear()
	_event_counter = int(data.get("event_counter", 0))
	var raw_events: Variant = data.get("map_events", [])
	if raw_events is Array:
		for raw in raw_events:
			if raw is Dictionary:
				var event := CampaignMapEvent.from_dict(raw, campaign)
				map_events[String(event.id)] = event


func _on_movement_tick(dt_hours: float) -> void:
	if campaign == null:
		return
	# Detect new encounters
	_detect_encounters()
	# Process ongoing events
	_process_events(dt_hours)
	# Update flee behavior
	_process_fleeing_parties(dt_hours)


func _on_hourly_tick(hour_index: int) -> void:
	if campaign == null:
		return
	# Update event states, check for timeouts
	for raw_event in map_events.values():
		var event: CampaignMapEvent = raw_event
		if not event.is_active():
			continue
		# Battle timeout
		var hours_since := (campaign.clock.day_index() - event.created_day) * 24 + (campaign.clock.hour_index() - event.created_hour)
		if hours_since > BATTLE_TIMEOUT_HOURS and event.state == CampaignMapEvent.STATE_BATTLE:
			_force_resolve_event(event)


func _on_daily_tick(day_index: int) -> void:
	# Clean up ended events older than 7 days
	var to_remove: Array = []
	for event_id in map_events:
		var event: CampaignMapEvent = map_events[event_id]
		if event.state == CampaignMapEvent.STATE_ENDED:
			if day_index - event.ended_day > 7:
				to_remove.append(event_id)
	for eid in to_remove:
		map_events.erase(eid)


func _on_party_arrived(party_id, settlement_id) -> void:
	# Party arrived at settlement - check for siege/raid targets first
	var pid := StringName(String(party_id))
	var party := campaign.get_party(pid)
	if party == null:
		return

	# Check for siege target
	var besiege_target: String = String(party.ai_state.get("besiege_target", ""))
	if besiege_target != "" and besiege_target == String(settlement_id):
		_create_siege_event(party, campaign.get_settlement(settlement_id))
		return

	# Check for raid target
	var raid_target: String = String(party.ai_state.get("raid_target", ""))
	if raid_target != "" and raid_target == String(settlement_id):
		_create_raid_event(party, campaign.get_settlement(settlement_id))
		return

	# Party arrived at settlement - remove from any open field events
	for event_id in map_events:
		var event: CampaignMapEvent = map_events[event_id]
		if event.get_side(pid) != "" and event.state != CampaignMapEvent.STATE_ENDED:
			# Party entered settlement during event - they escape
			event.remove_party(pid)
			campaign.events.party_order_issued.emit(pid, &"")


func _detect_encounters() -> void:
	if campaign == null:
		return

	var parties := campaign.registry.parties.values()
	for raw_party_a in parties:
		var party_a: CampaignMobileParty = raw_party_a
		if party_a == null or not party_a.is_active or party_a.is_moving():
			# Only check stationary or recently arrived parties for new encounters
			# Moving parties are checked when they arrive or during perception
			continue
		if party_a.current_settlement_id != &"":
			continue  # In settlement, not on field

		# Check perception radius for hostile parties
		var nearby := campaign.movement.perceive(party_a.id, ENCounter_RADIUS)
		for perceived in nearby:
			var party_b := campaign.get_party(StringName(String(perceived["party_id"])))
			if party_b == null or not party_b.is_active:
				continue
			if party_b.current_settlement_id != &"":
				continue

			# Check hostility
			if _are_hostile(party_a, party_b):
				# Check if already in an event together
				if not _share_active_event(party_a.id, party_b.id):
					_create_encounter(party_a, party_b)


func _are_hostile(party_a: CampaignMobileParty, party_b: CampaignMobileParty) -> bool:
	# Same kingdom = not hostile (unless rebellion)
	if party_a.kingdom_id != &"" and party_a.kingdom_id == party_b.kingdom_id:
		return false
	# Bandits hostile to everyone except bandits
	if party_a.party_kind == CampaignMobileParty.KIND_BANDIT:
		return party_b.party_kind != CampaignMobileParty.KIND_BANDIT
	if party_b.party_kind == CampaignMobileParty.KIND_BANDIT:
		return true
	# Rebels hostile to kingdom parties
	if party_a.party_kind == CampaignMobileParty.KIND_REBEL:
		return party_b.kingdom_id != &""
	if party_b.party_kind == CampaignMobileParty.KIND_REBEL:
		return party_a.kingdom_id != &""
	# Lord/patrol/merc/garrison/militia hostile if different kingdom
	if party_a.kingdom_id != party_b.kingdom_id:
		return true
	# Caravans/villagers not hostile to anyone (they flee)
	if party_a.party_kind in [CampaignMobileParty.KIND_CARAVAN, CampaignMobileParty.KIND_VILLAGER]:
		return false
	if party_b.party_kind in [CampaignMobileParty.KIND_CARAVAN, CampaignMobileParty.KIND_VILLAGER]:
		return false
	return false


func _share_active_event(id_a: StringName, id_b: StringName) -> bool:
	for event in map_events.values():
		if not event.is_active():
			continue
		if event.get_side(id_a) != "" and event.get_side(id_b) != "":
			return true
	return false


func _create_encounter(attacker: CampaignMobileParty, defender: CampaignMobileParty) -> void:
	# Determine who is attacker based on aggression/strength
	var atk: CampaignMobileParty
	var def: CampaignMobileParty
	if attacker.party_kind == CampaignMobileParty.KIND_BANDIT:
		atk = attacker
		def = defender
	elif defender.party_kind == CampaignMobileParty.KIND_BANDIT:
		atk = defender
		def = attacker
	else:
		# Stronger party attacks
		var str_a := attacker.troops.strength()
		var str_d := defender.troops.strength()
		if str_a >= str_d:
			atk = attacker
			def = defender
		else:
			atk = defender
			def = attacker

	_event_counter += 1
	var event_id := StringName("event_%06d" % _event_counter)
	var event := CampaignMapEvent.new(event_id, CampaignMapEvent.TYPE_ENCOUNTER, atk.position)
	event.state = CampaignMapEvent.STATE_JOINING
	event.add_attacker(atk.id)
	event.add_defender(def.id)
	event.attacker_faction = atk.kingdom_id if atk.kingdom_id != &"" else atk.owner_clan_id
	event.defender_faction = def.kingdom_id if def.kingdom_id != &"" else def.owner_clan_id
	event.created_day = campaign.clock.day_index()
	event.created_hour = campaign.clock.hour_index()
	event.can_player_join = (atk.party_kind == CampaignMobileParty.KIND_PLAYER or def.party_kind == CampaignMobileParty.KIND_PLAYER)
	map_events[String(event_id)] = event

	# Set AI state for both parties
	atk.ai_state["map_event_id"] = String(event_id)
	atk.ai_state["event_role"] = "attacker"
	def.ai_state["map_event_id"] = String(event_id)
	def.ai_state["event_role"] = "defender"

	# Stop movement
	atk.stop()
	def.stop()

	# Nearby parties may join
	_try_join_nearby_parties(event)

	campaign.events.encounter_started.emit(event_id, atk.id, def.id)


func _create_siege_event(attacker: CampaignMobileParty, settlement: CampaignSettlement) -> void:
	if settlement == null or settlement.kind not in ["TOWN", "CASTLE"]:
		return

	_event_counter += 1
	var event_id := StringName("event_%06d" % _event_counter)
	var event := CampaignMapEvent.new(event_id, CampaignMapEvent.TYPE_SIEGE, settlement.position)
	event.state = CampaignMapEvent.STATE_JOINING
	event.add_attacker(attacker.id)
	# Add garrison as defender
	if settlement.garrison_party != null:
		event.add_defender(settlement.garrison_party.id)
	event.attacker_faction = attacker.kingdom_id if attacker.kingdom_id != &"" else attacker.owner_clan_id
	event.defender_faction = settlement.kingdom_id if settlement.kingdom_id != &"" else settlement.owner_clan_id
	event.created_day = campaign.clock.day_index()
	event.created_hour = campaign.clock.hour_index()
	event.can_player_join = (attacker.party_kind == CampaignMobileParty.KIND_PLAYER)
	map_events[String(event_id)] = event

	# Set AI state for attacker
	attacker.ai_state["map_event_id"] = String(event_id)
	attacker.ai_state["event_role"] = "attacker"
	attacker.stop()

	# Stop garrison
	if settlement.garrison_party != null:
		settlement.garrison_party.ai_state["map_event_id"] = String(event_id)
		settlement.garrison_party.ai_state["event_role"] = "defender"
		settlement.garrison_party.stop()

	# Mark settlement under siege
	settlement.is_under_siege = true

	# Nearby parties may join
	_try_join_nearby_parties(event)

	campaign.events.siege_started.emit(event_id, settlement.id, event.attacker_faction)

	# If army, add all army members
	if attacker.army != &"":
		var army := campaign.get_army(attacker.army)
		if army != null:
			for raw_member_id in army.member_parties:
				var member := campaign.get_party(StringName(String(raw_member_id)))
				if member != null and member != attacker:
					event.add_attacker(member.id)
					member.ai_state["map_event_id"] = String(event_id)
					member.ai_state["event_role"] = "attacker"
					member.stop()


func _create_raid_event(attacker: CampaignMobileParty, settlement: CampaignSettlement) -> void:
	if settlement == null or settlement.kind != "VILLAGE":
		return

	_event_counter += 1
	var event_id := StringName("event_%06d" % _event_counter)
	var event := CampaignMapEvent.new(event_id, CampaignMapEvent.TYPE_RAID, settlement.position)
	event.state = CampaignMapEvent.STATE_JOINING
	event.add_attacker(attacker.id)
	# Village militia is not a party, but we track it in the settlement
	event.attacker_faction = attacker.kingdom_id if attacker.kingdom_id != &"" else attacker.owner_clan_id
	event.defender_faction = settlement.kingdom_id if settlement.kingdom_id != &"" else settlement.owner_clan_id
	event.created_day = campaign.clock.day_index()
	event.created_hour = campaign.clock.hour_index()
	event.can_player_join = (attacker.party_kind == CampaignMobileParty.KIND_PLAYER)
	map_events[String(event_id)] = event

	# Set AI state for attacker
	attacker.ai_state["map_event_id"] = String(event_id)
	attacker.ai_state["event_role"] = "attacker"
	attacker.stop()

	# Mark village as being raided
	settlement.is_raided = true
	settlement.state = CampaignSettlement.STATE_BEING_RAIDED

	# Nearby parties may join
	_try_join_nearby_parties(event)

	campaign.events.village_raid_started.emit(settlement.id, event.attacker_faction)


func _try_join_nearby_parties(event: CampaignMapEvent) -> void:
	if campaign == null:
		return

	var parties := campaign.registry.parties.values()
	for raw_party in parties:
		var party: CampaignMobileParty = raw_party
		if party == null or not party.is_active:
			continue
		if party.current_settlement_id != &"":
			continue
		if event.get_side(party.id) != "":
			continue

		var dist := party.position.distance_to(event.location)
		if dist > JOIN_RADIUS:
			continue

		# Determine side based on faction
		var party_faction := party.kingdom_id if party.kingdom_id != &"" else party.owner_clan_id
		if party_faction == event.attacker_faction:
			event.add_attacker(party.id)
			party.ai_state["map_event_id"] = String(event.id)
			party.ai_state["event_role"] = "attacker"
			party.stop()
		elif party_faction == event.defender_faction:
			event.add_defender(party.id)
			party.ai_state["map_event_id"] = String(event.id)
			party.ai_state["event_role"] = "defender"
			party.stop()
		# Neutral parties don't join

	campaign.events.encounter_started.emit(event.id, event.attacker_parties[0], event.defender_parties[0])


func _process_events(dt_hours: float) -> void:
	for raw_event in map_events.values():
		var event: CampaignMapEvent = raw_event
		if not event.is_active():
			continue

		if event.state == CampaignMapEvent.STATE_JOINING:
			# Give a brief joining window, then start battle/siege/raid
			event.state = CampaignMapEvent.STATE_BATTLE

		elif event.state == CampaignMapEvent.STATE_BATTLE:
			# Handle siege events - delegate to siege behavior
			if event.event_type == CampaignMapEvent.TYPE_SIEGE:
				if campaign.siege != null:
					campaign.siege._process_siege_event(event, dt_hours)
				continue

			# Handle raid events - delegate to raid behavior
			if event.event_type == CampaignMapEvent.TYPE_RAID:
				if campaign.raid != null:
					campaign.raid._process_raid_event(event, dt_hours)
				continue

			# Check if player is involved and wants tactical battle
			if event.can_player_join and not event.player_invited:
				var player_party := campaign.get_player_party()
				if player_party != null and event.get_side(player_party.id) != "":
					event.player_invited = true
					_offer_player_battle(event)
					return  # Wait for player decision

			# Auto-resolve
			_resolve_event_auto(event)

		elif event.state == CampaignMapEvent.STATE_RESOLVING:
			# Apply results, handle prisoners, loot, etc.
			var rng := campaign.rng.stream(&"battle")
			_apply_event_result(event, rng)
			event.state = CampaignMapEvent.STATE_ENDED
			event.ended_day = campaign.clock.day_index()
			campaign.events.battle_ended.emit(event.id, event.battle_result)


func _offer_player_battle(event: CampaignMapEvent) -> void:
	# Pause campaign time and emit signal for UI
	campaign.events.battle_started.emit(event.id)
	# The UI will call player_choose_battle_mode(event_id, mode)
	# Modes: "hero", "commander", "auto", "retreat"


func _resolve_event_auto(event: CampaignMapEvent) -> void:
	if campaign == null:
		return

	if event.attacker_parties.is_empty() or event.defender_parties.is_empty():
		event.state = CampaignMapEvent.STATE_ENDED
		return

	var attacker := _combine_parties(event.attacker_parties, &"battle_attacker")
	var defender := _combine_parties(event.defender_parties, &"battle_defender")

	if attacker.troops.healthy_count() <= 0 or defender.troops.healthy_count() <= 0:
		event.battle_result = {
			"winner_side": "defender" if attacker.troops.healthy_count() <= 0 else "attacker",
			"attacker_casualties": {"killed": 0, "wounded": 0, "captured": 0},
			"defender_casualties": {"killed": 0, "wounded": 0, "captured": 0},
			"attacker_hero_casualties": [],
			"defender_hero_casualties": [],
			"loot": 0,
		}
		event.state = CampaignMapEvent.STATE_RESOLVING
		return

	# Get RNG stream
	var rng := campaign.rng.stream(&"battle")

	# Terrain modifier at event location
	var terrain_mod := 1.0
	if campaign.terrain != null:
		terrain_mod = campaign.terrain.speed_factor_at(event.location)

	# Siege modifier if at settlement
	var siege_mod := 1.0
	if event.event_type == CampaignMapEvent.TYPE_SIEGE:
		siege_mod = 1.5  # Defender bonus

	# Tactics bonus from leaders
	var atk_tactics := 0.0
	var def_tactics := 0.0
	if attacker.leader_hero_id != &"":
		var hero := campaign.get_hero(attacker.leader_hero_id)
		if hero != null:
			atk_tactics = float(hero.skills.get("tactics", 0)) / 1000.0
	if defender.leader_hero_id != &"":
		var hero := campaign.get_hero(defender.leader_hero_id)
		if hero != null:
			def_tactics = float(hero.skills.get("tactics", 0)) / 1000.0

	# Simulate
	var result: Dictionary = auto_resolve_model.simulate(
		attacker, defender, rng,
		terrain_mod, siege_mod,
		atk_tactics, def_tactics,
		campaign.catalog,
		_party_leader_hero_ids(event.attacker_parties),
		_party_leader_hero_ids(event.defender_parties)
	)
	result["attacker_party_casualties"] = _distribute_side_casualties(
		event.attacker_parties, result.get("attacker_casualties", {})
	)
	result["defender_party_casualties"] = _distribute_side_casualties(
		event.defender_parties, result.get("defender_casualties", {})
	)

	event.battle_result = result
	event.state = CampaignMapEvent.STATE_RESOLVING


func _party_leader_hero_ids(party_ids: Array) -> Array[StringName]:
	var hero_ids: Array[StringName] = []
	for raw_party_id in party_ids:
		var party := campaign.get_party(StringName(String(raw_party_id)))
		if party != null and party.leader_hero_id != &"":
			hero_ids.append(party.leader_hero_id)
	return hero_ids


func _combine_parties(party_ids: Array, combined_id: StringName) -> CampaignMobileParty:
	var combined := CampaignMobileParty.new(combined_id)
	for raw_party_id in party_ids:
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


func _distribute_side_casualties(party_ids: Array, raw_casualties: Variant) -> Dictionary:
	var result: Dictionary = {}
	var capacities: Dictionary = {}
	for raw_party_id in party_ids:
		var party_id := StringName(String(raw_party_id))
		var party := campaign.get_party(party_id)
		if party == null:
			continue
		var key := String(party_id)
		capacities[key] = party.troops.healthy_count()
		result[key] = {"killed": 0, "wounded": 0, "captured": 0}
	if not (raw_casualties is Dictionary):
		return result

	var casualties: Dictionary = raw_casualties
	for casualty_type in ["killed", "wounded", "captured"]:
		var requested := maxi(0, int(casualties.get(casualty_type, 0)))
		var available_total := 0
		for capacity in capacities.values():
			available_total += int(capacity)
		var to_assign := mini(requested, available_total)
		if to_assign <= 0:
			continue
		var remaining := to_assign
		var keys: Array = capacities.keys()
		keys.sort()
		for key in keys:
			var capacity := int(capacities[key])
			if capacity <= 0:
				continue
			var allocation := mini(
				capacity,
				int(floor(float(to_assign) * float(capacity) / float(available_total)))
			)
			if allocation <= 0:
				continue
			var party_casualties: Dictionary = result[key]
			party_casualties[casualty_type] = allocation
			result[key] = party_casualties
			capacities[key] = capacity - allocation
			remaining -= allocation
		while remaining > 0:
			var assigned_this_pass := false
			for key in keys:
				if int(capacities[key]) <= 0:
					continue
				var party_casualties: Dictionary = result[key]
				party_casualties[casualty_type] = int(party_casualties[casualty_type]) + 1
				result[key] = party_casualties
				capacities[key] = int(capacities[key]) - 1
				remaining -= 1
				assigned_this_pass = true
				if remaining <= 0:
					break
			if not assigned_this_pass:
				break
	return result


func _apply_event_result(event: CampaignMapEvent, rng: RandomNumberGenerator) -> void:
	if campaign == null:
		return

	var result: Dictionary = event.battle_result
	var winner_side: String = result.get("winner_side", "defender")
	var winner_party_ids: Array = event.attacker_parties if winner_side == "attacker" else event.defender_parties
	var captured_stacks: Array = []

	# Apply casualties to all parties in event
	for party_id in event.get_all_parties():
		var party: CampaignMobileParty = campaign.get_party(party_id)
		if party == null:
			continue

		var side: String = event.get_side(party_id)
		if side == "":
			continue

		var is_winner: bool = (side == "attacker" and winner_side == "attacker") or (side == "defender" and winner_side == "defender")
		var per_party_casualties: Dictionary = result.get("%s_party_casualties" % side, {})
		var casualties: Dictionary = per_party_casualties.get(
			String(party_id), result.get("%s_casualties" % side, {})
		)
		var killed: int = int(casualties.get("killed", 0))
		var wounded: int = int(casualties.get("wounded", 0))
		var captured: int = int(casualties.get("captured", 0))
		if killed > 0:
			_remove_troops(party, killed)
		var newly_wounded := _wound_random_troops(party, wounded + captured, rng)
		if captured > 0 and not winner_party_ids.is_empty():
			captured_stacks.append_array(_capture_wounded_troops(party, newly_wounded, captured))

		if is_winner:
			party.morale = minf(100.0, party.morale + 10.0)
			# Gain XP for troops
			party.troops.gain_xp(5)
			party.troops.upgrade_pass()
		else:
			party.morale = maxf(0.0, party.morale - 20.0)

			# Flee if still has troops
			if party.troops.healthy_count() > 0:
				_start_fleeing(party, event.location)

	_distribute_captured_troops(winner_party_ids, captured_stacks)

	# Handle hero casualties
	_apply_hero_casualties(event, result, winner_side)

	# Distribute loot to winner parties
	_apply_loot(event, result, winner_side)


func _apply_hero_casualties(event: CampaignMapEvent, result: Dictionary, winner_side: String) -> void:
	for side_key in ["attacker", "defender"]:
		var casualties: Array = result.get("%s_hero_casualties" % side_key, [])
		for hc in casualties:
			var hero_id: StringName = StringName(String(hc.get("hero_id", "")))
			var outcome: String = hc.get("outcome", "wounded")
			var hero := campaign.get_hero(hero_id)
			if hero == null:
				continue

			match outcome:
				"killed":
					hero.is_alive = false
					hero.death_day = campaign.clock.day_index()
					hero.death_cause = "battle"
					# Remove from party
					if hero.party_id != &"":
						var party := campaign.get_party(hero.party_id)
						if party != null:
							party.leader_hero_id = &""
							# Find next hero in party or disband
				"wounded":
					hero.health = maxi(1, int(hero.health * 0.3))
				"captured":
					hero.location_state = "PRISONER"
					hero.captor = event.attacker_faction if winner_side == "attacker" else event.defender_faction


func _apply_loot(event: CampaignMapEvent, result: Dictionary, winner_side: String) -> void:
	var loot: int = int(result.get("loot", 0))
	if loot <= 0:
		return

	var loser_parties: Array = event.defender_parties if winner_side == "attacker" else event.attacker_parties
	var winner_parties: Array = []
	for pid in event.get_all_parties():
		if event.get_side(pid) == winner_side:
			winner_parties.append(pid)

	if loser_parties.is_empty() or winner_parties.is_empty():
		return

	var total_loser_gold := 0
	for loser_id in loser_parties:
		var loser := campaign.get_party(loser_id)
		if loser != null:
			total_loser_gold += maxi(0, loser.gold)
	var actual_loot := mini(loot, total_loser_gold)
	if actual_loot <= 0:
		return
	var remaining_loot := actual_loot
	for loser_id in loser_parties:
		var loser := campaign.get_party(loser_id)
		if loser == null or total_loser_gold <= 0:
			continue
		var deduction := mini(
			maxi(0, loser.gold),
			int(floor(float(actual_loot) * float(maxi(0, loser.gold)) / float(total_loser_gold)))
		)
		loser.gold -= deduction
		remaining_loot -= deduction
	for loser_id in loser_parties:
		if remaining_loot <= 0:
			break
		var loser := campaign.get_party(loser_id)
		if loser == null or loser.gold <= 0:
			continue
		loser.gold -= 1
		remaining_loot -= 1
	var share: int = actual_loot / winner_parties.size()
	var remainder: int = actual_loot % winner_parties.size()
	for index in range(winner_parties.size()):
		var pid: StringName = winner_parties[index]
		var party := campaign.get_party(pid)
		if party != null:
			var party_share := share + (1 if index < remainder else 0)
			party.gold += party_share
			if party.party_kind == CampaignMobileParty.KIND_BANDIT:
				party.ai_state["bandit_loot_gold"] = (
					int(party.ai_state.get("bandit_loot_gold", 0)) + party_share
				)


func _remove_troops(party: CampaignMobileParty, count: int) -> void:
	var removed := 0
	for raw_entry in party.troops.entries:
		var entry: Dictionary = raw_entry
		var available := int(entry.get("count", 0)) - int(entry.get("wounded", 0))
		if available <= 0:
			continue
		var take: int = min(available, count - removed)
		entry["count"] = int(entry.get("count", 0)) - take
		removed += take
		if removed >= count:
			break


func _capture_wounded_troops(
	party: CampaignMobileParty,
	wound_allocations: Array,
	count: int
) -> Array:
	var captured: Array = []
	var remaining := count
	for raw_allocation in wound_allocations:
		if remaining <= 0:
			break
		var allocation: Dictionary = raw_allocation
		var taken := mini(int(allocation.get("count", 0)), remaining)
		if taken <= 0:
			continue
		var removed := _remove_wounded_troops(
			party,
			StringName(String(allocation.get("troop_type", ""))),
			taken
		)
		if removed <= 0:
			continue
		captured.append({
			"troop_type": StringName(String(allocation.get("troop_type", ""))),
			"count": removed,
			"xp": int(allocation.get("xp", 0)),
			"power": float(allocation.get("power", 1.0)),
			"mounted": bool(allocation.get("mounted", false)),
			"ranged": bool(allocation.get("ranged", false)),
		})
		remaining -= removed
	return captured


func _remove_wounded_troops(party: CampaignMobileParty, troop_id: StringName, count: int) -> int:
	var remaining := count
	for index in range(party.troops.entries.size() - 1, -1, -1):
		var entry: Dictionary = party.troops.entries[index]
		if String(entry.get("troop_type", "")) != String(troop_id):
			continue
		var taken := mini(int(entry.get("wounded", 0)), remaining)
		entry["count"] = int(entry.get("count", 0)) - taken
		entry["wounded"] = int(entry.get("wounded", 0)) - taken
		remaining -= taken
		if int(entry.get("count", 0)) <= 0:
			party.troops.entries.remove_at(index)
		if remaining <= 0:
			break
	return count - remaining


func _distribute_captured_troops(winner_party_ids: Array, captured_stacks: Array) -> void:
	if winner_party_ids.is_empty() or captured_stacks.is_empty():
		return
	var winners: Array[CampaignMobileParty] = []
	for raw_id in winner_party_ids:
		var winner := campaign.get_party(StringName(String(raw_id)))
		if winner != null:
			winners.append(winner)
	if winners.is_empty():
		return

	for raw_stack in captured_stacks:
		var stack: Dictionary = raw_stack
		var count := int(stack.get("count", 0))
		var share := count / winners.size()
		var remainder := count % winners.size()
		for index in range(winners.size()):
			var prisoner_count := share + (1 if index < remainder else 0)
			if prisoner_count <= 0:
				continue
			winners[index].prisoners.add(
				StringName(String(stack.get("troop_type", ""))),
				prisoner_count,
				0,
				int(stack.get("xp", 0)),
				float(stack.get("power", 1.0)),
				bool(stack.get("mounted", false)),
				bool(stack.get("ranged", false))
			)


func _start_fleeing(party: CampaignMobileParty, from_position: Vector2) -> void:
	if campaign == null:
		return
	if not party.ai_state.get("fleeing", false):
		party.ai_state["flee_base_speed"] = party.speed
	party.speed = float(party.ai_state.get("flee_base_speed", party.speed)) * FLEE_SPEED_MULT
	# Flee directly away from battle
	var flee_dir := (party.position - from_position).normalized()
	if flee_dir.length() < 0.001:
		flee_dir = Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized()

	var flee_dist := 500.0
	var target_pos := party.position + flee_dir * flee_dist

	# Find nearest passable cell
	if campaign.terrain != null:
		var cell := campaign.terrain.nearest_passable_cell(target_pos)
		if cell.x >= 0:
			target_pos = campaign.terrain.cell_to_world(cell)

	party.ai_state["fleeing"] = true
	party.ai_state["flee_from"] = {"x": from_position.x, "y": from_position.y}
	campaign.order_party(party.id, target_pos, &"")


func _process_fleeing_parties(dt_hours: float) -> void:
	if campaign == null:
		return

	for raw_party in campaign.registry.parties.values():
		var party: CampaignMobileParty = raw_party
		if party == null or not party.is_active:
			continue
		if not party.ai_state.get("fleeing", false):
			continue

		if not party.ai_state.has("flee_base_speed"):
			party.ai_state["flee_base_speed"] = party.speed
		party.speed = float(party.ai_state["flee_base_speed"]) * FLEE_SPEED_MULT

		# Check if far enough from threat
		var flee_from: Dictionary = party.ai_state.get("flee_from", {})
		if flee_from:
			var threat_pos := Vector2(float(flee_from.get("x", 0)), float(flee_from.get("y", 0)))
			if party.position.distance_to(threat_pos) > 800.0:
				party.ai_state["fleeing"] = false
				party.ai_state.erase("flee_from")
				party.speed = float(party.ai_state["flee_base_speed"])
				party.ai_state.erase("flee_base_speed")
				party.stop()
				# Find safe settlement
				_seek_safe_settlement(party)


func _seek_safe_settlement(party: CampaignMobileParty) -> void:
	if campaign == null:
		return
	var best: CampaignSettlement = null
	var best_dist: float = INF
	for raw_settlement in campaign.registry.settlements.values():
		var s: CampaignSettlement = raw_settlement
		if s == null or s.is_hideout:
			continue
		if s.kingdom_id != &"" and s.kingdom_id != party.kingdom_id:
			continue
		var dist := party.position.distance_to(s.position)
		if dist < best_dist:
			best_dist = dist
			best = s
	if best != null:
		campaign.order_party_to_settlement(party.id, best.id)


func _wound_random_troops(
	party: CampaignMobileParty,
	count: int,
	rng: RandomNumberGenerator
) -> Array:
	var wounded: int = 0
	var allocations: Array = []
	while wounded < count and party.troops.healthy_count() > 0:
		var entries := party.troops.entries.duplicate()
		entries.shuffle()
		for raw_entry in entries:
			var entry: Dictionary = raw_entry
			var healthy := int(entry.get("count", 0)) - int(entry.get("wounded", 0))
			if healthy <= 0:
				continue
			var wound_count: int = min(healthy, count - wounded)
			var troop_id := StringName(String(entry.get("troop_type", "")))
			party.troops.wound(troop_id, wound_count)
			allocations.append({
				"troop_type": troop_id,
				"count": wound_count,
				"xp": int(entry.get("xp", 0)),
				"power": float(entry.get("power", 1.0)),
				"mounted": bool(entry.get("mounted", false)),
				"ranged": bool(entry.get("ranged", false)),
			})
			wounded += wound_count
			if wounded >= count:
				break
	return allocations


func _force_resolve_event(event: CampaignMapEvent) -> void:
	# Timeout - stronger side wins
	var result: Dictionary = {
		"winner_side": "attacker" if event.get_attacker_strength(campaign) >= event.get_defender_strength(campaign) else "defender",
		"attacker_casualties": {"killed": 0, "wounded": 0, "captured": 0},
		"defender_casualties": {"killed": 0, "wounded": 0, "captured": 0},
		"battle_log": ["Battle timed out - forced resolution"],
	}
	event.battle_result = result
	event.state = CampaignMapEvent.STATE_RESOLVING


func player_choose_battle_mode(event_id: StringName, mode: String) -> void:
	var event: CampaignMapEvent = map_events.get(String(event_id))
	if event == null:
		return

	match mode:
		"hero":
			# Launch tactical battle in hero mode
			_launch_tactical_battle(event, "hero")
		"commander":
			_launch_tactical_battle(event, "commander")
		"auto":
			event.can_player_join = false
			_resolve_event_auto(event)
		"retreat":
			# Player retreats - auto-resolve as loss
			event.battle_result = {"winner_side": "defender" if event.get_side(campaign.player_party_id) == "attacker" else "attacker"}
			event.state = CampaignMapEvent.STATE_RESOLVING


func _launch_tactical_battle(event: CampaignMapEvent, mode: String) -> void:
	if campaign == null:
		return

	# Build battle context for tactical game
	var player_party := campaign.get_player_party()
	var is_attacker := event.get_side(player_party.id) == "attacker"

	# Sum up forces
	var player_troops := 0
	var enemy_troops := 0
	for pid in event.get_all_parties():
		var party := campaign.get_party(pid)
		if party == null:
			continue
		if event.get_side(pid) == event.get_side(player_party.id):
			player_troops += party.troops.total_count()
		else:
			enemy_troops += party.troops.total_count()

	var context := {
		"event_id": String(event.id),
		"mode": mode,
		"player_troops": player_troops,
		"enemy_troops": enemy_troops,
		"player_party_id": String(player_party.id),
		"enemy_name": _get_enemy_name(event, is_attacker),
		"is_attacker": is_attacker,
	}

	# Emit signal for UI to start tactical battle
	campaign.events.tactical_battle_requested.emit(context)


func _get_enemy_name(event: CampaignMapEvent, is_attacker: bool) -> String:
	var enemy_side: String = "defender" if is_attacker else "attacker"
	var enemy_party_id: StringName = event.defender_parties[0] if is_attacker else event.attacker_parties[0]
	var enemy_party := campaign.get_party(enemy_party_id)
	if enemy_party != null:
		return enemy_party.name
	return "Enemy"


func get_event(event_id: StringName) -> CampaignMapEvent:
	return map_events.get(String(event_id))


func get_active_events() -> Array:
	var result := []
	for event in map_events.values():
		if event.is_active():
			result.append(event)
	return result


func get_events_near(position: Vector2, radius: float) -> Array:
	var result := []
	for event in map_events.values():
		if event.is_active() and event.location.distance_to(position) <= radius:
			result.append(event)
	return result
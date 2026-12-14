class_name CampaignSiegeBehavior
extends CampaignBehavior
## Manages siege MapEvents: besieger camping, progress, assaults, relief, and capture.

const SIEGE_PROGRESS_PER_DAY := 0.15  # Base progress per day (modified by engineering, walls)
const SIEGE_ASSAULT_THRESHOLD := 1.0  # Progress needed for assault
const SIEGE_STARVATION_DAYS := 3      # Days without food before attrition
const MIN_BESIEGER_STRENGTH_RATIO := 1.5  # vs garrison+militia for AI to consider siege

var campaign: Campaign
var auto_resolve_model: CampaignAutoResolveModel
var _active_sieges: Dictionary = {}  # settlement_id -> siege_data

func _init() -> void:
	super(&"siege")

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
		_rebuild_active_sieges()

func _rebuild_active_sieges() -> void:
	_active_sieges.clear()
	for raw_event in campaign.encounter.map_events.values():
		var event: CampaignMapEvent = raw_event
		if event.event_type == CampaignMapEvent.TYPE_SIEGE and event.is_active():
			_active_sieges[String(event.defender_parties[0])] = {
				"event_id": event.id,
				"settlement_id": event.defender_parties[0],
				"besieger_parties": event.attacker_parties.duplicate(),
				"progress": 0.0,
				"food_days": 0,
				"state": "CAMP",
			}

func save_data() -> Dictionary:
	var sieges_data: Array = []
	for key in _active_sieges:
		var siege: Dictionary = _active_sieges[key]
		sieges_data.append({
			"settlement_id": String(siege.settlement_id),
			"event_id": String(siege.event_id),
			"besieger_parties": _string_array(siege.besieger_parties),
			"progress": siege.progress,
			"food_days": siege.food_days,
			"state": siege.state,
		})
	return {"active_sieges": sieges_data}

func load_data(data: Dictionary) -> void:
	_active_sieges.clear()
	var raw_sieges: Variant = data.get("active_sieges", [])
	if raw_sieges is Array:
		for raw in raw_sieges:
			if raw is Dictionary:
				var siege: Dictionary = raw
				_active_sieges[String(siege.get("settlement_id", ""))] = {
					"event_id": StringName(String(siege.get("event_id", ""))),
					"settlement_id": StringName(String(siege.get("settlement_id", ""))),
					"besieger_parties": _stringname_array(siege.get("besieger_parties", [])),
					"progress": float(siege.get("progress", 0.0)),
					"food_days": int(siege.get("food_days", 0)),
					"state": String(siege.get("state", "CAMP")),
				}

func _on_hourly_tick(_hour_index: int) -> void:
	# Update besieger positions, check for relief battles
	if campaign == null:
		return
	for siege_key in _active_sieges:
		var siege: Dictionary = _active_sieges[siege_key]
		var event: CampaignMapEvent = campaign.encounter.get_event(StringName(String(siege.event_id)))
		if event == null or not event.is_active():
			continue
		# Keep besiegers near settlement
		_maintain_siege_positions(siege, event)

func _process_siege_event(event: CampaignMapEvent, dt_hours: float) -> void:
	# Called hourly from encounter behavior for active siege events
	if campaign == null:
		return

	# Sync with _active_sieges
	var settlement_id := String(event.defender_parties[0]) if not event.defender_parties.is_empty() else ""
	if settlement_id == "":
		return

	var siege: Dictionary = _active_sieges.get(settlement_id)
	if siege == null:
		# Create new siege data from event
		siege = {
			"event_id": event.id,
			"settlement_id": StringName(settlement_id),
			"besieger_parties": event.attacker_parties.duplicate(),
			"progress": 0.0,
			"food_days": 0,
			"state": "CAMP",
		}
		_active_sieges[settlement_id] = siege

	# Update besieger parties list from event
	siege.besieger_parties = event.attacker_parties.duplicate()

	# Update progress hourly (fraction of daily progress)
	var settlement := campaign.get_settlement(StringName(settlement_id))
	if settlement == null:
		return

	var daily_progress := _calculate_progress_gain(siege, settlement)
	var hourly_progress := daily_progress / 24.0
	siege.progress += hourly_progress

	# Check for assault conditions
	if siege.progress >= SIEGE_ASSAULT_THRESHOLD:
		_initiate_assault(siege, settlement, event)

	# Update event state
	if siege.state == "CAMP" and siege.progress >= 0.5:
		siege.state = "PREPARING_ASSAULT"
	elif siege.state == "PREPARING_ASSAULT" and siege.progress >= SIEGE_ASSAULT_THRESHOLD:
		siege.state = "ASSAULTING"

	# Emit progress event
	campaign.events.siege_progress.emit(siege.event_id, siege.progress, siege.state)

	# Check if siege ended
	if event.state == CampaignMapEvent.STATE_ENDED:
		_active_sieges.erase(settlement_id)

func _on_daily_tick(day_index: int) -> void:
	if campaign == null:
		return
	var to_remove: Array = []
	for siege_key in _active_sieges:
		var siege: Dictionary = _active_sieges[siege_key]
		var settlement: CampaignSettlement = campaign.get_settlement(StringName(String(siege.settlement_id)))
		if settlement == null:
			to_remove.append(siege_key)
			continue
		_process_siege_day(siege, settlement, day_index)
	for key in to_remove:
		_active_sieges.erase(key)

func _process_siege_day(siege: Dictionary, settlement: CampaignSettlement, day_index: int) -> void:
	var event: CampaignMapEvent = campaign.encounter.get_event(StringName(String(siege.event_id)))
	if event == null or not event.is_active():
		return

	# Calculate daily progress
	var progress_gain := _calculate_progress_gain(siege, settlement)
	siege.progress += progress_gain

	# Food consumption for besiegers
	_process_besieger_food(siege, settlement)

	# Food consumption for defenders
	_process_defender_food(settlement, day_index)

	# Check for assault conditions
	if siege.progress >= SIEGE_ASSAULT_THRESHOLD:
		_initiate_assault(siege, settlement, event)

	# Check for relief (friendly armies arriving)
	_check_for_relief(siege, settlement, event)

	# Check for surrender (starvation, no relief)
	_check_for_surrender(siege, settlement, day_index)

	# Update event state
	if siege.state == "CAMP" and siege.progress >= 0.5:
		siege.state = "PREPARING_ASSAULT"
	elif siege.state == "PREPARING_ASSAULT" and siege.progress >= SIEGE_ASSAULT_THRESHOLD:
		siege.state = "ASSAULTING"

	# Emit progress event
	campaign.events.siege_progress.emit(siege.event_id, siege.progress, siege.state)

func _calculate_progress_gain(siege: Dictionary, settlement: CampaignSettlement) -> float:
	var campaign_ref := campaign
	if campaign_ref == null:
		return 0.0

	# Base progress
	var progress := SIEGE_PROGRESS_PER_DAY

	# Engineering skill bonus (highest among besieger leaders)
	var max_engineering := 0
	for raw_party_id in siege.besieger_parties:
		var party := campaign_ref.get_party(StringName(String(raw_party_id)))
		if party != null and party.leader_hero_id != &"":
			var hero := campaign_ref.get_hero(party.leader_hero_id)
			if hero != null:
				var eng := int(hero.skills.get("engineering", 0))
				if eng > max_engineering:
					max_engineering = eng
	progress += max_engineering * 0.01  # 1% per engineering level

	# Army size bonus
	var total_besieger_troops := 0
	for raw_party_id in siege.besieger_parties:
		var party := campaign_ref.get_party(StringName(String(raw_party_id)))
		if party != null:
			total_besieger_troops += party.troops.healthy_count()
	if total_besieger_troops > 200:
		progress *= 1.2
	elif total_besieger_troops > 500:
		progress *= 1.5

	# Wall level penalty
	var wall_level := int(settlement.buildings.get("walls", 1))
	progress /= wall_level

	# Siege engines (if implemented later)
	# progress *= siege_engine_factor

	return maxf(0.01, progress)

func _process_besieger_food(siege: Dictionary, settlement: CampaignSettlement) -> void:
	var campaign_ref := campaign
	if campaign_ref == null:
		return
	var total_food := 0
	var total_troops := 0
	for raw_party_id in siege.besieger_parties:
		var party := campaign_ref.get_party(StringName(String(raw_party_id)))
		if party != null:
			total_troops += party.troops.healthy_count()
			# Consume food from party items
			var food_consumed := 0
			for raw_entry in party.items.entries:
				var entry: Dictionary = raw_entry
				var item := campaign_ref.catalog.get_item(StringName(String(entry.get("item_type", ""))))
				if item != null and item.category == "FOOD":
					var available := int(entry.get("count", 0))
					var take := min(available, party.troops.healthy_count() - food_consumed)
					if take > 0:
						entry["count"] = available - take
						food_consumed += take
						total_food += take
					if food_consumed >= party.troops.healthy_count():
						break
	# If not enough food, increase food_days counter
	if total_food < total_troops:
		siege.food_days += 1
		# Cohesion loss for armies
		for raw_party_id in siege.besieger_parties:
			var party := campaign_ref.get_party(StringName(String(raw_party_id)))
			if party != null and party.army != &"":
				var army := campaign_ref.get_army(party.army)
				if army != null:
					army.cohesion = maxf(0.0, army.cohesion - 5.0)
	else:
		siege.food_days = 0

func _process_defender_food(settlement: CampaignSettlement, day_index: int) -> void:
	# Defenders consume from settlement food_stocks
	var garrison_size := 0
	if settlement.garrison_party != null:
		garrison_size = settlement.garrison_party.troops.healthy_count()
	var militia_size := int(settlement.militia)
	var total_defenders := garrison_size + militia_size
	var food_needed := ceil(float(total_defenders) / 20.0)  # Same as party food consumption
	var food_available := settlement.food_stocks
	if food_available >= food_needed:
		settlement.food_stocks -= food_needed
	else:
		settlement.food_stocks = 0
		# Starvation effects
		settlement.loyalty = maxf(0.0, settlement.loyalty - 5.0)
		settlement.prosperity = maxf(0.0, settlement.prosperity - 2.0)
		# Defender attrition
		if settlement.garrison_party != null:
			settlement.garrison_party.troops.wound_random(ceil(garrison_size * 0.02))
		settlement.militia = maxf(0.0, settlement.militia * 0.98)

func _initiate_assault(siege: Dictionary, settlement: CampaignSettlement, event: CampaignMapEvent) -> void:
	# Combine besieger parties
	var attacker := _combine_besiegers(siege)
	# Combine defender parties (garrison + militia)
	var defender := _combine_defenders(settlement)

	if attacker.troops.healthy_count() <= 0 or defender.troops.healthy_count() <= 0:
		return

	# Wall defense bonus
	var wall_level := int(settlement.buildings.get("walls", 1))
	var wall_bonus := 1.0 + wall_level * 0.2  # 1.2, 1.4, 1.6

	# Tactics bonus
	var atk_tactics := _get_highest_tactics(siege.besieger_parties)
	var def_tactics := 0.0
	if settlement.garrison_party != null and settlement.garrison_party.leader_hero_id != &"":
		var hero := campaign.get_hero(settlement.garrison_party.leader_hero_id)
		if hero != null:
			def_tactics = float(hero.skills.get("tactics", 0)) / 1000.0

	# Simulate assault
	var rng := campaign.rng.stream(&"battle")
	var result: Dictionary = auto_resolve_model.simulate(
		attacker, defender, rng,
		1.0, wall_bonus,  # terrain_mod, siege_mod
		atk_tactics, def_tactics,
		campaign.catalog,
		_party_leader_hero_ids(siege.besieger_parties),
		[settlement.garrison_party.leader_hero_id] if settlement.garrison_party != null and settlement.garrison_party.leader_hero_id != &"" else []
	)

	# Distribute casualties
	_distribute_assault_casualties(siege, settlement, result)

	# Check outcome
	var winner_side := result.get("winner_side", "defender")
	if winner_side == "attacker":
		_capture_settlement(siege, settlement, event)
	else:
		# Assault failed - besiegers retreat, progress reset
		siege.progress = maxf(0.0, siege.progress - 0.3)
		siege.state = "CAMP"
		campaign.events.siege_assault_failed.emit(siege.event_id, settlement.id)

func _capture_settlement(siege: Dictionary, settlement: CampaignSettlement, event: CampaignMapEvent) -> void:
	var campaign_ref := campaign
	if campaign_ref == null:
		return

	# Determine new owner (army leader's clan or strongest besieger clan)
	var new_owner_clan := _determine_new_owner(siege)
	var old_owner_clan := settlement.owner_clan_id

	# Transfer ownership
	settlement.owner_clan_id = new_owner_clan
	var new_owner_clan_obj := campaign_ref.get_clan(new_owner_clan)
	settlement.kingdom_id = new_owner_clan_obj.kingdom_id if new_owner_clan_obj != null else &""
	settlement.is_under_siege = false

	# Prosperity and loyalty penalties
	settlement.prosperity = maxf(10.0, settlement.prosperity * 0.7)
	settlement.loyalty = 30.0
	settlement.security = 20.0

	# Buildings may be damaged
	for building_id in settlement.buildings:
		if rng.randf() < 0.3:
			settlement.buildings[building_id] = maxi(0, settlement.buildings[building_id] - 1)

	# Garrison re-forms from besiegers
	_form_new_garrison(settlement, siege)

	# End siege event
	event.state = CampaignMapEvent.STATE_ENDED
	event.ended_day = campaign_ref.clock.day_index()
	_active_sieges.erase(String(siege.settlement_id))

	# Fire events
	campaign_ref.events.siege_ended.emit(event.id, settlement.id, new_owner_clan, "assault")
	campaign_ref.events.settlement_owner_changed.emit(settlement.id, old_owner_clan, new_owner_clan, "siege")

	# Trigger fief distribution decision if kingdom
	var fief_clan_obj := campaign_ref.get_clan(new_owner_clan)
	if fief_clan_obj != null and fief_clan_obj.kingdom_id != &"":
		campaign_ref.propose_fief_distribution(fief_clan_obj.kingdom_id, settlement.id, new_owner_clan)

func _check_for_relief(siege: Dictionary, settlement: CampaignSettlement, event: CampaignMapEvent) -> void:
	# Check for nearby friendly armies/parties
	var settlement_faction := settlement.kingdom_id if settlement.kingdom_id != &"" else settlement.owner_clan_id
	var parties := campaign.registry.parties.values()
	for raw_party in parties:
		var party: CampaignMobileParty = raw_party
		if party == null or not party.is_active or party.current_settlement_id != &"":
			continue
		var party_faction := party.kingdom_id if party.kingdom_id != &"" else party.owner_clan_id
		if party_faction != settlement_faction:
			continue
		var dist := party.position.distance_to(settlement.position)
		if dist < 500.0:  # Relief range
			# Check if strong enough to engage besiegers
			var besieger_strength := _get_besieger_strength(siege)
			var relief_strength := party.troops.strength()
			if party.army != &"":
				var army := campaign.get_army(party.army)
				if army != null:
					for raw_member_id in army.member_parties:
						var member := campaign.get_party(StringName(String(raw_member_id)))
						if member != null:
							relief_strength += member.troops.strength()
			if relief_strength >= besieger_strength * 0.7:
				# Trigger relief battle
				_create_relief_battle(siege, settlement, party, event)
				return

func _create_relief_battle(siege: Dictionary, settlement: CampaignSettlement, relief_party: CampaignMobileParty, event: CampaignMapEvent) -> void:
	# Create a new battle event between relief force and besiegers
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

	# Add besiegers as defenders
	for raw_besieger_id in siege.besieger_parties:
		var besieger := campaign.get_party(StringName(String(raw_besieger_id)))
		if besieger != null:
			relief_event.add_defender(besieger.id)
			besieger.ai_state["map_event_id"] = String(relief_event.id)
			besieger.ai_state["event_role"] = "defender"
			besieger.stop()

	relief_event.attacker_faction = relief_party.kingdom_id if relief_party.kingdom_id != &"" else relief_party.owner_clan_id
	relief_event.defender_faction = event.attacker_faction
	relief_event.created_day = campaign.clock.day_index()
	relief_event.created_hour = campaign.clock.hour_index()
	campaign.encounter.map_events[String(relief_event.id)] = relief_event

	campaign.events.encounter_started.emit(relief_event.id, relief_party.id, siege.besieger_parties[0])

func _check_for_surrender(siege: Dictionary, settlement: CampaignSettlement, day_index: int) -> void:
	# Defenders surrender if starving for too long and no relief
	if settlement.food_stocks <= 0:
		var last_food_day := settlement.last_food_day if settlement.has_method("get") and settlement.get("last_food_day", null) != null else day_index
		var days_starving := day_index - last_food_day
		if days_starving > SIEGE_STARVATION_DAYS * 2:
			# Check for nearby relief
			var has_relief := false
			var parties := campaign.registry.parties.values()
			for raw_party in parties:
				var party: CampaignMobileParty = raw_party
				if party == null or not party.is_active:
					continue
				var party_faction := party.kingdom_id if party.kingdom_id != &"" else party.owner_clan_id
				var settlement_faction := settlement.kingdom_id if settlement.kingdom_id != &"" else settlement.owner_clan_id
				if party_faction == settlement_faction:
					var dist := party.position.distance_to(settlement.position)
					if dist < 500.0:
						has_relief = true
						break
			if not has_relief:
				_surrender_settlement(siege, settlement, event)

func _surrender_settlement(siege: Dictionary, settlement: CampaignSettlement, event: CampaignMapEvent) -> void:
	# Similar to capture but with less prosperity loss
	var campaign_ref := campaign
	if campaign_ref == null:
		return

	var new_owner_clan := _determine_new_owner(siege)
	var old_owner_clan := settlement.owner_clan_id

	settlement.owner_clan_id = new_owner_clan
	var new_owner_clan_obj := campaign_ref.get_clan(new_owner_clan)
	settlement.kingdom_id = new_owner_clan_obj.kingdom_id if new_owner_clan_obj != null else &""
	settlement.is_under_siege = false

	settlement.prosperity = maxf(10.0, settlement.prosperity * 0.85)
	settlement.loyalty = 40.0
	settlement.security = 30.0

	_form_new_garrison(settlement, siege)

	event.state = CampaignMapEvent.STATE_ENDED
	event.ended_day = campaign_ref.clock.day_index()
	_active_sieges.erase(String(siege.settlement_id))

	campaign_ref.events.siege_ended.emit(event.id, settlement.id, new_owner_clan, "surrender")
	campaign_ref.events.settlement_owner_changed.emit(settlement.id, old_owner_clan, new_owner_clan, "siege_surrender")

func _maintain_siege_positions(siege: Dictionary, event: CampaignMapEvent) -> void:
	var campaign_ref := campaign
	if campaign_ref == null:
		return
	var settlement := campaign_ref.get_settlement(StringName(String(siege.settlement_id)))
	if settlement == null:
		return
	for raw_party_id in siege.besieger_parties:
		var party := campaign_ref.get_party(StringName(String(raw_party_id)))
		if party != null and party.is_active and party.is_moving():
			# Keep them near settlement
			var target_pos := settlement.position + Vector2(randf_range(-100, 100), randf_range(-100, 100))
			campaign_ref.order_party(party.id, target_pos, settlement.id)

func _combine_besiegers(siege: Dictionary) -> CampaignMobileParty:
	var combined := CampaignMobileParty.new(&"siege_attacker")
	for raw_party_id in siege.besieger_parties:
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

func _combine_defenders(settlement: CampaignSettlement) -> CampaignMobileParty:
	var combined := CampaignMobileParty.new(&"siege_defender")
	combined.kingdom_id = settlement.kingdom_id
	combined.owner_clan_id = settlement.owner_clan_id
	if settlement.garrison_party != null:
		combined.leader_hero_id = settlement.garrison_party.leader_hero_id
		combined.gold += settlement.garrison_party.gold
		for raw_entry in settlement.garrison_party.troops.entries:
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
	# Add militia as basic troops
	if settlement.militia > 0:
		var militia_troop := campaign.catalog.get_troop(&"militia")
		if militia_troop != null:
			combined.troops.add(militia_troop.id, int(settlement.militia), 0, 0, militia_troop.power, false, false)
	return combined

func _distribute_assault_casualties(siege: Dictionary, settlement: CampaignSettlement, result: Dictionary) -> void:
	# Apply casualties to besieger parties
	for raw_party_id in siege.besieger_parties:
		var party := campaign.get_party(StringName(String(raw_party_id)))
		if party == null:
			continue
		var casualties := result.get("attacker_party_casualties", {}).get(String(raw_party_id), result.get("attacker_casualties", {}))
		_apply_casualties_to_party(party, casualties)

	# Apply casualties to garrison
	if settlement.garrison_party != null:
		var casualties := result.get("defender_casualties", {})
		_apply_casualties_to_party(settlement.garrison_party, casualties)

	# Militia casualties
	var militia_casualties := int(result.get("defender_casualties", {}).get("killed", 0) * 0.5)
	settlement.militia = maxf(0.0, settlement.militia - militia_casualties)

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

func _get_besieger_strength(siege: Dictionary) -> float:
	var total := 0.0
	for raw_party_id in siege.besieger_parties:
		var party := campaign.get_party(StringName(String(raw_party_id)))
		if party != null:
			total += party.troops.strength()
	return total

func _determine_new_owner(siege: Dictionary) -> StringName:
	# Find the clan with the most contribution (troops, progress)
	var best_clan := &""
	var best_score := 0.0
	var clan_scores: Dictionary = {}
	for raw_party_id in siege.besieger_parties:
		var party := campaign.get_party(StringName(String(raw_party_id)))
		if party == null or party.owner_clan_id == &"":
			continue
		var clan_id := party.owner_clan_id
		var score := party.troops.healthy_count()
		clan_scores[String(clan_id)] = clan_scores.get(String(clan_id), 0.0) + score
	for clan_id_str in clan_scores:
		if clan_scores[clan_id_str] > best_score:
			best_score = clan_scores[clan_id_str]
			best_clan = StringName(clan_id_str)
	if best_clan == &"":
		# Fallback to first besieger's clan
		for raw_party_id in siege.besieger_parties:
			var party := campaign.get_party(StringName(String(raw_party_id)))
			if party != null and party.owner_clan_id != &"":
				return party.owner_clan_id
	return best_clan

func _form_new_garrison(settlement: CampaignSettlement, siege: Dictionary) -> void:
	var campaign_ref := campaign
	if campaign_ref == null:
		return
	var new_owner_clan := _determine_new_owner(siege)
	var clan := campaign_ref.get_clan(new_owner_clan)
	if clan == null:
		return

	# Take troops from besiegers to form garrison
	var garrison := CampaignMobileParty.new(campaign_ref.registry.new_id("garrison"), clan.name + " Garrison")
	garrison.party_kind = CampaignMobileParty.KIND_GARRISON
	garrison.owner_clan_id = new_owner_clan
	garrison.kingdom_id = clan.kingdom_id
	garrison.current_settlement_id = settlement.id
	garrison.home_settlement_id = settlement.id
	garrison.position = settlement.position
	garrison.is_active = true
	garrison.is_visible = true

	var troops_needed := 100
	for raw_party_id in siege.besieger_parties:
		var party := campaign_ref.get_party(StringName(String(raw_party_id)))
		if party == null or party.owner_clan_id != new_owner_clan:
			continue
		for raw_entry in party.troops.entries:
			var entry: Dictionary = raw_entry
			var troop_id := StringName(String(entry.get("troop_type", "")))
			var available := int(entry.get("count", 0)) - int(entry.get("wounded", 0))
			if available <= 0:
				continue
			var take := min(available, troops_needed)
			var troop := campaign_ref.catalog.get_troop(troop_id)
			if troop != null:
				garrison.troops.add(troop_id, take, 0, 0, troop.power, troop.is_mounted, troop.is_ranged)
			entry["count"] = int(entry.get("count", 0)) - take
			troops_needed -= take
			if troops_needed <= 0:
				break
		if troops_needed <= 0:
			break

	if garrison.troops.total_count() > 0:
		settlement.garrison_party = garrison
		campaign_ref.registry.add_party(garrison)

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
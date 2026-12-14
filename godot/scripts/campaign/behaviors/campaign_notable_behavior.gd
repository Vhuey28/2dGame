class_name CampaignNotableBehavior
extends CampaignBehavior
## Notable system: village headmen, town merchants/artisans/gang leaders.
##
## Notables own recruit slots and workshops, have power, and their relations
## with lords drive recruitment access and loyalty.

const NOTABLE_TYPES := ["HEADMAN", "MERCHANT", "ARTISAN", "GANG_LEADER"]
const NOTABLES_PER_VILLAGE := 1
const NOTABLES_PER_TOWN := 4
const NOTABLES_PER_CASTLE := 1
const POWER_BASE := 10
const POWER_PER_PROSPERITY := 0.1
const RELATION_DECAY := 0.5

var campaign: Campaign
var enabled: bool = false

func _init() -> void:
	super(&"notable")
	enabled = false


func register_events(events: CampaignEvents) -> void:
	events.daily_tick.connect(_on_daily_tick)


func on_campaign_start() -> void:
	campaign = get_campaign()
	_register_generator_notables()


func set_enabled(value: bool) -> void:
	enabled = value


func on_campaign_loaded() -> void:
	campaign = get_campaign()
	# Register generator's notables in settlement.notables array
	_register_generator_notables()


func _register_generator_notables() -> void:
	if campaign == null:
		return
	# Clear existing notables arrays and repopulate from heroes with is_notable=true
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement == null or settlement.is_hideout:
			continue
		settlement.notables.clear()
	
	for raw_hero in campaign.registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if hero != null and hero.is_alive and hero.is_notable and hero.settlement_id != &"":
			var settlement := campaign.get_settlement(hero.settlement_id)
			if settlement != null and not settlement.is_hideout:
				if not settlement.notables.has(hero.id):
					settlement.notables.append(hero.id)


func _spawn_notables() -> void:
	if campaign == null:
		return
	
	var rng := campaign.rng.stream(&"notable")
	
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement == null or settlement.is_hideout:
			continue
		
		var notable_count := 0
		if settlement.kind == "VILLAGE":
			notable_count = NOTABLES_PER_VILLAGE
		elif settlement.kind == "TOWN":
			notable_count = NOTABLES_PER_TOWN
		elif settlement.kind == "CASTLE":
			notable_count = NOTABLES_PER_CASTLE
		
		_spawn_notables_for_settlement(settlement, notable_count, rng)


func _spawn_notables_for_settlement(settlement: CampaignSettlement, notable_count: int, rng: RandomNumberGenerator) -> void:
	if campaign == null or settlement == null or notable_count <= 0:
		return
	
	for i in range(notable_count):
		var notable_type: String = NOTABLE_TYPES[rng.randi_range(0, NOTABLE_TYPES.size() - 1)]
		if settlement.kind == "VILLAGE":
			notable_type = "HEADMAN"
		elif settlement.kind == "CASTLE":
			notable_type = "GANG_LEADER" if rng.randf() < 0.5 else "MERCHANT"
		
		var notable: CampaignHero = _create_notable(settlement, notable_type, rng)
		if notable != null:
			settlement.notables.append(notable.id)
			
			if campaign.events != null:
				campaign.events.chronicle_entry.emit({
					"day": campaign.clock.day_index(),
					"type": "notable_spawned",
					"actors": [String(notable.id)],
					"location": String(settlement.id),
					"text_key": "notable_established",
					"params": {"notable": notable.name, "type": notable_type, "settlement": settlement.name},
				})


func _spawn_notables() -> void:
	if campaign == null:
		return
	
	var rng := campaign.rng.stream(&"notable")
	
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement == null or settlement.is_hideout:
			continue
		
		var notable_count := 0
		if settlement.kind == "VILLAGE":
			notable_count = NOTABLES_PER_VILLAGE
		elif settlement.kind == "TOWN":
			notable_count = NOTABLES_PER_TOWN
		elif settlement.kind == "CASTLE":
			notable_count = NOTABLES_PER_CASTLE
		
		_spawn_notables_for_settlement(settlement, notable_count, rng)
		if settlement.kind == "VILLAGE":
			notable_count = NOTABLES_PER_VILLAGE
		elif settlement.kind == "TOWN":
			notable_count = NOTABLES_PER_TOWN
		elif settlement.kind == "CASTLE":
			notable_count = NOTABLES_PER_CASTLE
		
		for i in range(notable_count):
			var notable_type: String = NOTABLE_TYPES[rng.randi_range(0, NOTABLE_TYPES.size() - 1)]
			if settlement.kind == "VILLAGE":
				notable_type = "HEADMAN"
			elif settlement.kind == "CASTLE":
				notable_type = "GANG_LEADER" if rng.randf() < 0.5 else "MERCHANT"
			
			var notable: CampaignHero = _create_notable(settlement, notable_type, rng)
			if notable != null:
				settlement.notables.append(notable.id)
				
				if campaign.events != null:
					campaign.events.chronicle_entry.emit({
						"day": campaign.clock.day_index(),
						"type": "notable_spawned",
						"actors": [String(notable.id)],
						"location": String(settlement.id),
						"text_key": "notable_established",
						"params": {"notable": notable.name, "type": notable_type, "settlement": settlement.name},
					})


func _ensure_notables_exist() -> void:
	if campaign == null:
		return
	
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement == null or settlement.is_hideout:
			continue
		
		# Clean up dead notables
		var valid_notables: Array = []
		for notable_id in settlement.notables:
			var notable := campaign.get_hero(notable_id)
			if notable != null and notable.is_alive:
				valid_notables.append(notable_id)
			else:
				# Notable died, will be replaced
				pass
		
		settlement.notables = valid_notables
		
		# Only replace dead notables, don't add beyond what generator created
		# The generator creates 150 notables total, which is more than the per-settlement targets
		# So we only need to ensure dead notables are replaced
		var target_count := 0
		if settlement.kind == "VILLAGE":
			target_count = NOTABLES_PER_VILLAGE
		elif settlement.kind == "TOWN":
			target_count = NOTABLES_PER_TOWN
		elif settlement.kind == "CASTLE":
			target_count = NOTABLES_PER_CASTLE
		
		# Only spawn if we have FEWER than the minimum target (e.g., all dead)
		# and the generator's notables didn't cover this settlement
		if valid_notables.is_empty() and target_count > 0:
			_spawn_notables_for_settlement(settlement, target_count)


func _create_notable(settlement: CampaignSettlement, notable_type: String, rng: RandomNumberGenerator) -> CampaignHero:
	if campaign == null:
		return null
	
	var name_suffix := notable_type
	if notable_type == "HEADMAN":
		name_suffix = "Headman"
	elif notable_type == "MERCHANT":
		name_suffix = "Merchant"
	elif notable_type == "ARTISAN":
		name_suffix = "Artisan"
	elif notable_type == "GANG_LEADER":
		name_suffix = "Gang Leader"
	
	var hero := CampaignHero.new(campaign.registry.new_id("hero"), "%s %s" % [settlement.name, name_suffix])
	hero.culture = settlement.culture
	hero.gender = "MALE" if rng.randf() < 0.5 else "FEMALE"
	hero.birth_day = campaign.clock.day_index() - rng.randi_range(25 * 365, 65 * 365)
	hero.is_notable = true
	hero.occupation = "NOTABLE_%s" % notable_type
	hero.settlement_id = settlement.id
	
	# Notables have lower combat, higher social/economic skills
	hero.skills = {
		"leadership": rng.randi_range(1, 3),
		"tactics": rng.randi_range(0, 2),
		"steward": rng.randi_range(2, 5),
		"trade": rng.randi_range(2, 5),
		"scouting": rng.randi_range(0, 2),
		"riding": rng.randi_range(0, 2),
		"combat": rng.randi_range(0, 2),
		"guile": rng.randi_range(1, 3),
		"lore": rng.randi_range(1, 4),
		"craft": rng.randi_range(2, 5),
		"survival": rng.randi_range(1, 3),
	}
	
	# Traits biased toward social
	hero.traits = {
		"honor": rng.randi_range(-1, 1),
		"mercy": rng.randi_range(0, 2),
		"valor": rng.randi_range(-1, 1),
		"calculating": rng.randi_range(0, 2),
		"generosity": rng.randi_range(0, 2),
	}
	
	hero.power = POWER_BASE + int(settlement.prosperity * POWER_PER_PROSPERITY)
	
	campaign.registry.add_hero(hero)
	return hero


func _on_daily_tick(_day_index: int) -> void:
	if campaign == null or not enabled:
		return
	
	var rng := campaign.rng.stream(&"notable")
	
	# Process notable daily activities
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement == null or settlement.is_hideout:
			continue
		
		for notable_id in settlement.notables:
			var notable := campaign.get_hero(notable_id)
			if notable == null or not notable.is_alive:
				continue
			
			# Relation decay with lords who haven't interacted
			_decay_relations(notable)
			
			# Notable activities based on type
			_process_notable_activity(notable, settlement, rng)
	
	# Check for dead notables and replace
	_ensure_notables_exist()


func _decay_relations(notable: CampaignHero) -> void:
	if campaign == null:
		return
	
	var rumor_behavior := campaign.get_behavior(&"rumor")
	if rumor_behavior == null or rumor_behavior.get_relation_table() == null:
		return
	
	var rt: CampaignRelationTable = rumor_behavior.get_relation_table()
	
	# Decay relations with all lords slightly
	for raw_hero in campaign.registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if hero == null or not hero.is_alive or not hero.is_lord:
			continue
		if hero.clan_id == &"":
			continue
		
		var current := rt.get_relation(notable.id, hero.id)
		if current > 0:
			rt.change(notable.id, hero.id, -RELATION_DECAY, "time")


func _process_notable_activity(notable: CampaignHero, settlement: CampaignSettlement, rng: RandomNumberGenerator) -> void:
	if notable.occupation == "NOTABLE_HEADMAN":
		# Headman manages village, resolves disputes
		# Increase village hearth slightly if prosperity is low
		if settlement.hearth < 50 and rng.randf() < 0.1:
			settlement.hearth = min(100, settlement.hearth + 1)
		
	elif notable.occupation == "NOTABLE_MERCHANT":
		# Merchant trades, increases town prosperity
		if settlement.kind == "TOWN" and rng.randf() < 0.1:
			settlement.prosperity = min(10000, settlement.prosperity + 2)
		
	elif notable.occupation == "NOTABLE_ARTISAN":
		# Artisan produces goods, supports workshop
		if settlement.kind == "TOWN" and rng.randf() < 0.1:
			# Boost workshop output if any
			for workshop_id in settlement.workshops:
				var workshop: CampaignWorkshop = settlement.workshops[workshop_id]
				if workshop != null:
					workshop.daily_output *= 1.05
		
	elif notable.occupation == "NOTABLE_GANG_LEADER":
		# Gang leader extorts, reduces security but provides recruits
		if settlement.security > 10 and rng.randf() < 0.1:
			settlement.security = max(10, settlement.security - 2)
			# Add thug recruits to pool
			var thug_id := campaign.catalog.get_troop(settlement.culture + "_thug")
			if thug_id != null:
				settlement.recruit_pool[thug_id] = settlement.recruit_pool.get(thug_id, 0) + rng.randi_range(1, 3)


# --- Public API ---

func get_notables_in_settlement(settlement_id: StringName) -> Array:
	if campaign == null:
		return []
	
	var settlement := campaign.get_settlement(settlement_id)
	if settlement == null:
		return []
	
	var result: Array = []
	for notable_id in settlement.notables:
		var notable := campaign.get_hero(notable_id)
		if notable != null and notable.is_alive:
			result.append({
				"notable_id": String(notable_id),
				"name": notable.name,
				"type": notable.occupation.replace("NOTABLE_", ""),
				"power": notable.power,
				"skills": notable.skills.duplicate(true),
				"traits": notable.traits.duplicate(true),
			})
	return result


func get_recruit_slots(settlement_id: StringName) -> Dictionary:
	if campaign == null:
		return {}
	
	var settlement := campaign.get_settlement(settlement_id)
	if settlement == null:
		return {}
	
	# Return recruit pool from all notables in settlement
	var combined: Dictionary = {}
	for notable_id in settlement.notables:
		var notable := campaign.get_hero(notable_id)
		if notable != null and notable.is_alive:
			# Notables contribute to recruit pool based on power and type
			var slots := _get_notable_recruit_slots(notable)
			for troop_id in slots:
				combined[troop_id] = combined.get(troop_id, 0) + slots[troop_id]
	
	return combined


func _get_notable_recruit_slots(notable: CampaignHero) -> Dictionary:
	# Return recruit slots based on notable type and power
	var slots: Dictionary = {}
	var base_slots: int = max(1, notable.power / 10)
	
	if notable.occupation == "NOTABLE_HEADMAN":
		# Villagers: militia, peasants
		slots[notable.culture + "_peasant"] = base_slots
	elif notable.occupation == "NOTABLE_MERCHANT":
		# Merchants: crossbowmen, cavalry
		slots[notable.culture + "_crossbowman"] = base_slots / 2
		slots[notable.culture + "_horseman"] = base_slots / 2
	elif notable.occupation == "NOTABLE_ARTISAN":
		# Artisans: infantry, engineers
		slots[notable.culture + "_infantry"] = base_slots
	elif notable.occupation == "NOTABLE_GANG_LEADER":
		# Gangs: thugs, rogues
		slots[notable.culture + "_thug"] = base_slots
	
	return slots


func get_relation_with_lord(settlement_id: StringName, lord_id: StringName) -> int:
	if campaign == null:
		return 0
	
	var settlement := campaign.get_settlement(settlement_id)
	if settlement == null:
		return 0
	
	var max_relation: int = 0
	var rumor_behavior: CampaignRumorBehavior = campaign.get_behavior(&"rumor")
	if rumor_behavior == null or rumor_behavior.get_relation_table() == null:
		return 0
	
	var rt: CampaignRelationTable = rumor_behavior.get_relation_table()
	
	for notable_id in settlement.notables:
		var notable := campaign.get_hero(notable_id)
		if notable != null and notable.is_alive:
			var rel := rt.get_relation(notable_id, lord_id)
			if rel > max_relation:
				max_relation = rel
	
	return max_relation


func change_relation_with_lord(settlement_id: StringName, lord_id: StringName, delta: int, reason: String) -> void:
	if campaign == null:
		return
	
	var settlement: CampaignSettlement = campaign.get_settlement(settlement_id)
	if settlement == null:
		return
	
	var rumor_behavior: CampaignRumorBehavior = campaign.get_behavior(&"rumor")
	if rumor_behavior == null or rumor_behavior.get_relation_table() == null:
		return
	
	var rt: CampaignRelationTable = rumor_behavior.get_relation_table()
	
	for notable_id in settlement.notables:
		var notable := campaign.get_hero(notable_id)
		if notable != null and notable.is_alive:
			rt.change(notable_id, lord_id, delta, reason)


func save_data() -> Dictionary:
	return {
		"enabled": enabled,
	}


func load_data(data: Dictionary) -> void:
	enabled = bool(data.get("enabled", true))
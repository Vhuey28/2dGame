class_name CampaignSuccessionBehavior
extends CampaignBehavior
## Minimal succession logic for clan leaders and kingdom rulers.

var campaign: Campaign


func _init(behavior_id: StringName = &"succession") -> void:
	super(behavior_id)


func register_events(events: CampaignEvents) -> void:
	events.hero_died.connect(_on_hero_died)


func on_campaign_start() -> void:
	campaign = get_campaign()


func on_campaign_loaded() -> void:
	campaign = get_campaign()


func determine_successor(clan_id: StringName) -> StringName:
	if campaign == null:
		return &""
	var clan := campaign.get_clan(clan_id)
	if clan == null:
		return &""
	var current_leader := campaign.get_hero(clan.leader_id)
	var best_hero: CampaignHero = null
	var best_rank := 999
	var best_age := -1
	for member_id in clan.member_ids:
		var hero := campaign.get_hero(StringName(String(member_id)))
		if hero == null or not hero.is_alive or hero.is_child:
			continue
		var rank := 4
		if current_leader != null:
			if hero.id == current_leader.spouse_id:
				rank = 1
			elif hero.id == current_leader.id:
				rank = 0
			elif hero.father_id == current_leader.id or hero.mother_id == current_leader.id:
				rank = 0
			elif hero.father_id == current_leader.father_id or hero.mother_id == current_leader.father_id or hero.father_id == current_leader.mother_id or hero.mother_id == current_leader.mother_id:
				rank = 2
			elif current_leader.father_id != &"" and (hero.father_id == current_leader.father_id or hero.mother_id == current_leader.father_id):
				rank = 2
			elif current_leader.mother_id != &"" and (hero.father_id == current_leader.mother_id or hero.mother_id == current_leader.mother_id):
				rank = 2
		if rank > 3:
			rank = 3
		var age := hero.age_on(campaign.clock.day_index())
		if age < 18:
			continue
		if rank < best_rank or (rank == best_rank and age > best_age):
			best_hero = hero
			best_rank = rank
			best_age = age
	if best_hero == null:
		return &""
	return best_hero.id


func determine_ruler_candidate(kingdom_id: StringName) -> StringName:
	if campaign == null:
		return &""
	var kingdom := campaign.get_kingdom(kingdom_id)
	if kingdom == null:
		return &""
	var candidates: Array = []
	for clan_id in kingdom.clan_ids:
		var clan := campaign.get_clan(StringName(String(clan_id)))
		if clan == null:
			continue
		var leader := campaign.get_hero(clan.leader_id)
		if leader == null or not leader.is_alive or leader.is_child:
			continue
		var score := float(clan.tier) * 12.0 + clan.influence + float(clan.renown) * 0.5
		if kingdom.ruler_clan_id != &"" and clan.id == kingdom.ruler_clan_id:
			score += 25.0
		candidates.append({"score": score, "clan_id": clan.id})
	if candidates.is_empty():
		return &""
	candidates.sort_custom(func(a, b):
		return float((a as Dictionary).get("score", 0.0)) > float((b as Dictionary).get("score", 0.0))
	)
	return StringName(String((candidates[0] as Dictionary).get("clan_id", "")))


func resolve_clan_leader_death(clan_id: StringName, deceased_hero_id: StringName = &"") -> StringName:
	if campaign == null:
		return &""
	var clan := campaign.get_clan(clan_id)
	if clan == null:
		return &""
	var successor_id := determine_successor(clan_id)
	if successor_id == &"":
		for member_id in clan.member_ids:
			var hero := campaign.get_hero(StringName(String(member_id)))
			if hero != null and hero.is_alive:
				successor_id = hero.id
				break
	if successor_id == &"":
		return &""
	var old_leader_id := clan.leader_id
	clan.leader_id = successor_id
	var successor := campaign.get_hero(successor_id)
	if successor != null:
		successor.is_lord = true
		successor.title = "Clan Leader"
	if old_leader_id != &"" and old_leader_id != successor_id:
		var old_leader := campaign.get_hero(old_leader_id)
		if old_leader != null:
			old_leader.is_lord = false
	var kingdom := campaign.get_kingdom(clan.kingdom_id)
	if kingdom != null and kingdom.ruler_clan_id == clan.id:
		kingdom.ruler_hero_id = successor_id
	if campaign.events != null:
		campaign.events.notification.emit("%s became leader of %s" % [String(successor_id), clan.name], "info")
	return successor_id


func resolve_kingdom_ruler_death(kingdom_id: StringName, deceased_hero_id: StringName = &"") -> StringName:
	if campaign == null:
		return &""
	var kingdom := campaign.get_kingdom(kingdom_id)
	if kingdom == null:
		return &""
	var current_ruler_clan_id := kingdom.ruler_clan_id
	var candidate_id := determine_ruler_candidate(kingdom_id)
	if candidate_id == &"":
		if check_kingdom_elimination(kingdom_id):
			return &""
		return &""
	var old_ruler_clan_id := current_ruler_clan_id
	kingdom.ruler_clan_id = candidate_id
	var candidate_clan := campaign.get_clan(candidate_id)
	if candidate_clan != null:
		candidate_clan.is_ruling_clan = true
		if candidate_clan.leader_id != &"":
			kingdom.ruler_hero_id = candidate_clan.leader_id
	if old_ruler_clan_id != &"" and old_ruler_clan_id != candidate_id:
		var previous_ruler_clan := campaign.get_clan(old_ruler_clan_id)
		if previous_ruler_clan != null:
			previous_ruler_clan.is_ruling_clan = false
	if campaign.events != null:
		campaign.events.ruler_changed.emit(kingdom.id, old_ruler_clan_id, candidate_id)
		campaign.events.notification.emit("%s became ruler of %s" % [String(candidate_id), kingdom.name], "info")
	return candidate_id


func check_kingdom_elimination(kingdom_id: StringName) -> bool:
	if campaign == null:
		return false
	var kingdom := campaign.get_kingdom(kingdom_id)
	if kingdom == null:
		return false
	if kingdom.settlement_ids.is_empty() and kingdom.clan_ids.size() <= 1:
		_redistribute_eliminated_kingdom_clans(kingdom)
		kingdom.is_eliminated = true
		if campaign.events != null:
			campaign.events.kingdom_eliminated.emit(kingdom.id, "no settlements left")
			campaign.events.notification.emit("%s has been eliminated" % kingdom.name, "warning")
		return true
	if kingdom.settlement_ids.is_empty():
		_redistribute_eliminated_kingdom_clans(kingdom)
		kingdom.is_eliminated = true
		if campaign.events != null:
			campaign.events.kingdom_eliminated.emit(kingdom.id, "settlement collapse")
			campaign.events.notification.emit("%s has been eliminated" % kingdom.name, "warning")
		return true
	return false


func _redistribute_eliminated_kingdom_clans(kingdom: CampaignKingdom) -> void:
	if campaign == null:
		return
	
	var rng := campaign.rng.stream(&"succession")
	
	# For each clan in the eliminated kingdom, find a new kingdom to join
	for clan_id in kingdom.clan_ids.duplicate():
		var clan := campaign.get_clan(StringName(String(clan_id)))
		if clan == null:
			continue
		
		# Skip rebel clans and mercenaries - they go independent
		if clan.is_rebel_clan or clan.is_mercenary:
			clan.kingdom_id = &""
			continue
		
		# Find best kingdom to join based on relations, culture, proximity
		var best_kingdom: CampaignKingdom = null
		var best_score: float = -INF
		
		for raw_target in campaign.registry.kingdoms.values():
			var target: CampaignKingdom = raw_target
			if target == null or target.is_eliminated or target == kingdom:
				continue
			
			# Score based on culture match, ruler relation, proximity
			var score: float = 0.0
			
			# Culture match bonus
			if target.culture == clan.culture:
				score += 30.0
			
			# Ruler relation
			if clan.leader_id != &"" and target.ruler_hero_id != &"":
				var rumor_behavior := campaign.get_behavior(&"rumor")
				if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
					var rt: CampaignRelationTable = rumor_behavior.get_relation_table()
					var relation := rt.get_relation(clan.leader_id, target.ruler_hero_id)
					score += relation * 0.5
			
			# Proximity - find average distance to target's settlements
			# Simplified: use clan's home settlement if available
			var proximity_score: float = 0.0
			if clan.home_settlement_id != &"":
				var clan_home := campaign.get_settlement(clan.home_settlement_id)
				if clan_home != null:
					for target_settlement_id in target.settlement_ids:
						var settlement := campaign.get_settlement(target_settlement_id)
						if settlement != null:
							var dist := clan_home.position.distance_to(settlement.position)
							proximity_score += 1000.0 / max(1.0, dist)
			score += proximity_score * 0.01
			
			# Base attraction from target strength
			score += target.get_total_strength(campaign) * 0.001
			
			# Random factor
			score += rng.randi_range(0, 20)
			
			if score > best_score:
				best_score = score
				best_kingdom = target
		
		if best_kingdom != null:
			clan.kingdom_id = best_kingdom.id
			if campaign.events != null:
				campaign.events.chronicle_entry.emit({
					"day": campaign.clock.day_index(),
					"type": "clan_joined_kingdom",
					"actors": [String(clan.id)],
					"location": String(best_kingdom.id),
					"text_key": "clan_joined_kingdom",
					"params": {"clan": clan.name, "kingdom": best_kingdom.name},
				})
		else:
			# No kingdom found, go independent
			clan.kingdom_id = &""
			if campaign.events != null:
				campaign.events.chronicle_entry.emit({
					"day": campaign.clock.day_index(),
					"type": "clan_went_independent",
					"actors": [String(clan.id)],
					"location": String(kingdom.id),
					"text_key": "clan_went_independent",
					"params": {"clan": clan.name},
				})


func _on_hero_died(hero_id: StringName, _cause: String) -> void:
	if campaign == null:
		return
	var hero := campaign.get_hero(hero_id)
	if hero == null:
		return
	if hero.clan_id != &"":
		var clan := campaign.get_clan(hero.clan_id)
		if clan != null and clan.leader_id == hero_id:
			resolve_clan_leader_death(clan.id, hero_id)
	if hero.kingdom_id != &"":
		var kingdom := campaign.get_kingdom(hero.kingdom_id)
		if kingdom != null and kingdom.ruler_hero_id == hero_id:
			resolve_kingdom_ruler_death(kingdom.id, hero_id)


func succeeded_to_notify_required(_deceased_hero_id: StringName, _successor_id: StringName) -> bool:
	return true

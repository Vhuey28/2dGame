class_name AiActionRecruitTroops
extends AiAction
## Recruit troops at a friendly settlement.

func _init() -> void:
	id = &"recruit_troops"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var result: Array = []
	var current_fill := 0.0
	var limit := _get_party_size_limit(party, ctx.campaign)
	if limit > 0:
		current_fill = float(party.troops.healthy_count()) / float(limit)

	# Only recruit if below 70% of limit
	if current_fill >= 0.7:
		return result

	# Need gold for recruitment
	if party.gold < 200:
		return result

	for data in ctx._nearby_settlements.values():
		var s: CampaignSettlement = data.settlement
		# Must be friendly and have recruits
		var rel := 0
		if ctx.party.kingdom_id != &"" and s.kingdom_id != &"":
			rel = 1 if s.kingdom_id == ctx.party.kingdom_id else -1
		elif ctx.party.owner_clan_id != &"" and s.owner_clan_id != &"":
			var rumor_behavior := ctx.campaign.get_behavior(&"rumor")
			if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
				rel = rumor_behavior.get_relation_table().get_relation(ctx.party.owner_clan_id, s.owner_clan_id)
		if rel >= 0 and not s.recruit_pool.is_empty():
			result.append(s)
	return result


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0

	var settlement: CampaignSettlement = target
	if settlement == null or settlement.recruit_pool.is_empty():
		return 0.0

	var current_fill := 0.0
	var limit := _get_party_size_limit(ctx.party, ctx.campaign)
	if limit > 0:
		current_fill = float(ctx.party.troops.healthy_count()) / float(limit)

	# More urgent when understrength
	var base := (1.0 - current_fill) * 3.0

	# Gold check
	var needed_gold := _estimate_recruit_cost(party, settlement, ctx.campaign)
	if party.gold < needed_gold:
		base *= 0.1

	# Distance
	var dist := ctx.party.position.distance_to(settlement.position)
	base *= maxf(0.3, 1.0 - dist / 500.0)

	# Recruit quality - prefer settlements with good troops
	var quality := 0
	for troop_id in settlement.recruit_pool.keys():
		var troop: CampaignTroopType = ctx.campaign.catalog.get_troop(StringName(troop_id))
		if troop != null:
			quality += troop.tier
	if quality > 0:
		base *= (1.0 + quality / 10.0)

	return base


func _get_party_size_limit(party: CampaignMobileParty, campaign: Campaign) -> int:
	var limit := 20
	if party.leader_hero_id != &"":
		var hero: CampaignHero = campaign.get_hero(party.leader_hero_id)
		if hero != null:
			limit += int(hero.skills.get("leadership", 0)) * 4
	if party.owner_clan_id != &"":
		var clan: CampaignClan = campaign.registry.get_clan(party.owner_clan_id)
		if clan != null:
			limit += clan.tier * 15
	return limit


func _estimate_recruit_cost(party: CampaignMobileParty, settlement: CampaignSettlement, campaign: Campaign) -> int:
	var cost := 0
	if campaign == null:
		return cost
	for troop_id in settlement.recruit_pool.keys():
		var troop: CampaignTroopType = campaign.catalog.get_troop(StringName(troop_id))
		if troop != null:
			cost += troop.recruit_cost * int(settlement.recruit_pool.get(String(troop_id), 0))
	return cost


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var settlement: CampaignSettlement = target
	if settlement != null:
		ctx.campaign.order_party_to_settlement(party.id, settlement.id)
		party.ai_state["recruit_target"] = String(settlement.id)


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	var target_id: String = party.ai_state.get("recruit_target", "")
	if target_id == "":
		return AiAction.TICK_SUCCESS

	var settlement: CampaignSettlement = ctx.campaign.get_settlement(StringName(target_id))
	if settlement == null or settlement.recruit_pool.is_empty():
		return AiAction.TICK_SUCCESS

	if not party.is_moving() and party.current_settlement_id == StringName(target_id):
		# At settlement - recruit
		_recruit_at_settlement(party, settlement, ctx)
		return AiAction.TICK_SUCCESS

	return AiAction.TICK_CONTINUE


func _recruit_at_settlement(party: CampaignMobileParty, settlement: CampaignSettlement, ctx: AiContext) -> void:
	var limit := _get_party_size_limit(party, ctx.campaign)
	var current := party.troops.healthy_count()
	if current >= limit:
		return

	for troop_id in settlement.recruit_pool.keys():
		if current >= limit:
			break
		var troop: CampaignTroopType = ctx.campaign.catalog.get_troop(StringName(troop_id))
		if troop == null:
			continue
		var available: int = int(settlement.recruit_pool.get(String(troop_id), 0))
		if available <= 0:
			continue
		var cost := troop.recruit_cost
		if party.gold < cost:
			continue
		var to_recruit: int = mini(available, limit - current)
		party.gold -= cost * to_recruit
		party.troops.add(StringName(troop_id), to_recruit, 0, 0, troop.power, troop.is_mounted, troop.is_ranged)
		settlement.recruit_pool[String(troop_id)] = available - to_recruit
		current += to_recruit
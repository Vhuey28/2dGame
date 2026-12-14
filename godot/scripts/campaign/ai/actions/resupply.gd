class_name AiActionResupply
extends AiAction
## Resupply food and equipment at a friendly settlement.

func _init() -> void:
	id = &"resupply"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var result: Array = []

	# Need food
	var food_need := 0.0
	if ctx.campaign != null:
		var economy_behavior = ctx.campaign.get_behavior(&"economy")
		if economy_behavior != null:
			var upkeep_model = economy_behavior._upkeep_model
			if upkeep_model != null:
				food_need = upkeep_model.food_need(party)
	if food_need <= 10.0 and ctx.party.items.total_food() > 20:
		return []

	# Friendly settlements with food
	for data in ctx._nearby_settlements.values():
		var s: CampaignSettlement = data.settlement
		if s.is_hideout:
			continue
		var rel := 0
		if ctx.party.kingdom_id != &"" and s.kingdom_id != &"":
			rel = 1 if s.kingdom_id == ctx.party.kingdom_id else -1
		elif ctx.party.owner_clan_id != &"" and s.owner_clan_id != &"":
			var rumor_behavior := ctx.campaign.get_behavior(&"rumor")
			if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
				rel = rumor_behavior.get_relation_table().get_relation(ctx.party.owner_clan_id, s.owner_clan_id)
		if rel >= 0:
			# Check if settlement has food
			var market := ctx.campaign.get_market(s.id)
			if market != null and market.stock_of(&"grain") > 10:
				result.append(s)
	return result


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0

	var settlement: CampaignSettlement = target
	if settlement == null:
		return 0.0

	# Urgency based on food shortage
	var food_ratio := 1.0
	if party.troops.total_count() > 0:
		food_ratio = party.items.total_food() / float(party.troops.total_count() * 0.5)

	var base := maxf(0.0, 1.0 - food_ratio) * 3.0

	# Distance
	var dist := ctx.party.position.distance_to(target.position)
	base *= maxf(0.2, 1.0 - dist / 400.0)

	# Friendly settlement bonus
	var rel := 0
	if ctx.party.kingdom_id != &"" and settlement.kingdom_id != &"":
		rel = 1 if settlement.kingdom_id == ctx.party.kingdom_id else -1
	if rel > 0:
		base *= 1.5

	return base


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var settlement: CampaignSettlement = target
	if settlement != null:
		ctx.campaign.order_party_to_settlement(party.id, settlement.id)
		party.ai_state["resupply_target"] = String(settlement.id)


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	var target_id: String = party.ai_state.get("resupply_target", "")
	if target_id == "":
		return AiAction.TICK_SUCCESS

	var settlement: CampaignSettlement = ctx.campaign.get_settlement(StringName(target_id))
	if settlement == null:
		return AiAction.TICK_SUCCESS

	if not party.is_moving() and party.current_settlement_id == StringName(target_id):
		# At settlement - buy food
		_buy_food(party, ctx)
		return AiAction.TICK_SUCCESS

	return AiAction.TICK_CONTINUE


func _buy_food(party: CampaignMobileParty, ctx: AiContext) -> void:
	var settlement_id: String = party.ai_state.get("resupply_target", "")
	var settlement: CampaignSettlement = ctx.campaign.get_settlement(StringName(settlement_id))
	if settlement == null:
		return

	var market := ctx.campaign.get_market(settlement.id)
	if market == null:
		return

	# Buy grain until we have enough
	var food_need := float(party.troops.total_count() * 20) - party.items.total_food()
	var max_spend := party.gold / 2
	var spent := 0

	while food_need > 0 and spent < max_spend:
		var available := market.stock_of(&"grain")
		if available <= 0:
			break
		var price := market.buy_price(ctx.campaign.catalog.get_item(&"grain"))
		var max_afford := int(max_spend - spent) / price
		if max_afford <= 0:
			break
		var buy: int = int(min(available, int(food_need), max_afford))
		if buy <= 0:
			break

		market.take_stock(&"grain", float(buy))
		party.items.add(&"grain", buy, 1.0, 10.0, 1.0)  # weight=1, value=10, food=1
		spent += buy * price
		food_need -= buy

	party.gold -= spent
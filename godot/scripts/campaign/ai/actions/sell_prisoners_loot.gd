class_name AiActionSellPrisonersLoot
extends AiAction
## Sell prisoners and loot at a town.

func _init() -> void:
	id = &"sell_prisoners_loot"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var result: Array = []

	# Only if we have prisoners or excess loot
	if party.prisoners.total_count() == 0 and party.items.total_count() < 20:
		return []

	# Towns only
	for data in ctx._nearby_settlements.values():
		var s: CampaignSettlement = data.settlement
		if s.kind != "TOWN":
			continue
		# Accessible towns
		var rel := 0
		if ctx.party.kingdom_id != &"" and s.kingdom_id != &"":
			rel = 1 if s.kingdom_id == ctx.party.kingdom_id else -1
		elif ctx.party.owner_clan_id != &"" and s.owner_clan_id != &"":
			var rumor_behavior := ctx.campaign.get_behavior(&"rumor")
			if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
				rel = rumor_behavior.get_relation_table().get_relation(ctx.party.owner_clan_id, s.owner_clan_id)
		if rel >= -10:
			result.append(s)
	return result


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0

	var settlement: CampaignSettlement = target
	if settlement == null or settlement.kind != "TOWN":
		return 0.0

	var base := 0.1

	# Prisoners to sell
	if ctx.party.prisoners.total_count() > 0:
		base += 0.8 * minf(1.0, float(ctx.party.prisoners.total_count()) / 20.0)

	# Excess loot
	if ctx.party.items.total_count() > 30:
		base += 0.5

	# Distance
	var dist := ctx.party.position.distance_to(target.position)
	base *= maxf(0.2, 1.0 - dist / 500.0)

	# Calculating+ merchants
	if ctx.leader_traits.get("calculating", 0) > 1:
		base *= 1.3

	return base


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var settlement: CampaignSettlement = target
	if settlement != null:
		ctx.campaign.order_party_to_settlement(party.id, settlement.id)
		party.ai_state["sell_target"] = String(settlement.id)


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	var target_id: String = party.ai_state.get("sell_target", "")
	if target_id == "":
		return AiAction.TICK_SUCCESS

	var settlement := ctx.campaign.get_settlement(StringName(target_id))
	if settlement == null or settlement.kind != "TOWN":
		return AiAction.TICK_SUCCESS

	if not party.is_moving() and party.current_settlement_id == StringName(target_id):
		# At town - sell
		_sell_prisoners_and_loot(party, settlement, ctx)
		return AiAction.TICK_SUCCESS

	return AiAction.TICK_CONTINUE


func _sell_prisoners_and_loot(party: CampaignMobileParty, settlement: CampaignSettlement, ctx: AiContext) -> void:
	# Sell prisoners for ransom
	if party.prisoners.total_count() > 0:
		var market := ctx.campaign.get_market(settlement.id)
		if market != null:
			# Simplified: sell all prisoners at base value
			var ransom := party.prisoners.total_count() * 50
			party.gold += ransom
			party.prisoners.clear()
			ctx.campaign.events.chronicle_entry.emit({
				"day": ctx.campaign.clock.day_index(),
				"type": "ransom",
				"actors": [String(party.id)],
				"location": String(settlement.id),
				"text_key": "prisoners_sold",
				"params": {"amount": ransom}
			})
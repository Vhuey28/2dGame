class_name AiActionVisitTown
extends AiAction
## Visit a town for trade, rest, or social.

func _init() -> void:
	id = &"visit_town"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var result: Array = []
	for data in ctx._nearby_settlements.values():
		var s: CampaignSettlement = data.settlement
		if s.kind == "TOWN":
			# Neutral or friendly towns
			var rel := 0
			if ctx.party.kingdom_id != &"" and s.kingdom_id != &"":
				rel = 1 if s.kingdom_id == ctx.party.kingdom_id else -1
			elif ctx.party.owner_clan_id != &"" and s.owner_clan_id != &"":
				var rumor_behavior := ctx.campaign.get_behavior(&"rumor")
				if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
					rel = rumor_behavior.get_relation_table().get_relation(ctx.party.owner_clan_id, s.owner_clan_id)
			if rel >= -10:  # Even slightly unfriendly towns for trade
				result.append(s)
	return result


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0

	var settlement: CampaignSettlement = target
	if settlement == null or settlement.kind != "TOWN":
		return 0.0

	var base := 0.1  # Low baseline

	# Need to sell loot/prisoners
	if party.prisoners.total_count() > 5:
		base += 0.5
	if party.items.total_count() > 20:
		base += 0.3

	# Need supplies
	if party.items.total_food() < 20:
		base += 0.4

	# Low morale - visit town for rest
	if ctx.party.morale < 40.0:
		base += 0.3

	# Feast or event happening
	# (Would need event system integration)

	# Distance
	var dist := ctx.party.position.distance_to(target.position)
	base *= maxf(0.2, 1.0 - dist / 400.0)

	# Calculating+ lords visit towns for trade
	if ctx.leader_traits.get("calculating", 0) > 1:
		base *= 1.3

	# Generosity+ lords visit for social
	if ctx.leader_traits.get("generosity", 0) > 1:
		base *= 1.2

	return base


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var settlement: CampaignSettlement = target
	if settlement != null:
		ctx.campaign.order_party_to_settlement(party.id, settlement.id)
		party.ai_state["visit_target"] = String(settlement.id)


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	var target_id: String = party.ai_state.get("visit_target", "")
	if target_id == "":
		return AiAction.TICK_SUCCESS

	var target := ctx.campaign.get_settlement(StringName(target_id))
	if target == null or target.kind != "TOWN":
		return AiAction.TICK_SUCCESS

	if not party.is_moving() and party.current_settlement_id == StringName(target_id):
		# At town - do trading, etc. (handled by other systems)
		return AiAction.TICK_SUCCESS

	return AiAction.TICK_CONTINUE


func can_interrupt() -> bool:
	return true
class_name AiActionSuppressRebellion
extends AiAction
## Respond to rebellions by sending forces to restore order.

func _init() -> void:
	id = &"suppress_rebellion"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var result: Array = []
	if ctx.campaign == null:
		return result
	
	var rebellion_behavior := ctx.campaign.get_behavior(&"rebellion")
	if rebellion_behavior == null:
		return result
	
	# Find settlements in rebellion
	for raw_settlement in ctx.campaign.settlements():
		var s: CampaignSettlement = raw_settlement
		if s != null and s.is_rebelling:
			# Only respond if it's our kingdom's settlement or allied
			var rel := 0
			if ctx.party.kingdom_id != &"" and s.kingdom_id != &"":
				rel = 1 if s.kingdom_id == ctx.party.kingdom_id else -1
			elif ctx.party.owner_clan_id != &"" and s.owner_clan_id != &"":
				var rumor_behavior := ctx.campaign.get_behavior(&"rumor")
				if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
					rel = rumor_behavior.get_relation_table().get_relation(ctx.party.owner_clan_id, s.owner_clan_id)
			
			if rel >= 0:
				result.append(s)
	
	return result


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0
	
	var settlement: CampaignSettlement = target
	if settlement == null:
		return 0.0
	
	# High base priority for rebellions
	var base := 5.0
	
	# Settlement value
	var value := settlement.prosperity / 100.0
	base *= (0.5 + value)
	
	# Own clan settlement gets massive boost
	if settlement.owner_clan_id == ctx.party.owner_clan_id:
		base *= 4.0
	
	# Loyalty level - lower loyalty = more urgent
	var loyalty_factor := 1.0 - settlement.loyalty / 100.0
	base *= (1.0 + loyalty_factor)
	
	# Strength ratio - need enough troops
	var rebel_strength := settlement.militia * 1.5  # Rebels have militia + local support
	var our_strength := ctx._party_strength
	if party.army != &"":
		var army := ctx.campaign.get_army(party.army)
		if army != null:
			for raw_member_id in army.member_parties:
				var member := ctx.campaign.get_party(StringName(String(raw_member_id)))
				if member != null:
					our_strength += member.troops.strength()
	
	if rebel_strength > 0.0:
		var ratio := our_strength / rebel_strength
		if ratio < 1.0:
			base *= 0.3  # Too weak
		elif ratio < 1.5:
			base *= 0.7
		else:
			base *= 1.3
	
	# Distance factor
	var dist := party.position.distance_to(settlement.position)
	base *= maxf(0.2, 1.0 - dist / 800.0)
	
	# Valor+ lords more likely to suppress
	if ctx.leader_traits.get("valor", 0) > 1:
		base *= 1.3
	
	# Mercy- lords more ruthless
	if ctx.leader_traits.get("mercy", 0) < -1:
		base *= 1.2
	
	return base


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var settlement: CampaignSettlement = target
	if settlement != null:
		ctx.campaign.order_party_to_settlement(party.id, settlement.id)
		party.ai_state["suppress_target"] = String(settlement.id)


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	var target_id: String = party.ai_state.get("suppress_target", "")
	if target_id == "":
		return AiAction.TICK_SUCCESS
	
	var settlement := ctx.campaign.get_settlement(StringName(target_id))
	if settlement == null or not settlement.is_rebelling:
		return AiAction.TICK_SUCCESS  # Rebellion ended
	
	if not party.is_moving() and party.current_settlement_id == StringName(target_id):
		# Arrived - will engage rebels through encounter system
		# The rebellion behavior handles the actual battle
		return AiAction.TICK_CONTINUE
	
	return AiAction.TICK_CONTINUE


func can_interrupt() -> bool:
	return false  # Suppressing rebellion is high commitment
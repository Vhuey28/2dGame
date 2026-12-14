class_name AiActionDefendSettlement
extends AiAction
## Defend a friendly settlement under siege or raid.

func _init() -> void:
	id = &"defend_settlement"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var result: Array = []
	for data in ctx._nearby_settlements.values():
		var s: CampaignSettlement = data.settlement
		if s.is_under_siege or s.is_raided:
			# Only defend own or allied settlements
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

	# High urgency if under siege
	var base := 2.0
	if settlement.is_under_siege:
		base = 5.0
	elif settlement.is_raided:
		base = 3.0

	# Settlement value
	var value := settlement.prosperity / 100.0
	base *= (0.5 + value)

	# Strength ratio - need sufficient strength
	var defender_strength := settlement.garrison + settlement.militia
	var attacker_strength := 0.0
	# Estimate attacker strength from nearby hostiles
	for data in ctx._nearby_parties.values():
		if data.is_hostile and data.party.position.distance_to(settlement.position) < 150.0:
			attacker_strength += data.strength

	if attacker_strength > 0.0:
		var ratio := ctx._party_strength / attacker_strength
		if ratio < 0.8:
			base *= 0.3  # Too weak to defend
		elif ratio < 1.2:
			base *= 0.7
		else:
			base *= 1.2

	# Distance factor
	var dist := ctx.party.position.distance_to(settlement.position)
	base *= maxf(0.2, 1.0 - dist / 600.0)

	# Own clan settlement gets massive boost
	if settlement.owner_clan_id == ctx.party.owner_clan_id:
		base *= 3.0

	# Valor+ boosts defense
	if ctx.leader_traits.get("valor", 0) > 1:
		base *= 1.4

	# Mercy+ lords defend more readily
	if ctx.leader_traits.get("mercy", 0) > 1:
		base *= 1.2

	return base


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var settlement: CampaignSettlement = target
	if settlement != null:
		ctx.campaign.order_party_to_settlement(party.id, settlement.id)
		party.ai_state["defend_target"] = String(settlement.id)


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	var target_id: String = party.ai_state.get("defend_target", "")
	if target_id == "":
		return AiAction.TICK_SUCCESS

	var settlement := ctx.campaign.get_settlement(StringName(target_id))
	if settlement == null or (not settlement.is_under_siege and not settlement.is_raided):
		return AiAction.TICK_SUCCESS  # Threat passed

	if not party.is_moving() and party.current_settlement_id == StringName(target_id):
		# Arrived and defending
		return AiAction.TICK_CONTINUE

	return AiAction.TICK_CONTINUE


func can_interrupt() -> bool:
	return true
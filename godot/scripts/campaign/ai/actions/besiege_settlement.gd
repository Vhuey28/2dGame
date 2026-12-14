class_name AiActionBesiegeSettlement
extends AiAction
## Besiege an enemy town or castle.

func _init() -> void:
	id = &"besiege_settlement"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var result: Array = []
	for data in ctx._nearby_settlements.values():
		var s: CampaignSettlement = data.settlement
		if s.kind != "TOWN" and s.kind != "CASTLE":
			continue
		# Only besiege enemy settlements
		var rel := 0
		if ctx.party.kingdom_id != &"" and s.kingdom_id != &"":
			rel = 1 if s.kingdom_id == ctx.party.kingdom_id else -1
		elif ctx.party.owner_clan_id != &"" and s.owner_clan_id != &"":
			var rumor_behavior := ctx.campaign.get_behavior(&"rumor")
			if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
				rel = rumor_behavior.get_relation_table().get_relation(ctx.party.owner_clan_id, s.owner_clan_id)
		if rel < 0:
			result.append(s)
	return result


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0

	var settlement: CampaignSettlement = target
	if settlement == null:
		return 0.0

	# Only for army leaders with sufficient strength
	if not party.is_army_leader:
		return 0.0

	# Only during war
	if not ctx.is_at_war_with(settlement.kingdom_id):
		return 0.0

	# Settlement value
	var base := settlement.prosperity / 50.0

	# Feasibility - need strength advantage
	var defender_strength := settlement.garrison + settlement.militia
	var attacker_strength := ctx._party_strength
	# Add army members
	if party.army != &"":
		var army: CampaignArmy = ctx.campaign.get_army(party.army)
		if army != null:
			for raw_member_id in army.member_parties:
				var member := ctx.campaign.get_party(StringName(String(raw_member_id)))
				if member != null:
					attacker_strength += member.troops.strength()

	if defender_strength > 0.0:
		var ratio := attacker_strength / defender_strength
		if ratio < 1.5:
			return 0.0  # Not strong enough
		base *= minf(2.0, ratio / 2.0)

	# Wall level penalty
	# (Would need wall_level from settlement data)

	# Distance factor
	var dist := ctx.party.position.distance_to(settlement.position)
	base *= maxf(0.1, 1.0 - dist / 1000.0)

	# War aggression
	base *= 1.2

	return base


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var settlement: CampaignSettlement = target
	if settlement != null:
		# A lone lord can begin a siege, but an army is what makes it viable.
		if party.army == &"":
			ctx.campaign.create_army(party.id, [])
		ctx.campaign.order_party_to_settlement(party.id, settlement.id)
		party.ai_state["besiege_target"] = String(settlement.id)


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	var target_id: String = party.ai_state.get("besiege_target", "")
	if target_id == "":
		return AiAction.TICK_SUCCESS

	var settlement: CampaignSettlement = ctx.campaign.get_settlement(StringName(target_id))
	if settlement == null or settlement.owner_clan_id == ctx.party.owner_clan_id:
		return AiAction.TICK_SUCCESS  # Captured or no longer enemy

	if not party.is_moving() and party.current_settlement_id == StringName(target_id):
		return AiAction.TICK_CONTINUE  # Besieging

	return AiAction.TICK_CONTINUE


func can_interrupt() -> bool:
	return false  # Sieges are committed
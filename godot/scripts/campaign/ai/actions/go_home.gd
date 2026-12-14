class_name AiActionGoHome
extends AiAction
## Return to home settlement or idle there.
## Baseline action for peacetime.

func _init() -> void:
	id = &"go_home"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var result: Array = []

	# Home settlement
	if party.home_settlement_id != &"":
		var home := ctx.campaign.get_settlement(party.home_settlement_id)
		if home != null:
			result.append(home)

	# Any friendly settlement
	for data in ctx._nearby_settlements.values():
		var s: CampaignSettlement = data.settlement
		var rel := 0
		if ctx.party.kingdom_id != &"" and s.kingdom_id != &"":
			rel = 1 if s.kingdom_id == ctx.party.kingdom_id else -1
		elif ctx.party.owner_clan_id != &"" and s.owner_clan_id != &"":
			var rumor_behavior := ctx.campaign.get_behavior(&"rumor")
			if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
				rel = rumor_behavior.get_relation_table().get_relation(ctx.party.owner_clan_id, s.owner_clan_id)
		if rel >= 0 and s not in result:
			result.append(s)

	return result


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0

	var settlement: CampaignSettlement = target
	if settlement == null:
		return 0.0

	# Base score - always available as fallback
	var base := 0.1

	# Stronger if at home
	if settlement.id == party.home_settlement_id:
		base = 0.5

	# Need food/wounded -> go home
	if ctx.party.ai_state.get("starving", false):
		base = 2.0
	if ctx.party.troops.wounded_count() > 10:
		base = 1.5

	# Low morale
	if ctx.party.morale < 30.0:
		base = 1.0

	# Distance
	var dist := ctx.party.position.distance_to(target.position)
	base *= maxf(0.1, 1.0 - dist / 600.0)

	return base


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var settlement: CampaignSettlement = target
	if settlement != null:
		ctx.campaign.order_party_to_settlement(party.id, settlement.id)
		party.ai_state["home_target"] = String(settlement.id)


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	var target_id: String = party.ai_state.get("home_target", "")
	if target_id == "":
		return AiAction.TICK_SUCCESS

	var target := ctx.campaign.get_settlement(StringName(target_id))
	if target == null:
		return AiAction.TICK_SUCCESS

	if not party.is_moving() and party.current_settlement_id == StringName(target_id):
		return AiAction.TICK_SUCCESS  # At home

	return AiAction.TICK_CONTINUE


func can_interrupt() -> bool:
	return true
class_name AiActionPatrolAround
extends AiAction
## Patrol around friendly settlements.
##
## Used by lords in peacetime to maintain presence and deter bandits.

func _init() -> void:
	id = &"patrol_around"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var result: Array = []
	var friendly_settlements := ctx.get_nearby_settlements_by_type("TOWN")
	result.append_array(ctx.get_nearby_settlements_by_type("CASTLE"))

	# Add home settlement if not already included
	if party.home_settlement_id != &"":
		var home := ctx.campaign.get_settlement(party.home_settlement_id)
		if home != null and home not in result:
			result.append(home)

	return result


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0

	var settlement: CampaignSettlement = target
	if settlement == null:
		return 0.0

	# Base score for patrolling
	var score := 0.1

	# Distance factor - prefer closer settlements
	var dist := ctx.party.position.distance_to(settlement.position)
	score *= maxf(0.1, 1.0 - dist / 800.0)

	# Boost if settlement is threatened
	var nearby_hostiles := ctx.get_nearby_hostile_parties()
	for data in ctx._nearby_parties.values():
		if data.is_hostile and data.party.position.distance_to(settlement.position) < 200.0:
			score *= 2.0
			break

	# Boost for own clan settlements
	if settlement.owner_clan_id == ctx.party.owner_clan_id:
		score *= 1.5

	# Valor+ lords patrol more
	if ctx.leader_traits.get("valor", 0) > 1:
		score *= 1.2

	return score


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var settlement: CampaignSettlement = target
	if settlement != null:
		ctx.campaign.order_party_to_settlement(party.id, settlement.id)
		party.ai_state["patrol_target"] = String(target.id)


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	var target_id: String = party.ai_state.get("patrol_target", "")
	if target_id == "":
		return AiAction.TICK_SUCCESS

	var target := ctx.campaign.get_settlement(StringName(target_id))
	if target == null:
		return AiAction.TICK_FAILURE

	if not party.is_moving() and party.current_settlement_id == StringName(target_id):
		# Arrived at patrol target - pick a new one next think
		return AiAction.TICK_SUCCESS

	if party.ai_state.get("starving", false):
		return AiAction.TICK_FAILURE

	return AiAction.TICK_CONTINUE


func can_interrupt() -> bool:
	return true
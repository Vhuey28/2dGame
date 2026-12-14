class_name AiActionEngageParty
extends AiAction
## Engage a hostile party in combat.

func _init() -> void:
	id = &"engage_party"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var result: Array = []
	for data in ctx._nearby_parties.values():
		if data.is_hostile:
			result.append(data.party)
	return result


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0

	var enemy: CampaignMobileParty = target
	if enemy == null:
		return 0.0

	# Strength ratio
	var ratio := ctx.get_party_strength_ratio(enemy)
	if ratio < 1.2:
		return 0.0  # Not strong enough to engage confidently

	var base := ratio * 2.0  # Base score from strength advantage

	# Target value - stronger enemies worth more
	var target_value := enemy.troops.strength() / 100.0
	base *= (0.5 + minf(1.0, target_value))

	# Distance factor
	var dist := ctx.party.position.distance_to(enemy.position)
	base *= maxf(0.3, 1.0 - dist / 500.0)

	# War context
	if ctx.is_at_war_with(enemy.kingdom_id):
		base *= 1.5

	# Valor+ engages more readily
	if ctx.leader_traits.get("valor", 0) > 1:
		base *= 1.3
	# Calculating+ requires better odds
	if ctx.leader_traits.get("calculating", 0) > 1:
		base *= 0.8

	return base


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var enemy: CampaignMobileParty = target
	if enemy != null:
		ctx.campaign.order_party(party.id, enemy.position, &"")
		party.ai_state["engage_target"] = String(enemy.id)


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	var target_id: String = party.ai_state.get("engage_target", "")
	if target_id == "":
		return AiAction.TICK_SUCCESS

	var enemy := ctx.campaign.get_party(StringName(target_id))
	if enemy == null or not enemy.is_active:
		return AiAction.TICK_SUCCESS  # Target gone

	var dist := ctx.party.position.distance_to(enemy.position)
	if dist <= 10.0:
		# In combat range - combat will be triggered by encounter system
		return AiAction.TICK_SUCCESS

	if ctx.party.ai_state.get("starving", false):
		return AiAction.TICK_FAILURE

	# If enemy flees and we're faster, pursue
	if enemy.is_moving() and ctx.party.speed > enemy.speed:
		ctx.campaign.order_party(party.id, enemy.position, &"")

	return AiAction.TICK_CONTINUE


func can_interrupt() -> bool:
	return true
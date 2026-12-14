class_name AiActionFlee
extends AiAction
## Flee from a threatening party.

func _init() -> void:
	id = &"flee"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var result: Array = []
	for data in ctx._nearby_parties.values():
		if data.is_hostile:
			var ratio := ctx.get_party_strength_ratio(data.party)
			if ratio > 1.5:  # Significantly stronger
				result.append(data.party)
	return result


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0

	var threat: CampaignMobileParty = target
	if threat == null:
		return 0.0

	var ratio := ctx.get_party_strength_ratio(threat)
	if ratio < 1.5:
		return 0.0  # Not threatening enough to flee

	# Flee score based on threat level
	var base := 2.0 * (ratio - 1.0)

	# Distance - closer threats are more urgent
	var dist := ctx.party.position.distance_to(threat.position)
	base *= maxf(0.5, 1.0 - dist / 300.0)

	# Low morale increases flee urgency
	if ctx.party.morale < 30.0:
		base *= 2.0

	# Mercy- lords less likely to flee
	if ctx.leader_traits.get("mercy", 0) < -1:
		base *= 0.5

	# Valor- lords more likely to flee
	if ctx.leader_traits.get("valor", 0) < -1:
		base *= 1.5

	return base


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var threat: CampaignMobileParty = target
	if threat != null:
		# Flee directly away from threat
		var flee_dir: Vector2 = (ctx.party.position - threat.position).normalized()
		if flee_dir.length() < 0.001:
			flee_dir = Vector2(ctx.rng.randf_range(-1, 1), ctx.rng.randf_range(-1, 1)).normalized()

		var flee_dist := 800.0
		var target_pos: Vector2 = ctx.party.position + flee_dir * flee_dist

		# Find nearest passable cell
		if ctx.campaign.terrain != null:
			var cell := ctx.campaign.terrain.nearest_passable_cell(target_pos)
			if cell.x >= 0:
				target_pos = ctx.campaign.terrain.cell_to_world(cell)

		ctx.campaign.order_party(party.id, target_pos, &"")
		party.ai_state["fleeing_from"] = String(target.id)
		party.ai_state["flee_start_pos"] = {"x": party.position.x, "y": party.position.y}
		party.ai_state["flee_speed_boost"] = true
		party.speed *= 1.5  # Emergency speed boost


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	var threat_id: String = party.ai_state.get("fleeing_from", "")
	if threat_id == "":
		party.ai_state["flee_speed_boost"] = false
		return AiAction.TICK_SUCCESS

	var threat := ctx.campaign.get_party(StringName(threat_id))
	if threat == null or not threat.is_active:
		party.ai_state["flee_speed_boost"] = false
		return AiAction.TICK_SUCCESS

	var dist := party.position.distance_to(threat.position)
	if dist > 800.0:
		# Far enough away
		party.ai_state["flee_speed_boost"] = false
		return AiAction.TICK_SUCCESS

	if party.ai_state.get("starving", false):
		return AiAction.TICK_FAILURE

	return AiAction.TICK_CONTINUE


func can_interrupt() -> bool:
	return false  # Fleeing cannot be interrupted
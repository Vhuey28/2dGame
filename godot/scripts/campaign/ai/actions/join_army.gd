class_name AiActionJoinArmy
extends AiAction
## Join an existing army.

func _init() -> void:
	id = &"join_army"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	# Only non-army-leader lords can join
	if party.army != &"" or party.is_army_leader:
		return []

	# Must be a lord
	if not ctx.is_lord:
		return []

	# Find armies of same kingdom that are gathering
	var result: Array = []
	for raw_army in ctx.campaign.registry.armies.values():
		var army: CampaignArmy = raw_army
		if army.kingdom == ctx.party.kingdom_id and army.state == CampaignArmy.STATE_GATHERING:
			result.append(army)
	return result


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0

	# Base willingness
	var base := 0.3

	# Relation with army leader
	var army: CampaignArmy = target
	var leader := ctx.campaign.get_party(army.leader_party)
	if leader != null:
		var rumor_behavior: Variant = ctx.campaign.get_behavior(&"rumor")
		if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
			var rel: int = rumor_behavior.get_relation_table().get_relation(ctx.party.leader_hero_id, leader.leader_hero_id)
			base += rel / 100.0  # -1 to +1

	# Distance to gathering point
	var dist := ctx.party.position.distance_to(army.gathering_point)
	base *= maxf(0.2, 1.0 - dist / 500.0)

	# Current strength vs need
	if army.member_parties.size() >= 6:
		base *= 0.5

	# Home threatened
	if party.home_settlement_id != &"":
		var home := ctx.campaign.get_settlement(party.home_settlement_id)
		if home != null and (home.is_under_siege or home.is_raided):
			base *= 0.3  # Stay to defend

	# Personality
	if ctx.leader_traits.get("honor", 0) > 1:
		base *= 1.2  # Honorable lords answer the call

	return base


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var army: CampaignArmy = target
	if army != null:
		if not army.member_parties.has(party.id):
			army.member_parties.append(party.id)
		party.army = army.id
		party.is_army_leader = false
		party.ai_state["joining_army"] = String(army.id)
		ctx.campaign.order_party(party.id, army.gathering_point, &"")


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	var army_id: String = party.ai_state.get("joining_army", "")
	if army_id == "":
		return AiAction.TICK_SUCCESS

	var army: CampaignArmy = ctx.campaign.get_army(StringName(army_id))
	if army == null or army.state == CampaignArmy.STATE_DISPERSING:
		party.ai_state.erase("joining_army")
		party.army = &""
		return AiAction.TICK_SUCCESS

	if party.position.distance_to(army.gathering_point) <= 20.0:
		return AiAction.TICK_SUCCESS

	return AiAction.TICK_CONTINUE


func can_interrupt() -> bool:
	return false
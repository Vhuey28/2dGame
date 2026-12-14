class_name AiActionCreateArmy
extends AiAction
## Create an army and summon lords to join.

func _init() -> void:
	id = &"create_army"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	# Only independent lords already in a kingdom can create an army.
	if party.army != &"" or party.kingdom_id == &"":
		return []
	if not ctx.is_at_war_with(party.kingdom_id):
		return []
	# Self is the only candidate; member parties are recruited on start.
	return [party]


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0

	# Only independent lords can start an army.
	if party.army != &"":
		return 0.0

	var at_war := false
	var war_aggression := 1.0
	for war_key in ctx.campaign.registry.wars:
		var war: CampaignWarState = ctx.campaign.registry.wars[war_key]
		if war.state == CampaignWarState.STATE_WAR and (war.faction_a == party.kingdom_id or war.faction_b == party.kingdom_id):
			at_war = true
			war_aggression = 2.0
			break

	if not at_war:
		return 0.0

	# Need influence
	var clan: CampaignClan = null
	if party.owner_clan_id != &"":
		clan = ctx.campaign.get_clan(party.owner_clan_id)
		if clan != null and clan.influence < 100:
			return 0.0

	# Need sufficient personal strength
	if ctx._party_strength < 100.0:
		return 0.0

	var base := 0.5 * war_aggression

	# Influence surplus
	if clan != null:
		base *= minf(2.0, float(clan.influence) / 200.0)

	# Kingdom need - fewer existing armies means more valuable
	var army_count := ctx.campaign.registry.armies_for_kingdom(party.kingdom_id).size()
	if army_count >= 3:
		base *= 0.3
	elif army_count == 0:
		base *= 1.5

	return base


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var campaign := ctx.campaign
	var members: Array = []
	for data in ctx._nearby_parties.values():
		var other: CampaignMobileParty = data.party
		if other == null or other.id == party.id:
			continue
		if other.party_kind != CampaignMobileParty.KIND_LORD:
			continue
		if other.kingdom_id != party.kingdom_id or other.army != &"":
			continue
		if other.position.distance_to(party.position) > 300.0:
			continue
		members.append(other.id)
		if members.size() >= 5:
			break
	if campaign.create_army(party.id, members) != null:
		party.ai_state["creating_army"] = false


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	if party.army != &"" and party.is_army_leader:
		return AiAction.TICK_SUCCESS
	return AiAction.TICK_CONTINUE


func can_interrupt() -> bool:
	return false
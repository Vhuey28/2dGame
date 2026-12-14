class_name AiActionRaidVillage
extends AiAction
## Raid an enemy village for loot.

func _init() -> void:
	id = &"raid_village"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var result: Array = []
	for data in ctx._nearby_settlements.values():
		var s: CampaignSettlement = data.settlement
		if s.kind != "VILLAGE":
			continue
		# Only raid enemy villages
		var rel := 0
		if ctx.party.kingdom_id != &"" and s.kingdom_id != &"":
			rel = 1 if s.kingdom_id == ctx.party.kingdom_id else -1
		elif ctx.party.owner_clan_id != &"" and s.owner_clan_id != &"":
			var rumor_behavior := ctx.campaign.get_behavior(&"rumor")
			if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
				rel = rumor_behavior.get_relation_table().get_relation(ctx.party.owner_clan_id, s.owner_clan_id)
		if rel < 0 and not s.is_raided:
			result.append(s)
	return result


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0

	var village: CampaignSettlement = target
	if village == null:
		return 0.0

	# Only during war or for aggressive lords
	var base := 0.0
	if not ctx.is_at_war_with(village.kingdom_id):
		if ctx.leader_traits.get("valor", 0) < 1 and ctx.leader_traits.get("mercy", 0) > 0:
			return 0.0
		# Even aggressive lords need some justification
		base = 0.3
	else:
		base = 1.0

	# Loot value based on prosperity and hearth
	var loot_value := village.prosperity / 100.0
	base *= (0.5 + loot_value)

	# Danger factor - nearby garrisons/patrols
	var danger := 0.0
	for data in ctx._nearby_parties.values():
		if not data.is_hostile:
			var dist: float = data.party.position.distance_to(village.position)
			if dist < 200.0:
				danger += data.strength
	var danger_factor := 1.0 - minf(0.8, danger / maxf(1.0, ctx._party_strength))
	base *= danger_factor

	# Distance factor
	var dist := ctx.party.position.distance_to(village.position)
	base *= maxf(0.2, 1.0 - dist / 800.0)

	# War aggression
	if ctx.campaign != null:
		var war_aggression := 1.0
		if ctx.party.kingdom_id != &"":
			var wars: Dictionary = ctx.campaign.registry.wars
			for war_key in wars:
				var war: CampaignWarState = wars[war_key]
				if war.state == "WAR" and (war.faction_a == ctx.party.kingdom_id or war.faction_b == ctx.party.kingdom_id):
					war_aggression = 1.5
					break
		base *= war_aggression

	# Valor+ raids more
	if ctx.leader_traits.get("valor", 0) > 1:
		base *= 1.4
	# Mercy- raids more
	if ctx.leader_traits.get("mercy", 0) < -1:
		base *= 1.3
	# Mercy+ raids less
	if ctx.leader_traits.get("mercy", 0) > 1:
		base *= 0.5

	return base


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var village: CampaignSettlement = target
	if village != null:
		ctx.campaign.order_party_to_settlement(party.id, village.id)
		party.ai_state["raid_target"] = String(village.id)


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	var target_id: String = party.ai_state.get("raid_target", "")
	if target_id == "":
		return AiAction.TICK_SUCCESS

	var village: CampaignSettlement = ctx.campaign.get_settlement(StringName(target_id))
	if village == null or village.is_raided:
		return AiAction.TICK_SUCCESS  # Already raided or gone

	if not party.is_moving() and party.current_settlement_id == StringName(target_id):
		# Arrived - raid in progress (handled by encounter/raid behavior)
		return AiAction.TICK_CONTINUE

	if party.ai_state.get("starving", false):
		return AiAction.TICK_FAILURE

	return AiAction.TICK_CONTINUE


func can_interrupt() -> bool:
	return true
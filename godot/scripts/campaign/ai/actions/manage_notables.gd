class_name AiActionManageNotables
extends AiAction
## Manage relations with notables for recruitment access and workshop benefits.

func _init() -> void:
	id = &"manage_notables"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var result: Array = []
	if ctx.campaign == null:
		return result
	var notable_behavior := ctx.campaign.get_behavior(&"notable")
	if notable_behavior == null:
		return result
	
	for data in ctx._nearby_settlements.values():
		var s: CampaignSettlement = data.settlement
		if s.kind == "VILLAGE" or s.kind == "TOWN" or s.kind == "CASTLE":
			# Check if we have notables with negative relations
			var notables: Array = notable_behavior.get_notables_in_settlement(s.id)
			for notable in notables:
				var rel := 0
				if notable.hero_id != &"":
					var rumor_behavior := ctx.campaign.get_behavior(&"rumor")
					if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
						rel = rumor_behavior.get_relation_table().get_relation(ctx.party.owner_clan_id, notable.hero_id)
				if rel < 20:  # Room for improvement
					result.append({"settlement": s, "notable": notable, "relation": rel})
	return result


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0
	
	var data: Dictionary = target
	var settlement: CampaignSettlement = data.settlement
	var notable: CampaignHero = data.notable
	var current_rel: int = data.relation
	
	if settlement == null or notable == null:
		return 0.0
	
	# Only for lords of same kingdom or independent
	if party.kingdom_id != &"" and settlement.kingdom_id != &"" and party.kingdom_id != settlement.kingdom_id:
		return 0.0
	
	var base := 1.0
	
	# Higher score for lower relations (more room to improve)
	base *= (1.0 - current_rel / 100.0)
	
	# Settlement value factor
	var value := settlement.prosperity / 100.0
	base *= (0.5 + value)
	
	# Notable type modifiers
	match notable.occupation:
		"NOTABLE_MERCHANT":
			base *= 1.3  # Merchants give crossbow/cavalry recruits and workshops
		"NOTABLE_ARTISAN":
			base *= 1.2  # Artisans give infantry recruits and workshop output
		"NOTABLE_HEADMAN":
			base *= 1.1  # Headmen give peasant recruits and hearth boost
		"NOTABLE_GANG":
			base *= 0.8  # Gangs give thugs but reduce security
	
	# Distance factor
	var dist := party.position.distance_to(settlement.position)
	base *= maxf(0.2, 1.0 - dist / 500.0)
	
	# Generosity+ lords invest in notable relations
	if ctx.leader_traits.get("generosity", 0) > 1:
		base *= 1.3
	
	# Calculating+ lords see the strategic value
	if ctx.leader_traits.get("calculating", 0) > 1:
		base *= 1.2
	
	return base


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var data: Dictionary = target
	var settlement: CampaignSettlement = data.settlement
	var notable: CampaignHero = data.notable
	if settlement != null and notable != null:
		ctx.campaign.order_party_to_settlement(party.id, settlement.id)
		party.ai_state["notable_target"] = String(notable.id)
		party.ai_state["notable_settlement"] = String(settlement.id)


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	var notable_id: String = party.ai_state.get("notable_target", "")
	var settlement_id: String = party.ai_state.get("notable_settlement", "")
	
	if notable_id == "" or settlement_id == "":
		return AiAction.TICK_SUCCESS
	
	var settlement := ctx.campaign.get_settlement(StringName(settlement_id))
	var notable := ctx.campaign.get_hero(StringName(notable_id))
	
	if settlement == null or notable == null:
		return AiAction.TICK_SUCCESS
	
	# Check if we're at the settlement
	if not party.is_moving() and party.current_settlement_id == StringName(settlement_id):
		# Improve relation through visit
		var rumor_behavior := ctx.campaign.get_behavior(&"rumor")
		if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
			var rt: CampaignRelationTable = rumor_behavior.get_relation_table()
			var current_rel: int = rt.get_relation(party.owner_clan_id, notable.id)
			if current_rel < 50:
				# Small relation boost from visiting
				rt.change(party.owner_clan_id, notable.id, 2, "lord_visit")
		
		# Check if relation is good enough
		var new_rel := 0
		if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
			new_rel = rumor_behavior.get_relation_table().get_relation(party.owner_clan_id, notable.id)
		
		if new_rel >= 30:
			return AiAction.TICK_SUCCESS
		
		# Continue maintaining relation
		return AiAction.TICK_CONTINUE
	
	return AiAction.TICK_CONTINUE


func can_interrupt() -> bool:
	return true
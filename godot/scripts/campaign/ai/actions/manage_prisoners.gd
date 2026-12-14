class_name AiActionManagePrisoners
extends AiAction
## Manage prisoners: ransom offers, execution decisions, release at peace.

func _init() -> void:
	id = &"manage_prisoners"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var result: Array = []
	if ctx.campaign == null:
		return result
	
	var prisoner_behavior := ctx.campaign.get_behavior(&"prisoner")
	if prisoner_behavior == null:
		return result
	
	# Check for prisoners in party
	var prisoners := party.prisoners
	if prisoners.total_count() > 0:
		result.append({"type": "party_prisoners", "party": party})
	
	# Check for prisoners in owned settlements (if clan leader)
	if party.leader_hero_id != &"":
		var leader := ctx.campaign.get_hero(party.leader_hero_id)
		if leader != null and leader.is_lord:
			var clan := ctx.campaign.get_clan(party.owner_clan_id)
			if clan != null and clan.leader_id == leader.id:
				# Check settlements owned by clan
				for raw_settlement in ctx.campaign.settlements():
					var s: CampaignSettlement = raw_settlement
					if s.owner_clan_id == clan.id and s.prisoners.total_count() > 0:
						result.append({"type": "settlement_prisoners", "settlement": s})
	
	return result


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0
	
	var data: Dictionary = target
	var base := 1.0
	
	if data.type == "party_prisoners":
		var p: CampaignMobileParty = data.party
		if p == null:
			return 0.0
		
		# High score if many prisoners and low gold
		var prisoner_count := p.prisoners.total_count()
		if prisoner_count > 20 and p.gold < 1000:
			base *= 3.0
		elif prisoner_count > 10:
			base *= 2.0
		
		# Mercy- lords more likely to execute
		if ctx.leader_traits.get("mercy", 0) < -1:
			base *= 1.5
		
		# Calculating+ lords more likely to ransom
		if ctx.leader_traits.get("calculating", 0) > 1:
			base *= 1.3
	
	elif data.type == "settlement_prisoners":
		var s: CampaignSettlement = data.settlement
		if s == null:
			return 0.0
		
		var prisoner_count: int = s.prisoners.total_count()
		if prisoner_count > 10:
			base *= 2.0
		
		# High security settlements better for holding prisoners
		if s.security > 50:
			base *= 1.2
	
	return base


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var data: Dictionary = target
	if data.type == "party_prisoners":
		party.ai_state["managing_prisoners"] = true
		party.ai_state["prisoner_management_day"] = ctx.campaign.clock.day_index()
	elif data.type == "settlement_prisoners":
		var s: CampaignSettlement = data.settlement
		if s != null:
			ctx.campaign.order_party_to_settlement(party.id, s.id)
			party.ai_state["managing_prisoners"] = true
			party.ai_state["prisoner_settlement"] = String(s.id)


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	if party.ai_state.get("managing_prisoners", false):
		var mgmt_day: int = party.ai_state.get("prisoner_management_day", 0)
		if ctx.campaign.clock.day_index() - mgmt_day > 3:
			party.ai_state.erase("managing_prisoners")
			party.ai_state.erase("prisoner_management_day")
			party.ai_state.erase("prisoner_settlement")
			return AiAction.TICK_SUCCESS
		
		var prisoner_behavior := ctx.campaign.get_behavior(&"prisoner")
		if prisoner_behavior == null:
			return AiAction.TICK_CONTINUE
		
		# Process party prisoners
		if party.prisoners.total_count() > 0:
			_process_party_prisoners(party, prisoner_behavior, ctx)
		
		# Process settlement prisoners if at settlement
		var settlement_id := StringName(party.ai_state.get("prisoner_settlement", ""))
		if settlement_id != &"" and party.current_settlement_id == settlement_id:
			var settlement := ctx.campaign.get_settlement(settlement_id)
			if settlement != null:
				_process_settlement_prisoners(settlement, prisoner_behavior, ctx)
		
		return AiAction.TICK_CONTINUE
	
	return AiAction.TICK_SUCCESS


func _process_party_prisoners(party: CampaignMobileParty, prisoner_behavior, ctx: AiContext) -> void:
	var leader_traits := {}
	if party.leader_hero_id != &"":
		var leader := ctx.campaign.get_hero(party.leader_hero_id)
		if leader != null:
			leader_traits = leader.traits
	
	var mercy: int = leader_traits.get("mercy", 0)
	var calculating: int = leader_traits.get("calculating", 0)
	
	# For each prisoner type, decide: ransom, execute, or release
	for raw_entry in party.prisoners.entries:
		var entry: Dictionary = raw_entry
		var troop_id := StringName(String(entry.get("troop_type", "")))
		var count := int(entry.get("count", 0))
		
		if count <= 0:
			continue
		
		# Regular troops: try to ransom at towns
		var troop := ctx.campaign.catalog.get_troop(troop_id)
		if troop != null and troop.tier <= 3:
			# Low tier troops - sell at nearest town
			var nearest_town := _find_nearest_town(party, ctx.campaign)
			if nearest_town != null:
				ctx.campaign.order_party_to_settlement(party.id, nearest_town.id)
				party.ai_state["selling_prisoners_at"] = String(nearest_town.id)
		
		# Hero prisoners handled by prisoner behavior
	
	# Check for hero prisoners in party (would be in party's hero roster, not troop roster)
	# This is handled by the prisoner behavior's daily tick


func _process_settlement_prisoners(settlement: CampaignSettlement, prisoner_behavior, ctx: AiContext) -> void:
	# Settlement prisoners are managed by prisoner behavior
	# This action just ensures the lord visits to make decisions
	pass


func _find_nearest_town(party: CampaignMobileParty, campaign) -> CampaignSettlement:
	var best: CampaignSettlement = null
	var best_dist := 999999.0
	for raw_settlement in campaign.settlements():
		var s: CampaignSettlement = raw_settlement
		if s.kind == "TOWN" and s.kingdom_id == party.kingdom_id:
			var d := party.position.distance_to(s.position)
			if d < best_dist:
				best_dist = d
				best = s
	return best


func can_interrupt() -> bool:
	return true
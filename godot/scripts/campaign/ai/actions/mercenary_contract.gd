class_name AiActionMercenaryContract
extends AiAction
## Evaluate and manage mercenary contracts for the clan.

func _init() -> void:
	id = &"mercenary_contract"


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var result: Array = []
	if ctx.campaign == null:
		return result
	
	# Only for clan leaders or designated parties
	if party.leader_hero_id == &"":
		return result
	
	var leader := ctx.campaign.get_hero(party.leader_hero_id)
	if leader == null:
		return result
	
	# Check if clan is a mercenary clan looking for employer
	var clan := ctx.campaign.get_clan(party.owner_clan_id)
	if clan == null or not clan.is_mercenary:
		return result
	
	# If already contracted, evaluate renewal/termination
	if clan.mercenary_contract != null and clan.mercenary_contract.employer_kingdom_id != &"":
		result.append({"type": "evaluate_contract", "clan": clan})
	else:
		# Look for kingdoms hiring mercenaries
		for raw_kingdom in ctx.campaign.kingdoms():
			var kingdom: CampaignKingdom = raw_kingdom
			if kingdom != null and not kingdom.is_eliminated:
				result.append({"type": "seek_contract", "kingdom": kingdom, "clan": clan})
	
	return result


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	if target == null:
		return 0.0
	
	var data: Dictionary = target
	var clan: CampaignClan = data.clan
	if clan == null:
		return 0.0
	
	if data.type == "evaluate_contract":
		var contract := clan.mercenary_contract
		if contract == null:
			return 0.0
		
		var employer := ctx.campaign.get_kingdom(contract.employer_kingdom_id)
		if employer == null or employer.is_eliminated:
			return 5.0  # Leave immediately
		
		var base := 1.0
		
		# Check payment
		if clan.gold < clan.tier * 1000:
			base *= 2.0  # Need money
		
		# Check war status - if employer at peace, contract ends
		var wars := ctx.campaign.registry.wars
		var at_war := false
		for war_key in wars:
			var war: CampaignWarState = wars[war_key]
			if war.state == "WAR" and (war.faction_a == employer.id or war.faction_b == employer.id):
				at_war = true
				break
		
		if not at_war:
			base *= 0.1  # No war = contract ending
		
		# Relation with employer ruler
		var rumor_behavior := ctx.campaign.get_behavior(&"rumor")
		if rumor_behavior != null and rumor_behavior.get_relation_table() != null and employer.ruler_clan_id != &"":
			var rel: int = rumor_behavior.get_relation_table().get_relation(clan.id, employer.ruler_clan_id)
			if rel < -20:
				base *= 0.5
			elif rel > 20:
				base *= 1.2
		
		return base
	
	elif data.type == "seek_contract":
		var kingdom: CampaignKingdom = data.kingdom
		if kingdom == null or kingdom.is_eliminated:
			return 0.0
		
		# Check if kingdom is at war and losing
		var wars := ctx.campaign.registry.wars
		var at_war := false
		var losing := false
		for war_key in wars:
			var war: CampaignWarState = wars[war_key]
			if war.state == "WAR" and (war.faction_a == kingdom.id or war.faction_b == kingdom.id):
				at_war = true
				# Check if kingdom is losing
				if (war.faction_a == kingdom.id and war.war_score_a < 0.0) or (war.faction_b == kingdom.id and war.war_score_b < 0.0):
					losing = true
				break
		
		if not at_war:
			return 0.0
		
		var base := 3.0 if losing else 1.0
		
		# Kingdom's ability to pay
		var treasury: int = kingdom.treasury
		if treasury < 5000:
			base *= 0.5
		
		# Distance to kingdom territory
		var dist := 999999.0
		for raw_settlement in ctx.campaign.settlements():
			var s: CampaignSettlement = raw_settlement
			if s.kingdom_id == kingdom.id:
				var d := party.position.distance_to(s.position)
				if d < dist:
					dist = d
		base *= maxf(0.3, 1.0 - dist / 1000.0)
		
		# Relation with ruler
		var rumor_behavior := ctx.campaign.get_behavior(&"rumor")
		if rumor_behavior != null and rumor_behavior.get_relation_table() != null and kingdom.ruler_clan_id != &"":
			var rel: int = rumor_behavior.get_relation_table().get_relation(clan.id, kingdom.ruler_clan_id)
			base *= maxf(0.2, 1.0 + rel / 100.0)
		
		# Calculating+ clans are more strategic
		if ctx.leader_traits.get("calculating", 0) > 1:
			base *= 1.3
		
		return base
	
	return 0.0


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	var data: Dictionary = target
	if data.type == "evaluate_contract":
		# Contract evaluation is passive - just think about it
		party.ai_state["mercenary_thinking"] = true
		party.ai_state["contract_evaluation_day"] = ctx.campaign.clock.day_index()
	elif data.type == "seek_contract":
		var kingdom: CampaignKingdom = data.kingdom
		if kingdom != null:
			# Move toward kingdom territory to make contact
			var best_settlement: CampaignSettlement = null
			var best_dist := 999999.0
			for raw_settlement in ctx.campaign.settlements():
				var s: CampaignSettlement = raw_settlement
				if s.kingdom_id == kingdom.id:
					var d := party.position.distance_to(s.position)
					if d < best_dist:
						best_dist = d
						best_settlement = s
			if best_settlement != null:
				ctx.campaign.order_party_to_settlement(party.id, best_settlement.id)
				party.ai_state["mercenary_target_kingdom"] = String(kingdom.id)
				party.ai_state["mercenary_seeking"] = true


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	if party.ai_state.get("mercenary_thinking", false):
		var eval_day: int = party.ai_state.get("contract_evaluation_day", 0)
		if ctx.campaign.clock.day_index() - eval_day > 7:
			party.ai_state.erase("mercenary_thinking")
			party.ai_state.erase("contract_evaluation_day")
			return AiAction.TICK_SUCCESS
		return AiAction.TICK_CONTINUE
	
	if party.ai_state.get("mercenary_seeking", false):
		var target_kingdom_id := StringName(party.ai_state.get("mercenary_target_kingdom", ""))
		if target_kingdom_id != &"":
			var kingdom := ctx.campaign.get_kingdom(target_kingdom_id)
			if kingdom != null:
				# Try to initiate contract through diplomacy behavior
				var diplomacy := ctx.campaign.get_behavior(&"diplomacy")
				if diplomacy != null:
					diplomacy.offer_mercenary_services(party.owner_clan_id, kingdom.id)
		party.ai_state.erase("mercenary_seeking")
		party.ai_state.erase("mercenary_target_kingdom")
		return AiAction.TICK_SUCCESS
	
	return AiAction.TICK_SUCCESS


func can_interrupt() -> bool:
	return true
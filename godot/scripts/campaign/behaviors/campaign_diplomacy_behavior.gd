class_name CampaignDiplomacyBehavior
extends CampaignBehavior
## Minimal diplomacy layer: war declaration, peace, campaign decisions, and influence.

var campaign: Campaign
var _last_daily_tick: int = -1


func _init() -> void:
	super(&"diplomacy")


func register_events(events: CampaignEvents) -> void:
	events.daily_tick.connect(_on_daily_tick)


func on_campaign_start() -> void:
	campaign = get_campaign()


func on_campaign_loaded() -> void:
	campaign = get_campaign()


func can_declare_war(faction_a: StringName, faction_b: StringName) -> bool:
	if campaign == null or String(faction_a) == String(faction_b):
		return false
	var war: CampaignWarState = campaign.registry.get_war(faction_a, faction_b)
	if war == null:
		return true
	return war.can_declare_war(campaign.clock.day_index())


func declare_war(faction_a: StringName, faction_b: StringName, reason: String = "") -> CampaignWarState:
	if campaign == null:
		return null
	if String(faction_a) == String(faction_b):
		return null
	var war: CampaignWarState = campaign.registry.get_war(faction_a, faction_b)
	if war == null:
		war = CampaignWarState.new(faction_a, faction_b)
		campaign.registry.add_war(war)
	if not war.can_declare_war(campaign.clock.day_index()):
		return war
	war.state = CampaignWarState.STATE_WAR
	war.since_day = campaign.clock.day_index()
	war.ended_day = -1
	war.peace_cooldown_until = campaign.clock.day_index() + 20
	if campaign.events != null:
		campaign.events.war_declared.emit(faction_a, faction_b)
	return war


func make_peace(faction_a: StringName, faction_b: StringName, tribute_gold_per_day: int = 0) -> CampaignWarState:
	if campaign == null:
		return null
	var war: CampaignWarState = campaign.registry.get_war(faction_a, faction_b)
	if war == null:
		war = CampaignWarState.new(faction_a, faction_b)
		campaign.registry.add_war(war)
	var winner_id: StringName = &""
	var loser_id: StringName = &""
	if war.war_score_a >= war.war_score_b:
		winner_id = war.faction_a
		loser_id = war.faction_b
	else:
		winner_id = war.faction_b
		loser_id = war.faction_a
	var computed_tribute := tribute_gold_per_day
	if computed_tribute <= 0:
		computed_tribute = int(max(5.0, abs(war.war_score_a - war.war_score_b) * 12.0))
	war.state = CampaignWarState.STATE_PEACE
	war.ended_day = campaign.clock.day_index()
	war.tribute_from = loser_id
	war.tribute_to = winner_id
	war.tribute_gold_per_day = max(0, computed_tribute)
	war.tribute_end_day = campaign.clock.day_index() + 30
	war.peace_cooldown_until = campaign.clock.day_index() + 20
	var payer := campaign.get_kingdom(loser_id)
	var receiver := campaign.get_kingdom(winner_id)
	if payer != null and receiver != null:
		var transferred: int = int(min(payer.treasury, max(0, war.tribute_gold_per_day)))
		payer.treasury -= transferred
		receiver.treasury += transferred
	if campaign.events != null:
		campaign.events.war_ended.emit(faction_a, faction_b, String(loser_id), war.tribute_gold_per_day)
	return war


func propose_decision(
	kingdom_id: StringName,
	kind: String,
	target_id: StringName = &"",
	proposer_clan_id: StringName = &"",
	options: Array = [],
	vote_duration_days: int = 2
) -> CampaignKingdomDecision:
	if campaign == null:
		return null
	var decision := CampaignKingdomDecision.new(campaign.registry.new_id("decision"), kind)
	decision.kingdom_id = kingdom_id
	decision.target_id = target_id
	decision.proposer_clan_id = proposer_clan_id
	decision.start_day = campaign.clock.day_index()
	decision.conclude_day = decision.start_day + max(1, vote_duration_days)
	if options.is_empty():
		decision.options = ["yes", "no"] if kind != CampaignKingdomDecision.KIND_DECLARE_WAR else ["war", "peace"]
	else:
		decision.options = options.duplicate()
	campaign.registry.add_kingdom_decision(decision)
	if campaign.events != null:
		campaign.events.kingdom_decision_proposed.emit(decision.id, kind, kingdom_id)
	return decision


func vote_decision(decision_id: StringName, clan_id: StringName, option: String, influence_spent: float = 0.0) -> bool:
	if campaign == null:
		return false
	var decision := campaign.registry.get_kingdom_decision(decision_id) as CampaignKingdomDecision
	if decision == null or not decision.is_open():
		return false
	var clan := campaign.get_clan(clan_id)
	var base_weight := 1.0
	if clan != null:
		base_weight = max(1.0, float(clan.tier) + (float(clan.influence) * 0.05))
	decision.add_support(clan_id, option, influence_spent, base_weight)
	return true


func resolve_decision(decision_id: StringName, force_outcome: String = "") -> bool:
	if campaign == null:
		return false
	var decision := campaign.registry.get_kingdom_decision(decision_id) as CampaignKingdomDecision
	if decision == null or not decision.is_open():
		return false
	var outcome := force_outcome
	if outcome.is_empty():
		outcome = decision.leading_option()
	if outcome.is_empty() and not decision.options.is_empty():
		outcome = String(decision.options[0])
	decision.outcome = outcome
	decision.status = CampaignKingdomDecision.STATUS_RESOLVED
	decision.resolved_day = campaign.clock.day_index()
	if campaign.events != null:
		campaign.events.kingdom_decision_resolved.emit(decision.id, outcome)
	_apply_decision_outcome(decision)
	return true


func propose_policy_decision(
	kingdom_id: StringName,
	policy: CampaignPolicy,
	proposer_clan_id: StringName = &"",
	vote_duration_days: int = 2
) -> CampaignKingdomDecision:
	if campaign == null or policy == null:
		return null
	var options := ["approve", "reject"]
	var decision := propose_decision(
		kingdom_id,
		CampaignKingdomDecision.KIND_POLICY_ADD,
		policy.id,
		proposer_clan_id,
		options,
		vote_duration_days
	)
	if decision == null:
		return null
	decision.payload = policy.to_dict()
	return decision


func propose_settlement_claim_decision(
	kingdom_id: StringName,
	settlement_id: StringName,
	claimant_clan_id: StringName = &"",
	vote_duration_days: int = 2
) -> CampaignKingdomDecision:
	if campaign == null:
		return null
	var settlement := campaign.get_settlement(settlement_id)
	if settlement == null:
		return null
	var options := ["approve", "reject"]
	var decision := propose_decision(
		kingdom_id,
		CampaignKingdomDecision.KIND_SETTLEMENT_CLAIMANT,
		settlement_id,
		claimant_clan_id,
		options,
		vote_duration_days
	)
	if decision == null:
		return null
	return decision


func propose_ruler_election(
	kingdom_id: StringName,
	candidate_clan_id: StringName,
	proposer_clan_id: StringName = &"",
	vote_duration_days: int = 2
) -> CampaignKingdomDecision:
	if campaign == null:
		return null
	var kingdom := campaign.get_kingdom(kingdom_id)
	if kingdom == null:
		return null
	var options := ["approve", "reject"]
	var decision := propose_decision(
		kingdom_id,
		CampaignKingdomDecision.KIND_RULER_ELECTION,
		candidate_clan_id,
		proposer_clan_id,
		options,
		vote_duration_days
	)
	if decision == null:
		return null
	return decision


func propose_alliance_decision(
	kingdom_id: StringName,
	target_kingdom_id: StringName,
	proposer_clan_id: StringName = &"",
	vote_duration_days: int = 2
) -> CampaignKingdomDecision:
	if campaign == null:
		return null
	if kingdom_id == &"" or target_kingdom_id == &"" or kingdom_id == target_kingdom_id:
		return null
	var options := ["approve", "reject"]
	var decision := propose_decision(
		kingdom_id,
		CampaignKingdomDecision.KIND_ALLIANCE,
		target_kingdom_id,
		proposer_clan_id,
		options,
		vote_duration_days
	)
	if decision == null:
		return null
	decision.payload = {"target_kingdom_id": String(target_kingdom_id)}
	return decision


func propose_non_aggression_pact_decision(
	kingdom_id: StringName,
	target_kingdom_id: StringName,
	proposer_clan_id: StringName = &"",
	vote_duration_days: int = 2
) -> CampaignKingdomDecision:
	if campaign == null:
		return null
	if kingdom_id == &"" or target_kingdom_id == &"" or kingdom_id == target_kingdom_id:
		return null
	var options := ["approve", "reject"]
	var decision := propose_decision(
		kingdom_id,
		CampaignKingdomDecision.KIND_NON_AGGRESSION_PACT,
		target_kingdom_id,
		proposer_clan_id,
		options,
		vote_duration_days
	)
	if decision == null:
		return null
	decision.payload = {"target_kingdom_id": String(target_kingdom_id)}
	return decision


func change_influence(clan_id: StringName, delta: float, reason: String = "") -> float:
	if campaign == null:
		return 0.0
	var clan := campaign.get_clan(clan_id)
	if clan == null:
		return 0.0
	var old_influence := clan.influence
	clan.influence = max(0.0, clan.influence + delta)
	if campaign.events != null:
		campaign.events.influence_changed.emit(clan_id, clan.influence - old_influence, reason)
		campaign.events.notification.emit("%s influence %s" % [clan.name, reason if not reason.is_empty() else "updated"], "info")
	return clan.influence


func _apply_decision_outcome(decision: CampaignKingdomDecision) -> void:
	if decision.kind == CampaignKingdomDecision.KIND_DECLARE_WAR:
		if decision.kingdom_id != &"" and decision.target_id != &"":
			var war := declare_war(decision.kingdom_id, decision.target_id, decision.outcome)
			if war != null:
				_process_alliance_call_to_war(decision.kingdom_id, decision.target_id)
		return
	if decision.kind == CampaignKingdomDecision.KIND_MAKE_PEACE:
		if decision.kingdom_id != &"" and decision.target_id != &"":
			var tribute := 0
			if decision.payload is Dictionary and decision.payload.has("tribute_gold_per_day"):
				tribute = int(decision.payload.get("tribute_gold_per_day", 0))
			make_peace(decision.kingdom_id, decision.target_id, tribute)
		return
	if decision.kind == CampaignKingdomDecision.KIND_POLICY_ADD:
		var policy: CampaignPolicy = null
		if decision.payload is Dictionary and not decision.payload.is_empty():
			policy = CampaignPolicy.from_dict(decision.payload)
		if policy == null:
			policy = _lookup_decision_policy(decision.target_id)
		if policy != null and decision.outcome == "approve":
			campaign.add_policy_to_kingdom(decision.kingdom_id, policy)
		return
	if decision.kind == CampaignKingdomDecision.KIND_POLICY_REMOVE:
		if decision.target_id != &"" and decision.outcome == "approve":
			if campaign.policy_behavior != null:
				campaign.policy_behavior.remove_policy(decision.kingdom_id, decision.target_id)
		return
	if decision.kind == CampaignKingdomDecision.KIND_SETTLEMENT_CLAIMANT:
		if decision.outcome != "approve":
			return
		var settlement := campaign.get_settlement(StringName(String(decision.target_id)))
		if settlement == null:
			return
		var claimant_id := decision.proposer_clan_id
		if claimant_id == &"":
			claimant_id = StringName(String(decision.target_id))
		settlement.owner_clan_id = claimant_id
		settlement.kingdom_id = decision.kingdom_id
		if campaign.events != null:
			campaign.events.notification.emit("%s claimed %s" % [String(claimant_id), settlement.name], "info")
		return
	if decision.kind == CampaignKingdomDecision.KIND_ANNEX_FIEF_TO_CLAN:
		if decision.outcome != "approve":
			return
		var settlement := campaign.get_settlement(StringName(String(decision.target_id)))
		if settlement == null:
			return
		settlement.owner_clan_id = decision.proposer_clan_id
		settlement.kingdom_id = decision.kingdom_id
		return
	if decision.kind == CampaignKingdomDecision.KIND_EXPEL_CLAN:
		var clan := campaign.get_clan(StringName(String(decision.target_id)))
		if clan != null and clan.kingdom_id == decision.kingdom_id:
			clan.kingdom_id = &""
		return
	if decision.kind == CampaignKingdomDecision.KIND_RULER_ELECTION:
		var kingdom := campaign.get_kingdom(decision.kingdom_id)
		if kingdom != null and decision.outcome == "approve" and decision.target_id != &"":
			var previous_ruler_id := kingdom.ruler_clan_id
			kingdom.ruler_clan_id = StringName(String(decision.target_id))
			if campaign.events != null:
				campaign.events.ruler_changed.emit(kingdom.id, previous_ruler_id, kingdom.ruler_clan_id)
		return
	if decision.kind == CampaignKingdomDecision.KIND_ALLIANCE:
		if decision.outcome == "approve":
			var source := campaign.get_kingdom(decision.kingdom_id)
			var target := campaign.get_kingdom(StringName(String(decision.target_id)))
			if source != null and target != null:
				source.add_alliance(target.id)
				target.add_alliance(source.id)
		return
	if decision.kind == CampaignKingdomDecision.KIND_NON_AGGRESSION_PACT:
		if decision.outcome == "approve":
			var source := campaign.get_kingdom(decision.kingdom_id)
			var target := campaign.get_kingdom(StringName(String(decision.target_id)))
			if source != null and target != null:
				source.add_non_aggression_pact(target.id)
				target.add_non_aggression_pact(source.id)
		return


func _lookup_decision_policy(policy_id: StringName) -> CampaignPolicy:
	if campaign == null:
		return null
	if campaign.policy_behavior != null:
		for raw_kingdom in campaign.kingdoms():
			var kingdom: CampaignKingdom = raw_kingdom
			var existing := kingdom.get_policy(policy_id)
			if existing != null:
				return existing
		for kingdom_id in campaign.policy_behavior.policies_by_kingdom:
			var kingdom_policy_map: Dictionary = campaign.policy_behavior.policies_by_kingdom[kingdom_id]
			if kingdom_policy_map.has(String(policy_id)):
				return kingdom_policy_map[String(policy_id)] as CampaignPolicy
	var fallback := CampaignPolicy.new(policy_id, String(policy_id), "state")
	return fallback


func _on_daily_tick(day_index: int) -> void:
	if campaign == null:
		return
	if day_index == _last_daily_tick:
		return
	_last_daily_tick = day_index

	var rumor_behavior := campaign.get_behavior(&"rumor")

	# 1. Process pending kingdom decisions
	for raw_decision in campaign.registry.kingdom_decisions.values():
		var decision := raw_decision as CampaignKingdomDecision
		if decision != null and decision.is_open() and decision.conclude_day <= day_index:
			resolve_decision(decision.id)

	# 2. Update war states: war score, war fatigue, tribute expiry
	for raw_war in campaign.registry.wars.values():
		var war := raw_war as CampaignWarState
		if war != null and war.state == CampaignWarState.STATE_WAR:
			war.war_score_a = war.war_score_a + 0.05
			war.war_score_b = war.war_score_b + 0.05
			war.war_fatigue_a = clampf(war.war_fatigue_a + 0.08, 0.0, 100.0)
			war.war_fatigue_b = clampf(war.war_fatigue_b + 0.08, 0.0, 100.0)
			if war.war_fatigue_a > 25.0:
				war.war_score_a = maxf(0.0, war.war_score_a - 0.02)
			if war.war_fatigue_b > 25.0:
				war.war_score_b = maxf(0.0, war.war_score_b - 0.02)
			if war.tribute_end_day > 0 and war.tribute_end_day <= day_index:
				war.state = CampaignWarState.STATE_PEACE
				war.tribute_gold_per_day = 0
				war.tribute_end_day = -1
				war.tribute_from = &""
				war.tribute_to = &""

	# 3. Daily influence gain/decay for clans
	_process_daily_influence(day_index)

	# 4. AI diplomacy: evaluate war/peace proposals for each kingdom pair
	_evaluate_ai_diplomacy(rumor_behavior)
	
	# 5. Evaluate alliance formation (balance of power)
	_evaluate_alliance_formation()


func _process_daily_influence(day_index: int) -> void:
	if campaign == null:
		return
	
	for raw_clan in campaign.registry.clans.values():
		var clan := raw_clan as CampaignClan
		if clan == null or clan.kingdom_id == &"":
			continue
		var kingdom := campaign.get_kingdom(clan.kingdom_id)
		if kingdom == null or kingdom.is_eliminated:
			continue
		
		# Base influence from clan tier
		var tier_gain: float = max(0.1, float(clan.tier) * 0.3)
		
		# Influence from fief ownership
		var fief_gain: float = 0.0
		for settlement_id in kingdom.settlement_ids:
			var settlement: CampaignSettlement = campaign.get_settlement(settlement_id)
			if settlement != null and settlement.owner_clan_id == clan.id:
				if settlement.kind == "TOWN":
					fief_gain += 0.8
				elif settlement.kind == "CASTLE":
					fief_gain += 0.5
				elif settlement.kind == "VILLAGE":
					fief_gain += 0.2
		
		# Influence from policies
		var policy_gain: float = 0.0
		if campaign.policy_behavior != null:
			var policies: Array = campaign.policy_behavior.get_policies_for_kingdom(kingdom.id)
			for policy in policies:
				if policy is CampaignPolicy:
					var effect: Variant = policy.effect.get("influence_gain", 0)
					if typeof(effect) == TYPE_FLOAT or typeof(effect) == TYPE_INT:
						policy_gain += float(effect)
		
		# War participation bonus (small daily gain when at war)
		var war_gain: float = 0.0
		var at_war: bool = false
		for war_key in campaign.registry.wars:
			var war: CampaignWarState = campaign.registry.wars[war_key]
			if war != null and war.state == "WAR":
				if war.faction_a == kingdom.id or war.faction_b == kingdom.id:
					at_war = true
					break
		if at_war:
			war_gain = 0.3
		
		# Total daily gain
		var daily_gain: float = tier_gain + fief_gain + policy_gain + war_gain
		
		# Soft cap decay: above 1000 influence, lose 2%/day
		var decay: float = 0.0
		if clan.influence > 1000.0:
			decay = clan.influence * 0.02
		
		var net_change: float = daily_gain - decay
		if net_change != 0.0:
			change_influence(clan.id, net_change, "daily")
		# Note: change_influence emits influence_changed event


func _evaluate_ai_diplomacy(rumor_behavior: CampaignRumorBehavior) -> void:
	if campaign == null:
		return
	
	var kingdoms: Array = campaign.kingdoms()
	for i in range(kingdoms.size()):
		var kingdom_a: CampaignKingdom = kingdoms[i] as CampaignKingdom
		if kingdom_a == null or kingdom_a.is_eliminated:
			continue
		
		for j in range(i + 1, kingdoms.size()):
			var kingdom_b: CampaignKingdom = kingdoms[j] as CampaignKingdom
			if kingdom_b == null or kingdom_b.is_eliminated:
				continue
			
			# Skip if non-aggression pact or alliance
			if kingdom_a.has_non_aggression_pact_with(kingdom_b.id) or kingdom_a.has_alliance_with(kingdom_b.id):
				continue
			
			var war: CampaignWarState = campaign.registry.get_war(kingdom_a.id, kingdom_b.id)
			
			if war == null or not war.is_at_war():
				# Not at war: check if should declare war
				if CampaignDiplomacyModel.should_propose_war(kingdom_a, kingdom_b, campaign, rumor_behavior):
					# Propose war decision via the ruling clan
					if kingdom_a.ruler_clan_id != &"":
						propose_decision(
							kingdom_a.id,
							CampaignKingdomDecision.KIND_DECLARE_WAR,
							kingdom_b.id,
							kingdom_a.ruler_clan_id,
							["Declare War", "Remain at Peace"],
							2
						)
					continue
			else:
				# At war: check if either side should propose peace
				if CampaignDiplomacyModel.should_propose_peace(kingdom_a, kingdom_b, war, campaign, rumor_behavior):
					var terms: Dictionary = CampaignDiplomacyModel.compute_tribute_terms(war, kingdom_a.id, kingdom_b.id)
					if kingdom_a.ruler_clan_id != &"":
						propose_decision(
							kingdom_a.id,
							CampaignKingdomDecision.KIND_MAKE_PEACE,
							kingdom_b.id,
							kingdom_a.ruler_clan_id,
							["Accept Peace Terms", "Continue War"],
							2
						)
						# Store terms in decision payload for resolution
						var decision: CampaignKingdomDecision = campaign.registry.get_kingdom_decision(campaign.registry.kingdom_decisions.keys()[-1]) as CampaignKingdomDecision
						if decision != null:
							decision.payload = terms
				if CampaignDiplomacyModel.should_propose_peace(kingdom_b, kingdom_a, war, campaign, rumor_behavior):
					var terms: Dictionary = CampaignDiplomacyModel.compute_tribute_terms(war, kingdom_b.id, kingdom_a.id)
					if kingdom_b.ruler_clan_id != &"":
						propose_decision(
							kingdom_b.id,
							CampaignKingdomDecision.KIND_MAKE_PEACE,
							kingdom_a.id,
							kingdom_b.ruler_clan_id,
							["Accept Peace Terms", "Continue War"],
							2
						)
						var decision: CampaignKingdomDecision = campaign.registry.get_kingdom_decision(campaign.registry.kingdom_decisions.keys()[-1]) as CampaignKingdomDecision
						if decision != null:
							decision.payload = terms


func _process_alliance_call_to_war(attacker_id: StringName, defender_id: StringName) -> void:
	if campaign == null:
		return
	
	# Check all kingdoms allied with the defender
	for raw_kingdom in campaign.registry.kingdoms.values():
		var kingdom: CampaignKingdom = raw_kingdom
		if kingdom == null or kingdom.is_eliminated or kingdom.id == attacker_id or kingdom.id == defender_id:
			continue
		
		# If allied with defender, call to war
		if kingdom.has_alliance_with(defender_id):
			# Balance-of-power: weaker kingdoms more likely to honor alliance against strong attacker
			var attacker_kingdom := campaign.get_kingdom(attacker_id)
			var strength_ratio: float = 1.0
			if attacker_kingdom != null and kingdom.get_total_strength(campaign) > 0 and attacker_kingdom.get_total_strength(campaign) > 0:
				strength_ratio = attacker_kingdom.get_total_strength(campaign) / kingdom.get_total_strength(campaign)
			
			# Higher chance to join if attacker is stronger (balance of power)
			var join_chance: float = 0.3 + strength_ratio * 0.5
			join_chance = clampf(join_chance, 0.1, 0.9)
			
			var rng := campaign.rng.stream(&"diplomacy")
			if rng.randf() < join_chance:
				# Ally joins war against attacker
				declare_war(kingdom.id, attacker_id, "alliance_call")
				if campaign.events != null:
					campaign.events.chronicle_entry.emit({
						"day": campaign.clock.day_index(),
						"type": "alliance_call_to_war",
						"actors": [String(kingdom.id), String(defender_id)],
						"location": String(kingdom.id),
						"text_key": "alliance_call_to_war",
						"params": {"ally": kingdom.name, "defender": campaign.get_kingdom(defender_id).name if campaign.get_kingdom(defender_id) != null else "unknown", "attacker": attacker_kingdom.name if attacker_kingdom != null else "unknown"},
					})
			else:
				# Ally refuses - relation penalty with defender
				if defender_id != &"" and campaign.rumor != null and campaign.rumor.get_relation_table() != null:
					campaign.rumor.get_relation_table().change(kingdom.ruler_clan_id, campaign.get_kingdom(defender_id).ruler_clan_id, -15, "alliance_refused")


func _evaluate_alliance_formation() -> void:
	"""Evaluate if kingdoms should form alliances (balance of power)."""
	if campaign == null:
		return
	
	var rng := campaign.rng.stream(&"diplomacy")
	var kingdoms: Array = campaign.kingdoms()
	
	# Find the strongest kingdom
	var strongest: CampaignKingdom = null
	var max_strength: float = 0.0
	for raw_kingdom in kingdoms:
		var k: CampaignKingdom = raw_kingdom as CampaignKingdom
		if k != null and not k.is_eliminated and k.get_total_strength(campaign) > max_strength:
			max_strength = k.get_total_strength(campaign)
			strongest = k
	
	if strongest == null:
		return
	
	# Weaker kingdoms may ally against the strongest
	for raw_kingdom_a in kingdoms:
		var kingdom_a: CampaignKingdom = raw_kingdom_a as CampaignKingdom
		if kingdom_a == null or kingdom_a.is_eliminated or kingdom_a == strongest:
			continue
		
		# Check if already allied
		if kingdom_a.has_alliance_with(strongest.id):
			continue
		
		# Check if at war with strongest
		var war := campaign.registry.get_war(kingdom_a.id, strongest.id)
		if war != null and war.is_at_war():
			continue
		
		# Check if they have a non-aggression pact
		if kingdom_a.has_non_aggression_pact_with(strongest.id):
			continue
		
		# Balance of power: form alliance if combined strength < strongest
		for raw_kingdom_b in kingdoms:
			var kingdom_b: CampaignKingdom = raw_kingdom_b as CampaignKingdom
			if kingdom_b == null or kingdom_b.is_eliminated or kingdom_b == strongest or kingdom_b == kingdom_a:
				continue
			if kingdom_a.has_alliance_with(kingdom_b.id):
				continue
			if kingdom_b.has_alliance_with(strongest.id):
				continue
			
			var combined_strength := kingdom_a.get_total_strength(campaign) + kingdom_b.get_total_strength(campaign)
			if combined_strength < strongest.get_total_strength(campaign) * 1.2:  # Within 20% of strongest
				# Propose alliance
				if rng.randf() < 0.1:  # 10% chance per day
					if kingdom_a.ruler_clan_id != &"":
						propose_alliance_decision(kingdom_a.id, kingdom_b.id, kingdom_a.ruler_clan_id)


func save_data() -> Dictionary:
	return {"last_daily_tick": _last_daily_tick}


func load_data(data: Dictionary) -> void:
	_last_daily_tick = int(data.get("last_daily_tick", -1))

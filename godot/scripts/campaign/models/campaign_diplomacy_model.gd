class_name CampaignDiplomacyModel
extends RefCounted
## Shared political helpers for war, tribute, and defection calculations.
## Implements Bannerlord-style war/peace desire formulas (§9.3).

# War desire weights
const WAR_W_RELATIVE_STRENGTH := 15.0      # w1: relative military strength
const WAR_W_BORDER_OPPORTUNITY := 12.0     # w2: weakly held enemy fiefs near borders
const WAR_W_CLAIMS := 10.0                 # w3: historical/cultural claims on enemy fiefs
const WAR_W_CURRENT_WARS_BURDEN := -20.0   # w4: penalty for existing wars
const WAR_W_RECENT_PEACE := -25.0          # w5: truce cooldown penalty
const WAR_W_RULER_RELATION := 8.0          # w6: ruler relation (negative increases desire)
const WAR_W_RULER_PERSONALITY := 5.0       # w7: valor+, calculating- traits

# Peace desire weights
const PEACE_W_WAR_FATIGUE := 30.0          # w1: casualties, fiefs lost, duration, raids, gold drain
const PEACE_W_MULTI_FRONT := 15.0          # w2: fighting on multiple fronts
const PEACE_W_WAR_SCORE_ADVANTAGE := -20.0 # w3: winning reduces peace desire
const PEACE_W_TARGET_STRONGER := 10.0      # w4: enemy far stronger increases desire

# Thresholds
const WAR_DESIRE_THRESHOLD := 40.0
const PEACE_DESIRE_THRESHOLD := 35.0
const MAX_SIMULTANEOUS_WARS := 2


static func war_score_delta_for_battle(attacker_strength: float, defender_strength: float) -> float:
	if attacker_strength <= 0.0 or defender_strength <= 0.0:
		return 0.0
	var ratio: float = attacker_strength / maxf(1.0, defender_strength)
	return clampf((ratio - 1.0) * 25.0, -25.0, 25.0)


static func peace_tribute_for_war(war_state: CampaignWarState) -> int:
	if war_state == null:
		return 0
	var delta: float = abs(float(war_state.war_score_a) - float(war_state.war_score_b))
	var fatigue_penalty: float = (float(war_state.war_fatigue_a) + float(war_state.war_fatigue_b)) * 0.65
	return int(max(5.0, (delta * 12.0) + fatigue_penalty))


static func compute_war_desire(
	kingdom_a: CampaignKingdom,
	kingdom_b: CampaignKingdom,
	campaign: Campaign,
	rumor_behavior: CampaignRumorBehavior = null
) -> float:
	"""Compute kingdom_a's desire to go to war with kingdom_b."""
	if kingdom_a == null or kingdom_b == null or kingdom_a.id == kingdom_b.id:
		return 0.0
	if campaign == null:
		return 0.0
	
	var desire: float = 0.0
	
	# w1: Relative strength - stronger kingdoms more aggressive
	var strength_a := _estimate_kingdom_strength(kingdom_a, campaign)
	var strength_b := _estimate_kingdom_strength(kingdom_b, campaign)
	var total_strength := strength_a + strength_b
	if total_strength > 0.0:
		var rel_strength := strength_a / total_strength  # 0.5 = equal, >0.5 = stronger
		desire += WAR_W_RELATIVE_STRENGTH * (rel_strength - 0.5) * 2.0  # -15 to +15
	
	# w2: Border opportunity - weakly held enemy fiefs near our lands
	var border_opportunity := _compute_border_opportunity(kingdom_a, kingdom_b, campaign)
	desire += WAR_W_BORDER_OPPORTUNITY * border_opportunity  # 0 to +12
	
	# w3: Claims - fiefs kingdom_b holds that kingdom_a's culture/clans once owned
	var claims := _compute_claims(kingdom_a, kingdom_b, campaign)
	desire += WAR_W_CLAIMS * claims  # 0 to +10
	
	# w4: Current wars burden - penalty for each existing war
	var current_wars := _count_active_wars(kingdom_a, campaign)
	desire += WAR_W_CURRENT_WARS_BURDEN * min(current_wars, MAX_SIMULTANEOUS_WARS) / MAX_SIMULTANEOUS_WARS
	
	# w5: Recent peace / truce cooldown
	var peace_cooldown := _get_peace_cooldown(kingdom_a, kingdom_b, campaign)
	if peace_cooldown > 0:
		desire += WAR_W_RECENT_PEACE * (1.0 - peace_cooldown / 40.0)  # Decays over 40 days
	
	# w6: Ruler relation penalty (negative relation increases war desire)
	var ruler_relation := 0.0
	if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
		var rt := rumor_behavior.get_relation_table()
		if kingdom_a.ruler_hero_id != &"" and kingdom_b.ruler_hero_id != &"":
			ruler_relation = float(rt.get_relation(kingdom_a.ruler_hero_id, kingdom_b.ruler_hero_id))
	# Relation -100 to +100, we want negative relation to increase desire
	desire += WAR_W_RULER_RELATION * (-ruler_relation / 100.0)  # -8 to +8
	
	# w7: Ruler personality (valor+, calculating-)
	var ruler_a: CampaignHero = campaign.get_hero(kingdom_a.ruler_hero_id) if kingdom_a.ruler_hero_id != &"" else null
	if ruler_a != null:
		var valor: int = ruler_a.traits.get("valor", 0)
		var calculating: int = ruler_a.traits.get("calculating", 0)
		desire += WAR_W_RULER_PERSONALITY * (valor * 0.3 - calculating * 0.2)  # ~-5 to +5
	
	return max(0.0, desire)


static func compute_peace_desire(
	kingdom_a: CampaignKingdom,
	kingdom_b: CampaignKingdom,
	war_state: CampaignWarState,
	campaign: Campaign,
	rumor_behavior: CampaignRumorBehavior = null
) -> float:
	"""Compute kingdom_a's desire to make peace with kingdom_b during war."""
	if war_state == null or not war_state.is_at_war():
		return 0.0
	if kingdom_a == null or kingdom_b == null:
		return 0.0
	
	var desire: float = 0.0
	
	# Determine which side kingdom_a is on
	var is_faction_a: bool = war_state.faction_a == kingdom_a.id
	var our_fatigue: float = war_state.war_fatigue_a if is_faction_a else war_state.war_fatigue_b
	var their_fatigue: float = war_state.war_fatigue_b if is_faction_a else war_state.war_fatigue_a
	var our_score: float = war_state.war_score_a if is_faction_a else war_state.war_score_b
	var their_score: float = war_state.war_score_b if is_faction_a else war_state.war_score_a
	var our_casualties: int = war_state.casualties_a if is_faction_a else war_state.casualties_b
	var their_casualties: int = war_state.casualties_b if is_faction_a else war_state.casualties_a
	var our_fiefs_lost: int = war_state.fiefs_lost_a if is_faction_a else war_state.fiefs_lost_b
	var their_fiefs_lost: int = war_state.fiefs_lost_b if is_faction_a else war_state.fiefs_lost_a
	var our_raids: int = war_state.raids_a if is_faction_a else war_state.raids_b
	
	# w1: War fatigue (most important anti-snowball tool)
	# Fatigue accumulates from casualties, lost fiefs, raids, duration
	var days_at_war: int = max(1, campaign.clock.day_index() - war_state.since_day)
	var fatigue_score: float = (our_fatigue / 100.0) + (float(days_at_war) / 200.0) + (float(our_fiefs_lost) * 0.15) + (float(our_raids) * 0.05)
	desire += PEACE_W_WAR_FATIGUE * clampf(fatigue_score, 0.0, 1.0)  # 0 to +30
	
	# w2: Multi-front pressure
	var our_wars := _count_active_wars(kingdom_a, campaign)
	if our_wars > 1:
		desire += PEACE_W_MULTI_FRONT * min(our_wars - 1, 3) / 3.0  # 0 to +15
	
	# w3: War score advantage (winning reduces peace desire)
	var score_delta := our_score - their_score
	if score_delta > 0:
		desire += PEACE_W_WAR_SCORE_ADVANTAGE * min(score_delta / 50.0, 1.0)  # -20 to 0
	
	# w4: Target is far stronger
	var strength_a := _estimate_kingdom_strength(kingdom_a, campaign)
	var strength_b := _estimate_kingdom_strength(kingdom_b, campaign)
	if strength_b > strength_a * 1.5:
		desire += PEACE_W_TARGET_STRONGER * min((strength_b / strength_a - 1.5) / 2.0, 1.0)  # 0 to +10
	
	return max(0.0, desire)


static func should_propose_war(kingdom_a: CampaignKingdom, kingdom_b: CampaignKingdom, campaign: Campaign, rumor_behavior: CampaignRumorBehavior = null) -> bool:
	var desire := compute_war_desire(kingdom_a, kingdom_b, campaign, rumor_behavior)
	var current_wars := _count_active_wars(kingdom_a, campaign)
	return desire > WAR_DESIRE_THRESHOLD and current_wars < MAX_SIMULTANEOUS_WARS


static func should_propose_peace(kingdom_a: CampaignKingdom, kingdom_b: CampaignKingdom, war_state: CampaignWarState, campaign: Campaign, rumor_behavior: CampaignRumorBehavior = null) -> bool:
	var desire := compute_peace_desire(kingdom_a, kingdom_b, war_state, campaign, rumor_behavior)
	return desire > PEACE_DESIRE_THRESHOLD


static func compute_tribute_terms(war_state: CampaignWarState, winner_id: StringName, loser_id: StringName) -> Dictionary:
	"""Compute peace tribute terms (gold/day for N days)."""
	var delta: float = abs(float(war_state.war_score_a) - float(war_state.war_score_b))
	var fatigue: float = (float(war_state.war_fatigue_a) + float(war_state.war_fatigue_b)) * 0.5
	var gold_per_day: int = int(max(10.0, (delta * 15.0) + fatigue * 20.0))
	var duration_days: int = int(clampf(30.0 + delta * 2.0, 15, 90))  # 15-90 days
	return {
		"tribute_gold_per_day": gold_per_day,
		"tribute_duration_days": duration_days,
		"tribute_from": loser_id,
		"tribute_to": winner_id,
	}


# --- Private Helpers ---

static func _estimate_kingdom_strength(kingdom: CampaignKingdom, campaign: Campaign) -> float:
	if kingdom == null or campaign == null:
		return 0.0
	var total := 0.0
	for clan_id in kingdom.clan_ids:
		var clan := campaign.get_clan(clan_id)
		if clan != null:
			# Clan strength from parties + garrison + influence
			for party_id in campaign.registry.parties.keys():
				var party: CampaignMobileParty = campaign.registry.parties[party_id]
				if party != null and party.owner_clan_id == clan.id:
					total += party.troops.strength()
			# Add garrison strength from fiefs
			for settlement_id in kingdom.settlement_ids:
				var settlement := campaign.get_settlement(settlement_id)
				if settlement != null and settlement.owner_clan_id == clan.id:
					total += settlement.garrison * 5.0  # Rough garrison strength
					total += settlement.militia * 2.0
	return total


static func _compute_border_opportunity(kingdom_a: CampaignKingdom, kingdom_b: CampaignKingdom, campaign: Campaign) -> float:
	if campaign == null:
		return 0.0
	var opportunity := 0.0
	var count := 0
	for settlement_id in kingdom_b.settlement_ids:
		var settlement := campaign.get_settlement(settlement_id)
		if settlement == null:
			continue
		# Check if near kingdom_a's fiefs
		var min_dist := INF
		for our_settlement_id in kingdom_a.settlement_ids:
			var our_settlement := campaign.get_settlement(our_settlement_id)
			if our_settlement != null:
				var dist := settlement.position.distance_to(our_settlement.position)
				if dist < min_dist:
					min_dist = dist
		# If close (< 500 units) and weakly garrisoned
		if min_dist < 500.0 and settlement.garrison < settlement.prosperity * 0.5:
			opportunity += 1.0 - (settlement.garrison / maxf(1.0, settlement.prosperity * 0.5))
			count += 1
	if count == 0:
		return 0.0
	return min(opportunity / count, 1.0)


static func _compute_claims(kingdom_a: CampaignKingdom, kingdom_b: CampaignKingdom, campaign: Campaign) -> float:
	if campaign == null:
		return 0.0
	var claims := 0.0
	for settlement_id in kingdom_b.settlement_ids:
		var settlement := campaign.get_settlement(settlement_id)
		if settlement == null:
			continue
		# Culture match = claim
		if settlement.culture == kingdom_a.culture:
			claims += 1.0
		# Formerly owned by kingdom_a clans = claim
		var owner_clan := campaign.get_clan(settlement.owner_clan_id)
		if owner_clan != null and owner_clan.kingdom_id == kingdom_a.id:
			claims += 0.5
	if claims == 0.0:
		return 0.0
	return min(claims / float(kingdom_b.settlement_ids.size()), 1.0)


static func _count_active_wars(kingdom: CampaignKingdom, campaign: Campaign) -> int:
	if kingdom == null or campaign == null:
		return 0
	var count := 0
	for war_key in campaign.registry.wars:
		var war: CampaignWarState = campaign.registry.wars[war_key]
		if war != null and war.state == "WAR":
			if war.faction_a == kingdom.id or war.faction_b == kingdom.id:
				count += 1
	return count


static func _get_peace_cooldown(kingdom_a: CampaignKingdom, kingdom_b: CampaignKingdom, campaign: Campaign) -> int:
	if campaign == null:
		return 0
	for war_key in campaign.registry.wars:
		var war: CampaignWarState = campaign.registry.wars[war_key]
		if war != null and war.peace_cooldown_until > campaign.clock.day_index():
			if (war.faction_a == kingdom_a.id and war.faction_b == kingdom_b.id) or \
			   (war.faction_a == kingdom_b.id and war.faction_b == kingdom_a.id):
				return war.peace_cooldown_until - campaign.clock.day_index()
	return 0


static func defection_probability(
	clan: CampaignClan,
	ruler_relation: float,
	rival_relation: float,
	influence: float
) -> float:
	if clan == null:
		return 0.0
	var score: float = (rival_relation - ruler_relation) * 1.35 + (influence / 100.0) - 6.0
	return clampf(score, 0.0, 1.0)


static func defection_probability_for_kingdom(
	clan: CampaignClan,
	current_kingdom: CampaignKingdom,
	target_kingdom: CampaignKingdom,
	relation_table: CampaignRelationTable
) -> float:
	if clan == null or current_kingdom == null or target_kingdom == null:
		return 0.0
	if current_kingdom.id == target_kingdom.id:
		return 0.0
	var ruler_relation: float = 0.0
	var target_relation: float = 0.0
	if relation_table != null:
		ruler_relation = float(relation_table.get_relation(clan.id, current_kingdom.ruler_clan_id))
		target_relation = float(relation_table.get_relation(clan.id, target_kingdom.ruler_clan_id))
	var base_score: float = defection_probability(clan, ruler_relation, target_relation, clan.influence)
	var current_fiefs: float = maxf(1.0, float(current_kingdom.settlement_ids.size()))
	var target_fiefs: float = maxf(1.0, float(target_kingdom.settlement_ids.size()))
	var kingdom_pressure: float = clampf((target_fiefs - current_fiefs) / maxf(1.0, current_fiefs + target_fiefs), -0.25, 0.4)
	var loyalty_penalty: float = clampf((ruler_relation + 20.0) / 60.0, 0.0, 0.4)
	var desire_bonus: float = clampf((target_relation - ruler_relation + 15.0) / 32.0, 0.0, 0.5)
	var clan_weight: float = clampf(float(clan.tier) / 6.0, 0.0, 0.25)
	var score: float = base_score + kingdom_pressure + desire_bonus - loyalty_penalty + clan_weight
	return clampf(score, 0.0, 1.0)


static func ruler_vote_weight(clan: CampaignClan) -> float:
	if clan == null:
		return 0.0
	return maxf(1.0, float(clan.tier) + (clan.influence * 0.08))

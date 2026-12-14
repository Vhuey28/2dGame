class_name CampaignEvents
extends RefCounted
## Typed-ish event bus for the campaign simulation.
##
## Signals are deliberately untyped where they carry campaign objects or IDs so
## the bus stays independent of data-class load order.

signal movement_tick(dt_hours)
signal hourly_tick(hour_index)
signal party_arrived(party_id, settlement_id)
signal party_order_issued(party_id, target_settlement_id)
signal daily_tick(day_index)
signal weekly_tick(week_index)
signal season_changed(season_index, year_index)
signal year_changed(year_index)

signal daily_tick_hero(hero_id, day_index)
signal daily_tick_settlement(settlement_id, day_index)
signal daily_tick_clan(clan_id, day_index)
signal daily_tick_kingdom(kingdom_id, day_index)

signal hero_created(hero_id)
signal hero_died(hero_id, cause)
signal hero_came_of_age(hero_id)
signal hero_married(hero_a_id, hero_b_id)
signal child_born(mother_id, father_id, child_id)
signal settlement_created(settlement_id)
signal clan_created(clan_id)
signal kingdom_created(kingdom_id)

signal relation_changed(a_id, b_id, delta, reason)
signal war_declared(faction_a, faction_b)
signal war_ended(faction_a, faction_b, tribute_from, tribute_gold_per_day)
signal army_created(army_id)
signal army_dispersed(army_id, reason)
signal kingdom_decision_proposed(decision_id, kind, kingdom_id)
signal kingdom_decision_resolved(decision_id, outcome)
signal clan_defected(clan_id, from_kingdom, to_kingdom)
signal policy_added(kingdom_id, policy_id)
signal policy_removed(kingdom_id, policy_id)
signal influence_changed(clan_id, delta, reason)
signal ruler_changed(kingdom_id, old_ruler_clan_id, new_ruler_clan_id)
signal kingdom_eliminated(kingdom_id, reason)
signal ruler_election_requested(kingdom_id, candidate_clan_id)
signal knowledge_added(hero_id, fact_id, confidence)
signal market_traded(settlement_id, item_id, quantity, total, actor_id)
signal workshop_purchased(workshop_id, hero_id, price)
signal workshop_cycled(settlement_id, workshop_id, output, profit)
signal loan_changed(hero_id, amount, reason)
signal contract_generated(contract_id, issuer_settlement_id, destination_settlement_id)
signal contract_accepted(contract_id, hero_id)
signal contract_completed(contract_id, hero_id, reward)
signal party_starving(party_id, starving_days)
signal party_deserted(party_id, count)
signal building_completed(settlement_id, building_id, level)
signal chronicle_entry(entry)
signal notification(text, kind)

# Rebellions
signal rebellion_started(settlement_id)
signal rebellion_ended(settlement_id, result)

# Encounters and battles
signal encounter_started(event_id, attacker_id, defender_id)
signal encounter_ended(event_id, result)
signal battle_started(battle_id)
signal battle_ended(battle_id, result)
signal tactical_battle_requested(context)

# Sieges
signal siege_started(event_id, settlement_id, besieger_faction)
signal siege_progress(event_id, progress, state)
signal siege_assault_failed(event_id, settlement_id)
signal siege_ended(event_id, settlement_id, new_owner_clan, outcome)

# Raids
signal village_raid_started(village_id, raider_faction)
signal village_raided(village_id, raider_faction)
signal village_recovered(village_id)
signal raid_ended(event_id, village_id, loot_gained)

class_name CampaignPartyUpkeepModel
extends RefCounted
## Daily food and wage arithmetic for mobile parties.
##
## Wages are deliberately scaled down from raw troop wages so the default
## peacetime economy can sustain 108 lord retinues without instantly bankrupting
## every clan. The divisor is a balance knob, not a claim about real wages.

const WAGE_DIVISOR := 32.0


func food_need(party: CampaignMobileParty) -> float:
	if party == null:
		return 0.0
	var troops := float(party.troops.total_count())
	var prisoners := float(party.prisoners.total_count())
	return ceil(troops / 20.0) + floor(prisoners / 40.0)


func wage_bill(catalog: CampaignCatalog, party: CampaignMobileParty) -> int:
	if party == null:
		return 0
	var raw := 0.0
	for raw_entry in party.troops.entries:
		var entry: Dictionary = raw_entry
		var count := int(entry.get("count", 0))
		if count <= 0:
			continue
		var troop_id := StringName(String(entry.get("troop_type", "")))
		var troop := catalog.get_troop(troop_id) if catalog != null else null
		var base_wage := troop.base_wage if troop != null else 2
		raw += float(base_wage * count)
	return maxi(1, int(ceil(raw / WAGE_DIVISOR)))


func garrison_wage(garrison: int) -> int:
	return maxi(0, int(ceil(float(maxi(0, garrison)) / 40.0)))


func morale_delta(
	party: CampaignMobileParty,
	leader: CampaignHero,
	food_variety: int,
	starving: bool,
	unpaid: bool,
	in_friendly_settlement: bool
) -> float:
	var delta := 0.15
	if leader != null:
		delta += (float(int(leader.skills.get("leadership", 0))) - 20.0) * 0.03
	if food_variety >= 3:
		delta += 2.0
	if in_friendly_settlement:
		delta += 1.0
	if starving:
		delta -= 10.0
	if unpaid:
		delta -= 8.0
	if party != null and party.troop_count() > 220:
		delta -= 0.5
	return clampf(delta, -15.0, 5.0)


func desertion_count(party: CampaignMobileParty, morale: float, starving_days: int) -> int:
	if party == null or party.troops.total_count() <= 0:
		return 0
	# Only desert if morale is very low AND party has been unpaid/starving for a while.
	if morale >= 15.0 and starving_days < 5:
		return 0
	var severity := maxf(1.0, 15.0 - morale)
	if starving_days >= 5:
		severity += float(starving_days - 4) * 1.5
	var rate := clampf(0.005 + severity * 0.0015, 0.01, 0.03)
	return maxi(1, int(round(float(party.troops.total_count()) * rate)))


func healing_per_day(in_friendly_settlement: bool, has_medicine: bool) -> int:
	var healing := 3 if in_friendly_settlement else 1
	if has_medicine:
		healing += 1
	return healing

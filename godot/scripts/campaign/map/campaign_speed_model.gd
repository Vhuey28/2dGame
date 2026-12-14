class_name CampaignSpeedModel
extends RefCounted
## Explains party map speed from troops, cargo, terrain, and leadership.
##
## Base speed is map units per game hour. The movement behavior caches the
## result on the party and recomputes it when an order is issued and once per
## game hour, which keeps the explanation available without paying its cost
## every frame.

const BASE_SPEED := 20.0
const MIN_SPEED := 2.0

var terrain: CampaignTerrain


func _init(p_terrain: CampaignTerrain = null) -> void:
	terrain = p_terrain


func calculate(party: CampaignMobileParty, campaign: Campaign = null) -> CampaignExplainedNumber:
	var number := CampaignExplainedNumber.new(BASE_SPEED)
	if party == null:
		return number
	var healthy := maxi(1, party.troops.healthy_count())
	if party.troops.mounted_ratio() > 0.5:
		number.add(0.6, "Mounted company")

	var troop_penalty := 0.3 * clampf(float(healthy - 20) / 280.0, 0.0, 1.0)
	number.add_factor(-troop_penalty, "Troops (%d)" % party.troops.total_count())

	var capacity := 50.0 + float(healthy) * 2.0
	var cargo := party.cargo_weight()
	var cargo_penalty := 0.0
	if cargo > capacity:
		cargo_penalty = 0.3 * clampf((cargo - capacity) / maxf(1.0, capacity), 0.0, 1.0)
	number.add_factor(-cargo_penalty, "Cargo (%.0f/%.0f)" % [cargo, capacity])

	if terrain != null:
		var terrain_factor := terrain.speed_factor_at(party.position)
		number.add_factor(terrain_factor - 1.0, "Terrain: %s" % terrain.terrain_name_at(party.position))

	var wounded_ratio := party.troops.wounded_ratio()
	if wounded_ratio > 0.0:
		number.add_factor(-0.15 * wounded_ratio, "Wounded (%d)" % party.troops.wounded_count())

	var prisoners := party.prisoners.total_count()
	if prisoners > 0:
		var prisoner_penalty := 0.12 * clampf(float(prisoners) / float(maxi(1, party.troops.total_count())), 0.0, 1.0)
		number.add_factor(-prisoner_penalty, "Prisoners (%d)" % prisoners)

	if party.morale < 30.0:
		number.add_factor(-0.2 * clampf((30.0 - party.morale) / 30.0, 0.0, 1.0), "Low morale")

	if campaign != null and party.leader_hero_id != &"":
		var leader := campaign.get_hero(party.leader_hero_id)
		if leader != null:
			var scouting := float(leader.skills.get("scouting", 0)) / 1000.0
			if scouting > 0.0:
				number.add_factor(minf(0.08, scouting), "Scouting")
	return number


func speed_of(party: CampaignMobileParty, campaign: Campaign = null) -> float:
	var number := calculate(party, campaign)
	return maxf(MIN_SPEED, number.result())

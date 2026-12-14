class_name CampaignBackgroundCohort
extends RefCounted
## Aggregate background people. These are not individual records.

var id: StringName = &""
var settlement_id: StringName = &""
var sex: String = "MIXED"
var age_band: String = "ADULT"
var occupation: String = "LABORER"
var count: int = 0
var wealth: float = 5.0
var food_security: float = 0.7
var health: float = 0.9
var loyalty: float = 0.5
var birth_rate: float = 0.0
var death_rate: float = 0.0
var migration_rate: float = 0.0


func _init(p_id: StringName = &"", p_settlement_id: StringName = &"") -> void:
	id = p_id
	settlement_id = p_settlement_id


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"settlement_id": String(settlement_id),
		"sex": sex,
		"age_band": age_band,
		"occupation": occupation,
		"count": count,
		"wealth": wealth,
		"food_security": food_security,
		"health": health,
		"loyalty": loyalty,
		"birth_rate": birth_rate,
		"death_rate": death_rate,
		"migration_rate": migration_rate,
	}


static func from_dict(data: Dictionary) -> CampaignBackgroundCohort:
	var cohort := CampaignBackgroundCohort.new(
		StringName(String(data.get("id", ""))),
		StringName(String(data.get("settlement_id", "")))
	)
	cohort.sex = String(data.get("sex", "MIXED"))
	cohort.age_band = String(data.get("age_band", "ADULT"))
	cohort.occupation = String(data.get("occupation", "LABORER"))
	cohort.count = int(data.get("count", 0))
	cohort.wealth = float(data.get("wealth", 5.0))
	cohort.food_security = float(data.get("food_security", 0.7))
	cohort.health = float(data.get("health", 0.9))
	cohort.loyalty = float(data.get("loyalty", 0.5))
	cohort.birth_rate = float(data.get("birth_rate", 0.0))
	cohort.death_rate = float(data.get("death_rate", 0.0))
	cohort.migration_rate = float(data.get("migration_rate", 0.0))
	return cohort

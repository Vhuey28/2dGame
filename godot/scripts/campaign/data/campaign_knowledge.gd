class_name CampaignKnowledge
extends RefCounted
## A hero's knowledge entry - their subjective belief about a fact.
##
## Knowledge != Fact. A hero may know a distorted version of a fact,
## or may not know it at all. Knowledge has confidence and source.

var fact_id: StringName = &""
var confidence: float = 0.5           # 0.0 = certain false, 1.0 = certain true
var source: StringName = &""          # How they learned: "observation", "conversation", "rumor", "investigation"
var learned_day: int = 0
var last_updated_day: int = 0
var distortion: Dictionary = {}       # Distorted values: predicate -> distorted_value


func _init(p_fact_id: StringName = &"", p_confidence: float = 0.5, p_source: StringName = &"") -> void:
	fact_id = p_fact_id
	confidence = clampf(p_confidence, 0.0, 1.0)
	source = p_source
	learned_day = 0
	last_updated_day = 0


func get_value(fact: CampaignFact, key: String) -> Variant:
	# Returns distorted value if exists, else fact's true value
	if distortion.has(key):
		return distortion[key]
	return fact.value


func update_confidence(delta: float) -> void:
	confidence = clampf(confidence + delta, 0.0, 1.0)


func apply_distortion(key: String, value: Variant) -> void:
	distortion[key] = value


func to_dict() -> Dictionary:
	return {
		"fact_id": String(fact_id),
		"confidence": confidence,
		"source": String(source),
		"learned_day": learned_day,
		"last_updated_day": last_updated_day,
		"distortion": distortion.duplicate(true),
	}


static func from_dict(data: Dictionary) -> CampaignKnowledge:
	var k := CampaignKnowledge.new(
		StringName(String(data.get("fact_id", ""))),
		float(data.get("confidence", 0.5)),
		StringName(String(data.get("source", "")))
	)
	k.learned_day = int(data.get("learned_day", 0))
	k.last_updated_day = int(data.get("last_updated_day", 0))
	var raw_dist: Variant = data.get("distortion", {})
	if raw_dist is Dictionary:
		k.distortion = (raw_dist as Dictionary).duplicate(true)
	return k
class_name CampaignFact
extends RefCounted
## A single piece of information about the world.
##
## Facts are created by events, observations, conversations, and rumors.
## Each fact has a subject, predicate, value, and metadata.

var id: StringName = &""
var subject_id: StringName = &""        # Hero, settlement, clan, kingdom, etc.
var predicate: String = ""              # "is_lord_of", "has_trait", "at_war_with", "pregnant", "knows_secret"
var value: Variant = null               # The object/value of the fact
var source: StringName = &""            # Who created this fact (hero_id, or "system")
var created_day: int = 0
var secrecy: int = 0                    # 0 = public, 1 = known to faction, 2 = known to clan, 3 = secret
var importance: int = 5                 # 1-10, how significant for gameplay
var tags: Array = []                    # Optional tags for querying: ["war", "marriage", "secret", "crime"]
var expires_day: int = -1               # -1 = never expires


func _init(p_id: StringName = &"", p_subject: StringName = &"", p_predicate: String = "", p_value: Variant = null) -> void:
	id = p_id
	subject_id = p_subject
	predicate = p_predicate
	value = p_value


func matches_query(subject: StringName = &"", pred: String = "", val: Variant = null) -> bool:
	if subject != &"" and subject_id != subject:
		return false
	if pred != "" and predicate != pred:
		return false
	if val != null and value != val:
		return false
	return true


func is_expired(current_day: int) -> bool:
	return expires_day >= 0 and current_day > expires_day


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"subject_id": String(subject_id),
		"predicate": predicate,
		"value": value,
		"source": String(source),
		"created_day": created_day,
		"secrecy": secrecy,
		"importance": importance,
		"tags": tags.duplicate(),
		"expires_day": expires_day,
	}


static func from_dict(data: Dictionary) -> CampaignFact:
	var fact := CampaignFact.new(
		StringName(String(data.get("id", ""))),
		StringName(String(data.get("subject_id", ""))),
		data.get("predicate", ""),
		data.get("value")
	)
	fact.source = StringName(String(data.get("source", "")))
	fact.created_day = int(data.get("created_day", 0))
	fact.secrecy = int(data.get("secrecy", 0))
	fact.importance = int(data.get("importance", 5))
	fact.tags = (data.get("tags", []) as Array).duplicate()
	fact.expires_day = int(data.get("expires_day", -1))
	return fact


func display_text(campaign: Campaign = null) -> String:
	# Human-readable version for UI/debug
	match predicate:
		"is_lord_of":
			return "%s is lord of %s" % [subject_id, value]
		"has_trait":
			return "%s has trait %s" % [subject_id, value]
		"at_war_with":
			return "%s is at war with %s" % [subject_id, value]
		"pregnant":
			return "%s is pregnant" % subject_id
		"knows_secret":
			return "%s knows secret about %s" % [subject_id, value]
		"is_parent_of":
			return "%s is parent of %s" % [subject_id, value]
		"is_spouse_of":
			return "%s is married to %s" % [subject_id, value]
		"is_child_of":
			return "%s is child of %s" % [subject_id, value]
		"witnessed":
			return "%s witnessed %s" % [subject_id, value]
		"rumor":
			return "Rumor: %s %s %s" % [subject_id, predicate, value]
		_:
			return "%s %s %s" % [subject_id, predicate, value]
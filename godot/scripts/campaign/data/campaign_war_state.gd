class_name CampaignWarState
extends RefCounted
## One entry in the global war matrix.
##
## Factions are kingdoms or independent clans. The pair is stored sorted by ID
## so a lookup is order-independent. Bandits never get entries here: they are
## modelled as permanently hostile (§4.10).

const STATE_PEACE := "PEACE"
const STATE_WAR := "WAR"

var id: StringName = &""
var faction_a: StringName = &""
var faction_b: StringName = &""
var state: String = STATE_PEACE
var since_day: int = 0
var ended_day: int = -1
var war_score_a: float = 0.0
var war_score_b: float = 0.0
var war_fatigue_a: float = 0.0
var war_fatigue_b: float = 0.0
var casualties_a: int = 0
var casualties_b: int = 0
var fiefs_lost_a: int = 0
var fiefs_lost_b: int = 0
var raids_a: int = 0
var raids_b: int = 0
var peace_cooldown_until: int = -1
var tribute_from: StringName = &""
var tribute_to: StringName = &""
var tribute_gold_per_day: int = 0
var tribute_end_day: int = -1


func _init(p_faction_a: StringName = &"", p_faction_b: StringName = &"") -> void:
	faction_a = p_faction_a
	faction_b = p_faction_b
	id = make_id(p_faction_a, p_faction_b)


static func make_id(p_faction_a: StringName, p_faction_b: StringName) -> StringName:
	var a := String(p_faction_a)
	var b := String(p_faction_b)
	if a > b:
		var swap := a
		a = b
		b = swap
	return StringName("%s|%s" % [a, b])


func is_at_war() -> bool:
	return state == STATE_WAR


func is_in_peace_cooldown(day_index: int = -1) -> bool:
	if day_index < 0:
		day_index = 0
	return peace_cooldown_until >= day_index and peace_cooldown_until > -1


func can_declare_war(day_index: int = -1) -> bool:
	if day_index < 0:
		day_index = 0
	if is_at_war():
		return false
	return not is_in_peace_cooldown(day_index)


func opponent_of(faction: StringName) -> StringName:
	if faction == faction_a:
		return faction_b
	if faction == faction_b:
		return faction_a
	return &""


func score_for(faction: StringName) -> float:
	if faction == faction_a:
		return war_score_a - war_score_b
	if faction == faction_b:
		return war_score_b - war_score_a
	return 0.0


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"faction_a": String(faction_a),
		"faction_b": String(faction_b),
		"state": state,
		"since_day": since_day,
		"ended_day": ended_day,
		"war_score_a": war_score_a,
		"war_score_b": war_score_b,
		"war_fatigue_a": war_fatigue_a,
		"war_fatigue_b": war_fatigue_b,
		"casualties_a": casualties_a,
		"casualties_b": casualties_b,
		"fiefs_lost_a": fiefs_lost_a,
		"fiefs_lost_b": fiefs_lost_b,
		"raids_a": raids_a,
		"raids_b": raids_b,
		"peace_cooldown_until": peace_cooldown_until,
		"tribute_from": String(tribute_from),
		"tribute_to": String(tribute_to),
		"tribute_gold_per_day": tribute_gold_per_day,
		"tribute_end_day": tribute_end_day,
	}


static func from_dict(data: Dictionary) -> CampaignWarState:
	var war := CampaignWarState.new(
		StringName(String(data.get("faction_a", ""))),
		StringName(String(data.get("faction_b", "")))
	)
	var stored_id := String(data.get("id", ""))
	if not stored_id.is_empty():
		war.id = StringName(stored_id)
	war.state = String(data.get("state", STATE_PEACE))
	war.since_day = int(data.get("since_day", 0))
	war.ended_day = int(data.get("ended_day", -1))
	war.war_score_a = float(data.get("war_score_a", 0.0))
	war.war_score_b = float(data.get("war_score_b", 0.0))
	war.war_fatigue_a = float(data.get("war_fatigue_a", 0.0))
	war.war_fatigue_b = float(data.get("war_fatigue_b", 0.0))
	war.casualties_a = int(data.get("casualties_a", 0))
	war.casualties_b = int(data.get("casualties_b", 0))
	war.fiefs_lost_a = int(data.get("fiefs_lost_a", 0))
	war.fiefs_lost_b = int(data.get("fiefs_lost_b", 0))
	war.raids_a = int(data.get("raids_a", 0))
	war.raids_b = int(data.get("raids_b", 0))
	war.peace_cooldown_until = int(data.get("peace_cooldown_until", -1))
	war.tribute_from = StringName(String(data.get("tribute_from", "")))
	war.tribute_to = StringName(String(data.get("tribute_to", "")))
	war.tribute_gold_per_day = int(data.get("tribute_gold_per_day", 0))
	war.tribute_end_day = int(data.get("tribute_end_day", -1))
	return war

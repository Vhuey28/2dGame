class_name CampaignArmy
extends RefCounted
## A temporary coalition of lord parties gathered under one leader.
##
## Armies are recruited from a kingdom's clans, gather at a rally point, and
## disperse when their cohesion reaches zero or their objective is complete.
## The member parties keep their own rosters; the army only tracks membership
## and the shared objective.

const STATE_GATHERING := "GATHERING"
const STATE_MOVING := "MOVING"
const STATE_BESIEGING := "BESIEGING"
const STATE_DEFENDING := "DEFENDING"
const STATE_DISPERSING := "DISPERSING"

const OBJECTIVE_NONE := ""
const OBJECTIVE_SETTLEMENT := "SETTLEMENT"
const OBJECTIVE_PARTY := "PARTY"

var id: StringName = &""
var name: String = ""
var kingdom: StringName = &""
var leader_party: StringName = &""
var member_parties: Array = []
var cohesion: float = 100.0
var gathering_point: Vector2 = Vector2.ZERO
var state: String = STATE_GATHERING
var objective: StringName = &""
var objective_kind: String = OBJECTIVE_NONE
var created_day: int = 0


func _init(p_id: StringName = &"", p_name: String = "") -> void:
	id = p_id
	name = p_name


func is_active() -> bool:
	return state != STATE_DISPERSING


func member_count() -> int:
	return member_parties.size()


func total_strength(campaign: Campaign) -> float:
	var total := 0.0
	for raw_member_id in member_parties:
		var member := campaign.get_party(StringName(String(raw_member_id)))
		if member != null:
			total += member.troops.strength()
	return total


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"name": name,
		"kingdom": String(kingdom),
		"leader_party": String(leader_party),
		"member_parties": member_parties.duplicate(),
		"cohesion": cohesion,
		"gathering_point": {"x": gathering_point.x, "y": gathering_point.y},
		"state": state,
		"objective": String(objective),
		"objective_kind": objective_kind,
		"created_day": created_day,
	}


static func from_dict(data: Dictionary) -> CampaignArmy:
	var army := CampaignArmy.new(
		StringName(String(data.get("id", ""))),
		String(data.get("name", ""))
	)
	army.kingdom = StringName(String(data.get("kingdom", "")))
	army.leader_party = StringName(String(data.get("leader_party", "")))
	var raw_members: Variant = data.get("member_parties", [])
	army.member_parties = (raw_members as Array).duplicate() if raw_members is Array else []
	army.cohesion = float(data.get("cohesion", 100.0))
	var raw_point: Variant = data.get("gathering_point", {})
	if raw_point is Dictionary:
		army.gathering_point = Vector2(
			float((raw_point as Dictionary).get("x", 0.0)),
			float((raw_point as Dictionary).get("y", 0.0))
		)
	army.state = String(data.get("state", STATE_GATHERING))
	army.objective = StringName(String(data.get("objective", "")))
	army.objective_kind = String(data.get("objective_kind", OBJECTIVE_NONE))
	army.created_day = int(data.get("created_day", 0))
	return army

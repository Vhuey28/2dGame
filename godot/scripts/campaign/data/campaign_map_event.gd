class_name CampaignMapEvent
extends RefCounted
## Represents an ongoing encounter on the campaign map.
##
## Multiple parties can join an event. The event resolves when one side
## is destroyed, flees, or a peace is negotiated.

const STATE_DETECTED := "DETECTED"
const STATE_JOINING := "JOINING"
const STATE_BATTLE := "BATTLE"
const STATE_RESOLVING := "RESOLVING"
const STATE_ENDED := "ENDED"

const TYPE_ENCOUNTER := "ENCOUNTER"
const TYPE_SIEGE := "SIEGE"
const TYPE_RAID := "RAID"
const TYPE_BANDIT_AMBUSH := "BANDIT_AMBUSH"

var id: StringName = &""
var event_type: String = TYPE_ENCOUNTER
var state: String = STATE_DETECTED
var location: Vector2 = Vector2.ZERO
var radius: float = 100.0

var attacker_parties: Array = []   # [party_id]
var defender_parties: Array = []   # [party_id]
var spectator_parties: Array = []  # [party_id]

var attacker_faction: StringName = &""
var defender_faction: StringName = &""

var created_day: int = 0
var created_hour: int = 0
var ended_day: int = 0
var battle_result: Dictionary = {}
var joined_parties: Dictionary = {}  # party_id -> "attacker"|"defender"|"spectator"

var can_player_join: bool = true
var player_invited: bool = false


func _init(p_id: StringName = &"", p_type: String = TYPE_ENCOUNTER, p_location: Vector2 = Vector2.ZERO) -> void:
	id = p_id
	event_type = p_type
	location = p_location
	created_day = 0
	created_hour = 0


func add_attacker(party_id: StringName) -> void:
	if not attacker_parties.has(party_id):
		attacker_parties.append(party_id)
		joined_parties[String(party_id)] = "attacker"


func add_defender(party_id: StringName) -> void:
	if not defender_parties.has(party_id):
		defender_parties.append(party_id)
		joined_parties[String(party_id)] = "defender"


func add_spectator(party_id: StringName) -> void:
	if not spectator_parties.has(party_id):
		spectator_parties.append(party_id)
		joined_parties[String(party_id)] = "spectator"


func remove_party(party_id: StringName) -> void:
	attacker_parties.erase(party_id)
	defender_parties.erase(party_id)
	spectator_parties.erase(party_id)
	joined_parties.erase(String(party_id))


func get_side(party_id: StringName) -> String:
	return joined_parties.get(String(party_id), "")


func is_active() -> bool:
	return state != STATE_ENDED


func get_all_parties() -> Array:
	var all := []
	all.append_array(attacker_parties)
	all.append_array(defender_parties)
	all.append_array(spectator_parties)
	return all


func get_attacker_strength(campaign: Campaign) -> float:
	var total := 0.0
	for party_id in attacker_parties:
		var party := campaign.get_party(party_id)
		if party != null:
			total += party.troops.strength()
	return total


func get_defender_strength(campaign: Campaign) -> float:
	var total := 0.0
	for party_id in defender_parties:
		var party := campaign.get_party(party_id)
		if party != null:
			total += party.troops.strength()
	return total


func get_strength_ratio(campaign: Campaign) -> float:
	var atk := get_attacker_strength(campaign)
	var def := get_defender_strength(campaign)
	if def <= 0.0:
		return 999.0
	return atk / def


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"event_type": event_type,
		"state": state,
		"location": {"x": location.x, "y": location.y},
		"radius": radius,
		"attacker_parties": _string_array(attacker_parties),
		"defender_parties": _string_array(defender_parties),
		"spectator_parties": _string_array(spectator_parties),
		"attacker_faction": String(attacker_faction),
		"defender_faction": String(defender_faction),
		"created_day": created_day,
		"created_hour": created_hour,
		"ended_day": ended_day,
		"battle_result": battle_result,
		"joined_parties": joined_parties,
		"can_player_join": can_player_join,
		"player_invited": player_invited,
	}


static func from_dict(data: Dictionary, campaign: Campaign = null) -> CampaignMapEvent:
	var event := CampaignMapEvent.new()
	event.id = StringName(String(data.get("id", "")))
	event.event_type = data.get("event_type", TYPE_ENCOUNTER)
	event.state = data.get("state", STATE_DETECTED)
	var loc: Dictionary = data.get("location", {})
	event.location = Vector2(float(loc.get("x", 0)), float(loc.get("y", 0)))
	event.radius = float(data.get("radius", 100.0))
	event.attacker_parties = _stringname_array(data.get("attacker_parties", []))
	event.defender_parties = _stringname_array(data.get("defender_parties", []))
	event.spectator_parties = _stringname_array(data.get("spectator_parties", []))
	event.attacker_faction = StringName(String(data.get("attacker_faction", "")))
	event.defender_faction = StringName(String(data.get("defender_faction", "")))
	event.created_day = int(data.get("created_day", 0))
	event.created_hour = int(data.get("created_hour", 0))
	event.ended_day = int(data.get("ended_day", 0))
	event.battle_result = data.get("battle_result", {})
	event.joined_parties = data.get("joined_parties", {})
	event.can_player_join = bool(data.get("can_player_join", true))
	event.player_invited = bool(data.get("player_invited", false))
	return event


static func _string_array(arr: Array) -> Array:
	var result: Array = []
	for p in arr:
		result.append(String(p))
	return result


static func _stringname_array(arr: Array) -> Array:
	var result: Array = []
	for p in arr:
		result.append(StringName(String(p)))
	return result
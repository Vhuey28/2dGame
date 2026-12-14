class_name CampaignMobileParty
extends RefCounted
## The universal moving entity on the campaign map.

const KIND_LORD := "LORD"
const KIND_CARAVAN := "CARAVAN"
const KIND_VILLAGER := "VILLAGER"
const KIND_BANDIT := "BANDIT"
const KIND_GARRISON := "GARRISON"
const KIND_MILITIA := "MILITIA"
const KIND_PATROL := "PATROL"
const KIND_PLAYER := "PLAYER"
const KIND_MERCENARY := "MERCENARY"
const KIND_REBEL := "REBEL"

var id: StringName = &""
var name: String = ""
var party_kind: String = KIND_LORD
var owner_clan_id: StringName = &""
var leader_hero_id: StringName = &""
var home_settlement_id: StringName = &""
var kingdom_id: StringName = &""

var position: Vector2 = Vector2.ZERO
var target_position: Vector2 = Vector2.ZERO
var target_settlement_id: StringName = &""
var current_settlement_id: StringName = &""
var path: PackedVector2Array = PackedVector2Array()
var path_index: int = 0

var troops: CampaignTroopRoster
var prisoners: CampaignTroopRoster
var items: CampaignItemRoster

var gold: int = 0
var morale: float = 60.0
var speed: float = 5.0
var is_visible: bool = true
var is_active: bool = true
var ai_state: Dictionary = {}

## Army membership. `army` is empty when independent; `is_army_leader` marks the
## party that created and commands the army.
var army: StringName = &""
var is_army_leader: bool = false
var is_disbanding: bool = false
## Scripted parties (the player, event actors) skip autonomous decisions.
var ignore_ai: bool = false
var behavior_lock_until: int = 0
var map_event_id: StringName = &""


func _init(p_id: StringName = &"", p_name: String = "") -> void:
	id = p_id
	name = p_name
	troops = CampaignTroopRoster.new()
	prisoners = CampaignTroopRoster.new()
	items = CampaignItemRoster.new()


func is_moving() -> bool:
	return path_index < path.size() and path.size() > 0


func distance_to(world_position: Vector2) -> float:
	return position.distance_to(world_position)


func troop_count() -> int:
	return troops.total_count()


func healthy_count() -> int:
	return troops.healthy_count()


func cargo_weight() -> float:
	return items.total_weight()


func stop() -> void:
	path = PackedVector2Array()
	path_index = 0
	target_position = position
	target_settlement_id = &""


func arrive_at(settlement_id: StringName) -> void:
	path = PackedVector2Array()
	path_index = 0
	target_position = position
	current_settlement_id = settlement_id
	target_settlement_id = &""
	is_active = true


func to_dict() -> Dictionary:
	var path_data: Array = []
	for point in path:
		path_data.append({"x": point.x, "y": point.y})
	return {
		"id": String(id),
		"name": name,
		"party_kind": party_kind,
		"owner_clan_id": String(owner_clan_id),
		"leader_hero_id": String(leader_hero_id),
		"home_settlement_id": String(home_settlement_id),
		"kingdom_id": String(kingdom_id),
		"position": {"x": position.x, "y": position.y},
		"target_position": {"x": target_position.x, "y": target_position.y},
		"target_settlement_id": String(target_settlement_id),
		"current_settlement_id": String(current_settlement_id),
		"path": path_data,
		"path_index": path_index,
		"troops": troops.to_dict(),
		"prisoners": prisoners.to_dict(),
		"items": items.to_dict(),
		"gold": gold,
		"morale": morale,
		"speed": speed,
		"is_visible": is_visible,
		"is_active": is_active,
		"ai_state": ai_state.duplicate(true),
		"army": String(army),
		"is_army_leader": is_army_leader,
		"is_disbanding": is_disbanding,
		"ignore_ai": ignore_ai,
		"behavior_lock_until": behavior_lock_until,
		"map_event_id": String(map_event_id),
	}


static func from_dict(data: Dictionary) -> CampaignMobileParty:
	var party := CampaignMobileParty.new(
		StringName(String(data.get("id", ""))),
		String(data.get("name", ""))
	)
	party.party_kind = String(data.get("party_kind", KIND_LORD))
	party.owner_clan_id = StringName(String(data.get("owner_clan_id", "")))
	party.leader_hero_id = StringName(String(data.get("leader_hero_id", "")))
	party.home_settlement_id = StringName(String(data.get("home_settlement_id", "")))
	party.kingdom_id = StringName(String(data.get("kingdom_id", "")))
	var raw_position: Variant = data.get("position", {})
	if raw_position is Dictionary:
		party.position = Vector2(
			float((raw_position as Dictionary).get("x", 0.0)),
			float((raw_position as Dictionary).get("y", 0.0))
		)
	var raw_target: Variant = data.get("target_position", {})
	if raw_target is Dictionary:
		party.target_position = Vector2(
			float((raw_target as Dictionary).get("x", party.position.x)),
			float((raw_target as Dictionary).get("y", party.position.y))
		)
	party.target_settlement_id = StringName(String(data.get("target_settlement_id", "")))
	party.current_settlement_id = StringName(String(data.get("current_settlement_id", "")))
	var raw_path: Variant = data.get("path", [])
	if raw_path is Array:
		var points := PackedVector2Array()
		for raw_point in raw_path:
			if raw_point is Dictionary:
				points.append(Vector2(
					float((raw_point as Dictionary).get("x", 0.0)),
					float((raw_point as Dictionary).get("y", 0.0))
				))
		party.path = points
	party.path_index = int(data.get("path_index", 0))
	var raw_troops: Variant = data.get("troops", {})
	if raw_troops is Dictionary:
		party.troops = CampaignTroopRoster.from_dict(raw_troops)
	var raw_prisoners: Variant = data.get("prisoners", {})
	if raw_prisoners is Dictionary:
		party.prisoners = CampaignTroopRoster.from_dict(raw_prisoners)
	var raw_items: Variant = data.get("items", {})
	if raw_items is Dictionary:
		party.items = CampaignItemRoster.from_dict(raw_items)
	party.gold = int(data.get("gold", 0))
	party.morale = float(data.get("morale", 60.0))
	party.speed = float(data.get("speed", 5.0))
	party.is_visible = bool(data.get("is_visible", true))
	party.is_active = bool(data.get("is_active", true))
	var raw_ai: Variant = data.get("ai_state", {})
	party.ai_state = (raw_ai as Dictionary).duplicate(true) if raw_ai is Dictionary else {}
	party.army = StringName(String(data.get("army", "")))
	party.is_army_leader = bool(data.get("is_army_leader", false))
	party.is_disbanding = bool(data.get("is_disbanding", false))
	party.ignore_ai = bool(data.get("ignore_ai", false))
	party.behavior_lock_until = int(data.get("behavior_lock_until", 0))
	party.map_event_id = StringName(String(data.get("map_event_id", "")))
	return party

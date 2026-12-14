class_name CampaignSettlement
extends RefCounted

const KIND_TOWN := "TOWN"
const KIND_CASTLE := "CASTLE"
const KIND_VILLAGE := "VILLAGE"
const KIND_HIDEOUT := "HIDEOUT"

const STATE_NORMAL := "NORMAL"
const STATE_BEING_RAIDED := "BEING_RAIDED"
const STATE_LOOTED := "LOOTED"

var id: StringName = &""
var name: String = ""
var kind: String = KIND_VILLAGE
var culture: StringName = &""
var position: Vector2 = Vector2.ZERO
var owner_clan_id: StringName = &""
var kingdom_id: StringName = &""
var population: int = 0
var prosperity: float = 50.0
var loyalty: float = 50.0
var security: float = 50.0
var food_security: float = 0.7
var garrison: int = 0
var militia: int = 0
var background_cohort_ids: Array = []
var bound_settlement_ids: Array = []
var is_hideout: bool = false
var recruit_pool: Dictionary = {}
var recruit_pool_day: int = -1
var buildings: Dictionary = {}
var building_queue: Array = []
var building_progress: float = 0.0
var is_under_siege: bool = false
var is_raided: bool = false
var looted_until_day: int = -1
var notables: Array = []
var hearth: float = 50.0
var workshops: Dictionary = {}
var is_rebelling: bool = false
var state: String = STATE_NORMAL
var garrison_party: CampaignMobileParty = null


func _init(p_id: StringName = &"", p_name: String = "", p_kind: String = KIND_VILLAGE) -> void:
	id = p_id
	name = p_name
	kind = p_kind
	is_hideout = kind == KIND_HIDEOUT


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"name": name,
		"kind": kind,
		"culture": String(culture),
		"position": {"x": position.x, "y": position.y},
		"owner_clan_id": String(owner_clan_id),
		"kingdom_id": String(kingdom_id),
		"population": population,
		"prosperity": prosperity,
		"loyalty": loyalty,
		"security": security,
		"food_security": food_security,
		"garrison": garrison,
		"militia": militia,
		"background_cohort_ids": background_cohort_ids.duplicate(),
		"bound_settlement_ids": bound_settlement_ids.duplicate(),
		"is_hideout": is_hideout,
		"recruit_pool": recruit_pool.duplicate(true),
		"recruit_pool_day": recruit_pool_day,
		"buildings": buildings.duplicate(true),
		"building_queue": building_queue.duplicate(true),
		"building_progress": building_progress,
		"is_under_siege": is_under_siege,
		"is_raided": is_raided,
		"looted_until_day": looted_until_day,
		"notables": notables.duplicate(),
		"hearth": hearth,
		"workshops": workshops.duplicate(true),
		"is_rebelling": is_rebelling,
		"state": state,
	}


static func from_dict(data: Dictionary) -> CampaignSettlement:
	var settlement := CampaignSettlement.new(
		StringName(String(data.get("id", ""))),
		String(data.get("name", "")),
		String(data.get("kind", KIND_VILLAGE))
	)
	settlement.culture = StringName(String(data.get("culture", "")))
	var raw_pos: Variant = data.get("position", {})
	if raw_pos is Dictionary:
		settlement.position = Vector2(float((raw_pos as Dictionary).get("x", 0.0)), float((raw_pos as Dictionary).get("y", 0.0)))
	settlement.owner_clan_id = StringName(String(data.get("owner_clan_id", "")))
	settlement.kingdom_id = StringName(String(data.get("kingdom_id", "")))
	settlement.population = int(data.get("population", 0))
	settlement.prosperity = float(data.get("prosperity", 50.0))
	settlement.loyalty = float(data.get("loyalty", 50.0))
	settlement.security = float(data.get("security", 50.0))
	settlement.food_security = float(data.get("food_security", 0.7))
	settlement.garrison = int(data.get("garrison", 0))
	settlement.militia = int(data.get("militia", 0))
	var raw_cohorts: Variant = data.get("background_cohort_ids", [])
	settlement.background_cohort_ids = (raw_cohorts as Array).duplicate() if raw_cohorts is Array else []
	var raw_bound: Variant = data.get("bound_settlement_ids", [])
	settlement.bound_settlement_ids = (raw_bound as Array).duplicate() if raw_bound is Array else []
	settlement.is_hideout = bool(data.get("is_hideout", settlement.kind == KIND_HIDEOUT))
	var raw_recruits: Variant = data.get("recruit_pool", {})
	if raw_recruits is Dictionary:
		for key in raw_recruits:
			settlement.recruit_pool[String(key)] = int((raw_recruits as Dictionary)[key])
	settlement.recruit_pool_day = int(data.get("recruit_pool_day", -1))
	var raw_buildings: Variant = data.get("buildings", {})
	if raw_buildings is Dictionary:
		for key in raw_buildings:
			settlement.buildings[String(key)] = int((raw_buildings as Dictionary)[key])
	var raw_queue: Variant = data.get("building_queue", [])
	settlement.building_queue = (raw_queue as Array).duplicate() if raw_queue is Array else []
	settlement.building_progress = float(data.get("building_progress", 0.0))
	settlement.is_under_siege = bool(data.get("is_under_siege", false))
	settlement.is_raided = bool(data.get("is_raided", false))
	settlement.looted_until_day = int(data.get("looted_until_day", -1))
	var raw_notables: Variant = data.get("notables", [])
	settlement.notables = (raw_notables as Array).duplicate() if raw_notables is Array else []
	settlement.hearth = float(data.get("hearth", 50.0))
	var raw_workshops: Variant = data.get("workshops", {})
	if raw_workshops is Dictionary:
		for key in raw_workshops:
			settlement.workshops[String(key)] = (raw_workshops as Dictionary)[key]
	settlement.is_rebelling = bool(data.get("is_rebelling", false))
	settlement.state = String(data.get("state", STATE_NORMAL))
	return settlement

class_name CampaignHero
extends RefCounted
## A named person. All 1,000 named people use this record.

var id: StringName = &""
var name: String = ""
var culture: StringName = &""
var gender: String = "MALE"
var birth_day: int = 0
var is_alive: bool = true
var death_day: int = -1
var death_cause: String = ""

var clan_id: StringName = &""
var kingdom_id: StringName = &""
var settlement_id: StringName = &""
var father_id: StringName = &""
var mother_id: StringName = &""
var spouse_id: StringName = &""
var child_ids: Array = []

var is_lord: bool = false
var is_wanderer: bool = false
var is_notable: bool = false
var is_child: bool = false
var is_player: bool = false
var is_pregnant: bool = false
var pregnancy_day: int = -1
var occupation: String = "CITIZEN"
var title: String = ""

var traits: Dictionary = {
	"honor": 0, "mercy": 0, "valor": 0, "calculating": 0, "generosity": 0,
}
var skills: Dictionary = {
	"leadership": 0, "tactics": 0, "steward": 0, "trade": 0,
	"scouting": 0, "riding": 0, "combat": 0, "guile": 0, "lore": 0,
	"craft": 0, "survival": 0,
}
var gold: int = 0
var power: int = 0
var health: int = 100
var location_state: String = "IN_SETTLEMENT"
var party_id: StringName = &""
var captor: StringName = &""  # party or settlement holding this hero prisoner
var position: Vector2 = Vector2.ZERO
var known_fact_ids: Array = []
var goal: String = "Make a name for yourself"


func _init(p_id: StringName = &"", p_name: String = "") -> void:
	id = p_id
	name = p_name


func age_on(day: int) -> int:
	return maxi(0, int(floor(float(day - birth_day) / float(CampaignClock.DAYS_PER_YEAR))))


func display_name() -> String:
	if title.is_empty():
		return name
	return "%s, %s" % [name, title]


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"name": name,
		"culture": String(culture),
		"gender": gender,
		"birth_day": birth_day,
		"is_alive": is_alive,
		"death_day": death_day,
		"death_cause": death_cause,
		"clan_id": String(clan_id),
		"kingdom_id": String(kingdom_id),
		"settlement_id": String(settlement_id),
		"father_id": String(father_id),
		"mother_id": String(mother_id),
		"spouse_id": String(spouse_id),
		"child_ids": child_ids.duplicate(),
		"is_lord": is_lord,
		"is_wanderer": is_wanderer,
		"is_notable": is_notable,
		"is_child": is_child,
		"is_player": is_player,
		"is_pregnant": is_pregnant,
		"pregnancy_day": pregnancy_day,
		"occupation": occupation,
		"title": title,
		"traits": traits.duplicate(true),
		"skills": skills.duplicate(true),
		"gold": gold,
		"power": power,
		"health": health,
		"location_state": location_state,
		"party_id": String(party_id),
		"captor": String(captor),
		"known_fact_ids": known_fact_ids.duplicate(),
		"goal": goal,
		"position": {"x": position.x, "y": position.y},
	}


static func from_dict(data: Dictionary) -> CampaignHero:
	var hero := CampaignHero.new(
		StringName(String(data.get("id", ""))),
		String(data.get("name", ""))
	)
	hero.culture = StringName(String(data.get("culture", "")))
	hero.gender = String(data.get("gender", "MALE"))
	hero.birth_day = int(data.get("birth_day", 0))
	hero.is_alive = bool(data.get("is_alive", true))
	hero.death_day = int(data.get("death_day", -1))
	hero.death_cause = String(data.get("death_cause", ""))
	hero.clan_id = StringName(String(data.get("clan_id", "")))
	hero.kingdom_id = StringName(String(data.get("kingdom_id", "")))
	hero.settlement_id = StringName(String(data.get("settlement_id", "")))
	hero.father_id = StringName(String(data.get("father_id", "")))
	hero.mother_id = StringName(String(data.get("mother_id", "")))
	hero.spouse_id = StringName(String(data.get("spouse_id", "")))
	hero.child_ids = _array(data.get("child_ids", []))
	hero.is_lord = bool(data.get("is_lord", false))
	hero.is_wanderer = bool(data.get("is_wanderer", false))
	hero.is_notable = bool(data.get("is_notable", false))
	hero.is_child = bool(data.get("is_child", false))
	hero.is_player = bool(data.get("is_player", false))
	hero.is_pregnant = bool(data.get("is_pregnant", false))
	hero.pregnancy_day = int(data.get("pregnancy_day", -1))
	hero.occupation = String(data.get("occupation", "CITIZEN"))
	hero.title = String(data.get("title", ""))
	hero.traits = _dict(data.get("traits", hero.traits))
	hero.skills = _dict(data.get("skills", hero.skills))
	hero.gold = int(data.get("gold", 0))
	hero.power = int(data.get("power", 0))
	hero.health = int(data.get("health", 100))
	hero.location_state = String(data.get("location_state", "IN_SETTLEMENT"))
	hero.party_id = StringName(String(data.get("party_id", "")))
	hero.captor = StringName(String(data.get("captor", "")))
	hero.known_fact_ids = _array(data.get("known_fact_ids", []))
	hero.goal = String(data.get("goal", "Make a name for yourself"))
	var raw_pos: Variant = data.get("position", {})
	if raw_pos is Dictionary:
		hero.position = Vector2(float((raw_pos as Dictionary).get("x", 0.0)), float((raw_pos as Dictionary).get("y", 0.0)))
	return hero


static func _array(value: Variant) -> Array:
	if value is Array:
		return (value as Array).duplicate()
	return []


static func _dict(value: Variant) -> Dictionary:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	return {}
class_name CampaignWorld
extends RefCounted
## Deterministic campaign world for Chronicle Conquest (port of world/ in Java).
##
## The Java simulation is split across ~40 classes with households, workplaces,
## production recipes and per-person schedules. This port keeps the same
## strategic loop at campaign scale: realms, provinces, settlements, markets,
## roads, armies, caravans, people, diplomacy, wars, sieges and contracts.
## Population and economy are aggregated per settlement while named people
## (rulers, commanders, merchants, companions) stay individual.

const MINUTES_PER_HOUR := 60
const MINUTES_PER_DAY := 1440
const DAYS_PER_MONTH := 30
const MINUTES_PER_MONTH := MINUTES_PER_DAY * DAYS_PER_MONTH
const MINUTES_PER_YEAR := MINUTES_PER_MONTH * 12
const WORLD_MINUTES_PER_SECOND := 1.0

const GOODS := ["grain", "vegetables", "meat", "timber", "stone", "iron", "tools",
	"weapons", "armor", "cloth", "horses", "medicine"]
const PLAYER_CARGO_GOODS := ["grain", "vegetables"]
const GOOD_NAMES := {
	"grain": "Grain", "vegetables": "Vegetables", "meat": "Meat", "timber": "Timber",
	"stone": "Stone", "iron": "Iron Ore", "tools": "Tools", "weapons": "Weapons",
	"armor": "Armor", "cloth": "Cloth", "horses": "Horses", "medicine": "Medicine",
}
const GOOD_BASE := {
	"grain": 5, "vegetables": 8, "meat": 15, "timber": 3, "stone": 2, "iron": 4,
	"tools": 12, "weapons": 25, "armor": 35, "cloth": 10, "horses": 50, "medicine": 20,
}
const GOOD_PERISHABLE := {
	"grain": 14, "vegetables": 7, "meat": 3, "timber": 21, "stone": 0, "iron": 0,
	"tools": 0, "weapons": 0, "armor": 0, "cloth": 0, "horses": 0, "medicine": 0,
}

const TERRAIN_NAMES := ["Plains", "Forest", "Hills", "Mountains", "Water", "Marsh"]
const TERRAIN_PLAINS := 0
const TERRAIN_FOREST := 1
const TERRAIN_HILLS := 2
const TERRAIN_MOUNTAINS := 3
const TERRAIN_WATER := 4
const TERRAIN_MARSH := 5

const REALM_COLOURS := ["3f6f9e", "9e4f45", "6f8f4f", "8a5f9e", "9e8a45", "4f8f8a"]

const SETTLEMENT_TYPES := ["Village", "Town", "City", "Fort", "Capital"]
const ARMY_ORDERS := ["Muster", "Patrol", "Defend", "Attack", "Siege", "Reinforce"]
const CONTRACT_TYPES := ["Deliver Goods", "Deliver Message", "Escort Route", "Bounty",
	"Investigate", "Escort VIP", "Mediate"]

## Urban/rural workplaces. Yields and inputs are per worker per day; service
## workplaces produce coins, loyalty or security instead of a trade good.
const RECIPES := {
	"Farm": {"name": "Farm", "good": "grain", "yield": 0.6, "inputs": {}, "wage": 0.35},
	"Orchard": {"name": "Orchard", "good": "vegetables", "yield": 0.4, "inputs": {}, "wage": 0.35},
	"Pasture": {"name": "Pasture", "good": "meat", "yield": 0.3, "inputs": {}, "wage": 0.35},
	"Sawmill": {"name": "Sawmill", "good": "timber", "yield": 0.7, "inputs": {}, "wage": 0.35},
	"Quarry": {"name": "Quarry", "good": "stone", "yield": 0.8, "inputs": {}, "wage": 0.35},
	"Mine": {"name": "Mine", "good": "iron", "yield": 0.55, "inputs": {}, "wage": 0.35},
	"Smithy": {"name": "Smithy", "good": "tools", "yield": 0.4, "inputs": {"iron": 1.0}, "wage": 0.5},
	"Forge": {"name": "Forge", "good": "weapons", "yield": 0.18, "inputs": {"iron": 1.2, "timber": 0.5}, "wage": 0.5},
	"Armory": {"name": "Armoury", "good": "armor", "yield": 0.12, "inputs": {"iron": 1.0, "tools": 0.4}, "wage": 0.5},
	"Apothecary": {"name": "Apothecary", "good": "medicine", "yield": 0.2, "inputs": {"vegetables": 0.5}, "wage": 0.45},
	"Stable": {"name": "Stable", "good": "horses", "yield": 0.06, "inputs": {"grain": 2.0}, "wage": 0.35},
	"Tavern": {"name": "Tavern", "good": "coins", "yield": 2.2, "inputs": {"grain": 1.0, "meat": 0.3}, "wage": 0.4},
	"Temple": {"name": "Temple", "good": "loyalty", "yield": 0.8, "inputs": {}, "wage": 0.3},
	"Market": {"name": "Market", "good": "coins", "yield": 1.5, "inputs": {}, "wage": 0.4},
	"Barracks": {"name": "Barracks", "good": "security", "yield": 0.7, "inputs": {"weapons": 0.05}, "wage": 0.4},
}

const EMPLOYMENT_NAMES := {
	"Farm": "Farmer", "Orchard": "Orcharder", "Pasture": "Herder", "Sawmill": "Sawyer",
	"Quarry": "Quarrier", "Mine": "Miner", "Smithy": "Smith", "Forge": "Weaponsmith",
	"Armory": "Armourer", "Apothecary": "Apothecary", "Stable": "Ostler",
	"Tavern": "Innkeeper", "Temple": "Temple Keeper", "Market": "Market Trader",
	"Barracks": "Garrison Soldier",
}

const MALE_NAMES := ["Aldric", "Bran", "Cedric", "Dain", "Edric", "Fen", "Gareth", "Harlan",
	"Ivo", "Jorun", "Kael", "Lorne", "Merek", "Niall", "Osric", "Perrin", "Quill", "Roderic",
	"Soren", "Tavish", "Ulric", "Vane", "Wystan", "Yorick"]
const FEMALE_NAMES := ["Ada", "Brienne", "Caelia", "Dara", "Elara", "Fiona", "Gilda", "Hanna",
	"Ilsa", "Jora", "Kara", "Lena", "Mira", "Nessa", "Orla", "Petra", "Quenna", "Rhea",
	"Sable", "Tamsin", "Ulla", "Vesna", "Wren", "Yara"]
const FAMILY_NAMES := ["Ashford", "Blackthorn", "Carrow", "Dunwall", "Eastmere", "Fenwick",
	"Greymark", "Hollow", "Ironside", "Jasper", "Kestrel", "Larkspur", "Moorland", "Northgate",
	"Oakheart", "Pell", "Quarry", "Redfern", "Stonebridge", "Thorn", "Underhill", "Vale",
	"Westbrook", "Yarrow"]

const COMPANION_ROLES := ["WARRIOR", "MAGE", "ROGUE", "CLERIC", "RANGER", "ADVENTURER"]
const COMPANION_TRAITS := ["Loyal", "Ambitious", "Grim", "Cheerful", "Pious", "Reckless", "Cautious"]

var seed: int = 12345
var minute: int = 0
var rng := RandomNumberGenerator.new()
var id_counter: int = 0

var realms: Dictionary = {}       # id -> realm dictionary
var provinces: Dictionary = {}    # id -> province dictionary
var settlements: Dictionary = {}  # id -> settlement dictionary
var roads: Array = []             # {a, b, distance, danger, blocked}
var armies: Dictionary = {}       # id -> army dictionary
var caravans: Dictionary = {}     # id -> caravan dictionary
var people: Dictionary = {}       # id -> person dictionary
var households: Dictionary = {}   # id -> household dictionary
var workplaces: Dictionary = {}   # id -> workplace dictionary
var wars: Dictionary = {}         # id -> war dictionary
var sieges: Dictionary = {}       # id -> siege dictionary
var contracts: Dictionary = {}    # id -> contract dictionary
var player: Dictionary = {}       # player state
var events: Array = []            # {minute, type, text}
var messages: Array = []          # {type, text, ttl}
var terrain: Array = []           # row-major int grid
var terrain_cols: int = 48
var terrain_rows: int = 30
var bounds := Rect2(0, 0, 1040, 640)
var last_event_id: int = 0
var next_event_minute: int = 0

var _accumulator: float = 0.0
var _last_hour: int = 0
var _last_day: int = 0
var _last_month: int = 0
var _road_adjacency: Dictionary = {}


func _init(p_seed: int = 12345) -> void:
	seed = p_seed
	rng.seed = p_seed
	generate()


# ===========================================================================
#  IDS / RNG
# ===========================================================================

func next_id() -> int:
	id_counter += 1
	return id_counter


func _ri(low: int, high: int) -> int:
	return rng.randi_range(low, high)


func _rf() -> float:
	return rng.randf()


func _pick(items: Array) -> Variant:
	return items[_ri(0, items.size() - 1)]


func _clamp01(v: float) -> float:
	return clampf(v, 0.0, 1.0)


# ===========================================================================
#  GENERATION
# ===========================================================================

func generate() -> void:
	_generate_terrain()
	_generate_geography()
	_generate_markets()
	_generate_people()
	_generate_armies()
	_generate_caravans()
	_generate_diplomacy()
	_generate_contracts()
	_create_player()
	_generate_households()
	_generate_workplaces()
	_rebuild_roads()
	next_event_minute = MINUTES_PER_DAY * _ri(4, 8)
	_add_event("chronicle", "The chronicle opens in the Kingdom of Arden.")
	_add_event("chronicle", "Tensions rise along the border with Balor.")
 

func _generate_terrain() -> void:
	terrain.clear()
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 0.055
	noise.fractal_octaves = 3
	for row in range(terrain_rows):
		for col in range(terrain_cols):
			var nx := float(col) / float(terrain_cols - 1)
			var ny := float(row) / float(terrain_rows - 1)
			var edge := minf(minf(nx, 1.0 - nx), minf(ny, 1.0 - ny))
			var n := noise.get_noise_2d(float(col) * 0.9, float(row) * 0.9)
			terrain.append(_terrain_for_sample(n, edge))


func _terrain_for_sample(noise_value: float, edge: float) -> int:
	if edge < 0.045:
		return TERRAIN_WATER
	if noise_value > 0.47:
		return TERRAIN_MOUNTAINS
	if noise_value > 0.30:
		return TERRAIN_HILLS
	# Check the narrower marsh threshold first; otherwise every marsh sample is
	# consumed by the broader forest condition below it.
	if noise_value < -0.46:
		return TERRAIN_MARSH
	if noise_value < -0.34:
		return TERRAIN_FOREST
	return TERRAIN_PLAINS


func _generate_geography() -> void:
	var arden := _new_realm("Kingdom of Arden", "Arden", Color("3f6f9e"))
	var balor := _new_realm("Kingdom of Balor", "Balor", Color("9e4f45"))
	var arden_p := _new_province("Arden Heartland", TERRAIN_PLAINS, arden["id"])
	var border_p := _new_province("Border Hills", TERRAIN_HILLS, arden["id"])
	var balor_p := _new_province("Balor March", TERRAIN_FOREST, balor["id"])
	arden["province_ids"] = [arden_p["id"], border_p["id"]]
	balor["province_ids"] = [balor_p["id"]]

	var specs := [
		{"name": "Arden Vale", "realm": arden["id"], "province": arden_p["id"], "x": 150.0, "y": 150.0, "type": "Capital"},
		{"name": "Eastwatch", "realm": arden["id"], "province": border_p["id"], "x": 470.0, "y": 320.0, "type": "Fort"},
		{"name": "Northhold", "realm": arden["id"], "province": arden_p["id"], "x": 180.0, "y": 520.0, "type": "Town"},
		{"name": "Balor's Rest", "realm": balor["id"], "province": balor_p["id"], "x": 900.0, "y": 140.0, "type": "Capital"},
		{"name": "Southford", "realm": balor["id"], "province": balor_p["id"], "x": 720.0, "y": 360.0, "type": "Town"},
		{"name": "Westwatch", "realm": balor["id"], "province": balor_p["id"], "x": 880.0, "y": 540.0, "type": "Fort"},
	]
	for spec in specs:
		var s := _new_settlement(spec)
		provinces[spec["province"]]["settlement_ids"].append(s["id"])
		if s["type"] == "Capital":
			realms[spec["realm"]]["capital_settlement_id"] = s["id"]
		if realms[spec["realm"]]["ruler_person_id"] == 0:
			realms[spec["realm"]]["ruler_person_id"] = _ri(1, 9000)
		realms[spec["realm"]]["settlement_ids"].append(s["id"])

	# Road network mirrors the Java vertical slice, plus a few strategic links.
	_add_road(_settlement_by_name("Arden Vale"), _settlement_by_name("Eastwatch"))
	_add_road(_settlement_by_name("Eastwatch"), _settlement_by_name("Northhold"))
	_add_road(_settlement_by_name("Arden Vale"), _settlement_by_name("Northhold"))
	_add_road(_settlement_by_name("Balor's Rest"), _settlement_by_name("Southford"))
	_add_road(_settlement_by_name("Southford"), _settlement_by_name("Westwatch"))
	_add_road(_settlement_by_name("Balor's Rest"), _settlement_by_name("Westwatch"))
	_add_road(_settlement_by_name("Eastwatch"), _settlement_by_name("Balor's Rest"))
	_add_road(_settlement_by_name("Northhold"), _settlement_by_name("Southford"))


func _new_realm(name: String, short_name: String, colour: Color) -> Dictionary:
	var realm := {
		"id": next_id(),
		"name": name,
		"short_name": short_name,
		"colour": colour,
		"treasury": 10000,
		"ruler_person_id": 0,
		"capital_settlement_id": 0,
		"province_ids": [],
		"settlement_ids": [],
		"stability": 0.72,
		"legitimacy": 0.78,
		"war_exhaustion": 0.0,
		"laws": {"taxation": 1, "levy": 1, "justice": 1, "trade": 1},
		"strategy": "Consolidate",
		"strategy_target_id": 0,
		"strategy_reason": "Secure the heartland",
		"ai_cooldown": _ri(6, 24),
		"reputation": 0,
		"player_role": "None",
	}
	realms[realm["id"]] = realm
	return realm


func _new_province(name: String, terrain_type: int, realm_id: int) -> Dictionary:
	var province := {
		"id": next_id(),
		"name": name,
		"terrain": terrain_type,
		"realm_id": realm_id,
		"settlement_ids": [],
		"neighbor_ids": [],
	}
	provinces[province["id"]] = province
	return province


func _new_settlement(spec: Dictionary) -> Dictionary:
	var population := 0
	match String(spec["type"]):
		"Capital": population = _ri(70, 95)
		"City": population = _ri(55, 75)
		"Town": population = _ri(38, 55)
		"Fort": population = _ri(28, 40)
		_: population = _ri(18, 30)
	var settlement := {
		"id": next_id(),
		"name": spec["name"],
		"realm_id": spec["realm"],
		"province_id": spec["province"],
		"x": spec["x"],
		"y": spec["y"],
		"type": spec["type"],
		"population": population,
		"households": maxi(4, population / 4),
		"treasury": _ri(300, 900),
		"security": _rf_range(0.55, 0.85),
		"sanitation": _rf_range(0.45, 0.78),
		"prosperity": _rf_range(0.48, 0.75),
		"unrest": _rf_range(0.08, 0.24),
		"loyalty": _rf_range(0.55, 0.82),
		"food_security": _rf_range(0.6, 0.85),
		"stockpile": {},
		"prices": {},
		"garrison": _ri(18, 48),
		"fortification": _ri(1, 3) if String(spec["type"]) in ["Fort", "Capital"] else 0,
		"market_wealth": _ri(400, 1200),
		"last_clearing": {},
		"buildings": [],
		"notice_board": [],
		"grain_price": 5,
		"vegetable_price": 8,
	}
	for good in GOODS:
		settlement["stockpile"][good] = 0
		settlement["prices"][good] = int(GOOD_BASE[good])
	settlements[settlement["id"]] = settlement
	return settlement


func _rf_range(low: float, high: float) -> float:
	return low + _rf() * (high - low)


func _settlement_by_name(name: String) -> int:
	for id in settlements.keys():
		if String(settlements[id]["name"]) == name:
			return int(id)
	return 0


func _add_road(a_id: int, b_id: int) -> void:
	if a_id == 0 or b_id == 0:
		return
	var a: Dictionary = settlements[a_id]
	var b: Dictionary = settlements[b_id]
	var distance := Vector2(float(a["x"]), float(a["y"])).distance_to(
		Vector2(float(b["x"]), float(b["y"])))
	roads.append({
		"a": a_id, "b": b_id, "distance": distance,
		"danger": _rf_range(0.02, 0.16), "blocked": false,
	})


func _generate_people() -> void:
	var settlement_ids: Array = settlements.keys()
	var total_population := 0
	for id in settlements:
		total_population += int(settlements[id]["population"])
	# Named roles: rulers, commanders, merchants and recruitable companions.
	for realm_id in realms:
		var realm: Dictionary = realms[realm_id]
		var capital: Dictionary = settlements[realm["capital_settlement_id"]]
		var ruler := _new_person(_person_name(_ri(0, 1)), capital["id"], "NOBLE")
		ruler["age"] = _ri(34, 61)
		ruler["title"] = "Monarch of " + String(realm["name"])
		ruler["importance"] = 3
		realm["ruler_person_id"] = ruler["id"]
		var commander := _new_person(_person_name(_ri(0, 1)), capital["id"], "SOLDIER")
		commander["age"] = _ri(28, 52)
		commander["title"] = "Marshal"
		commander["skills"]["combat"] = _ri(55, 80)
		commander["importance"] = 2
		realm["marshal_person_id"] = commander["id"]
	# Merchants: one per settlement.
	for sid in settlement_ids:
		var merchant := _new_person(_person_name(_ri(0, 1)), sid, "MERCHANT")
		merchant["age"] = _ri(25, 58)
		merchant["title"] = "Merchant"
		merchant["skills"]["guile"] = _ri(40, 70)
		merchant["importance"] = 2
	# Recruitable companions spread across the map.
	var roles := COMPANION_ROLES.duplicate()
	roles.shuffle()
	for i in range(8):
		var sid: int = settlement_ids[i % settlement_ids.size()]
		var person := _new_person(_person_name(_ri(0, 1)), sid, "CITIZEN")
		person["age"] = _ri(19, 41)
		person["companion_role"] = roles[i % roles.size()]
		person["companion_trait"] = _pick(COMPANION_TRAITS)
		person["title"] = "Adventurer"
		person["skills"]["combat"] = _ri(30, 62)
		person["skills"]["guile"] = _ri(20, 55)
		person["skills"]["lore"] = _ri(15, 50)
		person["loyalty"] = _ri(45, 70)
		person["opinion"] = _ri(-5, 15)
		person["recruitable"] = true
		person["recruit_cost"] = _ri(35, 90)
		person["importance"] = 2
		person["last_memory"] = "Looking for work and a worthy banner."
	# Aggregate citizens so the world population matches the Java scale.
	var remaining := maxi(0, 300 - people.size())
	for i in range(remaining):
		var sid: int = settlement_ids[i % settlement_ids.size()]
		var kind := "CHILD" if i % 7 == 0 else "CITIZEN"
		var citizen := _new_person(_person_name(i % 2), sid, kind)
		citizen["age"] = _ri(4, 72)
		citizen["importance"] = 0
		citizen["goal"] = _pick(["Make ends meet", "Raise a family", "Save for a better life",
			"Seek steady work", "Keep out of the war"])
	for sid in settlements:
		var s: Dictionary = settlements[sid]
		var population := int(s["population"])
		s["food_security"] = clampf(float(s["stockpile"].get("grain", 0)) / maxf(1.0, population * 6.0), 0.0, 1.0)


func _person_name(gender: int) -> String:
	var given: String
	if gender == 0:
		given = _pick(MALE_NAMES)
	else:
		given = _pick(FEMALE_NAMES)
	return given + " " + _pick(FAMILY_NAMES)


func _new_person(name: String, settlement_id: int, kind: String) -> Dictionary:
	var person := {
		"id": next_id(),
		"name": name,
		"sex": "FEMALE" if _rf() < 0.5 else "MALE",
		"age": _ri(18, 50),
		"type": kind,
		"settlement_id": settlement_id,
		"home_settlement_id": settlement_id,
		"goal": "Make ends meet",
		"opinion": 0,
		"loyalty": 50,
		"health": 100,
		"skills": {"combat": _ri(10, 35), "guile": _ri(10, 35), "lore": _ri(5, 30), "craft": _ri(10, 40)},
		"companion_role": "",
		"companion_trait": "",
		"recruitable": false,
		"recruit_cost": 0,
		"party_member": false,
		"alive": true,
		"title": "",
		"importance": 1,
		"last_memory": "",
		"goal_reason": "",
		"household_id": 0,
		"workplace_id": 0,
		"employment": "Unemployed",
		"activity": "Making ends meet",
		"wealth": _ri(2, 18),
		"wage": 0.0,
		"needs": {"hunger": _rf_range(0.08, 0.3), "rest": _rf_range(0.1, 0.35),
			"social": _rf_range(0.1, 0.4), "safety": _rf_range(0.05, 0.25)},
	}
	people[person["id"]] = person
	return person


func _household_name(head: Dictionary) -> String:
	var pieces := String(head.get("name", "Unknown")).split(" ")
	if pieces.size() >= 2:
		return "The %s Household" % pieces[pieces.size() - 1]
	return "%s's Household" % String(head.get("name", "Unknown"))


func _ensure_person_fields(p: Dictionary) -> void:
	if not p.has("household_id"):
		p["household_id"] = 0
	if not p.has("workplace_id"):
		p["workplace_id"] = 0
	if not p.has("employment"):
		p["employment"] = "Unemployed"
	if not p.has("activity"):
		p["activity"] = "Making ends meet"
	if not p.has("wealth"):
		p["wealth"] = 5.0
	if not p.has("wage"):
		p["wage"] = 0.0
	if not p.has("needs") or not (p["needs"] is Dictionary):
		p["needs"] = {"hunger": 0.15, "rest": 0.2, "social": 0.25, "safety": 0.1}
	else:
		for key in ["hunger", "rest", "social", "safety"]:
			if not p["needs"].has(key):
				p["needs"][key] = 0.15


func _generate_households() -> void:
	households.clear()
	for pid in people:
		_ensure_person_fields(people[pid])
		people[pid]["household_id"] = 0
	var player_person_id := int(player.get("person_id", 0))
	for sid in settlements:
		var residents: Array = []
		for pid in people:
			var p: Dictionary = people[pid]
			if not bool(p.get("alive", true)) or int(p.get("settlement_id", 0)) != int(sid):
				continue
			if int(p["id"]) == player_person_id:
				continue
			residents.append(p)
		residents.sort_custom(func(a, b): return int(a["id"]) < int(b["id"]))
		var cursor := 0
		while cursor < residents.size():
			var group_size := _ri(2, 5)
			group_size = mini(group_size, residents.size() - cursor)
			var members: Array = []
			for i in range(group_size):
				if cursor >= residents.size():
					break
				members.append(int(residents[cursor]["id"]))
				cursor += 1
			if members.is_empty():
				break
			var head: Dictionary = people[members[0]]
			var importance := 0
			var wealth := 8.0
			for member_id in members:
				var member: Dictionary = people[member_id]
				wealth += float(member.get("wealth", 0.0))
				if int(member.get("importance", 0)) > importance:
					importance = int(member["importance"])
					head = member
			match String(head.get("type", "CITIZEN")):
				"NOBLE":
					wealth += 180.0
				"MERCHANT":
					wealth += 80.0
				"SOLDIER":
					wealth += 25.0
			var household := {
				"id": next_id(),
				"settlement_id": int(sid),
				"name": _household_name(head),
				"head_person_id": int(head["id"]),
				"member_ids": members,
				"wealth": wealth,
				"food_security": clampf(float(settlements[sid].get("food_security", 0.6)), 0.0, 1.0),
				"loyalty": _rf_range(0.45, 0.82),
				"employed": 0,
				"last_income": 0.0,
				"last_expense": 0.0,
			}
			households[household["id"]] = household
			for member_id in members:
				people[member_id]["household_id"] = int(household["id"])
	if not player.is_empty():
		player["household_id"] = 0


func _workplace_specs(settlement: Dictionary, terrain_type: int) -> Array:
	var specs: Array = []
	specs.append({"type": "Farm", "capacity": 6})
	if terrain_type in [TERRAIN_PLAINS, TERRAIN_FOREST, TERRAIN_MARSH]:
		specs.append({"type": "Orchard", "capacity": 4})
	if terrain_type != TERRAIN_MOUNTAINS:
		specs.append({"type": "Pasture", "capacity": 4})
	match terrain_type:
		TERRAIN_FOREST:
			specs.append({"type": "Sawmill", "capacity": 4})
		TERRAIN_HILLS:
			specs.append({"type": "Quarry", "capacity": 3})
			specs.append({"type": "Mine", "capacity": 3})
		TERRAIN_MOUNTAINS:
			specs.append({"type": "Quarry", "capacity": 3})
			specs.append({"type": "Mine", "capacity": 4})
		TERRAIN_PLAINS:
			specs.append({"type": "Stable", "capacity": 2})
	var kind := String(settlement.get("type", "Village"))
	if kind in ["Town", "City", "Capital", "Fort"]:
		specs.append({"type": "Smithy", "capacity": 2})
		specs.append({"type": "Tavern", "capacity": 2})
	if kind in ["City", "Capital"]:
		specs.append({"type": "Market", "capacity": 3})
		specs.append({"type": "Temple", "capacity": 2})
		specs.append({"type": "Apothecary", "capacity": 2})
		specs.append({"type": "Forge", "capacity": 2})
	if kind in ["Fort", "Capital"]:
		specs.append({"type": "Armory", "capacity": 2})
		specs.append({"type": "Barracks", "capacity": 3})
	return specs


func _workplace_label(wp_type: String, ordinal: int) -> String:
	var recipe: Dictionary = RECIPES.get(wp_type, {})
	var label := String(recipe.get("name", wp_type))
	if ordinal > 1 and wp_type in ["Farm", "Orchard", "Pasture", "Sawmill", "Quarry", "Mine"]:
		return "%s %d" % [label, ordinal]
	return label


func _employment_for(wp_type: String) -> String:
	return String(EMPLOYMENT_NAMES.get(wp_type, "Worker"))


func _take_worker(residents: Array, used: Dictionary) -> int:
	for resident in residents:
		var pid := int(resident["id"])
		if not used.has(pid):
			return pid
	return 0


func _generate_workplaces() -> void:
	workplaces.clear()
	var player_person_id := int(player.get("person_id", 0))
	for pid in people:
		_ensure_person_fields(people[pid])
		people[pid]["workplace_id"] = 0
		people[pid]["employment"] = "Unemployed"
	# Crown and army roles are not tied to a workshop.
	for rid in realms:
		var realm: Dictionary = realms[rid]
		var ruler: Dictionary = people.get(int(realm.get("ruler_person_id", 0)), {})
		if not ruler.is_empty():
			ruler["employment"] = "Noble"
			ruler["activity"] = "Holding court"
		var marshal: Dictionary = people.get(int(realm.get("marshal_person_id", 0)), {})
		if not marshal.is_empty():
			marshal["employment"] = "Soldier"
			marshal["activity"] = "Commanding the host"
	for sid in settlements:
		var settlement: Dictionary = settlements[sid]
		var province: Dictionary = provinces[int(settlement["province_id"])]
		var terrain_type := int(province["terrain"])
		var residents: Array = []
		var owner_id := 0
		for pid in people:
			var person: Dictionary = people[pid]
			if not bool(person.get("alive", true)) or int(person.get("settlement_id", 0)) != int(sid):
				continue
			if int(person["id"]) == player_person_id:
				continue
			if bool(person.get("party_member", false)):
				continue
			var person_type := String(person.get("type", "CITIZEN"))
			if person_type == "MERCHANT":
				if owner_id == 0:
					owner_id = int(person["id"])
				person["employment"] = "Merchant"
				person["activity"] = "Trading at the market"
				continue
			if person_type in ["NOBLE", "SOLDIER"]:
				continue
			if int(person.get("age", 30)) < 14:
				person["employment"] = "Child"
				continue
			residents.append(person)
		residents.sort_custom(func(a, b): return int(a["id"]) < int(b["id"]))
		var used: Dictionary = {}
		var ordinals: Dictionary = {}
		for spec in _workplace_specs(settlement, terrain_type):
			var wp_type := String(spec["type"])
			var capacity := int(spec["capacity"])
			ordinals[wp_type] = int(ordinals.get(wp_type, 0)) + 1
			var recipe: Dictionary = RECIPES[wp_type]
			var workplace := {
				"id": next_id(),
				"settlement_id": int(sid),
				"type": wp_type,
				"name": "%s %s" % [String(settlement["name"]),
					_workplace_label(wp_type, int(ordinals[wp_type]))],
				"owner_person_id": owner_id,
				"capacity": capacity,
				"workers": [],
				"wage": float(recipe.get("wage", 0.35)),
				"carry": 0.0,
				"last_output": 0,
				"last_output_text": "—",
				"last_efficiency": 1.0,
				"wage_arrears": 0,
				"disrupted_until": 0,
			}
			for i in range(capacity):
				var worker_id := _take_worker(residents, used)
				if worker_id == 0:
					break
				used[worker_id] = true
				workplace["workers"].append(worker_id)
				var worker: Dictionary = people[worker_id]
				worker["workplace_id"] = int(workplace["id"])
				worker["employment"] = _employment_for(wp_type)
			workplaces[workplace["id"]] = workplace
	# Record who is still looking for work.
	for pid in people:
		var person: Dictionary = people[pid]
		if int(person["id"]) == player_person_id or bool(person.get("party_member", false)):
			continue
		if int(person.get("age", 30)) < 14:
			continue
		if int(person.get("workplace_id", 0)) == 0 \
				and String(person.get("employment", "Unemployed")) == "Unemployed":
			person["employment"] = "Unemployed"


func _ensure_social_layer() -> void:
	for pid in people:
		_ensure_person_fields(people[pid])
	if households.is_empty() or workplaces.is_empty():
		_generate_households()
		_generate_workplaces()
		return
	for hid in households:
		var h: Dictionary = households[hid]
		if not h.has("wealth"):
			h["wealth"] = 10.0
		if not h.has("food_security"):
			h["food_security"] = 0.6
		if not h.has("loyalty"):
			h["loyalty"] = 0.6
		if not h.has("employed"):
			h["employed"] = 0
		if not h.has("last_income"):
			h["last_income"] = 0.0
		if not h.has("last_expense"):
			h["last_expense"] = 0.0
	for wid in workplaces:
		var wp: Dictionary = workplaces[wid]
		if not wp.has("workers"):
			wp["workers"] = []
		if not wp.has("carry"):
			wp["carry"] = 0.0
		if not wp.has("last_output"):
			wp["last_output"] = 0
		if not wp.has("last_output_text"):
			wp["last_output_text"] = "—"
		if not wp.has("last_efficiency"):
			wp["last_efficiency"] = 1.0
		if not wp.has("wage_arrears"):
			wp["wage_arrears"] = 0
		if not wp.has("disrupted_until"):
			wp["disrupted_until"] = 0


func _settlement_fertility(settlement: Dictionary) -> float:
	var province: Dictionary = provinces.get(int(settlement.get("province_id", 0)), {})
	if province.is_empty():
		return 1.0
	match int(province.get("terrain", TERRAIN_PLAINS)):
		TERRAIN_PLAINS:
			return 1.25
		TERRAIN_FOREST:
			return 1.05
		TERRAIN_HILLS:
			return 0.85
		TERRAIN_MOUNTAINS:
			return 0.5
		TERRAIN_MARSH:
			return 0.7
	return 1.0


func _generate_markets() -> void:
	for sid in settlements:
		var s: Dictionary = settlements[sid]
		var pop := float(s["population"])
		var province: Dictionary = provinces[s["province_id"]]
		var terrain_type := int(province["terrain"])
		s["stockpile"]["grain"] = int(pop * _rf_range(2.2, 3.6))
		s["stockpile"]["vegetables"] = int(pop * _rf_range(0.9, 1.7))
		s["stockpile"]["meat"] = int(pop * _rf_range(0.2, 0.5))
		s["stockpile"]["timber"] = int(pop * _rf_range(0.5, 1.4))
		s["stockpile"]["stone"] = int(pop * _rf_range(0.3, 0.9))
		s["stockpile"]["iron"] = int(pop * _rf_range(0.2, 0.7))
		s["stockpile"]["tools"] = _ri(6, 18)
		s["stockpile"]["weapons"] = _ri(2, 9)
		s["stockpile"]["armor"] = _ri(1, 6)
		s["stockpile"]["cloth"] = _ri(8, 26)
		s["stockpile"]["horses"] = _ri(1, 6)
		s["stockpile"]["medicine"] = _ri(2, 8)
		if terrain_type == TERRAIN_FOREST:
			s["stockpile"]["timber"] += int(pop * 1.2)
		elif terrain_type == TERRAIN_HILLS:
			s["stockpile"]["iron"] += int(pop * 0.7)
			s["stockpile"]["stone"] += int(pop * 0.8)
		elif terrain_type == TERRAIN_PLAINS:
			s["stockpile"]["grain"] += int(pop * 1.4)
			s["stockpile"]["vegetables"] += int(pop * 0.6)
		_recompute_prices(s)


func _generate_armies() -> void:
	for realm_id in realms:
		var realm: Dictionary = realms[realm_id]
		var capital: Dictionary = settlements[realm["capital_settlement_id"]]
		var army := _new_army(realm["id"], capital["id"], _ri(110, 150))
		army["name"] = "%s Host" % String(realm["short_name"])
		army["commander_person_id"] = int(realm.get("marshal_person_id", 0))
		realms[realm_id]["field_army_id"] = army["id"]
	# Every settlement keeps a small garrison army so battles have defenders.
	for sid in settlements:
		var s: Dictionary = settlements[sid]
		var garrison := _new_army(int(s["realm_id"]), int(s["id"]), int(s["garrison"]))
		garrison["name"] = "%s Garrison" % String(s["name"])
		garrison["order"] = "Defend"
		garrison["garrison"] = true
		garrison["x"] = float(s["x"]) + 8.0
		garrison["y"] = float(s["y"]) + 8.0
		s["garrison_army_id"] = garrison["id"]


func _new_army(realm_id: int, settlement_id: int, soldiers: int) -> Dictionary:
	var s: Dictionary = settlements[settlement_id]
	var army := {
		"id": next_id(),
		"realm_id": realm_id,
		"name": "Army",
		"commander_person_id": 0,
		"x": float(s["x"]),
		"y": float(s["y"]),
		"current_settlement_id": settlement_id,
		"destination_settlement_id": 0,
		"order": "Muster",
		"state": "MUSTERED",
		"soldiers": soldiers,
		"max_soldiers": soldiers,
		"morale": _rf_range(0.65, 0.9),
		"supply": _rf_range(0.7, 1.0),
		"fatigue": 0.0,
		"days_without_food": 0,
		"route": [],
		"route_index": 0,
		"progress": 0.0,
		"player_commanded": false,
		"player_funded": false,
		"garrison": false,
		"engaged": false,
		"routed": false,
		"salary_due": 0,
	}
	armies[army["id"]] = army
	return army


func _generate_caravans() -> void:
	var sids: Array = settlements.keys()
	for i in range(6):
		var from: Dictionary = settlements[sids[i % sids.size()]]
		var to_id := _nearest_other_settlement(int(from["id"]))
		if to_id == 0:
			continue
		var good: String = _pick(["grain", "vegetables", "timber", "iron", "tools", "cloth", "medicine"])
		var caravan := {
			"id": next_id(),
			"name": "%s Caravan" % String(from["name"]),
			"owner_settlement_id": from["id"],
			"leader_person_id": 0,
			"good": good,
			"quantity": _ri(4, 16),
			"cargo_cost_basis": int(GOOD_BASE[good]) * _ri(4, 12),
			"x": float(from["x"]),
			"y": float(from["y"]),
			"current_settlement_id": from["id"],
			"destination_settlement_id": to_id,
			"route": _road_path(int(from["id"]), to_id),
			"route_index": 0,
			"progress": 0.0,
			"state": "BUYING",
			"lifetime_profit": 0,
			"completed_trips": 0,
			"blocked_days": 0,
		}
		if caravan["route"].size() > 1:
			caravan["route_index"] = 0
		caravans[caravan["id"]] = caravan


func _generate_diplomacy() -> void:
	var ids: Array = realms.keys()
	for i in range(ids.size()):
		for j in range(i + 1, ids.size()):
			var a := int(ids[i])
			var b := int(ids[j])
			var relation := _ri(-18, 8)
			if not realms[a].has("diplomacy"):
				realms[a]["diplomacy"] = {}
			if not realms[b].has("diplomacy"):
				realms[b]["diplomacy"] = {}
			realms[a]["diplomacy"][b] = relation
			realms[b]["diplomacy"][a] = relation
	for id in realms:
		realms[id]["treaty_count"] = 0


func relation_between(a: int, b: int) -> int:
	if not realms.has(a) or not realms.has(b):
		return 0
	var diplomacy: Dictionary = realms[a].get("diplomacy", {})
	return int(diplomacy.get(b, 0))


func _generate_contracts() -> void:
	var sids: Array = settlements.keys()
	for i in range(7):
		var issuer: Dictionary = settlements[sids[i % sids.size()]]
		var dest_id := _nearest_other_settlement(int(issuer["id"]))
		if dest_id == 0:
			continue
		var kind: String = _pick(CONTRACT_TYPES.slice(0, 5))
		var reward := _ri(30, 95)
		var deadline := minute + MINUTES_PER_DAY * _ri(4, 12)
		var contract := {
			"id": next_id(),
			"type": kind,
			"issuer_id": issuer["id"],
			"destination_id": dest_id,
			"created": minute,
			"deadline": deadline,
			"reward": reward,
			"penalty": int(reward * 0.4),
			"good": _pick(PLAYER_CARGO_GOODS),
			"quantity": _ri(2, 8),
			"status": "OPEN",
			"taker": 0,
			"description": "",
			"progress": 0.0,
		}
		contract["description"] = _contract_description(contract)
		contracts[contract["id"]] = contract


func _contract_description(contract: Dictionary) -> String:
	var issuer: Dictionary = settlements[contract["issuer_id"]]
	var dest: Dictionary = settlements[contract["destination_id"]]
	match String(contract["type"]):
		"Deliver Goods":
			return "%s needs %d %s delivered to %s." % [issuer["name"], contract["quantity"],
				GOOD_NAMES[contract["good"]], dest["name"]]
		"Deliver Message":
			return "Carry dispatches from %s to %s." % [issuer["name"], dest["name"]]
		"Escort Route":
			return "Guard the road between %s and %s." % [issuer["name"], dest["name"]]
		"Bounty":
			return "Hunt a bandit leader preying on %s." % dest["name"]
		"Investigate":
			return "Look into disappearances near %s." % dest["name"]
	return "Contract from %s." % issuer["name"]


func _create_player() -> void:
	var start: Dictionary = settlements[_settlement_by_name("Arden Vale")]
	var person := _new_person("The Adventurer", int(start["id"]), "CITIZEN")
	person["age"] = 25
	person["importance"] = 3
	person["title"] = "Freelance Adventurer"
	person["skills"] = {"combat": 45, "guile": 35, "lore": 30, "craft": 25}
	person["goal"] = "Make a name for yourself"
	player = {
		"person_id": person["id"],
		"coins": 250,
		"grain": 5,
		"vegetables": 5,
		"health": 100,
		"max_health": 100,
		"reputation": 0,
		"realm_reputation": 0,
		"settlement_id": start["id"],
		"at_settlement": true,
		"x": float(start["x"]),
		"y": float(start["y"]),
		"traveling": false,
		"travel_destination_id": 0,
		"travel_route": [],
		"travel_index": 0,
		"travel_progress": 0.0,
		"travel_mode": "ROAD",
		"travel_speed": 0.0,
		"cargo_capacity": 20,
		"party": [],
		"stance": "Balanced",
		"morale": 70,
		"affiliated_realm_id": 0,
		"kingdom_role": "None",
		"commanded_army_id": 0,
		"captive_until": 0,
		"captor_realm_id": 0,
		"ransom": 0,
		"objective": "Establish a reputation",
		"objective_progress": 0.0,
		"objective_completed": false,
		"contracts": [],
		"companions_handled": [],
	}
	var leader: Dictionary = people[person["id"]]
	leader["current_party"] = true


func _rebuild_roads() -> void:
	_road_adjacency.clear()
	for road in roads:
		var a := int(road["a"])
		var b := int(road["b"])
		if not _road_adjacency.has(a):
			_road_adjacency[a] = []
		if not _road_adjacency.has(b):
			_road_adjacency[b] = []
		_road_adjacency[a].append({"to": b, "distance": float(road["distance"])})
		_road_adjacency[b].append({"to": a, "distance": float(road["distance"])})


# ===========================================================================
#  ROAD GRAPH
# ===========================================================================

## Dijkstra over the road graph. Returns an ordered list of settlement ids.
func road_path(from_id: int, to_id: int) -> Array:
	if from_id == to_id:
		return [from_id]
	var dist: Dictionary = {}
	var prev: Dictionary = {}
	var unvisited: Array = []
	for sid in settlements:
		dist[sid] = INF
		unvisited.append(sid)
	dist[from_id] = 0.0
	while not unvisited.is_empty():
		var best: int = -1
		var best_dist := INF
		for sid in unvisited:
			if float(dist[sid]) < best_dist:
				best_dist = float(dist[sid])
				best = int(sid)
		if best < 0:
			break
		unvisited.erase(best)
		if best == to_id:
			break
		for edge in _road_adjacency.get(best, []):
			var nxt := int(edge["to"])
			if not unvisited.has(nxt):
				continue
			var nd := best_dist + float(edge["distance"])
			if nd < float(dist[nxt]):
				dist[nxt] = nd
				prev[nxt] = best
	if not prev.has(to_id) and from_id != to_id:
		return []
	var path: Array = [to_id]
	var cursor := to_id
	while cursor != from_id:
		if not prev.has(cursor):
			return []
		cursor = int(prev[cursor])
		path.push_front(cursor)
	return path


func _road_path(from_id: int, to_id: int) -> Array:
	return road_path(from_id, to_id)


func _nearest_other_settlement(settlement_id: int) -> int:
	var s: Dictionary = settlements[settlement_id]
	var best := 0
	var best_dist := INF
	for other_id in settlements:
		if int(other_id) == settlement_id:
			continue
		var o: Dictionary = settlements[other_id]
		var d := Vector2(float(s["x"]), float(s["y"])).distance_to(
			Vector2(float(o["x"]), float(o["y"])))
		if d < best_dist:
			best_dist = d
			best = int(other_id)
	return best


func road_between(a_id: int, b_id: int) -> Dictionary:
	for road in roads:
		if (int(road["a"]) == a_id and int(road["b"]) == b_id) \
				or (int(road["a"]) == b_id and int(road["b"]) == a_id):
			return road
	return {}


# ===========================================================================
#  PRICES / MARKET
# ===========================================================================

func _recompute_prices(s: Dictionary) -> void:
	var pop := maxf(8.0, float(s["population"]))
	var scarcity_factor := 1.25
	match int(provinces[s["province_id"]]["terrain"]):
		TERRAIN_FOREST:
			scarcity_factor = 1.0
		TERRAIN_HILLS:
			scarcity_factor = 1.12
		TERRAIN_MOUNTAINS:
			scarcity_factor = 1.3
		TERRAIN_MARSH:
			scarcity_factor = 1.16
	var tax := 1.0 + 0.03 * int(realms[s["realm_id"]]["laws"].get("trade", 1))
	for good in GOODS:
		var base := float(GOOD_BASE[good])
		var stock := float(s["stockpile"].get(good, 0))
		var target := pop * (2.0 if String(good) in ["grain", "vegetables"] else 0.8)
		var ratio := stock / maxf(1.0, target)
		var price := base * clampf(1.0 / maxf(0.28, ratio), 0.55, 2.8) * scarcity_factor * tax
		s["prices"][good] = maxi(1, int(round(price)))
	s["grain_price"] = int(s["prices"]["grain"])
	s["vegetable_price"] = int(s["prices"]["vegetables"])


func buy_price(settlement_id: int, good: String) -> int:
	var s: Dictionary = settlements[settlement_id]
	return int(s["prices"].get(good, GOOD_BASE[good]))


func sell_price(settlement_id: int, good: String) -> int:
	return maxi(1, int(buy_price(settlement_id, good) * 0.78))


func affordable_quantity(settlement_id: int, good: String, coins: int) -> int:
	var price := buy_price(settlement_id, good)
	if price <= 0:
		return 0
	return coins / price


func stock_at(settlement_id: int, good: String) -> int:
	var s: Dictionary = settlements[settlement_id]
	return int(s["stockpile"].get(good, 0))


# ===========================================================================
#  PLAYER TRAVEL
# ===========================================================================

func begin_travel_to(settlement_id: int) -> Dictionary:
	if not settlements.has(settlement_id):
		return {"ok": false, "message": "Unknown destination."}
	if not is_player_free():
		return {"ok": false, "message": "You cannot travel right now."}
	if int(player["settlement_id"]) == settlement_id and bool(player["at_settlement"]):
		return {"ok": false, "message": "You are already in %s." % settlements[settlement_id]["name"]}
	if bool(player["traveling"]):
		return {"ok": false, "message": "You are already travelling."}
	var path := road_path(int(player["settlement_id"]), settlement_id)
	var mode := "ROAD"
	if path.is_empty():
		path = [int(player["settlement_id"]), settlement_id]
		mode = "CROSS_COUNTRY"
	player["traveling"] = true
	player["at_settlement"] = false
	player["travel_destination_id"] = settlement_id
	player["travel_route"] = path
	player["travel_index"] = 0
	player["travel_progress"] = 0.0
	player["travel_mode"] = mode
	player["travel_speed"] = travel_speed_per_hour()
	_post("INFO", "Travelling to %s." % settlements[settlement_id]["name"])
	return {"ok": true, "message": "Travelling to %s." % settlements[settlement_id]["name"]}


func begin_cross_country_to(target_x: float, target_y: float) -> Dictionary:
	if not is_player_free():
		return {"ok": false, "message": "You cannot travel right now."}
	if bool(player["traveling"]):
		return {"ok": false, "message": "You are already travelling."}
	player["traveling"] = true
	player["at_settlement"] = false
	player["travel_destination_id"] = 0
	player["travel_route"] = [int(player["settlement_id"]), -1]
	player["travel_index"] = 0
	player["travel_progress"] = 0.0
	player["travel_mode"] = "CROSS_COUNTRY"
	player["travel_target_x"] = target_x
	player["travel_target_y"] = target_y
	player["travel_speed"] = travel_speed_per_hour()
	_post("INFO", "Striking out across country.")
	return {"ok": true, "message": "Striking out across country."}


func cancel_travel() -> Dictionary:
	if not bool(player["traveling"]):
		return {"ok": false, "message": "You are not travelling."}
	player["traveling"] = false
	player["travel_destination_id"] = 0
	player["travel_route"] = []
	player["travel_progress"] = 0.0
	_post("INFO", "Travel cancelled.")
	return {"ok": true, "message": "Travel cancelled."}


func travel_speed_per_hour() -> float:
	var base := 30.0
	if int(player["affiliated_realm_id"]) != 0:
		base += 4.0
	match String(player["stance"]):
		"Swift":
			base *= 1.25
		"Cautious":
			base *= 0.75
		"Balanced":
			base *= 1.0
	if int(player["commanded_army_id"]) != 0 and armies.has(int(player["commanded_army_id"])):
		base = minf(base, 22.0)
	return base


func travel_eta_minutes() -> int:
	if not bool(player["traveling"]):
		return 0
	var path: Array = player["travel_route"]
	var index := int(player["travel_index"])
	var remaining := 0.0
	for i in range(index, path.size() - 1):
		var a_id := int(path[i])
		var b_id := int(path[i + 1])
		if b_id < 0:
			remaining += Vector2(float(player["x"]), float(player["y"])).distance_to(
				Vector2(float(player["travel_target_x"]), float(player["travel_target_y"]))) / 6.0
		else:
			var a: Dictionary = settlements[a_id]
			var b: Dictionary = settlements[b_id]
			remaining += Vector2(float(a["x"]), float(a["y"])).distance_to(
				Vector2(float(b["x"]), float(b["y"])))
	remaining -= _path_progress_distance()
	var speed_per_minute := travel_speed_per_hour() * 6.0 / 60.0
	return maxi(0, int(ceil(remaining / maxf(0.05, speed_per_minute))))


func _path_progress_distance() -> float:
	var path: Array = player["travel_route"]
	var index := int(player["travel_index"])
	if index >= path.size() - 1:
		return 0.0
	var a_id := int(path[index])
	var b_id := int(path[index + 1])
	if b_id < 0:
		return 0.0
	var a: Dictionary = settlements[a_id]
	var b: Dictionary = settlements[b_id]
	var distance := Vector2(float(a["x"]), float(a["y"])).distance_to(
		Vector2(float(b["x"]), float(b["y"])))
	return distance * float(player["travel_progress"])


func _update_travel(minutes: float) -> void:
	if not bool(player["traveling"]):
		return
	var path: Array = player["travel_route"]
	if path.size() < 2:
		_finish_travel()
		return
	var index := int(player["travel_index"])
	if index >= path.size() - 1:
		_finish_travel()
		return
	var a_id := int(path[index])
	var b_id := int(path[index + 1])
	var a_pos := Vector2(float(player["x"]), float(player["y"]))
	var b_pos: Vector2
	var distance: float
	if b_id < 0:
		b_pos = Vector2(float(player["travel_target_x"]), float(player["travel_target_y"]))
		distance = a_pos.distance_to(b_pos)
	else:
		var a: Dictionary = settlements[a_id]
		var b: Dictionary = settlements[b_id]
		a_pos = Vector2(float(a["x"]), float(a["y"]))
		b_pos = Vector2(float(b["x"]), float(b["y"]))
		distance = a_pos.distance_to(b_pos)
		var road := road_between(a_id, b_id)
		if not road.is_empty() and bool(road["blocked"]):
			_post("WARNING", "The road to %s is blocked." % b["name"])
			return
	var speed := travel_speed_per_hour() * 6.0 / 60.0
	var step := speed * minutes / maxf(1.0, distance)
	if b_id >= 0:
		var road := road_between(a_id, b_id)
		if not road.is_empty():
			step *= 1.0 - float(road["danger"]) * 0.35
	player["travel_progress"] = float(player["travel_progress"]) + step
	if float(player["travel_progress"]) >= 1.0:
		player["travel_progress"] = 0.0
		player["travel_index"] = index + 1
		if b_id < 0:
			player["x"] = b_pos.x
			player["y"] = b_pos.y
			_finish_travel()
			return
		player["settlement_id"] = b_id
		player["x"] = b_pos.x
		player["y"] = b_pos.y
		if int(player["travel_index"]) >= path.size() - 1:
			_finish_travel()
		else:
			player["settlement_id"] = b_id
		return
	player["x"] = lerpf(a_pos.x, b_pos.x, float(player["travel_progress"]))
	player["y"] = lerpf(a_pos.y, b_pos.y, float(player["travel_progress"]))


func _finish_travel() -> void:
	player["traveling"] = false
	player["at_settlement"] = true
	player["travel_progress"] = 0.0
	var dest := int(player["travel_destination_id"])
	player["travel_destination_id"] = 0
	player["travel_route"] = []
	if dest != 0 and settlements.has(dest):
		player["settlement_id"] = dest
		var s: Dictionary = settlements[dest]
		player["x"] = float(s["x"])
		player["y"] = float(s["y"])
		_post("SUCCESS", "Arrived in %s." % s["name"])
		_on_player_arrived(dest)
	else:
		_post("INFO", "You make camp in the open country.")
	# Commanded army follows the player.
	_sync_commanded_army()


func is_player_free() -> bool:
	return minute >= int(player.get("captive_until", 0)) and int(player["health"]) > 0


func is_player_captive() -> bool:
	return minute < int(player.get("captive_until", 0))


# ===========================================================================
#  PLAYER ARRIVALS / COMPANIONS
# ===========================================================================

func _on_player_arrived(settlement_id: int) -> void:
	for cid in contracts:
		var contract: Dictionary = contracts[cid]
		if String(contract.get("status", "")) != "ACTIVE" \
				or int(contract.get("taker", 0)) != int(player.get("person_id", 0)):
			continue
		if int(contract.get("destination_id", 0)) != settlement_id:
			continue
		if String(contract.get("type", "")) == "Deliver Goods":
			var good := String(contract.get("good", "grain"))
			if not PLAYER_CARGO_GOODS.has(good):
				_post("WARNING", "This delivery requests goods you cannot carry.")
				continue
			var quantity := maxi(1, int(contract.get("quantity", 1)))
			var held := int(player.get(good, 0))
			if held >= quantity:
				player[good] = held - quantity
				_complete_contract(contract)
			else:
				var issuer: Dictionary = settlements.get(int(contract.get("issuer_id", 0)), {})
				var issuer_name := String(issuer.get("name", "the issuer"))
				_post("WARNING", "You need %d %s for %s." % [quantity, GOOD_NAMES[good], issuer_name])
		else:
			_complete_contract(contract)


func companions_here(settlement_id: int) -> Array:
	var out: Array = []
	for pid in people:
		var p: Dictionary = people[pid]
		if not bool(p["alive"]) or not bool(p.get("recruitable", false)):
			continue
		if int(p["settlement_id"]) != settlement_id:
			continue
		if bool(p.get("party_member", false)):
			continue
		out.append(p)
	out.sort_custom(func(a, b): return int(a["recruit_cost"]) < int(b["recruit_cost"]))
	return out


func recruit_companion(person_id: int) -> Dictionary:
	var p: Dictionary = people.get(person_id, {})
	if p.is_empty() or not p.get("recruitable", false):
		return {"ok": false, "message": "No such companion."}
	if int(p["settlement_id"]) != int(player["settlement_id"]):
		return {"ok": false, "message": "%s is not here." % p["name"]}
	var cost := int(p["recruit_cost"])
	if int(player["coins"]) < cost:
		return {"ok": false, "message": "You need %d coins to hire %s." % [cost, p["name"]]}
	player["coins"] = int(player["coins"]) - cost
	player["party"].append(person_id)
	p["party_member"] = true
	p["recruitable"] = false
	p["loyalty"] = mini(100, int(p["loyalty"]) + 10)
	p["last_memory"] = "Hired by the Adventurer in " + String(settlements[int(p["settlement_id"])]["name"])
	_post("SUCCESS", "%s joins your party." % p["name"])
	_award_reputation(1)
	_check_objective()
	return {"ok": true, "message": "%s joins your party." % p["name"]}


func dismiss_companion(person_id: int) -> Dictionary:
	if not player["party"].has(person_id):
		return {"ok": false, "message": "They are not in your party."}
	player["party"].erase(person_id)
	var p: Dictionary = people[person_id]
	p["party_member"] = false
	p["recruitable"] = true
	p["settlement_id"] = player["settlement_id"]
	p["last_memory"] = "Dismissed in " + String(settlements[int(player["settlement_id"])]["name"])
	_post("INFO", "%s leaves the party." % p["name"])
	return {"ok": true, "message": "%s leaves the party." % p["name"]}


func party_size() -> int:
	return player["party"].size() + 1


func party_power() -> int:
	var power := 24 + int(player["reputation"])
	for pid in player["party"]:
		var p: Dictionary = people.get(pid, {})
		if p.is_empty():
			continue
		power += 12 + int(p["skills"].get("combat", 20)) / 4
	return power


# ===========================================================================
#  ECONOMY COMMANDS
# ===========================================================================

func buy_good(settlement_id: int, good: String, quantity: int) -> Dictionary:
	var validation_error := ""
	if not settlements.has(settlement_id):
		validation_error = "Unknown settlement."
	elif int(player.get("settlement_id", 0)) != settlement_id \
			or not bool(player.get("at_settlement", false)):
		validation_error = "You must be in %s to trade." % settlements[settlement_id]["name"]
	elif not GOOD_BASE.has(good):
		validation_error = "Unknown good."
	elif not PLAYER_CARGO_GOODS.has(good):
		validation_error = "Only grain and vegetables can be carried on the road."
	if not validation_error.is_empty():
		return {"ok": false, "message": validation_error}
	quantity = clampi(quantity, 1, 99)
	var stock := stock_at(settlement_id, good)
	if stock < quantity:
		return {"ok": false, "message": "Only %d %s available." % [stock, GOOD_NAMES[good]]}
	var cost := buy_price(settlement_id, good) * quantity
	if int(player["coins"]) < cost:
		return {"ok": false, "message": "You need %d coins." % cost}
	var carried := int(player["grain"]) + int(player["vegetables"])
	if carried + quantity > int(player["cargo_capacity"]):
		return {"ok": false, "message": "Not enough cargo space."}

	# Validate every failure condition before changing either side of the trade.
	player["coins"] = int(player["coins"]) - cost
	player[good] = int(player[good]) + quantity
	var s: Dictionary = settlements[settlement_id]
	s["stockpile"][good] = int(s["stockpile"][good]) - quantity
	_recompute_prices(s)
	_post("INFO", "Bought %d %s for %d coins." % [quantity, GOOD_NAMES[good], cost])
	return {"ok": true, "message": "Bought %d %s." % [quantity, GOOD_NAMES[good]]}


func sell_good(settlement_id: int, good: String, quantity: int) -> Dictionary:
	if not settlements.has(settlement_id):
		return {"ok": false, "message": "Unknown settlement."}
	if int(player.get("settlement_id", 0)) != settlement_id \
			or not bool(player.get("at_settlement", false)):
		var settlement_name := String(settlements[settlement_id]["name"])
		return {"ok": false, "message": "You must be in %s to trade." % settlement_name}
	if not GOOD_BASE.has(good):
		return {"ok": false, "message": "Unknown good."}
	if not PLAYER_CARGO_GOODS.has(good):
		return {"ok": false, "message": "You cannot carry that good."}
	quantity = clampi(quantity, 1, 99)
	var held := int(player.get(good, 0))
	if held < quantity:
		return {"ok": false, "message": "You only have %d %s." % [held, GOOD_NAMES[good]]}
	var earned := sell_price(settlement_id, good) * quantity
	player["coins"] = int(player["coins"]) + earned
	player[good] = held - quantity
	var s: Dictionary = settlements[settlement_id]
	s["stockpile"][good] = int(s["stockpile"][good]) + quantity
	_recompute_prices(s)
	_post("INFO", "Sold %d %s for %d coins." % [quantity, GOOD_NAMES[good], earned])
	return {"ok": true, "message": "Sold %d %s." % [quantity, GOOD_NAMES[good]]}


func rest_at_inn(hours: int) -> Dictionary:
	if not bool(player["at_settlement"]):
		return {"ok": false, "message": "You need an inn."}
	hours = clampi(hours, 1, 12)
	var cost := hours * 2
	if int(player["coins"]) < cost:
		return {"ok": false, "message": "An inn stay costs %d coins." % cost}
	player["coins"] = int(player["coins"]) - cost
	player["health"] = mini(int(player["max_health"]), int(player["health"]) + hours * 8)
	for pid in player["party"]:
		var p: Dictionary = people.get(pid, {})
		if not p.is_empty():
			p["health"] = mini(100, int(p["health"]) + hours * 6)
	advance_minutes(hours * 60)
	_post("SUCCESS", "Rested %d hours at the inn." % hours)
	return {"ok": true, "message": "Rested for %d hours." % hours}


func make_camp() -> Dictionary:
	if bool(player["traveling"]):
		return {"ok": false, "message": "You cannot camp while travelling."}
	if int(player["coins"]) < 2:
		return {"ok": false, "message": "You need 2 coins for supplies."}
	player["coins"] = int(player["coins"]) - 2
	advance_minutes(8 * 60)
	player["health"] = mini(int(player["max_health"]), int(player["health"]) + 14)
	player["morale"] = mini(100, int(player["morale"]) + 6)
	_post("INFO", "You make camp and recover.")
	return {"ok": true, "message": "You make camp."}


# ===========================================================================
#  CONTRACTS
# ===========================================================================

func accept_contract(contract_id: int) -> Dictionary:
	var contract: Dictionary = contracts.get(contract_id, {})
	if contract.is_empty():
		return {"ok": false, "message": "Unknown contract."}
	if String(contract["status"]) != "OPEN":
		return {"ok": false, "message": "That contract is no longer open."}
	if int(contract["issuer_id"]) != int(player["settlement_id"]):
		return {"ok": false, "message": "Accept the contract in " + String(settlements[int(contract["issuer_id"])]["name"]) + "."}
	var active := 0
	for cid in contracts:
		if String(contracts[cid]["status"]) == "ACTIVE" and int(contracts[cid]["taker"]) == int(player["person_id"]):
			active += 1
	if active >= 4:
		return {"ok": false, "message": "You already carry four contracts."}
	contract["status"] = "ACTIVE"
	contract["taker"] = int(player["person_id"])
	player["contracts"].append(contract_id)
	_post("OBJECTIVE", "Contract accepted: " + String(contract["description"]))
	return {"ok": true, "message": "Contract accepted."}


func _complete_contract(contract: Dictionary) -> void:
	contract["status"] = "COMPLETED"
	if player.has("contracts") and player["contracts"] is Array:
		player["contracts"].erase(int(contract.get("id", 0)))
	player["coins"] = int(player["coins"]) + int(contract["reward"])
	_award_reputation(2)
	_post("SUCCESS", "Contract complete: %s (+%d coins)." % [contract["description"], contract["reward"]])
	_check_objective()


func _fail_contract(contract: Dictionary, reason: String) -> void:
	contract["status"] = "FAILED"
	if player.has("contracts") and player["contracts"] is Array:
		player["contracts"].erase(int(contract.get("id", 0)))
	player["coins"] = maxi(0, int(player["coins"]) - int(contract["penalty"]))
	_award_reputation(-2)
	_post("ERROR", "Contract failed: %s (%s)." % [contract["description"], reason])


func active_contracts() -> Array:
	var out: Array = []
	for cid in contracts:
		var c: Dictionary = contracts[cid]
		if String(c["status"]) == "ACTIVE" and int(c["taker"]) == int(player["person_id"]):
			out.append(c)
	return out


# ===========================================================================
#  REPUTATION / OBJECTIVES
# ===========================================================================

func _award_reputation(amount: int) -> void:
	player["reputation"] = int(player["reputation"]) + amount
	if int(player["affiliated_realm_id"]) != 0:
		var realm: Dictionary = realms[int(player["affiliated_realm_id"])]
		realm["reputation"] = int(realm.get("reputation", 0)) + amount
	player["objective_progress"] = clampf(float(player["reputation"]) / 25.0, 0.0, 1.0)


func _check_objective() -> void:
	if not bool(player["objective_completed"]) and int(player["reputation"]) >= 25:
		player["objective_completed"] = true
		_post("OBJECTIVE", "Objective complete: a name worth telling stories about.")


# ===========================================================================
#  KINGDOM / ARMIES
# ===========================================================================

func join_kingdom(realm_id: int, role: String = "MERCENARY") -> Dictionary:
	if not realms.has(realm_id):
		return {"ok": false, "message": "Unknown realm."}
	if int(player["affiliated_realm_id"]) != 0:
		return {"ok": false, "message": "You already serve a crown."}
	player["affiliated_realm_id"] = realm_id
	player["kingdom_role"] = role
	var realm: Dictionary = realms[realm_id]
	realm["player_role"] = role
	_award_reputation(2)
	_post("SUCCESS", "You swear service to the %s as a %s." % [realm["name"], role.to_lower()])
	return {"ok": true, "message": "Joined %s." % realm["name"]}


func leave_kingdom() -> Dictionary:
	if int(player["affiliated_realm_id"]) == 0:
		return {"ok": false, "message": "You serve no crown."}
	var realm: Dictionary = realms[int(player["affiliated_realm_id"])]
	realm["player_role"] = "None"
	player["affiliated_realm_id"] = 0
	player["kingdom_role"] = "None"
	_post("INFO", "You leave the service of %s." % realm["name"])
	return {"ok": true, "message": "You leave the realm's service."}


func raise_company(count: int) -> Dictionary:
	var realm_id := int(player["affiliated_realm_id"])
	if realm_id == 0:
		return {"ok": false, "message": "Join a kingdom before raising a company."}
	count = clampi(count, 10, 200)
	var cost := count * 3
	if int(player["coins"]) < cost:
		return {"ok": false, "message": "Raising %d soldiers costs %d coins." % [count, cost]}
	player["coins"] = int(player["coins"]) - cost
	var capital := int(realms[realm_id]["capital_settlement_id"])
	var army := _new_army(realm_id, int(player["settlement_id"]), count)
	army["name"] = "The Adventurer's Company"
	army["player_funded"] = true
	army["order"] = "Patrol"
	army["x"] = float(player["x"])
	army["y"] = float(player["y"])
	player["commanded_army_id"] = army["id"]
	army["player_commanded"] = true
	realms[realm_id]["player_army_id"] = army["id"]
	_post("SUCCESS", "You raise a company of %d soldiers." % count)
	return {"ok": true, "message": "Company raised."}


func take_command_of_army(army_id: int) -> Dictionary:
	var army: Dictionary = armies.get(army_id, {})
	if army.is_empty():
		return {"ok": false, "message": "Unknown army."}
	if int(army["realm_id"]) != int(player["affiliated_realm_id"]):
		return {"ok": false, "message": "That army answers to another crown."}
	if bool(army["player_commanded"]):
		return {"ok": false, "message": "You already command that army."}
	if int(player["commanded_army_id"]) != 0 and armies.has(int(player["commanded_army_id"])):
		armies[int(player["commanded_army_id"])]["player_commanded"] = false
	player["commanded_army_id"] = army_id
	army["player_commanded"] = true
	army["order"] = "Patrol"
	_post("SUCCESS", "You take command of the %s." % army["name"])
	return {"ok": true, "message": "Army command assumed."}


func relinquish_command() -> Dictionary:
	var army_id := int(player["commanded_army_id"])
	if army_id == 0:
		return {"ok": false, "message": "You command no army."}
	if armies.has(army_id):
		armies[army_id]["player_commanded"] = false
		armies[army_id]["order"] = "Patrol"
	player["commanded_army_id"] = 0
	_post("INFO", "You relinquish command.")
	return {"ok": true, "message": "Command relinquished."}


func issue_army_order(destination_id: int, order: String) -> Dictionary:
	var army_id := int(player["commanded_army_id"])
	if army_id == 0 or not armies.has(army_id):
		return {"ok": false, "message": "You command no army."}
	if not settlements.has(destination_id):
		return {"ok": false, "message": "Unknown destination."}
	if not ARMY_ORDERS.has(order):
		return {"ok": false, "message": "Unknown order."}
	var army: Dictionary = armies[army_id]
	army["order"] = order
	army["destination_settlement_id"] = destination_id
	army["route"] = road_path(int(army["current_settlement_id"]), destination_id)
	army["route_index"] = 0
	army["progress"] = 0.0
	army["state"] = "TRAVELING"
	if order == "Attack" or order == "Siege":
		var target: Dictionary = settlements[destination_id]
		if int(target["realm_id"]) == int(army["realm_id"]):
			return {"ok": false, "message": "That settlement is already yours."}
		if not is_at_war(int(army["realm_id"]), int(target["realm_id"])):
			declare_war(int(army["realm_id"]), int(target["realm_id"]), "Border dispute")
	_post("OBJECTIVE", "Army ordered to %s %s." % [order.to_lower(), String(settlements[destination_id]["name"])])
	return {"ok": true, "message": "Orders issued."}


func _sync_commanded_army() -> void:
	var army_id := int(player["commanded_army_id"])
	if army_id == 0 or not armies.has(army_id):
		return
	var army: Dictionary = armies[army_id]
	army["x"] = float(player["x"])
	army["y"] = float(player["y"])
	army["current_settlement_id"] = int(player["settlement_id"])
	army["state"] = "MUSTERED"
	army["destination_settlement_id"] = 0
	army["route"] = []
	army["route_index"] = 0
	army["progress"] = 0.0


# ===========================================================================
#  WAR / DIPLOMACY
# ===========================================================================

func is_at_war(a: int, b: int) -> bool:
	for wid in wars:
		var war: Dictionary = wars[wid]
		if not bool(war["active"]):
			continue
		if (int(war["attacker_id"]) == a and int(war["defender_id"]) == b) \
				or (int(war["attacker_id"]) == b and int(war["defender_id"]) == a):
			return true
	return false


func declare_war(attacker_id: int, defender_id: int, reason: String) -> Dictionary:
	if attacker_id == defender_id:
		return {"ok": false, "message": "A realm cannot war on itself."}
	if is_at_war(attacker_id, defender_id):
		return {"ok": false, "message": "Those realms are already at war."}
	var war := {
		"id": next_id(),
		"attacker_id": attacker_id,
		"defender_id": defender_id,
		"goal": "Conquest",
		"reason": reason,
		"started": minute,
		"progress": 0.0,
		"attacker_exhaustion": 0.0,
		"defender_exhaustion": 0.0,
		"active": true,
	}
	wars[war["id"]] = war
	realms[attacker_id]["war_exhaustion"] = minf(1.0, float(realms[attacker_id]["war_exhaustion"]) + 0.04)
	realms[defender_id]["war_exhaustion"] = minf(1.0, float(realms[defender_id]["war_exhaustion"]) + 0.04)
	_post("EVENT", "%s declares war on %s (%s)." % [realms[attacker_id]["name"],
		realms[defender_id]["name"], reason])
	_add_event("war", "%s declares war on %s." % [realms[attacker_id]["name"], realms[defender_id]["name"]])
	return {"ok": true, "message": "War declared."}


func make_peace(war_id: int) -> Dictionary:
	var war: Dictionary = wars.get(war_id, {})
	if war.is_empty() or not bool(war["active"]):
		return {"ok": false, "message": "No active war."}
	war["active"] = false
	war["ended"] = minute
	_post("SUCCESS", "Peace is made between %s and %s." % [realms[war["attacker_id"]]["name"],
		realms[war["defender_id"]]["name"]])
	return {"ok": true, "message": "Peace agreed."}


func player_declare_war(defender_id: int, goal: String) -> Dictionary:
	var realm_id := int(player["affiliated_realm_id"])
	var role := String(player["kingdom_role"])
	if realm_id == 0 or not (role == "KING" or role == "LORD"):
		return {"ok": false, "message": "Only a ruler or lord may declare war."}
	var result := declare_war(realm_id, defender_id, goal)
	if bool(result["ok"]):
		realms[realm_id]["strategy"] = "Attack"
		realms[realm_id]["strategy_target_id"] = _nearest_enemy_settlement(realm_id, defender_id)
	return result


func wars_for(realm_id: int) -> Array:
	var out: Array = []
	for wid in wars:
		var war: Dictionary = wars[wid]
		if bool(war["active"]) and (int(war["attacker_id"]) == realm_id or int(war["defender_id"]) == realm_id):
			out.append(war)
	return out


# ===========================================================================
#  SIMULATION
# ===========================================================================

func update(delta_seconds: float, speed: int = 1) -> void:
	if is_player_captive():
		pass
	var scaled := delta_seconds * WORLD_MINUTES_PER_SECOND * float(maxi(1, speed))
	_accumulator += scaled
	var guard := 0
	while _accumulator >= 1.0 and guard < 90:
		accumulator_step()
		_accumulator -= 1.0
		guard += 1


func advance_minutes(minutes: int) -> void:
	for i in range(maxi(0, minutes)):
		accumulator_step()


func accumulator_step() -> void:
	minute += 1
	_update_travel(1.0)
	var hour := minute / MINUTES_PER_HOUR
	if hour != _last_hour:
		_last_hour = hour
		_hourly_tick()
	var day := minute / MINUTES_PER_DAY
	if day != _last_day:
		_last_day = day
		_daily_tick()
	var month := minute / MINUTES_PER_MONTH
	if month != _last_month:
		_last_month = month
		_monthly_tick()


func _hourly_tick() -> void:
	_move_caravans(1.0)
	_move_armies(1.0)
	for sid in settlements:
		var s: Dictionary = settlements[sid]
		if int(minute) % 360 == 0:
			_recompute_prices(s)
	_tick_messages()


func _daily_tick() -> void:
	_reset_household_days()
	_production_and_consumption()
	_households_tick()
	_taxes()
	_population_tick()
	_security_tick()
	_army_supply()
	_tick_sieges()
	_tick_wars()
	_tick_contracts()
	_tick_diplomacy()
	_ai_tick()
	_check_player_capture()
	if minute >= next_event_minute:
		_trigger_random_event()
		next_event_minute = minute + MINUTES_PER_DAY * _ri(5, 12)
	if int(minute) % 3 == 0:
		_add_event("chronicle", _chronicle_line())


func _monthly_tick() -> void:
	for realm_id in realms:
		var realm: Dictionary = realms[realm_id]
		realm["stability"] = clampf(float(realm["stability"]) + _rf_range(-0.02, 0.02), 0.1, 1.0)
		realm["legitimacy"] = clampf(float(realm["legitimacy"]) + _rf_range(-0.01, 0.015), 0.1, 1.0)
		realm["war_exhaustion"] = clampf(float(realm["war_exhaustion"]) - 0.01, 0.0, 1.0)
	# Refresh the notice board with one or two new offers.
	_generate_contract_offer()
	_generate_contract_offer()


func _production_and_consumption() -> void:
	_tick_workplaces()
	for sid in settlements:
		var s: Dictionary = settlements[sid]
		var pop := float(s["population"])
		var province: Dictionary = provinces[s["province_id"]]
		var terrain_type := int(province["terrain"])
		var fertility := _settlement_fertility(s)
		# Production scales with population and prosperity. This is the rural
		# subsistence layer; urban workshops add specialised production below.
		var labour := pop * (0.6 + float(s["prosperity"]) * 0.5)
		s["stockpile"]["grain"] = int(s["stockpile"]["grain"]) + int(labour * 0.025 * fertility)
		s["stockpile"]["vegetables"] = int(s["stockpile"]["vegetables"]) + int(labour * 0.012 * fertility)
		if terrain_type == TERRAIN_FOREST:
			s["stockpile"]["timber"] = int(s["stockpile"]["timber"]) + int(labour * 0.05)
			s["stockpile"]["meat"] = int(s["stockpile"]["meat"]) + int(labour * 0.02)
		if terrain_type == TERRAIN_HILLS:
			s["stockpile"]["iron"] = int(s["stockpile"]["iron"]) + int(labour * 0.02)
			s["stockpile"]["stone"] = int(s["stockpile"]["stone"]) + int(labour * 0.03)
		if terrain_type == TERRAIN_PLAINS:
			s["stockpile"]["horses"] = int(s["stockpile"]["horses"]) + _ri(0, 1)
		# Consumption.
		var need_grain := int(ceil(pop * 0.055))
		var need_veg := int(ceil(pop * 0.02))
		var grain := int(s["stockpile"]["grain"])
		var veg := int(s["stockpile"]["vegetables"])
		s["stockpile"]["grain"] = maxi(0, grain - need_grain)
		s["stockpile"]["vegetables"] = maxi(0, veg - need_veg)
		var shortage := grain < need_grain or veg < need_veg
		s["food_security"] = clampf(float(s["stockpile"]["grain"]) / maxf(1.0, pop * 6.0), 0.0, 1.0)
		if shortage:
			s["unrest"] = clampf(float(s["unrest"]) + 0.012, 0.0, 1.0)
			s["prosperity"] = clampf(float(s["prosperity"]) - 0.006, 0.0, 1.0)
			s["food_security"] = maxf(0.0, float(s["food_security"]) - 0.04)
		else:
			s["food_security"] = clampf(float(s["food_security"]) + 0.008, 0.0, 1.0)
		if int(minute) % 30 == 0:
			_recompute_prices(s)


func _reset_household_days() -> void:
	for hid in households:
		var household: Dictionary = households[hid]
		household["last_income"] = 0.0
		household["last_expense"] = 0.0


func _pay_wage(person_id: int, amount: float) -> void:
	if amount <= 0.0:
		return
	var person: Dictionary = people.get(person_id, {})
	if person.is_empty():
		return
	person["wealth"] = float(person.get("wealth", 0.0)) + amount * 0.2
	person["wage"] = amount
	var household_id := int(person.get("household_id", 0))
	if households.has(household_id):
		var household: Dictionary = households[household_id]
		household["wealth"] = float(household.get("wealth", 0.0)) + amount
		household["last_income"] = float(household.get("last_income", 0.0)) + amount


func _tick_workplaces() -> void:
	for wid in workplaces:
		var workplace: Dictionary = workplaces[wid]
		var sid := int(workplace.get("settlement_id", 0))
		if not settlements.has(sid):
			continue
		var s: Dictionary = settlements[sid]
		var workers: Array = workplace.get("workers", [])
		var labor := float(workers.size())
		var recipe: Dictionary = RECIPES.get(String(workplace.get("type", "")), {})
		var disrupted_until := int(workplace.get("disrupted_until", 0))
		if recipe.is_empty() or labor <= 0.0 or disrupted_until > minute:
			workplace["last_output"] = 0
			workplace["last_efficiency"] = 0.0
			if disrupted_until > minute:
				workplace["last_output_text"] = "Disrupted"
			elif labor <= 0.0:
				workplace["last_output_text"] = "No workers"
			else:
				workplace["last_output_text"] = "Idle"
			continue
		var efficiency := 1.0
		var inputs: Dictionary = recipe.get("inputs", {})
		for good in inputs:
			var needed := int(ceil(float(inputs[good]) * labor))
			if needed <= 0:
				continue
			var available := int(s["stockpile"].get(good, 0))
			efficiency = minf(efficiency, float(available) / float(needed))
		if efficiency <= 0.0:
			workplace["last_output"] = 0
			workplace["last_efficiency"] = 0.0
			workplace["last_output_text"] = "Awaiting supplies"
			continue
		for good in inputs:
			var needed := int(ceil(float(inputs[good]) * labor * efficiency))
			s["stockpile"][good] = maxi(0, int(s["stockpile"].get(good, 0)) - needed)
		var output_key := String(recipe.get("good", ""))
		var produced := float(recipe.get("yield", 0.0)) * labor * efficiency
		if String(workplace.get("type", "")) in ["Farm", "Orchard", "Pasture"]:
			produced *= _settlement_fertility(s)
		if output_key == "coins":
			var coins := int(floor(produced))
			s["treasury"] = int(s["treasury"]) + coins
			s["prosperity"] = clampf(float(s["prosperity"]) + 0.0005 * efficiency, 0.0, 0.98)
			workplace["last_output"] = coins
			workplace["last_output_text"] = "+%d coins" % coins
		elif output_key == "loyalty":
			var gain := produced * 0.01
			s["loyalty"] = clampf(float(s["loyalty"]) + gain, 0.0, 1.0)
			s["unrest"] = clampf(float(s["unrest"]) - gain * 0.4, 0.0, 1.0)
			var cost := int(ceil(labor * efficiency))
			s["treasury"] = maxi(0, int(s["treasury"]) - cost)
			workplace["last_output"] = int(round(gain * 1000.0))
			workplace["last_output_text"] = "+%d loyalty" % int(round(gain * 100.0))
		elif output_key == "security":
			var gain := produced * 0.01
			s["security"] = clampf(float(s["security"]) + gain, 0.05, 0.98)
			workplace["last_output"] = int(round(gain * 1000.0))
			workplace["last_output_text"] = "+%d security" % int(round(gain * 100.0))
		else:
			workplace["carry"] = float(workplace.get("carry", 0.0)) + produced
			var whole := int(floor(float(workplace["carry"])))
			if whole > 0:
				workplace["carry"] = float(workplace["carry"]) - float(whole)
				s["stockpile"][output_key] = int(s["stockpile"].get(output_key, 0)) + whole
			workplace["last_output"] = whole
			workplace["last_output_text"] = "+%d %s" % [whole, String(GOOD_NAMES.get(output_key, output_key))]
		workplace["last_efficiency"] = efficiency
		var wage_bill := float(workplace.get("wage", 0.35)) * labor
		var paid := minf(wage_bill, float(s["treasury"]))
		s["treasury"] = maxi(0, int(s["treasury"]) - int(ceil(paid)))
		if paid > 0.0 and not workers.is_empty():
			var share := paid / float(workers.size())
			for person_id in workers:
				_pay_wage(int(person_id), share)
		if paid < wage_bill - 0.001:
			workplace["wage_arrears"] = int(workplace.get("wage_arrears", 0)) + 1
			s["unrest"] = clampf(float(s["unrest"]) + 0.001, 0.0, 1.0)
		else:
			workplace["wage_arrears"] = maxi(0, int(workplace.get("wage_arrears", 0)) - 1)


func _households_tick() -> void:
	for hid in households:
		var household: Dictionary = households[hid]
		var sid := int(household.get("settlement_id", 0))
		if not settlements.has(sid):
			continue
		var s: Dictionary = settlements[sid]
		var members: Array = household.get("member_ids", [])
		var employed := 0
		var upkeep := 0.0
		var stipend := 0
		for person_id in members:
			var person: Dictionary = people.get(person_id, {})
			if person.is_empty():
				continue
			var job := String(person.get("employment", "Unemployed"))
			if job not in ["Unemployed", "Child"]:
				employed += 1
			upkeep += 0.12 + float(person.get("age", 30)) / 1600.0
			match job:
				"Merchant":
					stipend += 2
				"Noble":
					stipend += 3
				"Soldier":
					stipend += 1
		if stipend > 0:
			var paid_stipend := mini(stipend, int(s["treasury"]))
			s["treasury"] = int(s["treasury"]) - paid_stipend
			household["wealth"] = float(household.get("wealth", 0.0)) + float(paid_stipend)
			household["last_income"] = float(household.get("last_income", 0.0)) + float(paid_stipend)
		var expense := upkeep * (0.75 + float(s["prosperity"]) * 0.5)
		var paid_food := minf(expense, float(household.get("wealth", 0.0)))
		household["wealth"] = maxf(0.0, float(household.get("wealth", 0.0)) - paid_food)
		household["last_expense"] = paid_food
		var target := clampf(float(s["food_security"]) * 0.8, 0.0, 1.0)
		if paid_food >= expense * 0.8:
			target = clampf(target + 0.2, 0.0, 1.0)
		household["food_security"] = move_toward(float(household.get("food_security", 0.6)), target, 0.035)
		household["employed"] = employed
		if float(household["food_security"]) < 0.25:
			s["unrest"] = clampf(float(s["unrest"]) + 0.0004, 0.0, 1.0)
			household["loyalty"] = clampf(float(household.get("loyalty", 0.6)) - 0.0015, 0.0, 1.0)
		else:
			household["loyalty"] = clampf(float(household.get("loyalty", 0.6)) + 0.0008, 0.0, 1.0)
		var food_ok := float(household["food_security"]) > 0.3 and paid_food >= expense * 0.5
		for person_id in members:
			var person: Dictionary = people.get(person_id, {})
			if person.is_empty() or not bool(person.get("alive", true)):
				continue
			var needs: Dictionary = person.get("needs", {})
			if food_ok:
				needs["hunger"] = maxf(0.0, float(needs.get("hunger", 0.2)) - 0.18)
			else:
				needs["hunger"] = minf(1.0, float(needs.get("hunger", 0.2)) + 0.08)
			needs["rest"] = clampf(float(needs.get("rest", 0.2)) + 0.08, 0.0, 1.0)
			needs["social"] = clampf(float(needs.get("social", 0.2))
				+ (0.04 if employed > 0 else -0.02), 0.0, 1.0)
			needs["safety"] = move_toward(float(needs.get("safety", 0.1)),
				1.0 - float(s["security"]), 0.04)
			var stress := float(needs["hunger"]) + float(needs["safety"])
			person["health"] = clampi(int(person.get("health", 100)) + (1 if stress < 0.8 else -1), 0, 100)
			if employed > 0:
				person["wealth"] = float(person.get("wealth", 0.0)) + 0.05


func person_activity(person: Dictionary) -> String:
	if person.is_empty():
		return "Unknown"
	if int(person.get("id", 0)) == int(player.get("person_id", 0)):
		return "Leading the party" if bool(player.get("traveling", false)) else "At the inn"
	if bool(person.get("party_member", false)):
		return "Travelling with your party"
	var hour := int((minute % MINUTES_PER_DAY) / MINUTES_PER_HOUR)
	var age := int(person.get("age", 30))
	if age < 14:
		if hour < 6 or hour >= 22:
			return "Sleeping"
		return "Playing"
	var job := String(person.get("employment", "Unemployed"))
	if job == "Noble":
		return "Holding court" if hour >= 9 and hour < 17 else "At leisure"
	if job == "Soldier":
		return "On duty" if hour >= 7 and hour < 21 else "Resting in barracks"
	if job == "Merchant":
		return "Trading at the market" if hour >= 8 and hour < 19 else "At home"
	if hour < 6 or hour >= 22:
		return "Sleeping"
	if hour >= 7 and hour < 18 and int(person.get("workplace_id", 0)) != 0:
		var workplace: Dictionary = workplaces.get(int(person["workplace_id"]), {})
		if not workplace.is_empty():
			return "Working at %s" % String(workplace.get("name", "workplace"))
	if job == "Unemployed":
		return "Seeking work"
	if hour >= 18 and hour < 21:
		return "At the tavern"
	return "At home"


func _trigger_random_event() -> void:
	var sids: Array = settlements.keys()
	if sids.is_empty():
		return
	var sid: int = _pick(sids)
	var s: Dictionary = settlements[sid]
	var pop := float(s["population"])
	var text := ""
	match _ri(0, 7):
		0:
			s["prosperity"] = clampf(float(s["prosperity"]) + 0.02, 0.0, 0.98)
			s["unrest"] = clampf(float(s["unrest"]) - 0.03, 0.0, 1.0)
			text = "A harvest festival brightens %s." % s["name"]
		1:
			var lost := int(float(s["stockpile"].get("timber", 0)) * 0.25)
			s["stockpile"]["timber"] = maxi(0, int(s["stockpile"].get("timber", 0)) - lost)
			s["treasury"] = maxi(0, int(s["treasury"]) - _ri(40, 140))
			s["prosperity"] = clampf(float(s["prosperity"]) - 0.035, 0.0, 0.98)
			text = "Fire sweeps a storehouse in %s." % s["name"]
		2:
			var lost_people := maxi(1, int(round(pop * 0.02)))
			s["population"] = maxi(4, int(s["population"]) - lost_people)
			s["food_security"] = clampf(float(s["food_security"]) - 0.08, 0.0, 1.0)
			s["unrest"] = clampf(float(s["unrest"]) + 0.04, 0.0, 1.0)
			text = "A fever spreads through %s." % s["name"]
		3:
			var bonus := int(round(pop * 0.6))
			s["stockpile"]["grain"] = int(s["stockpile"]["grain"]) + bonus
			s["food_security"] = clampf(float(s["food_security"]) + 0.06, 0.0, 1.0)
			text = "A bumper harvest fills the granaries of %s." % s["name"]
		4:
			var stolen := mini(int(s["treasury"]), _ri(60, 220))
			s["treasury"] = int(s["treasury"]) - stolen
			s["security"] = clampf(float(s["security"]) - 0.05, 0.05, 0.98)
			s["unrest"] = clampf(float(s["unrest"]) + 0.03, 0.0, 1.0)
			text = "Bandits raid the outskirts of %s." % s["name"]
		5:
			var trade_gain := int(round(float(s["market_wealth"]) * 0.2))
			s["market_wealth"] = int(s["market_wealth"]) + trade_gain
			s["prosperity"] = clampf(float(s["prosperity"]) + 0.03, 0.0, 0.98)
			text = "A trade boom brings caravans to %s." % s["name"]
		6:
			var mine_id := 0
			for wid in workplaces:
				var workplace: Dictionary = workplaces[wid]
				if int(workplace.get("settlement_id", 0)) == sid \
						and String(workplace.get("type", "")) == "Mine":
					mine_id = int(wid)
					break
			if mine_id != 0:
				workplaces[mine_id]["disrupted_until"] = minute + MINUTES_PER_DAY * _ri(2, 5)
				text = "A mine collapse halts work near %s." % s["name"]
			else:
				s["treasury"] = maxi(0, int(s["treasury"]) - _ri(50, 160))
				text = "A warehouse collapse costs %s dearly." % s["name"]
		7:
			var realm: Dictionary = realms[int(s["realm_id"])]
			realm["stability"] = clampf(float(realm["stability"]) + 0.03, 0.1, 1.0)
			realm["legitimacy"] = clampf(float(realm["legitimacy"]) + 0.02, 0.1, 1.0)
			s["unrest"] = clampf(float(s["unrest"]) - 0.025, 0.0, 1.0)
			text = "A noble wedding is celebrated in %s." % s["name"]
	_post("EVENT", text)
	_add_event("event", text)


func _taxes() -> void:
	for sid in settlements:
		var s: Dictionary = settlements[sid]
		var realm: Dictionary = realms[s["realm_id"]]
		var tax_level := int(realm["laws"].get("taxation", 1))
		var tax_rate: float = [0.03, 0.06, 0.09, 0.13][clampi(tax_level, 0, 3)]
		var base: float = float(s["population"]) * (1.4 + float(s["prosperity"])) * tax_rate
		var tax := int(base)
		s["treasury"] = int(s["treasury"]) + tax * 40 / 100
		realm["treasury"] = int(realm["treasury"]) + tax * 60 / 100
		# Higher taxes cost loyalty.
		if tax_level >= 2:
			s["loyalty"] = clampf(float(s["loyalty"]) - 0.0018 * tax_level, 0.0, 1.0)
		s["unrest"] = clampf(float(s["unrest"]) + 0.0004 * tax_level - 0.0008 * float(s["security"]), 0.0, 1.0)


func _population_tick() -> void:
	for sid in settlements:
		var s: Dictionary = settlements[sid]
		var growth := 0.00018
		if float(s["food_security"]) > 0.5 and float(s["unrest"]) < 0.5 and float(s["security"]) > 0.4:
			growth = 0.00042
		elif float(s["food_security"]) < 0.25 or float(s["unrest"]) > 0.75:
			growth = -0.0008
		s["population"] = maxi(4, int(round(float(s["population"]) * (1.0 + growth))))
		s["households"] = maxi(1, int(s["population"]) / 4)


func _security_tick() -> void:
	for sid in settlements:
		var s: Dictionary = settlements[sid]
		var drift := 0.0012 * (float(s["prosperity"]) - 0.5) - 0.0016 * float(s["unrest"])
		s["security"] = clampf(float(s["security"]) + drift + _rf_range(-0.0015, 0.0015), 0.05, 0.98)
		s["unrest"] = clampf(float(s["unrest"]) - 0.0009 * float(s["security"]) + 0.0004, 0.0, 1.0)
		s["prosperity"] = clampf(float(s["prosperity"]) + 0.0006 * float(s["security"])
			- 0.0004 * float(s["unrest"]), 0.05, 0.98)
		s["loyalty"] = clampf(float(s["loyalty"]) + 0.0004 * (float(s["prosperity"]) - float(s["unrest"])), 0.0, 1.0)


func _army_supply() -> void:
	for aid in armies:
		var army: Dictionary = armies[aid]
		if int(army["soldiers"]) <= 0:
			continue
		var sid := int(army["current_settlement_id"])
		if bool(army["garrison"]) and sid != 0 and settlements.has(sid):
			var s: Dictionary = settlements[sid]
			var need := int(ceil(float(army["soldiers"]) * 0.02))
			var grain := int(s["stockpile"]["grain"])
			s["stockpile"]["grain"] = maxi(0, grain - need)
			army["supply"] = clampf(float(s["stockpile"]["grain"]) / maxf(1.0, float(s["population"]) * 2.0), 0.0, 1.0)
			continue
		army["supply"] = clampf(float(army["supply"]) - 0.018, 0.0, 1.0)
		if float(army["supply"]) < 0.2:
			army["days_without_food"] = int(army["days_without_food"]) + 1
			army["soldiers"] = maxi(0, int(army["soldiers"]) - _ri(1, 4))
			army["morale"] = clampf(float(army["morale"]) - 0.02, 0.0, 1.0)
		else:
			army["days_without_food"] = 0
			army["morale"] = clampf(float(army["morale"]) + 0.004, 0.0, 1.0)


func _move_armies(_days: float) -> void:
	for aid in armies:
		var army: Dictionary = armies[aid]
		if bool(army["garrison"]) or bool(army["player_commanded"]):
			continue
		if bool(army["routed"]) or int(army["soldiers"]) <= 0:
			continue
		var route: Array = army["route"]
		if route.is_empty():
			continue
		var idx := int(army["route_index"])
		if idx >= route.size() - 1:
			_army_arrived(army)
			continue
		var a_id := int(route[idx])
		var b_id := int(route[idx + 1])
		if not settlements.has(a_id) or not settlements.has(b_id):
			continue
		var a: Dictionary = settlements[a_id]
		var b: Dictionary = settlements[b_id]
		var distance := Vector2(float(a["x"]), float(a["y"])).distance_to(
			Vector2(float(b["x"]), float(b["y"])))
		var speed := 42.0 * (0.7 + float(army["morale"]) * 0.4) / maxf(1.0, float(army["soldiers"]) / 120.0)
		army["progress"] = float(army["progress"]) + speed / maxf(24.0, distance)
		army["x"] = lerpf(float(a["x"]), float(b["x"]), clampf(float(army["progress"]), 0.0, 1.0))
		army["y"] = lerpf(float(a["y"]), float(b["y"]), clampf(float(army["progress"]), 0.0, 1.0))
		army["state"] = "TRAVELING"
		if float(army["progress"]) >= 1.0:
			army["progress"] = 0.0
			army["route_index"] = idx + 1
			army["current_settlement_id"] = b_id
			if int(army["route_index"]) >= route.size() - 1:
				_army_arrived(army)


func _army_arrived(army: Dictionary) -> void:
	var sid := int(army["current_settlement_id"])
	if sid == 0 or not settlements.has(sid):
		return
	var s: Dictionary = settlements[sid]
	army["route"] = []
	army["route_index"] = 0
	army["progress"] = 0.0
	if int(s["realm_id"]) == int(army["realm_id"]):
		army["state"] = "MUSTERED"
		army["order"] = "Defend"
		army["destination_settlement_id"] = 0
		return
	# Hostile destination: siege it.
	army["state"] = "ENGAGED"
	army["order"] = "Siege"
	if not is_at_war(int(army["realm_id"]), int(s["realm_id"])):
		declare_war(int(army["realm_id"]), int(s["realm_id"]), "Border raid")
	var siege := {
		"id": next_id(),
		"settlement_id": sid,
		"attacker_realm_id": int(army["realm_id"]),
		"army_id": int(army["id"]),
		"progress": 0.0,
		"days": 0,
		"active": true,
	}
	sieges[siege["id"]] = siege
	s["unrest"] = clampf(float(s["unrest"]) + 0.08, 0.0, 1.0)
	_add_event("war", "%s besieges %s." % [realms[army["realm_id"]]["name"], s["name"]])
	_post("EVENT", "%s is under siege!" % s["name"])


func _tick_sieges() -> void:
	for siege_id in sieges.keys():
		var siege: Dictionary = sieges[siege_id]
		if not bool(siege["active"]):
			continue
		var sid := int(siege["settlement_id"])
		var s: Dictionary = settlements[sid]
		var army: Dictionary = armies.get(int(siege["army_id"]), {})
		if army.is_empty() or int(army["soldiers"]) <= 0:
			siege["active"] = false
			continue
		siege["days"] = int(siege["days"]) + 1
		var defence := float(s["garrison"]) + float(s["fortification"]) * 18.0 + float(s["security"]) * 20.0
		var attack := float(army["soldiers"]) * (0.5 + float(army["morale"]) * 0.6)
		siege["progress"] = clampf(float(siege["progress"]) + attack / maxf(1.0, defence) * 0.12, 0.0, 1.0)
		# Attrition.
		army["soldiers"] = maxi(0, int(army["soldiers"]) - _ri(0, 2))
		s["garrison"] = maxi(0, int(s["garrison"]) - _ri(0, 1))
		if float(siege["progress"]) >= 1.0:
			_capture_settlement(sid, int(siege["attacker_realm_id"]))
			siege["active"] = false


func _capture_settlement(settlement_id: int, realm_id: int) -> void:
	var s: Dictionary = settlements[settlement_id]
	var old_realm := int(s["realm_id"])
	s["realm_id"] = realm_id
	s["occupying_realm_id"] = 0
	s["unrest"] = clampf(float(s["unrest"]) + 0.15, 0.0, 1.0)
	s["loyalty"] = clampf(float(s["loyalty"]) - 0.2, 0.0, 1.0)
	if realms.has(old_realm):
		realms[old_realm]["settlement_ids"].erase(settlement_id)
	if realms.has(realm_id):
		realms[realm_id]["settlement_ids"].append(settlement_id)
		realms[realm_id]["treasury"] = int(realms[realm_id]["treasury"]) + int(s["treasury"]) / 2
	_add_event("war", "%s falls to %s." % [s["name"], realms[realm_id]["name"]])
	_post("EVENT", "%s has fallen to %s!" % [s["name"], realms[realm_id]["name"]])
	# End wars when a capital is taken.
	if int(realms[old_realm]["capital_settlement_id"]) == settlement_id:
		for wid in wars:
			var war: Dictionary = wars[wid]
			if bool(war["active"]) and (int(war["attacker_id"]) == old_realm or int(war["defender_id"]) == old_realm):
				war["active"] = false
		realms[old_realm]["capital_settlement_id"] = _rebuild_capital(old_realm)


func _rebuild_capital(realm_id: int) -> int:
	for sid in settlements:
		if int(settlements[sid]["realm_id"]) == realm_id:
			return int(sid)
	return 0


func _tick_wars() -> void:
	for wid in wars:
		var war: Dictionary = wars[wid]
		if not bool(war["active"]):
			continue
		var a := int(war["attacker_id"])
		var b := int(war["defender_id"])
		war["attacker_exhaustion"] = clampf(float(war["attacker_exhaustion"]) + 0.0025, 0.0, 1.0)
		war["defender_exhaustion"] = clampf(float(war["defender_exhaustion"]) + 0.003, 0.0, 1.0)
		realms[a]["war_exhaustion"] = war["attacker_exhaustion"]
		realms[b]["war_exhaustion"] = war["defender_exhaustion"]
		var a_armies := _realm_field_strength(a)
		var b_armies := _realm_field_strength(b)
		var ratio := float(a_armies) / maxf(1.0, float(a_armies + b_armies))
		war["progress"] = clampf(float(war["progress"]) + (ratio - 0.5) * 0.012, 0.0, 1.0)
		# Peace when exhausted, or when one side is clearly winning.
		if (float(war["attacker_exhaustion"]) > 0.85 and float(war["defender_exhaustion"]) > 0.6) \
				or (float(war["progress"]) > 0.95 and _rf() < 0.15):
			make_peace(int(wid))
		# AI peace offers.
		elif float(war["attacker_exhaustion"]) > 0.7 and _rf() < 0.03:
			make_peace(int(wid))


func _realm_field_strength(realm_id: int) -> int:
	var total := 0
	for aid in armies:
		var army: Dictionary = armies[aid]
		if int(army["realm_id"]) == realm_id and not bool(army["garrison"]) and bool(army["alive"] if army.has("alive") else true):
			total += int(army["soldiers"])
	return total


func _tick_diplomacy() -> void:
	for realm_id in realms:
		var realm: Dictionary = realms[realm_id]
		var diplomacy: Dictionary = realm.get("diplomacy", {})
		for other_id in diplomacy.keys():
			var relation := int(diplomacy[other_id])
			if is_at_war(int(realm_id), int(other_id)):
				relation -= 1
			else:
				relation += 1 if relation < 0 else 0
			diplomacy[other_id] = clampi(relation, -100, 100)
		realm["diplomacy"] = diplomacy


func _tick_contracts() -> void:
	for cid in contracts.keys():
		var contract: Dictionary = contracts[cid]
		if String(contract["status"]) not in ["OPEN", "ACTIVE"]:
			continue
		if int(minute) > int(contract["deadline"]):
			if String(contract["status"]) == "ACTIVE":
				_fail_contract(contract, "deadline passed")
			else:
				contract["status"] = "EXPIRED"
	if contracts.size() < 10 and int(minute) % (MINUTES_PER_DAY * 2) == 0:
		_generate_contract_offer()


func _generate_contract_offer() -> void:
	var sids: Array = settlements.keys()
	if sids.is_empty():
		return
	var issuer: Dictionary = settlements[_pick(sids)]
	var dest_id := _nearest_other_settlement(int(issuer["id"]))
	if dest_id == 0:
		return
	var kind: String = _pick(CONTRACT_TYPES.slice(0, 5))
	var reward := _ri(25, 110)
	var contract := {
		"id": next_id(),
		"type": kind,
		"issuer_id": issuer["id"],
		"destination_id": dest_id,
		"created": minute,
		"deadline": minute + MINUTES_PER_DAY * _ri(4, 12),
		"reward": reward,
		"penalty": int(reward * 0.4),
		"good": _pick(PLAYER_CARGO_GOODS),
		"quantity": _ri(2, 8),
		"status": "OPEN",
		"taker": 0,
		"description": "",
		"progress": 0.0,
	}
	contract["description"] = _contract_description(contract)
	contracts[contract["id"]] = contract


func _tick_diplomacy_relations() -> void:
	pass


# ===========================================================================
#  AI
# ===========================================================================

func _ai_tick() -> void:
	for realm_id in realms:
		var realm: Dictionary = realms[realm_id]
		realm["ai_cooldown"] = int(realm["ai_cooldown"]) - 1
		if int(realm["ai_cooldown"]) > 0:
			continue
		realm["ai_cooldown"] = _ri(4, 12)
		# Pick a strategy based on treasury, armies and war state.
		var wars_now := wars_for(realm_id)
		if not wars_now.is_empty():
			realm["strategy"] = "Attack"
			var war: Dictionary = wars_now[0]
			var enemy_id := int(war["defender_id"]) if int(war["attacker_id"]) == realm_id else int(war["attacker_id"])
			realm["strategy_target_id"] = _nearest_enemy_settlement(realm_id, enemy_id)
			realm["strategy_reason"] = "Press the war against " + String(realms[enemy_id]["name"])
		elif int(realm["treasury"]) > 14000:
			realm["strategy"] = "Consolidate"
			realm["strategy_reason"] = "Fill the treasury and rebuild"
		else:
			# Occasionally push a claim on a weak neighbour.
			var target := _weakest_neighbour(realm_id)
			if target != 0 and _rf() < 0.25:
				realm["strategy"] = "Attack"
				realm["strategy_target_id"] = target
				realm["strategy_reason"] = "Claim a prosperous border settlement"
			else:
				realm["strategy"] = "Patrol"
				realm["strategy_reason"] = "Keep the roads safe"
		# Move the field army toward the strategy target.
		var army_id := int(realm["field_army_id"])
		if armies.has(army_id) and realm["strategy"] == "Attack":
			var army: Dictionary = armies[army_id]
			var target_id := int(realm["strategy_target_id"])
			if target_id != 0 and int(army["soldiers"]) > 30:
				army["order"] = "Attack"
				army["destination_settlement_id"] = target_id
				army["route"] = road_path(int(army["current_settlement_id"]), target_id)
				army["route_index"] = 0
				army["progress"] = 0.0
				army["state"] = "TRAVELING"


func _nearest_enemy_settlement(realm_id: int, enemy_realm: int) -> int:
	var capital := int(realms[realm_id]["capital_settlement_id"])
	var best := 0
	var best_dist := INF
	for sid in settlements:
		var s: Dictionary = settlements[sid]
		if int(s["realm_id"]) != enemy_realm:
			continue
		var c: Dictionary = settlements[capital]
		var d := Vector2(float(s["x"]), float(s["y"])).distance_to(
			Vector2(float(c["x"]), float(c["y"])))
		if d < best_dist:
			best_dist = d
			best = int(sid)
	return best


func _weakest_neighbour(realm_id: int) -> int:
	var best := 0
	var best_score := -INF
	for sid in settlements:
		var s: Dictionary = settlements[sid]
		if int(s["realm_id"]) == realm_id:
			continue
		if is_at_war(realm_id, int(s["realm_id"])):
			continue
		var score := float(s["prosperity"]) * 100.0 + float(s["population"]) * 0.4 \
			- float(s["garrison"]) - float(s["fortification"]) * 20.0
		if score > best_score and _rf() < 0.5:
			best_score = score
			best = int(sid)
	return best


# ===========================================================================
#  CARAVANS
# ===========================================================================

func _move_caravans(days: float) -> void:
	for cid in caravans:
		var caravan: Dictionary = caravans[cid]
		if String(caravan["state"]) == "DESTROYED":
			continue
		var route: Array = caravan["route"]
		if route.size() < 2:
			_caravan_arrive(caravan)
			continue
		var idx := int(caravan["route_index"])
		if idx >= route.size() - 1:
			_caravan_arrive(caravan)
			continue
		var a_id := int(route[idx])
		var b_id := int(route[idx + 1])
		if not settlements.has(a_id) or not settlements.has(b_id):
			continue
		var a: Dictionary = settlements[a_id]
		var b: Dictionary = settlements[b_id]
		var distance := Vector2(float(a["x"]), float(a["y"])).distance_to(
			Vector2(float(b["x"]), float(b["y"])))
		var road := road_between(a_id, b_id)
		if not road.is_empty() and bool(road["blocked"]):
			caravan["state"] = "BLOCKED"
			continue
		caravan["state"] = "TRAVELING"
		caravan["progress"] = float(caravan["progress"]) + (28.0 * days) / maxf(30.0, distance)
		caravan["x"] = lerpf(float(a["x"]), float(b["x"]), clampf(float(caravan["progress"]), 0.0, 1.0))
		caravan["y"] = lerpf(float(a["y"]), float(b["y"]), clampf(float(caravan["progress"]), 0.0, 1.0))
		if float(caravan["progress"]) >= 1.0:
			caravan["progress"] = 0.0
			caravan["route_index"] = idx + 1
			caravan["current_settlement_id"] = b_id
			if int(caravan["route_index"]) >= route.size() - 1:
				_caravan_arrive(caravan)


func _caravan_arrive(caravan: Dictionary) -> void:
	var sid := int(caravan["current_settlement_id"])
	if sid == 0 or not settlements.has(sid):
		return
	var s: Dictionary = settlements[sid]
	var good := String(caravan["good"])
	var qty := int(caravan["quantity"])
	if qty > 0:
		var revenue := sell_price(sid, good) * qty
		s["stockpile"][good] = int(s["stockpile"][good]) + qty
		caravan["lifetime_profit"] = int(caravan["lifetime_profit"]) + revenue - int(caravan["cargo_cost_basis"])
		caravan["completed_trips"] = int(caravan["completed_trips"]) + 1
		_recompute_prices(s)
	# Restock and choose a new destination after a short stay.
	caravan["quantity"] = _ri(4, 16)
	caravan["cargo_cost_basis"] = int(GOOD_BASE[good]) * int(caravan["quantity"])
	var next_id := _nearest_other_settlement(sid)
	if next_id != 0:
		caravan["route"] = road_path(sid, next_id)
		caravan["route_index"] = 0
		caravan["progress"] = 0.0
		caravan["destination_settlement_id"] = next_id
		caravan["state"] = "TRAVELING"
	else:
		caravan["state"] = "IDLE"


# ===========================================================================
#  CAPTIVITY / DEFEAT
# ===========================================================================

func resolve_player_defeat(captor_realm_id: int = 0) -> Dictionary:
	var severity := "WOUNDED"
	var roll := _rf()
	if roll > 0.82:
		severity = "CAPTURED"
	elif roll > 0.55:
		severity = "ROUTED"
	match severity:
		"CAPTURED":
			player["captive_until"] = minute + MINUTES_PER_DAY * _ri(2, 5)
			player["captor_realm_id"] = captor_realm_id
			player["ransom"] = _ri(40, 120)
			player["health"] = 25
			_post("ERROR", "You are captured! Ransom: %d coins." % player["ransom"])
		"ROUTED":
			player["health"] = 20
			player["coins"] = maxi(0, int(player["coins"]) - int(player["coins"]) / 4)
			_post("ERROR", "Your party is routed and scattered.")
		_:
			player["health"] = 15
			_post("ERROR", "You are wounded and barely escape.")
	player["traveling"] = false
	return {"ok": true, "message": severity.capitalize()}


func pay_ransom() -> Dictionary:
	if not is_player_captive():
		return {"ok": false, "message": "You are not captive."}
	var ransom := int(player["ransom"])
	if int(player["coins"]) < ransom:
		return {"ok": false, "message": "You need %d coins." % ransom}
	player["coins"] = int(player["coins"]) - ransom
	player["captive_until"] = 0
	player["captor_realm_id"] = 0
	player["ransom"] = 0
	_post("SUCCESS", "Ransom paid. You are free.")
	return {"ok": true, "message": "Ransom paid."}


func _check_player_capture() -> void:
	if is_player_captive() and minute >= int(player["captive_until"]):
		player["captive_until"] = 0
		player["captor_realm_id"] = 0
		player["ransom"] = 0
		_post("INFO", "You are released from captivity.")


# ===========================================================================
#  MESSAGES / EVENTS
# ===========================================================================

func _post(kind: String, text: String) -> void:
	last_event_id += 1
	messages.append({"id": last_event_id, "type": kind, "text": text, "ttl": 12})
	while messages.size() > 40:
		messages.pop_front()


func _tick_messages() -> void:
	for m in messages:
		m["ttl"] = int(m["ttl"]) - 1
	messages = messages.filter(func(m): return int(m["ttl"]) > 0)


func _add_event(kind: String, text: String) -> void:
	last_event_id += 1
	events.append({"id": last_event_id, "minute": minute, "type": kind, "text": text})
	while events.size() > 240:
		events.pop_front()


func _chronicle_line() -> String:
	if _rf() < 0.5:
		var sid: int = _pick(settlements.keys())
		var s: Dictionary = settlements[sid]
		return "Travellers report %s is %s." % [s["name"], "prospering" if float(s["prosperity"]) > 0.55 else "struggling"]
	var wid: int = _pick(realms.keys())
	return "%s levies another round of taxes." % realms[wid]["name"]


# ===========================================================================
#  VIEW HELPERS
# ===========================================================================

func date_label() -> String:
	var year := minute / MINUTES_PER_YEAR
	var month := (minute % MINUTES_PER_YEAR) / MINUTES_PER_MONTH
	var day := (minute % MINUTES_PER_MONTH) / MINUTES_PER_DAY
	var hour := (minute % MINUTES_PER_DAY) / MINUTES_PER_HOUR
	var minute_of_hour := minute % MINUTES_PER_HOUR
	var months := ["Frost", "Rain", "Seed", "Bloom", "Sun", "Ember", "Harvest", "Mist",
		"Frostfall", "Dark", "Snow", "Star"]
	return "%02d:%02d · %d %s · Year %d" % [hour, minute_of_hour, day + 1,
		months[clampi(month, 0, 11)], year + 812]


func realm_of(settlement_id: int) -> Dictionary:
	var s: Dictionary = settlements[settlement_id]
	return realms[s["realm_id"]]


func player_realm() -> Dictionary:
	var rid := int(player["affiliated_realm_id"])
	if rid == 0 or not realms.has(rid):
		return {}
	return realms[rid]


func current_settlement() -> Dictionary:
	return settlements.get(int(player["settlement_id"]), {})


func _travel_estimate(settlement_id: int) -> int:
	if not settlements.has(settlement_id):
		return 0
	var path := road_path(int(player["settlement_id"]), settlement_id)
	var distance := 0.0
	if path.size() >= 2:
		for i in range(path.size() - 1):
			var a: Dictionary = settlements[int(path[i])]
			var b: Dictionary = settlements[int(path[i + 1])]
			distance += Vector2(float(a["x"]), float(a["y"])).distance_to(
				Vector2(float(b["x"]), float(b["y"])))
	else:
		distance = Vector2(float(player["x"]), float(player["y"])).distance_to(
			Vector2(float(settlements[settlement_id]["x"]), float(settlements[settlement_id]["y"])))
	var per_minute := travel_speed_per_hour() * 6.0 / 60.0
	return maxi(1, int(ceil(distance / maxf(0.05, per_minute) / 60.0)))


func award_battle_reputation(amount: int) -> void:
	_award_reputation(amount)


# ===========================================================================
#  SAVE / LOAD
# ===========================================================================

func save_dict() -> Dictionary:
	var saved_realms: Dictionary = realms.duplicate(true)
	for realm_id in saved_realms:
		var colour: Variant = saved_realms[realm_id].get("colour")
		if colour is Color:
			saved_realms[realm_id]["colour"] = "#" + (colour as Color).to_html()
	return {
		"version": 3,
		"seed": seed,
		"minute": minute,
		# Store RNG state as text to avoid JSON's floating-point number precision
		# from changing the next random result after a save/load cycle.
		"rng_state": str(rng.state),
		"id_counter": id_counter,
		"last_event_id": last_event_id,
		"next_event_minute": next_event_minute,
		"realms": saved_realms,
		"provinces": provinces,
		"settlements": settlements,
		"roads": roads,
		"armies": armies,
		"caravans": caravans,
		"people": people,
		"households": households,
		"workplaces": workplaces,
		"wars": wars,
		"sieges": sieges,
		"contracts": contracts,
		"player": player,
		"events": events,
		"messages": messages,
		"terrain": terrain,
		"terrain_cols": terrain_cols,
		"terrain_rows": terrain_rows,
		"bounds": {"x": bounds.position.x, "y": bounds.position.y, "w": bounds.size.x, "h": bounds.size.y},
		"accumulator": _accumulator,
		"last_hour": _last_hour,
		"last_day": _last_day,
		"last_month": _last_month,
	}


static func from_save_dict(data: Dictionary) -> CampaignWorld:
	var world := CampaignWorld.new(int(data.get("seed", 1)))
	world.seed = int(data.get("seed", 1))
	world.minute = int(data.get("minute", 0))
	world.id_counter = int(data.get("id_counter", 0))
	world.last_event_id = int(data.get("last_event_id", 0))
	world.realms = world._normalize(data.get("realms", {}))
	for realm_id in world.realms:
		var colour: Variant = world.realms[realm_id].get("colour")
		if colour is String:
			world.realms[realm_id]["colour"] = Color(String(colour))
	world.provinces = world._normalize(data.get("provinces", {}))
	world.settlements = world._normalize(data.get("settlements", {}))
	world.roads = world._normalize(data.get("roads", []))
	world.armies = world._normalize(data.get("armies", {}))
	world.caravans = world._normalize(data.get("caravans", {}))
	world.people = world._normalize(data.get("people", {}))
	world.households = world._normalize(data.get("households", {}))
	world.workplaces = world._normalize(data.get("workplaces", {}))
	world.wars = world._normalize(data.get("wars", {}))
	world.sieges = world._normalize(data.get("sieges", {}))
	world.contracts = world._normalize(data.get("contracts", {}))
	world._migrate_unavailable_delivery_goods()
	world.player = world._normalize(data.get("player", {}))
	world.events = world._normalize(data.get("events", []))
	world.messages = world._normalize(data.get("messages", []))
	world.terrain = world._normalize(data.get("terrain", []))
	world.terrain_cols = int(data.get("terrain_cols", 48))
	world.terrain_rows = int(data.get("terrain_rows", 30))
	var b: Dictionary = data.get("bounds", {})
	world.bounds = Rect2(float(b.get("x", 0)), float(b.get("y", 0)), float(b.get("w", 1040)), float(b.get("h", 640)))
	world._accumulator = float(data.get("accumulator", 0.0))
	world._last_hour = int(data.get("last_hour", 0))
	world._last_day = int(data.get("last_day", 0))
	world._last_month = int(data.get("last_month", 0))
	world._rebuild_roads()
	world._ensure_social_layer()
	world.next_event_minute = int(data.get("next_event_minute", 0))
	if world.next_event_minute <= world.minute:
		world.next_event_minute = world.minute + CampaignWorld.MINUTES_PER_DAY * 5
	var saved_rng_state: Variant = data.get("rng_state", "")
	if saved_rng_state is String and String(saved_rng_state).is_valid_int():
		world.rng.state = String(saved_rng_state).to_int()
	elif saved_rng_state is int:
		world.rng.state = int(saved_rng_state)
	else:
		# Saves from the previous format did not include RNG state. Keep their
		# established deterministic fallback rather than rejecting those saves.
		world.rng.seed = world.seed + world.minute
	return world


func _migrate_unavailable_delivery_goods() -> void:
	for contract_id in contracts:
		var contract: Dictionary = contracts[contract_id]
		if String(contract.get("type", "")) != "Deliver Goods":
			continue
		var good := String(contract.get("good", "grain"))
		if PLAYER_CARGO_GOODS.has(good):
			continue
		# Earlier campaign versions generated medicine and iron deliveries even
		# though the player could only carry food. Convert those active offers to
		# a deliverable good so existing saves remain playable.
		contract["good"] = "grain"
		var issuer_id := int(contract.get("issuer_id", 0))
		var destination_id := int(contract.get("destination_id", 0))
		if settlements.has(issuer_id) and settlements.has(destination_id):
			contract["description"] = _contract_description(contract)


func _normalize(value: Variant) -> Variant:
	if value is float:
		if is_equal_approx(value, round(value)):
			return int(value)
		return value
	if value is Dictionary:
		var out: Dictionary = {}
		for key in value:
			var resolved: Variant = key
			if key is String and key.is_valid_int():
				resolved = int(key)
			elif key is float and is_equal_approx(key, round(key)):
				resolved = int(key)
			out[resolved] = _normalize(value[key])
		return out
	if value is Array:
		var arr: Array = []
		for item in value:
			arr.append(_normalize(item))
		return arr
	return value


func nearest_settlement_name() -> String:
	var best_name := ""
	var best_dist := INF
	for sid in settlements:
		var s: Dictionary = settlements[sid]
		var d := Vector2(float(s["x"]), float(s["y"])).distance_to(Vector2(float(player["x"]), float(player["y"])))
		if d < best_dist:
			best_dist = d
			best_name = String(s["name"])
	return best_name


func settlement_people(settlement_id: int) -> Array:
	var out: Array = []
	for pid in people:
		var p: Dictionary = people[pid]
		if not bool(p["alive"]) or int(p["settlement_id"]) != settlement_id:
			continue
		if int(p.get("importance", 0)) < 2:
			continue
		out.append(p)
	return out


func local_workplaces(settlement_id: int) -> Array:
	var out: Array = []
	for wid in workplaces:
		var workplace: Dictionary = workplaces[wid]
		if int(workplace.get("settlement_id", 0)) == settlement_id:
			out.append(workplace)
	out.sort_custom(func(a, b): return String(a.get("name", "")) < String(b.get("name", "")))
	return out


func local_households(settlement_id: int) -> Array:
	var out: Array = []
	for hid in households:
		var household: Dictionary = households[hid]
		if int(household.get("settlement_id", 0)) == settlement_id:
			out.append(household)
	return out


func settlement_employment(settlement_id: int) -> Dictionary:
	var adults := 0
	var employed := 0
	var children := 0
	for pid in people:
		var person: Dictionary = people[pid]
		if not bool(person.get("alive", true)) or int(person.get("settlement_id", 0)) != settlement_id:
			continue
		if int(person.get("age", 30)) < 14:
			children += 1
			continue
		adults += 1
		var job := String(person.get("employment", "Unemployed"))
		if job not in ["Unemployed", "Child"]:
			employed += 1
	var local: Array = local_households(settlement_id)
	var wealth := 0.0
	var food := 0.0
	for household in local:
		wealth += float(household.get("wealth", 0.0))
		food += float(household.get("food_security", 0.0))
	if not local.is_empty():
		wealth /= float(local.size())
		food /= float(local.size())
	return {
		"adults": adults,
		"employed": employed,
		"unemployed": maxi(0, adults - employed),
		"children": children,
		"households": local.size(),
		"avg_wealth": wealth,
		"avg_food": food,
	}


func player_titles() -> Array:
	var out: Array = []
	var realm := player_realm()
	if realm.is_empty():
		return out
	var role := String(player["kingdom_role"])
	if role == "KING":
		out.append("Monarch of " + String(realm["name"]))
	elif role == "LORD":
		out.append("Lord of " + String(settlements[int(player["settlement_id"])]["name"]))
	elif role == "MERCENARY":
		out.append("Mercenary Captain")
	return out


func contracts_for_player() -> Array:
	var out: Array = []
	for cid in contracts:
		var c: Dictionary = contracts[cid]
		if String(c["status"]) == "ACTIVE" and int(c["taker"]) == int(player["person_id"]):
			out.append(c)
	return out


func notice_board(settlement_id: int) -> Array:
	var out: Array = []
	for cid in contracts:
		var c: Dictionary = contracts[cid]
		if String(c["status"]) == "OPEN" and int(c["issuer_id"]) == settlement_id:
			out.append(c)
	out.sort_custom(func(a, b): return int(a["reward"]) > int(b["reward"]))
	return out


func armies_at(settlement_id: int) -> Array:
	var out: Array = []
	for aid in armies:
		var army: Dictionary = armies[aid]
		if int(army["current_settlement_id"]) == settlement_id:
			out.append(army)
	return out


func armies_near(x: float, y: float, radius: float = 24.0) -> Array:
	var out: Array = []
	for aid in armies:
		var army: Dictionary = armies[aid]
		if bool(army["garrison"]):
			continue
		if Vector2(float(army["x"]), float(army["y"])).distance_to(Vector2(x, y)) <= radius:
			out.append(army)
	return out


func caravans_near(x: float, y: float, radius: float = 24.0) -> Array:
	var out: Array = []
	for cid in caravans:
		var caravan: Dictionary = caravans[cid]
		if Vector2(float(caravan["x"]), float(caravan["y"])).distance_to(Vector2(x, y)) <= radius:
			out.append(caravan)
	return out


func realm_population(realm_id: int) -> int:
	var total := 0
	for sid in settlements:
		var s: Dictionary = settlements[sid]
		if int(s["realm_id"]) == realm_id:
			total += int(s["population"])
	return total


func realm_settlements(realm_id: int) -> Array:
	var out: Array = []
	for sid in settlements:
		if int(settlements[sid]["realm_id"]) == realm_id:
			out.append(settlements[sid])
	return out


func realm_average(population_key: String, realm_id: int) -> float:
	var list := realm_settlements(realm_id)
	if list.is_empty():
		return 0.0
	var total := 0.0
	for s in list:
		total += float(s[population_key])
	return total / list.size()


func faction_name(realm_id: int) -> String:
	var realm: Dictionary = realms[realm_id]
	var names := ["Crown Loyalists", "Merchant League", "Old Nobility", "Army Command", "Temple Synod"]
	return names[(int(realm["id"]) + int(minute / MINUTES_PER_MONTH)) % names.size()]


func pressure_report(s: Dictionary) -> Dictionary:
	var food := 1.0 - float(s["food_security"])
	var unrest := float(s["unrest"])
	var security := 1.0 - float(s["security"])
	var overall := (food * 0.4 + unrest * 0.35 + security * 0.25)
	var outlook := "Stable"
	if overall > 0.65:
		outlook = "Critical"
	elif overall > 0.45:
		outlook = "Strained"
	elif overall > 0.28:
		outlook = "Watchful"
	var main := "Food"
	if unrest > food and unrest > security:
		main = "Unrest"
	elif security > food:
		main = "Security"
	return {"overall": overall, "outlook": outlook, "main": main}

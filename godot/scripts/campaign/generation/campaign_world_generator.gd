class_name CampaignWorldGenerator
extends RefCounted
## Deterministic generation for the Phase 1–2 sandbox.
##
## Phase 1 creates the political skeleton, 12 settlements plus a hideout,
## 1,000 named people, and 1,000 aggregated background people. Phase 2 adds the
## road graph and 1,000 mobile parties. Markets, AI and production arrive later.

const REALM_SPECS := [
	{"id": "kingdom_arden", "name": "Kingdom of Arden", "short": "Arden", "culture": "ardeni"},
	{"id": "kingdom_balor", "name": "Kingdom of Balor", "short": "Balor", "culture": "baloric"},
	{"id": "kingdom_kestrel", "name": "Kingdom of Kestrel", "short": "Kestrel", "culture": "kestrel"},
]

const CLAN_SPECS := [
	{"id": "clan_arden", "name": "Clan Arden", "kingdom": "kingdom_arden", "culture": "ardeni", "ruling": true, "tier": 6},
	{"id": "clan_ashford", "name": "Clan Ashford", "kingdom": "kingdom_arden", "culture": "ardeni", "ruling": false, "tier": 3},
	{"id": "clan_vale", "name": "Clan Vale", "kingdom": "kingdom_arden", "culture": "ardeni", "ruling": false, "tier": 2},
	{"id": "clan_balor", "name": "Clan Balor", "kingdom": "kingdom_balor", "culture": "baloric", "ruling": true, "tier": 6},
	{"id": "clan_redfern", "name": "Clan Redfern", "kingdom": "kingdom_balor", "culture": "baloric", "ruling": false, "tier": 3},
	{"id": "clan_thorn", "name": "Clan Thorn", "kingdom": "kingdom_balor", "culture": "baloric", "ruling": false, "tier": 2},
	{"id": "clan_kestrel", "name": "Clan Kestrel", "kingdom": "kingdom_kestrel", "culture": "kestrel", "ruling": true, "tier": 5},
	{"id": "clan_greywind", "name": "Clan Greywind", "kingdom": "kingdom_kestrel", "culture": "kestrel", "ruling": false, "tier": 3},
]

const SETTLEMENT_SPECS := [
	{"id": "settlement_arden_vale", "name": "Arden Vale", "kind": "TOWN", "realm": "kingdom_arden", "clan": "clan_arden", "culture": "ardeni", "x": 170.0, "y": 170.0},
	{"id": "settlement_eastwatch", "name": "Eastwatch", "kind": "CASTLE", "realm": "kingdom_arden", "clan": "clan_ashford", "culture": "ardeni", "x": 390.0, "y": 250.0},
	{"id": "settlement_millford", "name": "Millford", "kind": "VILLAGE", "realm": "kingdom_arden", "clan": "clan_vale", "culture": "ardeni", "x": 220.0, "y": 340.0},
	{"id": "settlement_highfield", "name": "Highfield", "kind": "VILLAGE", "realm": "kingdom_arden", "clan": "clan_ashford", "culture": "ardeni", "x": 120.0, "y": 430.0},
	{"id": "settlement_balors_rest", "name": "Balor's Rest", "kind": "TOWN", "realm": "kingdom_balor", "clan": "clan_balor", "culture": "baloric", "x": 1050.0, "y": 150.0},
	{"id": "settlement_westwatch", "name": "Westwatch", "kind": "CASTLE", "realm": "kingdom_balor", "clan": "clan_redfern", "culture": "baloric", "x": 880.0, "y": 270.0},
	{"id": "settlement_southford", "name": "Southford", "kind": "VILLAGE", "realm": "kingdom_balor", "clan": "clan_thorn", "culture": "baloric", "x": 1090.0, "y": 360.0},
	{"id": "settlement_redfen", "name": "Redfen", "kind": "VILLAGE", "realm": "kingdom_balor", "clan": "clan_redfern", "culture": "baloric", "x": 950.0, "y": 470.0},
	{"id": "settlement_kestrel_hold", "name": "Kestrel Hold", "kind": "TOWN", "realm": "kingdom_kestrel", "clan": "clan_kestrel", "culture": "kestrel", "x": 590.0, "y": 620.0},
	{"id": "settlement_dunmoor", "name": "Dunmoor", "kind": "TOWN", "realm": "kingdom_kestrel", "clan": "clan_greywind", "culture": "kestrel", "x": 450.0, "y": 650.0},
	{"id": "settlement_greenmere", "name": "Greenmere", "kind": "VILLAGE", "realm": "kingdom_kestrel", "clan": "clan_kestrel", "culture": "kestrel", "x": 690.0, "y": 690.0},
	{"id": "settlement_stonecross", "name": "Stonecross", "kind": "VILLAGE", "realm": "kingdom_kestrel", "clan": "clan_greywind", "culture": "kestrel", "x": 540.0, "y": 520.0},
	{"id": "settlement_bandit_hollow", "name": "Bandit Hollow", "kind": "HIDEOUT", "realm": "", "clan": "", "culture": "outlaw", "x": 720.0, "y": 80.0},
]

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

const NOTABLE_OCCUPATIONS := ["NOTABLE_HEADMAN", "NOTABLE_MERCHANT", "NOTABLE_ARTISAN", "NOTABLE_GANG"]
const CITIZEN_OCCUPATIONS := ["CITIZEN", "GUARD", "SCHOLAR", "LABORER", "CRIMINAL", "CRAFTER"]

var campaign: Campaign
var registry: CampaignObjectRegistry
var rng: CampaignRng
var _used_names: Dictionary = {}
var _settlements_by_id: Dictionary = {}
var _clans_by_id: Dictionary = {}
var _kingdoms_by_id: Dictionary = {}


func _init(p_campaign: Campaign) -> void:
	campaign = p_campaign
	registry = campaign.registry
	rng = campaign.rng


func generate_minimal() -> Dictionary:
	registry.clear()
	_used_names.clear()
	_settlements_by_id.clear()
	_clans_by_id.clear()
	_kingdoms_by_id.clear()

	_create_kingdoms_and_clans()
	_create_settlements()
	_create_road_links()
	_create_clan_leaders()
	_create_nobles(100)
	_create_notables(150)
	_create_wanderers(74)
	_create_citizens(667)
	_create_player()
	_create_parties()
	_create_background_cohorts()
	_recompute_population()
	_validate_generation()

	campaign.player = {
		"hero_id": String(campaign.player_hero_id),
		"party_id": String(campaign.player_party_id),
		"coins": 250,
		"settlement_id": String(campaign.get_player_hero().settlement_id),
		"party": [],
		"reputation": 0,
		"fate": campaign.player_fate,
	}
	campaign.scenario = {
		"id": "scenario.hungry_road",
		"name": "The Hungry Road",
		"seed": campaign.seed,
		"realms": _kingdoms_by_id.size(),
		"settlements": 12,
		"hideouts": 1,
		"named_people": registry.hero_count(),
		"background_people": registry.background_population(),
		"parties": registry.parties.size(),
		"player_hero_id": String(campaign.player_hero_id),
		"player_party_id": String(campaign.player_party_id),
	}
	return campaign.scenario


func _create_kingdoms_and_clans() -> void:
	for spec in REALM_SPECS:
		var realm: Dictionary = spec
		var kingdom := CampaignKingdom.new(StringName(String(realm["id"])), String(realm["name"]))
		kingdom.culture = StringName(String(realm["culture"]))
		kingdom.treasury = rng.randi_range(&"generation", 300, 900)
		registry.add_kingdom(kingdom)
		_kingdoms_by_id[kingdom.id] = kingdom

	for spec in CLAN_SPECS:
		var clan_spec: Dictionary = spec
		var clan := CampaignClan.new(StringName(String(clan_spec["id"])), String(clan_spec["name"]))
		clan.culture = StringName(String(clan_spec["culture"]))
		clan.kingdom_id = StringName(String(clan_spec["kingdom"]))
		clan.tier = int(clan_spec["tier"])
		clan.is_ruling_clan = bool(clan_spec["ruling"])
		clan.renown = clan.tier * 100 + rng.randi_range(&"generation", 0, 80)
		clan.influence = float(clan.tier * 30 + rng.randi_range(&"generation", 0, 25))
		clan.gold = rng.randi_range(&"generation", 250, 1200)
		registry.add_clan(clan)
		_clans_by_id[clan.id] = clan
		var kingdom := _kingdoms_by_id.get(clan.kingdom_id) as CampaignKingdom
		if kingdom != null:
			kingdom.clan_ids.append(String(clan.id))
			if clan.is_ruling_clan:
				kingdom.ruler_clan_id = clan.id


func _create_settlements() -> void:
	for spec in SETTLEMENT_SPECS:
		var settlement_spec: Dictionary = spec
		var settlement := CampaignSettlement.new(
			StringName(String(settlement_spec["id"])),
			String(settlement_spec["name"]),
			String(settlement_spec["kind"])
		)
		settlement.culture = StringName(String(settlement_spec["culture"]))
		settlement.position = Vector2(float(settlement_spec["x"]), float(settlement_spec["y"]))
		settlement.owner_clan_id = StringName(String(settlement_spec["clan"]))
		settlement.kingdom_id = StringName(String(settlement_spec["realm"]))
		settlement.prosperity = float(rng.randi_range(&"generation", 35, 80))
		settlement.loyalty = float(rng.randi_range(&"generation", 40, 75))
		settlement.security = float(rng.randi_range(&"generation", 35, 75))
		settlement.food_security = rng.randf_range(&"generation", 0.55, 0.92)
		var garrison_size := 0
		match settlement.kind:
			CampaignSettlement.KIND_TOWN:
				garrison_size = rng.randi_range(&"generation", 40, 90)
				settlement.militia = rng.randi_range(&"generation", 20, 50)
			CampaignSettlement.KIND_CASTLE:
				garrison_size = rng.randi_range(&"generation", 90, 160)
				settlement.militia = rng.randi_range(&"generation", 25, 60)
			CampaignSettlement.KIND_VILLAGE:
				garrison_size = rng.randi_range(&"generation", 4, 14)
				settlement.militia = rng.randi_range(&"generation", 10, 30)
			_:
				garrison_size = rng.randi_range(&"generation", 10, 30)
		# Store garrison size temporarily for later party creation
		settlement.garrison = garrison_size
		registry.add_settlement(settlement)
		_settlements_by_id[settlement.id] = settlement
		if settlement.kingdom_id != &"":
			var kingdom := _kingdoms_by_id.get(settlement.kingdom_id) as CampaignKingdom
			if kingdom != null:
				kingdom.settlement_ids.append(String(settlement.id))

	_bind_villages()


func _bind_villages() -> void:
	var bindings := {
		&"settlement_millford": &"settlement_arden_vale",
		&"settlement_highfield": &"settlement_eastwatch",
		&"settlement_southford": &"settlement_balors_rest",
		&"settlement_redfen": &"settlement_westwatch",
		&"settlement_greenmere": &"settlement_kestrel_hold",
		&"settlement_stonecross": &"settlement_dunmoor",
	}
	for village_id in bindings:
		var village := registry.get_settlement(village_id)
		if village != null:
			village.bound_settlement_ids.append(String(bindings[village_id]))


func _create_road_links() -> void:
	var pairs := [
		["settlement_arden_vale", "settlement_eastwatch"],
		["settlement_arden_vale", "settlement_millford"],
		["settlement_arden_vale", "settlement_highfield"],
		["settlement_eastwatch", "settlement_highfield"],
		["settlement_eastwatch", "settlement_millford"],
		["settlement_millford", "settlement_highfield"],
		["settlement_balors_rest", "settlement_westwatch"],
		["settlement_balors_rest", "settlement_southford"],
		["settlement_balors_rest", "settlement_redfen"],
		["settlement_westwatch", "settlement_redfen"],
		["settlement_westwatch", "settlement_southford"],
		["settlement_southford", "settlement_redfen"],
		["settlement_kestrel_hold", "settlement_dunmoor"],
		["settlement_kestrel_hold", "settlement_greenmere"],
		["settlement_kestrel_hold", "settlement_stonecross"],
		["settlement_dunmoor", "settlement_stonecross"],
		["settlement_dunmoor", "settlement_greenmere"],
		["settlement_greenmere", "settlement_stonecross"],
		["settlement_eastwatch", "settlement_westwatch"],
		["settlement_millford", "settlement_stonecross"],
		["settlement_highfield", "settlement_dunmoor"],
		["settlement_arden_vale", "settlement_bandit_hollow"],
		["settlement_bandit_hollow", "settlement_balors_rest"],
		["settlement_bandit_hollow", "settlement_stonecross"],
	]
	for raw_pair in pairs:
		var pair: Array = raw_pair
		campaign.road_links.append({"a": String(pair[0]), "b": String(pair[1])})


func _create_clan_leaders() -> void:
	for raw_clan in registry.clans.values():
		var clan: CampaignClan = raw_clan
		var home := _settlement_for_clan(clan.id)
		var hero := _create_hero("LORD", home, clan, 32, 66)
		hero.is_lord = true
		hero.title = "Clan Leader"
		clan.leader_id = hero.id
		if clan.is_ruling_clan:
			hero.title = "Monarch of " + String((_kingdoms_by_id[clan.kingdom_id] as CampaignKingdom).name)
			var kingdom := _kingdoms_by_id.get(clan.kingdom_id) as CampaignKingdom
			if kingdom != null:
				kingdom.ruler_hero_id = hero.id


func _create_nobles(count: int) -> void:
	var clan_list: Array = registry.clans.values()
	for i in range(count):
		var clan: CampaignClan = clan_list[i % clan_list.size()]
		var home := _settlement_for_clan(clan.id)
		var hero := _create_hero("LORD", home, clan, 18, 58)
		hero.is_lord = true
		hero.title = "Noble of " + String(clan.name)


func _create_notables(count: int) -> void:
	for i in range(count):
		var settlement := _weighted_settlement(false)
		var clan := registry.get_clan(settlement.owner_clan_id)
		var hero := _create_hero(_pick(&"generation", NOTABLE_OCCUPATIONS), settlement, clan, 24, 68)
		hero.is_notable = true
		hero.is_lord = false
		hero.power = rng.randi_range(&"generation", 10, 70)
		hero.title = _notable_title(settlement)


func _create_wanderers(count: int) -> void:
	for i in range(count):
		var settlement := _weighted_settlement(false)
		var hero := _create_hero("WANDERER", settlement, null, 18, 48)
		hero.is_wanderer = true
		hero.title = "Wanderer"
		hero.goal = "Find a worthy company"


func _create_citizens(count: int) -> void:
	for i in range(count):
		var settlement := _weighted_settlement(true)
		var hero := _create_hero(_pick(&"generation", CITIZEN_OCCUPATIONS), settlement, null, 16, 72)
		hero.is_wanderer = false
		hero.title = ""


func _create_player() -> void:
	var start := registry.get_settlement(&"settlement_arden_vale")
	var realm := registry.get_kingdom(&"kingdom_arden")
	var player := _create_hero("WANDERER", start, null, 25, 25)
	player.is_player = true
	player.is_wanderer = true
	player.name = "The Adventurer"
	player.title = "Freelance Adventurer"
	player.gold = 250
	player.goal = "Make a name for yourself"
	player.kingdom_id = realm.id if realm != null else &""
	player.skills = {
		"leadership": 25, "tactics": 20, "steward": 15, "trade": 20,
		"scouting": 30, "riding": 25, "combat": 45, "guile": 35,
		"lore": 30, "craft": 25, "survival": 30,
	}
	campaign.player_hero_id = player.id


func _create_hero(occupation: String, settlement: CampaignSettlement, clan: CampaignClan, min_age: int, max_age: int) -> CampaignHero:
	var id := registry.new_id("hero")
	var gender := "FEMALE" if rng.randf(&"generation") < 0.5 else "MALE"
	var hero := CampaignHero.new(id, _unique_name(gender))
	hero.gender = gender
	hero.culture = settlement.culture
	hero.settlement_id = settlement.id
	hero.clan_id = clan.id if clan != null else &""
	hero.kingdom_id = clan.kingdom_id if clan != null else settlement.kingdom_id
	hero.birth_day = -rng.randi_range(&"generation", min_age, max_age) * CampaignClock.DAYS_PER_YEAR
	hero.occupation = occupation
	hero.traits = {
		"honor": rng.randi_range(&"generation", -2, 2),
		"mercy": rng.randi_range(&"generation", -2, 2),
		"valor": rng.randi_range(&"generation", -2, 2),
		"calculating": rng.randi_range(&"generation", -2, 2),
		"generosity": rng.randi_range(&"generation", -2, 2),
	}
	var skill_floor := 12 if occupation == "CITIZEN" or occupation == "LABORER" else 24
	if occupation == "LORD":
		skill_floor = 32
	hero.skills = {
		"leadership": rng.randi_range(&"generation", skill_floor, skill_floor + 35),
		"tactics": rng.randi_range(&"generation", skill_floor, skill_floor + 32),
		"steward": rng.randi_range(&"generation", skill_floor, skill_floor + 30),
		"trade": rng.randi_range(&"generation", 8, 50),
		"scouting": rng.randi_range(&"generation", 8, 50),
		"riding": rng.randi_range(&"generation", 8, 50),
		"combat": rng.randi_range(&"generation", 8, 55),
		"guile": rng.randi_range(&"generation", 8, 55),
		"lore": rng.randi_range(&"generation", 5, 50),
		"craft": rng.randi_range(&"generation", 5, 50),
		"survival": rng.randi_range(&"generation", 5, 50),
	}
	hero.gold = _gold_for(occupation)
	registry.add_hero(hero)
	if clan != null:
		clan.member_ids.append(String(hero.id))
	return hero


func _gold_for(occupation: String) -> int:
	match occupation:
		"LORD":
			return rng.randi_range(&"generation", 80, 900)
		"NOTABLE_MERCHANT", "NOTABLE_HEADMAN", "NOTABLE_ARTISAN", "NOTABLE_GANG":
			return rng.randi_range(&"generation", 40, 500)
		"WANDERER":
			return rng.randi_range(&"generation", 10, 100)
		_:
			return rng.randi_range(&"generation", 1, 60)


func _notable_title(settlement: CampaignSettlement) -> String:
	match settlement.kind:
		CampaignSettlement.KIND_TOWN:
			return "Notable of " + settlement.name
		CampaignSettlement.KIND_CASTLE:
			return "Steward of " + settlement.name
		_:
			return "Headman of " + settlement.name


func _settlement_for_clan(clan_id: StringName) -> CampaignSettlement:
	for raw_settlement in registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement.owner_clan_id == clan_id:
			return settlement
	var clan := registry.get_clan(clan_id)
	if clan != null:
		for raw_settlement in registry.settlements.values():
			var settlement: CampaignSettlement = raw_settlement
			if settlement.kingdom_id == clan.kingdom_id:
				return settlement
	return registry.get_settlement(&"settlement_arden_vale")


func _weighted_settlement(include_hideout: bool) -> CampaignSettlement:
	var candidates: Array = []
	var weights: Array = []
	for raw_settlement in registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement.is_hideout and not include_hideout:
			continue
		var weight := 1
		match settlement.kind:
			CampaignSettlement.KIND_TOWN:
				weight = 4
			CampaignSettlement.KIND_CASTLE:
				weight = 2
			CampaignSettlement.KIND_VILLAGE:
				weight = 2
			CampaignSettlement.KIND_HIDEOUT:
				weight = 1
		candidates.append(settlement)
		weights.append(weight)
	var total := 0
	for weight in weights:
		total += int(weight)
	var roll := rng.randi_range(&"generation", 1, total)
	var running := 0
	for i in range(candidates.size()):
		running += int(weights[i])
		if roll <= running:
			return candidates[i]
	return candidates[0]


func _create_parties() -> void:
	for raw_hero in registry.heroes.values():
		var hero: CampaignHero = raw_hero
		if hero.is_lord:
			_create_lord_party(hero)
	_create_kind_parties(CampaignMobileParty.KIND_CARAVAN, 100)
	_create_kind_parties(CampaignMobileParty.KIND_VILLAGER, 120)
	_create_kind_parties(CampaignMobileParty.KIND_BANDIT, 180)
	_create_kind_parties(CampaignMobileParty.KIND_PATROL, 150)
	_create_kind_parties(CampaignMobileParty.KIND_MERCENARY, 120)
	_create_kind_parties(CampaignMobileParty.KIND_REBEL, 100)
	_create_kind_parties(CampaignMobileParty.KIND_MILITIA, 121)
	_create_garrison_parties()
	_create_player_party()


func _create_lord_party(hero: CampaignHero) -> void:
	var settlement := registry.get_settlement(hero.settlement_id)
	if settlement == null:
		settlement = _weighted_settlement(false)
	var party := _new_party(
		CampaignMobileParty.KIND_LORD,
		hero.name + "'s Retinue",
		settlement,
		hero.culture,
		hero.clan_id,
		hero.id,
		settlement.id,
		hero.kingdom_id
	)
	party.gold = rng.randi_range(&"generation", 80, 900)
	party.morale = rng.randf_range(&"generation", 55.0, 90.0)
	_fill_troops(party, hero.culture, rng.randi_range(&"generation", 35, 110), true)
	_fill_items(party, party.party_kind)
	registry.add_party(party)


func _create_kind_parties(kind: String, count: int) -> void:
	for index in range(count):
		var settlement := _party_settlement(kind)
		var culture := settlement.culture
		if kind == CampaignMobileParty.KIND_BANDIT or kind == CampaignMobileParty.KIND_REBEL:
			culture = &"outlaw"
		var owner_clan := settlement.owner_clan_id
		if kind == CampaignMobileParty.KIND_BANDIT or kind == CampaignMobileParty.KIND_REBEL or kind == CampaignMobileParty.KIND_MERCENARY:
			owner_clan = &""
		var kingdom := settlement.kingdom_id
		if owner_clan == &"":
			kingdom = &""
		var party := _new_party(
			kind,
			_party_name(kind, settlement, index + 1),
			settlement,
			culture,
			owner_clan,
			&"",
			settlement.id,
			kingdom
		)
		party.gold = rng.randi_range(&"generation", 5, 360)
		party.morale = rng.randf_range(&"generation", 35.0, 85.0)
		_fill_troops(party, culture, _party_troop_count(kind), kind == CampaignMobileParty.KIND_PATROL or kind == CampaignMobileParty.KIND_MERCENARY)
		_fill_items(party, kind)
		registry.add_party(party)


func _create_player_party() -> void:
	var hero := campaign.get_player_hero()
	var settlement := registry.get_settlement(&"settlement_arden_vale")
	if hero == null or settlement == null:
		return
	var party := _new_party(
		CampaignMobileParty.KIND_PLAYER,
		"The Adventurer's Company",
		settlement,
		hero.culture,
		&"",
		hero.id,
		settlement.id,
		hero.kingdom_id
	)
	party.gold = 250
	party.morale = 72.0
	_fill_troops(party, hero.culture, 12, false)
	_fill_items(party, party.party_kind)
	registry.add_party(party)
	campaign.player_party_id = party.id


func _create_garrison_parties() -> void:
	for raw_settlement in registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement.is_hideout:
			continue
		var garrison_size := int(settlement.garrison)
		if garrison_size <= 0:
			continue
		var clan := registry.get_clan(settlement.owner_clan_id)
		if clan == null:
			continue
		var party := _new_party(
			CampaignMobileParty.KIND_GARRISON,
			clan.name + " Garrison",
			settlement,
			settlement.culture,
			settlement.owner_clan_id,
			&"",
			settlement.id,
			settlement.kingdom_id
		)
		party.gold = 0
		party.morale = 80.0
		party.current_settlement_id = settlement.id
		party.position = settlement.position
		party.target_position = settlement.position
		party.is_active = true
		party.is_visible = true
		_fill_troops(party, settlement.culture, garrison_size, false)
		_fill_items(party, party.party_kind)
		registry.add_party(party)
		settlement.garrison_party = party


func _new_party(
	kind: String,
	party_name: String,
	settlement: CampaignSettlement,
	culture: StringName,
	owner_clan: StringName,
	leader_hero: StringName,
	home_settlement: StringName,
	kingdom: StringName
) -> CampaignMobileParty:
	var party := CampaignMobileParty.new(registry.new_id("party"), party_name)
	party.party_kind = kind
	party.owner_clan_id = owner_clan
	party.leader_hero_id = leader_hero
	party.home_settlement_id = home_settlement
	party.kingdom_id = kingdom
	party.current_settlement_id = settlement.id
	var angle := rng.randf_range(&"generation", 0.0, TAU)
	var radius := rng.randf_range(&"generation", 4.0, 14.0)
	party.position = settlement.position + Vector2(cos(angle), sin(angle)) * radius
	party.target_position = party.position
	party.speed = CampaignSpeedModel.BASE_SPEED
	party.is_visible = true
	party.is_active = true
	var leader := registry.get_hero(leader_hero)
	if leader != null:
		leader.party_id = party.id
		leader.location_state = "IN_PARTY"
	return party


func _party_settlement(kind: String) -> CampaignSettlement:
	if kind == CampaignMobileParty.KIND_BANDIT and rng.randf(&"generation") < 0.3:
		var hideout := registry.get_settlement(&"settlement_bandit_hollow")
		if hideout != null:
			return hideout
	var settlement := _weighted_settlement(false)
	if settlement == null:
		return registry.get_settlement(&"settlement_arden_vale")
	return settlement


func _party_name(kind: String, settlement: CampaignSettlement, index: int) -> String:
	match kind:
		CampaignMobileParty.KIND_CARAVAN:
			return "%s Caravan" % settlement.name
		CampaignMobileParty.KIND_VILLAGER:
			return "Villagers of %s" % settlement.name
		CampaignMobileParty.KIND_BANDIT:
			return "Bandit Band %d" % index
		CampaignMobileParty.KIND_PATROL:
			return "Patrol of %s" % settlement.name
		CampaignMobileParty.KIND_MERCENARY:
			return "Free Company %d" % index
		CampaignMobileParty.KIND_REBEL:
			return "Rebel Band %d" % index
		CampaignMobileParty.KIND_MILITIA:
			return "Militia of %s" % settlement.name
		_:
			return "%s Party %d" % [kind.capitalize(), index]


func _party_troop_count(kind: String) -> int:
	match kind:
		CampaignMobileParty.KIND_CARAVAN:
			return rng.randi_range(&"generation", 12, 26)
		CampaignMobileParty.KIND_VILLAGER:
			return rng.randi_range(&"generation", 5, 14)
		CampaignMobileParty.KIND_BANDIT:
			return rng.randi_range(&"generation", 15, 55)
		CampaignMobileParty.KIND_PATROL:
			return rng.randi_range(&"generation", 30, 70)
		CampaignMobileParty.KIND_MERCENARY:
			return rng.randi_range(&"generation", 25, 75)
		CampaignMobileParty.KIND_REBEL:
			return rng.randi_range(&"generation", 20, 60)
		CampaignMobileParty.KIND_MILITIA:
			return rng.randi_range(&"generation", 10, 35)
		_:
			return rng.randi_range(&"generation", 10, 40)


func _fill_troops(party: CampaignMobileParty, culture: StringName, count: int, mounted_company: bool) -> void:
	var types := campaign.catalog.troop_types_for_culture(culture)
	if types.is_empty():
		types = campaign.catalog.troop_types_for_culture(&"ardeni")
	if types.size() < 5:
		return
	var recruit := types[0] as CampaignTroopType
	var soldier := types[1] as CampaignTroopType
	var archer := types[2] as CampaignTroopType
	var veteran := types[3] as CampaignTroopType
	var elite := types[4] as CampaignTroopType
	var elite_count := int(round(float(count) * (0.18 if mounted_company else 0.06)))
	var archer_count := int(round(float(count) * 0.14))
	var veteran_count := int(round(float(count) * 0.14))
	var soldier_count := int(round(float(count) * 0.28))
	var recruit_count := count - elite_count - archer_count - veteran_count - soldier_count
	recruit_count = maxi(0, recruit_count)
	_add_troop_block(party, recruit, recruit_count)
	_add_troop_block(party, soldier, soldier_count)
	_add_troop_block(party, archer, archer_count)
	_add_troop_block(party, veteran, veteran_count)
	_add_troop_block(party, elite, elite_count)


func _add_troop_block(party: CampaignMobileParty, troop: CampaignTroopType, count: int) -> void:
	if count <= 0:
		return
	var wounded := int(round(float(count) * rng.randf_range(&"generation", 0.0, 0.08)))
	party.troops.add(
		troop.id,
		count,
		wounded,
		0,
		troop.power,
		troop.is_mounted,
		troop.is_ranged
	)


func _fill_items(party: CampaignMobileParty, kind: String) -> void:
	var grain := campaign.catalog.get_item(&"grain")
	if grain != null:
		party.items.add(grain.id, rng.randi_range(&"generation", 3, 18), grain.weight, grain.base_value, grain.food_value)
	var meat := campaign.catalog.get_item(&"meat")
	if meat != null and rng.randf(&"generation") < 0.4:
		party.items.add(meat.id, rng.randi_range(&"generation", 1, 4), meat.weight, meat.base_value, meat.food_value)
	if kind == CampaignMobileParty.KIND_CARAVAN:
		_add_item_block(party, &"tools", rng.randi_range(&"generation", 2, 8))
		_add_item_block(party, &"cloth", rng.randi_range(&"generation", 2, 10))
	elif kind == CampaignMobileParty.KIND_MERCENARY or kind == CampaignMobileParty.KIND_PATROL:
		_add_item_block(party, &"weapons", rng.randi_range(&"generation", 2, 6))
	elif kind == CampaignMobileParty.KIND_LORD:
		_add_item_block(party, &"horses", rng.randi_range(&"generation", 1, 4))
		_add_item_block(party, &"armor", rng.randi_range(&"generation", 1, 3))
	elif kind == CampaignMobileParty.KIND_BANDIT or kind == CampaignMobileParty.KIND_REBEL:
		_add_item_block(party, &"furs", rng.randi_range(&"generation", 1, 5))


func _add_item_block(party: CampaignMobileParty, item_id: StringName, count: int) -> void:
	var item := campaign.catalog.get_item(item_id)
	if item != null:
		party.items.add(item.id, count, item.weight, item.base_value, item.food_value)


func _create_background_cohorts() -> void:
	var settlements: Array = []
	var weights: Array = []
	for raw_settlement in registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement.is_hideout:
			continue
		settlements.append(settlement)
		match settlement.kind:
			CampaignSettlement.KIND_TOWN:
				weights.append(4)
			CampaignSettlement.KIND_CASTLE:
				weights.append(2)
			_:
				weights.append(1)

	var total_weight := 0
	for weight in weights:
		total_weight += int(weight)
	var allocated := 0
	for i in range(settlements.size()):
		var settlement: CampaignSettlement = settlements[i]
		var count := 0
		if i == settlements.size() - 1:
			count = 1000 - allocated
		else:
			count = int(round(1000.0 * float(weights[i]) / float(total_weight)))
			allocated += count
		_create_cohorts_for_settlement(settlement, count)


func _create_cohorts_for_settlement(settlement: CampaignSettlement, total: int) -> void:
	var splits := [0.12, 0.30, 0.08, 0.12, 0.30, 0.08]
	var sexes := ["MALE", "MALE", "MALE", "FEMALE", "FEMALE", "FEMALE"]
	var bands := ["YOUNG", "ADULT", "ELDER", "YOUNG", "ADULT", "ELDER"]
	var remaining := total
	for i in range(splits.size()):
		var count := int(round(float(total) * float(splits[i])))
		if i == splits.size() - 1:
			count = remaining
		count = maxi(0, count)
		remaining -= count
		if count <= 0:
			continue
		var cohort := CampaignBackgroundCohort.new(registry.new_id("cohort"), settlement.id)
		cohort.sex = sexes[i]
		cohort.age_band = bands[i]
		cohort.occupation = "LABORER" if settlement.kind == CampaignSettlement.KIND_VILLAGE else "TOWNSFOLK"
		cohort.count = count
		cohort.wealth = rng.randf_range(&"generation", 2.0, 12.0)
		cohort.food_security = rng.randf_range(&"generation", 0.5, 0.95)
		cohort.health = rng.randf_range(&"generation", 0.78, 0.98)
		cohort.loyalty = rng.randf_range(&"generation", 0.35, 0.8)
		registry.add_background_cohort(cohort)
		settlement.background_cohort_ids.append(String(cohort.id))


func _recompute_population() -> void:
	for raw_settlement in registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		var named := registry.heroes_in_settlement(settlement.id).size()
		var background := 0
		for raw_id in settlement.background_cohort_ids:
			var cohort := registry.get_background_cohort(StringName(String(raw_id)))
			if cohort != null:
				background += cohort.count
		settlement.population = named + background


func _validate_generation() -> void:
	assert(registry.kingdoms.size() == 3, "Phase 1 expects three realms")
	assert(registry.clans.size() == 8, "Phase 1 expects eight clans")
	assert(registry.heroes.size() == 1000, "Phase 1 expects 1,000 named heroes")
	assert(registry.background_population() == 1000, "Phase 1 expects 1,000 background people")
	assert(registry.parties.size() == 1013, "Phase 2 expects 1,013 mobile parties (1000 + 13 garrison)")
	assert(campaign.player_hero_id != &"", "Player hero must be assigned")
	assert(campaign.player_party_id != &"", "Player party must be assigned")


func _unique_name(gender: String) -> String:
	var given_pool: Array = FEMALE_NAMES if gender == "FEMALE" else MALE_NAMES
	for attempt in range(40):
		var given := String(given_pool[rng.randi_range(&"generation", 0, given_pool.size() - 1)])
		var family := String(FAMILY_NAMES[rng.randi_range(&"generation", 0, FAMILY_NAMES.size() - 1)])
		var candidate := "%s %s" % [given, family]
		if not _used_names.has(candidate):
			_used_names[candidate] = true
			return candidate
		var numbered := "%s %s %d" % [given, family, attempt + 2]
		if not _used_names.has(numbered):
			_used_names[numbered] = true
			return numbered
	return "Unnamed %d" % registry.hero_count()


func _pick(stream: StringName, items: Array) -> String:
	return String(rng.pick(stream, items))

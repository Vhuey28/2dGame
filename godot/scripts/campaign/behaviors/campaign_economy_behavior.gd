class_name CampaignEconomyBehavior
extends CampaignBehavior
## Phase 3 economy: markets, production, workshops, trade, upkeep, credit and
## clan finance.
##
## The behavior is deliberately one module because these systems share the same
## daily ordering. Markets produce and consume first, workshops then transform
## goods, clans collect taxes and pay wages, and parties finally consume food and
## settle morale. Every durable value is serialized as an array sorted by ID so
## save round-trips and deterministic state hashes are stable.

const SETTLEMENT_DAY_OFFSET := 0
const TRADE_SELL_SHARE := 0.25
const LOAN_INTEREST := 0.01
const LOAN_BASE_CREDIT := 300
const LOAN_TERM_DAYS := 28
const CONTRACT_TERM_DAYS := 14
const CONTRACT_TARGET_OPEN := 7

var markets: Dictionary = {}
var workshops: Dictionary = {}
var contracts: Dictionary = {}
var ledger_by_hero: Dictionary = {}
var loans: Dictionary = {}
var clan_workshop_profit: Dictionary = {}
var clan_trade_profit: Dictionary = {}
var economy_catalog: CampaignEconomyCatalog

var _initialized: bool = false
var _last_daily_day: int = -1
var _contract_counter: int = 0
var _price_model: CampaignTradePriceModel
var _upkeep_model: CampaignPartyUpkeepModel
var _finance_model: CampaignClanFinanceModel
var _last_stats: Dictionary = {}


func _init() -> void:
	super(&"economy")
	_price_model = CampaignTradePriceModel.new()
	_upkeep_model = CampaignPartyUpkeepModel.new()
	_finance_model = CampaignClanFinanceModel.new()


func configure_runtime(campaign: Campaign) -> void:
	if campaign == null:
		economy_catalog = null
		return
	if economy_catalog == null:
		economy_catalog = CampaignEconomyCatalog.new()
		economy_catalog.load_from_content(campaign.content, campaign.catalog)


func register_events(events: CampaignEvents) -> void:
	events.daily_tick.connect(_on_daily_tick)
	events.party_arrived.connect(_on_party_arrived)


func on_campaign_start() -> void:
	var campaign := get_campaign()
	if campaign == null:
		return
	configure_runtime(campaign)
	_ensure_initialized(campaign)


func on_campaign_loaded() -> void:
	var campaign := get_campaign()
	if campaign == null:
		return
	configure_runtime(campaign)
	_initialized = true
	if markets.is_empty():
		_ensure_initialized(campaign)
	else:
		for raw_market in _sorted_values(markets):
			var market: CampaignMarket = raw_market
			if market != null and market.prices.is_empty():
				market.recompute_prices(campaign.catalog, _last_daily_day)


func is_initialized() -> bool:
	return _initialized


func save_data() -> Dictionary:
	return {
		"markets": _serialized_object_array(markets),
		"workshops": _serialized_object_array(workshops),
		"contracts": _serialized_object_array(contracts),
		"ledger": _serialized_nested_dictionary(ledger_by_hero),
		"loans": _serialized_dictionary(loans),
		"clan_workshop_profit": _serialized_dictionary(clan_workshop_profit),
		"clan_trade_profit": _serialized_dictionary(clan_trade_profit),
		"initialized": _initialized,
		"last_daily_day": _last_daily_day,
		"contract_counter": _contract_counter,
		"stats": _last_stats.duplicate(true),
	}


func load_data(data: Dictionary) -> void:
	markets.clear()
	workshops.clear()
	contracts.clear()
	ledger_by_hero.clear()
	loans.clear()
	clan_workshop_profit.clear()
	clan_trade_profit.clear()
	_initialized = bool(data.get("initialized", true))
	_last_daily_day = int(data.get("last_daily_day", -1))
	_contract_counter = int(data.get("contract_counter", 0))
	var raw_stats: Variant = data.get("stats", {})
	_last_stats = (raw_stats as Dictionary).duplicate(true) if raw_stats is Dictionary else {}
	var raw_markets: Variant = data.get("markets", [])
	if raw_markets is Array:
		for raw in raw_markets:
			if raw is Dictionary:
				var market := CampaignMarket.from_dict(raw)
				markets[String(market.settlement_id)] = market
	var raw_workshops: Variant = data.get("workshops", [])
	if raw_workshops is Array:
		for raw in raw_workshops:
			if raw is Dictionary:
				var workshop := CampaignWorkshop.from_dict(raw)
				workshops[String(workshop.id)] = workshop
	var raw_contracts: Variant = data.get("contracts", [])
	if raw_contracts is Array:
		for raw in raw_contracts:
			if raw is Dictionary:
				var contract := CampaignContract.from_dict(raw)
				contracts[String(contract.id)] = contract
	var raw_ledger: Variant = data.get("ledger", {})
	if raw_ledger is Dictionary:
		for key in raw_ledger:
			var entries: Variant = (raw_ledger as Dictionary)[key]
			if entries is Array:
				var copied: Array = []
				for raw_entry in entries:
					if raw_entry is Dictionary:
						copied.append((raw_entry as Dictionary).duplicate(true))
				ledger_by_hero[String(key)] = copied
	var raw_loans: Variant = data.get("loans", {})
	if raw_loans is Dictionary:
		for key in raw_loans:
			var loan: Variant = (raw_loans as Dictionary)[key]
			if loan is Dictionary:
				loans[String(key)] = (loan as Dictionary).duplicate(true)
	_load_float_dictionary(data.get("clan_workshop_profit", {}), clan_workshop_profit)
	_load_float_dictionary(data.get("clan_trade_profit", {}), clan_trade_profit)


func policy_effect_for_kingdom(kingdom_id: StringName, effect_id: String, default_value: float = 1.0) -> float:
	var campaign := get_campaign()
	if campaign == null:
		return default_value
	var kingdom := campaign.get_kingdom(kingdom_id)
	if kingdom == null:
		return default_value
	var raw_value: Variant = kingdom.policy_effects.get(String(effect_id), default_value)
	if typeof(raw_value) == TYPE_INT or typeof(raw_value) == TYPE_FLOAT:
		return float(raw_value)
	return default_value

func _settlement_kingdom(campaign: Campaign, settlement: CampaignSettlement) -> CampaignKingdom:
	if settlement == null:
		return null
	if settlement.kingdom_id != &"":
		return campaign.get_kingdom(settlement.kingdom_id)
	if settlement.owner_clan_id != &"":
		var clan := campaign.get_clan(settlement.owner_clan_id)
		if clan != null and clan.kingdom_id != &"":
			return campaign.get_kingdom(clan.kingdom_id)
	return null

func _ensure_initialized(campaign: Campaign) -> void:
	if _initialized:
		return
	markets.clear()
	workshops.clear()
	contracts.clear()
	ledger_by_hero.clear()
	loans.clear()
	clan_workshop_profit.clear()
	clan_trade_profit.clear()
	var settlement_ids: Array = campaign.registry.settlements.keys()
	settlement_ids.sort()
	for raw_id in settlement_ids:
		var settlement := campaign.registry.get_settlement(StringName(String(raw_id)))
		if settlement == null:
			continue
		var market := CampaignMarket.new(settlement.id)
		market.seed_from(campaign.catalog, settlement)
		markets[String(settlement.id)] = market
		_ensure_settlement_setup(campaign, settlement)
	_create_initial_workshops(campaign)
	var day := campaign.clock.day_index()
	_seed_contracts(campaign, CONTRACT_TARGET_OPEN, day)
	_last_daily_day = day
	_initialized = true


func _ensure_settlement_setup(campaign: Campaign, settlement: CampaignSettlement) -> void:
	if settlement.is_hideout:
		return
	if settlement.buildings.is_empty():
		match settlement.kind:
			CampaignSettlement.KIND_TOWN:
				settlement.buildings["market_hall"] = 1
			CampaignSettlement.KIND_CASTLE:
				settlement.buildings["walls"] = 1
			CampaignSettlement.KIND_VILLAGE:
				settlement.buildings["granary"] = 1
	_refill_recruitment(campaign, settlement, campaign.clock.day_index(), true)


func _create_initial_workshops(campaign: Campaign) -> void:
	var settlement_ids: Array = campaign.registry.settlements.keys()
	settlement_ids.sort()
	var village_index := 0
	var town_index := 0
	var castle_index := 0
	var village_recipes := economy_catalog.recipes_for_kind(CampaignSettlement.KIND_VILLAGE)
	var town_recipes := economy_catalog.recipes_for_kind(CampaignSettlement.KIND_TOWN)
	var castle_recipes := economy_catalog.recipes_for_kind(CampaignSettlement.KIND_CASTLE)
	for raw_id in settlement_ids:
		var settlement := campaign.registry.get_settlement(StringName(String(raw_id)))
		if settlement == null or settlement.is_hideout:
			continue
		match settlement.kind:
			CampaignSettlement.KIND_VILLAGE:
				if not village_recipes.is_empty():
					var recipe: Dictionary = village_recipes[village_index % village_recipes.size()]
					_add_workshop(campaign, settlement, recipe)
					village_index += 1
			CampaignSettlement.KIND_TOWN:
				if not town_recipes.is_empty():
					for offset in range(2):
						var recipe: Dictionary = town_recipes[(town_index + offset) % town_recipes.size()]
						_add_workshop(campaign, settlement, recipe)
					town_index += 2
			CampaignSettlement.KIND_CASTLE:
				if not castle_recipes.is_empty():
					var recipe: Dictionary = castle_recipes[castle_index % castle_recipes.size()]
					_add_workshop(campaign, settlement, recipe)
					castle_index += 1


func _add_workshop(campaign: Campaign, settlement: CampaignSettlement, recipe: Dictionary) -> CampaignWorkshop:
	var workshop := CampaignWorkshop.new()
	var settlement_key := String(settlement.id).replace("settlement_", "")
	var recipe_id := String(recipe.get("id", "recipe"))
	workshop.id = StringName("workshop_%s_%s" % [settlement_key, recipe_id])
	workshop.settlement_id = settlement.id
	workshop.recipe_id = StringName(recipe_id)
	workshop.name = String(recipe.get("name", recipe_id))
	workshop.output_item = StringName(String(recipe.get("output", "")))
	var raw_inputs: Variant = recipe.get("inputs", {})
	if raw_inputs is Dictionary:
		for key in raw_inputs:
			workshop.inputs[String(key)] = float((raw_inputs as Dictionary)[key])
	workshop.base_output = float(recipe.get("base_output", 1.0))
	workshop.base_wage = float(recipe.get("base_wage", 1.0))
	workshop.owner_clan_id = settlement.owner_clan_id
	workshop.level = 1
	workshop.employed = 1
	workshop.purchase_cost = int(recipe.get("purchase_cost", 0))
	workshop.purchasable = bool(recipe.get("purchasable", false))
	workshop.manager_wage = float(recipe.get("manager_wage", 0.0))
	workshops[String(workshop.id)] = workshop
	return workshop


func _seed_contracts(campaign: Campaign, count: int, day: int) -> void:
	for index in range(count):
		_generate_contract(campaign, day)


func _generate_contract(campaign: Campaign, day: int) -> CampaignContract:
	if economy_catalog == null or economy_catalog.contract_items.is_empty():
		return null
	var destinations: Array = []
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement != null and not settlement.is_hideout:
			destinations.append(settlement)
	if destinations.is_empty():
		return null
	destinations.sort_custom(func(a, b): return String(a.id) < String(b.id))
	var item_id: StringName = economy_catalog.contract_items[_contract_counter % economy_catalog.contract_items.size()]
	var item := campaign.catalog.get_item(item_id)
	if item == null:
		return null
	var destination: CampaignSettlement = destinations[_contract_counter % destinations.size()]
	var quantity_range := maxi(1, int(economy_catalog.contract_quantity[1]) - int(economy_catalog.contract_quantity[0]) + 1)
	var quantity := int(economy_catalog.contract_quantity[0]) + ((_contract_counter * 7 + day) % quantity_range)
	var source: CampaignSettlement = null
	var source_price := 0
	for raw_settlement in destinations:
		var candidate: CampaignSettlement = raw_settlement
		if candidate.id == destination.id:
			continue
		var market := get_market(candidate.id)
		if market == null:
			continue
		var candidate_price := market.buy_price(item)
		if source == null or candidate_price < source_price:
			source = candidate
			source_price = candidate_price
	var distance := destination.position.distance_to(source.position) if source != null else 500.0
	var reward := maxi(10, int(ceil(
		item.base_value * float(quantity) * economy_catalog.contract_reward_multiplier
		+ distance / 40.0
	)))
	_contract_counter += 1
	var contract := CampaignContract.new()
	contract.id = StringName("contract_%04d" % _contract_counter)
	contract.issuer_settlement_id = source.id if source != null else destination.id
	contract.destination_settlement_id = destination.id
	contract.item_id = item_id
	contract.quantity = quantity
	contract.reward = reward
	contract.status = CampaignContract.STATUS_OPEN
	contract.created_day = day
	contract.due_day = day + CONTRACT_TERM_DAYS
	contracts[String(contract.id)] = contract
	campaign.events.contract_generated.emit(
		contract.id,
		contract.issuer_settlement_id,
		contract.destination_settlement_id
	)
	return contract


func _on_daily_tick(day_index: int) -> void:
	var campaign := get_campaign()
	if campaign == null:
		return
	if not _initialized:
		_ensure_initialized(campaign)
	if day_index <= _last_daily_day:
		return
	_last_daily_day = day_index
	clan_workshop_profit.clear()
	clan_trade_profit.clear()
	_last_stats.clear()
	_process_workshops(campaign, day_index)
	_process_market_consumption(campaign, day_index)
	_process_settlement_stats(campaign, day_index)
	_process_buildings(campaign, day_index)
	_process_contracts(campaign, day_index)
	_process_clans(campaign, day_index)
	_process_party_upkeep(campaign, day_index)
	_process_trade(campaign, day_index)
	_process_loans(campaign, day_index)
	_recompute_all_prices(campaign, day_index)
	_sync_player_state(campaign)


func _process_workshops(campaign: Campaign, day_index: int) -> void:
	var season := _season_factor(campaign)
	var total_output := 0.0
	var total_profit := 0.0
	for raw_workshop in _sorted_values(workshops):
		var workshop: CampaignWorkshop = raw_workshop
		var market := get_market(workshop.settlement_id)
		var settlement := campaign.registry.get_settlement(workshop.settlement_id)
		if workshop == null or market == null or settlement == null:
			continue
		if settlement.kind == CampaignSettlement.KIND_VILLAGE \
			and (settlement.is_raided or settlement.looted_until_day >= day_index):
			workshop.days_idle += 1
			workshop.last_output = 0.0
			workshop.last_profit = 0.0
			continue
		var inputs_available := true
		var input_cost := 0.0
		for raw_input_id in workshop.inputs:
			var input_id := StringName(String(raw_input_id))
			var input_item := campaign.catalog.get_item(input_id)
			var required := float(workshop.inputs[raw_input_id]) * float(maxi(1, workshop.level))
			if input_item == null or market.stock_of(input_id) + 0.0001 < required:
				inputs_available = false
				break
			input_cost += float(input_item.base_value) * required
		if not inputs_available:
			workshop.days_idle += 1
			workshop.last_output = 0.0
			workshop.last_profit = 0.0
			continue
		for raw_input_id in workshop.inputs:
			var input_id := StringName(String(raw_input_id))
			var required := float(workshop.inputs[raw_input_id]) * float(maxi(1, workshop.level))
			market.take_stock(input_id, required)
		var output_item := campaign.catalog.get_item(workshop.output_item)
		if output_item == null:
			workshop.days_idle += 1
			continue
		var prosperity_factor := clampf(0.75 + settlement.prosperity / 140.0, 0.75, 1.35)
		var output := workshop.base_output * float(workshop.level) * season * prosperity_factor
		output *= 1.0 + workshop.manager_bonus()
		var sale_price := market.sell_price(output_item)
		var gross := output * float(sale_price)
		var wages := workshop.base_wage * float(workshop.level)
		if workshop.manager_hired:
			wages += workshop.manager_wage
		var profit := gross - input_cost - wages
		market.add_stock(workshop.output_item, output)
		market.record_trade(gross)
		workshop.days_idle = 0
		workshop.last_output = output
		workshop.last_profit = profit
		total_output += output
		total_profit += profit
		if workshop.owner_hero_id == campaign.player_hero_id:
			if profit > 0.0:
				campaign.set_player_gold(campaign.player_gold() + int(round(profit)))
				_add_ledger(campaign, campaign.player_hero_id, int(round(profit)), "workshop", workshop.display_name())
		elif workshop.owner_clan_id != &"":
			clan_workshop_profit[String(workshop.owner_clan_id)] = (
				float(clan_workshop_profit.get(String(workshop.owner_clan_id), 0.0)) + profit
			)
		campaign.events.workshop_cycled.emit(workshop.settlement_id, workshop.id, output, profit)
	_last_stats["workshop_output"] = total_output
	_last_stats["workshop_profit"] = total_profit


func _process_market_consumption(campaign: Campaign, _day_index: int) -> void:
	var total_food_security := 0.0
	var settlements_counted := 0
	for raw_settlement in _sorted_values(campaign.registry.settlements):
		var settlement: CampaignSettlement = raw_settlement
		if settlement == null or settlement.is_hideout:
			continue
		var market := get_market(settlement.id)
		if market == null:
			continue
		# Target reserve for food security calculation
		var target := maxf(3.0, float(settlement.population) * 0.07)
		if settlement.kind == CampaignSettlement.KIND_VILLAGE:
			target = maxf(2.0, float(settlement.population) * 0.05)
		# Daily consumption is 80% of target, leaving a buffer for security
		var need := target * 0.8
		var food_items: Array = []
		for raw_item in campaign.catalog.item_types.values():
			var item: CampaignItemType = raw_item
			if item.category == "FOOD" and item.food_value > 0.0:
				food_items.append(item)
		food_items.sort_custom(func(a, b): return String(a.id) < String(b.id))
		var remaining := need
		for raw_item in food_items:
			var item: CampaignItemType = raw_item
			var available := market.stock_of(item.id)
			# Don't consume below 20% of target reserve
			var reserve := target * 0.2
			var consumable := maxf(0.0, available - reserve)
			if consumable <= 0.0:
				continue
			var take := minf(consumable, remaining / item.food_value)
			if take > 0.0:
				market.take_stock(item.id, take)
				remaining -= take * item.food_value
			if remaining <= 0.0001:
				break
		var food_value := _food_value(campaign, market)
		var security := clampf(food_value / target, 0.0, 1.25)
		settlement.food_security = security
		total_food_security += security
		settlements_counted += 1
	_last_stats["food_security"] = total_food_security / float(maxi(1, settlements_counted))


func _process_settlement_stats(campaign: Campaign, _day_index: int) -> void:
	for raw_settlement in _sorted_values(campaign.registry.settlements):
		var settlement: CampaignSettlement = raw_settlement
		if settlement == null or settlement.is_hideout:
			continue
		var market := get_market(settlement.id)
		if market == null:
			continue
		var workshop_count := 0
		for raw_workshop in workshops.values():
			var workshop: CampaignWorkshop = raw_workshop
			if workshop != null and workshop.settlement_id == settlement.id:
				workshop_count += 1
		var kingdom := _settlement_kingdom(campaign, settlement)
		var levy_multiplier := 1.0
		var garrison_multiplier := 1.0
		if kingdom != null:
			levy_multiplier = policy_effect_for_kingdom(kingdom.id, "levy_capacity", 1.0)
			garrison_multiplier = policy_effect_for_kingdom(kingdom.id, "garrison_size", 1.0)
		var variety := 0
		var food_value := _food_value(campaign, market)
		for raw_item in campaign.catalog.item_types.values():
			var item: CampaignItemType = raw_item
			if market.stock_of(item.id) > market.demand_of(item.id) * 0.08:
				variety += 1
		var building_prosperity := _building_bonus(settlement, "prosperity")
		var building_loyalty := _building_bonus(settlement, "loyalty")
		var building_security := _building_bonus(settlement, "security")
		var building_militia := _building_bonus(settlement, "militia")
		var granary := _building_bonus(settlement, "food")
		var prosperity_target := 30.0
		prosperity_target += settlement.food_security * 38.0
		prosperity_target += float(variety) * 1.2
		prosperity_target += float(workshop_count) * 2.0
		prosperity_target += building_prosperity
		prosperity_target = clampf(prosperity_target, 20.0, 92.0)
		settlement.prosperity += (prosperity_target - settlement.prosperity) * 0.008
		settlement.prosperity = clampf(settlement.prosperity, 5.0, 100.0)
		var loyalty_target := 38.0
		loyalty_target += settlement.prosperity * 0.24
		loyalty_target += settlement.security * 0.22
		loyalty_target += building_loyalty
		loyalty_target += (settlement.food_security - 0.7) * 12.0
		loyalty_target = clampf(loyalty_target, 5.0, 98.0)
		settlement.loyalty += (loyalty_target - settlement.loyalty) * 0.01
		settlement.loyalty = clampf(settlement.loyalty, 0.0, 100.0)
		var security_target := 30.0
		security_target += float(settlement.garrison) * 0.24
		security_target += float(settlement.militia) * 0.18
		security_target += building_security
		security_target *= garrison_multiplier
		security_target = clampf(security_target, 5.0, 98.0)
		settlement.security += (security_target - settlement.security) * 0.015
		settlement.security = clampf(settlement.security, 0.0, 100.0)
		var militia_target := 5.0
		militia_target += settlement.prosperity * 0.45
		militia_target += float(settlement.population) * 0.11
		militia_target += building_militia
		militia_target *= levy_multiplier
		militia_target = clampf(militia_target, 2.0, 120.0)
		settlement.militia = int(round(
			float(settlement.militia) + (militia_target - float(settlement.militia)) * 0.01
		))
		settlement.militia = clampi(settlement.militia, 0, 200)
		# Granaries improve the food-security floor without inventing free stock.
		if granary > 0.0:
			settlement.food_security = clampf(settlement.food_security + granary, 0.0, 1.3)
		settlement.food_security = clampf(settlement.food_security, 0.0, 1.3)
		_refill_recruitment(campaign, settlement, campaign.clock.day_index(), false)
		_last_stats["food_value"] = food_value


func _process_buildings(campaign: Campaign, _day_index: int) -> void:
	for raw_settlement in _sorted_values(campaign.registry.settlements):
		var settlement: CampaignSettlement = raw_settlement
		if settlement == null or settlement.building_queue.is_empty():
			continue
		settlement.building_progress += 1.0
		settlement.building_progress += settlement.prosperity * 0.03
		settlement.building_progress += settlement.security * 0.02
		if settlement.building_progress < 100.0:
			continue
		var building_id := String(settlement.building_queue.pop_front())
		settlement.building_progress = 0.0
		var level := int(settlement.buildings.get(building_id, 0)) + 1
		settlement.buildings[building_id] = level
		campaign.events.building_completed.emit(settlement.id, building_id, level)


func _process_contracts(campaign: Campaign, day_index: int) -> void:
	for raw_contract in _sorted_values(contracts):
		var contract: CampaignContract = raw_contract
		if contract == null or contract.is_finished():
			continue
		if contract.status == CampaignContract.STATUS_OPEN and day_index > contract.due_day:
			contract.status = CampaignContract.STATUS_EXPIRED
		elif contract.status == CampaignContract.STATUS_ACTIVE and day_index > contract.due_day + 7:
			contract.status = CampaignContract.STATUS_FAILED
	var open_count := 0
	for raw_contract in contracts.values():
		var contract: CampaignContract = raw_contract
		if contract != null and contract.is_open():
			open_count += 1
	if open_count < CONTRACT_TARGET_OPEN and day_index % 3 == 0:
		_generate_contract(campaign, day_index)
		if open_count + 1 < CONTRACT_TARGET_OPEN:
			_generate_contract(campaign, day_index)


func _process_clans(campaign: Campaign, day_index: int) -> void:
	var lord_parties_by_clan: Dictionary = {}
	for raw_party in campaign.registry.parties.values():
		var party: CampaignMobileParty = raw_party
		if party == null or party.party_kind != CampaignMobileParty.KIND_LORD:
			continue
		if party.owner_clan_id == &"":
			continue
		var key := String(party.owner_clan_id)
		if not lord_parties_by_clan.has(key):
			lord_parties_by_clan[key] = []
		(lord_parties_by_clan[key] as Array).append(party)
	for raw_clan in _sorted_values(campaign.registry.clans):
		var clan: CampaignClan = raw_clan
		if clan == null:
			continue
		var income := 0
		var expenses := 0
		for raw_settlement in campaign.registry.settlements.values():
			var settlement: CampaignSettlement = raw_settlement
			if settlement == null or settlement.owner_clan_id != clan.id:
				continue
			var market := get_market(settlement.id)
			var volume := market.trade_volume if market != null else 0.0
			var kingdom := _settlement_kingdom(campaign, settlement)
			var tax_multiplier := 1.0
			if kingdom != null:
				tax_multiplier = policy_effect_for_kingdom(kingdom.id, "tax_rate", 1.0)
			income += int(round(float(_finance_model.fief_tax(settlement, volume)) * tax_multiplier))
			expenses += _upkeep_model.garrison_wage(settlement.garrison)
		var workshop_income := float(clan_workshop_profit.get(String(clan.id), 0.0))
		var trade_income := float(clan_trade_profit.get(String(clan.id), 0.0))
		income += int(round(maxf(0.0, workshop_income)))
		income += int(round(maxf(0.0, trade_income)))
		if workshop_income < 0.0:
			expenses += int(round(-workshop_income))
		var lord_parties: Array = lord_parties_by_clan.get(String(clan.id), [])
		for raw_party in lord_parties:
			var party: CampaignMobileParty = raw_party
			expenses += _upkeep_model.wage_bill(campaign.catalog, party)
		var net := income - expenses
		clan.gold += net
		clan.daily_income = income
		clan.daily_expense = expenses
		clan.last_finance_day = day_index
		if clan.gold < 0:
			clan.debt += float(-clan.gold)
			clan.gold = 0
		if clan.gold > 0 and clan.debt > 0.0:
			var repayment := mini(clan.gold, int(ceil(clan.debt)))
			clan.gold -= repayment
			clan.debt = maxf(0.0, clan.debt - float(repayment))
		clan.is_solvent = clan.debt <= 0.0
		var wages_paid := net >= 0 or clan.gold > 0
		for raw_party in lord_parties:
			var party: CampaignMobileParty = raw_party
			party.ai_state["wages_paid"] = wages_paid
	_last_stats["clan_debt"] = _total_clan_debt(campaign)


func _process_party_upkeep(campaign: Campaign, day_index: int) -> void:
	var starved := 0
	var deserted := 0
	var healed := 0
	var unpaid := 0
	for raw_party in campaign.registry.parties.values():
		var party: CampaignMobileParty = raw_party
		if party == null or not party.is_active:
			continue
		var leader := campaign.registry.get_hero(party.leader_hero_id)
		var settlement := campaign.registry.get_settlement(party.current_settlement_id)
		var in_friendly := _party_in_friendly_settlement(party, settlement)
		var is_player := party.party_kind == CampaignMobileParty.KIND_PLAYER
		var is_lord := party.party_kind == CampaignMobileParty.KIND_LORD
		# A world with 1,000 mobile parties cannot feed every retinue from twelve
		# settlement markets. Player and lord supply are simulated explicitly;
		# other parties abstractly provision themselves from their home economy.
		var food_need: float = _upkeep_model.food_need(party) if is_player else 0.0
		var before_food: float = party.items.total_food()
		var food_variety: int = party.items.food_kind_count()
		var consumed: float = 0.0
		var starving: bool = false
		if is_player:
			consumed = party.items.consume_food(food_need)
			starving = consumed + 0.0001 < food_need
			if starving and (party.party_kind == CampaignMobileParty.KIND_BANDIT or party.party_kind == CampaignMobileParty.KIND_REBEL):
				starving = false
		var starving_days := int(party.ai_state.get("starving_days", 0))
		if starving:
			starving_days += 1
			starved += 1
			campaign.events.party_starving.emit(party.id, starving_days)
		else:
			starving_days = 0
		party.ai_state["starving_days"] = starving_days
		party.ai_state["starving"] = starving
		var wages_paid := true
		if is_lord:
			wages_paid = bool(party.ai_state.get("wages_paid", true))
		elif is_player:
			var player_wages := _upkeep_model.wage_bill(campaign.catalog, party)
			if party.gold >= player_wages:
				party.gold -= player_wages
				wages_paid = true
			else:
				wages_paid = false
		elif party.party_kind == CampaignMobileParty.KIND_CARAVAN \
			or party.party_kind == CampaignMobileParty.KIND_VILLAGER \
			or party.party_kind == CampaignMobileParty.KIND_MERCENARY:
			# These companies cover wages from their own purse when possible.
			# A lean week is not treated as a broken payroll, so trade can recover.
			var wages := _upkeep_model.wage_bill(campaign.catalog, party)
			if party.gold >= wages:
				party.gold -= wages
		if not wages_paid:
			unpaid += 1
			party.ai_state["unpaid_days"] = int(party.ai_state.get("unpaid_days", 0)) + 1
		else:
			party.ai_state["unpaid_days"] = 0
		party.ai_state["wages_paid"] = wages_paid
		var delta := _upkeep_model.morale_delta(
			party, leader, food_variety, starving, not wages_paid, in_friendly
		)
		party.morale = clampf(party.morale + delta, 0.0, 100.0)
		var deserters := _upkeep_model.desertion_count(party, party.morale, starving_days)
		if deserters > 0:
			var removed := _desert_lowest_tier(campaign, party, deserters)
			if removed > 0:
				deserted += removed
				campaign.events.party_deserted.emit(party.id, removed)
		var has_medicine := party.items.count_of(&"medicine") > 0
		var healing := _upkeep_model.healing_per_day(in_friendly, has_medicine)
		var healed_now := party.troops.heal_wounded(healing)
		healed += healed_now
		if not starving and is_player:
			party.troops.gain_xp(1)
			party.troops.upgrade_pass()
		party.ai_state["last_upkeep_day"] = day_index
	_last_stats["starving_parties"] = starved
	_last_stats["deserters"] = deserted
	_last_stats["wounded_healed"] = healed
	_last_stats["unpaid_parties"] = unpaid


func _process_trade(campaign: Campaign, day_index: int) -> void:
	var trade_actions := 0
	for raw_party in campaign.registry.parties.values():
		var party: CampaignMobileParty = raw_party
		if party == null or party.is_moving():
			continue
		if party.party_kind == CampaignMobileParty.KIND_CARAVAN:
			if _start_caravan_route(campaign, party, day_index):
				trade_actions += 1
		elif party.party_kind == CampaignMobileParty.KIND_VILLAGER:
			if _start_villager_route(campaign, party, day_index):
				trade_actions += 1
	_last_stats["trade_actions"] = trade_actions


func _process_loans(_campaign: Campaign, _day_index: int) -> void:
	for raw_key in loans.keys():
		var loan: Dictionary = loans[raw_key]
		var balance := float(loan.get("balance", 0.0))
		if balance <= 0.0:
			continue
		balance = ceil(balance * (1.0 + LOAN_INTEREST))
		loan["balance"] = balance
		loans[raw_key] = loan


func _on_party_arrived(party_id, settlement_id) -> void:
	var campaign := get_campaign()
	if campaign == null or not _initialized:
		return
	var id := StringName(String(party_id))
	var target := StringName(String(settlement_id))
	var party := campaign.registry.get_party(id)
	if party == null:
		return
	if party.party_kind == CampaignMobileParty.KIND_PLAYER:
		_deliver_player_contracts(campaign, party, target)
	elif party.party_kind == CampaignMobileParty.KIND_CARAVAN:
		_complete_caravan_arrival(campaign, party, target)
	elif party.party_kind == CampaignMobileParty.KIND_VILLAGER:
		_complete_villager_arrival(campaign, party, target)


func _start_caravan_route(campaign: Campaign, party: CampaignMobileParty, day_index: int) -> bool:
	if party.current_settlement_id == &"":
		return false
	var targets := _trade_targets(campaign, CampaignSettlement.KIND_TOWN)
	if targets.is_empty():
		targets = _trade_targets(campaign, CampaignSettlement.KIND_CASTLE)
	if targets.is_empty():
		return false
	var route_index := int(party.ai_state.get("route_index", 0))
	var candidate: CampaignSettlement = null
	for attempt in range(targets.size()):
		var possible: CampaignSettlement = targets[(route_index + attempt) % targets.size()]
		if possible.id != party.current_settlement_id:
			candidate = possible
			route_index = (route_index + attempt + 1) % maxi(1, targets.size())
			break
	if candidate == null:
		return false
	_load_caravan_cargo(campaign, party)
	party.ai_state["trade_role"] = "CARAVAN"
	party.ai_state["route_index"] = route_index
	party.ai_state["trade_target"] = String(candidate.id)
	party.ai_state["trade_day"] = day_index
	return campaign.order_party_to_settlement(party.id, candidate.id)


func _start_villager_route(campaign: Campaign, party: CampaignMobileParty, day_index: int) -> bool:
	var home_id := party.home_settlement_id
	var home := campaign.registry.get_settlement(home_id)
	if home == null:
		home = campaign.registry.get_settlement(party.current_settlement_id)
	if home == null:
		return false
	var market_target_id := &""
	if not home.bound_settlement_ids.is_empty():
		market_target_id = StringName(String(home.bound_settlement_ids[0]))
	if market_target_id == &"":
		var targets := _trade_targets(campaign, CampaignSettlement.KIND_TOWN)
		if not targets.is_empty():
			market_target_id = targets[0].id
	if market_target_id == &"":
		return false
	var destination_id := market_target_id
	if party.current_settlement_id == market_target_id:
		destination_id = home.id
	elif party.current_settlement_id == home.id:
		_load_villager_cargo(campaign, party, home)
	else:
		destination_id = home.id
	party.ai_state["trade_role"] = "VILLAGER"
	party.ai_state["trade_home"] = String(home.id)
	party.ai_state["trade_target"] = String(destination_id)
	party.ai_state["trade_day"] = day_index
	return campaign.order_party_to_settlement(party.id, destination_id)


func _complete_caravan_arrival(campaign: Campaign, party: CampaignMobileParty, settlement_id: StringName) -> void:
	var market := get_market(settlement_id)
	if market == null:
		return
	var gross := 0
	for raw_entry in party.items.entries.duplicate(true):
		var entry: Dictionary = raw_entry
		var item_id := StringName(String(entry.get("item_type", "")))
		var item := campaign.catalog.get_item(item_id)
		var count := int(entry.get("count", 0))
		if item == null or count <= 0:
			continue
		var value := market.sell_price(item) * count
		gross += value
		party.gold += value
		market.add_stock(item_id, float(count))
		party.items.remove(item_id, count)
	if gross > 0:
		market.record_trade(float(gross))
		if party.owner_clan_id != &"":
			var key := String(party.owner_clan_id)
			clan_trade_profit[key] = float(clan_trade_profit.get(key, 0.0)) + float(gross) * TRADE_SELL_SHARE
	_load_caravan_cargo(campaign, party)
	_last_stats["caravan_profit"] = int(_last_stats.get("caravan_profit", 0)) + gross
	_start_caravan_route(campaign, party, campaign.clock.day_index())


func _complete_villager_arrival(campaign: Campaign, party: CampaignMobileParty, settlement_id: StringName) -> void:
	var home_id := StringName(String(party.ai_state.get("trade_home", String(party.home_settlement_id))))
	var market := get_market(settlement_id)
	if market == null:
		return
	if settlement_id == home_id:
		_load_villager_cargo(campaign, party, campaign.registry.get_settlement(home_id))
		var target := StringName(String(party.ai_state.get("trade_target", "")))
		if target != &"":
			campaign.order_party_to_settlement(party.id, target)
		return
	var gross := 0
	for raw_entry in party.items.entries.duplicate(true):
		var entry: Dictionary = raw_entry
		var item_id := StringName(String(entry.get("item_type", "")))
		var item := campaign.catalog.get_item(item_id)
		var count := int(entry.get("count", 0))
		if item == null or count <= 0 or item.category != "FOOD":
			continue
		gross += market.sell_price(item) * count
		party.gold += market.sell_price(item) * count
		market.add_stock(item_id, float(count))
		party.items.remove(item_id, count)
	if gross > 0:
		market.record_trade(float(gross))
	_last_stats["village_trade"] = int(_last_stats.get("village_trade", 0)) + gross
	var home := campaign.registry.get_settlement(home_id)
	if home != null:
		campaign.order_party_to_settlement(party.id, home.id)


func _load_caravan_cargo(campaign: Campaign, party: CampaignMobileParty) -> void:
	var market := get_market(party.current_settlement_id)
	if market == null:
		return
	var budget := mini(party.gold, 220)
	if budget <= 0:
		return
	var candidates: Array = []
	for raw_item in campaign.catalog.item_types.values():
		var item: CampaignItemType = raw_item
		if item.category == "GOODS" or item.category == "EQUIPMENT":
			var price := market.buy_price(item)
			if price > 0 and price <= int(ceil(item.base_value * 1.5)):
				candidates.append(item)
	candidates.sort_custom(func(a, b): return String(a.id) < String(b.id))
	var bought := 0
	for raw_item in candidates:
		if budget <= 0 or bought >= 2:
			break
		var item: CampaignItemType = raw_item
		var price := market.buy_price(item)
		if price <= 0:
			continue
		var available := int(floor(market.stock_of(item.id)))
		var max_count := mini(available, budget / price)
		var count := mini(max_count, 10)
		if count <= 0:
			continue
		var cost := price * count
		market.take_stock(item.id, float(count))
		party.items.add(item.id, count, item.weight, item.base_value, item.food_value)
		party.gold -= cost
		budget -= cost
		bought += 1


func _load_villager_cargo(campaign: Campaign, party: CampaignMobileParty, home: CampaignSettlement) -> void:
	if home == null:
		return
	var market := get_market(home.id)
	if market == null:
		return
	# Villagers take only a modest surplus, leaving food for local consumption.
	var total_taken := 0
	const MAX_CARGO := 6
	for raw_item in campaign.catalog.item_types.values():
		var item: CampaignItemType = raw_item
		if item.category != "FOOD":
			continue
		if total_taken >= MAX_CARGO:
			break
		var available := market.stock_of(item.id)
		# Leave at least 5 units for local consumption
		var surplus := maxf(0.0, available - 5.0)
		if surplus < 1.0:
			continue
		var count := mini(int(floor(surplus)), MAX_CARGO - total_taken)
		count = mini(count, 3)  # max 3 of each type
		if count <= 0:
			continue
		market.take_stock(item.id, float(count))
		party.items.add(item.id, count, item.weight, item.base_value, item.food_value)
		total_taken += count


func _try_provision_party(campaign: Campaign, party: CampaignMobileParty, settlement: CampaignSettlement, food_need: float) -> void:
	if settlement == null or settlement.is_hideout:
		return
	var market := get_market(settlement.id)
	if market == null:
		return
	var needed := int(ceil(food_need))
	var budget := party.gold
	for raw_item in campaign.catalog.item_types.values():
		if needed <= 0 or budget <= 0:
			break
		var item: CampaignItemType = raw_item
		if item.category != "FOOD":
			continue
		var available := int(floor(market.stock_of(item.id)))
		if available <= 0:
			continue
		var price := market.sell_price(item)
		var count := mini(available, mini(needed, budget / maxi(1, price)))
		if count <= 0:
			continue
		market.take_stock(item.id, float(count))
		party.items.add(item.id, count, item.weight, item.base_value, item.food_value)
		party.gold -= price * count
		budget -= price * count
		needed -= count


func _desert_lowest_tier(campaign: Campaign, party: CampaignMobileParty, count: int) -> int:
	if count <= 0:
		return 0
	var target_id := &""
	var lowest_tier := 999
	for raw_entry in party.troops.entries:
		var entry: Dictionary = raw_entry
		var troop_id := StringName(String(entry.get("troop_type", "")))
		var troop := campaign.catalog.get_troop(troop_id)
		var tier := troop.tier if troop != null else 1
		if int(entry.get("count", 0)) > 0 and tier < lowest_tier:
			lowest_tier = tier
			target_id = troop_id
	if target_id == &"":
		return 0
	return party.troops.remove(target_id, count)


func _deliver_player_contracts(campaign: Campaign, party: CampaignMobileParty, settlement_id: StringName) -> void:
	for raw_contract in _sorted_values(contracts):
		var contract: CampaignContract = raw_contract
		if contract == null or not contract.is_active():
			continue
		if contract.taker_hero_id != campaign.player_hero_id:
			continue
		if contract.destination_settlement_id != settlement_id:
			continue
		deliver_contract(contract.id, campaign.player_hero_id)


func _recompute_all_prices(campaign: Campaign, day_index: int = -1) -> void:
	for raw_market in _sorted_values(markets):
		var market: CampaignMarket = raw_market
		if market != null:
			market.recompute_prices(campaign.catalog, day_index)


func _refill_recruitment(campaign: Campaign, settlement: CampaignSettlement, day_index: int, force: bool) -> void:
	if settlement.is_hideout:
		return
	if not force and settlement.recruit_pool_day >= 0 and day_index < settlement.recruit_pool_day + 5:
		return
	var culture := campaign.catalog.get_culture(settlement.culture)
	if culture == null:
		return
	var troop_types: Array = []
	for raw_id in culture.troop_type_ids:
		var troop := campaign.catalog.get_troop(StringName(String(raw_id)))
		if troop != null:
			troop_types.append(troop)
	troop_types.sort_custom(func(a, b): return a.tier < b.tier)
	if troop_types.is_empty():
		return
	settlement.recruit_pool.clear()
	var base_count := 1 + int(float(settlement.population) / 90.0) + int(settlement.prosperity / 55.0)
	if settlement.kind == CampaignSettlement.KIND_TOWN:
		base_count += 2
	var tier_one: CampaignTroopType = troop_types[0]
	settlement.recruit_pool[String(tier_one.id)] = maxi(1, base_count)
	if troop_types.size() > 1 and settlement.prosperity >= 45.0:
		var tier_two: CampaignTroopType = troop_types[1]
		settlement.recruit_pool[String(tier_two.id)] = maxi(1, int(base_count / 3.0))
	settlement.recruit_pool_day = day_index


func _sync_player_state(campaign: Campaign) -> void:
	var party := campaign.get_player_party()
	var hero := campaign.get_player_hero()
	if party != null:
		party.gold = maxi(0, party.gold)
		if hero != null:
			hero.gold = party.gold
		campaign.player["coins"] = party.gold


func _add_ledger(campaign: Campaign, hero_id: StringName, amount: int, kind: String, note: String) -> void:
	if hero_id == &"":
		return
	var key := String(hero_id)
	if not ledger_by_hero.has(key):
		ledger_by_hero[key] = []
	var entries: Array = ledger_by_hero[key]
	var balance := campaign.player_gold() if hero_id == campaign.player_hero_id else 0
	entries.append({
		"day": campaign.clock.day_index(),
		"kind": kind,
		"amount": amount,
		"balance": balance,
		"note": note,
	})
	if entries.size() > 100:
		entries.pop_front()
	ledger_by_hero[key] = entries


func _season_factor(campaign: Campaign) -> float:
	match campaign.clock.season_index():
		0:
			return 0.85
		1:
			return 1.05
		2:
			return 1.25
		_:
			return 0.55


func _food_value(campaign: Campaign, market: CampaignMarket) -> float:
	var total := 0.0
	for raw_item in campaign.catalog.item_types.values():
		var item: CampaignItemType = raw_item
		total += market.stock_of(item.id) * item.food_value
	return total


func _building_bonus(settlement: CampaignSettlement, field: String) -> float:
	var total := 0.0
	for raw_id in settlement.buildings:
		var def := economy_catalog.building(String(raw_id))
		if def.is_empty():
			continue
		total += float(def.get(field, 0.0)) * float(settlement.buildings[raw_id])
	return total


func _party_in_friendly_settlement(party: CampaignMobileParty, settlement: CampaignSettlement) -> bool:
	if party == null or settlement == null or settlement.is_hideout:
		return false
	if party.kingdom_id == &"":
		return false
	return settlement.kingdom_id == party.kingdom_id


func _trade_targets(campaign: Campaign, kind: String) -> Array:
	var result: Array = []
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement != null and settlement.kind == kind:
			result.append(settlement)
	result.sort_custom(func(a, b): return String(a.id) < String(b.id))
	return result


func _total_clan_debt(campaign: Campaign) -> float:
	var total := 0.0
	for raw_clan in campaign.registry.clans.values():
		var clan: CampaignClan = raw_clan
		if clan != null:
			total += maxf(0.0, clan.debt)
	return total


func get_market(settlement_id: StringName) -> CampaignMarket:
	var value: Variant = markets.get(String(settlement_id))
	return value as CampaignMarket


func get_workshop(workshop_id: StringName) -> CampaignWorkshop:
	var value: Variant = workshops.get(String(workshop_id))
	return value as CampaignWorkshop


func get_contract(contract_id: StringName) -> CampaignContract:
	var value: Variant = contracts.get(String(contract_id))
	return value as CampaignContract


func workshops_for(settlement_id: StringName) -> Array:
	var result: Array = []
	for raw_workshop in _sorted_values(workshops):
		var workshop: CampaignWorkshop = raw_workshop
		if workshop != null and workshop.settlement_id == settlement_id:
			result.append(workshop)
	return result


func available_workshop(settlement_id: StringName) -> CampaignWorkshop:
	for raw_workshop in workshops_for(settlement_id):
		var workshop: CampaignWorkshop = raw_workshop
		if workshop != null and workshop.purchasable and workshop.owner_hero_id == &"" and workshop.owner_clan_id != &"":
			return workshop
	return null


func market_summary(settlement_id: StringName, limit: int = 8) -> Array:
	var campaign := get_campaign()
	var market := get_market(settlement_id)
	if campaign == null or market == null:
		return []
	var rows: Array = []
	for raw_item in campaign.catalog.item_types.values():
		var item: CampaignItemType = raw_item
		rows.append({
			"item_id": String(item.id),
			"name": item.name,
			"category": item.category,
			"buy": market.buy_price(item),
			"sell": market.sell_price(item),
			"stock": market.stock_of(item.id),
			"demand": market.demand_of(item.id),
		})
	rows.sort_custom(func(a, b): return float(a["stock"]) < float(b["stock"]))
	if rows.size() > limit:
		rows = rows.slice(0, limit)
	return rows


func buy_item(settlement_id: StringName, item_id: StringName, quantity: int, hero_id: StringName) -> Dictionary:
	var campaign := get_campaign()
	var market := get_market(settlement_id)
	var item := campaign.catalog.get_item(item_id) if campaign != null else null
	if campaign == null or market == null or item == null:
		return {"ok": false, "reason": "unknown market or item"}
	if quantity <= 0:
		return {"ok": false, "reason": "quantity must be positive"}
	if not _player_at(campaign, settlement_id):
		return {"ok": false, "reason": "the company must be in the settlement"}
	if market.stock_of(item_id) + 0.0001 < float(quantity):
		return {"ok": false, "reason": "not enough stock"}
	var cost := market.buy_price(item) * quantity
	if campaign.player_gold() < cost:
		return {"ok": false, "reason": "not enough coin"}
	campaign.set_player_gold(campaign.player_gold() - cost)
	var party := campaign.get_player_party()
	if party == null:
		return {"ok": false, "reason": "no player party"}
	party.items.add(item.id, quantity, item.weight, item.base_value, item.food_value)
	market.take_stock(item.id, float(quantity))
	market.record_trade(float(cost))
	market.recompute_prices(campaign.catalog, campaign.clock.day_index())
	_add_ledger(campaign, hero_id, -cost, "purchase", "%s x%d" % [item.name, quantity])
	campaign.events.market_traded.emit(settlement_id, item.id, quantity, cost, hero_id)
	return {"ok": true, "cost": cost, "item": item.id, "quantity": quantity}


func sell_item(settlement_id: StringName, item_id: StringName, quantity: int, hero_id: StringName) -> Dictionary:
	var campaign := get_campaign()
	var market := get_market(settlement_id)
	var item := campaign.catalog.get_item(item_id) if campaign != null else null
	var party := campaign.get_player_party() if campaign != null else null
	if campaign == null or market == null or item == null or party == null:
		return {"ok": false, "reason": "unknown market or item"}
	if quantity <= 0:
		return {"ok": false, "reason": "quantity must be positive"}
	if not _player_at(campaign, settlement_id):
		return {"ok": false, "reason": "the company must be in the settlement"}
	if party.items.count_of(item_id) < quantity:
		return {"ok": false, "reason": "not enough goods"}
	var revenue := market.sell_price(item) * quantity
	party.items.remove(item_id, quantity)
	market.add_stock(item_id, float(quantity))
	market.record_trade(float(revenue))
	market.recompute_prices(campaign.catalog, campaign.clock.day_index())
	campaign.set_player_gold(campaign.player_gold() + revenue)
	_add_ledger(campaign, hero_id, revenue, "sale", "%s x%d" % [item.name, quantity])
	campaign.events.market_traded.emit(settlement_id, item.id, quantity, revenue, hero_id)
	return {"ok": true, "revenue": revenue, "item": item.id, "quantity": quantity}


func buy_workshop(settlement_id: StringName, workshop_id: StringName, hero_id: StringName) -> Dictionary:
	var campaign := get_campaign()
	var workshop := get_workshop(workshop_id)
	if campaign == null or workshop == null:
		return {"ok": false, "reason": "unknown workshop"}
	if workshop.settlement_id != settlement_id or not _player_at(campaign, settlement_id):
		return {"ok": false, "reason": "the company must be in the settlement"}
	if not workshop.purchasable or workshop.owner_hero_id != &"" or workshop.owner_clan_id == &"":
		return {"ok": false, "reason": "workshop is not for sale"}
	if campaign.player_gold() < workshop.purchase_cost:
		return {"ok": false, "reason": "not enough coin"}
	campaign.set_player_gold(campaign.player_gold() - workshop.purchase_cost)
	workshop.owner_hero_id = hero_id
	_add_ledger(campaign, hero_id, -workshop.purchase_cost, "workshop", "Bought %s" % workshop.display_name())
	campaign.events.workshop_purchased.emit(workshop.id, hero_id, workshop.purchase_cost)
	return {"ok": true, "cost": workshop.purchase_cost, "workshop": workshop.id}


func hire_workshop_manager(settlement_id: StringName, workshop_id: StringName, hero_id: StringName) -> Dictionary:
	var campaign := get_campaign()
	var workshop := get_workshop(workshop_id)
	if campaign == null or workshop == null:
		return {"ok": false, "reason": "unknown workshop"}
	if workshop.owner_hero_id != hero_id:
		return {"ok": false, "reason": "workshop is not yours"}
	if workshop.settlement_id != settlement_id or not _player_at(campaign, settlement_id):
		return {"ok": false, "reason": "the company must be in the settlement"}
	if workshop.manager_hired:
		return {"ok": false, "reason": "manager already hired"}
	var cost := 120
	if campaign.player_gold() < cost:
		return {"ok": false, "reason": "not enough coin"}
	campaign.set_player_gold(campaign.player_gold() - cost)
	workshop.manager_hired = true
	_add_ledger(campaign, hero_id, -cost, "manager", workshop.display_name())
	return {"ok": true, "cost": cost, "workshop": workshop.id}


func recruit_from_settlement(settlement_id: StringName, quantity: int, hero_id: StringName, troop_id: StringName = &"") -> Dictionary:
	var campaign := get_campaign()
	var settlement := campaign.registry.get_settlement(settlement_id) if campaign != null else null
	var party := campaign.get_player_party() if campaign != null else null
	if campaign == null or settlement == null or party == null:
		return {"ok": false, "reason": "unknown settlement"}
	if quantity <= 0:
		return {"ok": false, "reason": "quantity must be positive"}
	if not _player_at(campaign, settlement_id):
		return {"ok": false, "reason": "the company must be in the settlement"}
	if settlement.recruit_pool.is_empty():
		return {"ok": false, "reason": "no recruits are available"}
	var chosen := troop_id
	if chosen == &"":
		var keys: Array = settlement.recruit_pool.keys()
		keys.sort()
		chosen = StringName(String(keys[0]))
	var available := int(settlement.recruit_pool.get(String(chosen), 0))
	if available <= 0:
		return {"ok": false, "reason": "no recruits of that type"}
	quantity = mini(quantity, available)
	var troop := campaign.catalog.get_troop(chosen)
	if troop == null:
		return {"ok": false, "reason": "unknown troop type"}
	var cost := troop.recruit_cost * quantity
	if campaign.player_gold() < cost:
		return {"ok": false, "reason": "not enough coin"}
	campaign.set_player_gold(campaign.player_gold() - cost)
	party.troops.add(chosen, quantity, 0, 0, troop.power, troop.is_mounted, troop.is_ranged)
	settlement.recruit_pool[String(chosen)] = available - quantity
	if int(settlement.recruit_pool[String(chosen)]) <= 0:
		settlement.recruit_pool.erase(String(chosen))
	_add_ledger(campaign, hero_id, -cost, "recruit", "%s x%d" % [troop.name, quantity])
	return {"ok": true, "cost": cost, "troop": chosen, "quantity": quantity}


func start_building(settlement_id: StringName, building_id: String, hero_id: StringName) -> Dictionary:
	var campaign := get_campaign()
	var settlement := campaign.registry.get_settlement(settlement_id) if campaign != null else null
	if campaign == null or settlement == null or economy_catalog == null:
		return {"ok": false, "reason": "unknown settlement"}
	var building_def := economy_catalog.building(building_id)
	if building_def.is_empty():
		return {"ok": false, "reason": "unknown building"}
	if settlement.building_queue.size() > 0:
		return {"ok": false, "reason": "another building is already under construction"}
	if not _player_at(campaign, settlement_id):
		return {"ok": false, "reason": "the company must be in the settlement"}
	var cost := int(building_def.get("cost", 100))
	if campaign.player_gold() < cost:
		return {"ok": false, "reason": "not enough coin"}
	campaign.set_player_gold(campaign.player_gold() - cost)
	settlement.building_queue.append(building_id)
	settlement.building_progress = 0.0
	_add_ledger(campaign, hero_id, -cost, "building", "Started %s" % String(building_def.get("name", building_id)))
	return {"ok": true, "cost": cost, "building": building_id}

func take_loan(hero_id: StringName, amount: int, creditor_clan_id: StringName = &"") -> Dictionary:
	var campaign := get_campaign()
	var hero := campaign.registry.get_hero(hero_id) if campaign != null else null
	if campaign == null or hero == null:
		return {"ok": false, "reason": "unknown hero"}
	if amount <= 0:
		return {"ok": false, "reason": "amount must be positive"}
	if loans.has(String(hero_id)):
		return {"ok": false, "reason": "a loan is already outstanding"}
	var credit_limit := LOAN_BASE_CREDIT + maxi(0, hero.renown) * 10 + maxi(0, hero.power)
	credit_limit = mini(credit_limit, 1200)
	if amount > credit_limit:
		return {"ok": false, "reason": "credit limit is %d" % credit_limit}
	var creditor := creditor_clan_id
	if creditor == &"":
		var clan_ids: Array = campaign.registry.clans.keys()
		clan_ids.sort()
		if not clan_ids.is_empty():
			creditor = StringName(String(clan_ids[0]))
	var day := campaign.clock.day_index()
	loans[String(hero_id)] = {
		"hero_id": String(hero_id),
		"principal": amount,
		"balance": float(amount),
		"creditor_clan_id": String(creditor),
		"started_day": day,
		"due_day": day + LOAN_TERM_DAYS,
	}
	campaign.set_player_gold(campaign.player_gold() + amount)
	_add_ledger(campaign, hero_id, amount, "loan", "Borrowed from %s" % String(creditor))
	campaign.events.loan_changed.emit(hero_id, amount, "borrowed")
	return {"ok": true, "amount": amount, "creditor": creditor}


func repay_loan(hero_id: StringName, amount: int) -> Dictionary:
	var campaign := get_campaign()
	if campaign == null or not loans.has(String(hero_id)):
		return {"ok": false, "reason": "no outstanding loan"}
	if amount <= 0:
		return {"ok": false, "reason": "amount must be positive"}
	var loan: Dictionary = loans[String(hero_id)]
	var balance := float(loan.get("balance", 0.0))
	var payment := mini(amount, mini(campaign.player_gold(), int(ceil(balance))))
	if payment <= 0:
		return {"ok": false, "reason": "not enough coin"}
	campaign.set_player_gold(campaign.player_gold() - payment)
	balance = maxf(0.0, balance - float(payment))
	loan["balance"] = balance
	var creditor := StringName(String(loan.get("creditor_clan_id", "")))
	var clan := campaign.registry.get_clan(creditor)
	if clan != null:
		clan.gold += payment
	if balance <= 0.0:
		loans.erase(String(hero_id))
	else:
		loans[String(hero_id)] = loan
	_add_ledger(campaign, hero_id, -payment, "repayment", "Loan repayment")
	campaign.events.loan_changed.emit(hero_id, -payment, "repaid")
	return {"ok": true, "amount": payment, "remaining": balance}


func accept_contract(contract_id: StringName, hero_id: StringName) -> Dictionary:
	var campaign := get_campaign()
	var contract := get_contract(contract_id)
	if campaign == null or contract == null:
		return {"ok": false, "reason": "unknown contract"}
	if not contract.is_open():
		return {"ok": false, "reason": "contract is not open"}
	contract.status = CampaignContract.STATUS_ACTIVE
	contract.taker_hero_id = hero_id
	campaign.events.contract_accepted.emit(contract.id, hero_id)
	return {"ok": true, "contract": contract.id, "reward": contract.reward}


func deliver_contract(contract_id: StringName, hero_id: StringName) -> Dictionary:
	var campaign := get_campaign()
	var contract := get_contract(contract_id)
	var party := campaign.get_player_party() if campaign != null else null
	if campaign == null or contract == null or party == null:
		return {"ok": false, "reason": "unknown contract"}
	if not contract.is_active() or contract.taker_hero_id != hero_id:
		return {"ok": false, "reason": "contract is not yours"}
	if party.current_settlement_id != contract.destination_settlement_id:
		return {"ok": false, "reason": "not at the destination"}
	if party.items.count_of(contract.item_id) < contract.quantity:
		return {"ok": false, "reason": "not enough goods to deliver"}
	party.items.remove(contract.item_id, contract.quantity)
	var market := get_market(contract.destination_settlement_id)
	if market != null:
		market.add_stock(contract.item_id, float(contract.quantity))
		market.record_trade(float(contract.reward))
		market.recompute_prices(campaign.catalog, campaign.clock.day_index())
	campaign.set_player_gold(campaign.player_gold() + contract.reward)
	contract.status = CampaignContract.STATUS_COMPLETED
	_add_ledger(campaign, hero_id, contract.reward, "contract", String(contract.id))
	campaign.events.contract_completed.emit(contract.id, hero_id, contract.reward)
	return {"ok": true, "reward": contract.reward, "contract": contract.id}


func player_ledger(hero_id: StringName, limit: int = 40) -> Array:
	var entries: Variant = ledger_by_hero.get(String(hero_id), [])
	if not (entries is Array):
		return []
	var source: Array = entries
	var count := mini(maxi(0, limit), source.size())
	return source.slice(source.size() - count, source.size())


func player_loans(hero_id: StringName) -> Array:
	var loan: Variant = loans.get(String(hero_id), {})
	if not (loan is Dictionary) or (loan as Dictionary).is_empty():
		return []
	return [(loan as Dictionary).duplicate(true)]


func player_contracts(hero_id: StringName) -> Array:
	var result: Array = []
	for raw_contract in _sorted_values(contracts):
		var contract: CampaignContract = raw_contract
		if contract != null and contract.taker_hero_id == hero_id and contract.is_active():
			result.append(contract)
	return result


func available_contracts(settlement_id: StringName = &"") -> Array:
	var result: Array = []
	for raw_contract in _sorted_values(contracts):
		var contract: CampaignContract = raw_contract
		if contract == null or not contract.is_open():
			continue
		if settlement_id == &"" or contract.issuer_settlement_id == settlement_id or contract.destination_settlement_id == settlement_id:
			result.append(contract)
	return result


func economy_summary() -> Dictionary:
	var campaign := get_campaign()
	if campaign == null:
		return {}
	var owned := 0
	for raw_workshop in workshops.values():
		var workshop: CampaignWorkshop = raw_workshop
		if workshop != null and workshop.owner_hero_id == campaign.player_hero_id:
			owned += 1
	return {
		"markets": markets.size(),
		"workshops": workshops.size(),
		"owned_workshops": owned,
		"open_contracts": available_contracts().size(),
		"active_contracts": player_contracts(campaign.player_hero_id).size(),
		"loans": player_loans(campaign.player_hero_id).size(),
		"ledger_entries": player_ledger(campaign.player_hero_id, 100).size(),
		"clan_debt": _total_clan_debt(campaign),
		"stats": _last_stats.duplicate(true),
	}


func settlement_summary(settlement_id: StringName) -> Dictionary:
	var campaign := get_campaign()
	var settlement := campaign.registry.get_settlement(settlement_id) if campaign != null else null
	var market := get_market(settlement_id)
	if campaign == null or settlement == null or market == null:
		return {}
	var rows := market_summary(settlement_id, 10)
	var available := available_contracts(settlement_id)
	var first_contract: CampaignContract = null
	if not available.is_empty():
		first_contract = available[0] as CampaignContract
	return {
		"id": String(settlement.id),
		"name": settlement.name,
		"kind": settlement.kind,
		"prosperity": settlement.prosperity,
		"loyalty": settlement.loyalty,
		"security": settlement.security,
		"militia": settlement.militia,
		"food_security": settlement.food_security,
		"population": settlement.population,
		"market": rows,
		"workshops": workshops_for(settlement_id),
		"contract": first_contract,
		"building_queue": settlement.building_queue.duplicate(),
		"building_progress": settlement.building_progress,
		"recruit_pool": settlement.recruit_pool.duplicate(true),
	}


func _player_at(campaign: Campaign, settlement_id: StringName) -> bool:
	var party := campaign.get_player_party()
	return party != null and party.current_settlement_id == settlement_id


func _serialized_object_array(source: Dictionary) -> Array:
	var result: Array = []
	var keys: Array = source.keys()
	keys.sort()
	for key in keys:
		var value: Variant = source[key]
		if value is Object and (value as Object).has_method("to_dict"):
			result.append(value.to_dict())
	return result


func _serialized_dictionary(source: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	var keys: Array = source.keys()
	keys.sort()
	for key in keys:
		var value: Variant = source[key]
		if value is Dictionary:
			result[String(key)] = (value as Dictionary).duplicate(true)
		elif value is Array:
			result[String(key)] = (value as Array).duplicate(true)
		else:
			result[String(key)] = value
	return result


func _serialized_nested_dictionary(source: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	var keys: Array = source.keys()
	keys.sort()
	for key in keys:
		var value: Variant = source[key]
		if value is Array:
			var copied: Array = []
			for item in value:
				copied.append((item as Dictionary).duplicate(true) if item is Dictionary else item)
			result[String(key)] = copied
		else:
			result[String(key)] = value
	return result


func _load_float_dictionary(raw: Variant, target: Dictionary) -> void:
	if not (raw is Dictionary):
		return
	var keys: Array = (raw as Dictionary).keys()
	keys.sort()
	for key in keys:
		target[String(key)] = float((raw as Dictionary)[key])


func _sorted_values(source: Dictionary) -> Array:
	var result: Array = []
	var keys: Array = source.keys()
	keys.sort()
	for key in keys:
		result.append(source[key])
	return result



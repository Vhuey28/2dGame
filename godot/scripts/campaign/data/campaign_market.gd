class_name CampaignMarket
extends RefCounted
## A settlement market with bounded supply/demand prices.
##
## Stock is kept as floats so production and consumption can meet in the middle.
## Prices are cached integers because that is what the player sees and pays.

var settlement_id: StringName = &""
var stock: Dictionary = {}
var demand: Dictionary = {}
var prices: Dictionary = {}
var trade_volume: float = 0.0
var last_price_day: int = -1

var _price_model: CampaignTradePriceModel


func _init(p_settlement_id: StringName = &"") -> void:
	settlement_id = p_settlement_id
	_price_model = CampaignTradePriceModel.new()


func seed_from(catalog: CampaignCatalog, settlement: CampaignSettlement) -> void:
	stock.clear()
	demand.clear()
	prices.clear()
	if catalog == null or settlement == null:
		return
	for raw_item in catalog.item_types.values():
		var item: CampaignItemType = raw_item
		var target := target_stock(settlement, item)
		demand[String(item.id)] = target
		var multiplier := _starting_multiplier(settlement.kind, item)
		stock[String(item.id)] = maxf(0.0, target * multiplier)
	recompute_prices(catalog)


func target_stock(settlement: CampaignSettlement, item: CampaignItemType) -> float:
	if settlement == null or item == null:
		return 1.0
	var base := 1.0
	match item.category:
		"FOOD":
			base = maxf(12.0, float(settlement.population) * 0.06)
		"GOODS":
			base = 10.0
		"EQUIPMENT":
			base = 3.0
		"LIVESTOCK":
			base = 1.5
		_:
			base = 6.0
	if settlement.is_hideout:
		return maxf(1.0, base * 0.15)
	match settlement.kind:
		CampaignSettlement.KIND_VILLAGE:
			if item.category == "FOOD":
				base *= 1.35
			elif item.category == "GOODS":
				base *= 0.5
			elif item.category == "EQUIPMENT":
				base *= 0.2
			else:
				base *= 0.6
		CampaignSettlement.KIND_CASTLE:
			if item.category == "FOOD":
				base *= 0.75
			elif item.category == "GOODS":
				base *= 0.6
			elif item.category == "EQUIPMENT":
				base *= 1.2
			else:
				base *= 0.7
		CampaignSettlement.KIND_TOWN:
			if item.category == "GOODS":
				base *= 1.15
			elif item.category == "EQUIPMENT":
				base *= 0.8
	return maxf(1.0, base)


func _starting_multiplier(kind: String, item: CampaignItemType) -> float:
	match kind:
		CampaignSettlement.KIND_VILLAGE:
			return 1.55 if item.category == "FOOD" else 0.8
		CampaignSettlement.KIND_TOWN:
			return 1.25
		CampaignSettlement.KIND_CASTLE:
			return 1.0
		_:
			return 0.35


func stock_of(item_id: StringName) -> float:
	return float(stock.get(String(item_id), 0.0))


func demand_of(item_id: StringName) -> float:
	return float(demand.get(String(item_id), 1.0))


func add_stock(item_id: StringName, amount: float) -> void:
	if amount <= 0.0:
		return
	var key := String(item_id)
	stock[key] = float(stock.get(key, 0.0)) + amount


func take_stock(item_id: StringName, amount: float) -> float:
	if amount <= 0.0:
		return 0.0
	var key := String(item_id)
	var available := float(stock.get(key, 0.0))
	var taken := minf(available, amount)
	stock[key] = available - taken
	return taken


func recompute_prices(catalog: CampaignCatalog, day: int = -1) -> void:
	prices.clear()
	if catalog == null:
		return
	for raw_item in catalog.item_types.values():
		var item: CampaignItemType = raw_item
		var key := String(item.id)
		prices[key] = _price_model.buy_price(
			item.base_value,
			float(stock.get(key, 0.0)),
			float(demand.get(key, 1.0))
		)
	last_price_day = day


func buy_price(item: CampaignItemType) -> int:
	if item == null:
		return 0
	var key := String(item.id)
	if not prices.has(key):
		prices[key] = _price_model.buy_price(
			item.base_value,
			float(stock.get(key, 0.0)),
			float(demand.get(key, 1.0))
		)
	return int(prices[key])


func sell_price(item: CampaignItemType) -> int:
	if item == null:
		return 0
	return _price_model.sell_price(
		item.base_value,
		float(stock.get(String(item.id), 0.0)),
		float(demand.get(String(item.id), 1.0))
	)


func record_trade(amount: float) -> void:
	trade_volume += maxf(0.0, amount)


func food_value() -> float:
	var total := 0.0
	# The catalog is not stored on the market; each caller supplies item values
	# when it needs a category-aware total. This fallback keeps the model simple.
	for value in stock.values():
		total += float(value)
	return total


func to_dict() -> Dictionary:
	return {
		"settlement_id": String(settlement_id),
		"stock": stock.duplicate(true),
		"demand": demand.duplicate(true),
		"prices": prices.duplicate(true),
		"trade_volume": trade_volume,
		"last_price_day": last_price_day,
	}


static func from_dict(data: Dictionary) -> CampaignMarket:
	var market := CampaignMarket.new(StringName(String(data.get("settlement_id", ""))))
	var raw_stock: Variant = data.get("stock", {})
	if raw_stock is Dictionary:
		for key in raw_stock:
			market.stock[String(key)] = float((raw_stock as Dictionary)[key])
	var raw_demand: Variant = data.get("demand", {})
	if raw_demand is Dictionary:
		for key in raw_demand:
			market.demand[String(key)] = float((raw_demand as Dictionary)[key])
	var raw_prices: Variant = data.get("prices", {})
	if raw_prices is Dictionary:
		for key in raw_prices:
			market.prices[String(key)] = int((raw_prices as Dictionary)[key])
	market.trade_volume = float(data.get("trade_volume", 0.0))
	market.last_price_day = int(data.get("last_price_day", -1))
	return market

class_name CampaignTradePriceModel
extends RefCounted
## Supply/demand price curve for settlement markets.
##
## Prices are intentionally bounded so a shortage is visible and profitable
## without letting a single trade or raid send the economy to zero/infinity.

const ELASTICITY := 0.6
const DEMAND_SOFTENER := 10.0
const MIN_FACTOR := 0.5
const MAX_FACTOR := 3.0


func price_float(base_value: float, supply: float, demand: float) -> float:
	var safe_supply := maxf(0.0, supply)
	var safe_demand := maxf(1.0, demand)
	var ratio := (safe_demand + DEMAND_SOFTENER) / (safe_supply + DEMAND_SOFTENER)
	var factor := clampf(pow(ratio, ELASTICITY), MIN_FACTOR, MAX_FACTOR)
	return maxf(1.0, base_value * factor)


func buy_price(base_value: float, supply: float, demand: float) -> int:
	return maxi(1, int(ceil(price_float(base_value, supply, demand))))


func sell_price(base_value: float, supply: float, demand: float) -> int:
	return maxi(1, int(floor(price_float(base_value, supply, demand) * 0.78)))


func price_breakdown(base_value: float, supply: float, demand: float) -> CampaignExplainedNumber:
	var explained := CampaignExplainedNumber.new(base_value)
	explained.add(float(buy_price(base_value, supply, demand)) - base_value, "Supply and demand")
	return explained

class_name CampaignClanFinanceModel
extends RefCounted
## Peacetime clan income and garrison cost formulas.
##
## Keep every term visible so the preview and tests can explain finance rather
## than treating a clan treasury as a magic number.

const POPULATION_TAX := 0.35
const PROSPERITY_TAX := 1.8
const TRADE_TAX := 0.02


func fief_tax(settlement: CampaignSettlement, trade_volume: float = 0.0) -> int:
	if settlement == null or settlement.is_hideout:
		return 0
	var value := (
		float(settlement.population) * POPULATION_TAX
		+ settlement.prosperity * PROSPERITY_TAX
		+ maxf(0.0, trade_volume) * TRADE_TAX
	)
	return maxi(0, int(round(value)))


func tax_breakdown(settlement: CampaignSettlement, trade_volume: float = 0.0) -> CampaignExplainedNumber:
	var explained := CampaignExplainedNumber.new(0.0)
	if settlement == null or settlement.is_hideout:
		return explained
	explained.add(float(settlement.population) * POPULATION_TAX, "Population")
	explained.add(settlement.prosperity * PROSPERITY_TAX, "Prosperity")
	explained.add(maxf(0.0, trade_volume) * TRADE_TAX, "Trade")
	return explained

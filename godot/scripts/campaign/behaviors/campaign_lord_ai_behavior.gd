class_name LordAIBehavior
extends CampaignBehavior
## Lord AI behavior - manages utility-scored decision making for lord parties.

var campaign: Campaign
var decision_maker: AiDecisionMaker
var _think_stagger: Dictionary = {}  # party_id -> next think hour

func _init() -> void:
	super(&"lord_ai")


func register_events(events: CampaignEvents) -> void:
	events.hourly_tick.connect(_on_hourly_tick)
	events.daily_tick.connect(_on_daily_tick)
	events.party_arrived.connect(_on_party_arrived)


func on_campaign_start() -> void:
	campaign = get_campaign()
	if campaign != null:
		decision_maker = AiDecisionMaker.new(campaign)
		_register_actions()


func on_campaign_loaded() -> void:
	campaign = get_campaign()
	if campaign != null:
		decision_maker = AiDecisionMaker.new(campaign)
		_register_actions()


func _register_actions() -> void:
	if decision_maker == null:
		return

	decision_maker.register_action(AiActionPatrolAround.new())
	decision_maker.register_action(AiActionDefendSettlement.new())
	decision_maker.register_action(AiActionGoHome.new())
	decision_maker.register_action(AiActionEngageParty.new())
	decision_maker.register_action(AiActionFlee.new())
	decision_maker.register_action(AiActionRecruitTroops.new())
	decision_maker.register_action(AiActionRaidVillage.new())
	decision_maker.register_action(AiActionBesiegeSettlement.new())
	decision_maker.register_action(AiActionCreateArmy.new())
	decision_maker.register_action(AiActionJoinArmy.new())
	decision_maker.register_action(AiActionVisitTown.new())
	decision_maker.register_action(AiActionResupply.new())
	decision_maker.register_action(AiActionSellPrisonersLoot.new())
	# Phase 8 actions
	decision_maker.register_action(AiActionManageNotables.new())
	decision_maker.register_action(AiActionMercenaryContract.new())
	decision_maker.register_action(AiActionManagePrisoners.new())
	decision_maker.register_action(AiActionSuppressRebellion.new())


func save_data() -> Dictionary:
	return {
		"think_stagger": _think_stagger,
		"action_locks": {},
		"current_actions": {},
	}


func load_data(data: Dictionary) -> void:
	_think_stagger = data.get("think_stagger", {})
	if decision_maker != null:
		# Restore locks and current actions
		pass


func _on_hourly_tick(hour_index: int) -> void:
	if campaign == null or decision_maker == null:
		return

	# Staggered think for all lord parties
	for raw_party in campaign.registry.parties.values():
		var party: CampaignMobileParty = raw_party
		if party == null or not party.is_active:
			continue
		if party.party_kind != CampaignMobileParty.KIND_LORD:
			continue
		if party.ignore_ai:
			continue
		if party.ai_state.get("in_event", false):
			continue
		if party.army != &"" and not party.is_army_leader:
			continue

		decision_maker.maybe_think(party, hour_index)


func _on_daily_tick(day_index: int) -> void:
	# Daily AI maintenance
	if campaign == null:
		return

	# Clean up old stagger entries
	var current_day := campaign.clock.day_index()
	var to_remove := []
	for party_id in _think_stagger:
		if _think_stagger[party_id] < current_day - 7:
			to_remove.append(party_id)
	for id in to_remove:
		_think_stagger.erase(id)


func _on_party_arrived(party_id, settlement_id) -> void:
	# Handle party arrival events
	pass
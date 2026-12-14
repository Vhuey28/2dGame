class_name CampaignFiefDistributionBehavior
extends CampaignBehavior
## Minimal fief distribution support for settlement claims and ruler-seat allocation.

var campaign: Campaign


func _init(behavior_id: StringName = &"fief_distribution") -> void:
	super(behavior_id)


func register_events(_events: CampaignEvents) -> void:
	pass


func on_campaign_start() -> void:
	campaign = get_campaign()


func on_campaign_loaded() -> void:
	campaign = get_campaign()


func propose_fief_distribution(
	kingdom_id: StringName,
	settlement_id: StringName,
	claimant_clan_id: StringName = &"",
	vote_duration_days: int = 2
) -> CampaignKingdomDecision:
	if campaign == null:
		return null
	var settlement := campaign.get_settlement(settlement_id)
	if settlement == null:
		return null
	var target_clan_id := claimant_clan_id
	if target_clan_id == &"":
		target_clan_id = settlement.owner_clan_id if settlement.owner_clan_id != &"" else kingdom_id
	return campaign.propose_decision(
		kingdom_id,
		CampaignKingdomDecision.KIND_SETTLEMENT_CLAIMANT,
		settlement_id,
		target_clan_id,
		["approve", "reject"],
		vote_duration_days
	)


func distribute_fief(
	kingdom_id: StringName,
	settlement_id: StringName,
	claimant_clan_id: StringName = &""
) -> bool:
	if campaign == null:
		return false
	var settlement := campaign.get_settlement(settlement_id)
	if settlement == null:
		return false
	var clan_id := claimant_clan_id
	if clan_id == &"":
		var kingdom := campaign.get_kingdom(kingdom_id)
		if kingdom != null and kingdom.ruler_clan_id != &"":
			clan_id = kingdom.ruler_clan_id
		else:
			clan_id = settlement.owner_clan_id
	if clan_id == &"":
		return false
	settlement.owner_clan_id = clan_id
	settlement.kingdom_id = kingdom_id
	if campaign.events != null:
		campaign.events.notification.emit("%s distributed %s" % [String(clan_id), settlement.name], "info")
	return true

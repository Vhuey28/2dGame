class_name CampaignDefectionBehavior
extends CampaignBehavior
## Weekly defection check for clans dissatisfied with their kingdom.

var campaign: Campaign


func _init() -> void:
	super(&"defection")


func register_events(events: CampaignEvents) -> void:
	events.daily_tick.connect(_on_daily_tick)


func on_campaign_start() -> void:
	campaign = get_campaign()


func on_campaign_loaded() -> void:
	campaign = get_campaign()


func evaluate_defection(clan_id: StringName) -> StringName:
	if campaign == null:
		return &""
	var clan := campaign.get_clan(clan_id)
	if clan == null or clan.kingdom_id == &"":
		return &""
	var kingdom := campaign.get_kingdom(clan.kingdom_id)
	if kingdom == null:
		return &""
	var relation_table: CampaignRelationTable = null
	if campaign.rumor != null and campaign.rumor.get_relation_table() != null:
		relation_table = campaign.rumor.get_relation_table()
	var ruler_clan := campaign.get_clan(kingdom.ruler_clan_id)
	var ruler_relation := 0.0
	if ruler_clan != null and relation_table != null:
		ruler_relation = float(relation_table.get_relation(clan_id, ruler_clan.id))
	if ruler_relation >= 15.0:
		return &""
	var best_target: StringName = &""
	var best_score := 0.0
	for raw_target in campaign.kingdoms():
		var target: CampaignKingdom = raw_target
		if target.id == kingdom.id or target.is_eliminated:
			continue
		var target_ruler_clan := campaign.get_clan(target.ruler_clan_id)
		if target_ruler_clan == null:
			continue
		var target_relation := 0.0
		if relation_table != null:
			target_relation = float(relation_table.get_relation(clan_id, target_ruler_clan.id))
		if target_relation <= ruler_relation + 6.0:
			continue
		var defection_score := CampaignDiplomacyModel.defection_probability_for_kingdom(clan, kingdom, target, relation_table)
		if defection_score > best_score:
			best_score = defection_score
			best_target = target.id
	if best_score >= 0.58:
		return best_target
	return &""


func _on_daily_tick(_day_index: int) -> void:
	if campaign == null:
		return
	for raw_clan in campaign.clans():
		var clan: CampaignClan = raw_clan
		if clan == null or clan.kingdom_id == &"":
			continue
		if clan.is_ruling_clan:
			continue
		var target_kingdom_id := evaluate_defection(clan.id)
		if target_kingdom_id == &"":
			continue
		var from_kingdom_id := clan.kingdom_id
		var to_kingdom := campaign.get_kingdom(target_kingdom_id)
		if to_kingdom == null:
			continue
		clan.kingdom_id = target_kingdom_id
		var from_kingdom := campaign.get_kingdom(from_kingdom_id)
		if from_kingdom != null:
			from_kingdom.clan_ids.erase(clan.id)
		if not to_kingdom.clan_ids.has(clan.id):
			to_kingdom.clan_ids.append(clan.id)
		if campaign.events != null:
			campaign.events.clan_defected.emit(clan.id, from_kingdom_id, target_kingdom_id)

class_name CampaignBanditBehavior
extends CampaignBehavior
## Keeps bandit parties near their hideout, hunting weak parties and retreating
## when they encounter a superior force.

const PERCEPTION_RADIUS := 480.0
const HOME_RADIUS := 1700.0
const HOME_ARRIVAL_RADIUS := 160.0
const ATTACK_STRENGTH_RATIO := 0.8
const FLEE_STRENGTH_RATIO := 1.25
const REST_HOURS := 12


func _init() -> void:
	super(&"bandit")


func register_events(events: CampaignEvents) -> void:
	events.daily_tick.connect(_on_daily_tick)


func _on_daily_tick(_day_index: int) -> void:
	var campaign := get_campaign()
	if campaign == null:
		return
	var hour_index := campaign.clock.hour_index()
	for raw_party in campaign.registry.parties.values():
		var party: CampaignMobileParty = raw_party
		if party == null or party.party_kind != CampaignMobileParty.KIND_BANDIT:
			continue
		_think_party(party, hour_index)


func _think_party(party: CampaignMobileParty, hour_index: int) -> void:
	var campaign := get_campaign()
	if campaign == null or not party.is_active or party.ignore_ai:
		return
	if party.ai_state.get("fleeing", false) or _is_in_active_event(party):
		return

	var hideout := _get_hideout(party)
	if hideout == null:
		return
	party.home_settlement_id = hideout.id

	var carrying_prisoners := party.prisoners.total_count() > 0
	var carrying_loot := int(party.ai_state.get("bandit_loot_gold", 0)) > 0
	if carrying_prisoners or carrying_loot:
		if party.position.distance_to(hideout.position) <= HOME_ARRIVAL_RADIUS:
			if party.is_moving() and party.target_settlement_id == hideout.id:
				party.ai_state["bandit_mode"] = "returning"
				return
			_deliver_payload(party, hideout, hour_index)
			return
		if party.target_settlement_id != hideout.id:
			campaign.order_party_to_settlement(party.id, hideout.id)
		party.ai_state["bandit_mode"] = "returning"
		return

	if hour_index < int(party.ai_state.get("bandit_rest_until_hour", 0)):
		party.ai_state["bandit_mode"] = "resting"
		return

	var bandit_strength := _healthy_strength(party)
	if bandit_strength <= 0.0:
		return
	var nearby := campaign.movement.perceive(party.id, PERCEPTION_RADIUS)
	var weakest_target: CampaignMobileParty = null
	for perceived in nearby:
		var target := campaign.get_party(StringName(String(perceived.get("party_id", ""))))
		if target == null or not target.is_active or target.current_settlement_id != &"":
			continue
		if target.party_kind == CampaignMobileParty.KIND_BANDIT or _is_in_active_event(target):
			continue
		var target_strength := _healthy_strength(target)
		if target_strength >= bandit_strength * FLEE_STRENGTH_RATIO:
			_return_to_hideout(party, hideout)
			return
		if target_strength <= 0.0 or target_strength > bandit_strength * ATTACK_STRENGTH_RATIO:
			continue
		weakest_target = target
		break

	if weakest_target != null:
		if party.ai_state.get("bandit_target_id", "") != String(weakest_target.id):
			if campaign.order_party(party.id, weakest_target.position):
				party.ai_state["bandit_target_id"] = String(weakest_target.id)
		party.ai_state["bandit_mode"] = "hunting"
		return

	party.ai_state.erase("bandit_target_id")
	if party.position.distance_to(hideout.position) > HOME_RADIUS:
		_return_to_hideout(party, hideout)
	elif not party.is_moving():
		_wander_near_hideout(party, hideout)


func _is_in_active_event(party: CampaignMobileParty) -> bool:
	var campaign := get_campaign()
	if campaign == null:
		return false
	var event_id := StringName(String(party.ai_state.get("map_event_id", party.map_event_id)))
	if event_id == &"":
		return false
	var event := campaign.encounter.get_event(event_id) if campaign.encounter != null else null
	if event != null and event.is_active():
		return true
	party.ai_state.erase("map_event_id")
	party.ai_state.erase("event_role")
	party.map_event_id = &""
	return false


func _get_hideout(party: CampaignMobileParty) -> CampaignSettlement:
	var campaign := get_campaign()
	if campaign == null:
		return null
	var home := campaign.get_settlement(party.home_settlement_id)
	if home != null and home.is_hideout:
		return home
	for raw_settlement in campaign.registry.settlements.values():
		var settlement: CampaignSettlement = raw_settlement
		if settlement != null and settlement.is_hideout:
			return settlement
	return null


func _healthy_strength(party: CampaignMobileParty) -> float:
	var strength := 0.0
	for raw_entry in party.troops.entries:
		var entry: Dictionary = raw_entry
		var healthy := maxi(0, int(entry.get("count", 0)) - int(entry.get("wounded", 0)))
		strength += float(healthy) * float(entry.get("power", 1.0))
	return strength


func _return_to_hideout(party: CampaignMobileParty, hideout: CampaignSettlement) -> void:
	var campaign := get_campaign()
	if campaign == null:
		return
	if party.target_settlement_id != hideout.id:
		campaign.order_party_to_settlement(party.id, hideout.id)
	party.ai_state["bandit_mode"] = "returning"


func _deliver_payload(party: CampaignMobileParty, hideout: CampaignSettlement, hour_index: int) -> void:
	if party.prisoners.total_count() > 0:
		party.gold += party.prisoners.total_count() * 25
		party.prisoners.clear()
	party.ai_state["bandit_loot_gold"] = 0
	party.ai_state.erase("bandit_target_id")
	party.ai_state["bandit_mode"] = "resting"
	party.ai_state["bandit_rest_until_hour"] = hour_index + REST_HOURS
	party.current_settlement_id = hideout.id


func _wander_near_hideout(party: CampaignMobileParty, hideout: CampaignSettlement) -> void:
	var campaign := get_campaign()
	if campaign == null:
		return
	var rng := campaign.rng.stream(&"bandit")
	var angle := rng.randf_range(0.0, TAU)
	var radius := rng.randf_range(300.0, 1100.0)
	var target := hideout.position + Vector2(cos(angle), sin(angle)) * radius
	if campaign.order_party(party.id, target):
		party.ai_state["bandit_mode"] = "roaming"

class_name CampaignMovementBehavior
extends CampaignBehavior
## Moves every active party along cached paths and maintains broadphase data.

var pathfinding: CampaignPathfindingService
var spatial_hash: CampaignSpatialHash
var speed_model: CampaignSpeedModel

var _movement_count: int = 0
var _arrival_count: int = 0


func _init() -> void:
	super(&"movement")


func configure_runtime(campaign: Campaign) -> void:
	if campaign == null:
		pathfinding = null
		spatial_hash = null
		speed_model = null
		return
	pathfinding = campaign.pathfinding
	spatial_hash = campaign.spatial_hash
	speed_model = CampaignSpeedModel.new(campaign.terrain)


func register_events(events: CampaignEvents) -> void:
	events.movement_tick.connect(_on_movement_tick)
	events.hourly_tick.connect(_on_hourly_tick)


func on_campaign_start() -> void:
	configure_runtime(get_campaign())


func on_campaign_loaded() -> void:
	configure_runtime(get_campaign())


func order_party(party_id: StringName, target_position: Vector2, target_settlement_id: StringName = &"") -> bool:
	var campaign := get_campaign()
	if campaign == null or pathfinding == null:
		return false
	var party := campaign.get_party(party_id)
	if party == null:
		return false
	var path := pathfinding.request(party.position, target_position)
	if path.is_empty():
		return false
	party.path = path
	party.path_index = 0
	party.target_position = target_position
	party.target_settlement_id = target_settlement_id
	party.current_settlement_id = &""
	party.speed = speed_of(party_id)
	party.is_active = true
	campaign.events.party_order_issued.emit(party_id, target_settlement_id)
	return true


func order_party_to_settlement(party_id: StringName, settlement_id: StringName) -> bool:
	var campaign := get_campaign()
	if campaign == null:
		return false
	var settlement := campaign.get_settlement(settlement_id)
	if settlement == null:
		return false
	return order_party(party_id, settlement.position, settlement_id)


func cancel_party(party_id: StringName) -> void:
	var campaign := get_campaign()
	if campaign == null:
		return
	var party := campaign.get_party(party_id)
	if party != null:
		party.stop()


func speed_of(party_id: StringName) -> float:
	var campaign := get_campaign()
	if campaign == null or speed_model == null:
		return 1.0
	return speed_model.speed_of(campaign.get_party(party_id), campaign)


func speed_breakdown(party_id: StringName) -> CampaignExplainedNumber:
	var campaign := get_campaign()
	if campaign == null or speed_model == null:
		return CampaignExplainedNumber.new(1.0)
	return speed_model.calculate(campaign.get_party(party_id), campaign)


func parties_near(world_position: Vector2, radius: float) -> Array:
	var campaign := get_campaign()
	if campaign == null or spatial_hash == null:
		return []
	var result: Array = []
	for raw_id in spatial_hash.query(world_position, radius):
		var party := campaign.get_party(StringName(String(raw_id)))
		if party != null and party.position.distance_to(world_position) <= radius:
			result.append(party)
	return result


func perceive(party_id: StringName, radius: float) -> Array:
	var campaign := get_campaign()
	if campaign == null:
		return []
	var observer := campaign.get_party(party_id)
	if observer == null:
		return []
	var result: Array = []
	for raw_party in parties_near(observer.position, radius):
		var party: CampaignMobileParty = raw_party
		if party.id == observer.id or not party.is_visible:
			continue
		result.append({
			"party_id": String(party.id),
			"kind": party.party_kind,
			"distance": observer.position.distance_to(party.position),
			"position": party.position,
		})
	result.sort_custom(func(a, b): return float(a["distance"]) < float(b["distance"]))
	return result


func nearest_party(party_id: StringName, radius: float) -> CampaignMobileParty:
	var campaign := get_campaign()
	if campaign == null:
		return null
	var perceived := perceive(party_id, radius)
	if perceived.is_empty():
		return null
	return campaign.get_party(StringName(String(perceived[0]["party_id"])))


func _on_hourly_tick(_hour_index: int) -> void:
	var campaign := get_campaign()
	if campaign == null or speed_model == null:
		return
	for raw_party in campaign.registry.parties.values():
		var party: CampaignMobileParty = raw_party
		if party.is_moving():
			party.speed = maxf(CampaignSpeedModel.MIN_SPEED, speed_model.calculate(party, campaign).result())


func _on_movement_tick(dt_hours: float) -> void:
	var campaign := get_campaign()
	if campaign == null or dt_hours <= 0.0:
		return
	var parties: Array = campaign.registry.parties.values()
	for raw_party in parties:
		var party: CampaignMobileParty = raw_party
		if not party.is_moving() or not party.is_active:
			continue
		_move_party(party, dt_hours)
	if spatial_hash != null:
		spatial_hash.rebuild(parties)
	_movement_count += 1


func _move_party(party: CampaignMobileParty, dt_hours: float) -> void:
	var remaining_distance := maxf(CampaignSpeedModel.MIN_SPEED, party.speed) * dt_hours
	var path_size := party.path.size()
	while remaining_distance > 0.0 and party.path_index < path_size:
		var waypoint := party.path[party.path_index]
		var distance := party.position.distance_to(waypoint)
		if distance <= remaining_distance:
			party.position = waypoint
			remaining_distance -= distance
			party.path_index += 1
		else:
			party.position = party.position.move_toward(waypoint, remaining_distance)
			remaining_distance = 0.0
	if party.path_index >= path_size:
		_finish_party(party)


func _finish_party(party: CampaignMobileParty) -> void:
	var campaign := get_campaign()
	if campaign == null:
		return
	var target_id := party.target_settlement_id
	party.arrive_at(target_id)
	_arrival_count += 1
	campaign.events.party_arrived.emit(party.id, target_id)


func movement_count() -> int:
	return _movement_count


func arrival_count() -> int:
	return _arrival_count

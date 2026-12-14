class_name CampaignPartyVisualPool
extends Node2D
## Batched, pooled party markers for the sandbox map.
##
## Only the nearest N parties are selected each frame; the node draws all of them
## itself instead of creating one Node2D per party. The player party is always
## included and is drawn last so it stays readable.

const MAX_DEFAULT := 240
const VIEW_RADIUS := 780.0

var campaign: Campaign
var max_visuals: int = MAX_DEFAULT
var map_rect: Rect2 = Rect2()
var map_bounds: Rect2 = Rect2(0, 0, 1280, 800)
var focus_world: Vector2 = Vector2(640, 400)
var view_radius: float = VIEW_RADIUS

var _selected: Array = []


func configure(p_campaign: Campaign) -> void:
	campaign = p_campaign
	_selected.clear()
	queue_redraw()


func update_view(p_map_rect: Rect2, p_focus_world: Vector2, p_view_radius: float = VIEW_RADIUS) -> void:
	map_rect = p_map_rect
	focus_world = p_focus_world
	view_radius = p_view_radius
	_select_parties()
	queue_redraw()


func visual_count() -> int:
	return _selected.size()


func _select_parties() -> void:
	_selected.clear()
	if campaign == null:
		return
	var player_party := campaign.get_player_party()
	var candidates := campaign.parties_near(focus_world, view_radius)
	if candidates.is_empty():
		for raw_party in campaign.parties():
			var party: CampaignMobileParty = raw_party
			if party.position.distance_to(focus_world) <= view_radius:
				candidates.append(party)
	candidates.sort_custom(func(a, b):
		var party_a: CampaignMobileParty = a
		var party_b: CampaignMobileParty = b
		return party_a.position.distance_squared_to(focus_world) < party_b.position.distance_squared_to(focus_world)
	)
	for raw_party in candidates:
		if _selected.size() >= max_visuals:
			break
		var party: CampaignMobileParty = raw_party
		if party == player_party:
			continue
		_selected.append(party)
	if player_party != null:
		_selected.append(player_party)


func _draw() -> void:
	if map_rect.size.x <= 0.0 or map_rect.size.y <= 0.0:
		return
	for raw_party in _selected:
		var party: CampaignMobileParty = raw_party
		if not party.is_visible:
			continue
		var screen := _world_to_screen(party.position)
		if not map_rect.has_point(screen):
			continue
		if party.party_kind == CampaignMobileParty.KIND_PLAYER:
			continue
		var radius := 1.8
		if party.party_kind == CampaignMobileParty.KIND_LORD:
			radius = 2.8
		elif party.party_kind == CampaignMobileParty.KIND_CARAVAN:
			radius = 2.3
		draw_circle(screen, radius + 1.0, Color(0.02, 0.03, 0.04, 0.55))
		draw_circle(screen, radius, _kind_color(party))

	var player_party: CampaignMobileParty = campaign.get_player_party() if campaign != null else null
	if player_party != null and player_party.is_visible:
		var player_screen := _world_to_screen(player_party.position)
		if map_rect.has_point(player_screen):
			if player_party.is_moving():
				var target_screen := _world_to_screen(player_party.target_position)
				draw_dashed_line(player_screen, target_screen, Color(0.98, 0.85, 0.36, 0.55), 1.5, 5.0)
			draw_circle(player_screen, 10.0, Color(0.02, 0.03, 0.04, 0.9))
			draw_circle(player_screen, 7.0, Color("f4d35e"))
			draw_arc(player_screen, 11.0, 0.0, TAU, 24, Color.WHITE, 1.8)


func _kind_color(party: CampaignMobileParty) -> Color:
	match party.party_kind:
		CampaignMobileParty.KIND_LORD:
			return Color("75a9d6")
		CampaignMobileParty.KIND_CARAVAN:
			return Color("d7b35a")
		CampaignMobileParty.KIND_VILLAGER:
			return Color("91b878")
		CampaignMobileParty.KIND_BANDIT:
			return Color("c35a4d")
		CampaignMobileParty.KIND_PATROL:
			return Color("9bb4c2")
		CampaignMobileParty.KIND_MERCENARY:
			return Color("b08bc4")
		CampaignMobileParty.KIND_REBEL:
			return Color("d1874f")
		CampaignMobileParty.KIND_MILITIA:
			return Color("7fa37c")
		_:
			return Color("b5aa91")


func _world_to_screen(world_position: Vector2) -> Vector2:
	var normalized := Vector2(world_position.x / map_bounds.size.x, world_position.y / map_bounds.size.y)
	return map_rect.position + normalized * map_rect.size

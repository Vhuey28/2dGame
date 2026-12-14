extends Node
## Regression checks for campaign map geometry, the static terrain cache, and visual interpolation.

var failures: int = 0
var checks: int = 0


func _ready() -> void:
	var world := CampaignWorld.new(4242)
	var screen := CampaignScreen.new()
	screen.setup(world)
	_check(CampaignScreen.MAP_RECT.end.y <= CampaignScreen.TAB_BAR_RECT.position.y,
		"campaign map and tab bar occupy separate screen regions")
	_check(CampaignScreen.TAB_BAR_RECT.end.y <= CampaignScreen.PANEL_RECT.position.y,
		"tab bar ends before the campaign panel")
	var clipped_road := screen._clip_line_to_map(Vector2(-20, 200), Vector2(800, 200))
	_check(clipped_road.size() == 2
		and clipped_road[0].x >= CampaignScreen.MAP_RECT.position.x
		and clipped_road[1].x <= CampaignScreen.MAP_RECT.end.x,
		"map roads are clipped to the map viewport")
	_check(screen._terrain_texture != null, "static terrain cache is created during screen setup")
	if screen._terrain_texture != null:
		_check(screen._terrain_texture.get_size() == Vector2i(
			world.terrain_cols * CampaignScreen.TERRAIN_PIXELS_PER_CELL,
			world.terrain_rows * CampaignScreen.TERRAIN_PIXELS_PER_CELL),
			"terrain texture matches the world grid")
		var cached_texture := screen._terrain_texture
		screen._ensure_terrain_cache()
		_check(screen._terrain_texture == cached_texture, "terrain texture is reused between redraws")

	var target_id := 0
	for settlement_id in world.settlements:
		if int(settlement_id) != int(world.player["settlement_id"]):
			target_id = int(settlement_id)
			break
	var start_position := Vector2(float(world.player["x"]), float(world.player["y"]))
	var travel := world.begin_travel_to(target_id)
	_check(bool(travel.get("ok", false)), "player travel starts for interpolation check")
	if bool(travel.get("ok", false)):
		world.minute = 30
		world._accumulator = 0.5
		var visual_position := screen._visual_player_position()
		var target: Dictionary = world.settlements[target_id]
		var target_position := Vector2(float(target["x"]), float(target["y"]))
		_check(visual_position.distance_to(start_position) > 0.1,
			"player marker advances fractionally between simulation ticks")
		_check(visual_position.distance_to(target_position) < start_position.distance_to(target_position),
			"interpolated player marker moves toward its destination")
		_check(Vector2(float(world.player["x"]), float(world.player["y"])) == start_position,
			"visual interpolation leaves deterministic simulation state unchanged")
		var route: Array = world.player["travel_route"]
		if route.size() >= 2:
			var a: Dictionary = world.settlements[int(route[0])]
			var b: Dictionary = world.settlements[int(route[1])]
			var a_pos := Vector2(float(a["x"]), float(a["y"]))
			var b_pos := Vector2(float(b["x"]), float(b["y"]))
			var progress := 0.2
			var army := {
				"id": 900001, "x": a_pos.lerp(b_pos, progress).x,
				"y": a_pos.lerp(b_pos, progress).y, "garrison": false,
				"player_commanded": false, "routed": false, "soldiers": 120,
				"morale": 0.8, "route": route, "route_index": 0, "progress": progress,
			}
			var army_visual := screen._visual_army_position(army)
			_check(army_visual.distance_to(a_pos.lerp(b_pos, progress)) > 0.1,
				"field army markers interpolate between hourly simulation ticks")
			var caravan := {
				"x": a_pos.lerp(b_pos, progress).x, "y": a_pos.lerp(b_pos, progress).y,
				"state": "TRAVELING", "route": route, "route_index": 0, "progress": progress,
			}
			var caravan_visual := screen._visual_caravan_position(caravan)
			_check(caravan_visual.distance_to(a_pos.lerp(b_pos, progress)) > 0.1,
				"caravan markers interpolate between hourly simulation ticks")
		screen.paused = true
		_check(screen._visual_player_position() == start_position,
			"paused map markers do not extrapolate")

	print("Campaign map render checks: %d passed, %d failed" % [checks - failures, failures])
	screen.free()
	get_tree().quit(1 if failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("  PASS  %s" % label)
	else:
		failures += 1
		printerr("  FAIL  %s" % label)

class_name CampaignSerializer
extends RefCounted
## Versioned JSON persistence for the campaign.
##
## Version 3 is the first save format owned by the new Campaign root. It stores
## registry objects (including parties and their paths) and rebuilds derived
## navigation state on load. The old CampaignWorld v2 save remains in place for
## the legacy campaign screen until the UI migration lands.

const SAVE_VERSION := 3
const MIN_SUPPORTED_VERSION := 3


static func save_to_dict(campaign: Campaign) -> Dictionary:
	var behavior_data: Array = []
	for behavior in campaign.behaviors:
		var raw_data: Dictionary = behavior.save_data()
		var sorted_data: Dictionary = _sort_dict_keys(raw_data)
		behavior_data.append({
			"id": String(behavior.behavior_id()),
			"data": sorted_data,
		})
	return {
		"version": SAVE_VERSION,
		"content_version": campaign.content_version,
		"seed": campaign.seed,
		"clock": campaign.clock.to_dict(),
		"rng": campaign.rng.save_state(),
		"registry": campaign.registry.to_dict(),
		"player_hero_id": String(campaign.player_hero_id),
		"player_party_id": String(campaign.player_party_id),
		"player": campaign.player.duplicate(true),
		"player_fate": campaign.player_fate,
		"scenario": campaign.scenario.duplicate(true),
		"road_links": campaign.road_links.duplicate(true),
		"behaviors": behavior_data,
	}


static func _sort_dict_keys(dict: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	var keys: Array = dict.keys()
	keys.sort()
	for key in keys:
		var value: Variant = dict[key]
		if value is Dictionary:
			result[key] = _sort_dict_keys(value)
		elif value is Array:
			result[key] = _sort_array_elements(value)
		else:
			result[key] = value
	return result


static func _sort_array_elements(arr: Array) -> Array:
	var result: Array = []
	for item in arr:
		if item is Dictionary:
			result.append(_sort_dict_keys(item))
		elif item is Array:
			result.append(_sort_array_elements(item))
		else:
			result.append(item)
	return result


static func save_to_file(campaign: Campaign, path: String) -> Error:
	var data := save_to_dict(campaign)
	var json := JSON.stringify(data, "\t")
	var directory := path.get_base_dir()
	if not directory.is_empty():
		DirAccess.make_dir_recursive_absolute(directory)
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write campaign save: %s" % temp_path)
		return FileAccess.get_open_error()
	file.store_string(json)
	file.close()
	var absolute_path := ProjectSettings.globalize_path(path)
	var absolute_temp := ProjectSettings.globalize_path(temp_path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(absolute_path)
	var rename_error := DirAccess.rename_absolute(absolute_temp, absolute_path)
	if rename_error != OK:
		push_error("Cannot finalize campaign save: %s" % path)
	return rename_error


static func from_save_dict(data: Dictionary) -> Campaign:
	var version := int(data.get("version", 0))
	if version < MIN_SUPPORTED_VERSION:
		push_error("Unsupported campaign save version %d (need %d+)" % [version, MIN_SUPPORTED_VERSION])
		return null
	var campaign := Campaign.new(int(data.get("seed", Campaign.DEFAULT_SEED)), false)
	if not _apply_dict(campaign, data):
		return null
	return campaign


static func load_into_campaign(campaign: Campaign, path: String) -> Error:
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var raw := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		push_error("Campaign save is not a JSON object: %s" % path)
		return ERR_PARSE_ERROR
	var data: Dictionary = parsed
	if not _apply_dict(campaign, data):
		return ERR_INVALID_DATA
	return OK


static func _apply_dict(campaign: Campaign, data: Dictionary) -> bool:
	var version := int(data.get("version", 0))
	if version < MIN_SUPPORTED_VERSION:
		push_error("Unsupported campaign save version %d" % version)
		return false

	# Restore RNG state FIRST so behaviors use correct RNG during loading
	var raw_rng: Variant = data.get("rng", {})
	if raw_rng is Dictionary:
		campaign.rng.load_state(raw_rng)

	campaign.seed = int(data.get("seed", campaign.seed))
	campaign.content_version = int(data.get("content_version", campaign.content_version))
	campaign.player_fate = String(data.get("player_fate", Campaign.PLAYER_FATE_STANDARD))
	campaign.player_hero_id = StringName(String(data.get("player_hero_id", "")))
	campaign.player_party_id = StringName(String(data.get("player_party_id", "")))

	var raw_registry: Variant = data.get("registry", {})
	if raw_registry is Dictionary:
		campaign.registry.from_dict(raw_registry)

	var raw_player: Variant = data.get("player", {})
	campaign.player = (raw_player as Dictionary).duplicate(true) if raw_player is Dictionary else {}

	var raw_scenario: Variant = data.get("scenario", {})
	campaign.scenario = (raw_scenario as Dictionary).duplicate(true) if raw_scenario is Dictionary else {}

	var raw_roads: Variant = data.get("road_links", [])
	campaign.road_links = (raw_roads as Array).duplicate(true) if raw_roads is Array else {}

	# Behavior creation must not run start hooks while loading: those hooks would
	# issue fresh trade orders or seed new markets over the saved state.
	campaign._generated = false
	campaign.rebuild_navigation()
	campaign._ensure_movement_behavior()
	campaign._ensure_economy_behavior()
	campaign._ensure_encounter_behavior()
	campaign._ensure_bandit_behavior()
	campaign._ensure_rumor_behavior()
	campaign._ensure_social_behavior()
	campaign._ensure_hero_lifecycle_behavior()
	campaign._ensure_dialogue_behavior()
	campaign._ensure_diplomacy_behavior()
	campaign._ensure_defection_behavior()
	campaign._ensure_succession_behavior()
	campaign._ensure_fief_distribution_behavior()
	campaign._ensure_policy_behavior()
	campaign._ensure_world_log_behavior()
	campaign._ensure_lord_ai_behavior()
	campaign._ensure_mercenary_behavior()
	_load_behaviors(campaign, data.get("behaviors", []))
	campaign._generated = true
	if campaign.economy != null and not campaign.economy.is_initialized():
		campaign.economy.on_campaign_start()

	var raw_clock: Variant = data.get("clock", {})
	if raw_clock is Dictionary:
		campaign.clock.from_dict(raw_clock)

	# Restore RNG state LAST to ensure deterministic final state (in case any behavior used RNG during loading)
	raw_rng = data.get("rng", {})
	if raw_rng is Dictionary:
		campaign.rng.load_state(raw_rng)

	campaign.scheduler.reset()

	return true


static func _load_behaviors(campaign: Campaign, raw_behaviors: Variant) -> void:
	if not (raw_behaviors is Array):
		return
	for raw_entry in raw_behaviors:
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry
		var behavior_id := StringName(String(entry.get("id", "")))
		var behavior := campaign.get_behavior(behavior_id)
		if behavior == null:
			continue
		var raw_data: Variant = entry.get("data", {})
		if raw_data is Dictionary:
			behavior.load_data(raw_data)
			# on_campaign_loaded() can modify serialized state (e.g., policy behavior rebuilds kingdom policies,
			# economy behavior recomputes market prices). Skip during load to preserve determinism.
			# Events are already connected via register_events() in add_behavior().
			# behavior.on_campaign_loaded()
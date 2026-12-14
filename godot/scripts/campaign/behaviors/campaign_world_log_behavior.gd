class_name CampaignWorldLogBehavior
extends CampaignBehavior
## Chronicle entries for the living campaign world.
##
## Keeps a bounded, reproducible history of major events so the UI, debug tools,
## and encyclopedia can render a compact world log without coupling to specific
## gameplay systems. The behavior intentionally stores only data snapshots rather
## than live references, keeping saves deterministic and cheap to serialize.

const DEFAULT_LIMIT := 200

var entries: Array = []
var max_entries: int = DEFAULT_LIMIT


func _init() -> void:
	super(&"world_log")


func register_events(events: CampaignEvents) -> void:
	events.chronicle_entry.connect(_on_chronicle_entry)
	events.war_declared.connect(_on_war_declared)
	events.war_ended.connect(_on_war_ended)
	events.policy_added.connect(_on_policy_added)
	events.policy_removed.connect(_on_policy_removed)
	events.influence_changed.connect(_on_influence_changed)
	events.ruler_changed.connect(_on_ruler_changed)
	events.clan_defected.connect(_on_clan_defected)
	events.kingdom_eliminated.connect(_on_kingdom_eliminated)
	events.kingdom_decision_proposed.connect(_on_decision_proposed)
	events.kingdom_decision_resolved.connect(_on_decision_resolved)


func append_entry(entry: Dictionary) -> Dictionary:
	if not (entry is Dictionary):
		return {}
	var payload: Dictionary = (entry as Dictionary).duplicate(true)
	if not payload.has("day"):
		var campaign := get_campaign()
		if campaign != null:
			payload["day"] = campaign.clock.day_index()
		else:
			payload["day"] = 0
	if not payload.has("type"):
		payload["type"] = "event"
	if not payload.has("actors"):
		payload["actors"] = []
	if not payload.has("location"):
		payload["location"] = ""
	if not payload.has("text_key"):
		payload["text_key"] = "event"
	if not payload.has("params"):
		payload["params"] = {}
	entries.append(payload)
	if entries.size() > max_entries:
		entries = entries.slice(entries.size() - max_entries, entries.size())
	return payload


func recent(limit: int = 20) -> Array:
	if limit <= 0:
		return []
	if entries.is_empty():
		return []
	var start := maxi(0, entries.size() - limit)
	return entries.slice(start, entries.size())


func save_data() -> Dictionary:
	return {
		"entries": entries.duplicate(true),
		"max_entries": max_entries,
	}


func load_data(data: Dictionary) -> void:
	entries.clear()
	var raw_entries: Variant = data.get("entries", [])
	if raw_entries is Array:
		entries = (raw_entries as Array).duplicate(true)
	max_entries = int(data.get("max_entries", DEFAULT_LIMIT))
	if max_entries <= 0:
		max_entries = DEFAULT_LIMIT


func _on_chronicle_entry(entry: Dictionary) -> void:
	append_entry(entry)


func _on_war_declared(faction_a, faction_b) -> void:
	append_entry({
		"day": get_campaign().clock.day_index() if get_campaign() != null else 0,
		"type": "war_declared",
		"actors": [String(faction_a), String(faction_b)],
		"location": "",
		"text_key": "war_declared",
		"params": {"faction_a": String(faction_a), "faction_b": String(faction_b)},
	})


func _on_war_ended(faction_a, faction_b, tribute_from, tribute_gold_per_day) -> void:
	append_entry({
		"day": get_campaign().clock.day_index() if get_campaign() != null else 0,
		"type": "war_ended",
		"actors": [String(faction_a), String(faction_b)],
		"location": "",
		"text_key": "war_ended",
		"params": {
			"faction_a": String(faction_a),
			"faction_b": String(faction_b),
			"tribute_from": String(tribute_from),
			"tribute_gold_per_day": int(tribute_gold_per_day),
		},
	})


func _on_policy_added(kingdom_id, policy_id) -> void:
	append_entry({
		"day": get_campaign().clock.day_index() if get_campaign() != null else 0,
		"type": "policy_added",
		"actors": [String(kingdom_id)],
		"location": "",
		"text_key": "policy_added",
		"params": {"kingdom_id": String(kingdom_id), "policy_id": String(policy_id)},
	})


func _on_policy_removed(kingdom_id, policy_id) -> void:
	append_entry({
		"day": get_campaign().clock.day_index() if get_campaign() != null else 0,
		"type": "policy_removed",
		"actors": [String(kingdom_id)],
		"location": "",
		"text_key": "policy_removed",
		"params": {"kingdom_id": String(kingdom_id), "policy_id": String(policy_id)},
	})


func _on_influence_changed(clan_id, delta, reason) -> void:
	append_entry({
		"day": get_campaign().clock.day_index() if get_campaign() != null else 0,
		"type": "influence_changed",
		"actors": [String(clan_id)],
		"location": "",
		"text_key": "influence_changed",
		"params": {"clan_id": String(clan_id), "delta": float(delta), "reason": String(reason)},
	})


func _on_ruler_changed(kingdom_id, old_ruler_clan_id, new_ruler_clan_id) -> void:
	append_entry({
		"day": get_campaign().clock.day_index() if get_campaign() != null else 0,
		"type": "ruler_changed",
		"actors": [String(kingdom_id), String(old_ruler_clan_id), String(new_ruler_clan_id)],
		"location": "",
		"text_key": "ruler_changed",
		"params": {
			"kingdom_id": String(kingdom_id),
			"old_ruler_clan_id": String(old_ruler_clan_id),
			"new_ruler_clan_id": String(new_ruler_clan_id),
		},
	})


func _on_clan_defected(clan_id, from_kingdom, to_kingdom) -> void:
	append_entry({
		"day": get_campaign().clock.day_index() if get_campaign() != null else 0,
		"type": "clan_defected",
		"actors": [String(clan_id), String(from_kingdom), String(to_kingdom)],
		"location": "",
		"text_key": "clan_defected",
		"params": {
			"clan_id": String(clan_id),
			"from_kingdom": String(from_kingdom),
			"to_kingdom": String(to_kingdom),
		},
	})


func _on_kingdom_eliminated(kingdom_id, reason) -> void:
	append_entry({
		"day": get_campaign().clock.day_index() if get_campaign() != null else 0,
		"type": "kingdom_eliminated",
		"actors": [String(kingdom_id)],
		"location": "",
		"text_key": "kingdom_eliminated",
		"params": {"kingdom_id": String(kingdom_id), "reason": String(reason)},
	})


func _on_decision_proposed(decision_id, kind, kingdom_id) -> void:
	append_entry({
		"day": get_campaign().clock.day_index() if get_campaign() != null else 0,
		"type": "decision_proposed",
		"actors": [String(kingdom_id), String(decision_id)],
		"location": "",
		"text_key": "decision_proposed",
		"params": {"decision_id": String(decision_id), "kind": String(kind), "kingdom_id": String(kingdom_id)},
	})


func _on_decision_resolved(decision_id, outcome) -> void:
	append_entry({
		"day": get_campaign().clock.day_index() if get_campaign() != null else 0,
		"type": "decision_resolved",
		"actors": [String(decision_id)],
		"location": "",
		"text_key": "decision_resolved",
		"params": {"decision_id": String(decision_id), "outcome": String(outcome)},
	})

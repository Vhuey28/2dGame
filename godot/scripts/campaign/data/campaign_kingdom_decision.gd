class_name CampaignKingdomDecision
extends RefCounted
## A proposal put to a kingdom's clans, resolved after a voting window.
##
## Decisions are pure data. The politics behavior decides who proposes, how
## clans vote, and what happens when the votes are counted. Keeping the record
## separate makes the flow saveable and testable without the behavior.

const KIND_DECLARE_WAR := "DECLARE_WAR"
const KIND_MAKE_PEACE := "MAKE_PEACE"
const KIND_ANNEX_FIEF_TO_CLAN := "ANNEX_FIEF_TO_CLAN"
const KIND_SETTLEMENT_CLAIMANT := "SETTLEMENT_CLAIMANT"
const KIND_POLICY_ADD := "POLICY_ADD"
const KIND_POLICY_REMOVE := "POLICY_REMOVE"
const KIND_EXPEL_CLAN := "EXPEL_CLAN"
const KIND_RULER_ELECTION := "RULER_ELECTION"
const KIND_ALLIANCE := "ALLIANCE"
const KIND_NON_AGGRESSION_PACT := "NON_AGGRESSION_PACT"

const STATUS_OPEN := "OPEN"
const STATUS_RESOLVED := "RESOLVED"
const STATUS_CANCELLED := "CANCELLED"

var id: StringName = &""
var kingdom_id: StringName = &""
var kind: String = KIND_DECLARE_WAR
var proposer_clan_id: StringName = &""
var target_id: StringName = &""
var options: Array = []
var start_day: int = 0
var conclude_day: int = 0
## clan_id -> {option: String, influence_spent: float}
var supporters: Dictionary = {}
var status: String = STATUS_OPEN
var outcome: String = ""
var resolved_day: int = -1
var payload: Dictionary = {}


func _init(p_id: StringName = &"", p_kind: String = KIND_DECLARE_WAR) -> void:
	id = p_id
	kind = p_kind


func is_open() -> bool:
	return status == STATUS_OPEN


func is_concluded(day_index: int) -> bool:
	return is_open() and day_index >= conclude_day


func add_support(
	clan_id: StringName,
	option: String,
	influence_spent: float,
	base_weight: float
) -> void:
	if not options.has(option):
		options.append(option)
	var existing: Variant = supporters.get(clan_id)
	var spent := influence_spent
	if existing is Dictionary:
		spent += float((existing as Dictionary).get("influence_spent", 0.0))
	supporters[clan_id] = {
		"option": option,
		"influence_spent": spent,
		"weight": base_weight + pow(maxf(0.0, spent), 0.8),
	}


func leading_option() -> String:
	var totals: Dictionary = {}
	for raw_clan_id in supporters:
		var support: Variant = supporters[raw_clan_id]
		if not (support is Dictionary):
			continue
		var record: Dictionary = support
		var option := String(record.get("option", ""))
		totals[option] = float(totals.get(option, 0.0)) + float(record.get("weight", 0.0))
	var best := ""
	var best_weight := -1.0
	for option in totals:
		var weight := float(totals[option])
		if weight > best_weight:
			best = String(option)
			best_weight = weight
	return best


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"kingdom_id": String(kingdom_id),
		"kind": kind,
		"proposer_clan_id": String(proposer_clan_id),
		"target_id": String(target_id),
		"options": options.duplicate(),
		"start_day": start_day,
		"conclude_day": conclude_day,
		"supporters": supporters.duplicate(true),
		"status": status,
		"outcome": outcome,
		"resolved_day": resolved_day,
		"payload": payload.duplicate(true),
	}


static func from_dict(data: Dictionary) -> CampaignKingdomDecision:
	var decision := CampaignKingdomDecision.new(
		StringName(String(data.get("id", ""))),
		String(data.get("kind", KIND_DECLARE_WAR))
	)
	decision.kingdom_id = StringName(String(data.get("kingdom_id", "")))
	decision.proposer_clan_id = StringName(String(data.get("proposer_clan_id", "")))
	decision.target_id = StringName(String(data.get("target_id", "")))
	var raw_options: Variant = data.get("options", [])
	decision.options = (raw_options as Array).duplicate() if raw_options is Array else []
	decision.start_day = int(data.get("start_day", 0))
	decision.conclude_day = int(data.get("conclude_day", 0))
	var raw_supporters: Variant = data.get("supporters", {})
	decision.supporters = (raw_supporters as Dictionary).duplicate(true) if raw_supporters is Dictionary else {}
	decision.status = String(data.get("status", STATUS_OPEN))
	decision.outcome = String(data.get("outcome", ""))
	decision.resolved_day = int(data.get("resolved_day", -1))
	var raw_payload: Variant = data.get("payload", {})
	decision.payload = (raw_payload as Dictionary).duplicate(true) if raw_payload is Dictionary else {}
	return decision

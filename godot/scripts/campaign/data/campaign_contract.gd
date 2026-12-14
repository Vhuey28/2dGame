class_name CampaignContract
extends RefCounted
## A delivery contract generated from a visible market shortage.

const STATUS_OPEN := "OPEN"
const STATUS_ACTIVE := "ACTIVE"
const STATUS_COMPLETED := "COMPLETED"
const STATUS_EXPIRED := "EXPIRED"
const STATUS_FAILED := "FAILED"

var id: StringName = &""
var issuer_settlement_id: StringName = &""
var destination_settlement_id: StringName = &""
var item_id: StringName = &""
var quantity: int = 0
var reward: int = 0
var status: String = STATUS_OPEN
var taker_hero_id: StringName = &""
var created_day: int = 0
var due_day: int = 0


func is_open() -> bool:
	return status == STATUS_OPEN


func is_active() -> bool:
	return status == STATUS_ACTIVE


func is_finished() -> bool:
	return status == STATUS_COMPLETED or status == STATUS_EXPIRED or status == STATUS_FAILED


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"issuer_settlement_id": String(issuer_settlement_id),
		"destination_settlement_id": String(destination_settlement_id),
		"item_id": String(item_id),
		"quantity": quantity,
		"reward": reward,
		"status": status,
		"taker_hero_id": String(taker_hero_id),
		"created_day": created_day,
		"due_day": due_day,
	}


static func from_dict(data: Dictionary) -> CampaignContract:
	var contract := CampaignContract.new()
	contract.id = StringName(String(data.get("id", "")))
	contract.issuer_settlement_id = StringName(String(data.get("issuer_settlement_id", "")))
	contract.destination_settlement_id = StringName(String(data.get("destination_settlement_id", "")))
	contract.item_id = StringName(String(data.get("item_id", "")))
	contract.quantity = int(data.get("quantity", 0))
	contract.reward = int(data.get("reward", 0))
	contract.status = String(data.get("status", STATUS_OPEN))
	contract.taker_hero_id = StringName(String(data.get("taker_hero_id", "")))
	contract.created_day = int(data.get("created_day", 0))
	contract.due_day = int(data.get("due_day", 0))
	return contract

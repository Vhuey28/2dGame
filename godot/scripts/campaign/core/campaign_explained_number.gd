class_name CampaignExplainedNumber
extends RefCounted
## A player-facing number with its contributing lines.
##
## Behaviors should return this instead of an unexplained float. The UI can
## print the lines so the player can always see why a value is what it is.

var base: float = 0.0
var lines: Array = []


func _init(p_base: float = 0.0) -> void:
	base = p_base


func add(value: float, label: String) -> void:
	lines.append({"label": label, "value": value, "is_factor": false})


func add_factor(factor: float, label: String) -> void:
	lines.append({"label": label, "value": factor, "is_factor": true})


func result() -> float:
	var adds := 0.0
	var factors := 0.0
	for raw_line in lines:
		var line: Dictionary = raw_line
		if bool(line.get("is_factor", false)):
			factors += float(line.get("value", 0.0))
		else:
			adds += float(line.get("value", 0.0))
	return (base + adds) * (1.0 + factors)


func describe() -> String:
	var parts: Array = []
	for raw_line in lines:
		var line: Dictionary = raw_line
		var value := float(line.get("value", 0.0))
		if bool(line.get("is_factor", false)):
			parts.append("%s %+.0f%%" % [String(line.get("label", "")), value * 100.0])
		else:
			parts.append("%s %+.2f" % [String(line.get("label", "")), value])
	var suffix := ""
	if not parts.is_empty():
		suffix = " (" + ", ".join(parts) + ")"
	return "%.2f%s" % [result(), suffix]


func to_dict() -> Dictionary:
	return {"base": base, "lines": lines.duplicate(true)}

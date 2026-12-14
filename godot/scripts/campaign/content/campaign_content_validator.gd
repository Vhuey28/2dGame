class_name CampaignContentValidator
extends RefCounted
## Structural validation for authored content. Runtime errors are reported,
## never fatal.

const ID_PATTERN := "^[a-z][a-z0-9_]*(\\.[a-z0-9_]+)+$"

const REQUIRED_FIELDS := {
	"events": ["id", "title"],
	"topics": ["id", "prompt"],
	"scenes": ["id", "beats"],
	"quests": ["id", "title"],
	"laws": ["id", "name"],
	"factions": ["id", "name"],
	"items": ["id", "name"],
	"recipes": ["id", "name"],
	"settlements": ["id", "name"],
	"names": ["id"],
}


func validate(database: CampaignContentDatabase) -> Array:
	var errors: Array = []
	var seen: Dictionary = {}
	for category in database.items:
		var bucket: Dictionary = database.items[category]
		for id in bucket:
			var data: Dictionary = bucket[id]
			var id_text := String(id)
			if not _valid_id(id_text):
				errors.append("%s/%s: invalid id format" % [category, id_text])
			if seen.has(id_text):
				errors.append("%s: duplicate id also in %s" % [id_text, seen[id_text]])
			else:
				seen[id_text] = category
			var required: Array = REQUIRED_FIELDS.get(category, ["id"])
			for field in required:
				if not data.has(field):
					errors.append("%s/%s: missing required field '%s'" % [category, id_text, field])
			if data.has("conditions") and not (data["conditions"] is Dictionary):
				errors.append("%s/%s: conditions must be an object" % [category, id_text])
			if data.has("effects") and not (data["effects"] is Array):
				errors.append("%s/%s: effects must be an array" % [category, id_text])
			if data.has("choices") and not (data["choices"] is Array):
				errors.append("%s/%s: choices must be an array" % [category, id_text])
			_check_placeholders(data, "%s/%s" % [category, id_text], errors)
	return errors


func validate_file(path: String, category: String = "") -> Array:
	var errors: Array = []
	if not FileAccess.file_exists(path):
		return ["File does not exist: %s" % path]
	var raw := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return ["File is not a JSON object: %s" % path]
	var data: Dictionary = parsed
	var id := String(data.get("id", ""))
	if id.is_empty():
		errors.append("Missing id")
	elif not _valid_id(id):
		errors.append("Invalid id format: %s" % id)
	var effective_category := category
	if effective_category.is_empty():
		effective_category = String(data.get("category", ""))
	if effective_category.is_empty():
		effective_category = "events"
	var required: Array = REQUIRED_FIELDS.get(effective_category, ["id"])
	for field in required:
		if not data.has(field):
			errors.append("Missing required field '%s'" % field)
	_check_placeholders(data, path, errors)
	return errors


func _valid_id(id: String) -> bool:
	var regex := RegEx.new()
	regex.compile(ID_PATTERN)
	return regex.search(id) != null


func _check_placeholders(value: Variant, path: String, errors: Array) -> void:
	if value is String:
		var text: String = value
		var open_count := text.count("{")
		var close_count := text.count("}")
		if open_count != close_count:
			errors.append("%s: unbalanced placeholder braces in '%s'" % [path, text])
	elif value is Dictionary:
		for key in value:
			_check_placeholders((value as Dictionary)[key], path, errors)
	elif value is Array:
		for item in value:
			_check_placeholders(item, path, errors)

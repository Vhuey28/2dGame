class_name CampaignContentDatabase
extends RefCounted
## Loads authored JSON content from res://content (or a test fixture path).
##
## Category is inferred from the top-level folder, or from an explicit
## "category" field. Content is never allowed to execute code.

const DEFAULT_ROOT := "res://content"

var root_path: String = DEFAULT_ROOT
var content_version: int = 1
var items: Dictionary = {}  # category -> id -> data
var errors: Array = []
var loaded_files: Array = []


func load_all(path: String = DEFAULT_ROOT) -> bool:
	clear()
	root_path = path
	errors.clear()
	loaded_files.clear()
	var index_path := root_path.path_join("index.json")
	if FileAccess.file_exists(index_path):
		_load_index(index_path)
	_scan_directory(root_path)
	return errors.is_empty()


func clear() -> void:
	items.clear()
	errors.clear()
	loaded_files.clear()


func _load_index(path: String) -> void:
	var raw := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		errors.append("index.json is not a JSON object: %s" % path)
		return
	var index: Dictionary = parsed
	content_version = int(index.get("version", content_version))


func _scan_directory(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		errors.append("Cannot open content directory: %s" % path)
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = dir.get_next()
			continue
		var full_path := path.path_join(entry)
		if dir.current_is_dir():
			if entry != "schemas":
				_scan_directory(full_path)
		elif entry.ends_with(".json") and entry != "index.json" and not entry.ends_with(".schema.json"):
			_load_file(full_path)
		entry = dir.get_next()
	dir.list_dir_end()


func _load_file(path: String) -> void:
	var raw := FileAccess.get_file_as_string(path)
	if raw.is_empty():
		errors.append("Empty or unreadable content file: %s" % path)
		return
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		errors.append("Content file is not a JSON object: %s" % path)
		return
	var data: Dictionary = parsed
	var category := String(data.get("category", ""))
	if category.is_empty():
		var relative := path.replace(root_path + "/", "")
		var parts := relative.split("/")
		category = parts[0] if parts.size() > 1 else "misc"
	var id := String(data.get("id", ""))
	if id.is_empty():
		errors.append("Content file has no id: %s" % path)
		return
	if not items.has(category):
		items[category] = {}
	var bucket: Dictionary = items[category]
	if bucket.has(id):
		errors.append("Duplicate content id '%s' in %s" % [id, path])
		return
	data["_source"] = path
	bucket[id] = data
	loaded_files.append(path)


func get_item(category: String, id: String) -> Dictionary:
	if not items.has(category):
		return {}
	var bucket: Dictionary = items[category]
	var value: Variant = bucket.get(id, {})
	return value if value is Dictionary else {}


func has_item(category: String, id: String) -> bool:
	if not items.has(category):
		return false
	return (items[category] as Dictionary).has(id)


func all(category: String) -> Dictionary:
	if not items.has(category):
		return {}
	return (items[category] as Dictionary).duplicate(true)


func categories() -> Array:
	return items.keys()


func count() -> int:
	var total := 0
	for key in items:
		total += (items[key] as Dictionary).size()
	return total


func find_by_id(id: String) -> Dictionary:
	for category in items:
		var bucket: Dictionary = items[category]
		if bucket.has(id):
			return bucket[id]
	return {}

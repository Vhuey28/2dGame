class_name CampaignActionResolver
extends RefCounted
## Evaluates the small, validated condition/effect DSL used by content.
##
## The resolver does not execute GDScript. Unknown conditions fail closed;
## unknown effects are reported and skipped. Contexts are plain dictionaries so
## authored content stays portable.

var errors: Array = []


func check(conditions: Variant, context: Dictionary) -> bool:
	errors.clear()
	if conditions == null:
		return true
	if not (conditions is Dictionary):
		errors.append("conditions must be an object")
		return false
	return _check_dict(conditions, context)


func _check_dict(conditions: Dictionary, context: Dictionary) -> bool:
	if conditions.has("all"):
		var all_list: Variant = conditions["all"]
		if not (all_list is Array):
			errors.append("all must be an array")
			return false
		for item in all_list:
			if not (item is Dictionary):
				errors.append("all entries must be objects")
				return false
			if not _check_dict(item, context):
				return false
	if conditions.has("any"):
		var any_list: Variant = conditions["any"]
		if not (any_list is Array):
			errors.append("any must be an array")
			return false
		var matched := false
		for item in any_list:
			if not (item is Dictionary):
				errors.append("any entries must be objects")
				return false
			if _check_dict(item, context):
				matched = true
				break
		if not matched:
			return false
	if conditions.has("not"):
		var negated: Variant = conditions["not"]
		if not (negated is Dictionary):
			errors.append("not must be an object")
			return false
		if _check_dict(negated, context):
			return false
	if conditions.has("has_flag"):
		return _has_flag(String(conditions["has_flag"]), context)
	if conditions.has("not_flag"):
		return not _has_flag(String(conditions["not_flag"]), context)
	if conditions.has("stat"):
		return _check_stat(conditions, context)
	if conditions.has("settlement_stat"):
		return _check_named_value("settlement_stats", conditions, "settlement_stat", context)
	if conditions.has("player_reputation"):
		return _check_named_value("reputation", conditions, "player_reputation", context)
	if conditions.has("season"):
		return String(context.get("season", "")) == String(conditions["season"])
	if conditions.has("skill"):
		return _check_skill(conditions, context)
	return true


func _has_flag(flag: String, context: Dictionary) -> bool:
	var raw_flags: Variant = context.get("flags", {})
	if raw_flags is Dictionary:
		var flags: Dictionary = raw_flags
		if flags.has(flag):
			return bool(flags[flag])
		return false
	if raw_flags is Array:
		return flag in raw_flags
	return false


func _check_stat(conditions: Dictionary, context: Dictionary) -> bool:
	var stat_name := String(conditions["stat"])
	var raw_stats: Variant = context.get("stats", {})
	var stats: Dictionary = raw_stats if raw_stats is Dictionary else {}
	var value := float(stats.get(stat_name, 0.0))
	return _compare(value, conditions)


func _check_named_value(bucket_name: String, conditions: Dictionary, key: String, context: Dictionary) -> bool:
	var target_name := String(conditions[key]) if conditions[key] is String else ""
	var raw_bucket: Variant = context.get(bucket_name, {})
	var bucket: Dictionary = raw_bucket if raw_bucket is Dictionary else {}
	var value := float(bucket.get(target_name, 0.0))
	return _compare(value, conditions)


func _check_skill(conditions: Dictionary, context: Dictionary) -> bool:
	var skill_name := String(conditions["skill"])
	var raw_skills: Variant = context.get("skills", {})
	var skills: Dictionary = raw_skills if raw_skills is Dictionary else {}
	var value := float(skills.get(skill_name, 0.0))
	return _compare(value, conditions)


func _compare(value: float, conditions: Dictionary) -> bool:
	if conditions.has("gte"):
		return value >= float(conditions["gte"])
	if conditions.has("lte"):
		return value <= float(conditions["lte"])
	if conditions.has("gt"):
		return value > float(conditions["gt"])
	if conditions.has("lt"):
		return value < float(conditions["lt"])
	if conditions.has("eq"):
		return is_equal_approx(value, float(conditions["eq"]))
	return value != 0.0


func apply(effects: Variant, context: Dictionary) -> Dictionary:
	errors.clear()
	var applied: Array = []
	if effects == null:
		return {"ok": true, "applied": applied, "errors": errors}
	if not (effects is Array):
		errors.append("effects must be an array")
		return {"ok": false, "applied": applied, "errors": errors}
	for raw_effect in effects:
		if not (raw_effect is Dictionary):
			errors.append("effect must be an object")
			continue
		var effect: Dictionary = raw_effect
		var effect_type := String(effect.get("type", ""))
		match effect_type:
			"set_flag":
				_set_flag(effect, context, true)
				applied.append(effect_type)
			"clear_flag":
				_set_flag(effect, context, false)
				applied.append(effect_type)
			"modify_stat":
				_modify_bucket(effect, context, "stats", "target", "amount")
				applied.append(effect_type)
			"modify_settlement_stat":
				_modify_bucket(effect, context, "settlement_stats", "target", "amount")
				applied.append(effect_type)
			"add_knowledge":
				_add_knowledge(effect, context)
				applied.append(effect_type)
			"add_relationship":
				_add_relationship(effect, context)
				applied.append(effect_type)
			"give_item":
				_modify_bucket(effect, context, "items", "item", "amount")
				applied.append(effect_type)
			"take_item":
				_modify_bucket(effect, context, "items", "item", "amount", true)
				applied.append(effect_type)
			"log":
				_log(effect, context)
				applied.append(effect_type)
			_:
				errors.append("unknown effect type '%s'" % effect_type)
	return {"ok": errors.is_empty(), "applied": applied, "errors": errors}


func _set_flag(effect: Dictionary, context: Dictionary, value: bool) -> void:
	var flag := String(effect.get("flag", ""))
	if flag.is_empty():
		errors.append("set_flag missing flag")
		return
	var raw_flags: Variant = context.get("flags", {})
	var flags: Dictionary = raw_flags if raw_flags is Dictionary else {}
	flags[flag] = value
	context["flags"] = flags


func _modify_bucket(effect: Dictionary, context: Dictionary, bucket_name: String, key_field: String, amount_field: String, negate: bool = false) -> void:
	var key := String(effect.get(key_field, ""))
	if key.is_empty():
		errors.append("%s missing %s" % [String(effect.get("type", "effect")), key_field])
		return
	var raw_bucket: Variant = context.get(bucket_name, {})
	var bucket: Dictionary = raw_bucket if raw_bucket is Dictionary else {}
	var amount := float(effect.get(amount_field, 0.0))
	if negate:
		amount = -absf(amount)
	bucket[key] = float(bucket.get(key, 0.0)) + amount
	context[bucket_name] = bucket


func _add_knowledge(effect: Dictionary, context: Dictionary) -> void:
	var fact_id := String(effect.get("fact", ""))
	if fact_id.is_empty():
		errors.append("add_knowledge missing fact")
		return
	var raw_known: Variant = context.get("knowledge", [])
	var known: Array = raw_known if raw_known is Array else []
	known.append({"fact_id": fact_id, "confidence": float(effect.get("confidence", 0.5))})
	context["knowledge"] = known


func _add_relationship(effect: Dictionary, context: Dictionary) -> void:
	var target := String(effect.get("target", ""))
	if target.is_empty():
		errors.append("add_relationship missing target")
		return
	var raw_relationships: Variant = context.get("relationships", {})
	var relationships: Dictionary = raw_relationships if raw_relationships is Dictionary else {}
	var current := float(relationships.get(target, 0.0))
	relationships[target] = current + float(effect.get("trust", 0.0))
	context["relationships"] = relationships


func _log(effect: Dictionary, context: Dictionary) -> void:
	var raw_log: Variant = context.get("log", [])
	var log: Array = raw_log if raw_log is Array else []
	log.append(String(effect.get("text", "")))
	context["log"] = log


func resolve(definition: Dictionary, context: Dictionary) -> Dictionary:
	var allowed := check(definition.get("conditions", {}), context)
	if not allowed:
		return {"ok": false, "allowed": false, "applied": [], "errors": errors.duplicate()}
	var result := apply(definition.get("effects", []), context)
	result["allowed"] = true
	return result

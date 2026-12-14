class_name CampaignKnowledgeBase
extends RefCounted
## Global registry of all facts and hero knowledge.
##
## Facts are objective truths. Knowledge is each hero's subjective belief.
## Rumors spread by creating new facts with lower confidence/distortion.

var facts: Dictionary = {}              # fact_id -> CampaignFact
var hero_knowledge: Dictionary = {}     # hero_id -> {fact_id -> CampaignKnowledge}
var _fact_counter: int = 0
var _max_facts_per_hero: int = 64       # Cap to prevent unbounded growth


func _init() -> void:
	pass


func _next_fact_id() -> StringName:
	_fact_counter += 1
	return StringName("fact_%06d" % _fact_counter)


func add_fact(subject_id: StringName, predicate: String, value: Variant,
	      source: StringName = &"system", secrecy: int = 0,
	      importance: int = 5, tags: Array = [], expires_day: int = -1) -> CampaignFact:
	var fact := CampaignFact.new(_next_fact_id(), subject_id, predicate, value)
	fact.source = source
	fact.created_day = 0  # Set by caller
	fact.secrecy = secrecy
	fact.importance = importance
	fact.tags = tags.duplicate()
	fact.expires_day = expires_day
	facts[String(fact.id)] = fact
	return fact


func get_fact(fact_id: StringName) -> CampaignFact:
	return facts.get(String(fact_id))


func get_facts_about(subject: StringName, predicate: String = "") -> Array:
	var result: Array = []
	for raw_fact in facts.values():
		var fact: CampaignFact = raw_fact
		if fact.subject_id == subject and (predicate == "" or fact.predicate == predicate):
			result.append(fact)
	return result


func remove_fact(fact_id: StringName) -> void:
	facts.erase(String(fact_id))
	# Also remove from all hero knowledge
	for hero_k in hero_knowledge.values():
		hero_k.erase(String(fact_id))


func hero_knows(hero_id: StringName, fact_id: StringName) -> bool:
	var hk: Variant = hero_knowledge.get(String(hero_id))
	if hk == null:
		return false
	return hk.has(String(fact_id))


func hero_get_knowledge(hero_id: StringName, fact_id: StringName) -> CampaignKnowledge:
	var hk: Variant = hero_knowledge.get(String(hero_id))
	if hk == null:
		return null
	return hk.get(String(fact_id))


func hero_learns(hero_id: StringName, fact_id: StringName,
		confidence: float = 0.5, source: StringName = &"observation") -> CampaignKnowledge:
	var hk: Variant = hero_knowledge.get(String(hero_id))
	if hk == null:
		hk = {}
		hero_knowledge[String(hero_id)] = hk

	var existing: CampaignKnowledge = hk.get(String(fact_id))
	if existing != null:
		# Update existing knowledge
		existing.update_confidence(confidence * 0.3)  # Reinforce
		existing.last_updated_day = 0  # Set by caller
		return existing

	# Cap knowledge per hero
	if hk.size() >= _max_facts_per_hero:
		_prune_oldest(hero_id)

	var knowledge: CampaignKnowledge = CampaignKnowledge.new(fact_id, confidence, source)
	knowledge.learned_day = 0  # Set by caller
	knowledge.last_updated_day = 0
	hk[String(fact_id)] = knowledge
	return knowledge


func _prune_oldest(hero_id: StringName) -> void:
	var hk: Dictionary = hero_knowledge.get(String(hero_id), {})
	if hk == null or hk.is_empty():
		return
	# Remove lowest importance/oldest
	var fact_ids: Array = hk.keys()
	var oldest: String = fact_ids[0]
	var oldest_day: int = 999999
	for fid in fact_ids:
		var k: CampaignKnowledge = hk[fid]
		if k.learned_day < oldest_day:
			oldest_day = k.learned_day
			oldest = fid
	hk.erase(oldest)


func hero_forget(hero_id: StringName, fact_id: StringName) -> void:
	var hk: Dictionary = hero_knowledge.get(String(hero_id), {})
	if hk != null:
		hk.erase(String(fact_id))


func get_hero_knowledge(hero_id: StringName) -> Dictionary:
	return hero_knowledge.get(String(hero_id), {})


func get_known_facts(hero_id: StringName, min_confidence: float = 0.3) -> Array:
	var hk: Dictionary = hero_knowledge.get(String(hero_id), {})
	if hk == null:
		return []
	var result: Array = []
	for raw_k in hk.values():
		var k: CampaignKnowledge = raw_k
		if k.confidence >= min_confidence:
			var fact: CampaignFact = facts.get(String(k.fact_id))
			if fact != null and not fact.is_expired(0):
				result.append({"knowledge": k, "fact": fact})
	return result


func spread_rumor(fact: CampaignFact, from_hero: StringName, to_hero: StringName,
		rng: RandomNumberGenerator, distortion_chance: float = 0.3) -> void:
	# Hero shares a fact they know with another hero
	if not hero_knows(from_hero, fact.id):
		return

	var from_knowledge: CampaignKnowledge = hero_get_knowledge(from_hero, fact.id)
	if from_knowledge == null or from_knowledge.confidence < 0.3:
		return

	# Base confidence from teller
	var conf: float = from_knowledge.confidence * 0.8

	# Relationship modifier
	# (Would need relation table here - simplified)
	conf *= 0.9

	# Distortion
	var new_knowledge: CampaignKnowledge = hero_learns(to_hero, fact.id, conf, &"conversation")
	if new_knowledge != null and rng.randf() < distortion_chance:
		# Distort one value
		if fact.value != null and fact.predicate in ["has_trait", "is_lord_of", "at_war_with"]:
			var keys: Array = ["honor", "mercy", "valor", "calculating", "generosity"]
			var wrong_val: String = keys[rng.randi_range(0, keys.size() - 1)]
			new_knowledge.apply_distortion("value", wrong_val)
			new_knowledge.confidence *= 0.7


func create_rumor_from_fact(fact: CampaignFact, origin_hero: StringName,
		rng: RandomNumberGenerator) -> CampaignFact:
	# Create a new fact representing the rumor
	var rumor: CampaignFact = add_fact(
		fact.subject_id,
		"rumor_" + fact.predicate,
		fact.value,
		origin_hero,
		fact.secrecy + 1,
		fact.importance - 1,
		["rumor"] + fact.tags,
		fact.expires_day
	)
	return rumor


func prune_expired(current_day: int) -> int:
	var removed: int = 0
	var to_remove: Array = []
	for fid in facts:
		var fact: CampaignFact = facts[fid]
		if fact.is_expired(current_day):
			to_remove.append(fid)
	for fid in to_remove:
		remove_fact(StringName(fid))
		removed += 1
	return removed


func to_dict() -> Dictionary:
	var facts_data: Dictionary = {}
	for fid in facts:
		facts_data[fid] = facts[fid].to_dict()

	var knowledge_data: Dictionary = {}
	for hid in hero_knowledge:
		var hk_dict: Dictionary = {}
		for kid in hero_knowledge[hid]:
			hk_dict[kid] = hero_knowledge[hid][kid].to_dict()
		knowledge_data[hid] = hk_dict

	return {
		"facts": facts_data,
		"hero_knowledge": knowledge_data,
		"fact_counter": _fact_counter,
	}


static func from_dict(data: Dictionary) -> CampaignKnowledgeBase:
	var kb := CampaignKnowledgeBase.new()

	var raw_facts: Variant = data.get("facts", {})
	if raw_facts is Dictionary:
		for fid in raw_facts:
			var fact := CampaignFact.from_dict(raw_facts[fid])
			kb.facts[fid] = fact
			if int(fid.replace("fact_", "")) > kb._fact_counter:
				kb._fact_counter = int(fid.replace("fact_", ""))

	var raw_knowledge: Variant = data.get("hero_knowledge", {})
	if raw_knowledge is Dictionary:
		for hid in raw_knowledge:
			var hk: Dictionary = {}
			for kid in raw_knowledge[hid]:
				hk[kid] = CampaignKnowledge.from_dict(raw_knowledge[hid][kid])
			kb.hero_knowledge[hid] = hk

	kb._fact_counter = int(data.get("fact_counter", 0))
	return kb
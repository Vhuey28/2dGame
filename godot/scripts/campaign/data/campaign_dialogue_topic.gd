class_name CampaignDialogueTopic
extends RefCounted
## A dialogue topic that can be discussed with an NPC.
##
## Topics have conditions for availability and effects when chosen.
## They form the basis of topic-based dialogue trees.

var id: StringName = &""
var title: String = ""
var category: String = "INFO"  # INFO, QUEST, RUMOR, TRADE, POLITICS, PERSONAL
var description: String = ""  # Flavor text shown when topic is available

var conditions: Array = []  # Condition dicts for availability
var effects: Array = []     # Effect dicts when topic is chosen

var cooldown_days: int = 0
var max_uses: int = -1      # -1 = unlimited

var requires_relation: int = -100  # Min relation to unlock
var requires_fact: StringName = &""  # Must know this fact
var excludes_fact: StringName = &""  # Must NOT know this fact


func _init(p_id: StringName = &"", p_title: String = "") -> void:
	id = p_id
	title = p_title


func is_available(hero: CampaignHero, player: CampaignHero, campaign: Campaign) -> bool:
	# Get rumor behavior once
	var rumor_behavior := campaign.get_behavior(&"rumor")

	# Check relation requirement
	if requires_relation > -100:
		if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
			var rel: int = rumor_behavior.get_relation_table().get_relation(hero.id, player.id)
			if rel < requires_relation:
				return false

	# Check fact requirements
	if requires_fact != &"":
		var kb: CampaignKnowledgeBase = null
		if rumor_behavior != null:
			kb = rumor_behavior.get_knowledge_base()
		if kb == null or not kb.hero_knows(player.id, requires_fact):
			return false

	if excludes_fact != &"":
		var kb: CampaignKnowledgeBase = null
		if rumor_behavior != null:
			kb = rumor_behavior.get_knowledge_base()
		if kb != null and kb.hero_knows(player.id, excludes_fact):
			return false

	# Check custom conditions
	for cond in conditions:
		if not _eval_condition(cond, hero, player, campaign):
			return false

	return true


func _eval_condition(cond: Dictionary, hero: CampaignHero, player: CampaignHero, campaign) -> bool:
	var cond_type: String = cond.get("type", "")
	
	if cond_type == "hero_skill":
		var skill: String = cond.get("skill", "")
		var min_val: int = int(cond.get("min", 0))
		return hero.skills.get(skill, 0) >= min_val
	
	if cond_type == "player_skill":
		var skill: String = cond.get("skill", "")
		var min_val: int = int(cond.get("min", 0))
		return player.skills.get(skill, 0) >= min_val
	
	if cond_type == "hero_trait":
		var trait_name: String = cond.get("trait", "")
		var min_val: int = int(cond.get("min", 0))
		return hero.traits.get(trait_name, 0) >= min_val
	
	if cond_type == "settlement_prosperity":
		var min_val: int = int(cond.get("min", 0))
		var settlement: CampaignSettlement = campaign.get_settlement(hero.settlement_id)
		return settlement != null and settlement.prosperity >= min_val
	
	if cond_type == "is_at_war":
		return hero.kingdom_id != &"" and player.kingdom_id != &"" and hero.kingdom_id != player.kingdom_id
	
	if cond_type == "has_fact":
		var fact_id: StringName = StringName(cond.get("fact_id", ""))
		var rumor_behavior: Variant = campaign.get_behavior(&"rumor")
		var kb: Variant = null
		if rumor_behavior != null:
			kb = rumor_behavior.get_knowledge_base()
		return kb != null and kb.hero_knows(player.id, fact_id)
	
	if cond_type == "is_lord":
		return hero.is_lord
	
	if cond_type == "is_player_lord":
		return player.is_lord
	
	return true


func apply_effects(hero: CampaignHero, player: CampaignHero, campaign: Campaign) -> void:
	for eff in effects:
		_apply_effect(eff, hero, player, campaign)


func _apply_effect(eff: Dictionary, hero: CampaignHero, player: CampaignHero, campaign: Campaign) -> void:
	var eff_type: String = eff.get("type", "")
	match eff_type:
		"grant_fact":
			var fact_id: StringName = StringName(eff.get("fact_id", ""))
			var rumor_behavior := campaign.get_behavior(&"rumor")
			var kb: Variant = null
			if rumor_behavior != null:
				kb = rumor_behavior.get_knowledge_base()
			if kb != null:
				kb.hero_learns(player.id, fact_id, 1.0, &"conversation")
		"change_relation":
			var delta: int = int(eff.get("delta", 0))
			var target: String = eff.get("target", "hero")  # "hero" or "player"
			var rumor := campaign.get_behavior(&"rumor")
			if rumor != null:
				if target == "hero":
					rumor.get_relation_table().change(hero.id, player.id, delta, "dialogue")
				else:
					rumor.get_relation_table().change(player.id, hero.id, delta, "dialogue")
		"gold":
			var amount: int = int(eff.get("amount", 0))
			player.gold += amount
		"start_quest":
			# TODO: integrate with quest system
			pass
		"unlock_topic":
			# Handled by condition system
			pass
		"spawn_party":
			# TODO
			pass


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"title": title,
		"category": category,
		"description": description,
		"conditions": conditions.duplicate(true),
		"effects": effects.duplicate(true),
		"cooldown_days": cooldown_days,
		"max_uses": max_uses,
		"requires_relation": requires_relation,
		"requires_fact": String(requires_fact),
		"excludes_fact": String(excludes_fact),
	}


static func from_dict(data: Dictionary) -> CampaignDialogueTopic:
	var topic := CampaignDialogueTopic.new(StringName(String(data.get("id", ""))), data.get("title", ""))
	topic.category = data.get("category", "INFO")
	topic.description = data.get("description", "")
	topic.conditions = (data.get("conditions", []) as Array).duplicate(true)
	topic.effects = (data.get("effects", []) as Array).duplicate(true)
	topic.cooldown_days = int(data.get("cooldown_days", 0))
	topic.max_uses = int(data.get("max_uses", -1))
	topic.requires_relation = int(data.get("requires_relation", -100))
	topic.requires_fact = StringName(String(data.get("requires_fact", "")))
	topic.excludes_fact = StringName(String(data.get("excludes_fact", "")))
	return topic
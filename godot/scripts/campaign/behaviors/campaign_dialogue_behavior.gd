class_name CampaignDialogueBehavior
extends CampaignBehavior
## Manages dialogue topics, conversation state, and authored scenes.
##
## Topics are data-driven and evaluated at runtime. Conversation
## history is tracked for context.

var campaign: Campaign
var topics: Dictionary = {}  # topic_id -> CampaignDialogueTopic
var active_conversations: Dictionary = {}  # hero_id -> {topic_id, history, cooldown}


func _init() -> void:
	super(&"dialogue")


func register_events(events: CampaignEvents) -> void:
	events.daily_tick.connect(_on_daily_tick)


func on_campaign_start() -> void:
	campaign = get_campaign()
	_load_topics_from_content()


func on_campaign_loaded() -> void:
	campaign = get_campaign()
	if topics.is_empty():
		_load_topics_from_content()


func save_data() -> Dictionary:
	var topics_data: Dictionary = {}
	for tid in topics:
		topics_data[tid] = topics[tid].to_dict()

	var conv_data: Dictionary = {}
	for hid in active_conversations:
		conv_data[hid] = active_conversations[hid].duplicate(true)

	return {
		"topics": topics_data,
		"conversations": conv_data,
	}


func load_data(data: Dictionary) -> void:
	topics.clear()
	var raw_topics: Variant = data.get("topics", {})
	if raw_topics is Dictionary:
		for tid in raw_topics:
			topics[tid] = CampaignDialogueTopic.from_dict(raw_topics[tid])

	active_conversations.clear()
	var raw_conv: Variant = data.get("conversations", {})
	if raw_conv is Dictionary:
		for hid in raw_conv:
			active_conversations[hid] = (raw_conv[hid] as Dictionary).duplicate(true)


func _on_daily_tick(day_index: int) -> void:
	# Decay conversation cooldowns
	for hid in active_conversations:
		var conv: Dictionary = active_conversations[hid]
		if conv.has("cooldown"):
			conv["cooldown"] = maxi(0, conv["cooldown"] - 1)


func _load_topics_from_content() -> void:
	if campaign == null or campaign.content == null:
		return

	var topic_items: Dictionary = campaign.content.all("topics")
	for topic_id in topic_items:
		var item: Variant = topic_items[topic_id]
		if item is Dictionary and (item as Dictionary).has("id"):
			var topic := CampaignDialogueTopic.from_dict(item)
			topics[String(topic.id)] = topic

	# Add default topics if none loaded
	if topics.is_empty():
		_add_default_topics()


func _add_default_topics() -> void:
	# Rumors
	var t := CampaignDialogueTopic.new(&"topic_rumors", "Ask about rumors")
	t.category = "RUMOR"
	t.description = "What news travels the roads?"
	t.effects = [{"type": "grant_fact", "fact_id": &"rumor_shared"}]
	topics[String(t.id)] = t

	# Quest
	t = CampaignDialogueTopic.new(&"topic_work", "Ask for work")
	t.category = "QUEST"
	t.description = "Seeking employment or a contract."
	t.requires_relation = -10
	t.effects = [{"type": "grant_fact", "fact_id": &"work_offered"}]
	topics[String(t.id)] = t

	# Trade
	t = CampaignDialogueTopic.new(&"topic_trade", "Discuss trade")
	t.category = "TRADE"
	t.description = "Prices, shortages, and caravan routes."
	t.requires_relation = 0
	topics[String(t.id)] = t

	# Politics
	t = CampaignDialogueTopic.new(&"topic_politics", "Discuss realm politics")
	t.category = "POLITICS"
	t.description = "War, peace, and the balance of power."
	t.requires_relation = 10
	topics[String(t.id)] = t

	# Personal
	t = CampaignDialogueTopic.new(&"topic_background", "Ask about their past")
	t.category = "PERSONAL"
	t.description = "Everyone has a story."
	t.requires_relation = 20
	topics[String(t.id)] = t

	# Faction
	t = CampaignDialogueTopic.new(&"topic_faction", "Discuss their faction")
	t.category = "INFO"
	t.description = "What drives their people?"
	t.requires_relation = 5
	topics[String(t.id)] = t


func _topics_to_dicts() -> Array:
	var result: Array = []
	for topic in topics.values():
		result.append(topic.to_dict())
	return result


func get_available_topics(npc_hero: CampaignHero, player_hero: CampaignHero) -> Array:
	if campaign == null:
		return []
	var result: Array = []
	for topic in topics.values():
		if topic.is_available(npc_hero, player_hero, campaign):
			# Check cooldown
			var conv: Variant = active_conversations.get(String(player_hero.id))
			if conv != null and conv.has("recent_topics"):
				var recent: Variant = conv["recent_topics"]
				if recent is Array and recent.has(String(topic.id)):
					continue
			result.append(topic)
	return result


func start_conversation(npc_hero: CampaignHero, player_hero: CampaignHero) -> Dictionary:
	if campaign == null:
		return {"ok": false, "reason": "no campaign"}

	var topics := get_available_topics(npc_hero, player_hero)

	# Initialize conversation state
	var conv_state := {
		"npc_id": String(npc_hero.id),
		"player_id": String(player_hero.id),
		"started_day": campaign.clock.day_index(),
		"topic_history": [],
		"cooldown": 0,
		"recent_topics": [],
	}
	active_conversations[String(player_hero.id)] = conv_state

	return {
		"ok": true,
		"topics": _topics_to_dicts(),
		"npc": npc_hero.to_dict(),
	}


func choose_topic(npc_hero_id: StringName, player_hero_id: StringName, topic_id: StringName) -> Dictionary:
	if campaign == null:
		return {"ok": false, "reason": "no campaign"}

	var npc_hero := campaign.get_hero(npc_hero_id)
	var player_hero := campaign.get_hero(player_hero_id)
	if npc_hero == null or player_hero == null:
		return {"ok": false, "reason": "hero not found"}

	var topic: CampaignDialogueTopic = topics.get(String(topic_id))
	if topic == null:
		return {"ok": false, "reason": "topic not found"}

	if not topic.is_available(npc_hero, player_hero, campaign):
		return {"ok": false, "reason": "topic not available"}

	var conv: Variant = active_conversations.get(String(player_hero_id))
	if conv == null:
		return {"ok": false, "reason": "no active conversation"}

	# Apply effects
	topic.apply_effects(npc_hero, player_hero, campaign)

	# Record in history
	conv["topic_history"].append({
		"topic_id": String(topic_id),
		"day": campaign.clock.day_index(),
	})
	conv["recent_topics"].append(String(topic_id))
	if conv["recent_topics"].size() > 5:
		conv["recent_topics"].pop_front()

	# Set cooldown
	conv["cooldown"] = topic.cooldown_days

	# Generate response text
	var response := _generate_response(npc_hero, topic)

	campaign.events.chronicle_entry.emit({
		"day": campaign.clock.day_index(),
		"type": "dialogue",
		"actors": [String(npc_hero_id), String(player_hero_id)],
		"location": String(npc_hero.settlement_id),
		"text_key": "dialogue_topic",
		"params": {"topic": topic.title, "npc": npc_hero.name}
	})

	return {
		"ok": true,
		"topic": topic.to_dict(),
		"response": response,
		"relation": _get_relation(npc_hero_id, player_hero_id),
	}


func _generate_response(npc: CampaignHero, topic: CampaignDialogueTopic) -> String:
	# Simple response generation based on topic and NPC traits
	var base := ""
	match topic.category:
		"RUMOR":
			base = "Well, I've heard..."
		"QUEST":
			base = "Work, you say? "
		"TRADE":
			base = "Trade is the lifeblood of the realm. "
		"POLITICS":
			base = "Politics... a dangerous game. "
		"PERSONAL":
			base = "My past? "
		_:
			base = "Hmm. "
	
	# Add personality flavor
	if npc.traits.get("honor", 0) > 1:
		base += "Honor demands I speak true. "
	elif npc.traits.get("honor", 0) < -1:
		base += "Truth is what I say it is. "

	if npc.traits.get("mercy", 0) > 1:
		base += "I've no desire to see folk harmed. "
	elif npc.traits.get("mercy", 0) < -1:
		base += "The weak exist to serve the strong. "

	if npc.traits.get("calculating", 0) > 1:
		base += "Every word has a price. "
	
	return base + topic.description


func end_conversation(player_hero_id: StringName) -> void:
	active_conversations.erase(String(player_hero_id))


func get_conversation_state(player_hero_id: StringName) -> Dictionary:
	return active_conversations.get(String(player_hero_id), {})


func get_topic(topic_id: StringName) -> CampaignDialogueTopic:
	return topics.get(String(topic_id))


func _get_relation(a: StringName, b: StringName) -> int:
	var rumor_behavior := campaign.get_behavior(&"rumor")
	if rumor_behavior != null and rumor_behavior.get_relation_table() != null:
		return rumor_behavior.get_relation_table().get_relation(a, b)
	return 0
extends RefCounted
## Bootstrap script to ensure all campaign classes are loaded in the correct order.
##
## This script must be loaded before any other campaign scripts to ensure
## that all global classes are registered before they're used.

func _init() -> void:
	# Force load all campaign core classes in dependency order
	# Core classes (no dependencies)
	preload("res://scripts/campaign/core/campaign_events.gd")
	preload("res://scripts/campaign/core/campaign_clock.gd")
	preload("res://scripts/campaign/core/campaign_rng.gd")
	preload("res://scripts/campaign/core/campaign_behavior.gd")
	preload("res://scripts/campaign/core/campaign_simulation_scheduler.gd")
	preload("res://scripts/campaign/core/campaign_object_registry.gd")
	preload("res://scripts/campaign/core/campaign_model_registry.gd")
	preload("res://scripts/campaign/core/campaign_explained_number.gd")
	
	# Map classes (depend on core)
	preload("res://scripts/campaign/map/campaign_terrain.gd")
	preload("res://scripts/campaign/map/campaign_pathfinding_service.gd")
	preload("res://scripts/campaign/map/campaign_spatial_hash.gd")
	preload("res://scripts/campaign/map/campaign_speed_model.gd")
	
	# Data classes (depend on core)
	preload("res://scripts/campaign/data/campaign_hero.gd")
	preload("res://scripts/campaign/data/campaign_clan.gd")
	preload("res://scripts/campaign/data/campaign_kingdom.gd")
	preload("res://scripts/campaign/data/campaign_settlement.gd")
	preload("res://scripts/campaign/data/campaign_background_cohort.gd")
	preload("res://scripts/campaign/data/campaign_troop_type.gd")
	preload("res://scripts/campaign/data/campaign_item_type.gd")
	preload("res://scripts/campaign/data/campaign_culture.gd")
	preload("res://scripts/campaign/data/campaign_troop_roster.gd")
	preload("res://scripts/campaign/data/campaign_item_roster.gd")
	preload("res://scripts/campaign/data/campaign_mobile_party.gd")
	preload("res://scripts/campaign/data/campaign_culture.gd")
	preload("res://scripts/campaign/data/campaign_workshop.gd")
	preload("res://scripts/campaign/data/campaign_contract.gd")
	preload("res://scripts/campaign/data/campaign_item_type.gd")
	preload("res://scripts/campaign/data/campaign_troop_type.gd")
	preload("res://scripts/campaign/data/campaign_culture.gd")
	preload("res://scripts/campaign/data/campaign_market.gd")
	preload("res://scripts/campaign/data/campaign_workshop.gd")
	preload("res://scripts/campaign/data/campaign_contract.gd")
	preload("res://scripts/campaign/data/campaign_economy_catalog.gd")
	preload("res://scripts/campaign/data/campaign_catalog.gd")
	preload("res://scripts/campaign/data/campaign_map_event.gd")
	preload("res://scripts/campaign/data/campaign_relation_table.gd")
	preload("res://scripts/campaign/data/campaign_fact.gd")
	preload("res://scripts/campaign/data/campaign_knowledge.gd")
	preload("res://scripts/campaign/data/campaign_knowledge_base.gd")
	# preload("res://scripts/campaign/data/campaign_dialogue_topic.gd")
	preload("res://scripts/campaign/data/campaign_map_event.gd")
	
	# Behavior classes (depend on data and core)
	preload("res://scripts/campaign/behaviors/campaign_movement_behavior.gd")
	preload("res://scripts/campaign/behaviors/campaign_economy_behavior.gd")
	preload("res://scripts/campaign/behaviors/campaign_encounter_behavior.gd")
	preload("res://scripts/campaign/behaviors/campaign_rumor_behavior.gd")
	preload("res://scripts/campaign/behaviors/campaign_social_behavior.gd")
	# preload("res://scripts/campaign/behaviors/campaign_dialogue_behavior.gd")
	# preload("res://scripts/campaign/behaviors/campaign_lord_ai_behavior.gd")
	
	# Generation and persistence
	preload("res://scripts/campaign/generation/campaign_world_generator.gd")
	preload("res://scripts/campaign/persistence/campaign_serializer.gd")
	
	# Content and models
	preload("res://scripts/campaign/content/campaign_content_database.gd")
	preload("res://scripts/campaign/content/campaign_content_validator.gd")
	preload("res://scripts/campaign/content/campaign_action_resolver.gd")
	preload("res://scripts/campaign/models/campaign_trade_price_model.gd")
	preload("res://scripts/campaign/models/campaign_party_upkeep_model.gd")
	preload("res://scripts/campaign/models/campaign_clan_finance_model.gd")
	preload("res://scripts/campaign/models/campaign_auto_resolve_model.gd")
	
	# AI classes
	preload("res://scripts/campaign/ai/ai_action.gd")
	preload("res://scripts/campaign/ai/ai_context.gd")
	preload("res://scripts/campaign/ai/ai_decision_maker.gd")
	# preload("res://scripts/campaign/ai/actions/patrol_around.gd")
	# preload("res://scripts/campaign/ai/actions/defend_settlement.gd")
	# preload("res://scripts/campaign/ai/actions/raid_village.gd")
	# preload("res://scripts/campaign/ai/actions/besiege_settlement.gd")
	# preload("res://scripts/campaign/ai/actions/engage_party.gd")
	# preload("res://scripts/campaign/ai/actions/flee.gd")
	# preload("res://scripts/campaign/ai/actions/recruit_troops.gd")
	# preload("res://scripts/campaign/ai/actions/go_home.gd")
	# preload("res://scripts/campaign/ai/actions/create_army.gd")
	# preload("res://scripts/campaign/ai/actions/join_army.gd")
	# preload("res://scripts/campaign/ai/actions/visit_town.gd")
	# preload("res://scripts/campaign/ai/actions/resupply.gd")
	# preload("res://scripts/campaign/ai/actions/sell_prisoners_loot.gd")
	
	# Content and persistence
	preload("res://scripts/campaign/content/campaign_content_database.gd")
	preload("res://scripts/campaign/content/campaign_content_validator.gd")
	preload("res://scripts/campaign/content/campaign_action_resolver.gd")
	preload("res://scripts/campaign/persistence/campaign_serializer.gd")
	
	# Main campaign class (must be last)
	preload("res://scripts/campaign/campaign.gd")
	
	# Visuals
	preload("res://scripts/campaign/visuals/campaign_party_visual_pool.gd")
	
	# Map and UI
	preload("res://scripts/campaign/map/campaign_pathfinding_service.gd")
	preload("res://scripts/ui/sandbox/sandbox_preview.gd")
	
	# Generation
	preload("res://scripts/campaign/generation/campaign_world_generator.gd")
	
	# Persistence
	preload("res://scripts/campaign/persistence/campaign_serializer.gd")
	
	# AI decision maker
	preload("res://scripts/campaign/ai/ai_decision_maker.gd")
	
	# AI actions
	# preload("res://scripts/campaign/ai/actions/patrol_around.gd")
	# preload("res://scripts/campaign/ai/actions/defend_settlement.gd")
	# preload("res://scripts/campaign/ai/actions/raid_village.gd")
	# preload("res://scripts/campaign/ai/actions/besiege_settlement.gd")
	# preload("res://scripts/campaign/ai/actions/engage_party.gd")
	# preload("res://scripts/campaign/ai/actions/flee.gd")
	# preload("res://scripts/campaign/ai/actions/recruit_troops.gd")
	# preload("res://scripts/campaign/ai/actions/go_home.gd")
	# preload("res://scripts/campaign/ai/actions/create_army.gd")
	# preload("res://scripts/campaign/ai/actions/join_army.gd")
	# preload("res://scripts/campaign/ai/actions/visit_town.gd")
	# preload("res://scripts/campaign/ai/actions/resupply.gd")
	# preload("res://scripts/campaign/ai/actions/sell_prisoners_loot.gd")
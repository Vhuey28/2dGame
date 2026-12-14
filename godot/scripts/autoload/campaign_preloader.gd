extends RefCounted
## Preloads the Campaign script at compile time to ensure its global class is registered.

# This preload runs at compile time, ensuring the Campaign script is parsed and
# its global class registered before any autoloads that depend on it initialize.
const CampaignScript := preload("res://scripts/campaign/campaign.gd")


func _init() -> void:
	# The preload above runs at compile time, so by the time this autoload initializes,
	# the Campaign global class is already registered.
	pass
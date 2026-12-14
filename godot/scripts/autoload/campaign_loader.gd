extends RefCounted
## Ensures the Campaign class is available before other autoloads initialize.

func _init() -> void:
	# The CampaignPreloader autoload (which runs before this) has already forced
	# the Campaign script to be parsed and its global class registered via preload.
	# This autoload exists to ensure the initialization order is correct.
	pass
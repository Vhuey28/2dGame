extends Node
## Process-wide owner of the new sandbox campaign.
##
## The legacy campaign screen still owns CampaignWorld. This host lets the new
## root, preview, and tests share one campaign without changing the old mode.

const DEFAULT_SAVE_PATH := "user://sandbox_v3.ccq"

var campaign: Campaign = null
var save_path: String = DEFAULT_SAVE_PATH


func _get_campaign_class():
	# Use load() to ensure the Campaign class is properly loaded before instantiation.
	# This avoids autoload initialization order issues where Campaign might not be registered yet.
	if not ClassDB.class_exists("Campaign"):
		load("res://scripts/campaign/campaign.gd")
	return Campaign


func ensure_campaign(campaign_seed: int = Campaign.DEFAULT_SEED) -> Campaign:
	if campaign == null:
		var CampaignClass = _get_campaign_class()
		campaign = CampaignClass.new(campaign_seed)
	return campaign


func new_campaign(campaign_seed: int = Campaign.DEFAULT_SEED) -> Campaign:
	var CampaignClass = _get_campaign_class()
	campaign = CampaignClass.new(campaign_seed)
	return campaign


func save_campaign(path: String = "") -> Error:
	var target := save_path if path.is_empty() else path
	if campaign == null:
		return ERR_UNCONFIGURED
	return campaign.save_to_file(target)


func load_campaign(path: String = "") -> Error:
	var source := save_path if path.is_empty() else path
	if campaign == null:
		campaign = Campaign.new(Campaign.DEFAULT_SEED, false)
	return campaign.load_from_file(source)


func advance_hours(hours: float) -> void:
	if campaign != null:
		campaign.advance_hours(hours)


func advance_real(seconds: float) -> void:
	if campaign != null:
		campaign.advance_real(seconds)
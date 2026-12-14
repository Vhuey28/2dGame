class_name AiAction
extends RefCounted
## Base class for AI actions.
##
## Each action defines candidates, scores them, and can be started/ticked/interrupted.
## Subclasses implement specific behaviors like patrolling, raiding, etc.

var id: StringName = &""

func _init(p_id: StringName = &"") -> void:
	id = p_id


func candidates(party: CampaignMobileParty, ctx: AiContext) -> Array:
	"""Return list of valid targets for this action."""
	return []


func score(party: CampaignMobileParty, target, ctx: AiContext) -> float:
	"""Score a specific target for this action. Higher = better."""
	return 0.0


func start(party: CampaignMobileParty, target, ctx: AiContext) -> void:
	"""Begin executing this action toward the target."""
	pass


func tick(party: CampaignMobileParty, ctx: AiContext) -> int:
	"""Tick the action. Return TICK_CONTINUE, TICK_SUCCESS, or TICK_FAILURE."""
	return TICK_CONTINUE


func can_interrupt() -> bool:
	"""Whether this action can be interrupted by a higher-scoring action."""
	return true


const TICK_CONTINUE := 0
const TICK_SUCCESS := 1
const TICK_FAILURE := 2
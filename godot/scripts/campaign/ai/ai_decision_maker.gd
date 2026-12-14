class_name AiDecisionMaker
extends RefCounted
## Core AI decision loop for lord parties.
##
## Runs the utility-scored action selection every few hours, staggered by party ID.
## Handles interrupts, commitment bonuses, and action locking.

const MIN_THINK_INTERVAL_HOURS := 168
const MAX_THINK_INTERVAL_HOURS := 336
const MIN_THINK_INTERVAL_HOURS_ACTIVE := 24
const MAX_THINK_INTERVAL_HOURS_ACTIVE := 48
const DEEP_SLEEP_INTERVAL_HOURS := 336  # 1 week for completely inactive lords
const COMMITMENT_BONUS := 0.30  # 30% bonus to current action
const TOP_SCORE_THRESHOLD := 0.15  # Consider options within 15% of best
const ACTION_LOCK_HOURS_MIN := 3
const ACTION_LOCK_HOURS_MAX := 8
const DOG_PILE_PENALTY := 0.3  # Penalty when multiple lords target same target
const MAX_SCORING_DISTANCE := 600.0  # Max distance to consider targets
const MAX_CANDIDATES_PER_ACTION := 3  # Limit candidates per action

var campaign: Campaign
var actions: Array[AiAction] = []
var _last_think_time: Dictionary = {}  # party_id -> last think hour
var _action_locks: Dictionary = {}  # party_id -> {action_id, lock_until_hour}
var _current_actions: Dictionary = {}  # party_id -> current action_id
var _target_claims: Dictionary = {}  # target_id -> {claimant_party_id, action_id, claim_hour}
var _score_cache: Dictionary = {}  # cache_key -> score
var _cache_valid_until: Dictionary = {}  # cache_key -> hour until valid
var _context_cache: Dictionary = {}  # party_id -> {ctx, valid_until_hour}
var _last_think_interval: Dictionary = {}  # party_id -> computed interval

# Inspector/debug
var _last_scores: Dictionary = {}  # party_id -> {action_id -> score}
var _last_chosen: Dictionary = {}  # party_id -> {action, target, score}

# Performance tracking
var _total_thinks: int = 0
var _total_scoring_calls: int = 0
var _cache_hits: int = 0

func _init(p_campaign: Campaign = null) -> void:
	campaign = p_campaign


func register_action(action: AiAction) -> void:
	actions.append(action)


func register_actions(action_list: Array[AiAction]) -> void:
	for action in action_list:
		register_action(action)


func maybe_think(party: CampaignMobileParty, current_hour: int) -> void:
	if party == null or not party.is_active:
		return
	if party.ignore_ai:
		return
	if party.ai_state.get("in_event", false):
		return
	if party.army != &"" and not party.is_army_leader:
		return  # Non-leaders in army don't think independently
	# Only lord parties use the AI decision maker
	if party.party_kind != CampaignMobileParty.KIND_LORD:
		return

	var party_id := String(party.id)
	
	# Initialize staggered think schedule on first use
	if not _last_think_time.has(party_id):
		var interval := _get_think_interval(party)
		_last_think_interval[party_id] = interval
		# Stagger initial think: spread first think across the interval
		var hash_val: int = abs(hash(party_id))
		var initial_offset: int = hash_val % max(1, interval)
		_last_think_time[party_id] = current_hour - interval + initial_offset
		return  # Don't think on first call, wait for scheduled time
	
	var last_think: int = int(_last_think_time.get(party_id, -999))
	var interval: int = _last_think_interval.get(party_id, MIN_THINK_INTERVAL_HOURS)
	if current_hour - last_think < interval:
		return

	# Clean old target claims (older than 24 hours)
	_clean_old_claims(current_hour)

	_last_think_time[party_id] = current_hour
	_decide_action(party, current_hour)


func save_data() -> Dictionary:
	return {
		"last_think_time": _last_think_time,
		"last_think_interval": _last_think_interval,
		"action_locks": _action_locks,
		"current_actions": _current_actions,
		"target_claims": _target_claims,
		"last_scores": _last_scores,
		"last_chosen": _last_chosen,
	}


func load_data(data: Dictionary) -> void:
	_last_think_time = data.get("last_think_time", {})
	_last_think_interval = data.get("last_think_interval", {})
	_action_locks = data.get("action_locks", {})
	_current_actions = data.get("current_actions", {})
	_target_claims = data.get("target_claims", {})
	_last_scores = data.get("last_scores", {})
	_last_chosen = data.get("last_chosen", {})
	# Clear caches on load
	_score_cache.clear()
	_cache_valid_until.clear()
	_context_cache.clear()


func _get_think_interval(party: CampaignMobileParty) -> int:
	# Fast path: use cached interval if available
	var party_id := String(party.id)
	var cached: int = int(_last_think_interval.get(party_id, 0))
	if cached > 0:
		return cached
	
	# Quick heuristic based on simple state flags (no perception/settlement iteration)
	var base_min := MIN_THINK_INTERVAL_HOURS
	var base_max := MAX_THINK_INTERVAL_HOURS
	
	# Quick checks for activity - only use flags already on the party
	var is_active := false
	if party.ai_state.get("starving", false):
		is_active = true
	elif party.ai_state.get("in_event", false):
		is_active = true
	elif party.army != &"":
		is_active = true
	elif party.kingdom_id != &"":
		# Quick war check - cache kingdom war state
		var war_state := _get_kingdom_war_state(party.kingdom_id)
		if war_state:
			is_active = true
	
	if is_active:
		base_min = MIN_THINK_INTERVAL_HOURS_ACTIVE
		base_max = MAX_THINK_INTERVAL_HOURS_ACTIVE
	else:
		# Deep sleep: think once a week
		base_min = DEEP_SLEEP_INTERVAL_HOURS
		base_max = DEEP_SLEEP_INTERVAL_HOURS
	
	# Stagger by party ID hash
	var hash_val: int = abs(hash(String(party.id)))
	var interval: int = base_min + (hash_val % max(1, base_max - base_min + 1))
	
	# Cache it
	_last_think_interval[party_id] = interval
	return interval


func _get_kingdom_war_state(kingdom_id: StringName) -> bool:
	# Fast check: any war involving this kingdom?
	if campaign == null or campaign.registry == null:
		return false
	for war_key in campaign.registry.wars:
		var war: CampaignWarState = campaign.registry.wars[war_key]
		if war != null and war.state == "WAR":
			if war.faction_a == kingdom_id or war.faction_b == kingdom_id:
				return true
	return false


# --- Inspector/Debug Methods ---


func get_action_scores(party: CampaignMobileParty) -> Dictionary:
	var party_id := String(party.id)
	return _last_scores.get(party_id, {})


func get_last_decision(party: CampaignMobileParty) -> Dictionary:
	var party_id := String(party.id)
	return _last_chosen.get(party_id, {})


func get_all_action_scores(party: CampaignMobileParty, ctx: AiContext) -> Array:
	var results: Array = []
	for action in actions:
		var candidates := action.candidates(party, ctx)
		for target in candidates:
			var score := _get_cached_score(party, action, target, ctx, campaign.clock.hour_index() if campaign != null else 0)
			if score > 0.0:
				results.append({
					"action": String(action.id),
					"target": _get_target_id(target),
					"score": score,
				})
	results.sort_custom(func(a, b): return a.score > b.score)
	return results


func get_action_lock(party: CampaignMobileParty) -> Dictionary:
	var party_id := String(party.id)
	return _action_locks.get(party_id, {})


func get_current_action(party: CampaignMobileParty) -> StringName:
	return StringName(party.ai_state.get("current_action", "idle"))


func get_action_target(party: CampaignMobileParty) -> StringName:
	return StringName(party.ai_state.get("action_target", ""))


func is_locked(party: CampaignMobileParty) -> bool:
	var party_id := String(party.id)
	var lock: Variant = _action_locks.get(party_id)
	if lock == null:
		return false
	var current_hour := campaign.clock.hour_index() if campaign != null else 0
	return current_hour < lock.lock_until_hour


func get_target_claims() -> Dictionary:
	return _target_claims.duplicate(true)


func get_action_lock_info(party: CampaignMobileParty) -> Dictionary:
	var party_id := String(party.id)
	var lock: Variant = _action_locks.get(party_id)
	if lock == null:
		return {}
	var current_hour := campaign.clock.hour_index() if campaign != null else 0
	return {
		"action_id": String(lock.action_id),
		"lock_until_hour": lock.lock_until_hour,
		"hours_remaining": max(0, lock.lock_until_hour - current_hour),
	}


func get_think_schedule(party: CampaignMobileParty) -> Dictionary:
	var party_id := String(party.id)
	var last: int = int(_last_think_time.get(party_id, -999))
	var interval: int = _get_think_interval(party)
	var current_hour := campaign.clock.hour_index() if campaign != null else 0
	return {
		"last_think_hour": last,
		"interval_hours": interval,
		"next_think_hour": last + interval,
		"hours_until_next": max(0, (last + interval) - current_hour),
	}


func _clean_old_claims(current_hour: int) -> void:
	var to_remove: Array = []
	for target_id in _target_claims:
		var claim: Variant = _target_claims[target_id]
		if current_hour - claim.claim_hour > 24:
			to_remove.append(target_id)
	for id in to_remove:
		_target_claims.erase(id)


func _get_or_create_context(party: CampaignMobileParty, current_hour: int) -> AiContext:
	var party_id := String(party.id)
	var cached: Variant = _context_cache.get(party_id)
	if cached != null and cached.valid_until_hour > current_hour:
		return cached.ctx

	var ctx := AiContext.new(campaign, party, campaign.rng.stream(&"ai"))
	_context_cache[party_id] = {
		"ctx": ctx,
		"valid_until_hour": current_hour + 1  # Context valid for 1 hour
	}
	return ctx


func _get_cached_score(party: CampaignMobileParty, action: AiAction, target, ctx: AiContext, current_hour: int) -> float:
	var cache_key := "%s:%s:%s:%d" % [String(party.id), String(action.id), _get_target_id(target), current_hour / 4]  # Cache per 4-hour block
	var cached: Variant = _score_cache.get(cache_key)
	if cached != null and _cache_valid_until.get(cache_key, 0) > current_hour:
		return cached

	var score := action.score(party, target, ctx)
	_score_cache[cache_key] = score
	_cache_valid_until[cache_key] = current_hour + 4
	return score


func _get_target_id(target) -> String:
	if target == null:
		return "null"
	if target is CampaignSettlement:
		return "settlement:%s" % String(target.id)
	if target is CampaignMobileParty:
		return "party:%s" % String(target.id)
	if target is CampaignArmy:
		return "army:%s" % String(target.id)
	return "unknown:%s" % String(target)


func _get_target_position(target) -> Vector2:
	if target == null:
		return Vector2.ZERO
	if target is CampaignSettlement:
		return target.position
	if target is CampaignMobileParty:
		return target.position
	if target is CampaignArmy:
		return target.gathering_point
	return Vector2.ZERO


func _decide_action(party: CampaignMobileParty, current_hour: int) -> void:
	if campaign == null:
		return

	var ctx := _get_or_create_context(party, current_hour)
	var party_id := String(party.id)

	# Check for interrupt conditions first
	var interrupt_action := _check_interrupts(party, ctx)
	if interrupt_action != null:
		_execute_action(party, interrupt_action, ctx)
		return

	# Check if locked into current action
	var lock: Variant = _action_locks.get(party_id)
	if lock != null:
		if current_hour < lock.lock_until_hour:
			# Continue current action
			var current_action_id: Variant = _current_actions.get(party_id)
			if current_action_id != null:
				var action := _find_action(current_action_id)
				if action != null:
					_execute_action(party, action, ctx)
					return

	# Score all actions with caching and dog-pile penalty
	var best_score := -INF
	var best_actions: Array = []
	var current_action_id: Variant = _current_actions.get(party_id)

	for action in actions:
		var candidates := action.candidates(party, ctx)
		if candidates.is_empty():
			continue

		# Limit candidates per action for performance
		if candidates.size() > MAX_CANDIDATES_PER_ACTION:
			# Sort by distance and take closest
			candidates.sort_custom(func(a, b):
				return party.position.distance_to(a.position) < party.position.distance_to(b.position)
			)
			candidates.resize(MAX_CANDIDATES_PER_ACTION)

		for target in candidates:
			# Early distance filter
			var dist := party.position.distance_to(_get_target_position(target))
			if dist > MAX_SCORING_DISTANCE:
				continue

			var score := _get_cached_score(party, action, target, ctx, current_hour)
			if score <= 0.0:
				continue

			# Commitment bonus for current action
			if action.id == current_action_id:
				score *= (1.0 + COMMITMENT_BONUS)

			# Anti-dog-piling penalty: penalize if target already claimed by another lord
			var target_id := _get_target_id(target)
			var claim: Variant = _target_claims.get(target_id)
			if claim != null and claim.claimant_party_id != party_id:
				# Another lord is targeting this - apply penalty
				score *= (1.0 - DOG_PILE_PENALTY)

			if score > best_score:
				best_score = score
				best_actions = [{"action": action, "target": target, "score": score}]
			elif score >= best_score * (1.0 - TOP_SCORE_THRESHOLD):
				best_actions.append({"action": action, "target": target, "score": score})

	if best_actions.is_empty():
		# No valid action - idle
		_current_actions[party_id] = &"idle"
		party.ai_state["current_action"] = "idle"
		party.ai_state["action_target"] = ""
		return

	# Weighted random among top actions (prevents dog-piling)
	var chosen: Dictionary = best_actions[0]
	if best_actions.size() > 1:
		# Weight by score
		var total_weight := 0.0
		for ba in best_actions:
			total_weight += ba.score
		var roll := campaign.rng.stream(&"ai").randf() * total_weight
		var accum := 0.0
		for ba in best_actions:
			accum += ba.score
			if roll <= accum:
				chosen = ba
				break

	# Claim target to prevent dog-piling
	var chosen_target_id := _get_target_id(chosen.target)
	_target_claims[chosen_target_id] = {
		"claimant_party_id": String(party.id),
		"action_id": String(chosen.action.id),
		"claim_hour": campaign.clock.hour_index()
	}

	# Apply action lock
	var lock_duration := campaign.rng.stream(&"ai").randi_range(ACTION_LOCK_HOURS_MIN, ACTION_LOCK_HOURS_MAX)
	_action_locks[party_id] = {
		"action_id": chosen.action.id,
		"lock_until_hour": campaign.clock.hour_index() + lock_duration
	}

	_current_actions[party_id] = chosen.action.id
	_execute_action(party, chosen.action, ctx, chosen.target)


func _check_interrupts(party: CampaignMobileParty, ctx: AiContext) -> AiAction:
	# Immediate interrupts that override action locks
	# 1. Under attack
	var hostile_nearby := ctx.get_nearby_hostile_parties()
	if not hostile_nearby.is_empty():
		var strongest := ctx.get_strongest_hostile_party()
		if strongest != null:
			var strength_ratio := ctx.get_party_strength_ratio(strongest)
			if strength_ratio > 1.5:  # We are significantly outnumbered
				return _find_action(&"flee")
			elif strength_ratio < 0.67:  # We outnumber them
				return _find_action(&"engage_party")

	# 2. Home settlement under siege/raid
	if party.home_settlement_id != &"":
		var home := ctx.campaign.get_settlement(party.home_settlement_id)
		if home != null and (home.is_under_siege or home.is_raided):
			return _find_action(&"defend_settlement")

	# 3. Starving
	if party.ai_state.get("starving", false):
		var friendly_nearby := ctx.get_nearest_friendly_settlement()
		if friendly_nearby != null:
			return _find_action(&"go_home")

	# 4. Army summons
	if party.army != &"" and not party.is_army_leader:
		var army: CampaignArmy = ctx.campaign.get_army(party.army)
		if army != null and army.state == "GATHERING":
			return _find_action(&"join_army")

	# 5. War declaration
	if party.kingdom_id != &"":
		var rumor_behavior := ctx.campaign.get_behavior(&"rumor")
		if rumor_behavior != null:
			# Check if kingdom declared war
			pass

	return null


func _execute_action(party: CampaignMobileParty, action: AiAction, ctx: AiContext, target = null) -> void:
	if action == null:
		return

	var party_id := String(party.id)
	_current_actions[party_id] = action.id
	party.ai_state["current_action"] = String(action.id)
	party.ai_state["action_target"] = _get_target_id(target) if target != null else ""

	action.start(party, target, ctx)

	# Tick once immediately
	var result := action.tick(party, ctx)
	if result == AiAction.TICK_SUCCESS:
		_current_actions.erase(party_id)
		party.ai_state["current_action"] = "idle"
		party.ai_state["action_target"] = ""
	elif result == AiAction.TICK_FAILURE:
		_current_actions.erase(party_id)
		_action_locks.erase(String(party.id))
		party.ai_state["current_action"] = "idle"
		party.ai_state["action_target"] = ""


func _find_action(action_id: StringName) -> AiAction:
	for action in actions:
		if action.id == action_id:
			return action
	return null


func force_action(party: CampaignMobileParty, action_id: StringName, target = null) -> void:
	var action := _find_action(action_id)
	if action != null:
		var ctx := AiContext.new(campaign, party, campaign.rng.stream(&"ai"))
		_execute_action(party, action, ctx, target)
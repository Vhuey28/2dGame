class_name CampaignAutoResolveModel
extends RefCounted
## Round-based auto-resolve for campaign battles.
##
## Pure function: given two sides, an RNG stream, and terrain/siege modifiers,
## returns a BattleResult. No side effects. Used by behaviors for AI battles
## and by the player bridge to convert tactical outcomes.

const MAX_ROUNDS := 40
const BASE_HIT_CHANCE := 0.5
const BASE_ATTACKS_PER_ROUND := 8
const HEALTHY_PER_EXTRA_ATTACK := 6
const MORALE_BREAK_HEALTHY_RATIO := 0.3
const MORALE_BREAK_STRENGTH_RATIO := 0.5
const HERO_WOUND_CHANCE := 0.85
const HERO_DEATH_CHANCE := 0.03
const PRISONER_CONVERSION := 0.5
const LOOT_SHARE := 0.3

func _init() -> void:
	pass


func simulate(
	attacker: CampaignMobileParty,
	defender: CampaignMobileParty,
	rng: RandomNumberGenerator,
	terrain_mod: float = 1.0,
	siege_mod: float = 1.0,
	attacker_tactics_bonus: float = 0.0,
	defender_tactics_bonus: float = 0.0,
	catalog: CampaignCatalog = null,
	attacker_hero_ids: Array = [],
	defender_hero_ids: Array = []
) -> Dictionary:

	var result := {
		"winner_side": "",
		"attacker_casualties": {"killed": 0, "wounded": 0, "captured": 0},
		"defender_casualties": {"killed": 0, "wounded": 0, "captured": 0},
		"attacker_hero_casualties": [],
		"defender_hero_casualties": [],
		"loot": 0,
		"war_score_changes": {},
		"relationship_changes": [],
		"battle_log": [],
	}

	var atk_party := _party_to_battle_side(attacker, "attacker", catalog)
	var def_party := _party_to_battle_side(defender, "defender", catalog)

	# Quick strength check for early exit on lopsided battles
	var initial_attacker_strength := _side_strength(atk_party)
	var initial_defender_strength := _side_strength(def_party)
	if initial_attacker_strength <= 0.0 or initial_defender_strength <= 0.0:
		result["winner_side"] = "attacker" if initial_defender_strength <= 0.0 else "defender"
		result["rounds"] = 0
		return result

	var strength_ratio := initial_attacker_strength / maxf(0.1, initial_defender_strength)
	# If ratio > 5:1 or < 1:5, resolve instantly without round simulation
	if strength_ratio > 5.0 or strength_ratio < 0.2:
		result["winner_side"] = "attacker" if strength_ratio > 1.0 else "defender"
		result["rounds"] = 0
		# Minimal casualties for overwhelming victory
		if result["winner_side"] == "attacker":
			result["defender_casualties"]["killed"] = int(def_party.starting_strength * 0.3)
			result["defender_casualties"]["wounded"] = int(def_party.starting_strength * 0.4)
			result["defender_casualties"]["captured"] = int(def_party.starting_strength * 0.3)
		else:
			result["attacker_casualties"]["killed"] = int(atk_party.starting_strength * 0.3)
			result["attacker_casualties"]["wounded"] = int(atk_party.starting_strength * 0.4)
			result["attacker_casualties"]["captured"] = int(atk_party.starting_strength * 0.3)
		# Post-battle processing
		if result["winner_side"] == "attacker":
			_resolve_aftermath(atk_party, def_party, rng, result, "attacker", defender_hero_ids)
		else:
			_resolve_aftermath(def_party, atk_party, rng, result, "defender", attacker_hero_ids)
		return result

	var round := 0
	while round < MAX_ROUNDS:
		round += 1

		# Alternate initiative randomly so identical sides do not favor attackers.
		if rng.randf() < 0.5:
			_resolve_round(atk_party, def_party, rng, terrain_mod, attacker_tactics_bonus, result, "attacker", catalog)
			_resolve_round(def_party, atk_party, rng, siege_mod, defender_tactics_bonus, result, "defender", catalog)
		else:
			_resolve_round(def_party, atk_party, rng, siege_mod, defender_tactics_bonus, result, "defender", catalog)
			_resolve_round(atk_party, def_party, rng, terrain_mod, attacker_tactics_bonus, result, "attacker", catalog)

		# Resolve morale after both sides have had a chance to act this round.
		var attacker_broken := _check_morale_break(atk_party)
		var defender_broken := _check_morale_break(def_party)
		if attacker_broken or defender_broken:
			if attacker_broken and defender_broken:
				var current_atk_strength := _side_strength(atk_party)
				var current_def_strength := _side_strength(def_party)
				if is_equal_approx(current_atk_strength, current_def_strength):
					result["winner_side"] = "attacker" if rng.randf() < 0.5 else "defender"
				else:
					result["winner_side"] = "attacker" if current_atk_strength > current_def_strength else "defender"
			else:
				result["winner_side"] = "defender" if attacker_broken else "attacker"
			break

	if result["winner_side"] == "":
		var final_atk_strength := _side_strength(atk_party)
		var final_def_strength := _side_strength(def_party)
		if is_equal_approx(final_atk_strength, final_def_strength):
			result["winner_side"] = "attacker" if rng.randf() < 0.5 else "defender"
		else:
			result["winner_side"] = "attacker" if final_atk_strength > final_def_strength else "defender"

	# Post-battle processing
	if result["winner_side"] == "attacker":
		_resolve_aftermath(atk_party, def_party, rng, result, "attacker", defender_hero_ids)
	else:
		_resolve_aftermath(def_party, atk_party, rng, result, "defender", attacker_hero_ids)

	result["rounds"] = round
	return result


func _party_to_battle_side(party: CampaignMobileParty, side: String, catalog: CampaignCatalog = null) -> Dictionary:
	var troops := party.troops
	var healthy := troops.healthy_count()
	var total := troops.total_count()
	var troop_stacks: Array = []
	var starting_strength := 0.0
	for raw_entry in troops.entries:
		var entry: Dictionary = raw_entry
		var count: int = int(entry.get("count", 0))
		if count <= 0:
			continue
		var wounded_count: int = clamp(int(entry.get("wounded", 0)), 0, count)
		var troop_id: StringName = StringName(String(entry.get("troop_type", "")))
		var troop_type := catalog.get_troop(troop_id) if catalog != null else null
		var power := troop_type.power if troop_type != null else float(entry.get("power", 1.0))
		troop_stacks.append({
			"troop_id": troop_id,
			"count": count,
			"wounded": wounded_count,
			"power": power,
		})
		starting_strength += float(count - wounded_count) * power

	# Hero participation
	var hero_present := false
	var hero_skills := {"tactics": 0, "combat": 0}
	if party.leader_hero_id != &"":
		# In practice, caller should pass the hero
		hero_present = true

	return {
		"side": side,
		"party_id": party.id,
		"party": party,
		"healthy": healthy,
		"wounded": 0,
		"total": total,
		"starting_healthy": healthy,
		"starting_wounded": troops.wounded_count(),
		"starting_strength": starting_strength,
		"troop_stacks": troop_stacks,
		"hero_present": hero_present,
		"hero_skills": hero_skills,
	}


func _resolve_round(
	attacker_side: Dictionary,
	defender_side: Dictionary,
	rng: RandomNumberGenerator,
	terrain_mod: float,
	tactics_bonus: float,
	result: Dictionary,
	attacker_key: String,
	catalog: CampaignCatalog = null
) -> void:

	if attacker_side.healthy <= 0:
		return
	var healthy: int = int(attacker_side.healthy)
	var attacks: int = min(
		healthy,
		BASE_ATTACKS_PER_ROUND + healthy / HEALTHY_PER_EXTRA_ATTACK
	)

	for _i in range(attacks):
		if attacker_side.healthy <= 0 or defender_side.healthy <= 0:
			break

		var attacker_troop: Dictionary = _pick_random_troop(attacker_side, rng, catalog)
		var defender_troop: Dictionary = _pick_random_troop(defender_side, rng, catalog)

		if attacker_troop == null or defender_troop == null:
			continue

		# Hit chance based on power ratio + tactics
		var power_ratio: float = float(attacker_troop.get("power", 1.0)) / (float(attacker_troop.get("power", 1.0)) + float(defender_troop.get("power", 1.0)))
		var hit_chance: float = BASE_HIT_CHANCE * power_ratio * 2.0 * terrain_mod
		hit_chance *= (1.0 + tactics_bonus)
		hit_chance = clampf(hit_chance, 0.05, 0.95)

		if rng.randf() < hit_chance:
			# Hit! 60% wounded, 40% killed
			if rng.randf() < 0.6:
				_apply_casualty(defender_side, defender_troop, true, result)
			else:
				_apply_casualty(defender_side, defender_troop, false, result)

			# Attacker gains XP (handled by caller)
		else:
			# Miss - attacker may take return fire in some models
			pass


func _pick_random_troop(side: Dictionary, rng: RandomNumberGenerator, catalog: CampaignCatalog = null) -> Dictionary:
	var stacks: Array = side.get("troop_stacks", [])
	var total := int(side.get("healthy", 0))
	if total <= 0:
		return {}

	var pick := rng.randi_range(1, total)
	var accum := 0
	for index in range(stacks.size()):
		var raw_entry: Variant = stacks[index]
		var entry: Dictionary = raw_entry
		var count: int = max(0, int(entry.get("count", 0)) - int(entry.get("wounded", 0)))
		accum += count
		if pick <= accum:
			var troop_id := StringName(String(entry.get("troop_id", "")))
			var troop_type := catalog.get_troop(troop_id) if catalog != null else null
			return {
				"power": troop_type.power if troop_type != null else float(entry.get("power", 1.0)),
				"count": count,
				"troop_id": troop_id,
				"stack_index": index,
			}
	return {}


func _apply_casualty(side: Dictionary, troop: Dictionary, wounded: bool, result: Dictionary) -> void:
	var stack_index := int(troop.get("stack_index", -1))
	var stacks: Array = side.get("troop_stacks", [])
	if stack_index < 0 or stack_index >= stacks.size():
		return
	var stack: Dictionary = stacks[stack_index]
	if int(stack.get("count", 0)) <= int(stack.get("wounded", 0)):
		return
	if wounded:
		stack["wounded"] = int(stack.get("wounded", 0)) + 1
		side["wounded"] = int(side.get("wounded", 0)) + 1
	else:
		stack["count"] = int(stack.get("count", 0)) - 1
	side["healthy"] = max(0, int(side.get("healthy", 0)) - 1)
	var casualty_key := "%s_casualties" % String(side.get("side", ""))
	var casualties: Dictionary = result.get(casualty_key, {})
	var casualty_type := "wounded" if wounded else "killed"
	casualties[casualty_type] = int(casualties.get(casualty_type, 0)) + 1
	result[casualty_key] = casualties
	side["troop_stacks"] = stacks


func _check_morale_break(side: Dictionary) -> bool:
	var healthy: int = int(side.get("healthy", 0))
	var starting_healthy: int = int(side.get("starting_healthy", 0))
	if starting_healthy <= 0:
		return true
	var healthy_ratio: float = float(healthy) / float(starting_healthy)
	if healthy_ratio < MORALE_BREAK_HEALTHY_RATIO:
		var starting_strength := float(side.get("starting_strength", 0.0))
		if starting_strength <= 0.0 or _side_strength(side) / starting_strength < MORALE_BREAK_STRENGTH_RATIO:
			return true
	return false


func _side_strength(side: Dictionary) -> float:
	var strength := 0.0
	var stacks: Array = side.get("troop_stacks", [])
	for raw_stack in stacks:
		var stack: Dictionary = raw_stack
		var healthy: int = max(0, int(stack.get("count", 0)) - int(stack.get("wounded", 0)))
		strength += float(healthy) * float(stack.get("power", 1.0))
	return strength


func _resolve_aftermath(
	winner: Dictionary,
	loser: Dictionary,
	rng: RandomNumberGenerator,
	result: Dictionary,
	winner_key: String,
	loser_hero_ids: Array
) -> void:
	# Convert wounded enemies to prisoners at 50%
	var new_prisoners: int = min(
		int(loser.wounded),
		int(round(float(loser.wounded) * PRISONER_CONVERSION))
	)
	loser.wounded -= new_prisoners
	var loser_casualties: Dictionary = result["%s_casualties" % loser.side]
	loser_casualties["wounded"] = int(loser.wounded)
	loser_casualties["captured"] = new_prisoners

	# Loot: share of loser's gold and items
	if loser.party != null and winner.party != null:
		result["loot"] = int(float(loser.party.gold) * LOOT_SHARE)

	# War score
	result["war_score_changes"][String(winner.party.kingdom_id)] = 10
	result["war_score_changes"][String(loser.party.kingdom_id)] = -10

	# Hero casualties (simplified - heroes are on parties)
	_resolve_hero_casualties(winner, loser, rng, result, loser_hero_ids)


func _resolve_hero_casualties(
	winner: Dictionary,
	loser: Dictionary,
	rng: RandomNumberGenerator,
	result: Dictionary,
	hero_ids: Array
) -> void:
	var loser_party: CampaignMobileParty = loser.get("party")
	var casualty_hero_ids := hero_ids.duplicate()
	if casualty_hero_ids.is_empty() and loser_party != null and loser_party.leader_hero_id != &"":
		casualty_hero_ids.append(loser_party.leader_hero_id)
	for hero_id in casualty_hero_ids:
		if hero_id == &"":
			continue
		if rng.randf() < HERO_DEATH_CHANCE:
			result["%s_hero_casualties" % loser.side].append({
				"hero_id": String(hero_id),
				"outcome": "killed",
			})
		elif rng.randf() < HERO_WOUND_CHANCE:
			result["%s_hero_casualties" % loser.side].append({
				"hero_id": String(hero_id),
				"outcome": "wounded",
			})
		else:
			# Captured
			result["%s_hero_casualties" % loser.side].append({
				"hero_id": String(hero_id),
				"outcome": "captured",
			})
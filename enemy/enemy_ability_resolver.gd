extends RefCounted
## 策略选择意图；所有实际效果仍交给 CombatEffectResolver。
const Intent = preload("res://scripts/enemy_intent.gd")
const Data = preload("res://enemy/enemy_data.gd")
const Ability = preload("res://enemy/enemy_ability_data.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Effects = preload("res://combat/combat_effect_resolver.gd")
const SpecialRules = preload("res://characters/special/special_rule_resolver.gd")
const Priority = preload("res://enemy/target_priority_system.gd")
const POLICIES = {
	Data.EnemyRole.TANK: preload("res://enemy/ai/guardian_ai.gd"),
	Data.EnemyRole.ASSASSIN: preload("res://enemy/ai/assassin_ai.gd"),
	Data.EnemyRole.DEBUFFER: preload("res://enemy/ai/hex_mage_ai.gd"),
	Data.EnemyRole.BUFFER: preload("res://enemy/ai/war_caller_ai.gd"),
	Data.EnemyRole.MENTAL_CONTROLLER: preload("res://enemy/ai/dread_whisperer_ai.gd"),
	Data.EnemyRole.POSITION_CONTROLLER: preload("res://enemy/ai/chain_warden_ai.gd"),
	Data.EnemyRole.AOE_DEBUFFER: preload("res://enemy/ai/plague_spitter_ai.gd"),
	Data.EnemyRole.MARKSMAN: preload("res://enemy/ai/marksman_ai.gd")}
var battle: Node
var ecology: RefCounted

func _init(controller: Node) -> void:
	battle = controller
	ecology = preload("res://enemy/ecology/tactics.gd").new(controller,self)

func evaluate_intent(actor: Node2D) -> RefCounted:
	if actor.statuses.has("disrupted"):
		return disrupted_intent(actor)
	var mechanic: Variant = battle.get("boss_runtime")
	if mechanic != null and mechanic.owns(actor):
		return mechanic.plan_action(actor, self)
	if actor.is_ecology(): return ecology.plan(actor)
	return POLICIES[actor.enemy_data.role].new().evaluate_intent(actor,self)

func ability_allowed(actor: Node2D, ability: Resource) -> bool:
	return ability != null and (not actor.statuses.has("disrupted") or ability.ability_kind == Ability.AbilityKind.BASIC_ATTACK)

func disrupted_intent(actor: Node2D) -> RefCounted:
	var candidates := players()
	var basic_ids: Array[String] = []
	for ability: Resource in actor.enemy_data.abilities:
		if ability.ability_kind == Ability.AbilityKind.BASIC_ATTACK:
			basic_ids.append(ability.ability_id)
	var configured := choose_ability(actor, candidates, basic_ids)
	if configured != null:
		return configured
	# 没有配置基础普攻的职业也保留普通攻击与移动。
	var legal: Array = candidates.filter(func(target): return battle.target_invalid_reason(actor, target, actor.attack_range, actor.attack_requires_los).is_empty())
	var evaluation := evaluate_targets(actor, legal)
	var target: Node2D = evaluation.target
	if target == null:
		return approach_target(actor, candidates, "player", actor.attack_range)
	var plan := Intent.new()
	plan.type = Intent.Type.ATTACK
	plan.target_unit = target
	plan.target_hex = target.hex_coordinate
	plan.base_damage = actor.attack_damage
	plan.damage = int(Effects.damage_preview(actor, target, plan.base_damage).final)
	plan.preview_effect = {"damage": plan.damage, "healing": 0, "statuses": []}
	Priority.attach(plan, evaluation)
	return plan

func find_ability(actor: Node2D, id: String) -> Resource:
	for ability: Resource in actor.enemy_data.abilities:
		if ability.ability_id == id: return ability
	return null

func is_ready(actor: Node2D, ability: Resource) -> bool:
	if not ability_allowed(actor, ability) or ability.cost != 1: return false
	var cooldown: int = actor.ability_cooldowns.get(ability.ability_id,0)
	# 等待预览包含下一次自身回合开始时的正常冷却递减。
	if actor != battle.current_acting_unit or battle.has_acted(actor): cooldown -= 1
	return cooldown <= 0

func players() -> Array:
	return battle.player_units.duplicate()

func allies(actor: Node2D) -> Array:
	return battle.enemy_units.filter(func(e): return e != actor and e.is_alive())

func evaluate_targets(actor: Node2D, candidates: Array, purpose: String = "player", ability: Resource = null) -> Dictionary:
	var priority := Priority.new(battle.grid)
	return priority.evaluate(actor, candidates, priority.rules_for(actor, purpose), {"battle": battle, "ability": ability})

func approach_target(actor: Node2D, candidates: Array, purpose: String, desired_distance: int, ability: Resource = null) -> RefCounted:
	var evaluation := evaluate_targets(actor, candidates, purpose, ability)
	var plan := approach(actor, evaluation.target, desired_distance, ability)
	Priority.attach(plan, evaluation)
	return plan

func invalid_reason(actor: Node2D, ability: Resource, target: Node2D) -> String:
	if not ability_allowed(actor, ability): return "扰乱：本回合不能使用特殊能力"
	if not is_instance_valid(target) or not target.is_alive(): return "目标已死亡"
	if ability.target_type == Ability.TargetType.PLAYER and not battle.player_units.has(target): return "目标阵营错误"
	if ability.target_type == Ability.TargetType.ALLY and (not battle.enemy_units.has(target) or (target == actor and not ability.include_self)): return "目标不是合法友军"
	var reason: String = battle.target_invalid_reason(actor,target,ability.range,ability.requires_los)
	if not reason.is_empty(): return reason
	if ability.below_half_hp and target.hp*2 >= target.max_hp: return "目标生命未低于一半"
	var deals_damage: bool = ability.effects.any(func(e): return e.effect_type == Effect.Type.DAMAGE)
	var adds_stress: bool = ability.effects.any(func(e): return e.effect_type == Effect.Type.ADD_STRESS)
	for effect: Resource in ability.effects:
		if effect.effect_type == Effect.Type.APPLY_STATUS and not deals_damage and not adds_stress and _effect_applies(effect, target) and target.statuses.has(effect.status_id): return "目标已有该状态"
		if effect.effect_type == Effect.Type.HEAL and target.hp >= target.max_hp: return "目标生命已满"
		if effect.effect_type == Effect.Type.PULL and not _force_valid(actor, target, effect.distance, true) and not SpecialRules.forced_move_immune(target, Effect.Type.PULL) and not deals_damage: return "拉拽路径不可达、被占用或目标已定身"
		if effect.effect_type == Effect.Type.PUSH and not _force_valid(actor, target, effect.distance) and not SpecialRules.forced_move_immune(target, Effect.Type.PUSH) and not deals_damage: return "推开路径不可达、被占用或目标已定身"
	return ""

func choose_ability(actor: Node2D, targets: Array, allowed_ids: Array, purpose: String = "player") -> RefCounted:
	for id: String in actor.enemy_data.intent_priority:
		if not allowed_ids.has(id): continue
		var ability := find_ability(actor,id)
		if not is_ready(actor,ability): continue
		var legal: Array = targets.filter(func(target): return invalid_reason(actor, ability, target).is_empty())
		var evaluation := evaluate_targets(actor, legal, purpose, ability)
		var target: Node2D = evaluation.target
		if target == null: continue
		var plan := Intent.new()
		plan.type = ability.intent_type
		plan.target_unit = target
		plan.target_hex = target.hex_coordinate
		plan.ability = ability
		populate_preview(actor, target, ability, plan)
		Priority.attach(plan,evaluation)
		return plan
	return null

func preview(actor: Node2D, target: Node2D, ability: Resource) -> Dictionary:
	var result := {"damage":0,"healing":0,"statuses":[]}
	for effect: Resource in ability.effects:
		if not _effect_applies(effect, target): continue
		if effect.effect_type == Effect.Type.DAMAGE: result.damage += int(Effects.effect_preview(actor,target,effect).final)
		elif effect.effect_type == Effect.Type.HEAL: result.healing += int(Effects.effect_preview(actor,target,effect).final)
		elif effect.effect_type == Effect.Type.APPLY_STATUS: result.statuses.append({"id":effect.status_id,"duration":effect.status_duration})
	return result

func _effect_applies(effect: Resource, target: Node2D) -> bool:
	return effect.min_starting_stress <= 0 or (target.get("stress") != null and int(target.get("stress")) >= effect.min_starting_stress)

func pattern_targets(actor: Node2D, center: Vector2i, ability: Resource) -> Array:
	if ability.target_pattern == null: return []
	var cells: Array = ability.target_pattern.get_cells(battle.grid, actor.hex_coordinate, center)
	return players().filter(func(target): return is_instance_valid(target) and target.is_alive() and cells.has(target.hex_coordinate))

func populate_preview(actor: Node2D, target: Node2D, ability: Resource, plan: RefCounted) -> void:
	plan.base_damage = 0
	plan.affected_target_ids.clear()
	plan.preview_effect = preview(actor, target, ability)
	plan.damage = plan.preview_effect.damage
	for effect: Resource in ability.effects:
		if effect.effect_type == Effect.Type.DAMAGE: plan.base_damage += effect.amount
		if effect.effect_type == Effect.Type.ADD_STRESS:
			plan.stress_preview = Effects.effect_preview(actor, target, effect)
			plan.panic_preview = plan.stress_preview.panic
		if effect.effect_type in [Effect.Type.PUSH, Effect.Type.PULL]:
			var force_plan := _force_plan(actor, target, effect.distance, effect.effect_type == Effect.Type.PULL)
			var immune: bool = force_plan.immune
			plan.preview_effect["forced_move_immune"] = immune
			plan.preview_effect["forced_move_type"] = int(effect.effect_type)
			plan.preview_effect["forced_move_distance"] = int(force_plan.distance)
			plan.preview_effect["braced_consumed"] = bool(force_plan.braced_consumed)
			plan.preview_effect["trait_reduction"] = int(force_plan.trait_reduction)
			plan.forced_move_destination = force_plan.destination if force_plan.valid else target.hex_coordinate
			if force_plan.will_move and battle.grid.is_hazard(plan.forced_move_destination): plan.hazard_preview = battle.grid.cells[plan.forced_move_destination].terrain.hazard_damage
	if ability.target_pattern != null:
		plan.aoe_cells.assign(ability.target_pattern.get_cells(battle.grid, actor.hex_coordinate, plan.target_hex))
		plan.preview_effect.damage = 0
		for affected: Node2D in pattern_targets(actor, plan.target_hex, ability):
			plan.affected_target_ids.append(String(affected.name))
			plan.preview_effect.damage += int(preview(actor, affected, ability).damage)
		plan.preview_effect["target_count"] = plan.affected_target_ids.size()
		plan.damage = plan.preview_effect.damage
	if ability.intent_type == Intent.Type.AIM:
		plan.aim_target_id = String(target.name)
		plan.aim_state = "aiming"

func find_aim_target(actor: Node2D) -> Node2D:
	for target: Node2D in players():
		if is_instance_valid(target) and String(target.name) == actor.aim_target_stable_id: return target
	return null

func failure_outcome(actor: Node2D, target: Node2D, ability: Resource) -> String:
	if not is_instance_valid(target) or not target.is_alive(): return "target_lost"
	if battle.grid.hex_distance(actor.hex_coordinate, target.hex_coordinate) > ability.range: return "out_of_range"
	if ability.requires_los and not battle.grid.has_los(actor.hex_coordinate, target.hex_coordinate): return "blocked"
	return "invalid"

func snipe_intent(actor: Node2D) -> RefCounted:
	if actor.statuses.has("disrupted"):
		return disrupted_intent(actor)
	var plan := Intent.new()
	plan.type = Intent.Type.SNIPE
	plan.ability = find_ability(actor, "snipe")
	plan.target_unit = find_aim_target(actor)
	plan.aim_target_id = actor.aim_target_stable_id
	plan.target_reason = "已瞄准的固定目标"
	for effect: Resource in plan.ability.effects:
		if effect.effect_type == Effect.Type.DAMAGE: plan.base_damage += effect.amount
	plan.failure_reason = invalid_reason(actor, plan.ability, plan.target_unit)
	if plan.failure_reason.is_empty():
		plan.target_hex = plan.target_unit.hex_coordinate
		populate_preview(actor, plan.target_unit, plan.ability, plan)
		plan.aim_state = "ready"
		var evaluation := evaluate_targets(actor, [plan.target_unit], "player", plan.ability)
		Priority.attach(plan, evaluation)
		plan.target_reason = "已瞄准目标：" + plan.target_reason
	else:
		plan.aim_state = failure_outcome(actor, plan.target_unit, plan.ability)
		plan.preview_effect = {"damage": 0, "healing": 0, "statuses": []}
		if is_instance_valid(plan.target_unit): plan.target_hex = plan.target_unit.hex_coordinate
	return plan

func approach(actor: Node2D, target: Node2D, desired_distance: int, ability: Resource = null) -> RefCounted:
	var plan := Intent.new()
	plan.target_unit = target
	plan.target_hex = actor.hex_coordinate
	plan.ability = ability
	plan.type = Intent.Type.CHASE if ability != null else Intent.Type.MOVE
	if target == null:
		plan.target_reason = "无合法目标"
		return plan
	var steps: int = ability.range if ability != null else actor.move_range
	var ignore_units: bool = ability != null and ability.effects[0].ignore_units
	var reserved: Array[Vector2i] = []
	reserved.assign(battle.reserved_hexes.keys())
	var costs: Dictionary = battle.grid.get_reachable_costs(actor.hex_coordinate,0 if actor.statuses.has("rooted") else steps,reserved,ignore_units)
	costs[actor.hex_coordinate] = 0
	var candidates: Array = costs.keys()
	var navigation: Dictionary = battle.grid.navigation_costs(target.hex_coordinate) if battle.grid.battlefield_data != null and battle.grid.battlefield_data.layout_version == 2 else {}
	candidates.sort_custom(func(a: Vector2i,b: Vector2i):
		var da: int = absi(int(navigation.get(a, 9999)) - desired_distance) if not navigation.is_empty() else absi(battle.grid.hex_distance(a,target.hex_coordinate)-desired_distance)
		var db: int = absi(int(navigation.get(b, 9999)) - desired_distance) if not navigation.is_empty() else absi(battle.grid.hex_distance(b,target.hex_coordinate)-desired_distance)
		if da != db: return da<db
		var los_a: bool = battle.grid.has_los(a,target.hex_coordinate)
		var los_b: bool = battle.grid.has_los(b,target.hex_coordinate)
		if los_a != los_b: return los_a
		if battle.grid.is_hazard(a) != battle.grid.is_hazard(b): return not battle.grid.is_hazard(a)
		if costs[a]!=costs[b]: return costs[a]<costs[b]
		return a.x<b.x or (a.x==b.x and a.y<b.y))
	plan.target_hex = candidates[0]
	return plan

func execute(actor: Node2D, plan: RefCounted) -> String:
	var ability: Resource = plan.ability
	if ability == null: return "技能不存在"
	if actor.is_ecology(): return ecology.execute(actor,plan)
	var new_archetype: bool = actor.enemy_data.role >= Data.EnemyRole.MENTAL_CONTROLLER
	if not ability_allowed(actor, ability):
		if new_archetype: _ability_attempt(actor, plan, "invalid")
		return "%s 失败：扰乱期间不能使用特殊能力。" % ability.ability_name
	var configured := find_ability(actor,ability.ability_id)
	if configured == null or actor.ability_cooldowns.get(ability.ability_id,0)>0:
		if ability.intent_type == Intent.Type.SNIPE: actor.clear_aim()
		if new_archetype: _ability_attempt(actor, plan, "invalid")
		return "%s 失败：技能不可用。" % ability.ability_name
	var reason := ""
	if plan.is_movement():
		if not battle.effects.can_move(actor,plan.target_hex,ability.range,ability.effects[0].ignore_units): reason = "目的地不可达或被占用"
	else: reason = invalid_reason(actor,ability,plan.target_unit)
	# 狙击承诺只尝试已瞄准目标；无论命中与否，本次尝试都会清除瞄准。
	if ability.intent_type == Intent.Type.SNIPE: actor.clear_aim()
	if not reason.is_empty():
		if new_archetype: _ability_attempt(actor, plan, failure_outcome(actor, plan.target_unit, ability))
		return "%s 失败：%s。" % [ability.ability_name,reason]
	var resolved := {"damage": 0, "healing": 0, "stress": 0}
	var target_count := 1
	var outcome := "hit"
	if ability.intent_type == Intent.Type.AIM:
		actor.set_aim(plan.target_unit)
		outcome = "aimed"
	elif ability.target_pattern != null:
		var targets := pattern_targets(actor, plan.target_hex, ability)
		target_count = targets.size()
		for target: Node2D in targets:
			var hit: Dictionary = battle.effects.resolve(actor, target, ability.effects, plan.target_hex, "ENEMY_ABILITY")
			resolved.damage += int(hit.damage)
			resolved.healing += int(hit.healing)
			resolved.stress += int(hit.get("stress", 0))
	else:
		resolved = battle.effects.resolve(actor,actor if plan.is_movement() else plan.target_unit,ability.effects,plan.target_hex,"ENEMY_ABILITY")
	if actor.is_alive(): actor.ability_cooldowns[ability.ability_id] = ability.cooldown
	var facts := {"unit":battle._unit_data(actor),"ability":ability.ability_id,"ability_name":ability.ability_name,"damage":resolved.damage,"healing":resolved.healing,"stress":int(resolved.get("stress", 0)),"outcome":outcome,"target_count":target_count,"target":plan.aim_target_id if not plan.aim_target_id.is_empty() else (String(plan.target_unit.name) if is_instance_valid(plan.target_unit) else "")}
	if ability.ability_id == "hook" and is_instance_valid(plan.target_unit):
		facts["hazard"] = battle.grid.is_hazard(plan.target_unit.hex_coordinate)
	battle._emit_combat_event("ENEMY_ABILITY", facts)
	if new_archetype: _ability_attempt(actor, plan, outcome, facts)
	if ability.intent_type == Intent.Type.AIM: return "%s 瞄准%s，下一次行动将尝试狙击。" % [actor.display_name, plan.target_unit.display_name]
	if ability.effects.any(func(effect): return effect.effect_type == Effect.Type.ADD_STRESS):
		return "%s 使用%s，增加 %d 点压力；当前压力 %d/%d。" % [actor.display_name, ability.ability_name, int(resolved.get("stress", 0)), plan.target_unit.stress, plan.target_unit.max_stress]
	if resolved.get("effects", []).any(func(change): return change.get("reason", "") == "forced_move_immune"):
		return "%s 使用%s：目标推拉免疫，位移无效；伤害 %d / 治疗 %d。" % [actor.display_name, ability.ability_name, resolved.damage, resolved.healing]
	return "%s 使用%s，伤害 %d / 治疗 %d。" % [actor.display_name,ability.ability_name,resolved.damage,resolved.healing]

func _force_plan(actor: Node2D, target: Node2D, distance: int, pull: bool = false) -> Dictionary:
	if battle.effects.has_method("forced_move_plan"):
		return battle.effects.forced_move_plan(actor, target, distance, pull)
	var immune: bool = SpecialRules.forced_move_immune(target, Effect.Type.PULL if pull else Effect.Type.PUSH)
	var valid: bool = battle.effects.can_force(actor, target, distance, pull)
	return {"valid": valid, "will_move": valid, "destination": battle.effects.forced_destination(actor, target, distance, pull) if valid else target.hex_coordinate, "distance": distance if valid else 0, "immune": immune, "braced_consumed": false, "trait_reduction": 0}

func _force_valid(actor: Node2D, target: Node2D, distance: int, pull: bool = false) -> bool:
	return bool(_force_plan(actor, target, distance, pull).valid)

func _ability_attempt(actor: Node2D, plan: RefCounted, outcome: String, resolved: Dictionary = {}) -> void:
	var event := {"unit": battle._unit_data(actor), "ability": plan.ability.ability_id, "ability_name": plan.ability.ability_name, "outcome": outcome, "target": plan.aim_target_id if not plan.aim_target_id.is_empty() else (String(plan.target_unit.name) if is_instance_valid(plan.target_unit) else ""), "target_count": 0, "damage": 0, "healing": 0, "stress": 0, "hazard": false, "aim_target_id": plan.aim_target_id}
	event.merge(resolved, true)
	battle._emit_combat_event("ENEMY_ABILITY_ATTEMPT", event)

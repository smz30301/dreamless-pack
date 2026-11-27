extends RefCounted
## 不操作 UI，不刷新意图；控制器在整个行动结束后提交刷新。

const Effect = preload("res://combat/combat_effect_data.gd")
const Scaling = preload("res://combat/combat_scaling_calculator.gd")
const Traits = preload("res://traits/trait_resolver.gd")
const SpecialRules = preload("res://characters/special/special_rule_resolver.gd")
const TraitData = preload("res://traits/trait_data.gd")
const Skill = preload("res://skills/skill_data.gd")
const Conditions = preload("res://combat/combat_condition_resolver.gd")
const Condition = preload("res://combat/combat_condition_data.gd")
const StressState = preload("res://combat/stress_state.gd")
const ActionMemory = preload("res://combat/combat_action_memory.gd")
enum DamageKind { DIRECT, ENVIRONMENTAL }
const BattlefieldObject = preload("res://battlefields/battlefield_object.gd")
var battle: Node


static func effect_preview(source: Node2D, target: Node2D, effect: Resource, context: Dictionary = {}) -> Dictionary:
	var amount := Scaling.resolve_effect_amount(effect, source)
	var condition_target: Node2D = context.get("condition_target", target)
	if not Conditions.all_met(effect.conditions, source, condition_target, context):
		return {"base": effect.amount, "scaled_base": amount, "final": 0, "condition_met": false}
	if context.get("source_post_landing_dead", false):
		return {"base": effect.amount, "scaled_base": amount, "final": 0}
	if effect.effect_type in [Effect.Type.DAMAGE, Effect.Type.HEAL]:
		amount += int(context.get("arcane_bonus", 0))
	if effect.effect_type in [Effect.Type.DAMAGE, Effect.Type.HEAL, Effect.Type.REMOVE_STRESS]:
		amount += int(context.get("numeric_bonus", 0))
	if effect.effect_type == Effect.Type.REMOVE_STRESS and source.has_method("core_hit_perk"):
		if source != target and context.get("source_type") == "SKILL" and source.relic_calm and source.stress <= 2:
			amount += 1
	match effect.effect_type:
		Effect.Type.DAMAGE:
			var bonus := conditional_bonus(target, effect, context)
			var condition_bonus: int = effect.bonus_amount if not effect.bonus_conditions.is_empty() and Conditions.all_met(effect.bonus_conditions, source, condition_target, context) else 0
			bonus += condition_bonus
			var preview := damage_preview(source, target, amount + bonus, DamageKind.DIRECT, context)
			preview["scaled_base"] = amount
			preview["conditional_bonus"] = bonus
			preview["condition_bonus"] = condition_bonus
			return preview
		Effect.Type.HEAL:
			var p3: Variant = source.get_parent().get_meta("p3_runtime") if source.get_parent() != null and source.get_parent().has_meta("p3_runtime") else null
			if p3 != null and not context.get("p3_final", false):
				amount = roundi(amount * float(p3.rules.healing))
			var bonus := Traits.modifier(source, "heal_bonus", context)
			var state := state_of(target, context)
			var cap: int = target.core_healing_cap() if target.has_method("core_healing_cap") else int(state.max_hp)
			if target.has_method("core_accepts_support") and not target.core_accepts_support(source):
				cap = int(state.hp)
			return {"base": effect.amount, "scaled_base": amount, "trait_heal_bonus": bonus, "final": mini(amount + bonus, maxi(0, cap - int(state.hp)))}
		Effect.Type.ADD_STRESS:
			if target.has_method("preview_stress"):
				var preview: Dictionary = stress_preview(target, amount, context)
				preview["scaled_base"] = amount
				preview["final"] = preview.applied
				return preview
		Effect.Type.REMOVE_STRESS:
			if target.has_method("preview_remove_stress"):
				var state := state_of(target, context)
				var before: int = int(state.stress)
				var preview: Dictionary = {"before": before, "after": maxi(0, before - amount), "amount": amount, "applied": mini(before, amount), "panic": false}
				preview["scaled_base"] = amount
				preview["final"] = preview.applied
				return preview
	return {"base": effect.amount, "scaled_base": amount, "final": amount}


static func state_of(unit: Node2D, context: Dictionary = {}) -> Dictionary:
	var units: Dictionary = context.get("preview_state", {}).get("units", {})
	if is_instance_valid(unit) and units.has(String(unit.name)): return units[String(unit.name)]
	return Conditions.snapshot(unit)


static func stress_preview(target: Node2D, amount: int, context: Dictionary) -> Dictionary:
	if not context.has("preview_state"): return target.preview_stress(amount, context)
	var state := state_of(target, context)
	var raw: int = maxi(0, amount) if state.alive else 0
	var composure: int = mini(raw, int(floor(float(maxi(0, target.composure)) / 5.0)))
	var remaining: int = raw - composure
	var mental := StressState.new()
	mental.max_stress = target.max_stress
	mental.stress = int(state.stress)
	var panicked: bool = state.statuses.has("panicked")
	var reduction: int = mini(remaining, Traits.modifier(target, "stress_reduction", context)) if int(mental.preview_add(remaining, panicked).applied) > 0 else 0
	var final_amount: int = remaining - reduction
	var preview: Dictionary = mental.preview_add(final_amount, panicked)
	preview.merge({"raw_amount": raw, "composure_reduction": composure, "trait_reduction": reduction, "trait_triggered": reduction > 0})
	return preview


static func conditional_bonus(target: Node2D, effect: Resource, context: Dictionary = {}) -> int:
	if target is BattlefieldObject or not is_instance_valid(target): return 0
	var state := state_of(target, context)
	var has_condition: bool = not effect.bonus_status.is_empty() or effect.bonus_hp_ratio_max >= 0.0
	if not effect.bonus_status.is_empty() and not state.statuses.has(effect.bonus_status): return 0
	if effect.bonus_hp_ratio_max >= 0.0 and float(state.hp) > float(state.max_hp) * effect.bonus_hp_ratio_max: return 0
	return effect.bonus_amount if has_condition else 0


func _init(controller: Node) -> void:
	battle = controller


static func damage_preview(source: Node2D, target: Node2D, base: int, kind: DamageKind = DamageKind.DIRECT, context: Dictionary = {}) -> Dictionary:
	if kind == DamageKind.ENVIRONMENTAL:
		return {"base": base, "enraged": 0, "weak": 0, "vulnerable": 0, "cover": 0, "guard": 0, "guard_consumed": false, "final": maxi(0, base)}
	var source_state := state_of(source, context)
	var target_state := state_of(target, context)
	var grid := source.get_parent()
	var p3: Variant = grid.get_meta("p3_runtime") if grid != null and grid.has_meta("p3_runtime") else null
	if p3 != null and not context.get("p3_final", false):
		base = roundi(base * float(p3.rules.enemy_damage if source.enemy else p3.rules.legacy_damage))
	var enraged: int = 1 if source_state.statuses.has("enraged") else 0
	var after_weak := maxi(0, base + enraged - (1 if source_state.statuses.has("weak") else 0))
	var vulnerable: int = 1 if not target is BattlefieldObject and target_state.statuses.has("vulnerable") else 0
	var before_cover := after_weak + vulnerable
	var source_hex: Vector2i = context.get("source_hex", source_state.hex)
	var target_hex: Vector2i = target_state.hex
	var cover: int = 1 if not target is BattlefieldObject and grid.has_method("is_cover") and grid.is_cover(target_hex) and grid.hex_distance(source_hex,target_hex) >= 2 else 0
	var before_guard := maxi(0,before_cover - cover)
	var height: int = 0
	if grid.has_method("height_bonus") and source.has_method("core_hit_perk") and not target is BattlefieldObject:
		var source_type: String = context.get("source_type", "")
		if (source_type == "ATTACK" and grid.height_bonus(source_hex, target_hex, source.attack_range, "")) or (
				source_type == "SKILL" and grid.height_bonus(source_hex, target_hex, 0, context.get("skill_id", "")) and not String(context.get("skill_id", "")).is_empty()):
			height = int(grid.spatial_rules.damage_bonus)
	before_guard += height
	if grid.has_meta("prototype_layered"):before_guard+=grid.prototype_damage_bonus(source_hex,target_hex)
	var source_context := context.duplicate()
	source_context["target"] = target
	var trait_bonus := Traits.modifier(source, "damage_dealt_bonus", source_context)
	before_guard += trait_bonus
	var trait_reduction := mini(before_guard, Traits.modifier(target, "damage_taken_reduction", context))
	before_guard -= trait_reduction
	var guarded: bool = not target is BattlefieldObject and target_state.statuses.has("guard")
	var power := 0
	if guarded:
		power = int(target.core_guard_value()) if target.has_method("core_guard_value") else 2
	var strike: bool = source.has_method("core_hit_perk") and source.core_hit_perk(vulnerable > 0)
	var lone_bonus: int = int(source.get("lone") == true) if source.has_method("core_hit_perk") else 0
	before_guard += int(strike) + lone_bonus
	if p3 != null and target.has_method("core_guard_value"):
		before_guard = maxi(0, before_guard - int(p3.protect(target, context.get("p3_blast", false))))
	if grid != null and grid.has_meta("p4_ecology") and target.has_method("core_guard_value"):
		before_guard = maxi(0, before_guard - int(grid.get_meta("p4_ecology").protection(source, target)))
	return {"base": base, "enraged": enraged, "weak": base + enraged - after_weak, "vulnerable": vulnerable, "cover": mini(cover,before_cover), "trait_bonus": trait_bonus, "trait_reduction": trait_reduction, "guard": mini(power, before_guard), "guard_consumed": guarded, "core_strike": strike, "final": maxi(0, before_guard - power)}


static func action_context(source: Node2D, source_type: String, skill: Resource = null) -> Dictionary:
	var context := {"source_type": source_type, "trait_generated": source_type == "TRAIT", "source_snapshot": Conditions.snapshot(source), "target_snapshots": {}, "action_results": {}, "numeric_bonus": 0}
	if source.get_parent() != null:
		for unit: Node in source.get_parent().get_children():
			if unit is Node2D and unit.has_method("is_alive"):
				context.target_snapshots[String(unit.name)] = Conditions.snapshot(unit)
	if skill != null:
		context["skill_id"] = skill.id
		context["skill_family"] = int(skill.skill_family)
		if source_type == "SKILL":
			context["inspired_bonus"] = 1 if source.statuses.has("inspired") else 0
			context["relay_bonus"] = Traits.modifier(source, "active_numeric_bonus", context)
			context.numeric_bonus = int(context.inspired_bonus) + int(context.relay_bonus)
		if source_type == "SKILL" and skill.skill_family == Skill.SkillFamily.ARCANE:
			context["arcane_bonus"] = Traits.modifier(source, "arcane_bonus", context)
	return context


func finish_action(source: Node2D, context: Dictionary) -> void:
	if int(context.get("arcane_bonus", 0)) > 0 and context.get("arcane_applied", false):
		Traits.consume(source, battle)
	if not is_instance_valid(source) or not source.is_alive(): return
	if context.get("numeric_applied", false):
		if int(context.get("inspired_bonus", 0)) > 0:
			source.statuses.remove("inspired")
			battle._emit_combat_event("SYNERGY", {"metric": "inspired_consumed_count", "unit": battle._unit_data(source)})
		if int(context.get("relay_bonus", 0)) > 0: Traits.consume(source, battle)
	if context.get("source_type", "") == "SKILL" and source.get("action_memory") != null:
		source.action_memory.record_active_skill(int(context.get("skill_family", -1)))


func can_move(actor: Node2D, destination: Vector2i, steps: int, ignore_units: bool = false) -> bool:
	var blocked: Array[Vector2i] = []
	return is_instance_valid(actor) and actor.is_alive() and not actor.statuses.has("rooted") and battle.grid.get_reachable_costs(actor.hex_coordinate, steps, blocked, ignore_units).has(destination)


func forced_destination(source: Node2D, target: Node2D, distance: int, pull: bool = false) -> Vector2i:
	var delta: Vector2i = target.hex_coordinate - source.hex_coordinate
	var length: int = battle.grid.hex_distance(source.hex_coordinate, target.hex_coordinate)
	if length == 0:
		return target.hex_coordinate
	for direction: Vector2i in battle.grid.DIRECTIONS:
		if direction * length == delta:
			return target.hex_coordinate + direction * distance * (-1 if pull else 1)
	return target.hex_coordinate


func can_force(source: Node2D, target: Node2D, distance: int, pull: bool = false) -> bool:
	return forced_move_plan(source, target, distance, pull).will_move


func forced_move_plan(source: Node2D, target: Node2D, distance: int, pull: bool = false, context: Dictionary = {}) -> Dictionary:
	var target_state := state_of(target, context)
	var origin: Vector2i = target_state.hex
	var plan := {"valid": false, "will_move": false, "destination": origin, "distance": 0, "immune": false, "braced_consumed": false, "trait_reduction": 0, "reason": "blocked"}
	var spatial: bool = battle.grid.has_method("forced_step") and not battle.grid.spatial_rules.is_empty()
	if SpecialRules.forced_move_immune(target, Effect.Type.PULL if pull else Effect.Type.PUSH) or (
			spatial and target.has_method("core_hit_perk") and target.template_id in ["B01", "B02"]):
		plan.immune = true
		plan.reason = "forced_move_immune"
		return plan
	if target_state.statuses.has("rooted") or distance < 1: return plan
	var source_hex: Vector2i = context.get("forced_origin", state_of(source, context).hex)
	var length: int = battle.grid.hex_distance(source_hex, origin)
	if length == 0: return plan
	var direction := Vector2i.ZERO
	for candidate: Vector2i in battle.grid.DIRECTIONS:
		if candidate * length == origin - source_hex: direction = candidate * (-1 if pull else 1)
	if direction == Vector2i.ZERO: return plan
	# 减距只保护原本合法的推拉，不能消费在墙壁或占用阻挡的尝试上。
	var available := 0
	for step in range(1, distance + 1):
		var next := origin + direction * step
		if blocked_preview(next, context) or (spatial and not battle.grid.forced_step(next - direction, next)):
			if not spatial:
				return plan
			break
		available += 1
	if available == 0:
		return plan
	var remaining: int = available
	if spatial and target.has_meta("enemy_size") and int(target.get_meta("enemy_size")) >= 2:
		remaining = maxi(0, remaining - 1)
	if target_state.statuses.has("braced"):
		remaining = maxi(0, remaining - 1)
		plan.braced_consumed = true
	var trait_context := context.duplicate()
	trait_context["target"] = source
	plan.trait_reduction = mini(remaining, Traits.modifier(target, "forced_distance_reduction", trait_context))
	remaining -= int(plan.trait_reduction)
	plan.valid = true
	plan.distance = remaining
	plan.will_move = remaining > 0
	plan.destination = origin + direction * remaining
	plan.reason = "reduced" if remaining < distance else ""
	return plan


func blocked_preview(hex: Vector2i, context: Dictionary = {}) -> bool:
	if not battle.grid.cells.has(hex) or not battle.grid.cells[hex].walkable: return true
	if battle.grid.has_method("forced_step") and hex in battle.grid.submerged: return true
	var occupied: Dictionary = context.get("preview_state", {}).get("occupied", {})
	if bool(occupied.get(hex, battle.grid.is_occupied(hex))): return true
	var object: Node2D = battle.grid.get_object_at(hex)
	return object != null and bool(state_of(object, context).alive) and object.blocks_movement


func resolve(source: Node2D, target: Node2D, effects: Array, destination: Vector2i = Vector2i.ZERO, source_type: String = "", context: Dictionary = {}) -> Dictionary:
	var result := {"damage": 0, "healing": 0, "stress": 0, "stress_removed": 0, "stress_events": [], "panic_trigger_count": 0, "movement": {}, "effects": []}
	if not context.has("source_snapshot"): context.merge(action_context(source, source_type), false)
	# 同一次行动的条件读取初始压力，避免 ADD_STRESS 改变后续梦魇判断。
	var starting_stress: int = target.stress if is_instance_valid(target) and target.has_method("preview_stress") else 0
	context["source_type"] = source_type
	if source_type != "SKILL":
		context["numeric_bonus"] = 0
		context["arcane_bonus"] = 0
	for effect: Effect in effects:
		var affected: Node2D = source if effect.recipient == Effect.Recipient.SOURCE or effect.effect_type in [Effect.Type.MOVE_SELF, Effect.Type.MOVE_INTO_DEFEATED_TARGET] else target
		if not is_instance_valid(source) or not source.is_alive(): break
		if not is_instance_valid(affected) or not affected.is_alive(): continue
		var event := {"unit": battle._unit_data(source), "target": String(affected.name), "effect": int(effect.effect_type), "source_type": source_type, "success": true}
		if not Conditions.all_met(effect.conditions, source, target, context):
			continue
		context["condition_target"] = target
		if effect.min_starting_stress > starting_stress:
			event.success = false
			event["reason"] = "starting_stress_below_threshold"
			event["starting_stress"] = starting_stress
			result.effects.append(event.duplicate(true))
			battle._emit_combat_event("EFFECT", event)
			continue
		if effect.effect_type in [Effect.Type.DAMAGE, Effect.Type.HEAL, Effect.Type.REMOVE_STRESS]: context["numeric_applied"] = true
		match effect.effect_type:
			Effect.Type.DAMAGE:
				Traits.event(source, TraitData.TriggerType.BEFORE_DIRECT_DAMAGE_DEALT, source, affected, battle, context)
				Traits.event(affected, TraitData.TriggerType.BEFORE_DIRECT_DAMAGE_TAKEN, source, affected, battle, context)
				var damage := effect_preview(source, affected, effect, context)
				if int(context.get("arcane_bonus", 0)) > 0: context["arcane_applied"] = true
				if int(damage.get("trait_reduction", 0)) > 0: Traits.consume(affected, battle)
				if damage.guard_consumed:
					if affected.has_method("core_consume_guard"):
						affected.core_consume_guard()
					else:
						affected.statuses.remove("guard")
				if damage.get("core_strike", false):
					source.relic_damage_used = true
				var before: int = affected.hp
				affected.take_damage(damage.final)
				var action_result: Dictionary = context.action_results.get(String(affected.name), {})
				action_result["died"] = before > 0 and not affected.is_alive()
				action_result["origin_hex"] = affected.hex_coordinate
				context.action_results[String(affected.name)] = action_result
				result.damage += before - affected.hp
				event["damage_kind"] = DamageKind.DIRECT
				event.merge(damage)
				event["actual"] = before - affected.hp
				event["killed"] = action_result.died
				if int(damage.get("trait_bonus", 0)) > 0 and before > affected.hp: Traits.consume(source, battle)
				if before > affected.hp and not context.get("trait_generated", false):
					Traits.event(affected, TraitData.TriggerType.AFTER_DIRECT_DAMAGE_TAKEN, source, affected, battle, context)
					for owner: Node2D in battle.player_units:
						Traits.event(owner, TraitData.TriggerType.AFTER_ADJACENT_ALLY_DAMAGED, source, affected, battle, context)
			Effect.Type.HEAL:
				var before: int = affected.hp
				var healing := effect_preview(source, affected, effect, context)
				if int(context.get("arcane_bonus", 0)) > 0: context["arcane_applied"] = true
				affected.hp += int(healing.final)
				event.merge(healing)
				result.healing += affected.hp - before
				event["actual"] = affected.hp - before
				if affected.hp > before and affected.has_signal("healed"): affected.healed.emit(affected.hp - before)
				if int(healing.get("trait_heal_bonus", 0)) > 0 and affected.hp > before: Traits.consume(source, battle)
				if affected.hp > before: Traits.event(source, TraitData.TriggerType.AFTER_HEAL_DONE, source, affected, battle, context)
			Effect.Type.ADD_STRESS:
				Traits.event(affected, TraitData.TriggerType.BEFORE_STRESS_TAKEN, source, affected, battle, context)
				if affected.has_method("add_stress"):
					var mental: Dictionary = affected.add_stress(Scaling.resolve_effect_amount(effect, source), String(source.name), context)
					result.stress += int(mental.applied)
					result.panic_trigger_count += 1 if mental.panic else 0
					result.stress_events.append(mental.duplicate(true))
					event["stress"] = mental.duplicate(true)
					event["stress_before"] = mental.before
					event["stress_after"] = mental.after
					event["stress_amount"] = mental.amount
					event["stress_applied"] = mental.applied
					event["panic_triggered"] = mental.panic
				else:
					event.success = false
					event["reason"] = "target_has_no_stress"
			Effect.Type.APPLY_STATUS:
				if effect.status_id == "disrupted" and not battle.enemy_units.has(affected): continue
				if effect.status_id in ["guard", "braced", "enraged", "inspired"] and affected.has_method("core_accepts_support") and not affected.core_accepts_support(source):
					continue
				var change: String = affected.statuses.apply(effect.status_id, String(source.name), effect.status_duration, effect.timed_guard)
				if effect.status_id == "guard" and change != "blocked" and affected.has_method("core_guard_value"):
					affected.statuses.guard_power = 2 + int(context.get("guard_bonus", 0))
				event["status"] = effect.status_id
				event["change"] = change
				event.success = change != "blocked"
			Effect.Type.REMOVE_STATUS:
				event["status"] = effect.status_id
				event.success = affected.statuses.remove(effect.status_id)
			Effect.Type.REMOVE_STRESS:
				if affected.has_method("remove_stress"):
					var calm: Dictionary = affected.remove_stress(int(effect_preview(source, affected, effect, context).amount))
					result.stress_removed += int(calm.applied)
					event["actual"] = calm.applied
					event["stress_before"] = calm.before
					event["stress_after"] = calm.after
					event.success = int(calm.applied) > 0
					if event.success: Traits.event(source, TraitData.TriggerType.AFTER_STRESS_REMOVED, source, affected, battle, context)
				else:
					event.success = false
			Effect.Type.SWAP:
				var animator: Variant = battle.get("unit_animator")
				var swap_snapshot: Dictionary = animator.capture_swap(source, target) if animator != null else {}
				var source_hex: Vector2i = source.hex_coordinate
				var target_hex: Vector2i = target.hex_coordinate
				event.success = battle.grid.swap_occupied_units(source, target)
				if animator != null:
					animator.commit_swap(swap_snapshot, event.success)
				if event.success:
					if battle.has_method("record_move_feedback"):
						battle.record_move_feedback(source, source_hex, target_hex, [], false)
						battle.record_move_feedback(target, target_hex, source_hex, [], false)
					result.movement = {"unit": String(source.name), "to": source.hex_coordinate, "swapped_with": String(target.name)}
					resolve_landing(source, effect.effect_type)
					resolve_landing(target, effect.effect_type)
			Effect.Type.CREATE_OBJECT:
				var object: Node2D = battle.grid.add_temporary_object(destination, String(source.name), effect.object_type, effect.object_hp, effect.object_blocks_movement, effect.object_blocks_los, 0)
				event.success = object != null
				if event.success:
					object.destroyed.connect(battle._on_object_destroyed.bind(object))
					battle._emit_combat_event("SYNERGY", {"metric": "temporary_barrier_created", "unit": battle._unit_data(source), "hex": destination})
			Effect.Type.MOVE_INTO_DEFEATED_TARGET:
				var death: Dictionary = context.action_results.get(String(target.name), {})
				var goal: Vector2i = death.get("origin_hex", target.hex_coordinate)
				event.success = death.get("died", false) and can_move(source, goal, 1)
				if event.success:
					result.movement = {"unit": String(source.name), "from": source.hex_coordinate, "to": goal}
					var animator: Variant = battle.get("unit_animator")
					if animator != null:
						animator.capture_move(source, battle.grid.get_shortest_path(source.hex_coordinate, goal, 1), false, source_type == "SKILL")
					battle._move_actor(source, goal)
					source.action_memory.record_active_move(1)
					context.action_results[String(source.name)] = {"moved": true, "active_move_hexes": 1}
					resolve_landing(source, effect.effect_type)
			Effect.Type.MOVE_SELF, Effect.Type.MOVE_TARGET, Effect.Type.PUSH, Effect.Type.PULL:
				var forced: bool = effect.effect_type in [Effect.Type.PUSH, Effect.Type.PULL]
				var steps: int = effect.distance + (Traits.movement_bonus(source, source_type) if effect.effect_type == Effect.Type.MOVE_SELF else 0)
				var plan: Dictionary = forced_move_plan(source, affected, effect.distance, effect.effect_type == Effect.Type.PULL) if forced else {}
				var valid: bool = plan.valid if forced else can_move(affected, destination, steps, effect.ignore_units)
				if valid:
					if forced:
						if plan.braced_consumed: affected.statuses.remove("braced")
						if int(plan.trait_reduction) > 0: Traits.consume(affected, battle)
					var goal: Vector2i = plan.destination if forced else destination
					result.movement = {"unit": String(affected.name), "from": affected.hex_coordinate, "to": goal}
					if goal == affected.hex_coordinate:
						event["movement"] = result.movement.duplicate()
						event["reduced_distance"] = true
						result.effects.append(event.duplicate(true))
						battle._emit_combat_event("EFFECT", event)
						continue
					var blocked: Array[Vector2i] = []
					var costs: Dictionary = battle.grid.get_reachable_costs(affected.hex_coordinate, steps, blocked, effect.ignore_units) if not forced else {}
					var visual_path: Array[Vector2i] = []
					if forced and plan.has("path"):
						visual_path.assign(plan.path)
					elif forced:
						var direction: Vector2i = (goal - affected.hex_coordinate) / int(plan.distance)
						for step: int in range(1, int(plan.distance) + 1): visual_path.append(affected.hex_coordinate + direction * step)
					else:
						visual_path = battle.grid.get_shortest_path(affected.hex_coordinate, goal, steps, blocked, effect.ignore_units)
					var animator: Variant = battle.get("unit_animator")
					if animator != null:
						animator.capture_move(affected, visual_path, forced, source_type == "SKILL")
					if not forced and battle.has_method("consume_core_climb"):
						battle.consume_core_climb(affected, goal, steps)
					if battle.has_method("record_move_feedback"):
						battle._move_actor(affected, goal, visual_path, forced)
					else:
						battle._move_actor(affected, goal)
					if forced:
						affected.action_memory.record_forced_move(String(source.name))
					elif effect.effect_type == Effect.Type.MOVE_SELF and source_type in ["MOVE", "SKILL"]:
						var moved: int = int(costs.get(goal, 0))
						source.action_memory.record_active_move(moved)
						context.action_results[String(source.name)] = {"moved": true, "active_move_hexes": moved}
					if effect.effect_type == Effect.Type.MOVE_SELF and Traits.movement_bonus(source, source_type) > 0: Traits.consume(source, battle)
					if effect.effect_type == Effect.Type.MOVE_SELF and source_type in ["MOVE", "SKILL"]: Traits.event(source, TraitData.TriggerType.AFTER_ACTIVE_MOVE, source, affected, battle, context)
					if forced and plan.braced_consumed and battle.has_method("resolve_core_landing"):
						battle.resolve_core_landing(affected, effect.effect_type, true)
					else:
						resolve_landing(affected, effect.effect_type)
					event["movement"] = result.movement.duplicate()
				else:
					event.success = false
					if forced and SpecialRules.forced_move_immune(affected, effect.effect_type):
						event["reason"] = "forced_move_immune"
						SpecialRules.record_forced_move_immunity(affected, battle, effect.effect_type)
					else:
						event["reason"] = "rooted" if affected.statuses.has("rooted") else "blocked"
		result.effects.append(event.duplicate(true))
		battle._emit_combat_event("EFFECT", event)
		record_synergy_effect(source, effect, event, context)
		if context.get("require_movement_success", false) and effect.effect_type == Effect.Type.MOVE_SELF and not event.success:
			break
	return result


func record_synergy_effect(source: Node2D, effect: Effect, event: Dictionary, context: Dictionary) -> void:
	if not event.success: return
	var movement: Dictionary = event.get("movement", {})
	var moved: bool = not movement.is_empty() and movement.get("from", movement.get("to")) != movement.get("to")
	var positive: bool = int(event.get("actual", 0)) > 0
	var changed_status: bool = effect.effect_type == Effect.Type.APPLY_STATUS and event.get("change", "") in ["applied", "refreshed"]
	if changed_status or moved or effect.effect_type in [Effect.Type.SWAP, Effect.Type.CREATE_OBJECT] or (positive and effect.effect_type in [Effect.Type.HEAL, Effect.Type.REMOVE_STRESS]):
		record_synergy_metric(source, "synergy_setup_events", context)
	var payoff: bool = positive and (int(event.get("conditional_bonus", 0)) > 0 or int(event.get("vulnerable", 0)) > 0 or int(event.get("trait_bonus", 0)) > 0 or int(context.get("numeric_bonus", 0)) > 0)
	if (changed_status or moved) and not effect.conditions.is_empty(): payoff = true
	if payoff: record_synergy_metric(source, "synergy_payoff_events", context)
	if not payoff: return
	if effect.effect_type == Effect.Type.DAMAGE and int(event.get("condition_bonus", 0)) <= 0: return
	var conditions: Array = effect.bonus_conditions if effect.effect_type == Effect.Type.DAMAGE else effect.conditions
	for condition: Resource in conditions:
		if condition.negate: continue
		if condition.condition_type == Condition.ConditionType.TARGET_FORCED_MOVED_THIS_ROUND: record_synergy_metric(source, "forced_move_payoff_count", context)
		elif condition.condition_type == Condition.ConditionType.SOURCE_MOVED_AT_LEAST: record_synergy_metric(source, "move_payoff_count", context)
		elif condition.condition_type == Condition.ConditionType.SOURCE_HAS_STATUS and condition.status_id == "guard": record_synergy_metric(source, "guard_conversion_count", context)


func record_synergy_metric(source: Node2D, metric: String, context: Dictionary) -> void:
	if not context.has("synergy_recorded"): context["synergy_recorded"] = {}
	var key := String(source.name) + ":" + metric
	if context.synergy_recorded.has(key): return
	context.synergy_recorded[key] = true
	battle._emit_combat_event("SYNERGY", {"metric": metric, "unit": battle._unit_data(source)})


func preview_action(source: Node2D, targets: Array, effect_arrays: Array, destination: Vector2i, action: Dictionary) -> Dictionary:
	var context := action.duplicate(true)
	var units: Dictionary = {}
	var occupied: Dictionary = {}
	for unit: Node in battle.grid.get_children():
		if unit is Node2D and unit.has_method("is_alive"): units[String(unit.name)] = Conditions.snapshot(unit)
	for hex: Vector2i in battle.grid.cells: occupied[hex] = battle.grid.is_occupied(hex)
	context["preview_state"] = {"units": units, "occupied": occupied}
	context["preview_uses"] = {}
	var result := {"damage": 0, "healing": 0, "stress": 0, "stress_removed": 0, "events": [], "units": units}
	for index in targets.size():
		var target: Node2D = targets[index]
		var starting_stress: int = int(state_of(target, context).stress)
		context["condition_target"] = target
		for effect: Effect in effect_arrays[index]:
			var affected: Node2D = source if effect.recipient == Effect.Recipient.SOURCE or effect.effect_type in [Effect.Type.MOVE_SELF, Effect.Type.MOVE_INTO_DEFEATED_TARGET] else target
			if not bool(state_of(source, context).alive): break
			var state := state_of(affected, context)
			if not state.alive: continue
			if not Conditions.all_met(effect.conditions, source, target, context): continue
			if effect.min_starting_stress > starting_stress: continue
			if effect.effect_type in [Effect.Type.DAMAGE, Effect.Type.HEAL, Effect.Type.REMOVE_STRESS]: context["numeric_applied"] = true
			var event := {"unit": String(affected.name), "effect": int(effect.effect_type), "success": true}
			match effect.effect_type:
				Effect.Type.DAMAGE, Effect.Type.HEAL, Effect.Type.REMOVE_STRESS:
					var value := effect_preview(source, affected, effect, context)
					var actual: int = int(value.final)
					if effect.effect_type == Effect.Type.DAMAGE:
						actual = mini(int(state.hp), actual)
						state.hp -= actual
						state.alive = int(state.hp) > 0
						if value.guard_consumed: state.statuses.erase("guard")
						if not state.alive: clear_dead_preview_state(state, context)
						var action_result: Dictionary = context.action_results.get(String(affected.name), {})
						action_result.merge({"died": not state.alive, "origin_hex": state.hex}, true)
						context.action_results[String(affected.name)] = action_result
						result.damage += actual
						if (int(value.get("trait_bonus", 0)) > 0 and actual > 0): context.preview_uses[source.get_instance_id()] = true
						if int(value.get("trait_reduction", 0)) > 0: context.preview_uses[affected.get_instance_id()] = true
						if actual > 0 and not context.get("trait_generated", false):
							Traits.preview_event(affected, TraitData.TriggerType.AFTER_DIRECT_DAMAGE_TAKEN, affected, battle, context)
							for owner: Node2D in battle.player_units:
								Traits.preview_event(owner, TraitData.TriggerType.AFTER_ADJACENT_ALLY_DAMAGED, affected, battle, context)
					elif effect.effect_type == Effect.Type.HEAL:
						state.hp += actual
						result.healing += actual
						if int(value.get("trait_heal_bonus", 0)) > 0 and actual > 0: context.preview_uses[source.get_instance_id()] = true
						if actual > 0: Traits.preview_event(source, TraitData.TriggerType.AFTER_HEAL_DONE, affected, battle, context)
					else:
						state.stress -= actual
						event["stress_before"] = value.before
						event["stress_after"] = state.stress
						result.stress_removed += actual
						if actual > 0: Traits.preview_event(source, TraitData.TriggerType.AFTER_STRESS_REMOVED, affected, battle, context)
					event["actual"] = actual
					result.events.append(event)
				Effect.Type.ADD_STRESS:
					var mental: Dictionary = stress_preview(affected, Scaling.resolve_effect_amount(effect, source), context)
					state.stress = int(mental.after)
					if mental.panic and not state.statuses.has("panicked"): state.statuses.append("panicked")
					result.stress += int(mental.applied)
					if mental.trait_triggered: context.preview_uses[affected.get_instance_id()] = true
					event["actual"] = int(mental.applied)
					event["stress_before"] = mental.before
					event["stress_after"] = mental.after
					event["panic"] = mental.panic
					result.events.append(event)
				Effect.Type.APPLY_STATUS:
					if effect.status_id == "disrupted" and not battle.enemy_units.has(affected): continue
					if effect.status_id in ["guard", "panicked", "braced", "inspired", "disrupted"] and state.statuses.has(effect.status_id):
						event.success = false
						result.events.append(event)
						continue
					if not state.statuses.has(effect.status_id): state.statuses.append(effect.status_id)
					event["status"] = effect.status_id
					result.events.append(event)
				Effect.Type.REMOVE_STATUS:
					state.statuses.erase(effect.status_id)
				Effect.Type.SWAP:
					var other := state_of(source, context)
					if source == affected or other.statuses.has("rooted") or state.statuses.has("rooted"):
						event.success = false
						result.events.append(event)
						continue
					var origin: Vector2i = other.hex
					other.hex = state.hex
					state.hex = origin
					preview_landing(source, other, context, result)
					preview_landing(affected, state, context, result)
					var source_event := event.duplicate()
					source_event["unit"] = String(source.name)
					source_event["destination"] = other.hex
					result.events.append(source_event)
					event["destination"] = state.hex
					result.events.append(event)
				Effect.Type.MOVE_SELF, Effect.Type.MOVE_TARGET, Effect.Type.MOVE_INTO_DEFEATED_TARGET, Effect.Type.PUSH, Effect.Type.PULL:
					var goal: Vector2i = destination
					var forced: bool = effect.effect_type in [Effect.Type.PUSH, Effect.Type.PULL]
					var move_bonus: int = Traits.movement_bonus(source, String(context.get("source_type", "")), context) if effect.effect_type == Effect.Type.MOVE_SELF else 0
					var steps: int = effect.distance + move_bonus
					var moved: int = 0
					if forced:
						var plan := forced_move_plan(source, affected, effect.distance, effect.effect_type == Effect.Type.PULL, context)
						event.success = plan.valid
						goal = plan.destination
						if plan.braced_consumed: state.statuses.erase("braced")
						if int(plan.trait_reduction) > 0: context.preview_uses[affected.get_instance_id()] = true
					else:
						if effect.effect_type == Effect.Type.MOVE_INTO_DEFEATED_TARGET:
							goal = context.action_results.get(String(target.name), {}).get("origin_hex", target.hex_coordinate)
							steps = 1
						var object_alive: Dictionary = {}
						for hex: Vector2i in battle.grid.objects: object_alive[hex] = state_of(battle.grid.objects[hex], context).alive
						var blocked: Array[Vector2i] = []
						var costs: Dictionary = battle.grid.get_reachable_costs(state.hex, steps, blocked, effect.ignore_units, occupied, object_alive)
						event.success = not state.statuses.has("rooted") and costs.has(goal)
						moved = int(costs.get(goal, 0))
					if event.success and goal != state.hex:
						occupied[state.hex] = false
						occupied[goal] = true
						state.hex = goal
						if forced:
							state.memory["forced_move_events_this_round"] = int(state.memory.get("forced_move_events_this_round", 0)) + 1
							var source_ids: Array = state.memory.get("forced_move_source_ids_this_round", []).duplicate()
							source_ids.append(String(source.name))
							state.memory["forced_move_source_ids_this_round"] = source_ids
						elif effect.effect_type == Effect.Type.MOVE_INTO_DEFEATED_TARGET or (effect.effect_type == Effect.Type.MOVE_SELF and context.get("source_type", "") in ["MOVE", "SKILL"]):
							state.memory["active_move_hexes_this_turn"] = int(state.memory.get("active_move_hexes_this_turn", 0)) + moved
							context.action_results[String(affected.name)] = {"moved": true, "active_move_hexes": moved}
						if move_bonus > 0: context.preview_uses[source.get_instance_id()] = true
						if effect.effect_type == Effect.Type.MOVE_SELF and context.get("source_type", "") in ["MOVE", "SKILL"]: Traits.preview_event(source, TraitData.TriggerType.AFTER_ACTIVE_MOVE, affected, battle, context)
						preview_landing(affected, state, context, result)
						event["destination"] = goal
					result.events.append(event)
					if context.get("require_movement_success", false) and effect.effect_type == Effect.Type.MOVE_SELF and not event.success: break
				Effect.Type.CREATE_OBJECT:
					event["object"] = effect.object_type
					event["destination"] = destination
					result.events.append(event)
	var source_state := state_of(source, context)
	if source_state.alive and context.get("source_type", "") == "SKILL":
		if context.get("numeric_applied", false):
			if int(context.get("inspired_bonus", 0)) > 0: source_state.statuses.erase("inspired")
			if int(context.get("relay_bonus", 0)) > 0: context.preview_uses[source.get_instance_id()] = true
		source_state.memory["used_active_skill_this_turn"] = true
		source_state.memory["last_active_skill_family"] = int(context.get("skill_family", -1))
	return result


func clear_dead_preview_state(state: Dictionary, context: Dictionary) -> void:
	context.preview_state.occupied[state.hex] = false
	if state.team != "OBJECT":
		state.statuses.clear()
		state.memory = ActionMemory.new().snapshot()


func preview_landing(unit: Node2D, state: Dictionary, context: Dictionary, result: Dictionary) -> void:
	var landing := landing_preview(unit, state.hex)
	var amount: int = mini(int(state.hp), int(landing.final))
	if amount == 0: return
	state.hp -= amount
	state.alive = int(state.hp) > 0
	if not state.alive: clear_dead_preview_state(state, context)
	result.events.append({"unit": String(unit.name), "environment_damage": amount, "lethal": not state.alive})


static func landing_preview(actor: Node2D, coordinate: Vector2i) -> Dictionary:
	var grid: Node = actor.get_parent()
	var amount: int = grid.cells[coordinate].terrain.hazard_damage if grid.is_hazard(coordinate) else 0
	var damage := damage_preview(actor, actor, amount, DamageKind.ENVIRONMENTAL)
	return {"final": int(damage.final), "damage": mini(actor.hp, int(damage.final)), "lethal": actor.hp <= int(damage.final)}


func resolve_landing(actor: Node2D, movement_type: int) -> void:
	if battle.has_method("resolve_core_landing"):
		battle.resolve_core_landing(actor, movement_type)
		return
	if battle.enemy_actions != null: battle.enemy_actions.ecology.on_landing(actor)
	if not actor.is_alive() or not battle.grid.is_hazard(actor.hex_coordinate):
		return
	var preview := landing_preview(actor, actor.hex_coordinate)
	var before: int = actor.hp
	actor.take_damage(preview.final)
	battle._emit_combat_event("HAZARD", {"unit": battle._unit_data(actor), "hex": actor.hex_coordinate, "damage": before - actor.hp, "damage_kind": DamageKind.ENVIRONMENTAL, "movement_type": movement_type, "lethal": not actor.is_alive()})

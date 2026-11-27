extends RefCounted
## 预览只读取可用性；实际成功结算后才提交 Runtime 消耗。

const TraitData = preload("res://traits/trait_data.gd")
const TraitRuntime = preload("res://traits/trait_runtime.gd")
const BattlefieldObject = preload("res://battlefields/battlefield_object.gd")
const SpecialRules = preload("res://characters/special/special_rule_resolver.gd")
const Conditions = preload("res://combat/combat_condition_resolver.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Scaling = preload("res://combat/combat_scaling_calculator.gd")
const StatusState = preload("res://combat/status_state.gd")


static func get_trait(actor: Node2D) -> Resource:
	return actor.get_trait() if is_instance_valid(actor) and actor.has_method("get_trait") else null


static func ready(actor: Node2D, context: Dictionary = {}) -> bool:
	if context.get("trait_generated", false) or not is_instance_valid(actor) or not actor.is_alive():
		return false
	var trait_definition: Resource = get_trait(actor)
	var runtime: TraitRuntime = _runtime(actor)
	if trait_definition == null or runtime == null:
		return false
	if trait_definition.once_scope == TraitData.OnceScope.NONE:
		return true
	var simulated: Dictionary = context.get("preview_uses", {})
	return not bool(simulated.get(actor.get_instance_id(), runtime.used))


static func modifier(actor: Node2D, key: String, context: Dictionary = {}) -> int:
	if not ready(actor, context):
		return 0
	var trait_definition: Resource = get_trait(actor)
	if not trait_definition.modifier_data.has(key):
		return 0
	var target: Node2D = context.get("target") as Node2D
	if not conditions_met(trait_definition, actor, target, context): return 0
	var required_status: String = trait_definition.modifier_data.get("target_status", "")
	if not required_status.is_empty():
		if not is_instance_valid(target) or target.get("statuses") == null or not _unit_state(target, context).get("statuses", []).has(required_status):
			return 0
	if trait_definition.modifier_data.get("target_enemy_only", false):
		if not is_instance_valid(target) or target.has_method("get_trait") or target is BattlefieldObject:
			return 0
	if trait_definition.modifier_data.has("target_hp_ratio_max"):
		var target_state := _unit_state(target, context)
		if not is_instance_valid(target) or int(target_state.get("max_hp", 0)) <= 0 or float(target_state.get("hp", 0)) > float(target_state.max_hp) * float(trait_definition.modifier_data.target_hp_ratio_max):
			return 0
	return int(trait_definition.modifier_data[key])


static func consume(actor: Node2D, battle: Node = null) -> bool:
	if not ready(actor):
		return false
	var trait_definition: Resource = get_trait(actor)
	var runtime: TraitRuntime = _runtime(actor)
	if trait_definition.once_scope != TraitData.OnceScope.NONE:
		runtime.used = true
	runtime.trigger_count += 1
	if is_instance_valid(battle) and battle.has_method("_emit_combat_event"):
		battle._emit_combat_event("TRAIT", {"unit": battle._unit_data(actor), "trait": trait_definition.trait_id,
			"trait_name": trait_definition.display_name, "trigger": int(trait_definition.trigger_type),
			"once_scope": int(trait_definition.once_scope), "trigger_count": runtime.trigger_count})
	SpecialRules.record_trait_reference(actor, battle, trait_definition.trait_id)
	return true


static func reset_round(actor: Node2D) -> void:
	var trait_definition: Resource = get_trait(actor)
	var runtime: TraitRuntime = _runtime(actor)
	if trait_definition != null and runtime != null and trait_definition.once_scope == TraitData.OnceScope.PER_ROUND:
		runtime.reset_scope()


static func reset_own_turn(actor: Node2D) -> void:
	var trait_definition: Resource = get_trait(actor)
	var runtime: TraitRuntime = _runtime(actor)
	if trait_definition != null and runtime != null and trait_definition.once_scope == TraitData.OnceScope.PER_OWN_TURN:
		runtime.reset_scope()


static func event(owner: Node2D, trigger: int, _source: Node2D, target: Node2D, battle: Node, context: Dictionary = {}) -> bool:
	if not ready(owner, context) or not is_instance_valid(battle):
		return false
	var trait_definition: Resource = get_trait(owner)
	if int(trait_definition.trigger_type) != trigger:
		return false
	if not conditions_met(trait_definition, owner, target, context): return false
	var affected: Node2D = owner if trigger == TraitData.TriggerType.TURN_START else target
	if trait_definition.modifier_data.get("affect_owner", false): affected = owner
	if not is_instance_valid(affected) or not affected.is_alive() or affected.get("statuses") == null or trait_definition.effects.is_empty():
		return false
	if trait_definition.modifier_data.has("hp_ratio_max") and float(owner.hp) > float(owner.max_hp) * float(trait_definition.modifier_data.hp_ratio_max):
		return false
	if trait_definition.modifier_data.get("require_no_guard", false) and affected.statuses.has("guard"):
		return false
	if trait_definition.modifier_data.get("adjacent_ally", false):
		if affected == owner or not battle.player_units.any(func(player: Node2D) -> bool: return player == affected) or not battle.player_units.any(func(player: Node2D) -> bool: return player == owner):
			return false
		if battle.grid.hex_distance(owner.hex_coordinate, affected.hex_coordinate) != 1:
			return false
	var generated_context: Dictionary = context.duplicate()
	generated_context["trait_generated"] = true
	var resolved: Dictionary = battle.effects.resolve(owner, affected, trait_definition.effects, Vector2i.ZERO, "TRAIT", generated_context)
	var applied: bool = resolved.effects.any(func(change: Dictionary) -> bool: return change.get("success", false))
	return consume(owner, battle) if applied or trait_definition.modifier_data.get("consume_when_triggered", false) else false


static func conditions_met(definition: Resource, owner: Node2D, target: Node2D, context: Dictionary) -> bool:
	if not definition.source_types.is_empty() and not definition.source_types.has(String(context.get("source_type", ""))): return false
	if not Conditions.all_met(definition.conditions, owner, target, context): return false
	if not definition.any_conditions.is_empty() and not definition.any_conditions.any(func(condition): return Conditions.evaluate(condition, owner, target, context)): return false
	return true


static func preview_event(owner: Node2D, trigger: int, target: Node2D, battle: Node, context: Dictionary) -> void:
	if not context.has("preview_state") or not ready(owner, context) or not is_instance_valid(battle):
		return
	var definition: Resource = get_trait(owner)
	if int(definition.trigger_type) != trigger or not conditions_met(definition, owner, target, context):
		return
	var owner_state := _shadow_state(owner, context)
	if not bool(owner_state.get("alive", false)):
		return
	var affected: Node2D = owner if trigger == TraitData.TriggerType.TURN_START or definition.modifier_data.get("affect_owner", false) else target
	if not is_instance_valid(affected) or affected.get("statuses") == null or definition.effects.is_empty():
		return
	var state := _shadow_state(affected, context)
	if not bool(state.get("alive", false)):
		return
	if definition.modifier_data.has("hp_ratio_max") and float(owner_state.hp) > float(owner_state.max_hp) * float(definition.modifier_data.hp_ratio_max):
		return
	if definition.modifier_data.get("require_no_guard", false) and state.statuses.has("guard"):
		return
	if definition.modifier_data.get("adjacent_ally", false):
		if affected == owner or not battle.player_units.has(affected) or not battle.player_units.has(owner) or battle.grid.hex_distance(owner_state.hex, state.hex) != 1:
			return
	var generated_context := context.duplicate()
	generated_context["trait_generated"] = true
	generated_context["source_type"] = "TRAIT"
	generated_context["numeric_bonus"] = 0
	generated_context["arcane_bonus"] = 0
	var starting_stress: int = int(state.get("stress", 0))
	var applied: bool = false
	for effect: Effect in definition.effects:
		if not Conditions.all_met(effect.conditions, owner, affected, generated_context) or effect.min_starting_stress > starting_stress:
			continue
		var recipient: Node2D = owner if effect.recipient == Effect.Recipient.SOURCE else affected
		var recipient_state := _shadow_state(recipient, context)
		if not bool(recipient_state.get("alive", false)):
			continue
		var amount: int = maxi(0, Scaling.resolve_effect_amount(effect, owner))
		match effect.effect_type:
			Effect.Type.APPLY_STATUS:
				if not StatusState.DEFINITIONS.has(effect.status_id) or (effect.status_id == "disrupted" and not battle.enemy_units.has(recipient)):
					continue
				var ids: Array = recipient_state.statuses
				if effect.status_id in ["guard", "panicked", "braced", "inspired", "disrupted"] and ids.has(effect.status_id):
					continue
				if not ids.has(effect.status_id): ids.append(effect.status_id)
				applied = true
			Effect.Type.HEAL:
				var healing: int = mini(amount, maxi(0, int(recipient_state.max_hp) - int(recipient_state.hp)))
				recipient_state.hp = int(recipient_state.hp) + healing
				applied = true
			Effect.Type.REMOVE_STRESS:
				if not recipient.has_method("remove_stress"):
					continue
				var removed: int = mini(amount, maxi(0, int(recipient_state.stress)))
				recipient_state.stress = int(recipient_state.stress) - removed
				applied = applied or removed > 0
	if (applied or definition.modifier_data.get("consume_when_triggered", false)) and definition.once_scope != TraitData.OnceScope.NONE:
		if not context.has("preview_uses"): context["preview_uses"] = {}
		context.preview_uses[owner.get_instance_id()] = true


static func _unit_state(unit: Node2D, context: Dictionary) -> Dictionary:
	var state := Conditions.snapshot(unit)
	var units: Dictionary = context.get("preview_state", {}).get("units", {})
	if is_instance_valid(unit) and units.has(String(unit.name)):
		state.merge(units[String(unit.name)], true)
	return state


static func _shadow_state(unit: Node2D, context: Dictionary) -> Dictionary:
	var units: Dictionary = context.preview_state.get("units", {})
	var id := String(unit.name)
	if not units.has(id):
		units[id] = Conditions.snapshot(unit)
	context.preview_state["units"] = units
	return units[id]


static func movement_bonus(actor: Node2D, source_type: String, context: Dictionary = {}) -> int:
	return modifier(actor, "move_bonus", context) if source_type in ["MOVE", "SKILL"] else 0


static func _runtime(actor: Node2D) -> TraitRuntime:
	return actor.get("trait_runtime") as TraitRuntime if is_instance_valid(actor) else null

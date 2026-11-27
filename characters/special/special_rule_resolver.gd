extends RefCounted
## 特殊规则读取共享配置，实际执行写入单位 Runtime；预览保持只读。

const CharacterData = preload("res://characters/character_data.gd")
const ProfileData = preload("res://characters/special/special_character_profile_data.gd")
const RuleData = preload("res://characters/special/special_rule_data.gd")
const RuleCatalog = preload("res://characters/special/special_rule_catalog.gd")
const RuleRuntime = preload("res://characters/special/special_rule_runtime.gd")
const Effect = preload("res://combat/combat_effect_data.gd")


static func validate_character(definition: Resource) -> String:
	if not definition is CharacterData:
		return "角色定义必须是 CharacterData。"
	var configured := definition as CharacterData
	if configured.default_loadout == null:
		return "角色必须提供默认配置。"
	if configured.character_kind != CharacterData.CharacterKind.SPECIAL:
		return configured.default_loadout.validate(configured.character_kind)
	if not configured.special_profile is ProfileData:
		return "特殊角色必须提供固定 Profile。"
	var profile := configured.special_profile as ProfileData
	var error := profile.validate()
	if not error.is_empty():
		return error
	if profile.special_id != configured.character_id:
		return "特殊 Profile ID 必须与角色 ID 一致。"
	if configured.stats == null:
		return "特殊角色必须提供固定属性。"
	if configured.stats.max_hp < 1 or configured.max_ap < 1 or configured.move_range < 0 or configured.attack_range < 1 or configured.attack_ap_cost < 1:
		return "特殊角色的生命、行动点或行动范围无效。"
	for field: String in ["attack_power", "agility", "spell_power", "composure"]:
		if int(configured.stats.get(field)) < 0: return "特殊角色属性不能为负：" + field
	var rules: Array = []
	for id: String in profile.special_rule_ids + profile.liability_ids:
		var rule := RuleCatalog.get_rule(id)
		if rule == null:
			return "未知特殊规则：" + id
		rules.append(rule)
	error = profile.validate_rules(rules)
	if not error.is_empty():
		return error
	error = configured.default_loadout.validate(configured.character_kind, profile)
	if not error.is_empty():
		return error
	for rule: RuleData in rules:
		if rule.rule_type == RuleData.RuleType.TRAIT_REFERENCE and str(rule.parameters.trait_id) != profile.fixed_trait_id:
			return "特质引用规则必须与固定特质一致：" + rule.rule_id
		if rule.rule_type == RuleData.RuleType.FIXED_STAT_LIABILITY:
			if rule.parameters.has("move_range") and int(rule.parameters.move_range) != configured.move_range:
				return "固定移动负面必须与角色属性一致：" + rule.rule_id
			if rule.parameters.has("agility") and int(rule.parameters.agility) != configured.stats.agility:
				return "固定敏捷负面必须与角色属性一致：" + rule.rule_id
	return ""


static func forced_move_immune(actor: Node2D, effect_type: int) -> bool:
	if effect_type not in [Effect.Type.PUSH, Effect.Type.PULL]:
		return false
	var profile := _profile(actor)
	if profile == null:
		return false
	var key := "immune_push" if effect_type == Effect.Type.PUSH else "immune_pull"
	for id: String in profile.special_rule_ids:
		var rule := RuleCatalog.get_rule(id)
		if rule != null and rule.rule_type == RuleData.RuleType.FORCED_MOVE_IMMUNITY and rule.polarity == RuleData.Polarity.BENEFIT and rule.scope == RuleData.Scope.BATTLE and bool(rule.parameters.get(key, false)):
			return true
	return false


static func record_forced_move_immunity(actor: Node2D, battle: Node, effect_type: int) -> void:
	if not forced_move_immune(actor, effect_type):
		return
	var rule := find_rule(actor, RuleData.RuleType.FORCED_MOVE_IMMUNITY) as RuleData
	if rule != null:
		_record_metric(actor, battle, rule, "forced_move_immunity_count")
		_record_metric(actor, battle, rule, "special_rule_trigger_count")


static func record_trait_reference(actor: Node2D, battle: Node, trait_id: String) -> void:
	var rule := find_rule(actor, RuleData.RuleType.TRAIT_REFERENCE) as RuleData
	if rule != null and str(rule.parameters.get("trait_id", "")) == trait_id:
		_record_metric(actor, battle, rule, "special_rule_trigger_count")


static func get_rule_metadata(actor: Node2D) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var profile := _profile(actor)
	if profile == null:
		return result
	for id: String in profile.special_rule_ids + profile.liability_ids:
		var rule := RuleCatalog.get_rule(id)
		if rule != null:
			result.append({"id": rule.rule_id, "name": rule.display_name, "description": rule.description,
				"polarity": int(rule.polarity), "scope": int(rule.scope), "type": int(rule.rule_type),
				"parameters": rule.parameters.duplicate(true)})
	return result


static func find_rule(actor: Node2D, type: int) -> Resource:
	var profile := _profile(actor)
	if profile == null:
		return null
	for id: String in profile.special_rule_ids + profile.liability_ids:
		var rule := RuleCatalog.get_rule(id)
		if rule != null and rule.scope == RuleData.Scope.BATTLE and int(rule.rule_type) == type:
			return rule
	return null


static func sync_predatory_state(actor: Node2D, battle: Node = null) -> void:
	var rule := find_rule(actor, RuleData.RuleType.STRESS_PREDATORY_RISK) as RuleData
	var runtime := _runtime(actor)
	if rule == null or runtime == null or not actor.is_alive():
		return
	var controller := _controller(actor, battle)
	var previous_state: int = int(runtime.predatory_state)
	var previously_armed := runtime.frenzy_armed
	var at_risk: bool = actor.stress >= int(rule.parameters.stress_threshold)
	if at_risk:
		if not runtime.initialized_risk:
			runtime.initialized_risk = true
			_record_metric(actor, controller, rule, "predatory_risk_count")
		if runtime.predatory_state != RuleRuntime.PredatoryState.FRENZY_RESOLUTION:
			runtime.predatory_state = RuleRuntime.PredatoryState.ARMED if runtime.frenzy_armed else RuleRuntime.PredatoryState.AT_RISK
	else:
		if runtime.frenzy_armed:
			_record_metric(actor, controller, rule, "frenzy_cancelled_by_stress_recovery")
		runtime.frenzy_armed = false
		runtime.initialized_risk = false
		if runtime.predatory_state != RuleRuntime.PredatoryState.FRENZY_RESOLUTION:
			runtime.predatory_state = RuleRuntime.PredatoryState.SAFE
	if (previous_state != int(runtime.predatory_state) or previously_armed != runtime.frenzy_armed) and is_instance_valid(controller) and controller.has_method("_request_battlefield_refresh"):
		controller._request_battlefield_refresh()


static func on_own_turn_end(actor: Node2D, battle: Node) -> void:
	sync_predatory_state(actor, battle)
	var rule := find_rule(actor, RuleData.RuleType.STRESS_PREDATORY_RISK) as RuleData
	var runtime := _runtime(actor)
	if rule == null or runtime == null or not actor.is_alive() or actor.stress < int(rule.parameters.stress_threshold):
		return
	if not runtime.frenzy_armed:
		runtime.frenzy_armed = true
		runtime.predatory_state = RuleRuntime.PredatoryState.ARMED
		_record_metric(actor, battle, rule, "predatory_armed_count")


static func on_own_turn_start(actor: Node2D, battle: Node) -> Dictionary:
	var result := {"damage": 0, "target_id": "", "killed": false, "attempted": false, "stress_removed": 0, "message": ""}
	sync_predatory_state(actor, battle)
	var rule := find_rule(actor, RuleData.RuleType.STRESS_PREDATORY_RISK) as RuleData
	var runtime := _runtime(actor)
	if rule == null or runtime == null or not actor.is_alive() or not runtime.frenzy_armed or not is_instance_valid(battle):
		return result
	var target := _predatory_target(actor, battle)
	runtime.frenzy_armed = false
	runtime.predatory_state = RuleRuntime.PredatoryState.FRENZY_RESOLUTION
	if target == null:
		result.message = "血猎犬失控，但附近没有队友。"
		if battle.has_method("_log_event"):
			battle._log_event("LIABILITY", result.message)
		_restore_predatory_state(actor, runtime, rule)
		_emit_predatory_strike(actor, battle, rule, result)
		return result
	result.attempted = true
	result.target_id = String(target.name)
	var resolved: Dictionary = battle.effects.resolve(actor, target, [Effect.make(Effect.Type.DAMAGE, actor.attack_damage)], Vector2i.ZERO, "LIABILITY_PREDATORY")
	result.damage = int(resolved.damage)
	result.killed = not target.is_alive()
	_record_metric(actor, battle, rule, "predatory_strike_count")
	_record_metric(actor, battle, rule, "special_rule_trigger_count")
	if result.damage > 0:
		_record_metric(actor, battle, rule, "predatory_friendly_damage", int(result.damage))
	if result.killed:
		_record_metric(actor, battle, rule, "predatory_friendly_kill")
	var recovery: Dictionary = battle.effects.resolve(actor, actor, [Effect.make(Effect.Type.REMOVE_STRESS, 2)], Vector2i.ZERO, "LIABILITY_PREDATORY")
	result.stress_removed = int(recovery.stress_removed)
	result.message = "%s 捕食失控，攻击 %s，造成 %d 伤害。" % [actor.display_name, target.display_name, result.damage]
	if battle.has_method("_log_event"):
		battle._log_event("LIABILITY", result.message)
	_restore_predatory_state(actor, runtime, rule)
	_emit_predatory_strike(actor, battle, rule, result)
	return result


static func predatory_preview(actor: Node2D, battle: Node) -> Dictionary:
	var result := {"state": RuleRuntime.PredatoryState.SAFE, "armed": false, "target_id": "", "target_name": "", "expected_damage": 0}
	var rule := find_rule(actor, RuleData.RuleType.STRESS_PREDATORY_RISK) as RuleData
	var runtime := _runtime(actor)
	if rule == null or runtime == null or not actor.is_alive():
		return result
	var at_risk: bool = actor.stress >= int(rule.parameters.stress_threshold)
	result.armed = runtime.frenzy_armed and at_risk
	result.state = RuleRuntime.PredatoryState.ARMED if result.armed else (RuleRuntime.PredatoryState.AT_RISK if at_risk else RuleRuntime.PredatoryState.SAFE)
	if not at_risk:
		return result
	var target := _predatory_target(actor, battle)
	if target != null:
		result.target_id = String(target.name)
		result.target_name = target.display_name
		var preview: Dictionary = battle.effects.effect_preview(actor, target, Effect.make(Effect.Type.DAMAGE, actor.attack_damage), {"source_type": "LIABILITY_PREDATORY"})
		result.expected_damage = mini(target.hp, int(preview.final))
	return result


static func _predatory_target(actor: Node2D, battle: Node) -> Node2D:
	if not is_instance_valid(actor) or not is_instance_valid(battle) or not is_instance_valid(battle.get("grid")):
		return null
	var friends: Array = battle.get("player_units")
	if not friends.has(actor):
		return null
	var candidates: Array[Node2D] = []
	for friend: Node2D in friends:
		if is_instance_valid(friend) and friend != actor and friend.is_alive() and battle.grid.hex_distance(actor.hex_coordinate, friend.hex_coordinate) == 1:
			candidates.append(friend)
	candidates.sort_custom(func(a: Node2D, b: Node2D) -> bool:
		var left: int = a.hp * b.max_hp
		var right: int = b.hp * a.max_hp
		if left != right:
			return left < right
		if a.hp != b.hp:
			return a.hp < b.hp
		return String(a.name) < String(b.name))
	return candidates[0] if not candidates.is_empty() else null


static func _restore_predatory_state(actor: Node2D, runtime: RuleRuntime, rule: RuleData) -> void:
	var at_risk: bool = actor.is_alive() and actor.stress >= int(rule.parameters.stress_threshold)
	runtime.initialized_risk = at_risk
	runtime.predatory_state = RuleRuntime.PredatoryState.AT_RISK if at_risk else RuleRuntime.PredatoryState.SAFE


static func _record_metric(actor: Node2D, battle: Node, rule: RuleData, metric: String, amount: int = 1) -> void:
	var runtime := _runtime(actor)
	if runtime == null:
		return
	runtime.trigger_counts[metric] = int(runtime.trigger_counts.get(metric, 0)) + amount
	if is_instance_valid(battle) and battle.has_method("_emit_combat_event"):
		battle._emit_combat_event("SPECIAL_RULE", {"unit": battle._unit_data(actor), "rule": rule.rule_id, "metric": metric, "amount": amount})


static func _emit_predatory_strike(actor: Node2D, battle: Node, rule: RuleData, result: Dictionary) -> void:
	var event := result.duplicate()
	event["unit"] = battle._unit_data(actor)
	event["rule"] = rule.rule_id
	event["target"] = result.target_id
	event["source_type"] = "LIABILITY_PREDATORY"
	battle._emit_combat_event("PREDATORY_STRIKE", event)


static func _runtime(actor: Node2D) -> RuleRuntime:
	return actor.get("special_rule_runtime") as RuleRuntime if _profile(actor) != null else null


static func _controller(actor: Node2D, battle: Node) -> Node:
	if is_instance_valid(battle):
		return battle
	if not is_instance_valid(actor) or actor.get_parent() == null:
		return null
	var candidate: Node = actor.get_parent().get_parent()
	return candidate if is_instance_valid(candidate) and candidate.has_method("_emit_combat_event") else null


static func _profile(actor: Node2D) -> ProfileData:
	if not is_instance_valid(actor):
		return null
	var definition := actor.get("character_data") as CharacterData
	if definition == null or definition.character_kind != CharacterData.CharacterKind.SPECIAL:
		return null
	return definition.special_profile as ProfileData

extends RefCounted
## 快照和预览只读；条件不依赖技能、犬种或界面文本。

const Condition = preload("res://combat/combat_condition_data.gd")


static func snapshot(unit: Node2D) -> Dictionary:
	if not is_instance_valid(unit):
		return {}
	var status_ids: Array[String] = []
	var state: Variant = unit.get("statuses")
	if state != null:
		for id: String in state.entries:
			status_ids.append(id)
	var memory: Variant = unit.get("action_memory")
	var coordinate: Variant = unit.get("hex_coordinate")
	var hit_points: Variant = unit.get("hp")
	var maximum: Variant = unit.get("max_hp")
	var stress_value: Variant = unit.get("stress")
	var team := "PLAYER" if unit.has_method("get_trait") else ("ENEMY" if unit.get("enemy_data") != null or unit.has_method("begin_ability_turn") else "OBJECT")
	return {
		"stable_id": String(unit.name),
		"hp": int(hit_points) if hit_points != null else 0,
		"max_hp": int(maximum) if maximum != null else 0,
		"statuses": status_ids,
		"hex": coordinate if coordinate != null else Vector2i.ZERO,
		"hex_coordinate": coordinate if coordinate != null else Vector2i.ZERO,
		"memory": memory.snapshot() if memory != null else {},
		"stress": int(stress_value) if stress_value != null else 0,
		"alive": unit.is_alive() if unit.has_method("is_alive") else false,
		"team": team,
	}


static func all_met(conditions: Array, source: Node2D, target: Node2D, context: Dictionary = {}) -> bool:
	for condition: Resource in conditions:
		if not evaluate(condition, source, target, context):
			return false
	return true


static func evaluate(condition: Resource, source: Node2D, target: Node2D, context: Dictionary = {}) -> bool:
	if not condition is Condition:
		return false
	var matched := _matches(condition, source, target, context)
	return not matched if condition.negate else matched


static func _matches(condition: Resource, source: Node2D, target: Node2D, context: Dictionary) -> bool:
	var at_start: bool = condition.read_timing == Condition.ReadTiming.ACTION_START
	var source_state := _state(source, context, at_start, true)
	var target_state := _state(target, context, at_start, false)
	var source_memory: Dictionary = source_state.get("memory", {})
	var target_memory: Dictionary = target_state.get("memory", {})
	var source_id: String = String(source.name) if is_instance_valid(source) else ""
	var target_id: String = String(target.name) if is_instance_valid(target) else ""
	var action_results: Dictionary = context.get("action_results", {})
	match condition.condition_type:
		Condition.ConditionType.SOURCE_HAS_STATUS:
			return _has_status(source_state, condition.status_id)
		Condition.ConditionType.TARGET_HAS_STATUS:
			return _has_status(target_state, condition.status_id)
		Condition.ConditionType.SOURCE_NOT_HAS_STATUS:
			return not source_state.is_empty() and not _has_status(source_state, condition.status_id)
		Condition.ConditionType.TARGET_NOT_HAS_STATUS:
			return not target_state.is_empty() and not _has_status(target_state, condition.status_id)
		Condition.ConditionType.SOURCE_MOVED_AT_LEAST:
			return not source_state.is_empty() and int(source_memory.get("active_move_hexes_this_turn", 0)) >= condition.threshold
		Condition.ConditionType.TARGET_FORCED_MOVED_THIS_ROUND:
			return int(target_memory.get("forced_move_events_this_round", 0)) > 0
		Condition.ConditionType.TARGET_HP_RATIO_MAX:
			return _hp_ratio_at_most(target_state, condition.threshold)
		Condition.ConditionType.SOURCE_HP_RATIO_MAX:
			return _hp_ratio_at_most(source_state, condition.threshold)
		Condition.ConditionType.SOURCE_STRESS_AT_LEAST:
			return not source_state.is_empty() and int(source_state.get("stress", 0)) >= condition.threshold
		Condition.ConditionType.TARGET_STRESS_AT_LEAST:
			return not target_state.is_empty() and int(target_state.get("stress", 0)) >= condition.threshold
		Condition.ConditionType.DISTANCE_MIN:
			return not source_state.is_empty() and not target_state.is_empty() and _source_distance(source,_hex(source_state), _hex(target_state)) >= condition.threshold
		Condition.ConditionType.DISTANCE_MAX:
			return not source_state.is_empty() and not target_state.is_empty() and _source_distance(source,_hex(source_state), _hex(target_state)) <= condition.threshold
		Condition.ConditionType.ADJACENT_ALLY_MIN:
			return _adjacent_count(source, source_state, source_state, context, false, false, at_start) >= condition.threshold
		Condition.ConditionType.ADJACENT_ENEMY_MIN:
			return _adjacent_count(source, source_state, source_state, context, true, false, at_start) >= condition.threshold
		Condition.ConditionType.SOURCE_USED_CARD_THIS_TURN:
			return bool(source_memory.get("used_card_this_turn", false))
		Condition.ConditionType.TARGET_DIED_FROM_THIS_ACTION:
			var target_result: Dictionary = action_results.get(target_id, {})
			return bool(target_result.get("died", target_result.get("dead_from_action", false)))
		Condition.ConditionType.SOURCE_MOVED_THIS_ACTION:
			var source_result: Dictionary = action_results.get(source_id, {})
			return bool(source_result.get("moved", false)) or int(source_result.get("active_move_hexes", 0)) > 0
		Condition.ConditionType.TARGET_ADJACENT_SOURCE_ALLY_MIN:
			return _adjacent_count(source, target_state, source_state, context, false, true, at_start) >= condition.threshold
		Condition.ConditionType.SOURCE_ACTIVE_MOVE_EQUALS:
			return not source_state.is_empty() and int(source_memory.get("active_move_hexes_this_turn", 0)) == int(condition.threshold)
		Condition.ConditionType.TARGET_OTHER_FRIENDLY:
			return source != target and bool(source_state.get("alive", false)) and bool(target_state.get("alive", false)) and source_state.get("team", "OBJECT") != "OBJECT" and source_state.get("team", "") == target_state.get("team", "")
	return false


static func _state(unit: Node2D, context: Dictionary, at_start: bool, _is_source: bool) -> Dictionary:
	if not is_instance_valid(unit):
		return {}
	var id := String(unit.name)
	if at_start:
		var saved_source: Dictionary = context.get("source_snapshot", {})
		if not saved_source.is_empty() and String(saved_source.get("stable_id", "")) == id:
			return saved_source
		var saved_targets: Dictionary = context.get("target_snapshots", {})
		if saved_targets.has(id):
			return saved_targets[id]
	var current := snapshot(unit)
	var preview: Dictionary = context.get("preview_state", {})
	var units: Dictionary = preview.get("units", {})
	if units.has(id):
		current.merge(units[id], true)
	return current


static func _has_status(state: Dictionary, status_id: String) -> bool:
	var ids: Variant = state.get("statuses", [])
	return ids.has(status_id)


static func _hp_ratio_at_most(state: Dictionary, threshold: float) -> bool:
	var maximum := int(state.get("max_hp", 0))
	return maximum > 0 and float(state.get("hp", 0)) / float(maximum) <= threshold


static func _hex(state: Dictionary) -> Vector2i:
	return state.get("hex", state.get("hex_coordinate", Vector2i.ZERO))


static func _distance(a: Vector2i, b: Vector2i) -> int:
	var delta := a - b
	return maxi(absi(delta.x), maxi(absi(delta.y), absi(delta.x + delta.y)))


static func _units(source: Node2D, context: Dictionary) -> Array:
	var battle: Variant = context.get("battle")
	if is_instance_valid(battle):
		var players: Variant = battle.get("player_units")
		var enemies: Variant = battle.get("enemy_units")
		if players is Array and enemies is Array:
			return players + enemies
	if is_instance_valid(source) and source.get_parent() != null:
		return source.get_parent().get_children()
	return []


static func _adjacent_count(source: Node2D, center: Dictionary, reference: Dictionary, context: Dictionary, enemies: bool, exclude_source: bool, at_start: bool) -> int:
	if center.is_empty() or reference.is_empty():
		return 0
	var count: int = 0
	var reference_team: String = reference.get("team", "")
	for unit: Node in _units(source, context):
		if not unit is Node2D or (exclude_source and unit == source):
			continue
		var state := _state(unit, context, at_start, unit == source)
		var team: String = state.get("team", "OBJECT")
		if not bool(state.get("alive", false)) or team == "OBJECT" or reference_team == "OBJECT":
			continue
		if _source_distance(source,_hex(center), _hex(state)) != 1:
			continue
		if (team != reference_team) == enemies:
			count += 1
	return count

static func _source_distance(source:Node2D,a:Vector2i,b:Vector2i)->int:
	if is_instance_valid(source) and source.get_parent()!=null and source.get_parent().has_meta("prototype_layered"):return source.get_parent().hex_distance(a,b)
	return _distance(a,b)

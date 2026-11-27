extends RefCounted
## 只计算目标分数；技能合法性由调用者筛选，实际执行不调用本模块。
const Rule = preload("res://enemy/target_priority_rule.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Effects = preload("res://combat/combat_effect_resolver.gd")
const NEAREST = preload("res://enemy/priority_rules/nearest.tres")
const LABELS = ["生命比例低", "基础伤害高", "行动点高", "没有护盾", "远程后排", "距离近", "压力比例高", "尚未恐慌", "范围命中人数", "拉入危险地形", "拉向近战友军", "视线可达"]
var grid: Node2D

func _init(hex_grid: Node2D) -> void:
	grid = hex_grid

static func highest_damage(actor: Node2D) -> int:
	var damage: int = actor.attack_damage
	if actor.get("enemy_data") != null:
		for ability: Resource in actor.enemy_data.abilities:
			for effect: Resource in ability.effects:
				if effect.effect_type == Effect.Type.DAMAGE: damage = maxi(damage, effect.amount)
	return damage

func rules_for(actor: Node2D, purpose: String = "player") -> Array:
	var data: Resource = actor.get("enemy_data")
	if data != null:
		var rules: Array = data.get(purpose + "_target_rules")
		if not rules.is_empty(): return rules
	return [NEAREST]

func _pull_destination(actor: Node2D, target: Node2D, context: Dictionary) -> Dictionary:
	var battle: Node = context.get("battle")
	var ability: Resource = context.get("ability")
	if not is_instance_valid(battle) or ability == null: return {}
	for effect: Resource in ability.effects:
		if effect.effect_type != Effect.Type.PULL: continue
		var resolver := Effects.new(battle)
		if resolver.can_force(actor, target, effect.distance, true):
			return {"hex": resolver.forced_destination(actor, target, effect.distance, true)}
	return {}

func _feature(actor: Node2D, target: Node2D, type: int, context: Dictionary = {}) -> float:
	match type:
		Rule.PriorityType.LOWEST_HP: return 1.0 - float(target.hp) / maxi(1, target.max_hp)
		Rule.PriorityType.HIGHEST_DAMAGE: return float(highest_damage(target))
		Rule.PriorityType.HIGHEST_AP: return float(target.get("ap")) if target.get("ap") != null else 0.0
		Rule.PriorityType.NO_GUARD: return 0.0 if target.statuses.has("guard") else 1.0
		Rule.PriorityType.BACKLINE: return 1.0 if target.attack_range > 1 else 0.0
		Rule.PriorityType.NEAREST: return -float(grid.hex_distance(actor.hex_coordinate, target.hex_coordinate))
		Rule.PriorityType.HIGHEST_STRESS:
			var stress = target.get("stress")
			var maximum = target.get("max_stress")
			return float(stress) / maxi(1, int(maximum)) if stress != null and maximum != null else 0.0
		Rule.PriorityType.NOT_PANICKED: return 0.0 if target.statuses.has("panicked") else 1.0
		Rule.PriorityType.CLUSTER_VALUE:
			var battle: Node = context.get("battle")
			var ability: Resource = context.get("ability")
			if not is_instance_valid(battle) or ability == null or ability.get("target_pattern") == null: return 0.0
			var cells: Array = ability.target_pattern.get_cells(grid, actor.hex_coordinate, target.hex_coordinate)
			var count := 0
			for player: Node2D in battle.player_units:
				if is_instance_valid(player) and player.is_alive() and cells.has(player.hex_coordinate): count += 1
			return float(count)
		Rule.PriorityType.HAZARD_PULL_VALUE:
			var destination := _pull_destination(actor, target, context)
			return 1.0 if not destination.is_empty() and grid.is_hazard(destination.hex) else 0.0
		Rule.PriorityType.MELEE_ALLY_PROXIMITY_AFTER_MOVE:
			var battle: Node = context.get("battle")
			var destination := _pull_destination(actor, target, context)
			if not is_instance_valid(battle) or destination.is_empty(): return 0.0
			var count := 0
			for ally: Node2D in battle.enemy_units:
				if ally != actor and is_instance_valid(ally) and ally.is_alive() and ally.attack_range <= 1 and grid.hex_distance(ally.hex_coordinate, destination.hex) <= 1: count += 1
			return float(count)
		Rule.PriorityType.LOS_EXPOSED: return 1.0 if grid.has_los(actor.hex_coordinate, target.hex_coordinate) else 0.0
	return 0.0

func evaluate(actor: Node2D, candidates: Array, rules: Array, evaluation_context: Dictionary = {}) -> Dictionary:
	var rows: Array = []
	var actors := {}
	for target: Node2D in candidates:
		if not is_instance_valid(target) or not target.is_alive(): continue
		var id := String(target.name)
		if actors.has(id): continue
		actors[id] = target
		var row := {"id": id, "name": target.display_name, "stable_order": target.stable_order, "hex": target.hex_coordinate, "score": 0.0, "breakdown": []}
		for rule: Resource in rules:
			var value := _feature(actor, target, rule.priority_type, evaluation_context)
			var points: float = value * rule.weight
			row.score += points
			row.breakdown.append({"type": int(rule.priority_type), "label": LABELS[rule.priority_type], "value": value, "weight": rule.weight, "points": points})
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(a.score, b.score): return a.score > b.score
		if a.stable_order != b.stable_order: return a.stable_order < b.stable_order
		if a.hex != b.hex: return a.hex.x < b.hex.x or (a.hex.x == b.hex.x and a.hex.y < b.hex.y)
		return a.id < b.id)
	if rows.is_empty(): return {"target": null, "target_reason": "无合法目标", "candidate_scores": []}
	var reasons := PackedStringArray()
	for part: Dictionary in rows[0].breakdown:
		if part.points > 0.0 or (part.type == Rule.PriorityType.NEAREST and part.weight > 0.0):
			reasons.append("命中 %d 名玩家" % int(part.value) if part.type == Rule.PriorityType.CLUSTER_VALUE else part.label)
	return {"target": actors[rows[0].id], "target_reason": "、".join(reasons) if not reasons.is_empty() else "同分，按固定顺序", "candidate_scores": rows}

static func attach(plan: RefCounted, evaluation: Dictionary) -> void:
	plan.target_reason = evaluation.target_reason
	plan.candidate_scores = evaluation.candidate_scores.duplicate(true)

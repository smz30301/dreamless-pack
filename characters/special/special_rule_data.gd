extends Resource

enum Polarity { BENEFIT, LIABILITY }
enum Scope { BATTLE, RUN, META }
enum RuleType {
	FORCED_MOVE_IMMUNITY, FOOD_CONSUMPTION_MULTIPLIER, STRESS_PREDATORY_RISK,
	RUN_BOUND_ONLY, FIXED_STAT_LIABILITY, TRAIT_REFERENCE, LOW_FOOD_PREDATORY_TRIGGER,
}

@export var rule_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var polarity: Polarity = Polarity.BENEFIT
@export var scope: Scope = Scope.BATTLE
@export var rule_type: RuleType = RuleType.FORCED_MOVE_IMMUNITY
@export var parameters: Dictionary = {}


func validate() -> String:
	if rule_id.strip_edges().is_empty() or display_name.strip_edges().is_empty() or description.strip_edges().is_empty():
		return "特殊规则必须有 ID、名称和公开描述。"
	if not Polarity.values().has(polarity) or not Scope.values().has(scope) or not RuleType.values().has(rule_type):
		return "未知特殊规则极性、作用域或类型。"
	match rule_type:
		RuleType.FORCED_MOVE_IMMUNITY:
			if polarity != Polarity.BENEFIT or scope != Scope.BATTLE:
				return "强制位移免疫必须声明 BENEFIT / BATTLE。"
			for key: String in ["immune_push", "immune_pull"]:
				if parameters.has(key) and typeof(parameters[key]) != TYPE_BOOL:
					return "强制位移免疫参数必须为 bool：" + key
			if not bool(parameters.get("immune_push", false)) and not bool(parameters.get("immune_pull", false)):
				return "强制位移免疫必须声明 PUSH 或 PULL 免疫。"
		RuleType.FOOD_CONSUMPTION_MULTIPLIER:
			if polarity != Polarity.LIABILITY or scope != Scope.RUN:
				return "食物消耗负面必须声明 LIABILITY / RUN。"
			var multiplier: Variant = parameters.get("food_consumption_multiplier")
			if not _is_number(multiplier) or not is_finite(float(multiplier)) or float(multiplier) <= 1.0:
				return "食物消耗负面必须声明大于 1 的有限倍数。"
		RuleType.STRESS_PREDATORY_RISK:
			if polarity != Polarity.LIABILITY or scope != Scope.BATTLE:
				return "压力捕食风险必须声明 LIABILITY / BATTLE。"
			var threshold: Variant = parameters.get("stress_threshold")
			if typeof(threshold) != TYPE_INT or int(threshold) <= 0:
				return "压力捕食风险必须声明正整数 stress_threshold。"
		RuleType.RUN_BOUND_ONLY:
			if polarity != Polarity.LIABILITY or scope != Scope.RUN:
				return "Run-bound 规则必须声明 LIABILITY / RUN。"
		RuleType.FIXED_STAT_LIABILITY:
			if polarity != Polarity.LIABILITY or scope != Scope.BATTLE:
				return "固定低机动负面必须声明 LIABILITY / BATTLE。"
			if not parameters.has("move_range") and not parameters.has("agility"):
				return "固定低机动负面必须声明 move_range 或 agility。"
			for key: String in ["move_range", "agility"]:
				if parameters.has(key) and (typeof(parameters[key]) != TYPE_INT or int(parameters[key]) < 0):
					return "固定低机动负面参数必须为非负整数：" + key
		RuleType.TRAIT_REFERENCE:
			if scope != Scope.BATTLE:
				return "特质引用规则必须声明 BATTLE。"
			var trait_id: Variant = parameters.get("trait_id")
			if typeof(trait_id) != TYPE_STRING or str(trait_id).strip_edges().is_empty():
				return "特质引用规则必须声明非空 trait_id。"
		RuleType.LOW_FOOD_PREDATORY_TRIGGER:
			if polarity != Polarity.LIABILITY or scope != Scope.RUN:
				return "未来低食物捕食风险必须声明 LIABILITY / RUN。"
	return ""


func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT

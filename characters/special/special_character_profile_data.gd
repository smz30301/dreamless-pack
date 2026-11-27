extends Resource

const RuleData = preload("res://characters/special/special_rule_data.gd")
const ACTIVE_SKILL_CAPACITY: int = 3

enum AcquisitionPolicy { DEBUG_ONLY, RUN_EVENT, RUN_RECRUIT, META_UNLOCKED_RUN_EVENT }
enum PersistencePolicy { RUN_BOUND, PERSISTENT_ROSTER }

@export var special_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var fixed_skill_ids: Array[String] = ["", "", ""]
@export var fixed_trait_id: String = ""
@export var special_rule_ids: Array[String] = []
@export var liability_ids: Array[String] = []
@export var acquisition_policy: AcquisitionPolicy = AcquisitionPolicy.DEBUG_ONLY
@export var persistence_policy: PersistencePolicy = PersistencePolicy.RUN_BOUND
@export var unlock_key: String = ""


func validate() -> String:
	if special_id.strip_edges().is_empty() or display_name.strip_edges().is_empty() or description.strip_edges().is_empty():
		return "特殊角色必须有 ID、名称和公开描述。"
	if fixed_skill_ids.size() != ACTIVE_SKILL_CAPACITY:
		return "特殊角色必须固定配置 3 个主动技能。"
	var error := _validate_ids(fixed_skill_ids, "固定技能")
	if not error.is_empty():
		return error
	if special_rule_ids.is_empty():
		return "特殊角色必须至少有 1 个优势规则。"
	if liability_ids.is_empty():
		return "特殊角色必须至少有 1 个负面。"
	error = _validate_ids(special_rule_ids, "优势规则")
	if not error.is_empty():
		return error
	error = _validate_ids(liability_ids, "负面")
	if not error.is_empty():
		return error
	for id: String in liability_ids:
		if special_rule_ids.has(id):
			return "优势规则与负面不能重复引用：" + id
	if not fixed_trait_id.is_empty() and fixed_trait_id.strip_edges().is_empty():
		return "固定特质 ID 不能为空白。"
	if not AcquisitionPolicy.values().has(acquisition_policy):
		return "未知特殊角色获取策略。"
	if persistence_policy != PersistencePolicy.RUN_BOUND:
		return "当前特殊角色必须使用 RUN_BOUND。"
	if acquisition_policy == AcquisitionPolicy.META_UNLOCKED_RUN_EVENT and unlock_key.strip_edges().is_empty():
		return "Meta 解锁获取策略必须声明 unlock_key；当前只验证元数据。"
	return ""


func validate_rules(rules: Array) -> String:
	var error := validate()
	if not error.is_empty():
		return error
	var definitions: Dictionary = {}
	for definition: Variant in rules:
		if not definition is RuleData:
			return "特殊规则引用必须是 SpecialRuleData。"
		var rule := definition as RuleData
		error = rule.validate()
		if not error.is_empty():
			return error
		if definitions.has(rule.rule_id):
			return "特殊规则 ID 不能重复：" + rule.rule_id
		definitions[rule.rule_id] = rule
	for id: String in special_rule_ids:
		var rule := definitions.get(id) as RuleData
		if rule == null:
			return "未知优势规则：" + id
		if rule.polarity != RuleData.Polarity.BENEFIT:
			return "优势规则必须声明 BENEFIT：" + id
	var has_battle_liability := false
	for id: String in liability_ids:
		var rule := definitions.get(id) as RuleData
		if rule == null:
			return "未知负面：" + id
		if rule.polarity != RuleData.Polarity.LIABILITY:
			return "负面必须声明 LIABILITY：" + id
		if rule.scope == RuleData.Scope.BATTLE:
			has_battle_liability = true
	if not has_battle_liability:
		return "特殊角色必须至少有 1 个当前战斗负面，不能只声明未来 Run 代价。"
	return ""


func _validate_ids(ids: Array[String], label: String) -> String:
	var seen: Dictionary = {}
	for id: String in ids:
		if id.strip_edges().is_empty():
			return label + " ID 不能为空。"
		if seen.has(id):
			return label + "不能重复：" + id
		seen[id] = true
	return ""

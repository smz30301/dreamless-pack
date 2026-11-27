extends RefCounted
## Pure formula validation, evaluation and presentation; no scene or storage access.

const STATS: Array[String] = ["max_hp", "attack_power", "agility", "spell_power", "composure"]
const NAMES: Dictionary = {"max_hp": "生命上限", "attack_power": "攻击力", "agility": "敏捷", "spell_power": "法术强度", "composure": "沉着"}
const RULES: Array[int] = [1, 2]


static func validate(formula: Variant) -> String:
	if not formula is Dictionary or not _shape(formula, ["formula_type", "base_damage", "scaling"]): return "伤害公式字段缺失或未知。"
	if formula.formula_type not in ["fixed", "attribute_scaled"]: return "未知伤害公式模式。"
	if not _number(formula.base_damage, 0, 1000000) or formula.base_damage != floor(formula.base_damage): return "基础伤害必须为非负整数。"
	if not formula.scaling is Dictionary: return "属性系数必须为字典。"
	if (formula.formula_type == "fixed") != formula.scaling.is_empty(): return "固定伤害必须无系数，属性伤害必须显式提供系数。"
	for stat: Variant in formula.scaling:
		if not stat is String or not STATS.has(stat): return "未知伤害属性：" + str(stat)
		if not _number(formula.scaling[stat], 0, 16): return "伤害系数类型或范围无效：" + stat
	return ""


static func evaluate(formula: Dictionary, attributes: Dictionary, rules: int = 2) -> Dictionary:
	var error := validate(formula)
	if not error.is_empty(): return {"error": error}
	if not RULES.has(rules): return {"error": "未知伤害规则版本。"}
	var contribution: float = 0.0
	var terms: Dictionary = {}
	for stat: String in formula.scaling:
		if not attributes.has(stat) or not _number(attributes[stat], -1000000, 1000000): return {"error": "伤害引用属性缺失或无效：" + stat}
		var effective: float = maxf(0.0, float(attributes[stat])) if rules == 2 else float(attributes[stat])
		terms[stat] = effective * float(formula.scaling[stat])
		contribution += float(terms[stat])
	var raw: float = float(formula.base_damage) + contribution
	return {"error": "", "base_damage": int(formula.base_damage), "attribute_bonus": contribution, "terms": terms, "raw": raw,
		"amount": maxi(0, int(formula.base_damage) + int(floor(contribution)))}


static func text(formula: Dictionary) -> String:
	var error := validate(formula)
	if not error.is_empty(): return "公式错误：" + error
	if formula.formula_type == "fixed": return "固定伤害 %d" % int(formula.base_damage)
	var terms: PackedStringArray = []
	for stat: String in STATS:
		if formula.scaling.has(stat): terms.append("%s%% %s" % [String.num(float(formula.scaling[stat]) * 100.0, 4), NAMES[stat]])
	return "%d + 向下取整（%s）" % [int(formula.base_damage), " + ".join(terms)]


static func profile(formulas: Dictionary, rules: int) -> Dictionary:
	return {"damage_rules_version": rules, "balance_version": fingerprint(formulas), "formulas": formulas.duplicate(true)}


static func validate_profile(value: Variant, paths: Array) -> String:
	if not value is Dictionary or not _shape(value, ["damage_rules_version", "balance_version", "formulas"]): return "伤害版本快照字段无效。"
	if not value.damage_rules_version is int or not RULES.has(value.damage_rules_version): return "未知伤害规则版本。"
	if not value.balance_version is String or not value.formulas is Dictionary: return "伤害版本快照类型无效。"
	if value.formulas.size() != paths.size(): return "伤害公式快照缺失或多出效果。"
	for path: Variant in value.formulas:
		if not path is String or not paths.has(path): return "伤害公式效果ID无效。"
		var error := validate(value.formulas[path])
		if not error.is_empty(): return path + "：" + error
	if value.balance_version != fingerprint(value.formulas): return "伤害公式版本指纹不一致。"
	return ""


static func fingerprint(formulas: Dictionary) -> String:
	return JSON.stringify(formulas, "", true).sha256_text()


static func _number(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= minimum and value <= maximum


static func _shape(value: Dictionary, keys: Array) -> bool:
	return value.size() == keys.size() and keys.all(func(key: String) -> bool: return value.has(key))

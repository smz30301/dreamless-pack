extends RefCounted
## 属性加成先求和再取整；计算与说明都只读取数据。

const Balance = preload("res://data/balance/balance_data_service.gd")
const Formula = preload("res://combat/damage_formula.gd")
const ScalingTerm = preload("res://combat/scaling_term_data.gd")
const STAT_FIELDS: Dictionary = {
	ScalingTerm.ScalingStat.MAX_HP: "max_hp",
	ScalingTerm.ScalingStat.ATTACK_POWER: "attack_power",
	ScalingTerm.ScalingStat.AGILITY: "agility",
	ScalingTerm.ScalingStat.SPELL_POWER: "spell_power",
	ScalingTerm.ScalingStat.COMPOSURE: "composure",
}
const STAT_NAMES: Dictionary = {
	ScalingTerm.ScalingStat.MAX_HP: "生命上限",
	ScalingTerm.ScalingStat.ATTACK_POWER: "攻击力",
	ScalingTerm.ScalingStat.AGILITY: "敏捷",
	ScalingTerm.ScalingStat.SPELL_POWER: "法术强度",
	ScalingTerm.ScalingStat.COMPOSURE: "沉着",
}


static func resolve_scaled_amount(base_amount: int, scaling_terms: Array, source: Node2D) -> int:
	var bonus: float = 0.0
	for entry: Variant in scaling_terms:
		if entry is ScalingTerm:
			bonus += _stat_value(source, entry.stat_type) * entry.coefficient
	return maxi(0, base_amount + int(floor(bonus)))


static func resolve_effect_amount(effect: Resource, source: Node2D) -> int:
	if effect == null:
		return 0
	if int(effect.get("effect_type")) == 0 and Balance.Schema.DAMAGE_PATHS.has(effect.resource_path):
		var profile := profile_for(source)
		var formula: Dictionary = profile.formulas[effect.resource_path]
		var attributes: Dictionary = {}
		for stat: String in formula.scaling:
			var value: Variant = source.get(stat) if is_instance_valid(source) else null
			attributes[stat] = value
		var result := Formula.evaluate(formula, attributes, int(profile.damage_rules_version))
		if not result.error.is_empty():
			push_error(result.error)
			return 0
		return int(result.amount)
	var terms: Variant = effect.get("scaling_terms")
	return resolve_scaled_amount(int(effect.get("amount")), terms if terms is Array else [], source)


static func formula_text(effect: Resource, source: Node = null) -> String:
	if effect == null:
		return "基础 0"
	if int(effect.get("effect_type")) == 0 and Balance.Schema.DAMAGE_PATHS.has(effect.resource_path):
		return Formula.text(profile_for(source).formulas[effect.resource_path])
	var text: String = "基础 %d" % int(effect.get("amount"))
	var terms: Variant = effect.get("scaling_terms")
	if not terms is Array:
		return text
	var additions: PackedStringArray = []
	for entry: Variant in terms:
		if not entry is ScalingTerm or entry.stat_type == ScalingTerm.ScalingStat.NONE or is_zero_approx(entry.coefficient):
			continue
		var stat_name: String = STAT_NAMES.get(entry.stat_type, "")
		if not stat_name.is_empty():
			additions.append("%s × %s" % [String.num(entry.coefficient, 4), stat_name])
	if not additions.is_empty():
		text += " + 向下取整（%s）" % " + ".join(additions)
	return text


static func _stat_value(source: Node2D, stat_type: int) -> float:
	var field: String = STAT_FIELDS.get(stat_type, "")
	if not is_instance_valid(source) or field.is_empty():
		return 0.0
	var value: Variant = source.get(field)
	return float(value) if value is int or value is float else 0.0


static func profile_for(source: Node) -> Dictionary:
	var owner: Node = source
	while is_instance_valid(owner):
		if owner.has_meta("damage_profile"): return owner.get_meta("damage_profile")
		var state: Variant = owner.get("run_state")
		if state is RefCounted and state.get("damage_profile") is Dictionary: return state.damage_profile
		owner = owner.get_parent()
	return Balance.damage_profile(OS.get_environment("DOGDUNGEON_LEGACY_DAMAGE_FIXTURE") == "1")


static func description_text(definition: Resource, source: Node = null) -> String:
	if definition == null: return ""
	var profile := profile_for(source)
	if int(profile.damage_rules_version) == 1: return str(definition.get("description"))
	var group: String = "cards" if definition.resource_path.begins_with("res://cards/") else "skills"
	var text := Balance.damage_description(group, str(definition.get("id")))
	if text.is_empty(): return str(definition.get("description"))
	for path: String in profile.formulas:
		var token := "{" + path + "}"
		if text.contains(token): text = text.replace(token, Formula.text(profile.formulas[path]))
	return text

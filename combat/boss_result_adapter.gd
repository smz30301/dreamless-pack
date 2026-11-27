extends RefCounted

const Definition = preload("res://combat/boss_encounter_definition.gd")
const Plain = preload("res://run/battle_result_data.gd")


static func validate(result: Dictionary, expected: Dictionary) -> String:
	if expected.is_empty(): return ""
	var facts: Variant = result.get("mechanic_result")
	if not facts is Dictionary or not Plain.is_plain(facts): return "战斗缺少真实机制结算数据。"
	for key: String in ["boss_id", "kind", "chapter_index", "node_id", "max_phase", "require_adds_defeated"]:
		if facts.get(key) != expected.get(key): return "战斗机制结果与本房间配置不一致：" + key
	if result.get("result_type") == "VICTORY" and not facts.get("defeated", false): return "Boss/精英仍存活，不能结算胜利。"
	if int(facts.get("current_phase", 0)) < 1 or int(facts.current_phase) > int(expected.max_phase): return "机制结算阶段无效。"
	if not facts.get("pending_mechanic", {}).is_empty(): return "机制仍有未清理的待执行行动。"
	return ""

extends RefCounted

const Skills = preload("res://skills/skill_catalog.gd")
const Access = preload("res://skills/skill_pool_access.gd")
const Tags = preload("res://skills/skill_synergy_tag.gd")
const RESEARCH_COST: int = 12
const INITIAL_IDS: Array[String] = ["bodyguard", "battering_ram", "mark_prey", "rescue_step", "heavy_blow", "cleave", "arcane_bolt", "gravity_grip", "mend", "calm_rally", "brace", "shield_bash"]


static func ids() -> Array[String]:
	return Access.normal_ids()


static func initial_ids() -> Array[String]:
	var result: Array[String] = INITIAL_IDS.duplicate()
	result.sort()
	return result


static func cost(id: String) -> int:
	return RESEARCH_COST if ids().has(id) else -1


static func entry(id: String, unlocked: Array = []) -> Dictionary:
	var skill: Skills.SkillData = Skills.SKILLS.get(id)
	if not Skills.is_equippable(skill): return {}
	return {"skill_id": id, "display_name": skill.display_name, "description": preload("res://combat/combat_scaling_calculator.gd").description_text(skill),
		"ap_cost": skill.ap_cost, "cooldown": skill.cooldown, "range": skill.range,
		"family": skill.skill_family, "setup_tags": skill.setup_tags.duplicate(), "payoff_tags": skill.payoff_tags.duplicate(),
		"unlocked": unlocked.has(id), "research_cost": RESEARCH_COST}


static func validate(registry: Dictionary = Skills.SKILLS) -> String:
	var seen: Dictionary = {}
	for id: String in registry:
		var skill: Skills.SkillData = registry[id]
		if skill == null or skill.id != id or seen.has(skill.id) or not Skills.is_equippable(skill): return "正式技能注册表存在非法或重复 ID。"
		seen[skill.id] = true
	if not Access.valid_ids(INITIAL_IDS): return "初始技能池配置无效。"
	return ""

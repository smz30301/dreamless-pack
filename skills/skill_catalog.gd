extends RefCounted

const Balance = preload("res://data/balance/balance_data_service.gd")

const SkillData = preload("res://skills/skill_data.gd")
static var SKILLS: Dictionary = Balance.apply_catalog("skills", {
	"bodyguard": preload("res://skills/data/bodyguard.tres"),
	"battering_ram": preload("res://skills/data/battering_ram.tres"),
	"mark_prey": preload("res://skills/data/mark_prey.tres"),
	"rescue_step": preload("res://skills/data/rescue_step.tres"),
	"protector_step": preload("res://skills/data/protector_step.tres"),
	"hold_the_line": preload("res://skills/data/hold_the_line.tres"),
	"heavy_blow": preload("res://skills/data/heavy_blow.tres"),
	"cleave": preload("res://skills/data/cleave.tres"),
	"backstab": preload("res://skills/data/backstab.tres"),
	"pounce": preload("res://skills/data/pounce.tres"),
	"execute": preload("res://skills/data/execute.tres"),
	"arcane_bolt": preload("res://skills/data/arcane_bolt.tres"),
	"gravity_grip": preload("res://skills/data/gravity_grip.tres"),
	"arcane_burst": preload("res://skills/data/arcane_burst.tres"),
	"mend": preload("res://skills/data/mend.tres"),
	"calm_rally": preload("res://skills/data/calm_rally.tres"),
	"binding_curse": preload("res://skills/data/binding_curse.tres"),
	"disrupting_howl": preload("res://skills/data/disrupting_howl.tres"),
	"shield_bash": preload("res://skills/data/shield_bash.tres"),
	"brace": preload("res://skills/data/brace.tres"),
	"interpose": preload("res://skills/data/interpose.tres"),
	"guard_breaker": preload("res://skills/data/guard_breaker.tres"),
	"follow_through": preload("res://skills/data/follow_through.tres"),
	"overrun": preload("res://skills/data/overrun.tres"),
	"ambush": preload("res://skills/data/ambush.tres"),
	"hamstring": preload("res://skills/data/hamstring.tres"),
	"ghost_retreat": preload("res://skills/data/ghost_retreat.tres"),
	"chain_spark": preload("res://skills/data/chain_spark.tres"),
	"arcane_barrier": preload("res://skills/data/arcane_barrier.tres"),
	"phase_exchange": preload("res://skills/data/phase_exchange.tres"),
	"fortifying_hymn": preload("res://skills/data/fortifying_hymn.tres"),
	"inspire": preload("res://skills/data/inspire.tres"),
	"shared_burden": preload("res://skills/data/shared_burden.tres"),
	"repulsion_pulse": preload("res://skills/data/repulsion_pulse.tres"),
	"pin_down": preload("res://skills/data/pin_down.tres"),
	"disrupt": preload("res://skills/data/disrupt.tres"),
})
const TEST_SKILLS: Dictionary = {
	"ground_slam_test": preload("res://skills/data/ground_slam_test.tres"),
	"line_attack_test": preload("res://skills/data/line_attack_test.tres"),
}
static var SPECIAL_SKILLS: Dictionary = {}


static func get_skill(id: String) -> SkillData:
	if SKILLS.has(id):
		return SKILLS.get(id) as SkillData
	if SPECIAL_SKILLS.has(id):
		return SPECIAL_SKILLS.get(id) as SkillData
	return TEST_SKILLS.get(id) as SkillData


static func is_equippable(skill: SkillData) -> bool:
	return skill != null and skill.availability_scope == SkillData.AvailabilityScope.NORMAL_LIBRARY and SKILLS.get(skill.id) == skill and not skill.sandbox_only


static func get_skills_by_scope(scope: int) -> Array[SkillData]:
	var result: Array[SkillData] = []
	for definitions: Dictionary in [SKILLS, SPECIAL_SKILLS, TEST_SKILLS]:
		for skill: SkillData in definitions.values():
			if skill.availability_scope == scope:
				result.append(skill)
	return result


static func register_special_skill(skill: SkillData) -> String:
	if skill == null or skill.id.strip_edges().is_empty():
		return "特殊技能必须有非空 ID。"
	if skill.availability_scope != SkillData.AvailabilityScope.SPECIAL_FIXED:
		return "特殊技能登记必须使用 SPECIAL_FIXED。"
	var existing := get_skill(skill.id)
	if existing != null and existing != skill:
		return "技能 ID 已存在：" + skill.id
	SPECIAL_SKILLS[skill.id] = skill
	return ""

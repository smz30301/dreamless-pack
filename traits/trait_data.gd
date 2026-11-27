extends Resource

const SkillData = preload("res://skills/skill_data.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Condition = preload("res://combat/combat_condition_data.gd")

enum TriggerType {
	NONE, TURN_START, TURN_END, BEFORE_DIRECT_DAMAGE_TAKEN,
	AFTER_DIRECT_DAMAGE_TAKEN, BEFORE_DIRECT_DAMAGE_DEALT, BEFORE_STRESS_TAKEN,
	AFTER_HEAL_DONE, AFTER_ACTIVE_MOVE, AFTER_ADJACENT_ALLY_DAMAGED,
	BEFORE_HEAL_DONE, BEFORE_ARCANE_SKILL,
	AFTER_STRESS_REMOVED, BEFORE_FORCED_MOVE, BEFORE_ACTIVE_NUMERIC,
}
enum OnceScope { NONE, PER_OWN_TURN, PER_ROUND, PER_BATTLE }
enum AvailabilityScope { NORMAL_LIBRARY, SPECIAL_FIXED, TEST_ONLY }

@export var trait_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var trait_family: SkillData.SkillFamily = SkillData.SkillFamily.UNIVERSAL
@export var availability_scope: AvailabilityScope = AvailabilityScope.NORMAL_LIBRARY
@export var trigger_type: TriggerType = TriggerType.NONE
@export var once_scope: OnceScope = OnceScope.NONE
@export var effects: Array[Effect] = []
@export var conditions: Array[Condition] = []
@export var any_conditions: Array[Condition] = []
@export var source_types: Array[String] = []
@export var setup_tags: Array[int] = []
@export var payoff_tags: Array[int] = []
@export var package_tags: Array[int] = []
@export var modifier_data: Dictionary = {}

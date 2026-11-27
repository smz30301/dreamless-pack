extends Resource

const Pattern = preload("res://combat/target_pattern.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const SynergyTag = preload("res://skills/skill_synergy_tag.gd")
const SynergyPackage = preload("res://skills/skill_synergy_package.gd")
enum TargetType { ENEMY, FRIENDLY, FRIENDLY_MOVE, SELF, DIRECTION, ENEMY_APPROACH, FRIENDLY_APPROACH, EMPTY_HEX }
enum TargetGroup { ENEMIES, FRIENDLIES }
enum SkillFamily { DEFENSE, MARTIAL, ASSASSINATION, ARCANE, SUPPORT, CONTROL, UNIVERSAL }
enum AvailabilityScope { NORMAL_LIBRARY, SPECIAL_FIXED, TEST_ONLY }
@export var id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var ap_cost: int = 1
@export var cooldown: int = 1
@export var range: int = 1
@export var target_type: TargetType = TargetType.ENEMY
@export var target_group: TargetGroup = TargetGroup.ENEMIES
@export var allow_self: bool = true
@export var reject_existing_status: String = ""
@export var require_all_effects: bool = true
@export var require_effective_target: bool = false
@export var require_actual_forced_move: bool = false
@export var require_enemy_special_ability: bool = false
@export var skill_family: SkillFamily = SkillFamily.UNIVERSAL
@export var availability_scope: AvailabilityScope = AvailabilityScope.NORMAL_LIBRARY
@export var setup_tags: Array[int] = []
@export var payoff_tags: Array[int] = []
@export var package_tags: Array[int] = []
@export var requires_los: bool = true
@export var effects: Array[Effect] = []

@export var target_pattern: Pattern
@export var allowed_character_id: String = ""
@export var sandbox_only: bool = false

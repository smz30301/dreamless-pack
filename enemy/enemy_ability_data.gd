extends Resource

enum TargetType { PLAYER, ALLY, DESTINATION }
enum AbilityKind { SPECIAL, BASIC_ATTACK }
@export var ability_kind: AbilityKind = AbilityKind.SPECIAL
@export var ability_id: String = ""
@export var ability_name: String = ""
@export var ecology_power: int = 0
@export var ecology_distance: int = 1
@export var cost: int = 1
@export var range: int = 1
@export var target_type: TargetType = TargetType.PLAYER
@export var effects: Array[Resource] = []
@export var cooldown: int = 0
@export var intent_type: int = 1
@export var requires_los: bool = true
@export var below_half_hp: bool = false
@export var include_self: bool = false
@export var target_pattern: Resource = null

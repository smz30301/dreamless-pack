extends Resource

const ScalingTerm = preload("res://combat/scaling_term_data.gd")
const Condition = preload("res://combat/combat_condition_data.gd")
enum Type { DAMAGE, HEAL, MOVE_SELF, MOVE_TARGET, PUSH, PULL, APPLY_STATUS, ADD_STRESS, REMOVE_STRESS, REMOVE_STATUS, SWAP, CREATE_OBJECT, MOVE_INTO_DEFEATED_TARGET }
enum Recipient { TARGET, SOURCE }
@export var effect_type: Type = Type.DAMAGE
@export var recipient: Recipient = Recipient.TARGET
@export var conditions: Array[Condition] = []
@export var bonus_conditions: Array[Condition] = []
@export var amount: int = 0
@export var scaling_terms: Array[ScalingTerm] = []
@export var distance: int = 1
@export var status_id: String = ""
@export var bonus_status: String = ""
@export var bonus_amount: int = 0
@export var bonus_hp_ratio_max: float = -1.0
@export var status_duration: int = 1
@export var timed_guard: bool = false
@export var ignore_units: bool = false
@export_range(0, 20, 1) var min_starting_stress: int = 0
@export var object_type: String = "arcane_barrier"
@export var object_hp: int = 3
@export var object_blocks_movement: bool = true
@export var object_blocks_los: bool = true


static func make(kind: Type, value: int = 0) -> Resource:
	var effect := new()
	effect.effect_type = kind
	effect.amount = value
	return effect

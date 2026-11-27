extends Resource

const Effect = preload("res://combat/combat_effect_data.gd")
enum TargetType { ENEMY, EMPTY_HEX, FRIENDLY, SELF }
@export var id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var ap_cost: int = 1
@export var target_type: TargetType = TargetType.ENEMY
@export var range: int = 1
@export var allowed_character_id: String = ""
@export var free_target_status: String = ""
@export var require_push_destination: bool = false
@export var requires_los: bool = true
@export var setup_tags: Array[int] = []
@export var payoff_tags: Array[int] = []
@export var package_tags: Array[int] = []
@export var effects: Array[Effect] = []


func cost_for(target: Node2D) -> int:
	return 0 if not free_target_status.is_empty() and is_instance_valid(target) and target.statuses.has(free_target_status) else ap_cost

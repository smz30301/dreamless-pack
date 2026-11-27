extends RefCounted
## 等待时动态预览；该敌人自己的回合开始时复制为单次行动快照。

enum Type { MOVE, ATTACK, DEFEND, BUFF, DEBUFF, CHASE, AIM, SNIPE }

var type: Type = Type.MOVE
var target_hex: Vector2i = Vector2i.ZERO
var target_unit: Node2D = null
var damage: int = 0
var base_damage: int = 0
var ability: Resource = null
var preview_effect: Dictionary = {}
var target_reason: String = ""
var candidate_scores: Array = []
var stress_preview: Dictionary = {}
var panic_preview: bool = false
var forced_move_destination: Vector2i = Vector2i.ZERO
var hazard_preview: int = 0
var aoe_cells: Array[Vector2i] = []
var affected_target_ids: Array[String] = []
var aim_target_id: String = ""
var aim_state: String = ""
var failure_reason: String = ""
var synergy_reason: String = ""

func is_movement() -> bool:
	return type in [Type.MOVE, Type.CHASE]


func snapshot() -> RefCounted:
	var copy: RefCounted = get_script().new()
	copy.type = type
	copy.target_hex = target_hex
	copy.target_unit = target_unit
	copy.damage = damage
	copy.base_damage = base_damage
	copy.ability = ability.duplicate(true) if ability != null else null
	copy.preview_effect = preview_effect.duplicate(true)
	copy.target_reason = target_reason
	copy.candidate_scores = candidate_scores.duplicate(true)
	copy.stress_preview = stress_preview.duplicate(true)
	copy.panic_preview = panic_preview
	copy.forced_move_destination = forced_move_destination
	copy.hazard_preview = hazard_preview
	copy.aoe_cells = aoe_cells.duplicate()
	copy.affected_target_ids = affected_target_ids.duplicate()
	copy.aim_target_id = aim_target_id
	copy.aim_state = aim_state
	copy.failure_reason = failure_reason
	copy.synergy_reason = synergy_reason
	return copy

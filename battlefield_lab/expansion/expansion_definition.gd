extends "res://battlefield_lab/prototypes/prototype_definition.gd"

@export var mechanic_kind: String = ""
@export var complexity: String = "简单特色型"
@export var battle_mode: String = "annihilation"
@export var batch: int = 1
@export var interactions: Array = []
@export var phase_effects: Array = []
@export var objective_data: Dictionary = {}
@export var map_rules: Dictionary = {}
@export var decor: Array = []

func validate() -> String:
	var error: String = super.validate()
	if not error.is_empty(): return error
	if mechanic_kind.is_empty() or battle_mode not in ["annihilation", "objective"]: return "扩展地图机制或目标类型无效。"
	if phase_effects.size() != mechanism.phases.size(): return "机关效果与预警阶段数量不一致。"
	var ids: Dictionary = {}
	for row: Dictionary in interactions:
		if str(row.get("id", "")).is_empty() or ids.has(row.id) or not cells_info.has(row.get("hex")): return "地图交互身份或位置无效。"
		ids[row.id] = true
		if row.has("destination") and not cells_info.has(row.destination): return "运输目的地越界。"
	for phase: Dictionary in phase_effects:
		for key: Vector2i in phase.get("close", []) + phase.get("los", []):
			if not cells_info.has(key): return "动态阻挡越界。"
	if battle_mode == "objective" and str(objective_data.get("kind", "")).is_empty(): return "特殊目标缺少判定配置。"
	return ""

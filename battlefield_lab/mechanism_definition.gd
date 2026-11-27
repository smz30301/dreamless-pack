extends Resource

@export var mechanism_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var visual_kind: String = ""
@export var effect_type: String = "damage"
@export var center: Vector2i = Vector2i.ZERO
@export var phases: Array = []
@export var mirror_mapping: Dictionary = {}
@export var interval: int = 1
@export var warning_duration: int = 1
@export var active_duration: int = 1
@export var cooldown: int = 1
@export var effect_amount: int = 2

func validate(map: Resource) -> String:
	if mechanism_id.is_empty() or display_name.is_empty() or phases.is_empty() or warning_duration < 1 or active_duration < 1 or cooldown < 1 or interval < 1: return "机关身份或周期无效。"
	if effect_type not in ["damage","close","tide","weak","spikes","disrupted","push","obstacle","gravity"]: return "未知机关效果。"
	var valid: Dictionary = map.valid_cells()
	for phase: Variant in phases:
		if not phase is Dictionary or not phase.get("cells") is Array or phase.cells.is_empty() or not phase.get("direction") is Vector2i: return "机关阶段无效。"
		var seen: Dictionary = {}
		for hex: Variant in phase.cells:
			if not hex is Vector2i or not valid.has(hex) or seen.has(hex): return "机关范围越界或重复。"
			seen[hex]=true
	for hex: Variant in mirror_mapping:
		if not hex is Vector2i or not valid.has(hex) or not mirror_mapping[hex] is Vector2i or not valid.has(mirror_mapping[hex]) or mirror_mapping.get(mirror_mapping[hex])!=hex: return "镜像映射必须是合法对合。"
	return ""

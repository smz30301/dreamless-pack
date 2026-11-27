extends Resource

@export var battlefield: Resource
@export var mechanism: Resource
@export var presets: Dictionary = {}

func validate() -> String:
	if battlefield == null or mechanism == null: return "实验地图缺少定义。"
	var cells: Dictionary = battlefield.valid_cells()
	if cells.is_empty() or cells.size()!=battlefield.cell_coordinates.size(): return "棋盘坐标为空或重复。"
	var error: String = mechanism.validate(battlefield)
	if not error.is_empty(): return error
	var positions: Array = battlefield.default_spawns.values()
	for label: String in ["默认","均衡防守","远程压制","侧翼突袭","精英守卫"]:
		if not presets.has(label) or presets[label].is_empty(): return "编组缺失。"
		var used: Array = positions.duplicate()
		for row: Variant in presets[label]:
			if not row is Dictionary or not row.get("hex") is Vector2i or not cells.has(row.hex) or used.has(row.hex) or not preload("res://enemy/enemy_catalog.gd").TYPES.has(row.get("enemy_id")): return "预设敌人或位置无效。"
			used.append(row.hex)
	for hex: Variant in positions:
		if not cells.has(hex): return "玩家出生越界。"
	if positions.size()!=2 or positions[0]==positions[1]: return "测试玩家出生无效。"
	if preload("res://battlefields/battlefield_layout_validator.gd").distances(cells,cells.keys()[0]).size()!=cells.size(): return "实验地图基础通路不连通。"
	return ""

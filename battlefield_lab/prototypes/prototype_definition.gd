extends "res://battlefield_lab/map_definition.gd"

@export var cells_info: Dictionary = {}
@export var links: Array = []
@export var controls: Dictionary = {}
@export var goal_cells: Array[Vector2i] = []
@export var fall_edges: Array = []
@export var lift_pairs: Array = []
@export var networks: Array = []
@export_multiline var description: String = ""
@export_multiline var tactical_question: String = ""
@export_multiline var objective_text: String = ""
@export var objective_kind: String = ""

func validate() -> String:
	if battlefield==null or mechanism==null or cells_info.is_empty() or networks.size()<2:return "样板数据缺少棋盘或网络。"
	if battlefield.valid_cells().size()!=cells_info.size():return "样板身份格数量不一致。"
	for key:Variant in cells_info:
		var row:Dictionary=cells_info[key]
		if not key is Vector2i or not row.get("local") is Vector2i or not row.get("floor") is int or not row.get("height") is int:return "楼层字段无效。"
		if key!=Vector2i(row.local.x+32*row.floor,row.local.y):return "层键与平面坐标不一致。"
	for edge:Dictionary in links:
		if not cells_info.has(edge.a) or not cells_info.has(edge.b) or edge.a==edge.b:return "连接越界。"
	for edge:Dictionary in fall_edges:
		if not cells_info.has(edge.from) or not cells_info.has(edge.to) or cells_info[edge.from].height<=cells_info[edge.to].height:return "坠落需要明确合法低层落点。"
	for target:Vector2i in controls.values()+goal_cells:
		if not cells_info.has(target):return "目标或控制台越界。"
	for label:String in ["默认","均衡防守","远程压制","侧翼突袭","精英守卫"]:
		if not presets.has(label):return "编组缺失。"
		var occupied:Array=battlefield.default_spawns.values()
		for row:Dictionary in presets[label]:
			if not preload("res://enemy/enemy_catalog.gd").TYPES.has(row.enemy_id) or not cells_info.has(row.hex) or occupied.has(row.hex):return "样板布阵无效。"
			occupied.append(row.hex)
	return ""

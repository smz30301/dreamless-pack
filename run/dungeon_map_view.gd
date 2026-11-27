extends "res://run/run_route_ui.gd"

const Profile = preload("res://run/run_route_profile.gd")
const MapCanvas = preload("res://run/dungeon_map_canvas.gd")
const ROOM_NAMES := {0: "战斗", 1: "营地", 2: "卡牌奖励", 3: "特质奖励", 4: "招募", 5: "事件", 6: "商店", 7: "精英战斗", 8: "Boss原型"}
const ROOM_DESCRIPTIONS := {0: "前方存在敌对生物，进入后将触发战斗。", 1: "可以治疗伤势、稳定精神或收集补给。", 2: "获得共享牌库卡牌奖励。", 3: "可以为队伍成员选择特质奖励。", 4: "可能有新的普通小狗加入队伍。", 5: "这里会发生特殊遭遇，需要作出选择。", 6: "可以使用本局货币购买补给。", 7: "可选高风险战斗；真实机制，胜利额外获得2食物与3货币。", 8: "本章必经Boss，击败后完成章节。"}
const BossDefinition = preload("res://combat/boss_encounter_definition.gd")

var map_canvas: Control
var floor_labels: Array[Label] = []
var endpoint_labels: Dictionary = {}
var _map_legend: Label
var _map_layout_queued: bool = false
var pending_room_types: Array[int] = []


func _ready() -> void:
	super._ready()
	for label: Node in find_children("*", "Label", true, false):
		if label.text.contains("连接下一层两项"): _map_legend = label
	map_canvas = MapCanvas.new()
	map_canvas.name = "DungeonMapCanvas"
	map_canvas.custom_minimum_size = Vector2(530, 1324)
	map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.get_parent().add_child(map_canvas)
	map_canvas.resized.connect(_queue_map_layout)
	map_canvas.hide()


func show_route(state: RefCounted) -> void:
	if state == null or state.route_graph == null or _stopped: return
	if not Profile.uses_dungeon(state.route_profile):
		title_label.text = "分支路线 · 四场战斗"
		if _map_legend != null: _map_legend.text = "当前 / 已访问 / 可选 / 后续 / 锁定 · 每层选择一项，连接下一层两项。"
		super.show_route(state)
		return
	_view_generation += 1
	_clear_selection()
	_snapshot = state.route_graph.export_data()
	_available_ids.assign(state.available_route_ids())
	_allow_selection = state.run_phase == State.RunPhase.ROUTE_SELECTION
	_current_id = state.current_node_id
	if _current_id.is_empty() and not state.completed_node_ids.is_empty(): _current_id = state.completed_node_ids.back()
	_living_count = state.living_members().size()
	_deck_size = state.run_deck_state.card_definition_ids.size()
	_max_copies = state.run_deck_state.max_copy_per_card
	_statuses.clear()
	for id: String in _snapshot.nodes: _statuses[id] = _derive_status(_snapshot.nodes[id])
	title_label.text = "地下城 · 分支地图"
	var floor_index: int = _snapshot.nodes[_available_ids[0]].floor_index if not _available_ids.is_empty() else (int(_snapshot.nodes[_current_id].floor_index) if not _current_id.is_empty() else 0)
	status_label.text = "种子 %d · 第 %d / 8 层 · 已完成 %d 房间 · 存活 %d / 4 · 牌库 %d 张\n食物 %d · 货币 %d · 下次推进需 %d 份口粮" % [state.run_seed, floor_index + 1, state.completed_node_ids.size(), _living_count, _deck_size, state.supply.food, state.supply.currency, state.route_food_cost()]
	if state.campaign != null:
		title_label.text = "第 %d 章 · %s" % [state.campaign.current_chapter, "隐藏地下城" if state.campaign.secret_entered else "地下城冒险"]
		status_label.text = "种子 %d · 第 %d/%d 层 · 本章完成 %d 房间 · 存活 %d/4 · 牌库 %d张\n食物 %d · 货币 %d · 下次口粮 %d · 已完成章节 %s · 隐藏线索 %d/3" % [state.run_seed, floor_index + 1, _snapshot.layers.size(), state.completed_node_ids.size(), _living_count, _deck_size, state.supply.food, state.supply.currency, state.route_food_cost(), str(state.campaign.completed_chapters), state.campaign.clues.size()]
		if state.uses_integration_adventure() and not state.campaign.secret_entered: title_label.text = "第 %d 章 · 内容整合冒险" % state.campaign.current_chapter
	if _map_legend != null: _map_legend.text = "当前 / 已完成 / 可进入 / 后续 / 不可进入 · 仅沿连线前进，每层选择一个房间。"
	var path := PackedStringArray()
	for id: String in state.visited_node_ids:
		var node: Dictionary = _snapshot.nodes[id]
		path.append("%d.%s" % [node.floor_index + 1, _room_title(node)])
	path_label.text = "已走路线：" + (" → ".join(path) if not path.is_empty() else "起点")
	_party_summary = "存活成员：%d / 4" % _living_count
	_rebuild_nodes()
	previewed_node_id = ""
	if not _available_ids.is_empty(): preview_node(_available_ids[0])
	elif not _current_id.is_empty(): preview_node(_current_id)
	show()
	_focus_current_floor.call_deferred(_view_generation)


func _derive_status(node: Dictionary) -> String:
	if not Profile.uses_dungeon(_snapshot.get("route_profile", -1)): return super._derive_status(node)
	if node.node_id == _current_id: return "CURRENT"
	if node.visited: return "VISITED"
	if _available_ids.has(node.node_id): return "AVAILABLE"
	var next_floor: int = int(_snapshot.nodes[_available_ids[0]].floor_index) if not _available_ids.is_empty() else _snapshot.layers.size()
	return "FUTURE" if int(node.floor_index) > next_floor else "LOCKED"


func _rebuild_nodes() -> void:
	_clear_map()
	if not Profile.uses_dungeon(_snapshot.get("route_profile", -1)):
		map_canvas.hide()
		_grid.show()
		super._rebuild_nodes()
		return
	for child: Node in _grid.get_children():
		if child.has_method("stop_presentation"): child.stop_presentation()
		child.free()
	_grid.hide()
	map_canvas.show()
	node_buttons.clear()
	node_labels.clear()
	map_canvas.graph = _snapshot.duplicate(true)
	for id: String in ["START", "END"]:
		endpoint_labels[id] = _label(map_canvas, "起点" if id == "START" else "终点")
		endpoint_labels[id].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		endpoint_labels[id].mouse_filter = Control.MOUSE_FILTER_IGNORE
	for floor_index: int in _snapshot.layers.size():
		var label := _label(map_canvas, "第 %d 层" % (floor_index + 1))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		floor_labels.append(label)
		for id: String in _snapshot.layers[floor_index]:
			var node: Dictionary = _snapshot.nodes[id]
			var status := node_status(id)
			var button := RouteButton.new()
			button.name = "Dungeon_" + id
			button.disabled = status != "AVAILABLE" or not _allow_selection or pending_room_types.has(node.node_type)
			button.set_meta("node_id", id)
			button.set_meta("status", status)
			button.tooltip_text = _full_preview(node)
			map_canvas.add_child(button)
			button.configure_visual(_button_style(status), status)
			button.configure_presentation(animation_settings)
			var text := _label(button.visual_root, _node_title(node))
			text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			text.clip_text = true
			text.add_theme_font_size_override("font_size", 16)
			text.add_theme_color_override("font_color", STATUS_COLORS[status])
			text.mouse_filter = Control.MOUSE_FILTER_IGNORE
			button.mouse_entered.connect(func() -> void: preview_node(id))
			button.pressed.connect(func() -> void:
				if _allow_selection and node_status(id) == "AVAILABLE" and not button.disabled: node_selected.emit(id))
			node_buttons[id] = button
			node_labels[id] = text
	_queue_map_layout()


func _clear_map() -> void:
	if not is_instance_valid(map_canvas): return
	for child: Node in map_canvas.get_children():
		if child.has_method("stop_presentation"): child.stop_presentation()
		child.free()
	floor_labels.clear()
	endpoint_labels.clear()
	map_canvas.centers.clear()


func _queue_map_layout() -> void:
	if _map_layout_queued or _stopped: return
	_map_layout_queued = true
	_layout_map.call_deferred()


func _layout_map() -> void:
	_map_layout_queued = false
	if _stopped or not is_instance_valid(map_canvas) or not map_canvas.visible: return
	var width := map_canvas.size.x
	var floor_count: int = _snapshot.layers.size()
	map_canvas.custom_minimum_size.y = floor_count * 150 + 124
	map_canvas.centers = {"START": Vector2(width * 0.5, 34), "END": Vector2(width * 0.5, floor_count * 150 + 68)}
	for id: String in endpoint_labels:
		endpoint_labels[id].position = map_canvas.centers[id] - Vector2(35, 13)
		endpoint_labels[id].size = Vector2(70, 28)
	for floor_index: int in floor_count:
		floor_labels[floor_index].position = Vector2(0, 72 + floor_index * 150)
		floor_labels[floor_index].size = Vector2(width, 24)
		var lane_count: int = _snapshot.layers[floor_index].size()
		var card_width: float = (width - 12.0 * (lane_count + 1)) / lane_count
		for lane: int in lane_count:
			var id: String = _snapshot.layers[floor_index][lane]
			var button: Button = node_buttons[id]
			button.position = Vector2(12 + lane * (card_width + 12), 100 + floor_index * 150)
			button.size = Vector2(card_width, 72)
			map_canvas.centers[id] = button.position + button.size * 0.5
	map_canvas.queue_redraw()


func _focus_current_floor(expected_generation: int) -> void:
	if _stopped or expected_generation != _view_generation or not is_instance_valid(map_canvas): return
	_layout_map()
	var floor_index: int = int(_snapshot.nodes[_current_id].floor_index) if not _current_id.is_empty() else 0
	route_scroll.scroll_vertical = 0 if _current_id.is_empty() else maxi(0, floor_index * 150 + 40)


func _node_title(node: Dictionary) -> String:
	if not Profile.uses_dungeon(_snapshot.get("route_profile", -1)): return super._node_title(node)
	var status := node_status(node.node_id)
	var state_name: String = {"CURRENT": "当前 / 最近完成", "VISITED": "✓ 已完成", "AVAILABLE": "可进入", "FUTURE": "后续房间", "LOCKED": "不可进入"}[status]
	if pending_room_types.has(node.node_type): state_name += " · 开发中"
	return "%s\n%s" % [_room_title(node), state_name]


func _room_title(node: Dictionary) -> String:
	if node.preview_data.has("opportunity_type") or node.preview_data.has("reworked_selection"): return node.display_name
	if _snapshot.get("diagnostics", {}).has("adventure_profile") and node.node_type == RouteNode.NodeType.BOSS_BATTLE: return "章节 Boss"
	return ROOM_NAMES[node.node_type]


func _full_preview(node: Dictionary) -> String:
	if not Profile.uses_dungeon(_snapshot.get("route_profile", -1)): return super._full_preview(node)
	var lane_name: String = "位置 %d" % (int(node.lane_index) + 1) if _snapshot.route_profile == Profile.ROUTE_PROFILE_CAMPAIGN_V4 else ["左侧", "中间", "右侧"][node.lane_index]
	var text := "%s · 第 %d 层 · %s\n状态：%s\n\n%s" % [_room_title(node), int(node.floor_index) + 1, lane_name, _node_title(node).get_slice("\n", 1), node.preview_data.get("description", ROOM_DESCRIPTIONS[node.node_type]) if node.preview_data.has("opportunity_type") else ROOM_DESCRIPTIONS[node.node_type]]
	var data: Dictionary = node.preview_data
	if data.has("reworked_selection"):
		var enemy_names: Array = data.enemy_composition.map(func(row: Dictionary) -> String: return "%s ×%d" % [row.display_name, row.count])
		text += "\n\n敌人 %s\n威胁 %.2f · %s\n目标 %s" % ["、".join(enemy_names), data.threat, data.formation_name, data.objective]
		if data.get("minimum_party", 1) > 1: text += "\n此目标至少需要 %d 名队员。" % data.minimum_party
	elif node.node_type in [RouteNode.NodeType.BATTLE, RouteNode.NodeType.ELITE_BATTLE, RouteNode.NodeType.BOSS_BATTLE] or data.get("rescue", false):
		text += "\n\n已确定遭遇：%s\n敌人数：%d · 阵型：%s\n难度：%d（遭遇元数据）" % [node.display_name, int(data.get("enemy_count", 0)), data.get("formation_name", ""), int(data.get("difficulty", 0))]
		if node.node_type in [RouteNode.NodeType.ELITE_BATTLE, RouteNode.NodeType.BOSS_BATTLE]:
			var mechanism := BossDefinition.for_room(int(data.chapter_index), int(node.node_type), int(data.boss_seed), str(node.node_id))
			text += "\n阶段数：%d\n%s" % [mechanism.max_phase, mechanism.description]
	if _snapshot.route_profile == Profile.ROUTE_PROFILE_CAMPAIGN_V4 and node.node_type == RouteNode.NodeType.EVENT: text += "\n\n可调查遗迹获得隐藏线索，全队承担2点压力；累计3条并完成第三章可选择隐藏第四章。"
	if node.node_type == RouteNode.NodeType.RECRUIT and not node.preview_data.get("rescue", false):
		text += "\n\n当前队伍人数：%d / 4\n进入后锁定三名候选，确认前不会改变队伍。" % _living_count
	if pending_room_types.has(node.node_type): text += "\n\n开发中：后续 Gate 接入业务前暂停进入。"
	text += "\n\n只能沿真实连线进入下一层。\n已完成房间不能再次领取收益。"
	return text

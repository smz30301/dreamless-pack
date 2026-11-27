extends Control

signal node_selected(id: String)

const State = preload("res://run/run_state.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const RouteButton = preload("res://presentation/route_node_button.gd")
const TYPE_NAMES := {RouteNode.NodeType.BATTLE: "战斗", RouteNode.NodeType.REST: "休息", RouteNode.NodeType.CARD_REWARD: "卡牌奖励", RouteNode.NodeType.TRAIT_REWARD: "特质奖励", RouteNode.NodeType.RECRUIT: "招募"}
const TYPE_MARKERS := {RouteNode.NodeType.BATTLE: "战", RouteNode.NodeType.REST: "休", RouteNode.NodeType.CARD_REWARD: "牌", RouteNode.NodeType.TRAIT_REWARD: "质", RouteNode.NodeType.RECRUIT: "招"}
const STATUS_NAMES := {"CURRENT": "当前", "VISITED": "已访问", "AVAILABLE": "可选", "FUTURE": "后续", "LOCKED": "锁定"}
const STATUS_COLORS := {"CURRENT": Color(0.94, 0.76, 0.34), "VISITED": Color(0.42, 0.71, 0.74), "AVAILABLE": Color(0.32, 0.81, 0.61), "FUTURE": Color(0.65, 0.72, 0.81), "LOCKED": Color(0.52, 0.58, 0.66)}

var node_buttons: Dictionary = {}
var node_labels: Dictionary = {}
var title_label: Label
var status_label: Label
var path_label: Label
var preview_label: RichTextLabel
var route_scroll: ScrollContainer
var scroll: ScrollContainer
var preview_scroll: ScrollContainer
var previewed_node_id: String = ""
var _grid: GridContainer
var _snapshot: Dictionary = {}
var _available_ids: Array[String] = []
var _statuses: Dictionary = {}
var _current_id: String = ""
var _allow_selection: bool = false
var _deck_size: int = 0
var _max_copies: int = 3
var _party_summary: String = ""
var _living_count: int = 0
var animation_settings: RefCounted
var selection_progress: float = 0.0
var selection_proxy: Control:
	get:
		return _selection_proxy
var _selection_layer: CanvasLayer
var _selection_proxy: PanelContainer
var _selection_tween: Tween
var _selection_reference_speed: float = 1.0
var _view_generation: int = 0
var _played_view_generation: int = -1
var _selection_generation: int = 0
var _stopped: bool = false


func _ready() -> void:
	var background := ColorRect.new()
	background.color = Color(0.045, 0.065, 0.095)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + edge, 24)
	for edge: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 16)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	title_label = _label(column, "分支路线 · 四场战斗")
	title_label.add_theme_font_size_override("font_size", 26)
	status_label = _label(column, "")
	path_label = _label(column, "")
	path_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var legend := _label(column, "当前 / 已访问 / 可选 / 后续 / 锁定 · 每层选择一项，连接下一层两项。")
	legend.add_theme_font_size_override("font_size", 14)
	legend.add_theme_color_override("font_color", Color(0.72, 0.78, 0.86))
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)
	route_scroll = ScrollContainer.new()
	route_scroll.name = "RouteScroll"
	route_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	route_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	route_scroll.follow_focus = true
	route_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	route_scroll.size_flags_stretch_ratio = 1.8
	route_scroll.custom_minimum_size.x = 530
	body.add_child(route_scroll)
	scroll = route_scroll
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 6)
	var node_margin := MarginContainer.new()
	node_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for edge: String in ["left", "right"]: node_margin.add_theme_constant_override("margin_" + edge, 12)
	for edge: String in ["top", "bottom"]: node_margin.add_theme_constant_override("margin_" + edge, 8)
	route_scroll.add_child(node_margin)
	node_margin.add_child(_grid)
	var preview_panel := PanelContainer.new()
	preview_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_panel.custom_minimum_size.x = 300
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.075, 0.105, 0.15)
	panel_style.border_color = Color(0.3, 0.38, 0.47)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 14
	panel_style.content_margin_right = 14
	panel_style.content_margin_top = 12
	panel_style.content_margin_bottom = 12
	preview_panel.add_theme_stylebox_override("panel", panel_style)
	body.add_child(preview_panel)
	var preview_column := VBoxContainer.new()
	preview_column.add_theme_constant_override("separation", 10)
	preview_panel.add_child(preview_column)
	var preview_title := _label(preview_column, "节点预览")
	preview_title.add_theme_font_size_override("font_size", 22)
	preview_scroll = ScrollContainer.new()
	preview_scroll.name = "PreviewScroll"
	preview_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	preview_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	preview_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_column.add_child(preview_scroll)
	preview_label = RichTextLabel.new()
	preview_label.fit_content = true
	preview_label.scroll_active = false
	preview_label.selection_enabled = true
	preview_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_label.add_theme_font_size_override("normal_font_size", 16)
	preview_scroll.add_child(preview_label)
	preview_label.text = "选择或悬停节点，查看公开内容。"
	_selection_layer = CanvasLayer.new()
	_selection_layer.name = "RouteSelectionLayer"
	_selection_layer.layer = 35
	add_child(_selection_layer)


func show_route(state: RefCounted) -> void:
	if _stopped or state == null or state.route_graph == null:
		return
	_view_generation += 1
	_clear_selection()
	_snapshot = state.route_graph.export_data()
	_available_ids.assign(state.route_graph.get_available_node_ids())
	_allow_selection = state.run_phase == State.RunPhase.ROUTE_SELECTION
	_current_id = String(_snapshot.get("current_node_id", ""))
	var completed: Array = _snapshot.get("completed_node_ids", [])
	if _current_id.is_empty() and not completed.is_empty():
		_current_id = String(completed.back())
	_deck_size = state.run_deck_state.card_definition_ids.size() if state.run_deck_state != null else 0
	_max_copies = state.run_deck_state.max_copy_per_card if state.run_deck_state != null else 3
	_living_count = state.living_members().size()
	var party_lines := PackedStringArray()
	for member: RefCounted in state.party_members:
		party_lines.append("%s：生命 %d · 压力 %d%s" % [member.display_name, member.current_hp, member.current_stress, "" if member.is_alive and member.current_hp > 0 else " · 已阵亡"])
	_party_summary = "\n".join(party_lines)
	_statuses.clear()
	for id: String in _snapshot.nodes:
		_statuses[id] = _derive_status(_snapshot.nodes[id])
	var choice_layer: int = 7
	if not _available_ids.is_empty():
		choice_layer = int(_snapshot.nodes[_available_ids[0]].layer_index) + 1
	elif not _current_id.is_empty():
		choice_layer = int(_snapshot.nodes[_current_id].layer_index) + 1
	status_label.text = "种子 %d · 当前选择层 %d / 7 · 存活 %d · 共享牌库 %d 张" % [state.run_seed, choice_layer, state.living_members().size(), _deck_size]
	var short_path := PackedStringArray()
	var full_path := PackedStringArray()
	for id: String in _snapshot.get("visited_node_ids", []):
		var node: Dictionary = _snapshot.nodes[id]
		var marker := String(TYPE_MARKERS[node.node_type])
		if int(node.node_type) == RouteNode.NodeType.BATTLE:
			marker += str((int(node.layer_index) >> 1) + 1)
		short_path.append(marker)
		full_path.append("第 %d 层 · %s（%s）" % [int(node.layer_index) + 1, node.display_name, "左侧" if int(node.lane_index) == 0 else "右侧"])
	path_label.text = "已访问路径：" + (" → ".join(short_path) if not short_path.is_empty() else "尚未进入节点")
	path_label.tooltip_text = " → ".join(full_path)
	_rebuild_nodes()
	previewed_node_id = ""
	if not _available_ids.is_empty():
		preview_node(_available_ids[0])
	elif not _current_id.is_empty():
		preview_node(_current_id)
	else:
		preview_label.text = "没有可选节点。"
	route_scroll.scroll_vertical = 0
	show()


func node_status(id: String) -> String:
	return String(_statuses.get(id, "LOCKED"))


func preview_node(id: String) -> bool:
	if preview_label == null or not _snapshot.get("nodes", {}).has(id):
		return false
	previewed_node_id = id
	preview_label.text = _full_preview(_snapshot.nodes[id])
	preview_scroll.scroll_vertical = 0
	return true


func _derive_status(node: Dictionary) -> String:
	var id := String(node.node_id)
	if id == _current_id:
		return "CURRENT"
	if bool(node.visited):
		return "VISITED"
	if _available_ids.has(id):
		return "AVAILABLE"
	var progressed_layer: int = int(_snapshot.nodes[_current_id].layer_index) if not _current_id.is_empty() else -1
	return "FUTURE" if int(node.layer_index) > progressed_layer else "LOCKED"


func _rebuild_nodes() -> void:
	for child: Node in _grid.get_children():
		if child.has_method("stop_presentation"): child.stop_presentation()
		_grid.remove_child(child)
		child.free()
	node_buttons.clear()
	node_labels.clear()
	for layer: int in _snapshot.layers.size():
		var layer_label := _label(_grid, "第 %d 战" % [(layer >> 1) + 1] if layer % 2 == 0 else "功能 %d" % [(layer >> 1) + 1])
		layer_label.custom_minimum_size.x = 58
		layer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		layer_label.add_theme_font_size_override("font_size", 14)
		for id: String in _snapshot.layers[layer]:
			var node: Dictionary = _snapshot.nodes[id]
			var status := node_status(id)
			var button := RouteButton.new()
			button.name = "Route_" + id
			button.custom_minimum_size = Vector2(0, 56)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.disabled = status != "AVAILABLE" or not _allow_selection
			button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
			button.set_meta("node_id", id)
			button.set_meta("status", status)
			button.tooltip_text = _full_preview(node)
			var normal := _button_style(status)
			_grid.add_child(button)
			button.configure_visual(normal, status)
			button.configure_presentation(animation_settings)
			var label := Label.new()
			label.text = _node_title(node)
			label.tooltip_text = button.tooltip_text
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.clip_text = true
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.add_theme_font_size_override("font_size", 16)
			label.add_theme_color_override("font_color", STATUS_COLORS[status])
			label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			label.offset_left = 6
			label.offset_right = -6
			label.offset_top = 2
			label.offset_bottom = -2
			button.visual_root.add_child(label)
			button.mouse_entered.connect(func() -> void: preview_node(id))
			button.pressed.connect(func() -> void:
				if _allow_selection and node_status(id) == "AVAILABLE" and not button.disabled:
					node_selected.emit(id))
			node_buttons[id] = button
			node_labels[id] = label


func configure_presentation(settings: RefCounted) -> void:
	_disconnect_settings()
	animation_settings = settings
	if animation_settings != null and not _stopped:
		animation_settings.changed.connect(_settings_changed)
	for button: Button in node_buttons.values():
		button.configure_presentation(settings)
	_settings_changed()


func capture_selection(id: String) -> Dictionary:
	if _stopped or not _allow_selection or not is_visible_in_tree() or not node_buttons.has(id): return {}
	var button: Button = node_buttons[id]
	if button.disabled or node_status(id) != "AVAILABLE": return {}
	var style: StyleBoxFlat = _button_style("AVAILABLE")
	var snapshot: Dictionary = {"node_id": id, "view_generation": _view_generation,
		"rect": button.get_global_rect(), "text": node_labels[id].text,
		"background": style.bg_color, "border": style.border_color,
		"font_color": STATUS_COLORS.AVAILABLE}
	snapshot.make_read_only()
	return snapshot


func play_selection(snapshot: Dictionary) -> bool:
	if _stopped or snapshot.is_empty() or int(snapshot.get("view_generation", -1)) != _view_generation or _played_view_generation == _view_generation: return false
	var id: String = String(snapshot.get("node_id", ""))
	if not node_buttons.has(id) or node_status(id) != "AVAILABLE" or not _allow_selection: return false
	if not snapshot.get("rect") is Rect2 or not snapshot.get("text") is String: return false
	_played_view_generation = _view_generation
	_clear_selection()
	var seconds: float = 0.15 if animation_settings == null else animation_settings.duration(0.15)
	if seconds <= 0.0: return true
	_selection_proxy = PanelContainer.new()
	_selection_proxy.name = "SelectedRouteProxy"
	_selection_proxy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rect: Rect2 = snapshot.rect
	_selection_proxy.position = rect.position
	_selection_proxy.size = rect.size
	_selection_proxy.pivot_offset = rect.size * 0.5
	var style: StyleBoxFlat = _button_style("AVAILABLE")
	style.bg_color = snapshot.background
	style.border_color = Color("9ce6de")
	_selection_proxy.add_theme_stylebox_override("panel", style)
	_selection_layer.add_child(_selection_proxy)
	var label: Label = Label.new()
	label.text = snapshot.text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", snapshot.font_color)
	_selection_proxy.add_child(label)
	_selection_reference_speed = 1.0 if animation_settings == null else animation_settings.speed
	var token: int = _selection_generation
	_selection_tween = create_tween()
	_selection_tween.tween_method(func(progress: float) -> void:
		if token != _selection_generation or not is_instance_valid(_selection_proxy): return
		selection_progress = progress
		_selection_proxy.scale = Vector2.ONE * (1.0 + 0.05 * sin(PI * progress))
		_selection_proxy.modulate.a = 1.0 - progress, 0.0, 1.0, seconds)
	_selection_tween.finished.connect(_finish_selection.bind(token), CONNECT_ONE_SHOT)
	return true


func active_tween_count() -> int:
	var count: int = 1 if _selection_tween != null and _selection_tween.is_valid() else 0
	for button: Button in node_buttons.values(): count += button.interaction_tween_count()
	return count


func active_proxy_count() -> int:
	return 1 if is_instance_valid(_selection_proxy) else 0


func _settings_changed() -> void:
	if animation_settings == null: return
	if animation_settings.should_skip(): _clear_selection()
	elif _selection_tween != null and _selection_tween.is_valid():
		_selection_tween.set_speed_scale(animation_settings.speed / _selection_reference_speed)


func _finish_selection(token: int) -> void:
	if token == _selection_generation: _clear_selection()


func _clear_selection() -> void:
	_selection_generation += 1
	if _selection_tween != null and _selection_tween.is_valid(): _selection_tween.kill()
	_selection_tween = null
	selection_progress = 0.0
	if is_instance_valid(_selection_proxy):
		_selection_proxy.hide()
		_selection_proxy.queue_free()
	_selection_proxy = null


func _disconnect_settings() -> void:
	if animation_settings != null and animation_settings.changed.is_connected(_settings_changed):
		animation_settings.changed.disconnect(_settings_changed)


func shutdown() -> void:
	_stopped = true
	_allow_selection = false
	_clear_selection()
	_disconnect_settings()
	for button: Button in node_buttons.values(): button.stop_presentation()


func _exit_tree() -> void:
	shutdown()


func _node_title(node: Dictionary) -> String:
	var second_line := String(STATUS_NAMES[node_status(node.node_id)])
	if int(node.node_type) == RouteNode.NodeType.BATTLE:
		second_line = "难度 %d · %d 敌人 · %s" % [int(node.preview_data.get("difficulty", 0)), int(node.preview_data.get("enemy_count", 0)), second_line]
	else:
		second_line = String(node.preview_data.get("description", TYPE_NAMES[node.node_type])) + " · " + second_line
	return "%s · %s\n%s" % [TYPE_MARKERS[node.node_type], node.display_name, second_line]


func _full_preview(node: Dictionary) -> String:
	var status := node_status(node.node_id)
	var text := "%s · %s\n第 %d 层 · %s\n状态：%s\n\n" % [node.display_name, TYPE_NAMES[node.node_type], int(node.layer_index) + 1, "左侧" if int(node.lane_index) == 0 else "右侧", STATUS_NAMES[status]]
	var preview: Dictionary = node.preview_data
	if int(node.node_type) == RouteNode.NodeType.BATTLE:
		var composition := PackedStringArray()
		for enemy: Dictionary in preview.get("enemy_composition", []):
			composition.append("%s × %d" % [enemy.display_name, int(enemy.count)])
		text += "遭遇：%s\n敌人数量：%d\n敌人组成：%s\n阵型：%s\n难度：%d（仅遭遇元数据）" % [preview.get("display_name", node.display_name), int(preview.get("enemy_count", 0)), "、".join(composition), preview.get("formation_name", ""), int(preview.get("difficulty", 0))]
	else:
		match int(node.node_type):
			RouteNode.NodeType.REST:
				text += "恢复节点\n进入后选择一次恢复。只影响存活成员，不能复活。\n\n当前队伍\n" + _party_summary
			RouteNode.NodeType.CARD_REWARD:
				text += "卡牌奖励\n从锁定候选中选择一张，或跳过。\n加入本次 Run 共享牌库。\n\n当前牌库：%d 张\n同名卡上限：%d 张" % [_deck_size, _max_copies]
			RouteNode.NodeType.TRAIT_REWARD:
				text += "特质奖励\n选择一名存活普通成员，再从锁定候选中选择特质，或跳过。\n已有特质需要确认替换，仍然只有一个特质槽。"
			RouteNode.NodeType.RECRUIT:
				text += "从三只候选小狗中选择一只加入队伍。\n当前队伍人数：%d / %d\n进入后候选锁定，可确认招募或跳过。" % [_living_count, State.MAX_LIVING_MEMBERS]
	var hints := {
		"CURRENT": "当前或最近完成的节点。",
		"VISITED": "该节点已经访问，不能重复进入。",
		"AVAILABLE": "点击左侧节点即确认进入，进入后不能返回重选。",
		"FUTURE": "内容提前公开；推进路线后才能选择。",
		"LOCKED": "该分支已错过，不能再进入。",
	}
	return text + "\n\n" + String(hints[status])


func _button_style(status: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.105, 0.15)
	if status == "CURRENT": style.bg_color = Color(0.17, 0.14, 0.085)
	elif status == "AVAILABLE": style.bg_color = Color(0.055, 0.15, 0.115)
	style.border_color = STATUS_COLORS[status]
	style.set_border_width_all(2 if status in ["CURRENT", "AVAILABLE"] else 1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	return style


func _label(parent: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label

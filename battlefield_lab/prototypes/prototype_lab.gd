extends "res://battlefield_lab/lab_screen.gd"

const Prototypes = preload("res://battlefield_lab/prototypes/catalog.gd")
const PrototypeFactory = preload("res://battlefield_lab/prototypes/prototype_factory.gd")
const Expansion = preload("res://battlefield_lab/expansion/catalog.gd")
const ExpansionDefinition = preload("res://battlefield_lab/expansion/expansion_definition.gd")
const ExpansionFactory = preload("res://battlefield_lab/expansion/expansion_factory.gd")
var selected_layer: int = -1
var selected_view: int = 1
var interaction_selector: OptionButton
var interaction_hint: Label
var demo_button: Button
var operate_button: Button
var details_button: Button
var state_scroll: ScrollContainer
var interaction_ids: Array[String] = []
var battle_zoom: float = 1.0
var battle_pan: Vector2 = Vector2.ZERO
var battle_dragging: bool = false
var operation_feedback: String = ""
var feedback_until: int = 0

func map_definitions() -> Array:
	return Prototypes.MAPS + Expansion.MAPS

func preview_components() -> Dictionary:
	if definition is ExpansionDefinition: return ExpansionFactory.preview_components(definition)
	var board := PrototypeFactory.Grid.new()
	board.blueprint = definition
	return {"board": board, "controller": PrototypeFactory.Controller.new(), "renderer": PrototypeFactory.Renderer.new()}

func prepare_test() -> Dictionary:
	if definition is ExpansionDefinition: return ExpansionFactory.prepare(definition, placements)
	return PrototypeFactory.prepare(definition, placements)

func _build_ui() -> void:
	super._build_ui()
	var header: Node = find_child("LabHeader", true, false)
	for child: Node in header.get_children():
		if child is Label:
			child.text = "战场实验室 · 20 张独立战场"
			break
	var bar := HFlowContainer.new()
	bar.name = "PrototypeInteractionToolbar"
	bar.add_theme_constant_override("h_separation", 8)
	header.get_parent().add_child(bar)
	header.get_parent().move_child(bar, 1)
	var layer := OptionButton.new()
	layer.custom_minimum_size.y = 44
	for label: String in ["全部楼层", "低层 L0", "中层 L1", "高层 L2"]: layer.add_item(label)
	bar.add_child(layer)
	layer.item_selected.connect(func(index: int) -> void:
		selected_layer = index - 1
		_apply_selected_view(_target_grid())
		_fit_active_view())
	var view := OptionButton.new()
	view.custom_minimum_size.y = 44
	for label: String in ["斜视", "俯视", "分层展开"]: view.add_item(label)
	bar.add_child(view)
	view.item_selected.connect(func(index: int) -> void:
		selected_view = [1, 0, 2][index]
		_apply_selected_view(_target_grid())
		_fit_active_view())
	interaction_selector = OptionButton.new()
	interaction_selector.name = "InteractionSelector"
	interaction_selector.custom_minimum_size = Vector2(210, 44)
	interaction_selector.tooltip_text = "明确选择本次操作的机关；战斗中需移动到同层相邻格。"
	bar.add_child(interaction_selector)
	interaction_selector.item_selected.connect(_select_interaction)
	demo_button = _button(bar, "演示所选机关", _operate_demo)
	operate_button = _button(bar, "操作所选机关（1AP）", _operate_selected)
	details_button = _button(bar, "收起状态", _toggle_status_details)
	_button(bar, "缩小", func() -> void: _zoom_active(1.0 / 1.2))
	_button(bar, "放大", func() -> void: _zoom_active(1.2))
	_button(bar, "视角复位", _reset_active_view)
	interaction_hint = _label(bar)
	interaction_hint.custom_minimum_size = Vector2(230, 44)
	interaction_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	interaction_hint.add_theme_font_size_override("font_size", 13)
	for sidebar: Control in sidebars: sidebar.custom_minimum_size.x = 252 if sidebar == sidebars[0] else 285
	_format_map_list()
	state_scroll = ScrollContainer.new()
	state_scroll.name = "MechanismStatusScroll"
	state_scroll.custom_minimum_size.y = 116
	state_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var center: Node = status_label.get_parent()
	var position_index: int = status_label.get_index()
	center.add_child(state_scroll)
	center.move_child(state_scroll, position_index)
	var messages := VBoxContainer.new()
	messages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	state_scroll.add_child(messages)
	status_label.reparent(messages)
	event_label.reparent(messages)
	status_label.custom_minimum_size.y = 0
	event_label.custom_minimum_size.y = 0
	battle_host.gui_input.connect(_battle_view_input)
	for control: Control in [demo_button, operate_button]: control.custom_minimum_size.y = 44
	preset_selector.clear()
	for label: String in ["默认", "均衡编组", "近战突击", "远程压制", "控制与防守", "精英守卫"]: preset_selector.add_item(label)

func _format_map_list() -> void:
	var maps: Array = map_definitions()
	for index: int in board_buttons.size():
		var button: Button = board_buttons[index]
		var map: Resource = maps[index]
		button.text = ""
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(238, 174)
		for child: Node in button.get_children(): child.free()
		var lines := VBoxContainer.new()
		lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lines.offset_left = 10; lines.offset_right = -10; lines.offset_top = 10; lines.offset_bottom = -10
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(lines)
		_label(lines, map.battlefield.display_name).add_theme_font_size_override("font_size", 17)
		var id_label := _label(lines, map.battlefield.battlefield_id)
		id_label.add_theme_font_size_override("font_size", 11)
		id_label.modulate = Color("b8cbd8")
		var complexity: String = str(map.get("complexity")) if map is ExpansionDefinition else "Stage16D-C 分层样板"
		var mode: String = "特殊目标" if not map is ExpansionDefinition or map.battle_mode == "objective" else "歼灭目标"
		_label(lines, complexity + " · " + mode).add_theme_font_size_override("font_size", 13)
		_label(lines, "机关：" + map.mechanism.display_name).add_theme_font_size_override("font_size", 13)
		_label(lines, "目标：" + map.objective_text).add_theme_font_size_override("font_size", 12)
		for label: Node in lines.get_children(): label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.tooltip_text = map.battlefield.battlefield_id + "\n" + map.description + "\n" + map.objective_text

func select_map(index: int) -> void:
	super.select_map(index)
	var complexity: String = str(definition.complexity) if definition is ExpansionDefinition else "Stage16D-C 分层样板"
	info.text = definition.battlefield.battlefield_id + "\n" + complexity + "\n" + definition.tactical_question + "\n" + definition.description + "\n目标：" + definition.objective_text + "\n" + definition.mechanism.description
	_apply_selected_view(_target_grid())
	_rebuild_interactions()
	if is_instance_valid(preview): preview.fit_board()

func apply_preset(label: String) -> void:
	if definition == null: return
	var key: String = label
	var aliases: Dictionary = {"均衡编组": "均衡防守", "近战突击": "侧翼突袭", "控制与防守": "精英守卫"}
	if not definition.presets.has(key): key = str(aliases.get(key, "默认"))
	if not definition.presets.has(key): key = "默认"
	super.apply_preset(key)

func _runtime() -> RefCounted:
	return battle.get_meta("lab_mechanism", null) if is_instance_valid(battle) else controller

func _rebuild_interactions() -> void:
	if not is_instance_valid(interaction_selector) or definition == null: return
	interaction_selector.clear(); interaction_ids.clear()
	if definition is ExpansionDefinition:
		for row: Dictionary in definition.interactions:
			interaction_ids.append(str(row.id))
			interaction_selector.add_item(str(row.label) + " · " + _hex_text(row.hex))
	else:
		for id: String in definition.controls:
			interaction_ids.append(id)
			interaction_selector.add_item(definition.mechanism.display_name + " · " + _hex_text(definition.controls[id]))
	interaction_selector.disabled = interaction_ids.is_empty()
	if not interaction_ids.is_empty(): _select_interaction(0)

func _select_interaction(index: int) -> void:
	if index < 0 or index >= interaction_ids.size(): return
	var runtime: RefCounted = _runtime()
	if runtime != null and runtime.get("selected_interaction") != null: runtime.set("selected_interaction", interaction_ids[index])
	_refresh_interaction_controls()

func _operate_demo() -> void:
	var runtime: RefCounted = _runtime()
	if runtime == null or is_instance_valid(battle): return
	runtime.operate_demo()
	_refresh_interaction_controls()

func _operate_selected() -> void:
	if not is_instance_valid(battle): return
	var runtime: RefCounted = _runtime()
	var actor: Node = battle.get("current_acting_unit")
	if runtime == null or not is_instance_valid(actor): return
	if runtime.operate(actor):
		battle._update_ui()
		operation_feedback = "所选机关已操作，消耗 1AP。"
	else: operation_feedback = "操作未生效：需同层相邻、至少1AP，且本轮未操作过该机关。"
	feedback_until = Time.get_ticks_msec() + 4000
	error_label.text = operation_feedback
	_refresh_interaction_controls()

func _toggle_status_details() -> void:
	if not is_instance_valid(state_scroll): return
	state_scroll.visible = not state_scroll.visible
	status_label.show(); event_label.show()
	details_button.text = "收起状态" if state_scroll.visible else "状态 / 预警"
	_fit_active_view.call_deferred()

func _refresh_interaction_controls() -> void:
	if not is_instance_valid(operate_button): return
	var runtime: RefCounted = _runtime()
	var in_battle: bool = is_instance_valid(battle)
	demo_button.disabled = in_battle or runtime == null or interaction_ids.is_empty()
	operate_button.disabled = true
	interaction_hint.text = "预览演示仅改变临时机关状态；战斗操作需同层相邻。"
	if runtime == null:
		interaction_hint.text = "机关初始化中。"
	elif bool(runtime.get("completed")):
		demo_button.disabled = true
		interaction_hint.text = "目标已完成；返回预览可重置测试。"
	elif in_battle:
		var actor: Node = battle.get("current_acting_unit")
		if runtime.get("grid") == null or runtime.get("blueprint") == null: interaction_hint.text = "战场初始化中。"
		elif battle.battle_state != battle.BattleState.PLAYER_UNIT_TURN or not is_instance_valid(actor): interaction_hint.text = "等待玩家单位行动。"
		elif int(actor.get("ap")) < 1: interaction_hint.text = "当前单位 AP 不足；至少需要 1AP。"
		elif bool(battle.get("_action_in_progress")): interaction_hint.text = "当前动作结算中。"
		else:
			var available: bool = false
			if runtime.has_method("available_interactions"):
				for item: Variant in runtime.available_interactions(actor):
					var id: String = str(item.get("id", "")) if item is Dictionary else str(item)
					if id == str(runtime.get("selected_interaction")): available = true
			else:
				for key: Vector2i in definition.controls.values():
					if runtime.grid.layer_of(key) == runtime.grid.layer_of(actor.hex_coordinate) and runtime.grid.hex_distance(key, actor.hex_coordinate) <= 1: available = true
			var turns: Dictionary = runtime.get("control_turns") if runtime.get("control_turns") is Dictionary else {}
			var action_key: Variant = str(actor.get_instance_id()) + ":" + str(runtime.get("selected_interaction")) if definition is ExpansionDefinition else actor.get_instance_id()
			var already_used: bool = turns.get(action_key, -1) == runtime.state.round_number
			if already_used: available = false
			operate_button.disabled = not available
			interaction_hint.text = "同层相邻 · 可操作所选机关 · 消耗 1AP。" if available else "所选机关不可操作：移到同层相邻格，或选择可用对象。"
			if already_used: interaction_hint.text = "当前单位本轮已操作所选机关；可选择其他机关或推进回合。"
	if Time.get_ticks_msec() < feedback_until: interaction_hint.text += "\n" + operation_feedback
	for button: Button in [demo_button, operate_button]: button.modulate.a = 0.48 if button.disabled else 1.0

func start_test() -> void:
	super.start_test()
	if not is_instance_valid(battle): return
	battle_zoom = 1.0; battle_pan = Vector2.ZERO
	_apply_selected_view(_target_grid())
	_rebuild_interactions()
	if is_instance_valid(state_scroll):
		state_scroll.hide()
		details_button.text = "状态 / 预警"
	_adapt_battle_hud()
	_fit_active_view()

func stop_test() -> void:
	super.stop_test()
	if is_instance_valid(state_scroll):
		state_scroll.show()
		details_button.text = "收起状态"
	if is_instance_valid(preview) and is_instance_valid(preview.grid):
		_apply_selected_view(preview.grid)
		preview.fit_board()
	if is_instance_valid(interaction_selector) and definition != null: _rebuild_interactions()

func _process(delta: float) -> void:
	if auto_running and not is_instance_valid(battle):
		auto_elapsed += delta
		if auto_elapsed >= 1.0: auto_elapsed = 0; step_round()
	var runtime: RefCounted = _runtime()
	if runtime == null or runtime.get("blueprint") == null or runtime.get("state") == null: return
	_refresh_interaction_controls()
	status_label.text = str(runtime.get("status_text")) + "\n目标：" + definition.objective_text
	if definition is ExpansionDefinition: status_label.text += "\n" + _expansion_status(runtime)
	var state: RefCounted = runtime.get("state")
	var lines := PackedStringArray()
	for event: Dictionary in state.events.slice(-5): lines.append("R%d %s %s" % [event.round, event.kind, str(event.payload).left(240)])
	event_label.text = "最近机关事件\n" + "\n".join(lines)
	if is_instance_valid(battle):
		var phase_label: String = "预警" if state.phase == state.Phase.WARNING else "稳定"
		if not state.enabled: phase_label = "机关关闭"
		title_label.text = "%s · 第%d轮 · %s" % [definition.battlefield.display_name, state.round_number, phase_label]
		title_label.tooltip_text = status_label.text
		interaction_hint.tooltip_text = status_label.text

func _expansion_status(runtime: RefCounted) -> String:
	var state: RefCounted = runtime.get("state")
	var fragments := PackedStringArray()
	if state.phase == state.Phase.WARNING and not definition.phase_effects.is_empty():
		var phase: Dictionary = definition.phase_effects[posmod(state.index, definition.phase_effects.size())]
		fragments.append("预警：%s · 第%d轮结算 · %d格" % [str(phase.get("label", "机关")), state.entered_round + 1, state.warning_cells.size()])
		var shown: int = 0
		for key: Vector2i in phase.get("push", {}):
			if shown >= 3: break
			var direction: Vector2i = phase.push[key]
			fragments.append("推移 %s → %s（方向%d,%d）" % [_hex_text(key), _hex_text(key + direction), direction.x, direction.y])
			shown += 1
		for ray: Dictionary in phase.get("rays", []): fragments.append("射线 %s → %s · %d格" % [_hex_text(ray.from), str(ray.direction), int(ray.get("length", 0))])
		if not phase.get("close", []).is_empty(): fragments.append("将封锁%d格" % phase.close.size())
	var progress: Dictionary = runtime.get("objective_progress") if runtime.get("objective_progress") is Dictionary else {}
	if not progress.is_empty(): fragments.append("目标进度 " + str(progress))
	var selected: String = str(runtime.get("selected_interaction"))
	var states: Dictionary = runtime.get("interaction_states") if runtime.get("interaction_states") is Dictionary else {}
	if states.has(selected):
		var row: Dictionary = states[selected]
		var detail: String = "%s · %s" % [str(row.get("label", selected)), str(row.get("owner", "NONE"))]
		if row.has("destination"): detail += " → " + _hex_text(row.destination)
		if row.has("hp"): detail += " · HP %d" % int(row.hp)
		if row.get("destroyed", false): detail += " · 已破坏"
		if row.get("disabled", false): detail += " · 已关闭"
		fragments.append(detail)
	return "\n".join(fragments)

func _hex_text(key: Vector2i) -> String:
	if definition != null and definition.cells_info.has(key):
		var data: Dictionary = definition.cells_info[key]
		return "L%d(%d,%d)" % [int(data.floor), data.local.x, data.local.y]
	return "(%d,%d)" % [key.x, key.y]

func _target_grid() -> Node:
	if is_instance_valid(battle): return battle.get("grid")
	return preview.grid if is_instance_valid(preview) else null

func _apply_selected_view(board: Node) -> void:
	if not is_instance_valid(board) or board.get("blueprint") == null: return
	board.active_floor = selected_layer; board.view_preset = selected_view; board.update_projection()

func _fit_battle_viewport() -> void:
	if not is_instance_valid(battle_viewport) or not is_instance_valid(battle_host) or battle_host.size.x < 1 or battle_host.size.y < 1: return
	# Battle reserves 480 virtual pixels for its HUD; short embedded viewports need room for it.
	var aspect: float = battle_host.size.x / battle_host.size.y
	var virtual_height: float = maxf(840.0, 1280.0 / aspect)
	battle_viewport.size_2d_override = Vector2i(roundi(virtual_height * aspect), roundi(virtual_height))
	battle_viewport.size_2d_override_stretch = true
	if is_instance_valid(battle) and battle.is_node_ready(): _fit_active_view.call_deferred()

func _adapt_battle_hud() -> void:
	if not is_instance_valid(battle) or not battle.is_node_ready() or battle.has_meta("lab_hud_adapted"): return
	var panel: PanelContainer = battle.get_node_or_null("DebugUI/Panel")
	var margin: MarginContainer = battle.get_node_or_null("DebugUI/Panel/Margin")
	if panel != null and margin != null:
		var scroll := ScrollContainer.new()
		scroll.name = "LabBattleInfoScroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		panel.add_child(scroll)
		margin.reparent(scroll)
		margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for label: Node in margin.find_children("*", "Label", true, false):
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	battle.set_meta("lab_hud_adapted", true)

func _fit_active_view() -> void:
	if is_instance_valid(battle):
		var board: Node = _target_grid()
		if not is_instance_valid(board) or board.cells.is_empty() or not battle.is_node_ready(): return
		_adapt_battle_hud()
		battle._layout_board()
		var size_2d: Vector2 = Vector2(battle_viewport.size_2d_override)
		var area := Rect2(Vector2(20, 112), Vector2(maxf(100, size_2d.x - 390), maxf(100, size_2d.y - 470)))
		var bounds: Rect2 = board.get_board_bounds().grow(24)
		var fitted: float = minf(area.size.x / maxf(1, bounds.size.x), area.size.y / maxf(1, bounds.size.y))
		board.scale = Vector2.ONE * fitted * battle_zoom
		board.position = area.get_center() - bounds.get_center() * board.scale + battle_pan
	elif is_instance_valid(preview): preview.fit_board()

func _zoom_active(factor: float) -> void:
	if is_instance_valid(battle): battle_zoom = clampf(battle_zoom * factor, 0.3, 3.0); _fit_active_view()
	elif is_instance_valid(preview): preview.zoom = clampf(preview.zoom * factor, 0.3, 3.0); preview.fit_board()

func _reset_active_view() -> void:
	battle_zoom = 1.0; battle_pan = Vector2.ZERO
	if is_instance_valid(battle): _fit_active_view()
	elif is_instance_valid(preview): preview.reset_view()

func _battle_view_input(event: InputEvent) -> void:
	if not is_instance_valid(battle): return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE: battle_dragging = event.pressed; battle_host.accept_event()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom_active(1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15)
			battle_host.accept_event()
	elif event is InputEventMouseMotion and battle_dragging:
		battle_pan += event.relative * float(battle_viewport.size_2d_override.x) / maxf(1, battle_host.size.x)
		_fit_active_view()
		battle_host.accept_event()

func _draw_placements() -> void:
	super._draw_placements()
	if not is_instance_valid(placement_visuals): return
	placement_visuals.set_meta("prototype_placements", true)
	var labels: Array = placement_visuals.get_children()
	for index: int in mini(labels.size(), placements.size()):
		labels[index].set_meta("prototype_hex", placements[index].hex)
		labels[index].z_as_relative = false
		labels[index].z_index = preview.grid.layer_of(placements[index].hex) * 10 + 5
	preview.grid.update_projection()

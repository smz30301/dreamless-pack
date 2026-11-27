extends Control

signal closed()
signal build_requested(template_id: String)

const Manager = preload("res://meta/character_ownership_manager.gd")
const Store = preload("res://meta/meta_store.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
@export var meta_save_path: String = "user://meta_state.json"
var ownership: Manager
var character_list: ItemList
var details: RichTextLabel
var heading: Label
var status_label: RichTextLabel
var back_button: Button
var retry_button: Button
var build_button: Button
var selected_id: String = ""
const DogView = preload("res://meta/persistent_dog_view.gd")
const DogService = preload("res://meta/persistent_dog_service.gd")
var individual_filter: OptionButton
var dog_name_input: LineEdit
var dog_rename_button: Button
var _return_focus: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "微软雅黑", "Noto Sans CJK SC"])
	theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = 16
	var background := ColorRect.new()
	background.color = Color(0.045, 0.065, 0.095, 1)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var title := Label.new()
	title.text = "犬舍 · 普通角色档案"
	title.add_theme_font_size_override("font_size", 26)
	column.add_child(title)
	var intro := Label.new()
	intro.text = "查看拥有的小狗、基础属性与历史表现"
	column.add_child(intro)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	column.add_child(body)
	character_list = ItemList.new()
	character_list.name = "KennelCharacterList"
	character_list.custom_minimum_size.x = 280
	character_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	character_list.add_theme_constant_override("v_separation", 12)
	character_list.item_selected.connect(_select_character)
	character_list.gui_input.connect(_list_key_input)
	body.add_child(character_list)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.105, 0.15, 1)
	style.border_color = Color(0.3, 0.38, 0.47, 1)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	body.add_child(panel)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	panel.add_child(right)
	heading = Label.new()
	heading.add_theme_font_size_override("font_size", 22)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(heading)
	details = RichTextLabel.new()
	details.name = "KennelDetails"
	details.bbcode_enabled = true
	details.selection_enabled = true
	details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_theme_font_size_override("normal_font_size", 17)
	right.add_child(details)
	status_label = RichTextLabel.new()
	status_label.custom_minimum_size.y = 46
	status_label.fit_content = true
	status_label.scroll_active = false
	column.add_child(status_label)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	column.add_child(actions)
	var hint := Label.new()
	hint.text = "未拥有的角色暂不能用于初始组队。"
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(hint)
	retry_button = Button.new()
	retry_button.text = "重试读取 / 保存"
	retry_button.custom_minimum_size = Vector2(170, 44)
	retry_button.pressed.connect(refresh)
	actions.add_child(retry_button)
	back_button = Button.new()
	back_button.text = "返回"
	back_button.custom_minimum_size = Vector2(120, 44)
	back_button.pressed.connect(close)
	actions.add_child(back_button)
	build_button = Button.new()
	build_button.text = "配置构筑"
	build_button.custom_minimum_size = Vector2(120, 44)
	build_button.pressed.connect(func() -> void: build_requested.emit(selected_id))
	actions.add_child(build_button)
	build_button.hide()
	if ownership == null: ownership = Manager.new(Store.new(meta_save_path))
	refresh()


func present() -> void:
	_return_focus = get_viewport().gui_get_focus_owner()
	show()
	refresh()
	character_list.ensure_current_is_visible.call_deferred()
	character_list.grab_focus()


func refresh() -> void:
	var loaded: bool = ownership.open()
	var kennel: Dictionary = ownership.state_data()
	character_list.clear()
	if kennel.has("persistent_dogs"):
		_refresh_individuals(loaded, kennel)
		return
	for id: String in Normal.CHARACTERS:
		var definition: Resource = Normal.get_character(id)
		var status: String = "已拥有" if ownership.owns(id) else ("已发现 · 锁定" if kennel.discovered_characters.has(id) else "未发现")
		character_list.add_item(definition.display_name + " · " + status)
		character_list.set_item_metadata(character_list.item_count - 1, id)
	if selected_id.is_empty(): selected_id = "DOG_A"
	var selected: int = 0
	for index: int in character_list.item_count:
		if character_list.get_item_metadata(index) == selected_id: selected = index
	character_list.select(selected)
	character_list.ensure_current_is_visible()
	character_list.ensure_current_is_visible.call_deferred()
	_select_character(selected)
	status_label.text = "犬舍已保存 · 永久研究点 %d\n历史仅用于档案记录。" % int(ownership.store.state.data.currency.research_points) if loaded else ownership.error_message
	status_label.add_theme_color_override("default_color", Color(0.65, 0.88, 0.76) if loaded else Color(1, 0.7, 0.6))
	retry_button.visible = not loaded


func _select_character(index: int) -> void:
	selected_id = str(character_list.get_item_metadata(index))
	var dog: Dictionary = ownership.get_individual(selected_id)
	if not dog.is_empty():
		_show_individual(dog)
		return
	if selected_id.begins_with("BREED:"): selected_id = selected_id.trim_prefix("BREED:")
	if is_instance_valid(dog_name_input): dog_name_input.hide(); dog_rename_button.hide()
	if is_instance_valid(build_button): build_button.disabled = not ownership.owns(selected_id)
	var definition: Resource = Normal.get_character(selected_id)
	var stats: Resource = definition.stats
	var history: Dictionary = ownership.history(selected_id)
	heading.text = definition.display_name + (" · 已拥有" if ownership.owns(selected_id) else " · 未拥有")
	var lines := PackedStringArray([
		"[b]基础属性[/b]",
		"最大生命 %d     攻击力 %d     速度 %d" % [stats.max_hp, stats.attack_power, stats.agility],
		"移动力 %d     法术强度 %d     冷静值 %d" % [definition.move_range, stats.spell_power, stats.composure],
		"行动点 %d     普攻范围 %d     普攻消耗 %d" % [definition.max_ap, definition.attack_range, definition.attack_ap_cost],
		"",
		"[b]模板说明[/b]",
		"%s：普通角色基础模板。战斗定位由局内技能组合决定。" % definition.display_name,
		"",
		"[b]历史表现[/b]",
		"累计 Run %d     参加战斗 %d     战斗胜利 %d" % [history.runs, history.battles, history.victories],
		"造成伤害 %d     承受伤害 %d     治疗量 %d" % [history.damage_dealt, history.damage_taken, history.healing_done],
		"死亡 %d     离队 %d     逃跑 %d" % [history.deaths, history.dismissed, int(history.get("fled", 0))],
		"",
		"已拥有，可用于初始组队。" if ownership.owns(selected_id) else "未拥有；招募成功后加入犬舍。未来研究解锁功能尚未开放。"
	])
	if ownership.store.state.data.kennel_data.has("persistent_dogs"):
		lines.append("此页是犬种倾向与收藏记录；出战请在列表选择一只永久小狗。")
		build_button.disabled = true
	details.text = "\n".join(lines)
	details.scroll_to_line(0)


func close() -> void:
	hide()
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree(): _return_focus.grab_focus()
	closed.emit()


func _list_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_HOME, KEY_END]:
		var index: int = 0 if event.keycode == KEY_HOME else character_list.item_count - 1
		character_list.select(index)
		character_list.ensure_current_is_visible()
		_select_character(index)
		character_list.accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()



func _refresh_individuals(loaded: bool, kennel: Dictionary) -> void:
	if not is_instance_valid(individual_filter):
		individual_filter = OptionButton.new()
		for title: String in ["全部小狗", "可出战", "休整中", "冒险中", "失踪", "已阵亡", "犬种收藏"]: individual_filter.add_item(title)
		var column: Node = character_list.get_parent().get_parent()
		column.add_child(individual_filter)
		column.move_child(individual_filter, 2)
		individual_filter.item_selected.connect(func(_index: int) -> void: refresh())
		var actions: HBoxContainer = HBoxContainer.new()
		details.get_parent().add_child(actions)
		dog_name_input = LineEdit.new()
		dog_name_input.max_length = 40
		dog_name_input.placeholder_text = "小狗名字"
		dog_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(dog_name_input)
		dog_rename_button = Button.new()
		dog_rename_button.text = "保存名字"
		dog_rename_button.custom_minimum_size = Vector2(110, 44)
		dog_rename_button.pressed.connect(_rename_individual)
		actions.add_child(dog_rename_button)
	var filter: String = individual_filter.get_item_text(individual_filter.selected)
	for id: String in kennel.persistent_dogs:
		var dog: Dictionary = kennel.persistent_dogs[id]
		var state: String = DogView.status(dog)
		if filter != "全部小狗" and filter != state: continue
		character_list.add_item(dog.display_name + " · " + state)
		character_list.set_item_metadata(character_list.item_count - 1, id)
	if filter in ["全部小狗", "犬种收藏"]:
		for id: String in Normal.CHARACTERS:
			character_list.add_item(Normal.get_character(id).display_name + " · 犬种收藏")
			character_list.set_item_metadata(character_list.item_count - 1, "BREED:" + id)
	if character_list.item_count > 0:
		var selected: int = 0
		for index: int in character_list.item_count:
			if str(character_list.get_item_metadata(index)) in [selected_id, "BREED:" + selected_id]: selected = index
		character_list.select(selected)
		_select_character(selected)
	else:
		heading.text = "此分类暂无小狗"
		details.text = "可切换其他分类查看。"
		dog_name_input.hide(); dog_rename_button.hide(); build_button.disabled = true
	status_label.text = "永久小狗 %d 只 · 可出战 %d 只 · 研究点 %d" % [kennel.persistent_dogs.size(), DogService.eligible_ids(kennel).size(), ownership.store.state.data.currency.research_points] if loaded else ownership.error_message
	if loaded:
		var receipt_id: String = "SHELTER:%s:%d" % [kennel.profile_namespace, int(kennel.shelter_sequence) - 1]
		var receipt: Dictionary = kennel.individual_receipts.get(receipt_id, {})
		var shelter: String = "暂无收容记录。"
		if receipt.get("kind") == "SHELTER" and str(receipt.get("source_id", "")) in ["1", "2"]:
			shelter = "最近收容记录：第%d次补入%s只。" % [kennel.shelter_sequence, receipt.source_id]
		status_label.text += "\n" + shelter + "可出战不足两只时仅补足差额；重复打开不重复领取。"
	retry_button.visible = not loaded


func _show_individual(dog: Dictionary) -> void:
	var definition: Resource = Normal.get_character(dog.breed_template_id)
	heading.text = dog.display_name + " · " + DogView.status(dog)
	var history: Dictionary = dog.history
	var lines: PackedStringArray = ["犬种：" + definition.display_name, DogView.attributes(dog), DogView.description(dog), "",
		"个体 ID：" + dog.persistent_dog_id, "属性 Seed %d · 生成版本 %d · 配置 %d\n外观 Seed %d" % [dog.generation_seed, dog.generation_version, dog.generation_config_version, dog.visual_seed],
		"潜力了解 %d / 2 · 剩余休整 %d 次有效冒险" % [dog.reveal_progress, dog.rest_adventures_remaining], "",
		"个人记录：冒险 %d · 战斗 %d · 胜利 %d · 击败 %d · Boss经历 %d" % [history.runs, history.battles, history.victories, history.kills, history.boss_battles],
		"造成伤害 %d · 承受伤害 %d · 治疗 %d" % [history.damage_dealt, history.damage_taken, history.healing_done],
		"死亡 %d · 离队 %d · 逃跑 %d" % [history.deaths, history.dismissed, history.fled]]
	if dog.life_status == "MISSING":
		lines.append("失踪原因：" + ("队伍替换后失联" if dog.missing_reason == "DISMISSED" else "精神崩溃后逃离") + "。后续冒险的事件可寻找原个体，找回后先回犬舍休整。")
		lines.append("失踪来源：第%d章 · %s · 冒险 %s。" % [dog.missing_record.chapter, dog.missing_record.battle_id, dog.missing_record.run_id])
	if dog.life_status == "DEAD": lines.append("永久阵亡：第%d章 · %s · 原因 %s。此个体不能再次出战。" % [dog.death_record.chapter, dog.death_record.battle_id, dog.death_record.reason])
	if not dog.missing_record.is_empty() and dog.missing_record.recovered:
		lines.append("已从第%d章 · %s 找回原个体；原来的名字、属性与历史保留。" % [dog.missing_record.chapter, dog.missing_record.battle_id])
	var reason: String = DogService.deployment_error(dog)
	lines.append("可配置并参加下一次冒险。" if reason.is_empty() else reason)
	if dog.reveal_mask != 3:
		lines.append("潜力了解途径：共同完成战斗可了解一项未知潜力；营地观察占用一次主要行动。")
	lines.append("\n[b]冒险履历[/b]")
	if dog.adventure_history.is_empty(): lines.append("暂无个人冒险履历。")
	var outcomes: Dictionary = {"VICTORY": "胜利", "RETREATED": "撤离", "DEFEAT": "失败", "ABANDONED": "放弃"}
	for index: int in range(dog.adventure_history.size() - 1, -1, -1):
		var adventure: Dictionary = dog.adventure_history[index]
		var returned: String = "已归队" if adventure.returned else "未归队"
		if adventure.departure_reason == "DEAD": returned = "永久阵亡"
		elif adventure.departure_reason in ["DISMISSED", "FLED"]: returned = "替换后失踪" if adventure.departure_reason == "DISMISSED" else "逃离后失踪"
		lines.append("%s · 第%d章 · %s · 实参战 %d 场\n%s · %s" % [adventure.run_id, adventure.chapter, outcomes.get(adventure.outcome, adventure.outcome), adventure.battles, returned, "有效冒险" if adventure.valid_adventure else "无有效冒险进度"])
	details.text = "\n".join(lines)
	details.scroll_to_line(0)
	dog_name_input.show(); dog_rename_button.show()
	dog_name_input.text = dog.display_name
	dog_name_input.editable = dog.active_run_token.is_empty()
	dog_rename_button.disabled = not dog.active_run_token.is_empty()
	dog_rename_button.tooltip_text = "请在这只小狗返回犬舍后改名。" if dog_rename_button.disabled else "保存名字，不改变个体身份与出生属性。"
	build_button.disabled = not reason.is_empty()


func _rename_individual() -> void:
	if not ownership.open(): status_label.text = ownership.error_message; return
	var candidate: Dictionary = ownership.store.state.export_data()
	var error: String = DogService.rename(candidate.kennel_data, selected_id, dog_name_input.text)
	if not error.is_empty(): status_label.text = error; return
	candidate.revision += 1
	if not ownership.store.save_data(candidate): status_label.text = ownership.store.error_message; return
	refresh()

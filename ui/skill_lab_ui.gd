extends Control

signal closed()
signal researched(skill_id: String)

const Service = preload("res://meta/skill_research_service.gd")
const Store = preload("res://meta/meta_store.gd")
const Catalog = preload("res://meta/skill_research_catalog.gd")
const Tags = preload("res://skills/skill_synergy_tag.gd")
const ContentService = preload("res://meta/meta_content_research_service.gd")
@export var meta_save_path: String = "user://meta_state.json"
var research: Service
var content_research: ContentService
var current_kind: String = "skills"
var research_tabs: HBoxContainer
var title_label: Label
var page_buttons: Dictionary = {}
var skill_list: ItemList
var details: RichTextLabel
var heading: Label
var balance_label: Label
var status_label: Label
var research_button: Button
var cancel_button: Button
var back_button: Button
var retry_button: Button
var selected_id: String = ""
var pending_id: String = ""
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
	title_label = title
	title.text = "研究中心 · 永久研究" if content_research != null else "技能实验室 · 永久研究"
	title.add_theme_font_size_override("font_size", 26)
	column.add_child(title)
	research_tabs = HBoxContainer.new()
	research_tabs.visible = content_research != null
	column.add_child(research_tabs)
	for kind: String in ["skills", "traits", "cards"]:
		var tab: Button = _button(research_tabs, {"skills": "技能", "traits": "特质", "cards": "卡牌"}[kind])
		tab.pressed.connect(select_page.bind(kind))
		page_buttons[kind] = tab
	balance_label = Label.new()
	column.add_child(balance_label)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	column.add_child(body)
	skill_list = ItemList.new()
	skill_list.custom_minimum_size.x = 310
	skill_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	skill_list.add_theme_constant_override("v_separation", 12)
	skill_list.item_selected.connect(_select)
	skill_list.gui_input.connect(_list_key)
	body.add_child(skill_list)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	right.add_child(heading)
	details = RichTextLabel.new()
	details.bbcode_enabled = true
	details.selection_enabled = true
	details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_theme_font_size_override("normal_font_size", 17)
	right.add_child(details)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size.y = 44
	column.add_child(status_label)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	column.add_child(actions)
	var hint := Label.new()
	hint.text = "研究增加选择；新技能从下一局开始生效。"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(hint)
	retry_button = _button(actions, "重试读取")
	retry_button.pressed.connect(refresh)
	cancel_button = _button(actions, "取消研究")
	cancel_button.pressed.connect(cancel)
	research_button = _button(actions, "研究")
	research_button.pressed.connect(request_research)
	back_button = _button(actions, "返回")
	back_button.pressed.connect(close)
	if research == null: research = Service.new(Store.new(meta_save_path))
	refresh()


func _button(parent: Control, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(120, 44)
	parent.add_child(button)
	return button


func present() -> void:
	_return_focus = get_viewport().gui_get_focus_owner()
	pending_id = ""
	show()
	refresh()
	skill_list.ensure_current_is_visible.call_deferred()
	skill_list.grab_focus()


func refresh() -> void:
	var loaded: bool = research.open() if content_research == null else content_research.open()
	var ids: Array[String] = Catalog.ids() if content_research == null else ContentService.Catalog.ids(current_kind)
	var unlocked: Array[String] = research.unlocked_ids() if content_research == null else content_research.unlocked_ids(current_kind)
	balance_label.text = "永久研究点 %d     已拥有 %d / %d 项%s" % [research.points(), unlocked.size(), ids.size(), {"skills": "技能", "traits": "特质", "cards": "卡牌"}[current_kind]]
	skill_list.clear()
	var selected: int = 0
	for id: String in ids:
		var info: Dictionary = Catalog.entry(id, unlocked) if content_research == null else ContentService.Catalog.entry(current_kind, id, unlocked)
		skill_list.add_item(info.display_name + (" · 已拥有" if info.unlocked else " · %d 研究点" % info.research_cost))
		skill_list.set_item_metadata(skill_list.item_count - 1, id)
		if id == selected_id: selected = skill_list.item_count - 1
	skill_list.select(selected)
	_select(selected)
	skill_list.ensure_current_is_visible.call_deferred()
	retry_button.visible = not loaded
	if not loaded:
		status_label.text = research.error_message if content_research == null else content_research.error_message
		research_button.disabled = true


func _select(index: int) -> void:
	pending_id = ""
	cancel_button.hide()
	selected_id = str(skill_list.get_item_metadata(index))
	var info: Dictionary = preview_content(selected_id)
	heading.text = info.display_name + (" · 已拥有" if info.unlocked else " · 未解锁")
	var lines := PackedStringArray(["[b]内容效果[/b]", info.description, ""])
	if info.has("ap_cost"): lines.append("AP 消耗 %d     范围 %d" % [info.ap_cost, info.range])
	if info.has("cooldown"): lines.append("冷却 %d" % info.cooldown)
	lines.append("[b]相关机制[/b]")
	for key: String in ["setup_tags", "payoff_tags"]:
		for tag: int in info[key]: lines.append(("提供：" if key == "setup_tags" else "利用：") + Tags.display_name(tag) + " · " + Tags.describe(tag))
	lines.append("")
	lines.append({"skills": "全局解锁权限适用于普通角色；角色当前装备技能由本局配置决定。", "traits": "特质使用原有一个槽位；永久解锁不会额外增加槽位。", "cards": "卡牌属于队伍共享牌库；当前基础卡均已开放，无需重复研究。"}[current_kind])
	details.text = "\n".join(lines)
	details.scroll_to_line(0)
	status_label.text = info.reason
	research_button.text = "已拥有" if info.unlocked else "研究 · %d 点" % info.research_cost
	research_button.disabled = not info.can_research


func request_research() -> void:
	if research_button.disabled: return
	if pending_id.is_empty():
		var info: Dictionary = preview_content(selected_id)
		if not info.can_research: refresh(); return
		pending_id = selected_id
		status_label.text = "确认花费 %d 研究点研究「%s」？当前余额 %d。" % [info.research_cost, info.display_name, research.points()]
		research_button.text = "确认研究并保存"
		cancel_button.show()
		cancel_button.grab_focus()
		return
	var id: String = pending_id
	pending_id = ""
	research_button.disabled = true
	var success: bool = research.research(id) if content_research == null else content_research.research(current_kind, id)
	var message: String = "研究成功，已永久保存；下一次 Run 生效。" if success else (research.error_message if content_research == null else content_research.error_message)
	refresh()
	status_label.text = message
	if success: researched.emit(id)


func preview_content(id: String) -> Dictionary:
	return research.preview(id) if content_research == null else content_research.preview(current_kind, id)


func set_content_service(service: ContentService) -> void:
	content_research = service
	if is_instance_valid(research_tabs): research_tabs.show()
	if is_instance_valid(title_label): title_label.text = "研究中心 · 永久研究"


func select_page(kind: String) -> void:
	if content_research == null or not ContentService.Catalog.COSTS.has(kind): return
	current_kind = kind
	selected_id = ""
	pending_id = ""
	refresh()


func cancel() -> void:
	pending_id = ""
	_select(skill_list.get_selected_items()[0])
	research_button.grab_focus()


func close() -> void:
	pending_id = ""
	hide()
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree(): _return_focus.grab_focus()
	closed.emit()


func _list_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_HOME, KEY_END]:
		var index: int = 0 if event.keycode == KEY_HOME else skill_list.item_count - 1
		skill_list.select(index)
		_select(index)
		skill_list.ensure_current_is_visible()
		skill_list.accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		if pending_id.is_empty(): close()
		else: cancel()
		get_viewport().set_input_as_handled()

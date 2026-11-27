extends Control

signal confirm_requested(token: String)
signal closed()

const Config = preload("res://meta/meta_reward_config.gd")
const TITLES: Dictionary = {"VICTORY": "胜利 VICTORY", "RETREATED": "主动撤退 RETREATED", "DEFEAT": "失败 DEFEAT", "ABANDONED": "放弃 ABANDONED"}
var panel: PanelContainer
var title_label: Label
var amount_label: Label
var balance_label: Label
var details: RichTextLabel
var status_label: RichTextLabel
var confirm_button: Button
var close_button: Button
var run_token: String = ""
var _return_focus: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.7)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.105, 0.15, 1)
	style.border_color = Color(0.35, 0.5, 0.6, 1)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	title_label = _label(column)
	title_label.add_theme_font_size_override("font_size", 24)
	amount_label = _label(column)
	amount_label.add_theme_font_size_override("font_size", 28)
	amount_label.add_theme_color_override("font_color", Color(0.58, 0.9, 0.79))
	balance_label = _label(column)
	details = RichTextLabel.new()
	details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.selection_enabled = true
	details.add_theme_font_size_override("normal_font_size", 16)
	column.add_child(details)
	status_label = RichTextLabel.new()
	status_label.custom_minimum_size.y = 68
	status_label.add_theme_font_size_override("normal_font_size", 16)
	column.add_child(status_label)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	column.add_child(actions)
	close_button = _button(actions, "稍后领取 / 关闭")
	close_button.pressed.connect(close)
	confirm_button = _button(actions, "确认领取并保存")
	confirm_button.pressed.connect(func() -> void:
		if not confirm_button.disabled:
			confirm_button.disabled = true
			confirm_requested.emit(run_token))
	resized.connect(_layout)
	_layout()
	hide()


func present(record: Dictionary, balance: int, claimed: bool, message: String = "") -> void:
	if record.is_empty(): return
	_return_focus = get_viewport().gui_get_focus_owner()
	run_token = str(record.run_token)
	title_label.text = "永久奖励 · " + str(TITLES.get(record.run_outcome, record.run_outcome))
	amount_label.text = "研究点 Research Point +%d" % int(record.research_points)
	balance_label.text = "当前永久研究点：%d" % balance
	var b: Dictionary = record.breakdown
	var s: Dictionary = record.statistics
	var lines := PackedStringArray([
		"战斗奖励：%d 场 × %d = %d" % [s.battles_completed, Config.BATTLE, b.battles],
		"敌人奖励：%d 名 × %d = %d" % [s.enemies_defeated, Config.ENEMY, b.enemies],
		"事件奖励：%d 次 × %d = %d" % [s.events_seen, Config.EVENT, b.events],
		"招募奖励：%d 次 × %d = %d" % [s.dogs_recruited, Config.RECRUIT, b.recruitment],
		"通关奖励：%d" % b.victory,
		"基础合计：%d · 结果系数：%d%%（向下取整）" % [record.base_points, record.reward_percent],
	])
	if record.run_outcome == "DEFEAT": lines.append("失败探索奖励至少 %d 点。" % Config.DEFEAT_MINIMUM)
	if record.run_outcome == "ABANDONED": lines.append("主动放弃只记录统计，不发放研究点。")
	if record.debug_assisted: lines.append("DEBUG_ASSISTED · 使用过调试清场，领取记录保留此标记。")
	lines.append("研究点仅用于未来内容；本阶段不能消费，不影响本局属性。")
	details.text = "\n".join(lines)
	status_label.text = message if not message.is_empty() else ("已领取并保存；关闭或再次打开均不会重复发放。" if claimed else "确认前不增加永久余额；关闭后可从结算或组队界面继续领取。")
	confirm_button.disabled = claimed
	confirm_button.text = "已领取" if claimed else "确认领取并保存"
	show()
	_layout()
	if claimed: close_button.grab_focus()
	else: confirm_button.grab_focus()


func close() -> void:
	hide()
	closed.emit()
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree(): _return_focus.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _layout() -> void:
	if panel == null: return
	var extent := Vector2(minf(720, size.x - 40), minf(570, size.y - 40))
	panel.position = (size - extent) / 2
	panel.size = extent


func _label(parent: Node) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	parent.add_child(label)
	return label


func _button(parent: Node, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 44
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	return button

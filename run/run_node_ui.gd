extends Control

signal choice_selected(id: String)
signal member_selected(id: String)
signal skip_requested()
signal next_requested()
signal confirm_requested()
signal cancel_requested()

const Cards = preload("res://cards/card_catalog.gd")
const Tags = preload("res://skills/skill_synergy_tag.gd")
const Packages = preload("res://skills/skill_synergy_package.gd")
const Traits = preload("res://traits/trait_catalog.gd")
const Character = preload("res://characters/character_data.gd")
const RewardCard = preload("res://presentation/reward_card.gd")
const ROLE_NAMES := {"COMPLEMENT": "互补", "BRIDGE": "桥接", "WILDCARD": "探索"}

var choice_buttons: Array[Button] = []
var choice_labels: Array[RichTextLabel] = []
var member_buttons: Dictionary = {}
var skip_button: Button
var next_button: Button
var confirm_button: Button
var cancel_button: Button
var title_label: Label
var change_label: RichTextLabel
var scroll: ScrollContainer
var modal_panel: PanelContainer
var animation_settings: RefCounted
var generation: int = 0
var _confirmation_tween: Tween
var _confirmation_reference_speed: float = 1.0
var _pending_view: Callable
var _dispatching: bool = false
var _stopped: bool = false
var _pending_choice_id: String = ""
var _layout_queued: bool = false
var _hint: Label
var _members: HBoxContainer
var _choices: Container


func _ready() -> void:
	var background := ColorRect.new()
	background.color = Color(0.025, 0.04, 0.065, 0.72)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	modal_panel = PanelContainer.new()
	modal_panel.name = "NodeRewardModal"
	var frame: StyleBoxFlat = StyleBoxFlat.new()
	frame.bg_color = Color("101b2a")
	frame.border_color = Color("3c536a")
	frame.set_border_width_all(1)
	frame.set_corner_radius_all(12)
	for edge: String in ["left", "right", "top", "bottom"]: frame.set("content_margin_" + edge, 18.0)
	modal_panel.add_theme_stylebox_override("panel", frame)
	add_child(modal_panel)
	modal_panel.minimum_size_changed.connect(_queue_layout)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	modal_panel.add_child(column)
	title_label = _label(column, "节点奖励")
	title_label.add_theme_font_size_override("font_size", 26)
	_hint = _label(column, "")
	_hint.add_theme_font_size_override("font_size", 14)
	_members = HBoxContainer.new()
	_members.add_theme_constant_override("separation", 12)
	column.add_child(_members)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	column.add_child(scroll)
	var body_margin: MarginContainer = MarginContainer.new()
	body_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 12)
	body_margin.add_theme_constant_override("margin_right", 12)
	body_margin.add_theme_constant_override("margin_top", 18)
	body_margin.add_theme_constant_override("margin_bottom", 12)
	scroll.add_child(body_margin)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 16)
	body_margin.add_child(content)
	_choices = HBoxContainer.new()
	_choices.add_theme_constant_override("separation", 20)
	content.add_child(_choices)
	change_label = RichTextLabel.new()
	change_label.fit_content = true
	change_label.scroll_active = false
	change_label.selection_enabled = true
	content.add_child(change_label)
	change_label.hide()
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	column.add_child(actions)
	skip_button = _button(actions, "跳过节点")
	skip_button.pressed.connect(func() -> void:
		if _can_dispatch(skip_button): skip_requested.emit())
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	cancel_button = _button(actions, "取消替换")
	cancel_button.pressed.connect(func() -> void:
		if _can_dispatch(cancel_button): cancel_requested.emit())
	confirm_button = _button(actions, "确认替换")
	confirm_button.pressed.connect(func() -> void:
		if _can_dispatch(confirm_button): confirm_requested.emit())
	next_button = _button(actions, "返回路线")
	next_button.pressed.connect(func() -> void:
		if _can_dispatch(next_button): next_requested.emit())
	for button: Button in [skip_button, cancel_button, confirm_button, next_button]:
		button.size_flags_horizontal = Control.SIZE_SHRINK_END
		button.custom_minimum_size.x = 140
	_reset_actions()
	resized.connect(_layout_modal)
	visibility_changed.connect(_visibility_changed)
	_layout_modal()


func show_choices(title: String, description: String, choices: Array, members: Array = [], selected_member_id: String = "") -> void:
	if _stopped: return
	_begin_view()
	show()
	title_label.text = title
	_hint.text = description
	_clear(_members)
	if OS.get_environment("DOGDUNGEON_LEGACY_CHARACTER_FIXTURE") != "1": _configure_choice_layout(choices.size())
	_clear(_choices)
	choice_buttons.clear()
	choice_labels.clear()
	member_buttons.clear()
	change_label.hide()
	_choices.show()
	_reset_actions()
	skip_button.disabled = false
	for member: Dictionary in members:
		var member_id := String(member.id)
		var button := _button(_members, String(member.title))
		button.toggle_mode = true
		button.button_pressed = member_id == selected_member_id
		button.disabled = bool(member.get("disabled", false))
		button.pressed.connect(func() -> void:
			if _can_dispatch(button): member_selected.emit(member_id))
		member_buttons[member_id] = button
	_members.visible = not members.is_empty()
	for choice: Dictionary in choices:
		var id := String(choice.id)
		var button: RewardCard = RewardCard.new()
		_choices.add_child(button)
		button.configure_presentation(animation_settings)
		button.configure(String(choice.title), String(choice.get("description", "")), String(choice.get("tooltip", choice.get("description", ""))))
		button.disabled = bool(choice.get("disabled", false))
		button.set_meta("choice_id", id)
		button.pressed.connect(func() -> void:
			if _can_dispatch(button):
				_pending_choice_id = id
				choice_selected.emit(id))
		var details: RichTextLabel = button.details
		choice_buttons.append(button)
		choice_labels.append(details)
	scroll.scroll_vertical = 0


func show_card_offer(plan: Dictionary, deck: RefCounted, title: String = "卡牌奖励") -> void:
	var choices: Array[Dictionary] = []
	for slot: Dictionary in plan.get("slots", []):
		var card = Cards.get_card(String(slot.get("card_id", "")))
		if card == null: continue
		var requested := String(slot.get("requested_role", ""))
		var actual := String(slot.get("selected_role", ""))
		var role := String(ROLE_NAMES.get(actual, actual))
		if requested != actual:
			role = "%s → %s（回退）" % [ROLE_NAMES.get(requested, requested), role]
		var target_names := ["敌人", "空格", "友方", "自身"]
		var description: String = preload("res://combat/combat_scaling_calculator.gd").description_text(card, self)
		var text := "%s\n行动点：%d · 距离：%d\n目标：%s\n%s\n\n供给：%s\n利用：%s\n协同包：%s\n\n推荐原因：%s" % [role, card.ap_cost, card.range, target_names[card.target_type], description, _tags(card.setup_tags), _tags(card.payoff_tags), _tags(card.package_tags, true), slot.get("reason", "")]
		if actual == "COMPLEMENT": text += "\n实际联动：" + _tags(slot.get("matching_tags", []))
		if actual == "BRIDGE": text += "\n共享协同包：%s\n引入机制：%s" % [_tags(slot.get("shared_packages", []), true), _tags(slot.get("introduced_tags", []))]
		if actual == "RANDOM":
			text = "RANDOM · 等概率随机候选\n行动点：%d · 距离：%d\n目标：%s\n%s\n\n供给：%s\n利用：%s\n协同包：%s" % [card.ap_cost, card.range, target_names[card.target_type], description, _tags(card.setup_tags), _tags(card.payoff_tags), _tags(card.package_tags, true)]
		choices.append({"id": card.id, "title": card.display_name, "description": "行动点：%d · 距离：%d\n\n%s" % [card.ap_cost, card.range, description], "tooltip": text})
	show_choices(title, "共享牌库 %d 张 · 三选一或跳过 · 同名卡上限 %d 张 · 候选已锁定" % [deck.card_definition_ids.size(), deck.max_copy_per_card], choices)


func show_confirmation(text: String, choice_id: String = "") -> void:
	if _stopped: return
	_begin_view()
	_lock_choices()
	_choices.hide()
	change_label.text = text
	change_label.show()
	_reset_actions()
	confirm_button.show()
	cancel_button.show()
	confirm_button.disabled = false
	cancel_button.disabled = false
	skip_button.disabled = false
	_hint.text = "新特质尚未获得；确认替换后才生效，取消返回相同候选。"
	var finish: Callable = func() -> void:
		_choices.hide()
		change_label.show()
		_reset_actions()
		confirm_button.show()
		cancel_button.show()
		confirm_button.disabled = false
		cancel_button.disabled = false
		skip_button.disabled = false
	if not choice_id.is_empty():
		_choices.show()
		change_label.hide()
		_animate_confirmation(choice_id, finish)


func show_trait_offer(members: Array, recipient: RefCounted, plan: Dictionary) -> void:
	var receivers: Array[Dictionary] = []
	for member: RefCounted in members:
		if member.is_active and member.is_alive and member.current_hp > 0 and member.character_kind == Character.CharacterKind.NORMAL:
			receivers.append({"id": member.run_member_id, "title": member.display_name})
	var choices: Array[Dictionary] = []
	for slot: Dictionary in plan.get("slots", []):
		var definition = Traits.get_trait(String(slot.get("trait_id", "")))
		if definition == null: continue
		var requested := String(slot.get("requested_role", ""))
		var actual := String(slot.get("selected_role", ""))
		var role := String(ROLE_NAMES.get(actual, actual))
		if requested != actual: role = "%s → %s（回退）" % [ROLE_NAMES.get(requested, requested), role]
		var text := "%s\n%s\n\n供给：%s\n利用：%s\n协同包：%s\n\n推荐原因：%s" % [role, definition.description, _tags(definition.setup_tags), _tags(definition.payoff_tags), _tags(definition.package_tags, true), slot.get("reason", "")]
		if actual == "COMPLEMENT": text += "\n实际联动：" + _tags(slot.get("matching_tags", []))
		if actual == "BRIDGE": text += "\n共享协同包：%s\n引入机制：%s" % [_tags(slot.get("shared_packages", []), true), _tags(slot.get("introduced_tags", []))]
		choices.append({"id": definition.trait_id, "title": definition.display_name, "description": definition.description, "tooltip": text})
	var hint := "先选择一名存活普通成员，再选择特质；每名成员只有一个特质槽。"
	var recipient_id := ""
	if recipient != null:
		recipient_id = recipient.run_member_id
		hint = "%s · 当前特质：%s · 替换前需要确认 · 候选已锁定" % [recipient.display_name, _trait_name(recipient.trait_id)]
	show_choices("特质奖励", hint, choices, receivers, recipient_id)


func show_trait_confirmation(member: RefCounted, new_id: String) -> void:
	var old_trait = Traits.get_trait(member.trait_id)
	var new_trait = Traits.get_trait(new_id)
	_pending_choice_id = new_id
	show_confirmation("%s · 确认替换特质\n\n旧特质：%s\n%s\n\n↓\n\n新特质：%s\n%s\n\n确认后旧特质移除；取消可返回相同候选。" % [member.display_name, _trait_name(member.trait_id), old_trait.description if old_trait != null else "无", _trait_name(new_id), new_trait.description if new_trait != null else "无"], new_id)


func show_trait_change(change: Dictionary) -> void:
	if change.get("type", "") == "SKIP":
		show_change("跳过特质奖励 · 无补偿\n成员特质保持不变。")
	else:
		show_change("特质结果：%s → %s\n下一场战斗使用新的特质运行数据。" % [_trait_name(String(change.get("trait_before", ""))), _trait_name(String(change.get("trait_after", change.get("trait_id", ""))))], String(change.get("trait_after", change.get("trait_id", _pending_choice_id))), true)


func show_rest(members: Array, recipient: RefCounted, options: Array, camp: bool = false) -> void:
	var receivers: Array[Dictionary] = []
	for member: RefCounted in members:
		if member.is_active and member.is_alive and member.current_hp > 0 and member.character_kind == Character.CharacterKind.NORMAL:
			receivers.append({"id": member.run_member_id, "title": "%s · 生命 %d · 压力 %d · %s" % [member.display_name, member.current_hp, member.current_stress, "无腿伤" if preload("res://run/run_injury_state.gd").active(member).is_empty() else "腿伤"]})
	show_choices("休整节点", "全部免费，但只能选择一项。单体选项需先选成员；集体休整作用于全体存活成员。", options, receivers, recipient.run_member_id if recipient != null else "")
	if camp:
		title_label.text = "营地 · 选择一项行动"
		_hint.text = "治疗或稳定精神需先选择队员；也可搜集口粮。每个营地只能执行一次主要行动。"
		if options.any(func(option: Dictionary) -> bool: return option.id == "OBSERVE_COMPANION"):
			_hint.text = "先选择队员，可恢复、治疗、搜集口粮或观察未知潜力。每个营地只能执行一次主要行动。"
		if options.any(func(option: Dictionary) -> bool: return option.id == "TRAIN_CARD"):
			_hint.text = "恢复、搜集、训练和离队共用一次行动。治疗、观察和离队需先选定队员。"


func show_rest_change(change: Dictionary) -> void:
	if change.get("type", "") == "SKIP":
		show_change("跳过休整 · 无补偿\n生命与压力保持不变。")
		return
	if change.get("option_id", "") == "FORAGE":
		show_change("搜集口粮：食物 %d → %d（+%d）\n本次没有治疗或减压。" % [change.food_before, change.food_after, change.food_gained])
		return
	if change.has("attribute_observation"):
		show_change("已了解%s的一项潜力。生命、压力、伤势与资源保持不变。" % change.display_name)
		return
	if change.has("injury_change"):
		show_change("%s 的腿伤已治疗。\n移动惩罚解除；生命、压力及食物不变。" % change.display_name)
		return
	if change.has("card_id"):
		var card := Cards.get_card(change.card_id)
		show_change("演练完成 · 新增「%s」\n食物 %d → %d" % [card.display_name, change.food_before, change.food_after], change.card_id, true)
		return
	if change.has("dismissed_member_id"):
		show_change("%s 已离队，测试犬舍记为失踪。" % change.display_name)
		return
	var lines := PackedStringArray(["休整结果"])
	for row: Dictionary in change.get("member_changes", []):
		lines.append("%s\n生命：%d → %d（恢复 %d）\n压力：%d → %d（减少 %d）" % [row.get("display_name", row.get("run_member_id", "成员")), row.hp_before, row.hp_after, row.hp_restored, row.stress_before, row.stress_after, row.stress_removed])
	show_change("\n\n".join(lines))


func show_change(text: String, choice_id: String = "", acquired: bool = false) -> void:
	if _stopped: return
	_begin_view()
	_lock_choices()
	_choices.hide()
	change_label.text = text
	change_label.show()
	_hint.text = "本节点结果已确认。点击「返回路线」继续。"
	_reset_actions()
	next_button.disabled = false
	scroll.scroll_vertical = 0
	if acquired and not choice_id.is_empty():
		_choices.show()
		change_label.hide()
		next_button.disabled = true
		_animate_confirmation(choice_id, func() -> void:
			_choices.hide()
			change_label.show()
			next_button.disabled = false)


func _reset_actions() -> void:
	for button: Button in [skip_button, confirm_button, cancel_button, next_button]: button.disabled = true
	confirm_button.hide()
	cancel_button.hide()


func _lock_choices() -> void:
	for button: Button in choice_buttons: button.disabled = true
	for button: Button in member_buttons.values(): button.disabled = true


func _tags(values: Array, package: bool = false) -> String:
	var names := PackedStringArray()
	for value: int in values: names.append(Packages.display_name(value) if package else Tags.display_name(value))
	return "、".join(names) if not names.is_empty() else "无"


func _trait_name(id: String) -> String:
	var definition = Traits.get_trait(id)
	return definition.display_name if definition != null else "无特质"


func _label(parent: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _button(parent: Node, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.clip_text = true
	button.custom_minimum_size.y = 44
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	return button


func _clear(parent: Node) -> void:
	for child: Node in parent.get_children():
		if child.has_method("stop_presentation"): child.stop_presentation()
		parent.remove_child(child)
		child.queue_free()


func configure_presentation(settings: RefCounted) -> void:
	_disconnect_settings()
	animation_settings = settings
	if animation_settings != null and not _stopped: animation_settings.changed.connect(_settings_changed)
	for button: Button in choice_buttons:
		if button is RewardCard: button.configure_presentation(settings)


func presentation_busy() -> bool:
	return _pending_view.is_valid()


func active_tween_count() -> int:
	var count: int = 1 if _confirmation_tween != null and _confirmation_tween.is_valid() else 0
	for button: Button in choice_buttons:
		if button is RewardCard: count += button.interaction_tween_count()
	return count


func _layout_modal() -> void:
	_layout_queued = false
	if not is_instance_valid(modal_panel): return
	modal_panel.size = Vector2(minf(880, maxf(0, size.x - 40)), minf(560, size.y * 0.75))
	modal_panel.position = (size - modal_panel.size) * 0.5


func _queue_layout() -> void:
	if _layout_queued or not is_inside_tree(): return
	_layout_queued = true
	call_deferred("_layout_modal")


func _can_dispatch(button: Button) -> bool:
	if _stopped or _dispatching or presentation_busy() or button.disabled: return false
	_dispatching = true
	call_deferred("_release_dispatch", generation)
	return true


func _release_dispatch(token: int) -> void:
	if token == generation: _dispatching = false


func _begin_view() -> void:
	generation += 1
	_pending_view = Callable()
	if _confirmation_tween != null and _confirmation_tween.is_valid(): _confirmation_tween.kill()
	_confirmation_tween = null
	_dispatching = false
	for button: Button in choice_buttons:
		if is_instance_valid(button) and button is RewardCard: button.reset_presentation()


func _animate_confirmation(choice_id: String, finish: Callable) -> void:
	var selected: RewardCard
	for button: Button in choice_buttons:
		if String(button.get_meta("choice_id", "")) == choice_id: selected = button as RewardCard
	if selected == null or _stopped:
		finish.call()
		return
	_lock_choices()
	_reset_actions()
	selected.set_confirming(true)
	_pending_view = finish
	var seconds: float = 0.15 if animation_settings == null else animation_settings.duration(0.15)
	if seconds <= 0:
		_finish_confirmation(generation)
		return
	_confirmation_reference_speed = 1.0 if animation_settings == null else animation_settings.speed
	var token: int = generation
	_confirmation_tween = create_tween()
	_confirmation_tween.tween_method(func(progress: float) -> void:
		if generation != token: return
		selected.visual_root.scale = Vector2.ONE * (1.0 + 0.08 * sin(PI * progress))
		for button: Button in choice_buttons:
			if button != selected and button is RewardCard:
				button.visual_root.modulate.a = 1.0 - 0.65 * progress, 0.0, 1.0, seconds)
	_confirmation_tween.finished.connect(_finish_confirmation.bind(token), CONNECT_ONE_SHOT)


func _finish_confirmation(token: int) -> void:
	if token != generation or not _pending_view.is_valid() or _stopped or not is_visible_in_tree(): return
	var finish: Callable = _pending_view
	_pending_view = Callable()
	if _confirmation_tween != null and _confirmation_tween.is_valid(): _confirmation_tween.kill()
	_confirmation_tween = null
	for button: Button in choice_buttons:
		if button is RewardCard: button.reset_presentation()
	finish.call()


func _settings_changed() -> void:
	if animation_settings.should_skip():
		_finish_confirmation(generation)
	elif _confirmation_tween != null and _confirmation_tween.is_valid():
		_confirmation_tween.set_speed_scale(animation_settings.speed / _confirmation_reference_speed)


func _visibility_changed() -> void:
	if not is_visible_in_tree(): _begin_view()


func _disconnect_settings() -> void:
	if animation_settings != null and animation_settings.changed.is_connected(_settings_changed):
		animation_settings.changed.disconnect(_settings_changed)


func shutdown() -> void:
	_stopped = true
	_begin_view()
	_disconnect_settings()
	for button: Button in choice_buttons:
		if button is RewardCard: button.stop_presentation()
	_lock_choices()
	_reset_actions()


func _exit_tree() -> void:
	shutdown()


func _configure_choice_layout(count: int) -> void:
	var grid: bool = count > 3
	if grid == (_choices is GridContainer): return
	var parent: Node = _choices.get_parent()
	var index: int = _choices.get_index()
	_clear(_choices)
	parent.remove_child(_choices)
	_choices.queue_free()
	if grid:
		var next: GridContainer = GridContainer.new()
		next.columns = 2
		next.add_theme_constant_override("h_separation", 16)
		next.add_theme_constant_override("v_separation", 12)
		_choices = next
	else:
		_choices = HBoxContainer.new()
		_choices.add_theme_constant_override("separation", 20)
	_choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(_choices)
	parent.move_child(_choices, index)

extends Control

signal member_selected(member_id: String)
signal skill_selected(skill_id: String)
signal replacement_confirmed(slot_index: int)
signal replacement_cancelled()
signal skip_requested()
signal next_requested()

const RunMember = preload("res://run/run_party_member_state.gd")
const NormalCatalog = preload("res://characters/normal_character_catalog.gd")
const Character = preload("res://characters/character_data.gd")
const Loadout = preload("res://characters/character_loadout.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Skill = preload("res://skills/skill_data.gd")
const SkillUI = preload("res://ui/skill_ui.gd")
const Scaling = preload("res://combat/combat_scaling_calculator.gd")
const Player = preload("res://scripts/test_unit.gd")
const RewardCard = preload("res://presentation/reward_card.gd")
const Tags = preload("res://skills/skill_synergy_tag.gd")
const Packages = preload("res://skills/skill_synergy_package.gd")
const ROLE_NAMES: Dictionary = {"COMPLEMENT": "联动", "BRIDGE": "拓展", "DIVERSITY": "多样性", "WILDCARD": "探索"}

var recipient_buttons: Array[Button] = []
var offer_buttons: Array[Button] = []
var offer_labels: Array[RichTextLabel] = []
var replacement_buttons: Array[Button] = []
var confirm_button: Button
var cancel_button: Button
var skip_button: Button
var next_button: Button
var scroll: ScrollContainer
var change_label: RichTextLabel
var title_label: Label
var modal_panel: PanelContainer
var animation_settings: RefCounted
var generation: int = 0
var _confirmation_tween: Tween
var _confirmation_reference_speed: float = 1.0
var _pending_view: Callable
var _dispatching: bool = false
var _stopped: bool = false
var _pending_skill_id: String = ""
var _layout_queued: bool = false

var _hint_label: Label
var _member_row: HBoxContainer
var _offer_row: HBoxContainer
var _replacement_column: VBoxContainer
var _replacement_row: HBoxContainer
var _replacement_new_label: RichTextLabel
var _replacement_hint: Label
var _preview_source: Player
var _selected_slot: int = -1


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_source = Player.new()
	_preview_source.visible = false
	add_child(_preview_source)
	_build_ui()
	_reset_actions()
	resized.connect(_layout_modal)
	visibility_changed.connect(_visibility_changed)
	_layout_modal()


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color(0.025, 0.04, 0.065, 0.72)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	modal_panel = PanelContainer.new()
	modal_panel.name = "RewardModal"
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
	title_label = _label(column, "战后技能奖励")
	title_label.add_theme_font_size_override("font_size", 26)
	_hint_label = _label(column, "先选择一只存活成员，再选择技能；可跳过本场奖励。")
	_hint_label.add_theme_font_size_override("font_size", 14)
	_member_row = HBoxContainer.new()
	_member_row.add_theme_constant_override("separation", 12)
	column.add_child(_member_row)
	scroll = ScrollContainer.new()
	scroll.name = "RewardScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
	_offer_row = HBoxContainer.new()
	_offer_row.add_theme_constant_override("separation", 20)
	content.add_child(_offer_row)
	_replacement_column = VBoxContainer.new()
	_replacement_column.add_theme_constant_override("separation", 12)
	content.add_child(_replacement_column)
	_replacement_hint = _label(_replacement_column, "选择一个旧技能槽，再确认替换。")
	_replacement_new_label = _rich_text(_replacement_column)
	_replacement_new_label.add_theme_font_size_override("normal_font_size", 14)
	_replacement_row = HBoxContainer.new()
	_replacement_row.add_theme_constant_override("separation", 20)
	_replacement_column.add_child(_replacement_row)
	change_label = _rich_text(content)
	change_label.name = "RewardChange"
	_offer_row.hide()
	_replacement_column.hide()
	change_label.hide()
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	column.add_child(actions)
	skip_button = _button(actions, "跳过奖励")
	skip_button.name = "SkipReward"
	skip_button.pressed.connect(func() -> void:
		if _can_dispatch(skip_button): skip_requested.emit())
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	cancel_button = _button(actions, "取消替换")
	cancel_button.name = "CancelReplacement"
	cancel_button.pressed.connect(func() -> void:
		if _can_dispatch(cancel_button): replacement_cancelled.emit())
	confirm_button = _button(actions, "确认替换")
	confirm_button.name = "ConfirmReplacement"
	confirm_button.pressed.connect(_confirm_replacement)
	next_button = _button(actions, "返回路线")
	next_button.name = "NextRoom"
	next_button.pressed.connect(func() -> void:
		if _can_dispatch(next_button): next_requested.emit())
	for button: Button in [skip_button, cancel_button, confirm_button, next_button]:
		button.size_flags_horizontal = Control.SIZE_SHRINK_END
		button.custom_minimum_size.x = 140


func show_members(members: Array) -> void:
	if _stopped: return
	_begin_view()
	show()
	title_label.text = "战后技能奖励 · 选择成员"
	_hint_label.text = "先选择一只存活成员，再选择技能；死亡成员不能获得技能。跳过奖励无补偿。"
	_clear_children(_member_row)
	recipient_buttons.clear()
	_clear_children(_offer_row)
	offer_buttons.clear()
	offer_labels.clear()
	_clear_children(_replacement_row)
	replacement_buttons.clear()
	_selected_slot = -1
	_member_row.show()
	_offer_row.hide()
	_replacement_column.hide()
	change_label.hide()
	_reset_actions()
	skip_button.disabled = false
	for candidate: Variant in members:
		if not candidate is RunMember: continue
		var member: RunMember = candidate
		var button := _button(_member_row, member.display_name + (" · 离队" if not member.is_active else (" · 存活" if member.is_alive and member.current_hp > 0 else " · 阵亡")))
		button.name = "Recipient" + member.run_member_id
		button.set_meta("run_member_id", member.run_member_id)
		button.toggle_mode = true
		var eligible: bool = member.is_active and member.is_alive and member.current_hp > 0 and member.character_kind == Character.CharacterKind.NORMAL
		button.set_meta("eligible", eligible)
		button.disabled = not eligible
		button.pressed.connect(func() -> void:
			if _can_dispatch(button): member_selected.emit(String(button.get_meta("run_member_id", ""))))
		recipient_buttons.append(button)
		button.tooltip_text = "生命 %d · 压力 %d\n%s" % [member.current_hp, member.current_stress, _build_text(member.active_skill_ids)]
	scroll.scroll_vertical = 0


func show_offer(member: RunMember, plan: Dictionary) -> void:
	if _stopped: return
	_begin_view()
	show()
	title_label.text = "战后技能奖励 · " + member.display_name
	_hint_label.text = "选择技能填入首个空槽；三个技能槽已满时需确认替换。候选由本次奖励计划提供。"
	if plan.get("insufficient_candidates", false):
		_hint_label.text += " 合法候选不足三个，仅展示剩余选项。"
	_refresh_preview(member)
	_clear_children(_offer_row)
	offer_buttons.clear()
	offer_labels.clear()
	_selected_slot = -1
	_member_row.visible = not recipient_buttons.is_empty()
	_offer_row.show()
	_replacement_column.hide()
	change_label.hide()
	_reset_actions()
	skip_button.disabled = false
	for button: Button in recipient_buttons:
		button.disabled = not bool(button.get_meta("eligible", false))
		button.button_pressed = String(button.get_meta("run_member_id", "")) == member.run_member_id
	for slot: Dictionary in plan.get("slots", []):
		var skill: Skill = Skills.get_skill(String(slot.get("skill_id", ""))) as Skill
		if skill == null: continue
		var button: RewardCard = RewardCard.new()
		_offer_row.add_child(button)
		button.configure_presentation(animation_settings)
		button.configure(skill.display_name, _skill_front(skill), _skill_text(skill) + "\n\n" + _reason_text(slot))
		button.name = "Offer%d" % offer_buttons.size()
		button.set_meta("skill_id", skill.id)
		button.pressed.connect(func() -> void:
			if _can_dispatch(button):
				_pending_skill_id = String(button.get_meta("skill_id", ""))
				skill_selected.emit(_pending_skill_id))
		offer_buttons.append(button)
		var details: RichTextLabel = button.details
		details.name = "OfferDetails%d" % offer_labels.size()
		offer_labels.append(details)
	scroll.scroll_vertical = 0


func show_replacement(member: RunMember, new_skill_id: String) -> void:
	if _stopped: return
	_begin_view()
	_pending_skill_id = new_skill_id
	show()
	title_label.text = "技能槽已满 · 确认替换"
	_hint_label.text = "%s：新技能尚未加入构筑。取消后回到原候选，跳过奖励无补偿。" % member.display_name
	_refresh_preview(member)
	_clear_children(_replacement_row)
	replacement_buttons.clear()
	_selected_slot = -1
	_lock_buttons()
	_member_row.hide()
	_offer_row.hide()
	_replacement_column.show()
	change_label.hide()
	_reset_actions()
	skip_button.disabled = false
	cancel_button.disabled = false
	_replacement_hint.hide()
	var new_skill: Skill = Skills.get_skill(new_skill_id) as Skill
	_replacement_new_label.text = "尚未获得：%s · 选择一个旧技能槽，再点击「确认替换」。" % (new_skill.display_name if new_skill != null else "技能定义不可用")
	for index: int in Loadout.ACTIVE_SKILL_CAPACITY:
		var old_id: String = member.active_skill_ids[index] if index < member.active_skill_ids.size() else ""
		var old_skill: Skill = Skills.get_skill(old_id) as Skill
		var button: RewardCard = RewardCard.new()
		_replacement_row.add_child(button)
		button.configure_presentation(animation_settings)
		button.configure("替换槽 %d · %s" % [index + 1, _skill_name(old_id)], _skill_front(old_skill) if old_skill != null else "空槽", _skill_text(old_skill) if old_skill != null else "空槽")
		button.name = "ReplaceSlot%d" % index
		button.toggle_mode = true
		button.disabled = old_skill == null
		button.set_meta("eligible", old_skill != null)
		button.set_meta("slot_index", index)
		button.pressed.connect(_select_replacement.bind(index))
		replacement_buttons.append(button)
	scroll.scroll_vertical = 0
	var finish: Callable = func() -> void:
		_offer_row.hide()
		_replacement_column.show()
		_reset_actions()
		skip_button.disabled = false
		cancel_button.disabled = false
		for button: Button in replacement_buttons:
			button.disabled = not bool(button.get_meta("eligible", false))
	if not offer_buttons.is_empty():
		_replacement_column.hide()
		_offer_row.show()
		_reset_actions()
		_animate_confirmation(new_skill_id, finish)


func show_change(change: Dictionary) -> void:
	if _stopped: return
	_begin_view()
	show()
	title_label.text = "本场奖励结果"
	_hint_label.text = "构筑结果已确认。点击「返回路线」选择下一节点。"
	_lock_buttons()
	_offer_row.hide()
	_replacement_column.hide()
	change_label.show()
	_reset_actions()
	next_button.disabled = false
	var lines := PackedStringArray()
	var member_name: String = String(change.get("display_name", ""))
	if not member_name.is_empty(): lines.append("成员：" + member_name)
	var new_name := _skill_name(String(change.get("skill_id", "")))
	var slot_index: int = int(change.get("slot_index", -1))
	match String(change.get("type", "")):
		"ADD": lines.append("新增：%s · 技能槽 %d" % [new_name, slot_index + 1])
		"REPLACE": lines.append("替换：%s → %s · 技能槽 %d" % [_skill_name(String(change.get("replaced_skill_id", ""))), new_name, slot_index + 1])
		"SKIP": lines.append("跳过奖励 · 无补偿")
	var requested: String = String(change.get("requested_role", ""))
	var selected: String = String(change.get("selected_role", ""))
	if not selected.is_empty():
		lines.append("候选角色：%s%s" % [_role_text(selected), "（由 %s 回退）" % _role_text(requested) if requested != selected else ""])
	lines.append("\n变更前技能：\n" + _build_text(change.get("build_before", [])))
	lines.append(_edges_text(change.get("direct_edges_before", [])))
	lines.append("\n变更后技能：\n" + _build_text(change.get("build_after", [])))
	lines.append(_edges_text(change.get("direct_edges_after", [])))
	lines.append("\n直接联动数量仅描述实际标签关系，不代表构筑强弱。")
	change_label.text = "\n".join(lines)
	change_label.tooltip_text = change_label.text
	var kind: String = String(change.get("type", ""))
	if kind == "SKIP":
		change_label.text = "跳过奖励 · 无补偿\n技能保持不变。点击「返回路线」继续。"
	if kind in ["ADD", "REPLACE"]:
		change_label.text = ("新增：" + new_name) if kind == "ADD" else ("替换：%s → %s" % [_skill_name(String(change.get("replaced_skill_id", ""))), new_name])
		if not member_name.is_empty(): change_label.text += "\n成员：" + member_name
		change_label.text += "\n下一场战斗使用更新后的技能。"
		if not offer_buttons.is_empty():
			_offer_row.show()
			change_label.hide()
			next_button.disabled = true
			_animate_confirmation(String(change.get("skill_id", _pending_skill_id)), func() -> void:
				_offer_row.hide()
				change_label.show()
				next_button.disabled = false)
	scroll.scroll_vertical = 0


func _skill_front(skill: Skill) -> String:
	return "行动点：%d · 冷却：%d\n范围：%d\n%s" % [skill.ap_cost, skill.cooldown, skill.range, Scaling.description_text(skill, _preview_source)]


func _refresh_preview(member: RunMember) -> void:
	_preview_source.character_data = preload("res://meta/persistent_dog_record.gd").character(member.persistent_dog_snapshot) if not member.persistent_dog_snapshot.is_empty() else NormalCatalog.get_character(member.template_id)
	_preview_source.set_meta("hide_damage_estimate", not member.persistent_dog_snapshot.is_empty())
	var configuration := Loadout.new()
	configuration.active_skill_ids = member.active_skill_ids.duplicate()
	configuration.trait_id = member.trait_id
	_preview_source.loadout = configuration
	_preview_source.hp = member.current_hp
	_preview_source.stress = member.current_stress


func _skill_text(skill: Skill) -> String:
	return SkillUI.skill_tooltip(skill, _preview_source) + "\n供给 Setup：%s\n利用 Payoff：%s\n协同包 Package：%s" % [_tag_text(skill.setup_tags), _tag_text(skill.payoff_tags), _tag_text(skill.package_tags, true)]


func _reason_text(slot: Dictionary) -> String:
	var selected: String = String(slot.get("selected_role", ""))
	if selected == "RANDOM": return "RANDOM · 等概率随机候选"
	var lines := PackedStringArray(["推荐原因 · " + _role_text(selected), String(slot.get("reason", ""))])
	var requested: String = String(slot.get("requested_role", selected))
	if requested != selected: lines.append("由 %s 回退" % _role_text(requested))
	match selected:
		"COMPLEMENT":
			for pair: Dictionary in slot.get("matching_pairs", []):
				lines.append("%s → %s：%s" % [_skill_name(String(pair.get("setup_skill_id", ""))), _skill_name(String(pair.get("payoff_skill_id", ""))), _tag_text(pair.get("tags", []))])
		"BRIDGE":
			lines.append("共享协同包：" + _tag_text(slot.get("shared_packages", []), true))
			lines.append("引入新机制：" + _tag_text(slot.get("introduced_tags", [])))
		"WILDCARD": lines.append("探索新方向。")
	return "\n".join(lines)


func _select_replacement(slot_index: int) -> void:
	if presentation_busy() or _stopped: return
	if slot_index < 0 or slot_index >= replacement_buttons.size() or replacement_buttons[slot_index].disabled: return
	_selected_slot = slot_index
	for index: int in replacement_buttons.size():
		replacement_buttons[index].button_pressed = index == slot_index
		if replacement_buttons[index] is RewardCard: replacement_buttons[index].set_selected(index == slot_index)
	confirm_button.disabled = false
	_replacement_hint.text = "已选技能槽 %d；确认后旧技能移除，新技能占据同一槽。" % (slot_index + 1)


func _confirm_replacement() -> void:
	if _selected_slot >= 0 and _can_dispatch(confirm_button):
		replacement_confirmed.emit(_selected_slot)


func _reset_actions() -> void:
	for button: Button in [confirm_button, cancel_button, skip_button, next_button]:
		button.disabled = true


func _lock_buttons() -> void:
	for buttons: Array[Button] in [recipient_buttons, offer_buttons, replacement_buttons]:
		for button: Button in buttons: button.disabled = true


func _role_text(role: String) -> String:
	if role == "RANDOM": return "随机 · RANDOM"
	return "%s · %s" % [ROLE_NAMES.get(role, "未指定"), role]


func _skill_name(skill_id: String) -> String:
	var skill: Skill = Skills.get_skill(skill_id) as Skill
	return skill.display_name if skill != null else ("空槽" if skill_id.is_empty() else "未知技能")


func _build_text(skill_ids: Array) -> String:
	var lines := PackedStringArray()
	for index: int in skill_ids.size(): lines.append("槽 %d：%s" % [index + 1, _skill_name(String(skill_ids[index]))])
	return "\n".join(lines) if not lines.is_empty() else "未选择成员"


func _tag_text(values: Array, package: bool = false) -> String:
	var names := PackedStringArray()
	for value: int in values: names.append(Packages.display_name(value) if package else Tags.display_name(value))
	return "、".join(names) if not names.is_empty() else "无"


func _edges_text(edges: Array) -> String:
	var lines := PackedStringArray(["直接联动：%d 对" % edges.size()])
	for edge: Dictionary in edges:
		if edge.has("skill_a") and edge.has("skill_b"):
			lines.append("%s ↔ %s：%s" % [_skill_name(String(edge.skill_a)), _skill_name(String(edge.skill_b)), _tag_text(edge.get("tags", []))])
		elif edge.has("setup_skill_id") and edge.has("payoff_skill_id"):
			lines.append("%s → %s：%s" % [_skill_name(String(edge.setup_skill_id)), _skill_name(String(edge.payoff_skill_id)), _tag_text(edge.get("tags", []))])
	return "\n".join(lines)


func _card(parent: Control) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.105, 0.15, 1)
	style.border_color = Color(0.3, 0.38, 0.47, 1)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	return column


func _label(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _rich_text(parent: Control) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.fit_content = true
	label.scroll_active = false
	label.selection_enabled = true
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("normal_font_size", 16)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.clip_text = true
	button.custom_minimum_size.y = 44
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	return button


func _clear_children(parent: Node) -> void:
	for child: Node in parent.get_children():
		if child.has_method("stop_presentation"): child.stop_presentation()
		parent.remove_child(child)
		child.queue_free()


func configure_presentation(settings: RefCounted) -> void:
	_disconnect_settings()
	animation_settings = settings
	if animation_settings != null and not _stopped: animation_settings.changed.connect(_settings_changed)
	for button: Button in offer_buttons + replacement_buttons:
		if button is RewardCard: button.configure_presentation(settings)


func presentation_busy() -> bool:
	return _pending_view.is_valid()


func active_tween_count() -> int:
	var count: int = 1 if _confirmation_tween != null and _confirmation_tween.is_valid() else 0
	for button: Button in offer_buttons + replacement_buttons:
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
	for button: Button in offer_buttons + replacement_buttons:
		if is_instance_valid(button) and button is RewardCard: button.reset_presentation()


func _animate_confirmation(skill_id: String, finish: Callable) -> void:
	var selected: RewardCard
	for button: Button in offer_buttons:
		if String(button.get_meta("skill_id", "")) == skill_id: selected = button as RewardCard
	if selected == null or _stopped:
		finish.call()
		return
	_lock_buttons()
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
		for button: Button in offer_buttons:
			if button != selected and button is RewardCard:
				button.visual_root.modulate.a = 1.0 - 0.65 * progress, 0.0, 1.0, seconds)
	_confirmation_tween.finished.connect(_finish_confirmation.bind(token), CONNECT_ONE_SHOT)


func _finish_confirmation(token: int) -> void:
	if token != generation or not _pending_view.is_valid() or _stopped or not is_visible_in_tree(): return
	var finish: Callable = _pending_view
	_pending_view = Callable()
	if _confirmation_tween != null and _confirmation_tween.is_valid(): _confirmation_tween.kill()
	_confirmation_tween = null
	for button: Button in offer_buttons:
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
	for button: Button in offer_buttons + replacement_buttons:
		if button is RewardCard: button.stop_presentation()
	_lock_buttons()
	_reset_actions()


func _exit_tree() -> void:
	shutdown()

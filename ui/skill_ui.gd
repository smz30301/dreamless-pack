extends PanelContainer

const Skill = preload("res://skills/skill_data.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Scaling = preload("res://combat/combat_scaling_calculator.gd")
const Traits = preload("res://traits/trait_resolver.gd")
const TraitData = preload("res://traits/trait_data.gd")
const SpecialRules = preload("res://characters/special/special_rule_resolver.gd")
const SpecialRuleData = preload("res://characters/special/special_rule_data.gd")
const FAMILIES: Array[String] = ["防御", "武技", "暗杀", "奥术", "支援", "控制", "通用"]
const TRIGGERS: Array[String] = ["无", "自身回合开始", "自身回合结束", "受到直接伤害前", "受到直接伤害后", "造成直接伤害前", "获得压力前", "完成治疗后", "主动移动后", "相邻友军受到伤害后", "治疗计算前", "奥术技能数值计算前", "真实减压后", "合法推拉前", "主动技能数字效果前"]
const STATUS_NAMES: Dictionary = {"guard": "护盾", "vulnerable": "易伤", "weak": "虚弱", "rooted": "定身", "enraged": "狂怒", "panicked": "恐慌", "braced": "稳固", "inspired": "鼓舞", "disrupted": "扰乱"}

signal skill_clicked(skill: Resource)
var buttons: Array[Button] = []
var trait_label: Label
var animation_settings: RefCounted
var _selection_strengths: Array[float] = [0.0, 0.0, 0.0]
var _selected_targets: Array[bool] = [false, false, false]
var _selection_tweens: Dictionary = {}
var _reference_speeds: Dictionary = {}
var _presentation_stopped: bool = false


func _ready() -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	add_child(column)
	var row := HBoxContainer.new()
	column.add_child(row)
	for index in range(3):
		var button := Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 14)
		button.custom_minimum_size.y = 44
		row.add_child(button)
		buttons.append(button)
		button.set_meta("presentation_selected", false)
		_apply_selection(0.0, index)
		button.pressed.connect(func() -> void:
			if not _presentation_stopped and not button.disabled and button.has_meta("skill"):
				skill_clicked.emit(button.get_meta("skill")))
	trait_label = Label.new()
	trait_label.text = "特质：无"
	trait_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	trait_label.add_theme_font_size_override("font_size", 12)
	column.add_child(trait_label)


func refresh(actor: Node2D, active: bool, availability: Dictionary, selected: Resource) -> void:
	var skills: Array = actor.get_skill_slots() if is_instance_valid(actor) and actor.has_method("get_skill_slots") else []
	var fixed: bool = is_instance_valid(actor) and actor.has_method("is_special_character") and actor.is_special_character()
	trait_label.text = "特质：无"
	trait_label.tooltip_text = ""
	if not skills.is_empty() and actor.loadout != null and not actor.loadout.trait_id.is_empty():
		var trait_definition: Resource = actor.get_trait()
		if trait_definition != null:
			trait_label.text = "特质：%s · %s" % [trait_definition.display_name, "本周期已触发" if actor.trait_runtime.used else "可触发"]
			trait_label.tooltip_text = trait_tooltip(trait_definition) + "\n累计触发：%d 次" % actor.trait_runtime.trigger_count
	if fixed:
		var lines := PackedStringArray(["SPECIAL · 固定配置（技能与特质不可更换）"])
		var details := PackedStringArray()
		if actor.get_trait() != null:
			lines.append("固定" + trait_label.text)
			details.append(trait_label.tooltip_text)
		for metadata: Dictionary in SpecialRules.get_rule_metadata(actor):
			if metadata.scope == SpecialRuleData.Scope.BATTLE and metadata.polarity == SpecialRuleData.Polarity.BENEFIT:
				if metadata.type == SpecialRuleData.RuleType.TRAIT_REFERENCE and actor.get_trait() != null and metadata.parameters.get("trait_id", "") == actor.loadout.trait_id:
					continue
				lines.append("独有能力：" + metadata.name)
				details.append(metadata.description)
		trait_label.text = " · ".join(lines)
		trait_label.tooltip_text = "\n".join(details)
	for index in buttons.size():
		var button := buttons[index]
		if button.has_meta("skill"):
			button.remove_meta("skill")
		button.disabled = true
		button.text = "技能槽 %d · 等待小狗回合" % (index + 1)
		button.tooltip_text = "SPECIAL 固定技能，不可更换；技能不进入共享牌库。" if fixed else "普通角色可配置三个主动技能；技能不进入共享牌库。"
		if index >= skills.size() or skills[index] == null:
			if not skills.is_empty():
				button.text = "技能槽 %d · 空" % (index + 1)
			_set_selected(index, false, true)
			continue
		var skill: Resource = skills[index]
		var reason: String = availability.get(skill.id, "暂不可用") if active else "等待小狗回合"
		var cd: int = actor.skill_cooldowns.get(skill.id, 0)
		button.set_meta("skill", skill)
		button.disabled = _presentation_stopped or not reason.is_empty()
		var chosen: bool = selected == skill and active and not button.disabled
		_set_selected(index, chosen, button.disabled)
		button.text = "%s%s · %d 行动点\n%s" % ["固定技能：" if fixed else "技能：", skill.display_name, skill.ap_cost, "已选中" if chosen else ("冷却 %d" % cd if cd > 0 else ("就绪" if reason.is_empty() else reason))]
		button.tooltip_text = ("SPECIAL · 固定配置\n" if fixed else "") + skill_tooltip(skill, actor)


func configure_presentation(settings: RefCounted) -> void:
	_disconnect_settings()
	animation_settings = settings
	if animation_settings != null and not _presentation_stopped:
		animation_settings.changed.connect(_on_settings_changed)
	_on_settings_changed()


func selection_strength(index: int) -> float:
	return _selection_strengths[index] if index >= 0 and index < _selection_strengths.size() else 0.0


func interaction_tween_count() -> int:
	var count: int = 0
	for tween: Tween in _selection_tweens.values():
		if tween != null and tween.is_valid(): count += 1
	return count


func _set_selected(index: int, value: bool, immediate: bool = false) -> void:
	buttons[index].set_meta("presentation_selected", value)
	if _selected_targets[index] == value and not immediate: return
	_selected_targets[index] = value
	_kill_selection_tween(index)
	var target: float = 1.0 if value else 0.0
	var seconds: float = 0.12 if animation_settings == null else float(animation_settings.duration(0.12))
	if immediate or _presentation_stopped or not is_inside_tree() or seconds <= 0.0:
		_apply_selection(target, index)
		return
	_reference_speeds[index] = 1.0 if animation_settings == null else float(animation_settings.speed)
	var tween: Tween = create_tween()
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_method(_apply_selection.bind(index), _selection_strengths[index], target, seconds)
	_selection_tweens[index] = tween


func _apply_selection(strength: float, index: int) -> void:
	_selection_strengths[index] = strength
	if index >= buttons.size(): return
	var style := StyleBoxFlat.new()
	style.bg_color = Color("263343").lerp(Color("31536a"), strength)
	style.border_color = Color("536377").lerp(Color("83edf5"), strength)
	style.set_border_width_all(2)
	style.set_corner_radius_all(5)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	buttons[index].add_theme_stylebox_override("normal", style)
	buttons[index].add_theme_stylebox_override("focus", style)
	var hover: StyleBoxFlat = style.duplicate()
	hover.bg_color = style.bg_color.lightened(0.08)
	buttons[index].add_theme_stylebox_override("hover", hover)
	var pressed: StyleBoxFlat = style.duplicate()
	pressed.bg_color = style.bg_color.darkened(0.08)
	buttons[index].add_theme_stylebox_override("pressed", pressed)
	var disabled: StyleBoxFlat = style.duplicate()
	disabled.bg_color = Color("252b34")
	disabled.border_color = Color("414954")
	buttons[index].add_theme_stylebox_override("disabled", disabled)


func _on_settings_changed() -> void:
	if animation_settings == null: return
	if animation_settings.should_skip():
		for index: int in buttons.size():
			_set_selected(index, _selected_targets[index], true)
	else:
		for index: int in _selection_tweens:
			var tween: Tween = _selection_tweens[index]
			if tween != null and tween.is_valid():
				tween.set_speed_scale(float(animation_settings.speed) / float(_reference_speeds.get(index, 1.0)))


func _kill_selection_tween(index: int) -> void:
	var tween: Tween = _selection_tweens.get(index)
	if tween != null and tween.is_valid(): tween.kill()
	_selection_tweens.erase(index)
	_reference_speeds.erase(index)


func stop_presentation() -> void:
	_presentation_stopped = true
	_disconnect_settings()
	for index: int in buttons.size():
		_set_selected(index, false, true)
		buttons[index].disabled = true
		buttons[index].mouse_filter = Control.MOUSE_FILTER_IGNORE


func _disconnect_settings() -> void:
	if animation_settings != null and animation_settings.changed.is_connected(_on_settings_changed):
		animation_settings.changed.disconnect(_on_settings_changed)


func _exit_tree() -> void:
	stop_presentation()


static func family_name(family: int) -> String:
	return FAMILIES[family] if family >= 0 and family < FAMILIES.size() else "未分类"


static func skill_tooltip(skill: Resource, source: Node2D) -> String:
	var lines := PackedStringArray([
		"[%s] %s" % [family_name(skill.skill_family), skill.display_name],
		"行动点：%d  |  冷却：%d 次自身回合  |  范围：%d" % [skill.ap_cost, skill.cooldown, skill.range],
		"视线：%s" % ("需要" if skill.requires_los else "不需要"),
		Scaling.description_text(skill, source),
	])
	var context := {"skill_family": int(skill.skill_family)}
	for effect: Resource in skill.effects:
		match effect.effect_type:
			Effect.Type.DAMAGE, Effect.Type.HEAL, Effect.Type.ADD_STRESS, Effect.Type.REMOVE_STRESS:
				var names := {Effect.Type.DAMAGE: "伤害", Effect.Type.HEAL: "治疗", Effect.Type.ADD_STRESS: "压力", Effect.Type.REMOVE_STRESS: "减压"}
				var amount: int = Scaling.resolve_effect_amount(effect, source)
				lines.append("%s：%s" % [names[effect.effect_type], Scaling.formula_text(effect, source)])
				if not source.get_meta("hide_damage_estimate", false): lines.append("当前角色缩放数值：%d" % amount)
				var trait_bonus: int = 0
				if effect.effect_type in [Effect.Type.DAMAGE, Effect.Type.HEAL] and skill.skill_family == Skill.SkillFamily.ARCANE:
					trait_bonus += Traits.modifier(source, "arcane_bonus", context)
				if effect.effect_type == Effect.Type.HEAL:
					trait_bonus += Traits.modifier(source, "heal_bonus", context)
				if trait_bonus > 0 and not source.get_meta("hide_damage_estimate", false):
					lines.append("当前可用特质加成：+%d（数值 %d）" % [trait_bonus, amount + trait_bonus])
			Effect.Type.APPLY_STATUS:
				lines.append("状态：%s" % STATUS_NAMES.get(effect.status_id, effect.status_id))
			Effect.Type.MOVE_SELF:
				lines.append("主动移动：最多 %d 格" % effect.distance)
			Effect.Type.MOVE_TARGET:
				lines.append("移动友军：最多 %d 格" % effect.distance)
			Effect.Type.PUSH:
				lines.append("推开目标：%d 格" % effect.distance)
			Effect.Type.PULL:
				lines.append("拉近目标：%d 格" % effect.distance)
			Effect.Type.REMOVE_STATUS:
				lines.append("移除状态：" + STATUS_NAMES.get(effect.status_id, effect.status_id))
			Effect.Type.SWAP:
				lines.append("交换双方位置；定身时不可使用，双方结算落点地形。")
			Effect.Type.CREATE_OBJECT:
				lines.append("临时壁垒：生命 %d；拥有者下次自身回合开始到期。" % effect.object_hp)
			Effect.Type.MOVE_INTO_DEFEATED_TARGET:
				lines.append("本次击杀后尝试进入目标原格，受占用与定身限制。")
	if skill.target_pattern != null and skill.target_pattern.kind == 3:
		lines.append("连锁：主目标周围 %d 格内最多 %d 个次级目标，按生命比例、生命值、稳定编号排序。" % [skill.target_pattern.secondary_radius, skill.target_pattern.max_secondary_targets])
		for effect: Resource in skill.target_pattern.secondary_effects:
			lines.append("次级效果：%s" % Scaling.formula_text(effect, source))
			if not source.get_meta("hide_damage_estimate", false): lines.append("当前缩放数值 %d" % Scaling.resolve_effect_amount(effect, source))
	lines.append("实际结果还会受目标状态、地形与生命／压力上限影响。")
	return "\n".join(lines)


static func trait_tooltip(trait_definition: Resource) -> String:
	var trigger: int = int(trait_definition.trigger_type)
	var trigger_name: String = TRIGGERS[trigger] if trigger >= 0 and trigger < TRIGGERS.size() else "未指定"
	var scope: String = "无次数限制"
	if trait_definition.once_scope == TraitData.OnceScope.PER_OWN_TURN:
		scope = "每次自身回合最多一次"
	elif trait_definition.once_scope == TraitData.OnceScope.PER_ROUND:
		scope = "每轮最多一次"
	elif trait_definition.once_scope == TraitData.OnceScope.PER_BATTLE:
		scope = "每场战斗最多一次"
	return "特质：%s\n%s\n触发：%s\n次数：%s" % [trait_definition.display_name, trait_definition.description, trigger_name, scope]

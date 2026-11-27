extends Control

signal start_requested(seed: int, members: Array)

const RunMember = preload("res://run/run_party_member_state.gd")
const NormalCatalog = preload("res://characters/normal_character_catalog.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Traits = preload("res://traits/trait_catalog.gd")
const Character = preload("res://characters/character_data.gd")
const DEFAULT_TEMPLATES: Array[String] = ["DOG_A", "DOG_B"]
const DEFAULT_SKILLS: Array = [["bodyguard", "battering_ram"], ["mark_prey", "rescue_step"]]

var seed_input: SpinBox
var template_selectors: Array[OptionButton] = []
var skill_selectors: Array = []
var trait_selectors: Array[OptionButton] = []
var stats_labels: Array[Label] = []
var error_label: Label
var start_button: Button
var quick_start_button: Button
var scroll: ScrollContainer
var catalog_hint_label: Label
var available_template_ids: Array[String] = []
var templates_restricted: bool = false
var available_skill_ids: Array[String] = []
var skills_restricted: bool = false
var available_trait_ids: Array[String] = []
var traits_restricted: bool = false
var individual_entries: Array = []
var seed_hint_label: Label
var template_heading_labels: Array[Label] = []


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "微软雅黑", "Noto Sans CJK SC"])
	theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = 16
	_build_ui()
	_apply_defaults()


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color(0.045, 0.065, 0.095, 1)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var title := _label(column, "短 Run · 组队")
	title.add_theme_font_size_override("font_size", 26)
	catalog_hint_label = _label(column, "开发期全解锁池：16 个普通模板 / 36 个技能 / 16 个特质。每次 Run 四场战斗，途中选择三个功能节点。")
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 12)
	column.add_child(seed_row)
	_label(seed_row, "Run 种子")
	seed_input = SpinBox.new()
	seed_input.name = "RunSeed"
	seed_input.min_value = -2147483648
	seed_input.max_value = 2147483647
	seed_input.step = 1
	seed_input.value = 42
	seed_input.custom_minimum_size = Vector2(180, 44)
	seed_input.tooltip_text = "相同种子生成相同分支图；战斗、技能、卡牌与特质奖励使用独立种子。"
	seed_row.add_child(seed_input)
	seed_hint_label = _label(seed_row, "允许两只选择相同模板；属性使用正式模板值。")
	seed_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll = ScrollContainer.new()
	scroll.name = "PartyScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var slots := HBoxContainer.new()
	slots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots.add_theme_constant_override("separation", 16)
	scroll.add_child(slots)
	for slot: int in 2:
		_build_slot(slots, slot)
	var footer := VBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	column.add_child(footer)
	error_label = _label(footer, "")
	error_label.name = "SetupValidation"
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	error_label.custom_minimum_size.y = 26
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	footer.add_child(actions)
	var hint := _label(actions, "每只装备两个不同技能，第三槽留空；特质可不选。")
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quick_start_button = Button.new()
	quick_start_button.name = "QuickStart"
	quick_start_button.text = "快速开始（默认 A/B）"
	quick_start_button.custom_minimum_size = Vector2(210, 44)
	quick_start_button.tooltip_text = "恢复默认 A/B 与各自两个技能、无特质，并使用当前种子开始。"
	quick_start_button.pressed.connect(quick_start)
	actions.add_child(quick_start_button)
	start_button = Button.new()
	start_button.name = "StartRun"
	start_button.text = "开始 Run"
	start_button.custom_minimum_size = Vector2(160, 44)
	start_button.pressed.connect(submit)
	actions.add_child(start_button)
	var lab_button := Button.new()
	lab_button.name = "BattlefieldLab"
	lab_button.text = "战场实验室"
	lab_button.custom_minimum_size = Vector2(140,44)
	lab_button.pressed.connect(func() -> void:
		var window := Window.new()
		window.title = "群犬无梦 / The Dreamless Pack · 战场实验室 2.0"
		window.set_meta("lab_popup",true)
		window.size = Vector2i(1280,800)
		window.min_size = Vector2i(1100,640)
		window.close_requested.connect(func() -> void: window.queue_free())
		add_child(window)
		window.add_child(load("res://scenes/battlefield_lab_v2.tscn").instantiate())
		window.popup_centered())
	actions.add_child(lab_button)
	var prototype_button:=Button.new()
	prototype_button.name="PrototypeBattlefieldLab";prototype_button.text="样板地图验证";prototype_button.custom_minimum_size=Vector2(145,44)
	prototype_button.pressed.connect(func()->void:
		var window:=Window.new();window.title="群犬无梦 / The Dreamless Pack · 三张重做样板";window.set_meta("lab_popup",true)
		window.size=Vector2i(1440,900);window.min_size=Vector2i(1152,648);window.close_requested.connect(func()->void:window.queue_free())
		add_child(window);window.add_child(load("res://scenes/prototype_battlefield_lab.tscn").instantiate());window.popup_centered())
	actions.add_child(prototype_button)
	var enemy_button:=Button.new()
	enemy_button.name="EnemySandbox";enemy_button.text="敌人生态实验室";enemy_button.custom_minimum_size=Vector2(160,44)
	enemy_button.pressed.connect(func()->void:
		var window:=Window.new();window.title="群犬无梦 / The Dreamless Pack · 敌人生态实验室";window.set_meta("lab_popup",true)
		window.size=Vector2i(1440,1000);window.min_size=Vector2i(1152,800);window.close_requested.connect(func()->void:window.queue_free())
		add_child(window);window.add_child(load("res://scenes/enemy_sandbox.tscn").instantiate());window.popup_centered())
	actions.add_child(enemy_button)
	var integration_button := Button.new()
	integration_button.name = "ContentIntegrationCampaign"
	integration_button.text = "内容整合战役"
	integration_button.custom_minimum_size = Vector2(160, 44)
	integration_button.pressed.connect(_open_content_integration)
	actions.add_child(integration_button)


func _open_content_integration() -> void:
	for child: Node in get_children():
		if child.has_meta("content_integration_popup"): return
	var window := Window.new()
	window.title = "群犬无梦 / The Dreamless Pack · 内容整合战役"
	window.set_meta("content_integration_popup", true)
	var available := Vector2i(get_viewport_rect().size) - Vector2i(36, 88)
	window.size = Vector2i(1280, 820).min(available)
	window.min_size = Vector2i(760, 460).min(window.size)
	var screen: Node = load("res://scenes/content_integration_adventure.tscn").instantiate()
	window.close_requested.connect(screen.request_exit)
	screen.exit_requested.connect(window.queue_free)
	add_child(window)
	window.add_child(screen)
	window.popup_centered()


func _build_slot(parent: Control, slot: int) -> void:
	var panel := PanelContainer.new()
	panel.name = "PartySlot%d" % (slot + 1)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.105, 0.15, 1)
	style.border_color = Color(0.3, 0.38, 0.47, 1)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var heading := _label(column, "队伍槽 %d" % (slot + 1))
	heading.add_theme_font_size_override("font_size", 20)
	template_heading_labels.append(_label(column, "普通角色模板"))
	var template := _selector(column)
	template.name = "Template%d" % (slot + 1)
	for definition: Resource in NormalCatalog.get_characters():
		if definition.character_kind == Character.CharacterKind.NORMAL:
			_add_choice(template, definition.display_name, definition.character_id)
	template.item_selected.connect(_on_template_selected.bind(slot))
	template_selectors.append(template)
	var stats := _label(column, "")
	stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats_labels.append(stats)
	var selectors: Array[OptionButton] = []
	for index: int in 2:
		_label(column, "起始技能 %d" % (index + 1))
		var selector := _selector(column)
		selector.name = "Skill%d_%d" % [slot + 1, index + 1]
		_add_choice(selector, "未选择（必须装备）", "")
		for skill: Resource in Skills.SKILLS.values():
			if Skills.is_equippable(skill):
				_add_choice(selector, skill.display_name, skill.id)
		selector.item_selected.connect(_on_build_selected.bind(slot))
		selectors.append(selector)
	skill_selectors.append(selectors)
	_label(column, "特质（可选）")
	var trait_selector := _selector(column)
	trait_selector.name = "Trait%d" % (slot + 1)
	_add_choice(trait_selector, "无特质", "")
	for definition: Resource in Traits.TRAITS.values():
		if Traits.is_equippable(definition):
			_add_choice(trait_selector, definition.display_name, definition.trait_id)
	trait_selector.item_selected.connect(_on_build_selected.bind(slot))
	trait_selectors.append(trait_selector)
	var empty_slot := _label(column, "第三技能槽：空，首次奖励可新增技能。")
	empty_slot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	empty_slot.add_theme_color_override("font_color", Color(0.72, 0.8, 0.87))


func _label(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label


func _selector(parent: Control) -> OptionButton:
	var selector := OptionButton.new()
	selector.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	selector.fit_to_longest_item = false
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector.custom_minimum_size.y = 44
	parent.add_child(selector)
	return selector


func _add_choice(selector: OptionButton, text: String, id: String) -> void:
	selector.add_item(text)
	selector.set_item_metadata(selector.item_count - 1, id)


func _select_metadata(selector: OptionButton, id: String) -> void:
	for index: int in selector.item_count:
		if selector.get_item_metadata(index) == id:
			selector.select(index)
			return


func _apply_defaults() -> void:
	for slot: int in 2:
		_select_metadata(template_selectors[slot], DEFAULT_TEMPLATES[slot])
		for index: int in 2:
			_select_metadata(skill_selectors[slot][index], DEFAULT_SKILLS[slot][index])
		_select_metadata(trait_selectors[slot], "")
		_refresh_slot(slot)
	_refresh_validation()


func _on_template_selected(_index: int, slot: int) -> void:
	_refresh_slot(slot)
	_refresh_validation()


func _on_build_selected(_index: int, slot: int) -> void:
	_refresh_slot(slot)
	_refresh_validation()


func _refresh_slot(slot: int) -> void:
	var definition := NormalCatalog.get_character(String(template_selectors[slot].get_selected_metadata()))
	if definition == null or definition.stats == null:
		stats_labels[slot].text = "正式角色属性不可用。"
		return
	var stats: Resource = definition.stats
	stats_labels[slot].text = "%s · 正式属性\n生命 %d  |  攻击 %d  |  敏捷 %d\n法术 %d  |  沉着 %d\n行动点 %d  |  移动 %d  |  普攻范围 %d  |  消耗 %d" % [definition.display_name, stats.max_hp, stats.attack_power, stats.agility, stats.spell_power, stats.composure, definition.max_ap, definition.move_range, definition.attack_range, definition.attack_ap_cost]
	if individual_entries.size() == 2:
		var dog: Dictionary = individual_entries[slot].get("persistent_dog_snapshot", {})
		if not dog.is_empty(): stats_labels[slot].text = dog.display_name + " · " + definition.display_name + "\n" + preload("res://meta/persistent_dog_view.gd").attributes(dog)
	for selector: OptionButton in skill_selectors[slot]:
		var skill := Skills.get_skill(String(selector.get_selected_metadata()))
		selector.tooltip_text = preload("res://combat/combat_scaling_calculator.gd").description_text(skill) if skill != null else "选择一个正式主动技能；同一成员的两个技能不能重复。"
	var trait_definition := Traits.get_trait(String(trait_selectors[slot].get_selected_metadata()))
	trait_selectors[slot].tooltip_text = trait_definition.description if trait_definition != null else "可以不装备特质；特质独立于主动技能槽。"


func _selected_skills(slot: int) -> Array[String]:
	var ids: Array[String] = []
	for selector: OptionButton in skill_selectors[slot]:
		ids.append(String(selector.get_selected_metadata()))
	return ids


func validate_selection() -> String:
	if template_selectors.size() != 2 or skill_selectors.size() != 2 or trait_selectors.size() != 2:
		return "组队界面尚未初始化。"
	for slot: int in 2:
		if templates_restricted and not available_template_ids.has(str(template_selectors[slot].get_selected_metadata())):
			return "请先在犬舍拥有可用的普通角色。"
		var ids := _selected_skills(slot)
		if ids.size() != 2 or ids[0].is_empty() or ids[1].is_empty():
			return "队伍槽 %d：请选择两个起始主动技能。" % (slot + 1)
		if ids[0] == ids[1]:
			return "队伍槽 %d：两个起始技能不能重复。" % (slot + 1)
		if skills_restricted and (not available_skill_ids.has(ids[0]) or not available_skill_ids.has(ids[1])):
			return "请选择已研究的起始技能。"
		var selected_trait: String = str(trait_selectors[slot].get_selected_metadata())
		if traits_restricted and not selected_trait.is_empty() and not available_trait_ids.has(selected_trait): return "请选择已研究的初始特质。"
		var error := RunMember.validate_setup("RUN_DOG_%d" % (slot + 1), String(template_selectors[slot].get_selected_metadata()), ids, String(trait_selectors[slot].get_selected_metadata()))
		if not error.is_empty():
			return "队伍槽 %d：%s" % [slot + 1, error]
	return ""


func _refresh_validation() -> void:
	var error := validate_selection()
	error_label.text = "配置有效，可以开始 Run。" if error.is_empty() else "无法开始：" + error
	error_label.add_theme_color_override("font_color", Color(0.57, 0.85, 0.68) if error.is_empty() else Color(0.96, 0.64, 0.52))


func get_members() -> Array[RunMember]:
	var members: Array[RunMember] = []
	if not validate_selection().is_empty():
		return members
	for slot: int in 2:
		if individual_entries.size() == 2 and not individual_entries[slot].get("persistent_dog_snapshot", {}).is_empty():
			members.append(RunMember.create_from_persistent("RUN_DOG_%d" % (slot + 1), individual_entries[slot].persistent_dog_snapshot, _selected_skills(slot), String(trait_selectors[slot].get_selected_metadata())))
			continue
		members.append(RunMember.create_for_setup("RUN_DOG_%d" % (slot + 1), String(template_selectors[slot].get_selected_metadata()), _selected_skills(slot), String(trait_selectors[slot].get_selected_metadata())))
	return members


func submit() -> void:
	seed_input.apply()
	_refresh_validation()
	if not validate_selection().is_empty():
		return
	start_requested.emit(int(seed_input.value), get_members())


func quick_start() -> void:
	_apply_defaults()
	submit()


func restore_setup(seed_value: int, entries: Array) -> void:
	seed_input.value = seed_value
	individual_entries = entries.duplicate(true) if entries.size() == 2 and not entries[0].get("persistent_dog_id", "").is_empty() else []
	seed_hint_label.text = "选择两只不同的永久小狗；属性沿用各自的出生记录。" if not individual_entries.is_empty() else "允许两只选择相同模板；属性使用正式模板值。"
	for heading: Label in template_heading_labels:
		heading.text = "犬种（个体信息见下方）" if not individual_entries.is_empty() else "普通角色模板"
	if entries.size() != 2:
		_apply_defaults()
		return
	for slot: int in 2:
		var entry: Dictionary = entries[slot]
		_select_metadata(template_selectors[slot], String(entry.template_id))
		for index: int in 2:
			_select_metadata(skill_selectors[slot][index], String(entry.active_skill_ids[index]))
		_select_metadata(trait_selectors[slot], String(entry.trait_id))
		_refresh_slot(slot)
	scroll.scroll_vertical = 0
	_refresh_validation()


func set_available_templates(ids: Array[String]) -> void:
	templates_restricted = true
	available_template_ids = ids.duplicate()
	for slot: int in template_selectors.size():
		var selector: OptionButton = template_selectors[slot]
		var previous: String = str(selector.get_selected_metadata())
		selector.clear()
		for id: String in available_template_ids:
			var definition: Resource = NormalCatalog.get_character(id)
			if definition != null: _add_choice(selector, definition.display_name, id)
		if selector.item_count == 0: _add_choice(selector, "犬舍暂无可用角色", "")
		_select_metadata(selector, previous)
		selector.disabled = available_template_ids.is_empty()
		_refresh_slot(slot)
	catalog_hint_label.text = "初始队伍来自犬舍：%d 个已拥有普通模板；局内技能和招募规则沿用现有版本。" % available_template_ids.size()
	start_button.disabled = available_template_ids.is_empty()
	quick_start_button.disabled = available_template_ids.is_empty()
	quick_start_button.text = "快速开始（犬舍角色）"
	quick_start_button.tooltip_text = "优先使用默认 A/B；不可用时使用当前犬舍角色，技能规则保持不变。"
	_refresh_validation()


func set_available_skills(ids: Array[String]) -> void:
	skills_restricted = true
	available_skill_ids = ids.duplicate()
	for slot: int in skill_selectors.size():
		for index: int in 2:
			var selector: OptionButton = skill_selectors[slot][index]
			var previous: String = str(selector.get_selected_metadata())
			selector.clear()
			_add_choice(selector, "未选择（必须装备）", "")
			for id: String in available_skill_ids:
				var skill: Resource = Skills.SKILLS.get(id)
				if Skills.is_equippable(skill): _add_choice(selector, skill.display_name, id)
			_select_metadata(selector, previous)
			if str(selector.get_selected_metadata()).is_empty(): _select_metadata(selector, DEFAULT_SKILLS[slot][index])
			selector.disabled = available_skill_ids.is_empty()
		_refresh_slot(slot)
	_refresh_validation()


func set_available_traits(ids: Array[String]) -> void:
	traits_restricted = true
	available_trait_ids = ids.duplicate()
	for slot: int in trait_selectors.size():
		var selector: OptionButton = trait_selectors[slot]
		var previous: String = str(selector.get_selected_metadata())
		selector.clear()
		_add_choice(selector, "无特质", "")
		for id: String in ids:
			var definition: Resource = Traits.get_trait(id)
			if Traits.is_equippable(definition): _add_choice(selector, definition.display_name, id)
		_select_metadata(selector, previous)
	_refresh_validation()

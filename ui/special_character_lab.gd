extends AcceptDialog

const Catalog = preload("res://characters/special/special_character_catalog.gd")
const Rules = preload("res://characters/special/special_rule_resolver.gd")
const RuleData = preload("res://characters/special/special_rule_data.gd")
const RuleRuntime = preload("res://characters/special/special_rule_runtime.gd")
const EncounterManager = preload("res://encounters/encounter_manager.gd")
const SkillCatalog = preload("res://skills/skill_catalog.gd")
const TraitCatalog = preload("res://traits/trait_catalog.gd")
const SkillUI = preload("res://ui/skill_ui.gd")
const Player = preload("res://scripts/test_unit.gd")
const FIXTURES: Dictionary = {"HOOK": "铁钩 · 拉拽免疫", "PUSH": "测试推击 · 伤害 + 推开", "RAM": "猛撞 · 主动推开敌人", "COMBAT": "常规战斗 · 压力与共享牌"}
const ALLIES: Dictionary = {"ADJACENT": "相邻队友", "NONE": "无相邻队友", "TWO": "两名相邻队友", "LOW_HP": "低血相邻队友 · 2 HP"}

signal configuration_applied(configuration: Dictionary)

var character_selector: OptionButton
var fixture_selector: OptionButton
var stress_selector: OptionButton
var ally_selector: OptionButton
var encounter_selector: OptionButton
var apply_button: Button
var stats_label: Label
var kit_label: Label
var rules_label: Label
var liability_label: Label
var risk_label: Label
var validation_label: Label
var scroll: ScrollContainer
var draft: Dictionary = {}
var preview_source: Player
var battle: Node


func _ready() -> void:
	title = "特殊角色实验室 · SPECIAL / 固定配置"
	min_size = Vector2i(760, 560)
	get_ok_button().hide()
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(740, 530)
	column.size = Vector2(740, 550)
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	character_selector = _selector(row, "特殊角色")
	for id: String in Catalog.CHARACTERS:
		character_selector.add_item(Catalog.get_character(id).display_name)
		character_selector.set_item_metadata(character_selector.item_count - 1, id)
	fixture_selector = _selector(row, "测试战局")
	_add_options(fixture_selector, FIXTURES)
	row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	stress_selector = _selector(row, "初始压力")
	for value: int in [0, 3, 4, 5]:
		stress_selector.add_item("压力 %d" % value)
		stress_selector.set_item_metadata(stress_selector.item_count - 1, value)
	ally_selector = _selector(row, "队友站位")
	_add_options(ally_selector, ALLIES)
	row = HBoxContainer.new()
	column.add_child(row)
	encounter_selector = _selector(row, "遭遇")
	encounter_selector.add_item("使用测试战局")
	encounter_selector.set_item_metadata(0, "")
	for encounter: Resource in EncounterManager.ENCOUNTERS:
		encounter_selector.add_item(encounter.display_name)
		encounter_selector.set_item_metadata(encounter_selector.item_count - 1, encounter.encounter_id)
	encounter_selector.tooltip_text = "选择遭遇后使用其敌人和阵型；角色、压力、站位与当前矩形地图保留。"
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 290
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 710
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	scroll.add_child(content)
	stats_label = _label(content)
	kit_label = _label(content)
	rules_label = _label(content)
	liability_label = _label(content)
	risk_label = _label(content)
	validation_label = _label(column)
	validation_label.text = "固定属性、技能和特质不可更换；应用测试选项会整局重启。"
	apply_button = Button.new()
	apply_button.text = "应用测试配置并重新开始战斗"
	apply_button.custom_minimum_size.y = 44
	apply_button.pressed.connect(_apply_configuration)
	column.add_child(apply_button)
	preview_source = Player.new()
	preview_source.visible = false
	add_child(preview_source)
	for selector: OptionButton in [character_selector, fixture_selector, stress_selector, ally_selector, encounter_selector]:
		selector.item_selected.connect(func(_index: int) -> void: _save_selection())


func _selector(parent: Control, caption: String) -> OptionButton:
	var label := Label.new()
	label.text = caption
	parent.add_child(label)
	var selector := OptionButton.new()
	selector.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	selector.custom_minimum_size.y = 40
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector.add_theme_font_size_override("font_size", 14)
	selector.get_popup().add_theme_font_size_override("font_size", 14)
	parent.add_child(selector)
	return selector


func _label(parent: Control) -> Label:
	var label := Label.new()
	label.custom_minimum_size.x = 700
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 14)
	parent.add_child(label)
	return label


func _add_options(selector: OptionButton, options: Dictionary) -> void:
	for id: String in options:
		selector.add_item(options[id])
		selector.set_item_metadata(selector.item_count - 1, id)


func open_for(configuration: Dictionary, controller: Node) -> void:
	draft = configuration.duplicate(true)
	battle = controller
	_select_metadata(character_selector, draft.special_id)
	_select_metadata(fixture_selector, draft.fixture)
	_select_metadata(stress_selector, draft.starting_stress)
	_select_metadata(ally_selector, draft.ally_fixture)
	_select_metadata(encounter_selector, draft.encounter_id)
	scroll.scroll_vertical = 0
	_refresh_details()
	popup_centered(Vector2i(780, 600))
	character_selector.grab_focus()


func _select_metadata(selector: OptionButton, value: Variant) -> void:
	for index in selector.item_count:
		if selector.get_item_metadata(index) == value:
			selector.select(index)
			return


func _save_selection() -> void:
	draft = {"special_id": String(character_selector.get_selected_metadata()),
		"fixture": String(fixture_selector.get_selected_metadata()),
		"starting_stress": int(stress_selector.get_selected_metadata()),
		"ally_fixture": String(ally_selector.get_selected_metadata()),
		"encounter_id": String(encounter_selector.get_selected_metadata())}
	_refresh_details()


func _refresh_details() -> void:
	var definition: Resource = Catalog.get_character(draft.get("special_id", ""))
	if definition == null:
		apply_button.disabled = true
		validation_label.text = "请选择有效特殊角色。"
		return
	preview_source.character_data = definition
	var profile: Resource = definition.special_profile
	stats_label.text = "%s · SPECIAL · 固定配置 · RUN_BOUND\n生命 %d  |  攻击 %d  |  敏捷 %d  |  法术 %d  |  沉着 %d\n行动点 %d  |  移动 %d  |  普攻范围 %d  |  普攻消耗 %d" % [definition.display_name, definition.max_hp, definition.stats.attack_power, definition.stats.agility, definition.stats.spell_power, definition.stats.composure, definition.max_ap, definition.move_range, definition.attack_range, definition.attack_ap_cost]
	var names := PackedStringArray(["固定技能（不可更换）："])
	var tooltips := PackedStringArray()
	for index in profile.fixed_skill_ids.size():
		var skill: Resource = SkillCatalog.get_skill(profile.fixed_skill_ids[index])
		if skill != null:
			names.append("%d. %s · %d 行动点 · 冷却 %d" % [index + 1, skill.display_name, skill.ap_cost, skill.cooldown])
			tooltips.append(SkillUI.skill_tooltip(skill, preview_source))
	var trait_definition: Resource = TraitCatalog.get_trait(profile.fixed_trait_id)
	if trait_definition != null:
		names.append("固定特质：%s · %s" % [trait_definition.display_name, trait_definition.description])
		tooltips.append(SkillUI.trait_tooltip(trait_definition))
	else:
		names.append("独有被动由特殊规则提供。")
	kit_label.text = "\n".join(names)
	kit_label.tooltip_text = "\n\n".join(tooltips)
	var benefits := PackedStringArray(["优势 / 特殊规则："])
	var liabilities := PackedStringArray(["负面 / 未来 Run 代价："])
	for metadata: Dictionary in Rules.get_rule_metadata(preview_source):
		var line: String = "%s：%s" % [metadata.name, metadata.description]
		if metadata.scope != RuleData.Scope.BATTLE and not String(metadata.description).replace(" ", "").contains("Run系统接入后生效"):
			line += "（当前仅元数据，Run 系统接入后生效）"
		if metadata.polarity == RuleData.Polarity.BENEFIT:
			benefits.append(line)
		else:
			liabilities.append(line)
	rules_label.text = "\n".join(benefits)
	liability_label.text = "\n".join(liabilities)
	validation_label.text = "仅调试获取 · 仅本次 Run 合约；当前未实现 Run、食物、招募或永久名册。"
	apply_button.disabled = false
	_refresh_risk()


func _process(_delta: float) -> void:
	if visible and not draft.is_empty():
		_refresh_risk()


func _refresh_risk() -> void:
	if Rules.find_rule(preview_source, RuleData.RuleType.STRESS_PREDATORY_RISK) == null:
		risk_label.text = "巨躯：只免疫 Push / Pull 强制位移；合法主动移动、救援移动及定身仍按原规则处理。" if Rules.find_rule(preview_source, RuleData.RuleType.FORCED_MOVE_IMMUNITY) != null else "固定规则见上方。"
		return
	var actor: Node2D = null
	if is_instance_valid(battle):
		for player: Node2D in battle.player_units:
			if is_instance_valid(player) and player.character_id == draft.special_id:
				actor = player
				break
	if actor == null:
		risk_label.text = "捕食本性：压力 ≥4 时危险；自身回合结束后 ARMED，下次自身回合开始可能真实杀死相邻队友。"
		return
	var preview: Dictionary = Rules.predatory_preview(actor, battle)
	var state: String = "ARMED / 已准备失控" if preview.armed else ("AT_RISK / 危险" if preview.state == RuleRuntime.PredatoryState.AT_RISK else "SAFE / 安全")
	var target: String = "无相邻队友" if String(preview.target_id).is_empty() else "%s · 预计 %d 伤害" % [preview.target_name, preview.expected_damage]
	risk_label.text = "当前战斗 · 捕食本性：%s · 压力 %d\n潜在友军目标：%s\nARMED 后在下次自身回合开始前降低压力至 4 以下可取消；调整站位会实时更新目标。" % [state, actor.stress, target]


func _apply_configuration() -> void:
	if apply_button.disabled:
		return
	hide()
	configuration_applied.emit(draft.duplicate(true))

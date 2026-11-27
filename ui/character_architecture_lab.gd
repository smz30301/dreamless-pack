extends AcceptDialog

const Loadout = preload("res://characters/character_loadout.gd")
const Catalog = preload("res://skills/skill_catalog.gd")
const TraitCatalog = preload("res://traits/trait_catalog.gd")
const Presets = preload("res://sandbox/character_stat_presets.gd")
const SkillUI = preload("res://ui/skill_ui.gd")
const Player = preload("res://scripts/test_unit.gd")
const CharacterData = preload("res://characters/character_data.gd")
const SpecialRules = preload("res://characters/special/special_rule_resolver.gd")
const NormalCatalog = preload("res://characters/normal_character_catalog.gd")
const Synergy = preload("res://skills/skill_synergy.gd")
const Tags = preload("res://skills/skill_synergy_tag.gd")
const Packages = preload("res://skills/skill_synergy_package.gd")
const Planner = preload("res://skills/skill_offer_planner.gd")

signal loadouts_applied(configurations: Dictionary)
signal builds_applied(configurations: Dictionary, presets: Dictionary)
signal pool_builds_applied(configurations: Dictionary, presets: Dictionary, templates: Dictionary)
signal offer_generated(plan: Dictionary)

var character_selector: OptionButton
var preset_selector: OptionButton
var template_selector: OptionButton
var slot_selectors: Array[OptionButton] = []
var trait_selector: OptionButton
var restart_button: Button
var stats_label: Label
var trait_label: Label
var validation_label: Label
var build_summary_label: Label
var preview_label: RichTextLabel
var scroll: ScrollContainer
var drafts: Dictionary = {}
var stat_drafts: Dictionary = {}
var template_drafts: Dictionary = {}
var characters: Dictionary = {}
var character_ids: Array[String] = []
var preview_source: Player
var synergy_label: RichTextLabel
var offer_seed: SpinBox
var offer_button: Button
var offer_label: RichTextLabel
var last_offer_plan: Dictionary = {}


func _ready() -> void:
	title = "普通角色池 · 16 模板 / 36 技能 / 16 特质"
	min_size = Vector2i(720, 500)
	add_theme_font_size_override("font_size", 14)
	get_ok_button().hide()
	preview_source = Player.new()
	preview_source.visible = false
	add_child(preview_source)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(700, 475)
	column.size = Vector2(700, 495)
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	var character_hint := Label.new()
	character_hint.text = "队伍槽"
	top.add_child(character_hint)
	character_selector = _selector(top)
	character_selector.item_selected.connect(_show_character)
	var preset_hint := Label.new()
	preset_hint.text = "测试属性"
	top.add_child(preset_hint)
	preset_selector = _selector(top)
	preset_selector.add_item("正式默认属性")
	preset_selector.set_item_metadata(0, "")
	for id: String in Presets.PRESETS:
		preset_selector.add_item(Presets.NAMES[id])
		preset_selector.set_item_metadata(preset_selector.item_count - 1, id)
	preset_selector.item_selected.connect(func(_item: int) -> void: _save_preset())
	var template_row := HBoxContainer.new()
	column.add_child(template_row)
	var template_hint := Label.new()
	template_hint.text = "正式普通模板"
	template_row.add_child(template_hint)
	template_selector = _selector(template_row)
	for definition: CharacterData in NormalCatalog.get_characters():
		template_selector.add_item(definition.display_name)
		template_selector.set_item_metadata(template_selector.item_count - 1, definition.character_id)
	template_selector.item_selected.connect(_save_template)
	stats_label = Label.new()
	column.add_child(stats_label)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 180
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 675
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 6)
	scroll.add_child(content)
	for index in range(Loadout.ACTIVE_SKILL_CAPACITY):
		var row := HBoxContainer.new()
		content.add_child(row)
		var label := Label.new()
		label.text = "主动技能槽 %d" % (index + 1)
		label.custom_minimum_size.x = 120
		row.add_child(label)
		var selector := _selector(row)
		selector.add_item("无（空槽）")
		selector.set_item_metadata(0, "")
		for id: String in Catalog.SKILLS:
			var skill: Resource = Catalog.get_skill(id)
			selector.add_item("[%s] %s" % [SkillUI.family_name(skill.skill_family), skill.display_name])
			selector.set_item_metadata(selector.item_count - 1, id)
		slot_selectors.append(selector)
		selector.item_selected.connect(func(_item: int) -> void: _save_slots())
	var trait_row := HBoxContainer.new()
	content.add_child(trait_row)
	var trait_hint := Label.new()
	trait_hint.text = "被动特质槽"
	trait_hint.custom_minimum_size.x = 120
	trait_row.add_child(trait_hint)
	trait_selector = _selector(trait_row)
	trait_selector.add_item("无（空槽）")
	trait_selector.set_item_metadata(0, "")
	for id: String in TraitCatalog.TRAITS:
		var trait_definition: Resource = TraitCatalog.get_trait(id)
		trait_selector.add_item("特质：" + trait_definition.display_name)
		trait_selector.set_item_metadata(trait_selector.item_count - 1, id)
	trait_selector.item_selected.connect(func(_item: int) -> void: _save_slots())
	trait_label = Label.new()
	trait_label.custom_minimum_size.x = 660
	trait_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(trait_label)
	build_summary_label = Label.new()
	content.add_child(build_summary_label)
	synergy_label = RichTextLabel.new()
	synergy_label.custom_minimum_size = Vector2(660, 80)
	synergy_label.fit_content = true
	synergy_label.scroll_active = false
	synergy_label.add_theme_font_size_override("normal_font_size", 14)
	content.add_child(synergy_label)
	var offer_row := HBoxContainer.new()
	content.add_child(offer_row)
	var offer_hint := Label.new()
	offer_hint.text = "模拟种子"
	offer_row.add_child(offer_hint)
	offer_seed = SpinBox.new()
	offer_seed.min_value = 0
	offer_seed.max_value = 2147483647
	offer_seed.custom_minimum_size.x = 130
	offer_row.add_child(offer_seed)
	offer_button = Button.new()
	offer_button.text = "模拟技能三选一"
	offer_button.pressed.connect(_simulate_offers)
	offer_row.add_child(offer_button)
	offer_seed.value_changed.connect(func(_value: float) -> void: _clear_offers())
	offer_label = RichTextLabel.new()
	offer_label.custom_minimum_size = Vector2(660, 90)
	offer_label.fit_content = true
	offer_label.scroll_active = false
	offer_label.add_theme_font_size_override("normal_font_size", 14)
	content.add_child(offer_label)
	preview_label = RichTextLabel.new()
	preview_label.custom_minimum_size = Vector2(660, 160)
	preview_label.fit_content = true
	preview_label.scroll_active = false
	preview_label.selection_enabled = true
	preview_label.add_theme_font_size_override("normal_font_size", 14)
	content.add_child(preview_label)
	validation_label = Label.new()
	column.add_child(validation_label)
	restart_button = Button.new()
	restart_button.text = "应用构筑并重新开始战斗"
	restart_button.custom_minimum_size.y = 40
	restart_button.pressed.connect(_apply_loadouts)
	column.add_child(restart_button)


func _selector(parent: Control) -> OptionButton:
	var selector := OptionButton.new()
	selector.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector.add_theme_font_size_override("font_size", 14)
	selector.get_popup().add_theme_font_size_override("font_size", 14)
	parent.add_child(selector)
	return selector


func open_for(players: Array, overrides: Dictionary = {}, preset_overrides: Dictionary = {}, template_overrides: Dictionary = {}) -> void:
	characters.clear()
	drafts.clear()
	stat_drafts.clear()
	template_drafts.clear()
	character_ids.clear()
	character_selector.clear()
	for actor in players:
		if not is_instance_valid(actor) or actor.character_data == null:
			continue
		var id: String = actor.build_slot_id
		characters[id] = actor.character_data
		character_ids.append(id)
		var configured: Loadout = overrides.get(id, actor.loadout) as Loadout
		if actor.is_special_character():
			configured = actor.loadout
		if configured == null:
			configured = actor.character_data.default_loadout
		drafts[id] = configured.duplicate(true)
		stat_drafts[id] = "" if actor.is_special_character() else preset_overrides.get(id, "")
		template_drafts[id] = actor.character_id if actor.is_special_character() else template_overrides.get(id, actor.character_id)
		character_selector.add_item("槽 %d · %s%s" % [character_ids.size(), actor.display_name, " · 固定配置" if actor.is_special_character() else ""])
	if character_ids.is_empty():
		return
	scroll.scroll_vertical = 0
	character_selector.select(0)
	_show_character(0)
	popup_centered(Vector2i(740, 540))


func _show_character(index: int) -> void:
	if index < 0 or index >= character_ids.size():
		return
	var id: String = character_ids[index]
	var configured: Loadout = drafts[id]
	var fixed: bool = characters[id].character_kind == CharacterData.CharacterKind.SPECIAL
	template_selector.disabled = fixed
	offer_button.disabled = fixed
	if fixed:
		template_selector.text = characters[id].display_name + " · 固定特殊模板"
	else:
		_select_metadata(template_selector, template_drafts[id])
	preset_selector.disabled = fixed
	trait_selector.disabled = fixed
	for selector: OptionButton in slot_selectors:
		selector.disabled = fixed
	_select_metadata(preset_selector, stat_drafts[id])
	for slot in slot_selectors.size():
		var skill_id: String = configured.active_skill_ids[slot] if slot < configured.active_skill_ids.size() else ""
		_select_metadata(slot_selectors[slot], skill_id)
	_select_metadata(trait_selector, configured.trait_id)
	_refresh_details()
	_validate_drafts()


func _save_template(index: int) -> void:
	if character_selector.selected < 0 or template_selector.disabled: return
	var id: String = character_ids[character_selector.selected]
	var template_id := String(template_selector.get_item_metadata(index))
	if template_id == template_drafts[id]: return
	var definition := NormalCatalog.get_character(template_id)
	if definition == null: return
	characters[id] = definition
	template_drafts[id] = template_id
	drafts[id] = definition.default_loadout.duplicate(true)
	stat_drafts[id] = ""
	character_selector.set_item_text(character_selector.selected, "槽 %d · %s" % [character_selector.selected + 1, definition.display_name])
	_show_character(character_selector.selected)


func _select_metadata(selector: OptionButton, id: String) -> void:
	selector.select(0)
	for item in selector.item_count:
		if selector.get_item_metadata(item) == id:
			selector.select(item)
			break


func _save_slots() -> void:
	var index: int = character_selector.selected
	if index < 0 or index >= character_ids.size():
		return
	if characters[character_ids[index]].character_kind == CharacterData.CharacterKind.SPECIAL:
		return
	var configured: Loadout = drafts[character_ids[index]]
	configured.active_skill_ids.clear()
	for selector: OptionButton in slot_selectors:
		configured.active_skill_ids.append(String(selector.get_selected_metadata()))
	configured.trait_id = String(trait_selector.get_selected_metadata())
	_refresh_details()
	_validate_drafts()


func _save_preset() -> void:
	if character_selector.selected < 0:
		return
	if characters[character_ids[character_selector.selected]].character_kind == CharacterData.CharacterKind.SPECIAL:
		return
	stat_drafts[character_ids[character_selector.selected]] = String(preset_selector.get_selected_metadata())
	_refresh_details()
	_validate_drafts()


func _refresh_details() -> void:
	var id: String = character_ids[character_selector.selected]
	var definition: Resource = characters[id]
	var configured: Loadout = drafts[id]
	var fixed: bool = definition.character_kind == CharacterData.CharacterKind.SPECIAL
	preview_source.character_data = definition
	preview_source.loadout = configured
	Presets.apply_to_runtime(preview_source, stat_drafts[id])
	stats_label.text = "%s · %s · %s\n生命上限：%d    攻击力：%d    敏捷：%d\n法术强度：%d    沉着：%d（每 5 点抵消 1 压力）" % [definition.display_name, "SPECIAL 特殊角色" if fixed else "普通角色", "固定配置（不可编辑）" if fixed else ("正式默认" if String(stat_drafts[id]).is_empty() else "仅测试预设"), preview_source.max_hp, preview_source.attack_power, preview_source.agility, preview_source.spell_power, preview_source.composure]
	stats_label.text += "\n行动点：%d    移动：%d 格    普攻范围：%d 格 / %d 行动点" % [preview_source.max_ap, preview_source.move_range_per_ap, preview_source.attack_range, preview_source.attack_ap_cost]
	var trait_definition: Resource = TraitCatalog.get_trait(configured.trait_id)
	trait_label.text = "特质：无 · 特质独立于主动技能槽。"
	trait_label.tooltip_text = ""
	if trait_definition != null:
		trait_label.text = "%s：%s · %s" % ["固定特质" if fixed else "特质", trait_definition.display_name, trait_definition.description]
		trait_label.tooltip_text = SkillUI.trait_tooltip(trait_definition)
	elif fixed:
		trait_label.text = "固定被动：由特殊规则提供，不能更换。"
	trait_selector.tooltip_text = trait_label.tooltip_text
	var families: Dictionary = {}
	var previews: PackedStringArray = []
	for index in slot_selectors.size():
		var skill_id: String = configured.active_skill_ids[index] if index < configured.active_skill_ids.size() else ""
		var skill: Resource = Catalog.get_skill(skill_id)
		if skill == null:
			slot_selectors[index].tooltip_text = "空槽；所有普通角色均可自由装备技能。"
			continue
		var family: String = SkillUI.family_name(skill.skill_family)
		families[family] = int(families.get(family, 0)) + 1
		var tooltip: String = SkillUI.skill_tooltip(skill, preview_source)
		slot_selectors[index].tooltip_text = tooltip
		previews.append(tooltip)
	var summary := PackedStringArray()
	for family: String in families:
		summary.append("%s %d" % [family, families[family]])
	build_summary_label.text = "固定技能组：%s（属性、技能、特质均只读）" % " / ".join(summary) if fixed else "构筑方向：%s（仅分类，不限制装备）" % ("空槽" if summary.is_empty() else " / ".join(summary))
	if fixed:
		for metadata: Dictionary in SpecialRules.get_rule_metadata(preview_source):
			previews.append("%s：%s" % [metadata.name, metadata.description])
	preview_label.text = "\n\n".join(previews) if not previews.is_empty() else "选择技能后显示基础效果、属性公式与当前整数值。\n四个测试属性预设不修改 A/B 正式资源。"
	_refresh_synergy(configured)
	_clear_offers()


func _tag_text(values: Array[int], package: bool = false) -> String:
	var names := PackedStringArray()
	for value: int in values: names.append(Packages.display_name(value) if package else Tags.display_name(value))
	return "、".join(names) if not names.is_empty() else "无"


func _refresh_synergy(configured: Loadout) -> void:
	var skills: Array = []
	var lines := PackedStringArray(["技能协同观察 · 标签不限制装备"])
	for id: String in configured.active_skill_ids:
		var skill: Resource = Catalog.get_skill(id)
		if skill == null: continue
		skills.append(skill)
		lines.append("%s：供给 %s / 利用 %s / 协同包 %s" % [skill.display_name, _tag_text(skill.setup_tags), _tag_text(skill.payoff_tags), _tag_text(skill.package_tags, true)])
	var edges: Array[Dictionary] = Synergy.get_direct_edges(skills)
	lines.append("当前三个技能：直接联动 %d 对" % edges.size())
	for edge: Dictionary in edges:
		lines.append("%s ↔ %s：%s" % [Catalog.get_skill(edge.skill_a).display_name, Catalog.get_skill(edge.skill_b).display_name, _tag_text(edge.tags)])
	synergy_label.text = "\n".join(lines)


func _clear_offers() -> void:
	last_offer_plan.clear()
	offer_label.text = "调试 / 未来远征基础 · DEBUG / FUTURE_RUN_FOUNDATION\n仅模拟候选，不授予技能；正式远征与奖励界面尚未实现。"


func _simulate_offers() -> void:
	if offer_button.disabled or character_selector.selected < 0: return
	var configured: Loadout = drafts[character_ids[character_selector.selected]]
	last_offer_plan = Planner.plan(Catalog.SKILLS.values(), configured.active_skill_ids, int(offer_seed.value))
	var roles := {"COMPLEMENT": "互补", "BRIDGE": "桥接", "DIVERSITY": "多样性", "WILDCARD": "探索"}
	var lines := PackedStringArray(["调试 / 未来远征基础 · DEBUG / FUTURE_RUN_FOUNDATION", "种子 %d · 合法候选 %d" % [last_offer_plan.seed, last_offer_plan.legal_candidate_count]])
	for slot: Dictionary in last_offer_plan.slots:
		lines.append("%s → %s：%s [%s]" % [roles[slot.requested_role], roles[slot.selected_role], slot.display_name, SkillUI.family_name(slot.family)])
		lines.append("%s 联动 %s / 新机制 %s" % [slot.reason, _tag_text(slot.matching_tags), _tag_text(slot.introduced_tags)])
	if last_offer_plan.insufficient_candidates: lines.append("合法候选不足 3 个，仅展示剩余候选。")
	offer_label.text = "\n".join(lines)
	offer_generated.emit(last_offer_plan.duplicate(true))


func _validate_drafts() -> bool:
	for id: String in character_ids:
		var configured: Loadout = drafts[id]
		var reason: String = configured.validate(characters[id].character_kind, characters[id].special_profile)
		if reason.is_empty():
			reason = Presets.validate_id(stat_drafts[id])
		if reason.is_empty() and characters[id].character_kind == CharacterData.CharacterKind.NORMAL and NormalCatalog.get_character(template_drafts[id]) == null:
			reason = "未知普通模板。"
		if not reason.is_empty():
			validation_label.text = "%s：%s" % [characters[id].display_name, reason]
			restart_button.disabled = true
			return false
	var fixed: bool = characters[character_ids[character_selector.selected]].character_kind == CharacterData.CharacterKind.SPECIAL
	validation_label.text = "固定配置 · 特殊角色仅可查看；请在特殊角色实验室更改调试战局。" if fixed else "配置有效 · 应用后整局重启，重置生命、压力、冷却和特质次数。"
	restart_button.disabled = fixed
	return true


func _apply_loadouts() -> void:
	if not _validate_drafts() or restart_button.disabled:
		return
	var configurations: Dictionary = {}
	var presets: Dictionary = {}
	var templates: Dictionary = {}
	for id: String in character_ids:
		if characters[id].character_kind == CharacterData.CharacterKind.SPECIAL:
			continue
		configurations[id] = drafts[id].duplicate(true)
		presets[id] = stat_drafts[id]
		templates[id] = template_drafts[id]
	hide()
	if not pool_builds_applied.get_connections().is_empty():
		pool_builds_applied.emit(configurations, presets, templates)
	elif not builds_applied.get_connections().is_empty():
		builds_applied.emit(configurations, presets)
	else:
		loadouts_applied.emit(configurations)

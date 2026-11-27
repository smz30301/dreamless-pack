extends Control

signal closed()
signal applied(build_id: String)
signal research_requested()

const Scaling = preload("res://combat/combat_scaling_calculator.gd")
const Service = preload("res://meta/meta_build_service.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Traits = preload("res://traits/trait_catalog.gd")
const Cards = preload("res://cards/card_catalog.gd")
const Synergy = preload("res://run/run_offer_synergy.gd")
const Tags = preload("res://skills/skill_synergy_tag.gd")
var builds: Service
var draft: Dictionary = {}
var selected_build_id: String = ""
var selected_slot: int = 0
var selected_skill: String = ""
var dirty: bool = false
var _refreshing: bool = false
var _pending_delete_id: String = ""
var preset_selector: OptionButton
var name_input: LineEdit
var slot_selector: OptionButton
var template_selector: OptionButton
var trait_selector: OptionButton
var skill_list: ItemList
var skill_details: RichTextLabel
var stats_label: RichTextLabel
var synergy_label: RichTextLabel
var equipped_labels: Array[Label] = []
var equip_buttons: Array[Button] = []
var deck_counts: Dictionary = {}
var deck_total: Label
var status_label: Label
var save_button: Button
var apply_button: Button
var cancel_button: Button
var default_button: Button
var create_button: Button
var copy_button: Button
var rename_button: Button
var delete_button: Button
var research_button: Button
var tabs: TabContainer
var delete_dialog: ConfirmationDialog


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "微软雅黑", "Noto Sans CJK SC"])
	theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = 16
	var bg := ColorRect.new()
	bg.color = Color(0.045, 0.065, 0.095, 1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	var title: Label = label(column, "局外构筑 · 下一局的初始配置")
	title.add_theme_font_size_override("font_size", 25)
	var toolbar := HBoxContainer.new()
	column.add_child(toolbar)
	preset_selector = selector(toolbar)
	preset_selector.custom_minimum_size.x = 220
	preset_selector.item_selected.connect(_preset_selected)
	name_input = LineEdit.new()
	name_input.placeholder_text = "预设名称（最多 40 字）"
	name_input.max_length = 40
	name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_input.custom_minimum_size = Vector2(180, 44)
	toolbar.add_child(name_input)
	name_input.text_changed.connect(func(_text: String) -> void: dirty = true)
	create_button = button(toolbar, "新建", create_preset)
	copy_button = button(toolbar, "复制", copy_preset)
	rename_button = button(toolbar, "重命名", rename_preset)
	delete_button = button(toolbar, "删除", request_delete)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(tabs)
	var character_tab := HBoxContainer.new()
	character_tab.name = "角色与技能"
	character_tab.add_theme_constant_override("separation", 12)
	tabs.add_child(character_tab)
	var left: VBoxContainer = panel(character_tab, 225)
	label(left, "队伍槽位（独立配置）")
	slot_selector = selector(left)
	for slot: int in 2: choice(slot_selector, "队伍槽 %d" % (slot + 1), str(slot))
	slot_selector.item_selected.connect(func(index: int) -> void: selected_slot = index; refresh_slot())
	label(left, "犬舍角色")
	template_selector = selector(left)
	template_selector.item_selected.connect(_template_selected)
	stats_label = rich(left)
	var center: VBoxContainer = panel(character_tab, 230)
	for index: int in 2:
		var equipped: Label = label(center, "")
		equipped_labels.append(equipped)
		var equip: Button = button(center, "将右侧技能放入槽 %d" % (index + 1), equip_selected.bind(index))
		equip_buttons.append(equip)
	label(center, "第三技能槽：留空，局内奖励获得")
	label(center, "初始 Trait（可不选）")
	trait_selector = selector(center)
	trait_selector.item_selected.connect(_trait_selected)
	synergy_label = rich(center)
	var right: VBoxContainer = panel(character_tab, 0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label(right, "技能目录 · 锁定技能可查看")
	skill_list = ItemList.new()
	skill_list.custom_minimum_size.y = 125
	skill_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	skill_list.item_selected.connect(_skill_selected)
	right.add_child(skill_list)
	skill_details = rich(right)
	var deck_tab := HBoxContainer.new()
	deck_tab.name = "共享牌库"
	tabs.add_child(deck_tab)
	var deck_left: VBoxContainer = panel(deck_tab, 440)
	deck_total = label(deck_left, "")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	deck_left.add_child(scroll)
	var entries := VBoxContainer.new()
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(entries)
	var deck_details: RichTextLabel = rich(deck_tab)
	deck_details.text = "队伍共用一副 12 张初始牌库，每种最多 3 份。\n\n当前 9 种正式卡均属于原基础牌库，保留基础使用权限。卡牌效果、抽弃牌和洗牌机制沿用当前规则。"
	var card_ids: Array = Cards.CARDS.keys()
	card_ids.sort()
	for id: String in card_ids:
		var row := HBoxContainer.new()
		entries.add_child(row)
		var definition: Resource = Cards.get_card(id)
		var show_button: Button = button(row, definition.display_name, func() -> void: deck_details.text = Scaling.description_text(definition) + "\n\nAP %d · 范围 %d" % [definition.ap_cost, definition.range])
		show_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var count := SpinBox.new()
		count.min_value = 0
		count.max_value = Service.Validation.MAX_CARD_COPIES
		count.step = 1
		count.custom_minimum_size = Vector2(95, 44)
		row.add_child(count)
		count.value_changed.connect(_deck_changed)
		deck_counts[id] = count
	status_label = label(column, "")
	status_label.custom_minimum_size.y = 44
	var actions := HBoxContainer.new()
	column.add_child(actions)
	default_button = button(actions, "恢复默认", restore_default)
	research_button = button(actions, "前往研究中心", func() -> void: hide(); research_requested.emit())
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	cancel_button = button(actions, "取消并返回", close)
	save_button = button(actions, "保存预设", save_draft)
	apply_button = button(actions, "应用并返回", apply_draft)
	delete_dialog = ConfirmationDialog.new()
	delete_dialog.title = "确认删除预设"
	delete_dialog.dialog_text = "删除后无法恢复此预设，是否继续？"
	delete_dialog.confirmed.connect(_delete_confirmed)
	delete_dialog.canceled.connect(func() -> void: _pending_delete_id = "")
	add_child(delete_dialog)


func label(parent: Node, text: String) -> Label:
	var item := Label.new()
	item.text = text
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(item)
	return item


func rich(parent: Node) -> RichTextLabel:
	var item := RichTextLabel.new()
	item.bbcode_enabled = true
	item.selection_enabled = true
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(item)
	return item


func panel(parent: Node, width: int) -> VBoxContainer:
	var item := PanelContainer.new()
	item.custom_minimum_size.x = width
	if width == 0: item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.105, 0.15, 1)
	style.set_content_margin_all(12)
	style.set_corner_radius_all(8)
	item.add_theme_stylebox_override("panel", style)
	parent.add_child(item)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	item.add_child(column)
	return column


func selector(parent: Node) -> OptionButton:
	var item := OptionButton.new()
	item.fit_to_longest_item = false
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.custom_minimum_size.y = 44
	parent.add_child(item)
	return item


func button(parent: Node, text: String, action: Callable) -> Button:
	var item := Button.new()
	item.text = text
	item.custom_minimum_size.y = 44
	item.pressed.connect(action)
	parent.add_child(item)
	return item


func choice(item: OptionButton, text: String, id: String) -> void:
	item.add_item(text)
	item.set_item_metadata(item.item_count - 1, id)


func select_id(item: OptionButton, id: String) -> void:
	for index: int in item.item_count:
		if str(item.get_item_metadata(index)) == id: item.select(index); return
	choice(item, "不可用：" + id, id)
	item.select(item.item_count - 1)


func present(template_id: String = "") -> void:
	show()
	if not builds.open(): status_label.text = builds.error_message; save_button.disabled = true; apply_button.disabled = true; return
	load_preset(builds.selected_id())
	if draft.has("selected_persistent_dog_ids") and builds.store.state.data.kennel_data.get("persistent_dogs", {}).has(template_id):
		selected_slot = maxi(0, draft.selected_persistent_dog_ids.find(template_id))
		slot_selector.select(selected_slot)
		draft.selected_persistent_dog_ids[selected_slot] = template_id
		draft.selected_character_template_ids[selected_slot] = builds.store.state.data.kennel_data.persistent_dogs[template_id].breed_template_id
		refresh_slot()
	elif not template_id.is_empty() and builds.store.state.data.kennel_data.owned_characters.has(template_id):
		selected_slot = maxi(0, draft.selected_character_template_ids.find(template_id))
		slot_selector.select(selected_slot)
		draft.selected_character_template_ids[selected_slot] = template_id
		refresh_slot()
	preset_selector.grab_focus()


func load_preset(id: String, replacement: Dictionary = {}) -> void:
	selected_build_id = id
	draft = builds.get_preset(id) if replacement.is_empty() else replacement.duplicate(true)
	if draft.is_empty(): draft = builds.default_preset()
	var structural: bool = draft.get("selected_character_template_ids") is Array and draft.selected_character_template_ids.size() == 2 and draft.get("starting_skill_loadouts") is Array and draft.starting_skill_loadouts.size() == 2 and draft.get("starting_trait_config") is Array and draft.starting_trait_config.size() == 2 and draft.get("starting_deck_config") is Array
	if not structural:
		status_label.text = "预设结构无效，原数据已保留；请点击恢复默认后保存修复。"
		save_button.disabled = true
		apply_button.disabled = true
		return
	_refreshing = true
	preset_selector.clear()
	for row: Dictionary in builds.list_presets():
		choice(preset_selector, str(row.data.get("display_name", row.id)) + (" · 需修复" if not row.errors.is_empty() else ""), row.id)
	if preset_selector.item_count == 0: choice(preset_selector, "暂无预设，请新建", "")
	select_id(preset_selector, id)
	name_input.text = str(draft.get("display_name", ""))
	template_selector.clear()
	if draft.has("selected_persistent_dog_ids"):
		for dog_id: String in builds.store.state.data.kennel_data.persistent_dogs:
			var dog: Dictionary = builds.store.state.data.kennel_data.persistent_dogs[dog_id]
			choice(template_selector, dog.display_name + " · " + preload("res://meta/persistent_dog_view.gd").status(dog), dog_id)
	else:
		for template: String in builds.store.state.data.kennel_data.owned_characters:
			var definition: Resource = Normal.get_character(template)
			if definition != null: choice(template_selector, definition.display_name, template)
	trait_selector.clear()
	choice(trait_selector, "无特质", "")
	for trait_id: String in builds.store.state.data.unlocked_content.traits:
		var definition: Resource = Traits.get_trait(trait_id)
		if Traits.is_equippable(definition): choice(trait_selector, definition.display_name, trait_id)
	skill_list.clear()
	var ids: Array = Skills.SKILLS.keys()
	ids.sort()
	for skill_id: String in ids:
		var definition: Resource = Skills.SKILLS[skill_id]
		skill_list.add_item(definition.display_name + ("" if builds.store.state.data.unlocked_content.skills.has(skill_id) else " · 未研究"))
		skill_list.set_item_metadata(skill_list.item_count - 1, skill_id)
	for card_id: String in deck_counts:
		deck_counts[card_id].value = draft.get("starting_deck_config", []).count(card_id)
	_refreshing = false
	dirty = false
	refresh_slot()
	if skill_list.item_count > 0: skill_list.select(0); _skill_selected(0)
	validate_draft()


func refresh_slot() -> void:
	if draft.is_empty(): return
	select_id(template_selector, str(draft.selected_persistent_dog_ids[selected_slot] if draft.has("selected_persistent_dog_ids") else draft.selected_character_template_ids[selected_slot]))
	select_id(trait_selector, str(draft.starting_trait_config[selected_slot]))
	var definition: Resource = Normal.get_character(str(draft.selected_character_template_ids[selected_slot]))
	stats_label.text = "角色模板不可用；请选择已拥有角色。"
	if definition != null:
		var stats: Resource = definition.stats
		stats_label.text = "%s\n\n生命 %d · 攻击 %d\n敏捷 %d · 法术 %d\n沉着 %d\nAP %d · 移动 %d\n\n%s" % [definition.display_name, stats.max_hp, stats.attack_power, stats.agility, stats.spell_power, stats.composure, definition.max_ap, definition.move_range, "普通角色基础模板；战斗定位由技能组合决定。"]
	if draft.has("selected_persistent_dog_ids"):
		var dog: Dictionary = builds.store.state.data.kennel_data.persistent_dogs.get(draft.selected_persistent_dog_ids[selected_slot], {})
		stats_label.text = preload("res://meta/persistent_dog_view.gd").attributes(dog)
		if not dog.is_empty(): stats_label.text = dog.display_name + "\n" + stats_label.text + "\n" + preload("res://meta/persistent_dog_view.gd").description(dog)
	var values: Variant = draft.starting_skill_loadouts[selected_slot]
	for index: int in 2:
		var id: String = str(values[index]) if values is Array and values.size() > index else ""
		var skill: Resource = Skills.get_skill(id)
		equipped_labels[index].text = "槽 %d：%s" % [index + 1, skill.display_name if skill != null else "无效 / 未配置"]
	refresh_synergy()


func _template_selected(index: int) -> void:
	var id: String = str(template_selector.get_item_metadata(index))
	if draft.has("selected_persistent_dog_ids"):
		draft.selected_persistent_dog_ids[selected_slot] = id
		draft.selected_character_template_ids[selected_slot] = builds.store.state.data.kennel_data.persistent_dogs[id].breed_template_id
	else: draft.selected_character_template_ids[selected_slot] = id
	dirty = true
	refresh_slot()
	validate_draft()


func _trait_selected(index: int) -> void:
	draft.starting_trait_config[selected_slot] = str(trait_selector.get_item_metadata(index))
	dirty = true
	refresh_synergy()
	validate_draft()


func _skill_selected(index: int) -> void:
	selected_skill = str(skill_list.get_item_metadata(index))
	var skill: Resource = Skills.get_skill(selected_skill)
	var lines := PackedStringArray([skill.display_name, Scaling.description_text(skill), "AP %d · CD %d · 范围 %d" % [skill.ap_cost, skill.cooldown, skill.range]])
	for key: String in ["setup_tags", "payoff_tags"]:
		for tag: int in skill.get(key): lines.append(("提供 " if key == "setup_tags" else "利用 ") + Tags.display_name(tag))
	skill_details.text = "\n".join(lines)
	for item: Button in equip_buttons: item.disabled = not builds.store.state.data.unlocked_content.skills.has(selected_skill)


func equip_selected(index: int) -> void:
	if not builds.store.state.data.unlocked_content.skills.has(selected_skill): status_label.text = "技能尚未研究，请前往研究中心。"; return
	if not draft.starting_skill_loadouts[selected_slot] is Array or draft.starting_skill_loadouts[selected_slot].size() != 3: status_label.text = "技能槽记录无效，请恢复默认修复。"; return
	draft.starting_skill_loadouts[selected_slot][index] = selected_skill
	dirty = true
	refresh_slot()
	validate_draft()


func refresh_synergy() -> void:
	var context: Array = []
	for slot: int in 2:
		var values: Variant = draft.starting_skill_loadouts[slot]
		if values is Array:
			for id: Variant in values:
				var descriptor: Dictionary = Synergy.describe_skill(str(id), str(slot))
				if not descriptor.is_empty(): context.append(descriptor)
		var descriptor: Dictionary = Synergy.describe_trait(str(draft.starting_trait_config[slot]), str(slot))
		if not descriptor.is_empty(): context.append(descriptor)
	var pairs: Dictionary = {}
	for descriptor: Dictionary in context:
		for pair: Dictionary in Synergy.compare(descriptor, context).matching_pairs:
			var text: String = "%s → %s" % [content_name(pair.setup_id), content_name(pair.payoff_id)]
			pairs[text] = true
	synergy_label.text = "直接机制联动\n" + ("\n".join(pairs.keys()) if not pairs.is_empty() else "当前组合未检测到直接联动。\n共享主题不代表强联动，可自由组合。")


func content_name(id: String) -> String:
	var definition: Resource = Skills.get_skill(id)
	if definition == null: definition = Traits.get_trait(id)
	if definition == null: definition = Cards.get_card(id)
	return definition.display_name if definition != null else id


func _deck_changed(_value: float) -> void:
	if _refreshing: return
	var ids: Array = []
	for id: String in deck_counts:
		for index: int in int(deck_counts[id].value): ids.append(id)
	draft.starting_deck_config = ids
	dirty = true
	validate_draft()


func validate_draft() -> void:
	draft.display_name = name_input.text
	var errors: Array[String] = Service.Validation.errors_for_meta(draft, builds.store.state.data)
	status_label.text = "配置合法。保存后可应用到下一局。" if errors.is_empty() else "\n".join(errors.slice(0, 2))
	save_button.disabled = not errors.is_empty()
	apply_button.disabled = not errors.is_empty()
	deck_total.text = "共享牌库：%d / 12 张 · 每种最多 3 份" % draft.get("starting_deck_config", []).size()


func _preset_selected(index: int) -> void:
	if dirty:
		select_id(preset_selector, selected_build_id)
		status_label.text = "当前修改尚未保存；请先保存，或取消返回后重新进入。"
		return
	load_preset(str(preset_selector.get_item_metadata(index)))


func save_draft() -> bool:
	draft.display_name = name_input.text
	var id: String = builds.save_preset(draft, selected_build_id.is_empty())
	if id.is_empty(): status_label.text = builds.error_message; return false
	load_preset(id)
	status_label.text = "保存成功，预设已永久保存。"
	return true


func apply_draft() -> void:
	if not save_draft(): return
	if not builds.select_preset(selected_build_id): status_label.text = builds.error_message; return
	applied.emit(selected_build_id)
	close()


func create_preset() -> void:
	var record: Dictionary = builds.default_preset()
	record.display_name = name_input.text if not name_input.text.strip_edges().is_empty() else "新构筑"
	var id: String = builds.save_preset(record, true)
	if id.is_empty(): status_label.text = builds.error_message; return
	load_preset(id)


func copy_preset() -> void:
	var id: String = builds.copy_preset(selected_build_id, name_input.text + " 副本")
	if id.is_empty(): status_label.text = builds.error_message; return
	load_preset(id)


func rename_preset() -> void:
	if not builds.rename_preset(selected_build_id, name_input.text): status_label.text = builds.error_message; return
	load_preset(selected_build_id)
	status_label.text = "重命名成功，原配置已保留。"


func request_delete() -> void:
	_pending_delete_id = selected_build_id
	delete_dialog.popup_centered(Vector2i(420, 160))


func _delete_confirmed() -> void:
	if builds.delete_preset(_pending_delete_id, true): load_preset(builds.selected_id()); status_label.text = "预设已删除；请选择其他预设或创建默认构筑。"
	else: status_label.text = builds.error_message
	_pending_delete_id = ""


func restore_default() -> void:
	draft = builds.default_preset()
	draft.build_id = selected_build_id
	draft.display_name = name_input.text if not name_input.text.strip_edges().is_empty() else "基础构筑"
	var candidate: Dictionary = draft.duplicate(true)
	load_preset(selected_build_id, candidate)
	dirty = true
	refresh_slot()
	validate_draft()
	status_label.text = "已显示默认配置；点击保存后才会替换原预设。"


func resume_from_research() -> void:
	var pending: Dictionary = draft.duplicate(true)
	var was_dirty: bool = dirty
	builds.open()
	load_preset(selected_build_id, pending)
	dirty = was_dirty
	name_input.text = str(draft.get("display_name", ""))
	for id: String in deck_counts: deck_counts[id].set_value_no_signal(draft.get("starting_deck_config", []).count(id))
	refresh_slot()
	validate_draft()
	show()


func close() -> void:
	dirty = false
	hide()
	closed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

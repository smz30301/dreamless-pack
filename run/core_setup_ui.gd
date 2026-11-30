extends VBoxContainer

signal return_requested
signal launch_requested(seed_value: int, ids: Array, kits: Array)

const Departure = preload("res://run/core_departure.gd")
const Roster = preload("res://run/core_roster.gd")
const Art = preload("res://presentation/demo_art.gd")
const UiKit = preload("res://presentation/ui_kit.gd")

enum Page { TEAM, SKILLS, SEED, CONFIRM }

var roster: Roster
var departure := Departure.new()
var page := Page.TEAM
var selected: Array[String] = ["", "", "", ""]
var kits: Array = [[], [], [], []]
var seed_text := ""
var profile_error := ""
var next_button: Button
var feedback: Label
var hint_label: Label
var seed_input: LineEdit
var team_details: Array[Label] = []
var team_titles: Array[Label] = []
var team_stats: Array[Label] = []
var team_descriptions: Array[Label] = []
var team_status: Array[Label] = []
var skill_details: Dictionary[int, Label] = {}
var team_portraits: Array[Control] = []
var team_frames: Array[PanelContainer] = []


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	seed_text = str(randi() & 0x7fffffff)
	profile_error = departure.open()
	_show(Page.TEAM)


func _show(target: Page) -> void:
	page = target
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	team_details.clear()
	team_titles.clear()
	team_stats.clear()
	team_descriptions.clear()
	team_status.clear()
	skill_details.clear()
	team_portraits.clear()
	team_frames.clear()
	var subtitle := [
		"从犬舍选择 2 至 4 只不同的小狗。",
		"为每只小狗装备最多三项技能，三槽可以留空。",
		"相同队伍、配装和 Seed 将复现开场的随机顺序。",
		"核对出战队伍、各自技能和 Seed。",
	]
	var header := HBoxContainer.new()
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(header)
	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	header.add_child(title_col)
	UiKit.kicker(title_col, "开局流程  %02d / 04" % (page + 1))
	UiKit.heading(title_col, ["组队", "技能配装", "设置 Seed", "确认开局"][page], UiKit.TYPE_H2)
	UiKit.muted(title_col, subtitle[page], UiKit.TYPE_SMALL)
	var rail := HBoxContainer.new()
	rail.alignment = BoxContainer.ALIGNMENT_END
	rail.add_theme_constant_override("separation", 6)
	header.add_child(rail)
	for step in 4:
		var tick := ColorRect.new()
		tick.custom_minimum_size = Vector2(34, 3)
		tick.color = UiKit.GOLD if step <= page else Color("3b2f31")
		rail.add_child(tick)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	var content := GridContainer.new()
	content.columns = 1 if page == Page.SEED else 2
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("h_separation", 16)
	content.add_theme_constant_override("v_separation", 12)
	scroll.add_child(content)
	var focus: Control
	if page == Page.SEED:
		focus = _build_seed(content)
	else:
		for index in Roster.MAX_PARTY_SIZE:
			if page != Page.TEAM and selected[index].is_empty():
				continue
			var column := _slot_panel(content, "队伍槽 %d" % (index + 1))
			match page:
				Page.TEAM:
					var selector := _build_dog(column, index)
					if focus == null:
						focus = selector
				Page.SKILLS:
					var selector := _build_skills(column, index)
					if focus == null:
						focus = selector
				Page.CONFIRM:
					_build_summary(column, index)
	feedback = _label(self, "")
	feedback.add_theme_font_size_override("font_size", UiKit.TYPE_SMALL)
	feedback.modulate = UiKit.DANGER
	feedback.custom_minimum_size.y = 22
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 12)
	add_child(actions)
	hint_label = UiKit.label(actions, _hint_text(), UiKit.TYPE_TINY, UiKit.DIM)
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var back := _button(actions, ["返回主界面", "返回选队", "返回配装", "返回修改"][page], _back)
	back.theme_type_variation = "GhostButton"
	next_button = _button(actions, ["技能配装", "确认配装", "核对开局", "开始游戏"][page], _advance)
	next_button.theme_type_variation = "PrimaryButton"
	_refresh()
	if focus != null and profile_error.is_empty():
		focus.grab_focus()
		if page == Page.SEED:
			seed_input.edit()
			seed_input.select_all()
	elif not next_button.disabled:
		next_button.grab_focus()
	else:
		back.grab_focus()


func _slot_panel(parent: Control, heading: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style := UiKit.flat(UiKit.PANEL, UiKit.BORDER, 0, 0)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := UiKit.heading(header, heading, UiKit.TYPE_H3)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var slot_tag := heading.split(" ")[-1]
	UiKit.pill(header, "槽位 " + slot_tag, UiKit.GOLD)
	UiKit.rule(column, Color("4a3a35"))
	return column


func _build_dog(column: Control, index: int) -> OptionButton:
	UiKit.label(column, "队员", UiKit.TYPE_TINY, UiKit.DIM, true)
	var selector := _selector(column, "Dog%d" % (index + 1))
	_choice(selector, "未选择", "")
	for id: String in departure.ids():
		var reason := departure.eligibility(id)
		var label := departure.name_for(id)
		if not reason.is_empty():
			label += " · " + reason
		_choice(selector, label, id, reason)
	_select(selector, selected[index])
	selector.disabled = not profile_error.is_empty()
	selector.item_selected.connect(func(_item: int) -> void: _pick_dog(index, String(selector.get_selected_metadata())))

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	column.add_child(body)
	var frame := PanelContainer.new()
	frame.theme_type_variation = "SunkPanel"
	frame.custom_minimum_size = Vector2(196, 204)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var frame_style := UiKit.flat(UiKit.PANEL_SUNK, UiKit.BORDER, 0, 0)
	frame_style.set_content_margin_all(8)
	frame.add_theme_stylebox_override("panel", frame_style)
	body.add_child(frame)
	var portrait := Control.new()
	portrait.custom_minimum_size = Vector2(178, 188)
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(portrait)
	portrait.draw.connect(func() -> void:
		var id := selected[index]
		var breed := "CORGI"
		if not id.is_empty():
			var role := Departure.Specials.role(id)
			breed = departure.kennel.persistent_dogs[id].breed_template_id if role.is_empty() else Departure.Specials.roster().roles[role].breed
		var center := Vector2(floorf(portrait.size.x / 2.0), 104)
		var shadow := PackedVector2Array()
		for step in 18:
			var angle := TAU * step / 18.0
			shadow.append(center + Vector2(cos(angle) * 34.0, 54.0 + sin(angle) * 7.0))
		portrait.draw_colored_polygon(shadow, Color(0.04, 0.03, 0.04, 0.42))
		for layer: Texture2D in Art.dog_layers(id, breed, "front", 0):
			if layer != null:
				portrait.draw_texture_rect(layer, Rect2(center - Vector2(80, 80), Vector2(160,160)), false,
					Color.WHITE if not id.is_empty() else Color(1,1,1,0.28)))
	team_portraits.append(portrait)
	team_frames.append(frame)

	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 3)
	body.add_child(detail)
	var name_row := HBoxContainer.new()
	detail.add_child(name_row)
	var name_label := UiKit.label(name_row, "未选择", UiKit.TYPE_H3, UiKit.CREAM, true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var status_label := UiKit.label(name_row, "", UiKit.TYPE_TINY, UiKit.MUTED)
	status_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	team_titles.append(name_label)
	team_status.append(status_label)
	UiKit.rule(detail)
	team_details.append(UiKit.label(detail, "从上方名单选择一只小狗。", UiKit.TYPE_SMALL, UiKit.CREAM))
	team_stats.append(team_details[team_details.size() - 1])
	team_descriptions.append(UiKit.label(detail, "", UiKit.TYPE_SMALL, UiKit.MUTED))
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.add_child(fill)
	var note := UiKit.label(detail, "个体档案  ·  初始犬舍", 13, UiKit.DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_OFF
	return selector


func _pick_dog(index: int, id: String) -> void:
	if id != selected[index]:
		selected[index] = id
		kits[index] = [] if id.is_empty() else departure.initial_loadout(id)
	_refresh()


func _build_skills(column: Control, index: int) -> OptionButton:
	_label(column, departure.name_for(selected[index]))
	var first: OptionButton
	for slot in 3:
		var row := HBoxContainer.new()
		column.add_child(row)
		var key := _label(row, "%s 槽" % "QWE"[slot])
		key.custom_minimum_size.x = 52
		var selector := _selector(row, "Skill%d_%d" % [index + 1, slot + 1])
		if slot == 0:
			first = selector
		var fixed := departure.fixed_loadout(selected[index])
		if not fixed:
			_choice(selector, "未装备", "")
		var options: Array = [kits[index][slot]] if fixed else departure.skills
		for id: String in options:
			_choice(selector, roster.title(id), id, "", roster.skill_detail(id))
		_select(selector, kits[index][slot])
		selector.item_selected.connect(func(_item: int) -> void: _pick_skill(index, slot, String(selector.get_selected_metadata())))
		selector.focus_entered.connect(func() -> void: _show_skill(index, slot))
		selector.mouse_entered.connect(func() -> void: _show_skill(index, slot))
	column.add_child(HSeparator.new())
	skill_details[index] = _label(column, "选择一个技能槽以查看效果。")
	_show_skill(index, 0)
	return first


func _pick_skill(index: int, slot: int, id: String) -> void:
	kits[index][slot] = id
	_show_skill(index, slot)
	_refresh()


func _show_skill(index: int, slot: int) -> void:
	if not skill_details.has(index):
		return
	var id: String = kits[index][slot]
	skill_details[index].text = "%s 槽未装备技能，可以留空。" % "QWE"[slot] if id.is_empty() else roster.title(id) + "\n" + roster.skill_detail(id)


func _build_seed(parent: Control) -> Control:
	var column := _slot_panel(parent, "开局种子")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	_label(row, "Seed").autowrap_mode = TextServer.AUTOWRAP_OFF
	seed_input = LineEdit.new()
	seed_input.name = "RunSeed"
	seed_input.text = seed_text
	seed_input.custom_minimum_size = Vector2(180, 44)
	row.add_child(seed_input)
	seed_input.text_changed.connect(func(value: String) -> void:
		seed_text = value
		_refresh())
	seed_input.text_submitted.connect(func(_value: String) -> void: _advance())
	_button(row, "随机生成", _reroll)
	_label(column, "输入 0 至 2147483647 的整数。")
	return seed_input


func _reroll() -> void:
	seed_text = str(randi() & 0x7fffffff)
	seed_input.text = seed_text
	_refresh()


func _build_summary(column: Control, index: int) -> void:
	_label(column, departure.name_for(selected[index]))
	for slot in 3:
		var id := String(kits[index][slot]) if slot < kits[index].size() else ""
		if id.is_empty():
			_label(column, "%s  未装备" % "QWE"[slot])
			continue
		var skill := roster.skills[id]
		_label(column, "%s  %s    %d AP · 冷却 %d" % ["QWE"[slot], roster.title(skill.id), skill.ap_cost, skill.cooldown])


func _validation() -> String:
	if not profile_error.is_empty():
		return profile_error
	if departure.eligible_ids().size() < Roster.MIN_PARTY_SIZE:
		return "犬舍当前可出战的个体不足两只。"
	var filled := selected.filter(func(id: String) -> bool: return not id.is_empty())
	if not Roster.valid_party_size(filled.size()):
		return "请选择 2 至 4 名队员。"
	var seen := {}
	for id: String in filled:
		if seen.has(id):
			return "同一只小狗不能同时占用多个队伍槽。"
		seen[id] = true
	if page == Page.TEAM:
		return ""
	for index in Roster.MAX_PARTY_SIZE:
		if selected[index].is_empty():
			continue
		var kit: Array = kits[index]
		if kit.size() > 3:
			return "队伍槽 %d 的技能槽超过三项。" % (index + 1)
		var chosen: Array = kit.filter(func(id: Variant) -> bool: return id is String and not String(id).is_empty())
		var seen_skills := {}
		for id: Variant in chosen:
			if seen_skills.has(id):
				return "队伍槽 %d 的技能不能重复。" % (index + 1)
			seen_skills[id] = true
		if not departure.valid_loadout(selected[index], kit):
			return "队伍槽 %d 的技能不在本局可用范围。" % (index + 1)
	if page >= Page.SEED:
		var value := seed_text.strip_edges()
		if value.length() > 11 or not value.is_valid_int() or int(value) < 0 or int(value) > 2147483647:
			return "Seed 必须是 0 至 2147483647 的整数。"
	return ""


func _split_dog_details(text: String) -> Dictionary:
	var blocks: Array = Array(text.split("\n\n"))
	var lines: Array = Array(blocks[0].split("\n"))
	var header: String = str(lines[0])
	if lines.size() > 1:
		var rest: String = "\n".join(PackedStringArray(lines.slice(1)))
		var rebuilt: Array = [header, rest]
		rebuilt.append_array(blocks.slice(1))
		blocks = rebuilt
	var bits: Array = Array(header.split(" · "))
	var title: String = header
	var status: String = ""
	if bits.size() >= 2:
		title = str(bits[0])
		status = str(bits[1])
	var stats: String = str(blocks[1]) if blocks.size() > 1 else ""
	var description: String = str("\n\n".join(PackedStringArray(blocks.slice(2)))) if blocks.size() > 2 else ""
	return {"title": title, "status": status, "stats": stats, "description": description}


func _hint_text() -> String:
	var hints: Array[String] = [
		"已选 %d / %d 只 · 至少选择 %d 只" % [selected.filter(func(id: String) -> bool: return not id.is_empty()).size(),
			Roster.MAX_PARTY_SIZE, Roster.MIN_PARTY_SIZE],
		"三槽可留空，已装备的技能不能重复",
		"同队伍、配装与 Seed 可复现开局",
		"Seed  " + seed_text + "   ·   开始后写入存档"]
	return hints[page]


func _refresh() -> void:
	if hint_label != null:
		hint_label.text = _hint_text()
	for index in team_details.size():
		var id := selected[index]
		if id.is_empty():
			team_titles[index].text = "未选择"
			team_status[index].text = ""
			team_details[index].text = "从上方名单选择一只小狗。"
			team_descriptions[index].text = ""
		else:
			var parts := _split_dog_details(departure.dog_details(id))
			team_titles[index].text = parts.title
			team_status[index].text = parts.status
			team_status[index].add_theme_color_override("font_color",
				UiKit.GOOD if parts.status in ["可出战", "冒险中"] else UiKit.DANGER)
			team_details[index].text = parts.stats
			team_descriptions[index].text = parts.description
		var frame_style := UiKit.flat(UiKit.PANEL_SUNK,
			UiKit.GOLD if not id.is_empty() else UiKit.BORDER, 0, 0)
		frame_style.set_content_margin_all(8)
		team_frames[index].add_theme_stylebox_override("panel", frame_style)
		team_portraits[index].queue_redraw()
	var error := _validation()
	feedback.text = error
	feedback.modulate = Color("efa88c")
	next_button.disabled = not error.is_empty()
	next_button.focus_mode = Control.FOCUS_NONE if next_button.disabled else Control.FOCUS_ALL


func _advance() -> void:
	if page == Page.SEED:
		seed_text = seed_input.text
	if not _validation().is_empty():
		_refresh()
		return
	if page == Page.CONFIRM:
		var members: Array[String] = []
		var loadouts: Array = []
		for index in Roster.MAX_PARTY_SIZE:
			if not selected[index].is_empty():
				members.append(selected[index])
				loadouts.append(kits[index].duplicate())
		launch_requested.emit(int(seed_text.strip_edges()), members, loadouts)
	else:
		if page == Page.SEED:
			seed_text = str(int(seed_text.strip_edges()))
		_show(page + 1)


func display_error(error: String) -> void:
	feedback.text = error


func _back() -> void:
	if page == Page.TEAM:
		return_requested.emit()
	else:
		_show(page - 1)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


func _label(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(136, 44)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _selector(parent: Control, control_name: String) -> OptionButton:
	var selector := OptionButton.new()
	selector.name = control_name
	selector.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	selector.fit_to_longest_item = false
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector.custom_minimum_size.y = 44
	parent.add_child(selector)
	return selector


func _choice(selector: OptionButton, text: String, id: String, reason: String = "", tooltip: String = "") -> void:
	selector.add_item(text)
	var index := selector.item_count - 1
	selector.set_item_metadata(index, id)
	selector.set_item_disabled(index, not reason.is_empty())
	selector.get_popup().set_item_tooltip(index, reason if not reason.is_empty() else tooltip)


func _select(selector: OptionButton, id: String) -> void:
	for index in selector.item_count:
		if selector.get_item_metadata(index) == id:
			selector.select(index)
			return

extends VBoxContainer

const Content = preload("res://content_integration/battle_content.gd")
const Dogs = preload("res://meta/persistent_dog_service.gd")
const Dog = preload("res://meta/persistent_dog_record.gd")

var map_select: OptionButton
var preset_select: OptionButton
var enemy_select: OptionButton
var seed_input: SpinBox
var random_count: SpinBox
var map_details: Label
var threat_label: Label
var enemy_details: Label
var enemy_list: ItemList
var add_enemy_button: Button
var remove_enemy_button: Button
var team_heading: Label
var team_rows: VBoxContainer
var team_buttons: Array[CheckBox] = []
var history_label: Label
var enemy_ids: Array[String] = []


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(columns)
	var map_column := _column(columns)
	var encounter := _column(columns)
	_label(map_column, "战场与队伍", 22)
	map_select = _selector(map_column, "选择地图")
	for map: Resource in Content.maps():
		_add_choice(map_select, map.battlefield.display_name, map.battlefield.battlefield_id)
	map_select.item_selected.connect(func(_index: int) -> void:
		_update_map()
		if _preset_id() == "map_default": _apply_preset())
	map_details = _label(map_column, "")
	var seeds := HFlowContainer.new()
	map_column.add_child(seeds)
	_label(seeds, "随机种子").autowrap_mode = TextServer.AUTOWRAP_OFF
	seed_input = _spinner(seeds, 0, 2147483647, 16001)
	seed_input.get_line_edit().accessibility_name = "战斗随机种子"
	_button(seeds, "换一个随机种子").pressed.connect(func() -> void:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		seed_input.value = rng.randi_range(0, 2147483647))
	team_heading = _label(map_column, "测试犬舍 · 选择两只小狗", 18)
	team_rows = VBoxContainer.new()
	map_column.add_child(team_rows)
	history_label = _label(map_column, "")
	_label(encounter, "敌人编组", 22)
	preset_select = _selector(encounter, "选择固定遭遇")
	_add_choice(preset_select, "单个步兵（基础编组）", "basic")
	_add_choice(preset_select, "当前地图默认编组", "map_default")
	for row: Dictionary in Content.Threat.encounters():
		_add_choice(preset_select, "%s · %s · 威胁 %.1f" % [row.id, row.tier, Content.Threat.evaluate(row.composition).score], row.id)
	_add_choice(preset_select, "自定义编组", "custom")
	preset_select.item_selected.connect(func(_index: int) -> void: _apply_preset())
	var random := HFlowContainer.new()
	encounter.add_child(random)
	_label(random, "随机人数").autowrap_mode = TextServer.AUTOWRAP_OFF
	random_count = _spinner(random, 1, Content.MAX_ENEMIES, 3)
	_button(random, "按种子随机编组").pressed.connect(func() -> void:
		_set_custom_enemies(Content.random_ids(int(seed_input.value), int(random_count.value))))
	enemy_select = _selector(encounter, "从49种敌人选择")
	for id: String in Content.Catalog.TYPES:
		_add_choice(enemy_select, "%s · %s" % [Content.Catalog.TYPES[id].display_name, id], id)
	enemy_select.item_selected.connect(func(_index: int) -> void: _show_enemy())
	enemy_details = _label(encounter, "")
	var actions := HFlowContainer.new()
	encounter.add_child(actions)
	add_enemy_button = _button(actions, "加入所选敌人")
	add_enemy_button.pressed.connect(func() -> void:
		if enemy_ids.size() >= Content.MAX_ENEMIES: return
		enemy_ids.append(str(enemy_select.get_selected_metadata()))
		_set_custom_enemies(enemy_ids.duplicate()))
	remove_enemy_button = _button(actions, "移除列表所选")
	remove_enemy_button.pressed.connect(func() -> void:
		var selected := enemy_list.get_selected_items()
		if not selected.is_empty():
			enemy_ids.remove_at(selected[0])
			_set_custom_enemies(enemy_ids.duplicate()))
	_button(actions, "清空编组").pressed.connect(func() -> void: _set_custom_enemies([]))
	enemy_list = ItemList.new()
	enemy_list.accessibility_name = "本场敌人列表"
	enemy_list.custom_minimum_size.y = 124
	encounter.add_child(enemy_list)
	enemy_list.item_selected.connect(func(_index: int) -> void: remove_enemy_button.disabled = false)
	threat_label = _label(encounter, "")
	_update_map()
	_show_enemy()
	_apply_preset()


func map_id() -> String:
	return str(map_select.get_selected_metadata())


func selected_dogs() -> Array[String]:
	var ids: Array[String] = []
	for button: CheckBox in team_buttons:
		if button.button_pressed: ids.append(str(button.get_meta("dog_id")))
	return ids


func show_team(kennel: Dictionary, state: RefCounted) -> void:
	for child: Node in team_rows.get_children(): child.free()
	team_buttons.clear()
	if state == null:
		team_heading.text = "测试犬舍 · 选择两只待命小狗"
		var selected := 0
		for dog: Dictionary in kennel.get("persistent_dogs", {}).values():
			var button := CheckBox.new()
			var visible := Dog.visible_stats(dog)
			button.text = "%s · %s · 生命 %s / 攻击 %s / 敏捷 %s" % [dog.display_name, Dogs.availability(dog), visible.max_hp, visible.attack_power, visible.agility]
			button.custom_minimum_size.y = 36
			button.set_meta("dog_id", dog.persistent_dog_id)
			button.disabled = not Dogs.deployment_error(kennel, dog.persistent_dog_id).is_empty()
			if not button.disabled and selected < 2:
				button.button_pressed = true
				selected += 1
			team_rows.add_child(button)
			team_buttons.append(button)
		history_label.text = "完成一局后的存活成员需要休整一局。"
		return
	team_heading.text = "本次出战队伍"
	for member: RefCounted in state.party_members:
		var dog: Dictionary = kennel.persistent_dogs[member.persistent_dog_id]
		var life: String = "在队" if member.is_active and member.is_alive and state.run_outcome == "IN_PROGRESS" else Dogs.availability(dog)
		var condition: String = preload("res://run/run_injury_state.gd").description(member)
		_label(team_rows, "%s · %s · 生命 %d/%d · 压力 %d/6 · %s" % [member.display_name, life, member.current_hp, member.stats_snapshot.max_hp, member.current_stress, condition])
	var recent := PackedStringArray()
	for row: Dictionary in state.completed_battles.slice(-5):
		var map := Content.map_by_id(row.map_id)
		recent.append("%s · %s · %d 轮 · Seed %d" % [map.battlefield.display_name, "胜利" if row.result_type == "VICTORY" else "失败", row.round_count, row.seed])
	history_label.text = "整合路线 · 已完成 %d 场\n%s" % [state.completed_battles.size(), "\n".join(recent)]


func restore_controls(selection: Dictionary) -> void:
	if selection.is_empty(): return
	for index: int in map_select.item_count:
		if map_select.get_item_metadata(index) == selection.map_id: map_select.select(index); break
	seed_input.value = selection.seed
	_set_custom_enemies(selection.enemy_ids)
	_update_map()


func _set_enemies(ids: Array) -> void:
	enemy_ids.assign(ids)
	_rebuild_enemies()


func _set_custom_enemies(ids: Array) -> void:
	preset_select.select(preset_select.item_count - 1)
	_set_enemies(ids)


func _rebuild_enemies() -> void:
	enemy_list.clear()
	var counts: Dictionary = {}
	for id: String in enemy_ids:
		enemy_list.add_item(Content.Catalog.TYPES[id].display_name + " · " + id)
		counts[id] = int(counts.get(id, 0)) + 1
	add_enemy_button.disabled = enemy_ids.size() >= Content.MAX_ENEMIES
	remove_enemy_button.disabled = true
	var groups: Array[Dictionary] = []
	for id: String in counts: groups.append({"enemy_id": id, "count": counts[id]})
	var rating := Content.Threat.evaluate(groups)
	threat_label.text = "%d / %d 名敌人%s" % [enemy_ids.size(), Content.MAX_ENEMIES, " · 威胁 %.2f" % rating.score if rating.valid else ""]


func _preset_id() -> String:
	return str(preset_select.get_selected_metadata())


func _apply_preset() -> void:
	if _preset_id() == "custom": return
	_set_enemies(["grunt"] if _preset_id() == "basic" else Content.preset_ids(Content.map_by_id(map_id()), _preset_id()))


func _update_map() -> void:
	var map := Content.map_by_id(map_id())
	map_details.text = "%s · %s\n主题：%s\n机关：%s\n目标：%s" % [map.battlefield.display_name, map.battlefield.battlefield_id,
		map.description, map.mechanism.display_name, map.objective_text]


func _show_enemy() -> void:
	enemy_details.text = Content.enemy_description(str(enemy_select.get_selected_metadata()))


func _column(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 9)
	scroll.add_child(box)
	return box


func _label(parent: Control, title: String, font_size: int = 16) -> Label:
	var label := Label.new()
	label.text = title
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _selector(parent: Control, label: String) -> OptionButton:
	var picker := OptionButton.new()
	picker.accessibility_name = label
	picker.fit_to_longest_item = false
	picker.custom_minimum_size.y = 42
	parent.add_child(picker)
	return picker


func _add_choice(picker: OptionButton, label: String, id: String) -> void:
	picker.add_item(label)
	picker.set_item_metadata(picker.item_count - 1, id)
	if picker.item_count == 1: picker.select(0)


func _spinner(parent: Control, minimum: int, maximum: int, value: int) -> SpinBox:
	var input := SpinBox.new()
	input.min_value = minimum
	input.max_value = maximum
	input.step = 1
	input.value = value
	input.custom_minimum_size = Vector2(128, 40)
	parent.add_child(input)
	return input


func _button(parent: Control, title: String) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 40
	parent.add_child(button)
	return button

extends HBoxContainer

const Manager = preload("res://encounters/encounter_manager.gd")
var battle: Node
var selector: OptionButton
var preview: Label
var load_button: Button
var restart_button: Button
var debug_button: Button
var encounters: Array = []
var deployment_overlay: Node2D
var zones_button: CheckButton

func setup(controller: Node) -> void:
	battle = controller
	encounters = Manager.ENCOUNTERS.duplicate()
	if not encounters.any(func(data): return data.encounter_id == battle.encounter_data.encounter_id): encounters.append(battle.encounter_data)
	position = Vector2(24, 14)
	add_theme_constant_override("separation", 6)
	selector = OptionButton.new()
	selector.custom_minimum_size = Vector2(220, 34)
	for i in encounters.size():
		selector.add_item("遭遇：%02d · %s" % [i + 1, encounters[i].display_name])
		if encounters[i].encounter_id == battle.encounter_data.encounter_id: selector.select(i)
	add_child(selector)
	load_button = _button("加载遭遇", func(): battle.load_encounter(encounters[selector.selected]))
	restart_button = _button("重新开始", func(): battle.restart_encounter())
	debug_button = _button("目标评分", func(): battle.show_target_debug())
	preview = Label.new()
	preview.theme = theme
	preview.position = Vector2(24, 50)
	preview.add_theme_font_size_override("font_size", 13)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	battle.get_node("DebugUI").add_child(preview)
	selector.item_selected.connect(func(_index): _preview_selection())
	deployment_overlay = preload("res://ui/deployment_overlay.gd").new()
	deployment_overlay.grid = battle.grid
	deployment_overlay.z_index = 3
	deployment_overlay.visible = false
	battle.grid.add_child(deployment_overlay)
	zones_button = CheckButton.new()
	zones_button.text = "部署区"
	zones_button.position = Vector2(670, 108)
	zones_button.theme = theme
	zones_button.toggled.connect(func(enabled): deployment_overlay.visible = enabled; deployment_overlay.queue_redraw())
	battle.get_node("DebugUI").add_child(zones_button)
	_preview_selection()

func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(82, 34)
	button.pressed.connect(action)
	add_child(button)
	return button

func _preview_selection() -> void:
	var encounter: Resource = encounters[selector.selected]
	preview.text = ("10D · 遭遇实验室｜" if battle.encounter_sandbox else "") + Manager.enemy_list(encounter)
	preview.tooltip_text = "加载后替换整场战斗；难度 %d。%s" % [encounter.difficulty, encounter.debug_description]

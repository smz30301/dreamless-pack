extends CenterContainer

signal chosen(id: String, target: int)

const Relics = preload("res://run/core_relics.gd")
const Art = preload("res://presentation/demo_art.gd")
const UiKit = preload("res://presentation/ui_kit.gd")

var _data: Dictionary
var _options: Array
var _column: VBoxContainer
var _feedback: Label


func render(data: Dictionary, options: Array) -> void:
	_data = data
	_options = options
	size_flags_vertical = SIZE_EXPAND_FILL
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 16)
	add_child(_column)
	_show_options()


func display_error(error: String) -> void:
	_feedback.text = error
	_feedback.visible = not error.is_empty()


func _show_options() -> void:
	_reset("选择一个")
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	_column.add_child(row)
	var choices: Array[Button] = []
	for id: String in _options:
		var spec := Relics.definition(id)
		var button := Button.new()
		button.name = id
		button.custom_minimum_size = Vector2(110, 100)
		button.icon = Art.icon(id)
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		button.add_theme_constant_override("icon_max_width", 66)
		button.tooltip_text = "%s · %s\n%s" % [spec[0], spec[1], spec[5]]
		button.pressed.connect(_choose.bind(id))
		row.add_child(button)
		choices.append(button)
	_error_label()
	choices[0].grab_focus()
	choices[0].focus_neighbor_right = choices[0].get_path_to(choices[1])
	choices[1].focus_neighbor_left = choices[1].get_path_to(choices[0])


func _choose(id: String) -> void:
	var spec := Relics.definition(id)
	if spec[1] != "赋能":
		chosen.emit(id, -1)
		return
	_reset("绑定" + spec[0])
	var first: Button
	for index: int in Relics.binding_targets(_data, id):
		var button := Button.new()
		button.text = _data.departure[index].name
		button.pressed.connect(func() -> void: chosen.emit(id, index))
		_column.add_child(button)
		if first == null:
			first = button
	var back := Button.new()
	back.text = "返回遗物选择"
	back.pressed.connect(_show_options)
	_column.add_child(back)
	_error_label()
	(first if first != null else back).grab_focus()


func _reset(heading: String) -> void:
	for child: Node in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	var title := UiKit.heading(_column, heading, UiKit.TYPE_H2)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _error_label() -> void:
	_feedback = UiKit.label(_column, "", UiKit.TYPE_SMALL, UiKit.DANGER)
	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback.hide()

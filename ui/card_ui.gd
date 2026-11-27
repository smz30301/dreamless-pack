extends Button

const Scaling = preload("res://combat/combat_scaling_calculator.gd")
const CardInstance = preload("res://cards/card_instance.gd")
const CardData = preload("res://cards/card_data.gd")
const CARD_SIZE: Vector2 = Vector2(142.0, 120.0)
const INTERACTION_DURATION: float = 0.12

var card: CardInstance
var visual_root: PanelContainer
var animation_settings: RefCounted
var hovered: bool = false
var selected: bool = false
var _name_label: Label
var _cost_label: Label
var _description: Label
var _status: Label
var _face_style: StyleBoxFlat
var _interaction_tween: Tween
var _interaction_reference_speed: float = 1.0
var _presentation_hidden: bool = false
var _presentation_stopped: bool = false


func _ready() -> void:
	custom_minimum_size = CARD_SIZE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	visual_root = PanelContainer.new()
	visual_root.name = "VisualRoot"
	visual_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(visual_root)
	_face_style = StyleBoxFlat.new()
	_face_style.bg_color = Color("293541")
	_face_style.border_color = Color("536575")
	_face_style.set_border_width_all(2)
	_face_style.set_corner_radius_all(4)
	visual_root.add_theme_stylebox_override("panel", _face_style)
	var margin: MarginContainer = MarginContainer.new()
	for edge: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 4)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual_root.add_child(margin)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	margin.add_child(column)
	_name_label = _add_label(column, 16)
	_cost_label = _add_label(column, 13)
	_description = _add_label(column, 12)
	_description.max_lines_visible = 2
	_description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_status = _add_label(column, 12)
	_status.max_lines_visible = 1
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	mouse_entered.connect(func() -> void: set_hovered(true))
	mouse_exited.connect(func() -> void: set_hovered(false))
	resized.connect(_layout_visual)
	_layout_visual()


func _add_label(parent: Control, font_size: int) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func configure(instance: CardInstance, can_click: bool, active: bool, status: String, cost_text: String = "", source: Node2D = null) -> void:
	card = instance
	disabled = not can_click or _presentation_stopped
	active = active and not _presentation_stopped
	modulate = Color(0.58, 0.58, 0.58) if disabled else Color.WHITE
	_name_label.text = instance.data.display_name
	_cost_label.text = "%s 行动点" % (cost_text if not cost_text.is_empty() else str(instance.data.ap_cost))
	_description.text = Scaling.description_text(instance.data, source)
	_status.text = "已选中" if active else status
	_status.add_theme_color_override("font_color", Color("7cddd7") if active else Color("eeeeee"))
	tooltip_text = "%s / %s\n%s\n%s" % [instance.data.display_name, _cost_label.text, Scaling.description_text(instance.data, source), status]
	if selected != active:
		selected = active
		_update_visual_state()


func configure_presentation(settings: RefCounted) -> void:
	if animation_settings == settings:
		return
	_disconnect_settings()
	animation_settings = settings
	if animation_settings != null:
		animation_settings.changed.connect(_on_settings_changed)
	_update_visual_state(true)


func set_hovered(value: bool) -> void:
	if _presentation_stopped or hovered == value:
		return
	hovered = value
	_update_visual_state()


func set_presentation_hidden(value: bool) -> void:
	_presentation_hidden = value
	if is_instance_valid(visual_root):
		visual_root.visible = not value


func reset_presentation() -> void:
	hovered = false
	set_presentation_hidden(false)
	_update_visual_state(true)


func stop_presentation() -> void:
	_presentation_stopped = true
	hovered = false
	selected = false
	set_presentation_hidden(false)
	_update_visual_state(true)
	_disconnect_settings()
	disabled = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func interaction_tween_count() -> int:
	return 1 if _interaction_tween != null and _interaction_tween.is_valid() else 0


func _layout_visual() -> void:
	if not is_instance_valid(visual_root):
		return
	visual_root.size = size
	visual_root.pivot_offset = size * 0.5


func _update_visual_state(immediate: bool = false) -> void:
	if not is_instance_valid(visual_root):
		return
	_kill_interaction_tween()
	var factor: float = 1.12 if selected else (1.05 if hovered else 1.0)
	var target_position: Vector2 = Vector2(0.0, -12.0) if selected else Vector2.ZERO
	z_index = 12 if selected else (6 if hovered else 0)
	_face_style.border_color = Color("7cddd7") if selected else (Color("93b7c8") if hovered else Color("536575"))
	var seconds: float = INTERACTION_DURATION if animation_settings == null else animation_settings.duration(INTERACTION_DURATION)
	if immediate or _presentation_stopped or seconds <= 0.0 or not is_inside_tree():
		visual_root.scale = Vector2.ONE * factor
		visual_root.position = target_position
		visual_root.rotation = 0.0
		return
	_interaction_reference_speed = 1.0 if animation_settings == null else animation_settings.speed
	_interaction_tween = create_tween().set_parallel(true)
	_interaction_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_interaction_tween.tween_property(visual_root, "scale", Vector2.ONE * factor, seconds)
	_interaction_tween.tween_property(visual_root, "position", target_position, seconds)
	_interaction_tween.tween_property(visual_root, "rotation", 0.0, seconds)


func _on_settings_changed() -> void:
	if animation_settings.should_skip():
		_update_visual_state(true)
	elif _interaction_tween != null and _interaction_tween.is_valid():
		_interaction_tween.set_speed_scale(animation_settings.speed / _interaction_reference_speed)


func _kill_interaction_tween() -> void:
	if _interaction_tween != null and _interaction_tween.is_valid():
		_interaction_tween.kill()
	_interaction_tween = null


func _disconnect_settings() -> void:
	if animation_settings != null and animation_settings.changed.is_connected(_on_settings_changed):
		animation_settings.changed.disconnect(_on_settings_changed)


func _exit_tree() -> void:
	stop_presentation()

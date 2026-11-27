extends Button

const HOVER_DURATION: float = 0.14

var visual_root: PanelContainer
var details: RichTextLabel
var confirming: bool = false
var hovered: bool = false
var selected: bool = false
var animation_settings: RefCounted
var _title: Label
var _style: StyleBoxFlat
var _interaction_tween: Tween
var _reference_speed: float = 1.0
var _stopped: bool = false
var _layout_queued: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(0, 248)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_text = true
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
		add_theme_color_override("font_" + state + "_color", Color.TRANSPARENT)
	add_theme_color_override("font_color", Color.TRANSPARENT)
	add_theme_color_override("font_outline_color", Color.TRANSPARENT)
	visual_root = PanelContainer.new()
	visual_root.name = "VisualRoot"
	visual_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(visual_root)
	visual_root.minimum_size_changed.connect(_queue_layout_visual)
	_style = StyleBoxFlat.new()
	_style.bg_color = Color("182738")
	_style.border_color = Color("536b80")
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(8)
	for edge: String in ["left", "right", "top", "bottom"]:
		_style.set("content_margin_" + edge, 14.0)
	visual_root.add_theme_stylebox_override("panel", _style)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 12)
	visual_root.add_child(column)
	_title = Label.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.add_theme_font_size_override("font_size", 20)
	column.add_child(_title)
	details = RichTextLabel.new()
	details.name = "Details"
	details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details.fit_content = false
	details.scroll_active = false
	details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_theme_font_size_override("normal_font_size", 15)
	column.add_child(details)
	mouse_entered.connect(func() -> void: set_hovered(true))
	mouse_exited.connect(func() -> void: set_hovered(false))
	resized.connect(_layout_visual)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree(): reset_presentation())
	_layout_visual()


func configure(title: String, description: String, technical_details: String = "") -> void:
	text = title
	_title.text = title
	details.text = description
	tooltip_text = technical_details if not technical_details.is_empty() else description
	details.tooltip_text = ""


func _make_custom_tooltip(for_text: String) -> Object:
	var panel: PanelContainer = PanelContainer.new()
	var frame: StyleBoxFlat = StyleBoxFlat.new()
	frame.bg_color = Color("101b2a")
	frame.border_color = Color("7894ad")
	frame.set_border_width_all(1)
	frame.set_corner_radius_all(6)
	for edge: String in ["left", "right", "top", "bottom"]:
		frame.set("content_margin_" + edge, 12.0)
	panel.add_theme_stylebox_override("panel", frame)
	var label: Label = Label.new()
	label.text = for_text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = minf(560, get_viewport_rect().size.x - 48)
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color("f0f5fa"))
	panel.add_child(label)
	return panel


func configure_presentation(settings: RefCounted) -> void:
	_disconnect_settings()
	animation_settings = settings
	if animation_settings != null and not _stopped:
		animation_settings.changed.connect(_settings_changed)
	_update_pose(true)


func set_hovered(value: bool) -> void:
	if _stopped or confirming or (value and disabled) or hovered == value: return
	hovered = value
	_update_pose()


func set_confirming(value: bool) -> void:
	confirming = value
	hovered = false
	_update_pose(true)


func set_selected(value: bool) -> void:
	selected = value
	_update_pose(true)


func reset_presentation() -> void:
	confirming = false
	hovered = false
	selected = false
	_update_pose(true)
	if is_instance_valid(visual_root): visual_root.modulate = Color.WHITE


func stop_presentation() -> void:
	_stopped = true
	reset_presentation()
	_disconnect_settings()
	disabled = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func interaction_tween_count() -> int:
	return 1 if _interaction_tween != null and _interaction_tween.is_valid() else 0


func _layout_visual() -> void:
	_layout_queued = false
	if not is_instance_valid(visual_root): return
	visual_root.size = size
	visual_root.pivot_offset = size * 0.5


func _queue_layout_visual() -> void:
	if _layout_queued or not is_inside_tree(): return
	_layout_queued = true
	call_deferred("_layout_visual")


func _update_pose(immediate: bool = false) -> void:
	_kill_tween()
	if not is_instance_valid(visual_root): return
	var active: bool = hovered or confirming or selected
	z_index = 12 if confirming else (6 if hovered else (3 if selected else 0))
	_style.border_color = Color("9ce6de") if active else Color("536b80")
	_style.bg_color = Color("25434f") if selected else Color("182738")
	var factor: float = 1.08 if hovered else 1.0
	var offset: Vector2 = Vector2(0, -6) if hovered else Vector2.ZERO
	var seconds: float = HOVER_DURATION if animation_settings == null else animation_settings.duration(HOVER_DURATION)
	if immediate or seconds <= 0 or _stopped or not is_inside_tree():
		visual_root.scale = Vector2.ONE * factor
		visual_root.position = offset
		return
	_reference_speed = 1.0 if animation_settings == null else animation_settings.speed
	_interaction_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_interaction_tween.tween_property(visual_root, "scale", Vector2.ONE * factor, seconds)
	_interaction_tween.tween_property(visual_root, "position", offset, seconds)


func _settings_changed() -> void:
	if animation_settings.should_skip():
		_update_pose(true)
	elif _interaction_tween != null and _interaction_tween.is_valid():
		_interaction_tween.set_speed_scale(animation_settings.speed / _reference_speed)


func _kill_tween() -> void:
	if _interaction_tween != null and _interaction_tween.is_valid(): _interaction_tween.kill()
	_interaction_tween = null


func _disconnect_settings() -> void:
	if animation_settings != null and animation_settings.changed.is_connected(_settings_changed):
		animation_settings.changed.disconnect(_settings_changed)


func _exit_tree() -> void:
	stop_presentation()

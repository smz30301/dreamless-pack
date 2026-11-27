extends Button

const HOVER_DURATION: float = 0.12
const BREATH_DURATION: float = 1.2
const HIGHLIGHT: Color = Color("9ce6de")

var visual_root: PanelContainer
var animation_settings: RefCounted
var hovered: bool = false
var breath_strength: float = 0.0
var _style: StyleBoxFlat
var _base_border: Color
var _status: String = "LOCKED"
var _phase: float = 0.0
var _interaction_tween: Tween
var _reference_speed: float = 1.0
var _stopped: bool = false


func _ready() -> void:
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	visual_root = PanelContainer.new()
	visual_root.name = "VisualRoot"
	visual_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(visual_root)
	mouse_entered.connect(func() -> void: set_hovered(true))
	mouse_exited.connect(func() -> void: set_hovered(false))
	focus_entered.connect(func() -> void: set_hovered(true))
	focus_exited.connect(func() -> void: set_hovered(false))
	resized.connect(_layout_visual)
	visibility_changed.connect(_visibility_changed)
	_layout_visual()
	set_process(false)


func configure_visual(style: StyleBoxFlat, status: String) -> void:
	_style = style.duplicate() as StyleBoxFlat
	_base_border = _style.border_color
	_status = status
	visual_root.add_theme_stylebox_override("panel", _style)
	_refresh_border()
	_refresh_processing()


func configure_presentation(settings: RefCounted) -> void:
	_disconnect_settings()
	animation_settings = settings
	if animation_settings != null and not _stopped:
		animation_settings.changed.connect(_settings_changed)
	_settings_changed()


func set_hovered(value: bool) -> void:
	if _stopped or (value and (disabled or not is_visible_in_tree())) or hovered == value: return
	hovered = value
	_update_pose()
	_refresh_border()


func reset_presentation() -> void:
	hovered = false
	_phase = 0.0
	breath_strength = 0.0
	_update_pose(true)
	_refresh_border()
	_refresh_processing()


func stop_presentation() -> void:
	_stopped = true
	reset_presentation()
	_disconnect_settings()
	disabled = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func interaction_tween_count() -> int:
	return 1 if _interaction_tween != null and _interaction_tween.is_valid() else 0


func _process(delta: float) -> void:
	var speed: float = 1.0 if animation_settings == null else animation_settings.speed
	_phase = fmod(_phase + delta * speed, BREATH_DURATION)
	breath_strength = 0.5 + 0.5 * sin(_phase * TAU / BREATH_DURATION)
	_refresh_border()


func _layout_visual() -> void:
	if not is_instance_valid(visual_root): return
	visual_root.size = size
	visual_root.pivot_offset = size * 0.5


func _update_pose(immediate: bool = false) -> void:
	_kill_tween()
	if not is_instance_valid(visual_root): return
	z_index = 4 if hovered else 0
	var factor: float = 1.05 if hovered else 1.0
	var seconds: float = HOVER_DURATION if animation_settings == null else animation_settings.duration(HOVER_DURATION)
	if immediate or seconds <= 0.0 or _stopped or not is_inside_tree():
		visual_root.scale = Vector2.ONE * factor
		return
	_reference_speed = 1.0 if animation_settings == null else animation_settings.speed
	_interaction_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_interaction_tween.tween_property(visual_root, "scale", Vector2.ONE * factor, seconds)


func _refresh_border() -> void:
	if _style == null: return
	var amount: float = 0.35 if hovered else 0.0
	if _status == "AVAILABLE" and not disabled: amount += breath_strength * 0.22
	_style.border_color = _base_border.lerp(HIGHLIGHT, minf(amount, 1.0))


func _refresh_processing() -> void:
	var can_breathe: bool = not _stopped and is_visible_in_tree() and not disabled and _status == "AVAILABLE"
	if animation_settings != null: can_breathe = can_breathe and not animation_settings.should_skip()
	set_process(can_breathe)
	if not can_breathe:
		breath_strength = 0.0
		_refresh_border()


func _settings_changed() -> void:
	if animation_settings != null and animation_settings.should_skip():
		_update_pose(true)
	elif _interaction_tween != null and _interaction_tween.is_valid() and animation_settings != null:
		_interaction_tween.set_speed_scale(animation_settings.speed / _reference_speed)
	_refresh_processing()


func _visibility_changed() -> void:
	if not is_visible_in_tree(): reset_presentation()
	else: _refresh_processing()


func _kill_tween() -> void:
	if _interaction_tween != null and _interaction_tween.is_valid(): _interaction_tween.kill()
	_interaction_tween = null


func _disconnect_settings() -> void:
	if animation_settings != null and animation_settings.changed.is_connected(_settings_changed):
		animation_settings.changed.disconnect(_settings_changed)


func _exit_tree() -> void:
	stop_presentation()

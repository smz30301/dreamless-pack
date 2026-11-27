extends Node

const HOVER_SCALE := Vector2(1.035, 1.035)
const PRESSED_SCALE := Vector2(0.95, 0.95)
const HOVER_LIGHT := Color(1.07, 1.07, 1.07)
const PRESSED_LIGHT := Color(0.78, 0.78, 0.78)

var click := AudioStreamPlayer.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	click.stream = _click_sound()
	click.volume_db = -13.0
	click.max_polyphony = 3
	if AudioServer.get_bus_index("SFX") >= 0:
		click.bus = &"SFX"
	add_child(click)
	get_tree().node_added.connect(_bind_button)


func _bind_button(node: Node) -> void:
	var button := node as BaseButton
	if button == null or button.has_meta("dreamless_button_feedback"):
		return
	button.set_meta("dreamless_button_feedback", true)
	button.offset_transform_enabled = true
	button.offset_transform_visual_only = true
	button.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	var state := {"tween": null, "held": false, "tint": button.modulate}
	button.mouse_entered.connect(_hover.bind(button, state, true))
	button.mouse_exited.connect(_hover.bind(button, state, false))
	button.button_down.connect(_down.bind(button, state))
	button.button_up.connect(_up.bind(button, state))
	button.visibility_changed.connect(_reset_hidden.bind(button, state))
	button.tree_exiting.connect(_reset.bind(button, state))


func _hover(button: BaseButton, state: Dictionary, entered: bool) -> void:
	if not state.held:
		_animate(button, state, entered and not button.disabled, false)


func _down(button: BaseButton, state: Dictionary) -> void:
	if button.disabled:
		return
	state.held = true
	_stop(state)
	button.offset_transform_scale = PRESSED_SCALE
	button.offset_transform_position = Vector2(0, 3)
	button.modulate = state.tint * PRESSED_LIGHT


func _up(button: BaseButton, state: Dictionary) -> void:
	if not state.held:
		return
	state.held = false
	if not button.disabled:
		click.play()
	_animate(button, state, button.is_hovered() and not button.disabled, true)


func _animate(button: BaseButton, state: Dictionary, hovered: bool, rebound: bool) -> void:
	_stop(state)
	if not button.is_visible_in_tree():
		_reset(button, state)
		return
	var duration := 0.17 if rebound else 0.09
	var tween := button.create_tween().set_parallel(true).set_ignore_time_scale(true)
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	state.tween = tween
	tween.tween_property(button, "offset_transform_scale", HOVER_SCALE if hovered else Vector2.ONE, duration) \
		.set_trans(Tween.TRANS_BACK if rebound else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(button, "offset_transform_position", Vector2.ZERO, duration) \
		.set_trans(Tween.TRANS_BACK if rebound else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(button, "modulate", state.tint * (HOVER_LIGHT if hovered else Color.WHITE), duration)


func _stop(state: Dictionary) -> void:
	if state.tween != null:
		state.tween.kill()
		state.tween = null


func _reset_hidden(button: BaseButton, state: Dictionary) -> void:
	if not button.is_visible_in_tree():
		_reset(button, state)


func _reset(button: BaseButton, state: Dictionary) -> void:
	_stop(state)
	state.held = false
	button.offset_transform_scale = Vector2.ONE
	button.offset_transform_position = Vector2.ZERO
	button.modulate = state.tint


func _click_sound() -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	var frames := int(stream.mix_rate * 0.06)
	var samples := PackedByteArray()
	samples.resize(frames * 2)
	for index in frames:
		var time := float(index) / stream.mix_rate
		var envelope := minf(time / 0.002, 1.0) * exp(-time * 100.0)
		var tone := sin(TAU * 690.0 * time) * 0.65 + sin(TAU * 1120.0 * time) * 0.35
		samples.encode_s16(index * 2, int(24000.0 * tone * envelope))
	stream.data = samples
	return stream

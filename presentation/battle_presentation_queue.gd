extends Node

const AnimationSettings = preload("res://presentation/animation_settings.gd")

signal finished
signal changed
signal busy_changed(busy: bool)
signal event_started(event: Dictionary)
signal event_completed(event: Dictionary)

var settings: AnimationSettings = AnimationSettings.new():
	set(value):
		if value == null or settings == value:
			return
		_disconnect_settings()
		settings = value
		if is_inside_tree():
			_connect_settings()
		_on_settings_changed()
var record_event_history: bool = false
var event_history: Array[Dictionary] = []
var generation: int:
	get:
		return _generation

var _pending: Array[Dictionary] = []
var _current: Dictionary = {}
var _has_current: bool = false
var _runners: Dictionary = {}
var _finalizers: Dictionary = {}
var _resetters: Array[Callable] = []
var _active_tweens: Array[Tween] = []
var _tween_reference_speed: Dictionary = {}
var _busy: bool = false
var _generation: int = 0
var _stopping: bool = false
var _exiting: bool = false


func _enter_tree() -> void:
	_exiting = false
	_connect_settings()


func _ready() -> void:
	set_process(_busy)


func register_runner(kind: String, runner: Callable, finalizer: Callable = Callable()) -> void:
	if kind.is_empty():
		return
	_runners[kind] = runner
	_finalizers[kind] = finalizer


func register_resetter(resetter: Callable) -> void:
	if resetter.is_valid() and not _resetters.has(resetter):
		_resetters.append(resetter)


func enqueue(event: Dictionary) -> bool:
	if _stopping or _exiting or not _snapshot_is_valid(event):
		return false
	var kind_value: Variant = event.get("kind", "")
	if not kind_value is String and not kind_value is StringName:
		return false
	var kind: String = String(kind_value)
	if kind.is_empty():
		return false
	var snapshot: Dictionary = _snapshot_value(event)
	if record_event_history:
		event_history.append(snapshot)
	if settings.should_skip():
		event_started.emit(snapshot)
		_finalize(snapshot)
		event_completed.emit(snapshot)
		changed.emit()
		if not _busy:
			finished.emit()
		return true
	_pending.append(snapshot)
	_set_busy(true)
	set_process(true)
	changed.emit()
	return true


func is_busy() -> bool:
	return _busy


func is_exiting() -> bool:
	return _exiting


func pending_count() -> int:
	return _pending.size()


func active_tween_count() -> int:
	_prune_tweens()
	return _active_tweens.size()


func is_generation_current(token: int) -> bool:
	return token == _generation and not _stopping and not _exiting


func duration(base_seconds: float) -> float:
	return settings.duration(base_seconds)


func track_tween(tween: Tween) -> Tween:
	if tween == null:
		return null
	if _stopping or _exiting or not _has_current:
		tween.kill()
		return null
	if tween.is_valid() and not _active_tweens.has(tween):
		_active_tweens.append(tween)
		_tween_reference_speed[tween] = settings.speed
		tween.finished.connect(_on_tween_finished.bind(tween, _generation), CONNECT_ONE_SHOT)
	return tween


func drain() -> void:
	if not is_inside_tree():
		flush()
	if is_busy():
		await finished


func flush() -> void:
	skip_all()


func skip_all() -> void:
	_stop_all()


func cancel_all() -> void:
	_stop_all()


func _process(_delta: float) -> void:
	if settings.should_skip():
		skip_all()
		return
	var token: int = _generation
	while _busy and is_generation_current(token):
		if _has_current:
			_prune_tweens()
			if not _active_tweens.is_empty():
				return
			_complete_current()
		elif not _pending.is_empty():
			_start_next(token)
		else:
			set_process(false)
			_set_busy(false)
			changed.emit()
			if not _busy and is_generation_current(token):
				finished.emit()


func _start_next(token: int) -> void:
	var event: Dictionary = _pending.pop_front()
	_current = event
	_has_current = true
	event_started.emit(event)
	changed.emit()
	if not is_generation_current(token) or not _has_current:
		return
	var runner: Callable = _runners.get(String(event.kind), Callable())
	if runner.is_valid():
		# Adapters return immediately; the queue owns waiting and cancellation.
		var result: Variant = runner.call(event, self)
		if not is_generation_current(token) or not _has_current:
			if result is Tween:
				result.kill()
			return
		if result is Tween:
			track_tween(result)
	if _active_tweens.is_empty():
		var seconds: float = duration(float(event.get("duration", 0.0)))
		if seconds > 0.0:
			var tween: Tween = create_tween()
			tween.tween_interval(seconds)
			track_tween(tween)


func _complete_current() -> void:
	var event: Dictionary = _current
	_current = {}
	_has_current = false
	_finalize(event)
	event_completed.emit(event)
	changed.emit()


func _stop_all() -> void:
	if _stopping:
		return
	_stopping = true
	_generation += 1
	var was_busy: bool = _busy
	var events: Array[Dictionary] = []
	if _has_current:
		events.append(_current)
	events.append_array(_pending)
	_current = {}
	_has_current = false
	_pending.clear()
	for tween: Tween in _active_tweens:
		if tween != null and tween.is_valid():
			tween.kill()
	_active_tweens.clear()
	_tween_reference_speed.clear()
	for event: Dictionary in events:
		_finalize(event)
		event_completed.emit(event)
	for resetter: Callable in _resetters:
		if resetter.is_valid():
			resetter.call()
	set_process(false)
	_set_busy(false)
	_stopping = false
	changed.emit()
	if was_busy:
		finished.emit()


func _finalize(event: Dictionary) -> void:
	var finalizer: Callable = _finalizers.get(String(event.get("kind", "")), Callable())
	if finalizer.is_valid():
		finalizer.call(event)


func _on_tween_finished(tween: Tween, token: int) -> void:
	if is_generation_current(token):
		_active_tweens.erase(tween)
		_tween_reference_speed.erase(tween)


func _prune_tweens() -> void:
	for index: int in range(_active_tweens.size() - 1, -1, -1):
		var tween: Tween = _active_tweens[index]
		if tween == null or not tween.is_valid():
			_tween_reference_speed.erase(tween)
			_active_tweens.remove_at(index)


func _set_busy(value: bool) -> void:
	if _busy == value:
		return
	_busy = value
	busy_changed.emit(value)


func _connect_settings() -> void:
	if not settings.changed.is_connected(_on_settings_changed):
		settings.changed.connect(_on_settings_changed)


func _disconnect_settings() -> void:
	if settings != null and settings.changed.is_connected(_on_settings_changed):
		settings.changed.disconnect(_on_settings_changed)


func _on_settings_changed() -> void:
	if _busy and settings.should_skip():
		skip_all()
	else:
		for tween: Tween in _active_tweens:
			if tween != null and tween.is_valid():
				var reference_speed: float = float(_tween_reference_speed.get(tween, settings.speed))
				tween.set_speed_scale(settings.speed / reference_speed)
	changed.emit()


func _exit_tree() -> void:
	_exiting = true
	cancel_all()
	_disconnect_settings()


func _snapshot_is_valid(value: Variant, depth: int = 0) -> bool:
	if depth > 64:
		return false
	if value is Object or value is Callable or value is Signal:
		return false
	if value is Dictionary:
		for key: Variant in value:
			if not _snapshot_is_valid(key, depth + 1) or not _snapshot_is_valid(value[key], depth + 1):
				return false
	elif value is Array:
		for item: Variant in value:
			if not _snapshot_is_valid(item, depth + 1):
				return false
	return true


func _snapshot_value(value: Variant) -> Variant:
	if value is Dictionary:
		var dictionary: Dictionary = {}
		for key: Variant in value:
			dictionary[_snapshot_value(key)] = _snapshot_value(value[key])
		dictionary.make_read_only()
		return dictionary
	if value is Array or typeof(value) in [TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_COLOR_ARRAY, TYPE_PACKED_VECTOR4_ARRAY]:
		var array: Array = []
		for item: Variant in value:
			array.append(_snapshot_value(item))
		array.make_read_only()
		return array
	return value

extends Node

const DURATIONS: Dictionary = {"UNIT_HIT": 0.16, "UNIT_HEAL": 0.22, "UNIT_DEATH": 0.16}

var event_history: Array[Dictionary] = []
var _animator_ref: WeakRef
var _queue_ref: WeakRef
var _reserved: Dictionary = {}
var _active_tweens: Dictionary = {}
var _next_event: int = 0
var _stopped: bool = false


func setup(unit_animator: Node, queue: Node) -> void:
	_animator_ref = weakref(unit_animator)
	_queue_ref = weakref(queue)
	for kind: String in DURATIONS:
		queue.register_runner(kind, _run_feedback, _finish_feedback)
	queue.register_resetter(reset_visuals)


func capture_hit(actor: Node2D, actual: int) -> bool:
	return _capture("UNIT_HIT", actor, actual) if actual > 0 else false


func capture_heal(actor: Node2D, actual: int) -> bool:
	return _capture("UNIT_HEAL", actor, actual) if actual > 0 else false


func capture_death(actor: Node2D) -> bool:
	return _capture("UNIT_DEATH", actor, 0)


func _capture(kind: String, actor: Node2D, actual: int) -> bool:
	var animator: Node = _animator()
	var queue: Node = _queue()
	if _stopped or animator == null or queue == null or not is_instance_valid(actor):
		return false
	var unit: Dictionary = animator.reserve_surface(actor)
	if unit.is_empty(): return false
	unit.visual.make_read_only()
	unit.make_read_only()
	var units: Array = [unit]
	units.make_read_only()
	_next_event += 1
	var event: Dictionary = {"kind": kind, "event_id": _next_event, "unit_id": unit.unit_id,
		"actual": actual, "duration": float(DURATIONS[kind]), "units": units}
	event.make_read_only()
	_reserved[_next_event] = event
	event_history.append(event)
	if queue.enqueue(event): return true
	event_history.pop_back()
	_finish_feedback(event)
	return false


func active_feedback_count() -> int:
	return _active_tweens.size()


func _run_feedback(event: Dictionary, owner: Node) -> Tween:
	var animator: Node = _animator()
	var unit: Dictionary = event.units[0]
	if _stopped or animator == null or not animator.has_surface_lease(unit): return null
	var surface: Node2D = animator.surface_for(String(unit.unit_id))
	if not is_instance_valid(surface): return null
	surface.apply_snapshot(unit.visual)
	surface.reset_pose()
	surface.position = unit.from_point
	var tween: Tween = owner.create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(_feedback_progress.bind(surface, event), 0.0, 1.0, owner.duration(float(event.duration)))
	_active_tweens[int(event.event_id)] = tween
	return tween


func _feedback_progress(progress: float, surface: Node2D, event: Dictionary) -> void:
	if _stopped or not is_instance_valid(surface): return
	var base: Vector2 = event.units[0].from_point
	var pulse: float = sin(progress * PI)
	match String(event.kind):
		"UNIT_HIT":
			surface.modulate = Color.WHITE.lerp(Color(1.0, 0.28, 0.28), pulse * 0.8)
			surface.position = base + Vector2(4.0 * pulse, 0.0)
		"UNIT_HEAL":
			surface.modulate = Color.WHITE.lerp(Color(0.34, 1.0, 0.52), pulse * 0.72)
			surface.position = base + Vector2(0.0, -3.0 * pulse)
		"UNIT_DEATH":
			surface.modulate = Color(1.0, 1.0, 1.0, 1.0 - progress)
			surface.scale = Vector2.ONE * lerpf(1.0, 0.85, progress)


func _finish_feedback(event: Dictionary) -> void:
	var event_id: int = int(event.event_id)
	var tween: Tween = _active_tweens.get(event_id)
	if tween != null and tween.is_valid(): tween.kill()
	_active_tweens.erase(event_id)
	if not _reserved.has(event_id): return
	_reserved.erase(event_id)
	var animator: Node = _animator()
	var unit: Dictionary = event.units[0]
	if animator == null or not animator.has_surface_lease(unit): return
	var surface: Node2D = animator.surface_for(String(unit.unit_id))
	if is_instance_valid(surface):
		surface.position = unit.from_point
		surface.reset_pose()
	animator.release_surface(unit)


func reset_visuals() -> void:
	for event: Dictionary in _reserved.values():
		_finish_feedback(event)


func shutdown() -> void:
	_stopped = true
	reset_visuals()


func _animator() -> Node:
	return _animator_ref.get_ref() as Node if _animator_ref != null else null


func _queue() -> Node:
	return _queue_ref.get_ref() as Node if _queue_ref != null else null


func _exit_tree() -> void:
	shutdown()

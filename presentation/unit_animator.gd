extends Node

const UnitVisual = preload("res://presentation/unit_visual.gd")
const MOVE_DURATIONS: Array[float] = [0.22, 0.36, 0.50, 0.63, 0.75]

class PathOverlay extends Node2D:
	var active_paths: Array = []
	var active_points: Array = []
	var active_progress: float = 0.0
	var hex_radius: float = 32.0
	var _fade: float = 1.0


	func show_paths(paths: Array, points: Array) -> void:
		active_paths = paths.duplicate(true)
		active_points = points.duplicate(true)
		active_progress = 0.0
		_fade = 1.0
		queue_redraw()


	func clear_paths() -> void:
		active_paths.clear()
		active_points.clear()
		active_progress = 0.0
		queue_redraw()


	func set_progress(progress: float) -> void:
		active_progress = progress
		queue_redraw()


	func set_fade(progress: float) -> void:
		_fade = 1.0 - progress
		queue_redraw()


	func _draw() -> void:
		for points: Array in active_points:
			var cursor: float = float(points.size() - 1) * active_progress
			for point_index: int in points.size():
				var distance: float = cursor - float(point_index)
				var intensity: float = (exp(-distance * 2.4) if distance >= 0.0 else maxf(0.0, 1.0 + distance)) * _fade
				if intensity < 0.01:
					continue
				var point: Vector2 = points[point_index]
				var corners := PackedVector2Array()
				for index: int in 6:
					var angle: float = deg_to_rad(60.0 * index - 30.0)
					corners.append(point + Vector2(cos(angle), sin(angle)) * hex_radius * 0.87)
				draw_colored_polygon(corners, Color(0.35, 0.88, 0.93, 0.17 * intensity))
				corners.append(corners[0])
				draw_polyline(corners, Color(0.48, 0.94, 1.0, 0.60 * intensity), 1.5, true)

var path_overlay: PathOverlay
var _grid_ref: WeakRef
var _queue_ref: WeakRef
var _layer: Node2D
var _registry: Dictionary = {}
var _proxies: Dictionary = {}
var _leases: Dictionary = {}
var _pending_by_unit: Dictionary = {}
var _original_visibility: Dictionary = {}
var _next_lease: int = 0
var _next_event: int = 0
var _stopped: bool = false
var _motion_tweens: Array[Tween] = []


func setup(grid: Node2D, queue: Node) -> void:
	_grid_ref = weakref(grid)
	_queue_ref = weakref(queue)
	_layer = Node2D.new()
	_layer.name = "UnitMotionLayer"
	_layer.z_index = 5
	grid.add_child(_layer)
	path_overlay = PathOverlay.new()
	path_overlay.name = "MovementPathOverlay"
	path_overlay.hex_radius = float(grid.hex_size)
	_layer.add_child(path_overlay)
	queue.register_runner("UNIT_MOVE", _run_move, _finish_move)
	queue.register_runner("UNIT_SWAP", _run_swap, _finish_swap)
	queue.register_resetter(reset_visuals)


func register_unit(actor: Node2D) -> void:
	if is_instance_valid(actor) and actor.has_method("visual_snapshot"):
		_registry[String(actor.name)] = weakref(actor)
		var queue: Node = _queue()
		if is_instance_valid(actor.visual_root) and queue != null:
			actor.visual_root.configure_presentation(queue.settings)
			if _stopped: actor.visual_root.stop_presentation()


static func move_duration(hex_count: int, forced: bool = false) -> float:
	if hex_count <= 0:
		return 0.0
	var seconds: float = MOVE_DURATIONS[mini(hex_count, MOVE_DURATIONS.size()) - 1]
	if hex_count > MOVE_DURATIONS.size():
		seconds += float(hex_count - MOVE_DURATIONS.size()) * 0.10
	return seconds * (0.58 if forced else 1.0)


func reserve_surface(actor: Node2D) -> Dictionary:
	var grid: Node2D = _grid()
	if _stopped or grid == null or not is_instance_valid(_layer) or not is_instance_valid(actor) or not actor.has_method("visual_snapshot"):
		return {}
	register_unit(actor)
	var appearance: Dictionary = actor.visual_snapshot()
	var center: Vector2 = grid.hex_to_pixel(actor.hex_coordinate)
	return _reserve_snapshot(actor, {"unit_id": String(actor.name), "visual": appearance,
		"from_hex": actor.hex_coordinate, "from_point": center})


func _reserve_snapshot(actor: Node2D, snapshot: Dictionary) -> Dictionary:
	var unit_id: String = String(snapshot.unit_id)
	if not _proxies.has(unit_id):
		var proxy: Node2D = UnitVisual.new()
		proxy.name = "MotionProxy_" + unit_id
		var queue: Node = _queue()
		if queue != null: proxy.configure_presentation(queue.settings)
		proxy.apply_snapshot(snapshot.visual)
		proxy.position = snapshot.from_point
		_layer.add_child(proxy)
		_proxies[unit_id] = proxy
		var original: Node2D = actor.visual_root
		if is_instance_valid(original):
			_original_visibility[unit_id] = original.visible
			original.hide()
	_next_lease += 1
	_leases[_next_lease] = unit_id
	_pending_by_unit[unit_id] = int(_pending_by_unit.get(unit_id, 0)) + 1
	var captured: Dictionary = snapshot.duplicate(true)
	captured["lease_id"] = _next_lease
	return captured


func release_surface(snapshot: Dictionary) -> void:
	var lease_id: int = int(snapshot.get("lease_id", -1))
	if not _leases.has(lease_id):
		return
	var unit_id: String = String(_leases[lease_id])
	_leases.erase(lease_id)
	var pending: int = maxi(0, int(_pending_by_unit.get(unit_id, 0)) - 1)
	if pending > 0:
		_pending_by_unit[unit_id] = pending
		return
	_pending_by_unit.erase(unit_id)
	_restore_unit(unit_id)


func has_surface_lease(snapshot: Dictionary) -> bool:
	var lease_id: int = int(snapshot.get("lease_id", -1))
	return _leases.has(lease_id) and String(_leases[lease_id]) == String(snapshot.get("unit_id", ""))


func capture_move(actor: Node2D, path: Array[Vector2i], forced: bool = false, skill_move: bool = false) -> bool:
	var queue: Node = _queue()
	var grid: Node2D = _grid()
	if _stopped or queue == null or grid == null or path.is_empty() or not is_instance_valid(actor):
		return false
	var unit: Dictionary = reserve_surface(actor)
	if unit.is_empty():
		return false
	var full_path: Array[Vector2i] = [actor.hex_coordinate]
	full_path.append_array(path)
	var points: Array[Vector2] = []
	for hex: Vector2i in full_path:
		points.append(grid.hex_to_pixel(hex))
	unit["to_hex"] = path[-1]
	unit["to_point"] = points[-1]
	_next_event += 1
	var accepted: bool = queue.enqueue({"kind": "UNIT_MOVE", "event_id": _next_event,
		"unit_id": unit.unit_id, "path": full_path, "points": points,
		"units": [unit], "forced": forced, "skill_move": skill_move,
		"duration": move_duration(path.size(), forced) * (0.85 if skill_move and not forced else 1.0)})
	if not accepted:
		release_surface(unit)
	return accepted


func capture_swap(source: Node2D, target: Node2D) -> Dictionary:
	var grid: Node2D = _grid()
	if _stopped or source == target or _queue() == null or grid == null or not is_instance_valid(source) or not is_instance_valid(target):
		return {}
	if not source.has_method("visual_snapshot") or not target.has_method("visual_snapshot"):
		return {}
	register_unit(source)
	register_unit(target)
	var first := {"unit_id": String(source.name), "visual": source.visual_snapshot(),
		"from_hex": source.hex_coordinate, "from_point": grid.hex_to_pixel(source.hex_coordinate)}
	var second := {"unit_id": String(target.name), "visual": target.visual_snapshot(),
		"from_hex": target.hex_coordinate, "from_point": grid.hex_to_pixel(target.hex_coordinate)}
	first["to_hex"] = second.from_hex
	first["to_point"] = second.from_point
	second["to_hex"] = first.from_hex
	second["to_point"] = first.from_point
	_next_event += 1
	return {"kind": "UNIT_SWAP", "event_id": _next_event, "units": [first, second],
		"paths": [[first.from_hex, first.to_hex], [second.from_hex, second.to_hex]],
		"point_paths": [[first.from_point, first.to_point], [second.from_point, second.to_point]],
		"duration": 0.28}


func commit_swap(snapshot: Dictionary, success: bool) -> bool:
	var queue: Node = _queue()
	if _stopped or not success or queue == null or snapshot.is_empty():
		return false
	var committed: Dictionary = snapshot.duplicate(true)
	var units: Array[Dictionary] = []
	for unit: Dictionary in committed.units:
		var actor: Node2D = _actor(String(unit.unit_id))
		if actor == null:
			for reserved: Dictionary in units:
				release_surface(reserved)
			return false
		units.append(_reserve_snapshot(actor, unit))
	committed["units"] = units
	if queue.enqueue(committed):
		return true
	for unit: Dictionary in units:
		release_surface(unit)
	return false


func surface_for(unit_id: String) -> Node2D:
	var proxy: Node2D = _proxies.get(unit_id)
	if is_instance_valid(proxy):
		return proxy
	var actor: Node2D = _actor(unit_id)
	return actor.visual_root if actor != null and is_instance_valid(actor.visual_root) else null


func active_proxy_count() -> int:
	return _proxies.size()


func reset_visuals() -> void:
	for tween: Tween in _motion_tweens:
		if tween != null and tween.is_valid(): tween.kill()
	_motion_tweens.clear()
	for unit_id: String in _proxies.keys():
		_restore_unit(unit_id)
	_leases.clear()
	_pending_by_unit.clear()
	_original_visibility.clear()
	if is_instance_valid(path_overlay):
		path_overlay.clear_paths()


func _run_move(event: Dictionary, owner: Node) -> Tween:
	var unit: Dictionary = event.units[0]
	if _stopped or not has_surface_lease(unit): return null
	var surface: Node2D = surface_for(String(unit.unit_id))
	if surface == null:
		return null
	surface.apply_snapshot(unit.visual)
	surface.reset_pose()
	path_overlay.show_paths([event.path], [event.points])
	var tween: Tween = owner.create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var seconds: float = float(event.duration)
	var settle: float = minf(0.055, seconds * 0.18)
	tween.tween_method(_move_progress.bind(surface, event.points), 0.0, 1.0, owner.duration(seconds - settle))
	tween.tween_method(_settle_progress.bind(surface), 0.0, 1.0, owner.duration(settle))
	return _track_motion_tween(tween)


func _run_swap(event: Dictionary, owner: Node) -> Tween:
	if _stopped: return null
	path_overlay.show_paths(event.paths, event.point_paths)
	for unit: Dictionary in event.units:
		var surface: Node2D = surface_for(String(unit.unit_id))
		if surface != null:
			surface.apply_snapshot(unit.visual)
			surface.reset_pose()
	var tween: Tween = owner.create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var seconds: float = float(event.duration)
	var settle: float = minf(0.055, seconds * 0.18)
	tween.tween_method(_swap_progress.bind(event.units), 0.0, 1.0, owner.duration(seconds - settle))
	tween.tween_method(_settle_swap.bind(event.units), 0.0, 1.0, owner.duration(settle))
	return _track_motion_tween(tween)


func _track_motion_tween(tween: Tween) -> Tween:
	_motion_tweens.append(tween)
	tween.finished.connect(func() -> void: _motion_tweens.erase(tween), CONNECT_ONE_SHOT)
	return tween


func _move_progress(progress: float, surface: Node2D, points: Array) -> void:
	if _stopped or not is_instance_valid(surface) or points.size() < 2:
		return
	if is_instance_valid(path_overlay):
		path_overlay.set_progress(progress)
	var total: float = 0.0
	for index: int in range(1, points.size()):
		total += Vector2(points[index - 1]).distance_to(points[index])
	var remaining: float = total * progress
	var direction: Vector2 = Vector2.ZERO
	for index: int in range(1, points.size()):
		var start: Vector2 = points[index - 1]
		var finish: Vector2 = points[index]
		var length: float = start.distance_to(finish)
		if remaining <= length or index == points.size() - 1:
			var grid: Node = _grid()
			var from_hex: Vector2i = grid.pixel_to_hex(start)
			var to_hex: Vector2i = grid.pixel_to_hex(finish)
			var fraction: float = clampf(remaining / maxf(length, 0.001), 0.0, 1.0)
			if grid.mechanism_links.get(from_hex, from_hex) == to_hex:
				surface.position = start if fraction < 0.5 else finish
			else:
				surface.position = start.lerp(finish, fraction)
			direction = finish - start
			break
		remaining -= length
	surface.rotation = sin(progress * PI) * 0.07 * (-1.0 if direction.x < 0.0 else 1.0)
	surface.scale = Vector2(1.0 + sin(progress * PI) * 0.025, 1.0 - sin(progress * PI) * 0.025)


func _swap_progress(progress: float, units: Array) -> void:
	for unit: Dictionary in units:
		var surface: Node2D = surface_for(String(unit.unit_id))
		if surface != null:
			_move_progress(progress, surface, [unit.from_point, unit.to_point])


func _settle_progress(progress: float, surface: Node2D) -> void:
	if is_instance_valid(surface):
		var bounce: float = sin(progress * PI) * 0.035
		surface.scale = Vector2(1.0 + bounce, 1.0 - bounce)
		surface.rotation = 0.0
	if is_instance_valid(path_overlay):
		path_overlay.set_fade(progress)


func _settle_swap(progress: float, units: Array) -> void:
	for unit: Dictionary in units:
		_settle_progress(progress, surface_for(String(unit.unit_id)))


func _finish_move(event: Dictionary) -> void:
	_finish_units(event.units)


func _finish_swap(event: Dictionary) -> void:
	_finish_units(event.units)


func _finish_units(units: Array) -> void:
	for unit: Dictionary in units:
		if not _leases.has(int(unit.get("lease_id", -1))):
			continue
		var surface: Node2D = surface_for(String(unit.unit_id))
		if surface != null:
			surface.position = unit.to_point
			surface.reset_pose()
		release_surface(unit)
	if is_instance_valid(path_overlay):
		path_overlay.clear_paths()
	for index: int in range(_motion_tweens.size() - 1, -1, -1):
		if not _motion_tweens[index].is_valid(): _motion_tweens.remove_at(index)


func _restore_unit(unit_id: String) -> void:
	var proxy: Node2D = _proxies.get(unit_id)
	_proxies.erase(unit_id)
	if is_instance_valid(proxy):
		proxy.free()
	var actor: Node2D = _actor(unit_id)
	if actor != null and is_instance_valid(actor.visual_root):
		actor.visual_root.position = Vector2.ZERO
		actor.visual_root.reset_pose()
		actor.visual_root.apply_snapshot(actor.visual_snapshot())
		actor.visual_root.visible = bool(_original_visibility.get(unit_id, true))
	_original_visibility.erase(unit_id)


func _actor(unit_id: String) -> Node2D:
	var reference: WeakRef = _registry.get(unit_id)
	return reference.get_ref() as Node2D if reference != null else null


func _grid() -> Node2D:
	return _grid_ref.get_ref() as Node2D if _grid_ref != null else null


func _queue() -> Node:
	return _queue_ref.get_ref() as Node if _queue_ref != null else null


func shutdown() -> void:
	_stopped = true
	reset_visuals()
	for unit_id: String in _registry:
		var actor: Node2D = _actor(unit_id)
		if actor != null and is_instance_valid(actor.visual_root):
			actor.visual_root.stop_presentation()


func _exit_tree() -> void:
	shutdown()
	if is_instance_valid(_layer):
		_layer.queue_free()

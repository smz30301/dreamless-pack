extends "res://battlefield_lab/mechanism_controller.gd"


func actors() -> Array:
	return grid.arena_units.filter(func(unit: Node) -> bool: return unit.is_alive())


func warnings() -> Array:
	return state.warning_cells if state.phase == State.Phase.WARNING or (
		state.phase == State.Phase.ACTIVE and definition.visual_kind == "clock") else []


func mark_warnings() -> void:
	for at: Vector2i in warnings():
		var cell: Node = grid.cells[at]
		cell.mechanism_marker = "!"
		cell.mechanism_hint = definition.display_name + " · 下一轮触发。"
		cell.queue_redraw()


func display() -> String:
	var timing := "下轮触发" if not warnings().is_empty() else "等待下一次预警"
	return "%s · %s    /    击败对手" % [definition.display_name, timing]


func snapshot() -> Dictionary:
	var terrain := {}
	for at: Vector2i in changed:
		var current: String = grid.cells[at].terrain.terrain_id
		if current != initial_terrain[at]:
			terrain[_key(at)] = current
	return {"phase": state.phase, "round": state.round_number, "entered": state.entered_round,
		"index": state.index, "cycle": state.cycle, "resolutions": state.resolutions, "terrain": terrain}


func restore(saved: Variant, round_number: int) -> bool:
	if not valid(saved, definition, round_number):
		return false
	state.phase = int(saved.phase) as State.Phase
	state.round_number = int(saved.round)
	state.entered_round = int(saved.entered)
	state.index = int(saved.index)
	state.cycle = int(saved.cycle)
	state.resolutions = int(saved.resolutions)
	var clock_active: bool = state.phase == State.Phase.ACTIVE and definition.visual_kind == "clock"
	var warning_index: int = (state.index + int(clock_active)) % definition.phases.size()
	state.warning_cells = definition.phases[warning_index].cells.duplicate()
	for key: String in saved.terrain:
		var at := Vector2i(int(key.get_slice(",", 0)), int(key.get_slice(",", 1)))
		_terrain(at, saved.terrain[key])
		if definition.effect_type == "obstacle":
			state.obstacle_hex = at
	mark_warnings()
	return true


static func valid(saved: Variant, mechanism: Resource, round_number: int) -> bool:
	if not saved is Dictionary or not saved.get("terrain") is Dictionary or saved.get("round") != round_number:
		return false
	if saved.get("phase") not in [State.Phase.WARNING, State.Phase.ACTIVE, State.Phase.COOLDOWN]:
		return false
	if not _integer(saved.get("index"), 0, mechanism.phases.size() - 1):
		return false
	for key: String in ["entered", "round", "cycle", "resolutions"]:
		if not _integer(saved.get(key), 0, round_number):
			return false
	var allowed: String = {"obstacle": "wall", "close": "wall", "spikes": "spikes"}.get(mechanism.effect_type, "")
	var affected := {}
	for stage: Dictionary in mechanism.phases:
		for at: Vector2i in stage.cells:
			affected[_key(at)] = true
	if mechanism.effect_type == "obstacle" and saved.terrain.size() > 1:
		return false
	for key: Variant in saved.terrain:
		if allowed.is_empty() or not affected.has(key) or saved.terrain[key] != allowed:
			return false
	return true


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floor(value) and value >= low and value <= high


static func _key(at: Vector2i) -> String:
	return "%d,%d" % [at.x, at.y]

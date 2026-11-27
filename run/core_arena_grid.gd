extends "res://scripts/hex_grid.gd"

var arena_units: Array
var heights := {}
var ramps: Array[Vector2i] = []
var pass_allies := false
var spatial_rules: Dictionary
var submerged: Array[Vector2i] = []
var crate_relocations := {}


func configure(raised: Array[Vector2i], slope_cells: Array[Vector2i]) -> void:
	for at: Vector2i in raised:
		heights[at] = 1
	ramps = slope_cells


func elevation(at: Vector2i) -> int:
	return int(heights.get(at, 0))


func configure_spatial(definition: Dictionary, rules: Dictionary) -> void:
	spatial_rules = rules
	for raw: Array in definition.get("level", []):
		heights[BattlefieldData.offset_to_axial(int(raw[0]), int(raw[1]))] = int(raw[2])


func is_blocked(at: Vector2i) -> bool:
	return at in submerged or super(at)


func crate_location(origin: Vector2i) -> Vector2i:
	return crate_relocations.get(origin, origin)


func relocate_crate(from: Vector2i, to: Vector2i) -> bool:
	var object := get_object_at(from)
	if object == null or object.object_type != "crate" or is_blocked(to) or to in battlefield_data.object_placements:
		return false
	var origin: Vector2i = object.get_meta("crate_origin", from)
	object.set_meta("crate_origin", origin)
	object.destroyed.disconnect(_remove_object.bind(from))
	objects.erase(from)
	objects[to] = object
	object.destroyed.connect(_remove_object.bind(to))
	object.hex_coordinate = to
	object.position = hex_to_pixel(to)
	crate_relocations[origin] = to
	battlefield_changed.emit()
	return true


func spatial_range(base: int, start: Vector2i, finish: Vector2i, skill_id: String = "") -> int:
	return base + int(height_bonus(start, finish, base, skill_id)) * int(spatial_rules.get("reach_bonus", 0))


func height_bonus(start: Vector2i, finish: Vector2i, base: int, skill_id: String) -> bool:
	return not spatial_rules.is_empty() and elevation(start) > elevation(finish) and (
		base >= 3 if skill_id.is_empty() else skill_id in spatial_rules.ranged_skills)


func spatial_fall(start: Vector2i, finish: Vector2i) -> int:
	if spatial_rules.is_empty():
		return 0
	var drop := clampi(elevation(start) - elevation(finish), 0, spatial_rules.fall_damage.size() - 1)
	return int(spatial_rules.fall_damage[drop])


func forced_step(start: Vector2i, to: Vector2i) -> bool:
	return spatial_rules.is_empty() or (to not in submerged and elevation(to) <= elevation(start))


func short_mantle(start: Vector2i, steps: int) -> Array[Vector2i]:
	if spatial_rules.is_empty():
		return get_movement_range(start, steps)
	var result: Array[Vector2i] = []
	result.assign(_paths(start, steps, [], false, {}, {}, true).keys())
	return result


func _step_allowed(start: Vector2i, to: Vector2i) -> bool:
	var rise := absi(elevation(to) - elevation(start))
	return rise == 0 or ((start in ramps or to in ramps) and (spatial_rules.is_empty() or rise == 1))


func navigation_costs(target: Vector2i) -> Dictionary:
	if spatial_rules.is_empty():
		return super(target)
	var costs := {target: 0}
	var pending: Array[Vector2i] = [target]
	var index := 0
	while index < pending.size():
		var at := pending[index]
		index += 1
		for hex: Vector2i in movement_neighbors(at):
			if costs.has(hex) or not cells.has(hex) or not cells[hex].walkable or hex in submerged or not _step_allowed(at, hex):
				continue
			var object := get_object_at(hex)
			if object != null and object.blocks_movement and object.is_alive():
				continue
			costs[hex] = costs[at] + 1
			pending.append(hex)
	return costs


func los_result(start: Vector2i, finish: Vector2i) -> Dictionary:
	if spatial_rules.is_empty() or not cells.has(start) or not cells.has(finish):
		return super(start, finish)
	var line := get_hex_line(start, finish)
	for index in range(1, line.size() - 1):
		var at := line[index]
		if not cells.has(at):
			continue
		if cells[at].terrain.blocks_los:
			return {"clear": false, "hex": at, "reason": "高墙挡住视线"}
		var ray := lerpf(elevation(start) + 0.65, elevation(finish) + 0.65, float(index) / (line.size() - 1))
		var object := get_object_at(at)
		var top := elevation(at) + (0.9 if object != null and object.is_alive() and object.blocks_los else 0.05)
		if ray <= top:
			return {"clear": false, "hex": at, "reason": "低位视线被物件或阶台遮挡"}
	return {"clear": true, "reason": "视线通畅"}


func _at(hex: Vector2i) -> Node2D:
	for actor: Node2D in arena_units:
		if actor.is_alive() and actor.hex_coordinate == hex:
			return actor
	return null


func get_reachable_costs(start: Vector2i, max_steps: int, blocked_hexes: Array[Vector2i] = [], ignore_units: bool = false,
		occupancy_override: Dictionary = {}, object_alive_override: Dictionary = {}) -> Dictionary[Vector2i, int]:
	if heights.is_empty() and not pass_allies and submerged.is_empty():
		return super(start, max_steps, blocked_hexes, ignore_units, occupancy_override, object_alive_override)
	var options := _paths(start, max_steps, blocked_hexes, ignore_units, occupancy_override, object_alive_override)
	var result: Dictionary[Vector2i, int] = {}
	for hex: Vector2i in options:
		result[hex] = int(options[hex].cost)
	return result


func get_shortest_path(start: Vector2i, target: Vector2i, max_steps: int, blocked_hexes: Array[Vector2i] = [],
		ignore_units: bool = false) -> Array[Vector2i]:
	if heights.is_empty() and not pass_allies and submerged.is_empty():
		return super(start, target, max_steps, blocked_hexes, ignore_units)
	var choices := _paths(start, max_steps, blocked_hexes, ignore_units, {}, {})
	var result: Array[Vector2i] = []
	result.assign(choices.get(target, {}).get("path", []))
	return result


func uses_climb_perk(start: Vector2i, target: Vector2i, max_steps: int) -> bool:
	if heights.is_empty():
		return false
	return bool(_paths(start, max_steps, [], false, {}, {}).get(target, {}).get("discounted", false))


func _paths(start: Vector2i, max_steps: int, blocked: Array[Vector2i], ignore_units: bool,
		occupancy: Dictionary, objects_override: Dictionary, mantle: bool = false) -> Dictionary:
	var result := {}
	if not cells.has(start) or max_steps <= 0:
		return result
	var mover := _at(start)
	var can_pass: bool = pass_allies and mover != null and not mover.enemy
	var climb_perk: bool = mover != null and mover.quick_climb
	var open: Array[Dictionary] = [{"hex": start, "cost": 0, "discounted": false, "path": []}]
	var visited := {Vector3i(start.x, start.y, 0): 0}
	var cursor := 0
	while cursor < open.size():
		var step: Dictionary = open[cursor]
		cursor += 1
		var previous: Vector2i = step.hex
		for hex: Vector2i in movement_neighbors(previous):
			if hex == start or hex in blocked or hex in submerged or not cells.has(hex) or not cells[hex].walkable:
				continue
			var object := get_object_at(hex)
			if object != null and object.blocks_movement and objects_override.get(hex, object.is_alive()):
				continue
			var occupied: bool = occupancy.get(hex, is_occupied(hex))
			if occupied and not ignore_units:
				var occupant := _at(hex)
				if not can_pass or occupant == null or occupant.enemy:
					continue
			var rise := elevation(hex) - elevation(previous)
			if not _step_allowed(previous, hex) and (not mantle or absi(rise) != 1):
				continue
			var discounted: bool = step.discounted
			var cost := int(step.cost) + 1 + int(rise > 0)
			if rise > 0 and climb_perk and not discounted:
				discounted = true
				cost -= 1
			var identity := Vector3i(hex.x, hex.y, int(discounted))
			if cost > max_steps or cost >= int(visited.get(identity, max_steps + 1)):
				continue
			visited[identity] = cost
			var path: Array = step.path + [hex]
			var next := {"hex": hex, "cost": cost, "discounted": discounted, "path": path}
			open.append(next)
			if not occupied and (not result.has(hex) or cost < result[hex].cost):
				result[hex] = next
	return result

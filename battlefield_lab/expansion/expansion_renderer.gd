extends "res://battlefield_lab/prototypes/prototype_renderer.gd"

const MATERIAL_COLORS: Dictionary = {
	"bone":"a59b86", "lung":"8f5e66", "heart":"b37a79", "stone":"747785", "rock":"646979",
	"hive":"a89454", "wax":"b99b59", "honey":"bd9c47", "stage":"846778", "curtain":"874959", "audience":"544c60",
	"petal":"b17f9b", "vine":"668e78", "garden":"6a927b", "pod":"8ba282", "stele":"73758e", "echo":"8184ac",
	"furnace":"985c49", "pipe":"8b7964", "metal":"778791", "mirror":"7c9fa9", "glass":"8baab5", "cage":"79818a",
	"rail":"7b778b", "zither":"95816d", "string":"a99576", "lighthouse":"a5a18b", "fog":"758e98", "neuron":"8a729d",
	"brain":"99778e", "throne":"9c8963", "royal":"917b65", "spine":"a28b83", "root":"746f5b", "dock":"89745d",
	"ship":"76645a", "star":"737d9e", "lens":"81a4b0", "observatory":"79869b"
}

func _flatten() -> float:
	return 1.0 if controller.grid.view_preset == 0 else 0.72

func _draw() -> void:
	if not _usable(): return
	var blueprint: Resource = controller.grid.blueprint
	var bounds: Rect2 = controller.grid.get_board_bounds().grow(48)
	var kind: String = str(blueprint.mechanic_kind)
	var tint := Color("141c2a")
	if kind in ["breathing", "spine_push"]: tint = Color("271d28")
	elif kind in ["pheromone", "hanging_garden", "escort"]: tint = Color("172a27")
	elif kind in ["furnace", "pipes", "steam"]: tint = Color("2b211c")
	elif kind in ["cargo", "dock", "chains", "crane"]: tint = Color("132832")
	elif kind in ["beacon", "lenses"]: tint = Color("182336")
	draw_style_box(_background_style(tint), bounds)
	for index: int in 11:
		var at: Vector2 = bounds.position + bounds.size * Vector2(float((index * 37 + 9) % 101) / 101.0, float((index * 53 + 13) % 103) / 103.0)
		draw_arc(at, 16 + index % 4 * 9, 0.2, PI - 0.2, 18, Color(tint.lightened(0.08), 0.55), 1.0, true)

func _ground_color(material: String, floor_index: int) -> Color:
	if MATERIAL_COLORS.has(material): return Color(MATERIAL_COLORS[material]).lightened(float(floor_index) * 0.035)
	return super._ground_color(material, floor_index)

func _draw_surface_detail(canvas: Node2D, key: Vector2i, data: Dictionary, at: Vector2, size: float) -> void:
	super._draw_surface_detail(canvas, key, data, at, size)
	var material: String = str(data.get("material", "stone"))
	var zone: String = str(data.get("zone", ""))
	var ink: Color = _ground_color(material, int(data.floor)).darkened(0.28)
	var seed_value: int = posmod(key.x * 13 + key.y * 23, 7)
	match material:
		"bone", "spine":
			canvas.draw_line(at + Vector2(-size * 0.64, 1), at + Vector2(size * 0.64, 1), ink, 3, true)
			if seed_value < 3: canvas.draw_arc(at, size * 0.45, 0.2, PI - 0.2, 14, ink, 2, true)
		"lung", "heart", "brain":
			canvas.draw_arc(at + Vector2(-size * 0.1, 0), size * 0.55, -0.6, 1.6, 14, ink, 2, true)
			canvas.draw_arc(at + Vector2(size * 0.15, 2), size * 0.34, 2.2, 4.1, 12, ink, 1.5, true)
		"hive", "wax", "honey":
			var honeycomb := _corners(at, size * 0.47, _flatten())
			honeycomb.append(honeycomb[0]); canvas.draw_polyline(honeycomb, ink, 2, true)
			canvas.draw_circle(at, 3, Color("d8bc72"))
		"stage", "dock", "ship", "zither":
			for index: int in 3:
				var offset := Vector2(0, (index - 1) * size * 0.36)
				canvas.draw_line(at + offset + Vector2(-size * 0.65, 0), at + offset + Vector2(size * 0.65, 0), ink, 1.5, true)
		"garden", "vine", "petal", "pod", "root":
			if seed_value < 4:
				canvas.draw_line(at + Vector2(-9, 8), at + Vector2(6, -8), ink, 2, true)
				_ellipse(canvas, at + Vector2(-4, 0), Vector2(7, 3), Color("a3b58a"))
		"pipe", "metal", "furnace", "cage", "rail":
			canvas.draw_line(at + Vector2(-size * 0.65, 0), at + Vector2(size * 0.65, 0), ink, 3, true)
			for offset: int in [-1, 1]: canvas.draw_circle(at + Vector2(offset * size * 0.5, -size * 0.25), 2, ink.lightened(0.35))
		"neuron", "echo", "lens", "star", "observatory", "mirror", "glass":
			canvas.draw_circle(at, 4, ink.lightened(0.3))
			for direction: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var end: Vector2 = at + Vector2(direction) * size * 0.60
				canvas.draw_line(at, end, ink, 1.4, true)
		"throne", "royal", "stele":
			canvas.draw_rect(Rect2(at - Vector2(size * 0.34, size * 0.22), Vector2(size * 0.68, size * 0.44)), ink, false, 1.3)
	if "safe" in zone or controller.grid.blueprint.map_rules.get("anchors", []).has(key):
		canvas.draw_arc(at, size * 0.65, 0.2, PI - 0.2, 16, Color("a6ccb9"), 2, true)
	var spines: Dictionary = controller.grid.blueprint.map_rules.get("spines", {})
	if spines.has(key):
		var direction: Vector2i = spines[key]
		var ray := Vector2(direction.x + direction.y * 0.5, direction.y * 0.866 * _flatten()).normalized()
		_arrow(canvas, at - ray * size * 0.35, at + ray * size * 0.45, Color("e7c398"))

func _draw_landmarks(canvas: Node2D, floor_index: int) -> void:
	var blueprint: Resource = controller.grid.blueprint
	for row: Dictionary in blueprint.decor:
		var key: Vector2i = row.get("hex", Vector2i.ZERO)
		if not blueprint.cells_info.has(key) or controller.grid.layer_of(key) != floor_index: continue
		var at: Vector2 = _point(key)
		var color := Color(str(row.get("color", "#b7b4a5")))
		var radius: float = controller.grid.hex_size * clampf(float(row.get("size", 1)) * 0.44, 0.6, 1.8)
		_draw_decor(canvas, at, str(row.get("kind", "marker")), radius, color)
		_text(canvas, at + Vector2(-radius * 0.7, radius * 0.7 + 14), str(row.get("label", "")), 14, color.lightened(0.25))

func _draw_decor(canvas: Node2D, at: Vector2, kind: String, radius: float, color: Color) -> void:
	match kind:
		"spine", "bone", "ribs":
			for index: int in 5:
				var center: Vector2 = at + Vector2((index - 2) * radius * 0.43, 0)
				canvas.draw_line(center + Vector2(0, -radius * 0.45), center + Vector2(0, radius * 0.45), color.darkened(0.2), 5, true)
				canvas.draw_arc(center, radius * 0.48, PI * 1.12, PI * 1.88, 20, color, 5, true)
		"lung", "heart", "petal", "pod", "root":
			for side: int in [-1, 1]:
				_ellipse(canvas, at + Vector2(side * radius * 0.32, -radius * 0.12), Vector2(radius * 0.45, radius * 0.65), Color(color.darkened(0.23), 0.85))
				canvas.draw_arc(at + Vector2(side * radius * 0.30, 0), radius * 0.4, 0.2, PI - 0.2, 20, color, 2, true)
		"abyss", "moon", "mirror", "star":
			_ellipse(canvas, at, Vector2(radius, radius * _flatten()), color.darkened(0.64))
			canvas.draw_arc(at, radius * 0.85, 0, TAU, 40, color, 2, true)
			for index: int in 6:
				var angle: float = TAU * index / 6.0
				canvas.draw_line(at + Vector2(cos(angle), sin(angle)) * radius * 0.7, at + Vector2(cos(angle), sin(angle)) * radius, color, 2, true)
		"hive":
			for index: int in 6:
				var center: Vector2 = at + Vector2(cos(index * TAU / 6), sin(index * TAU / 6) * _flatten()) * radius * 0.56
				canvas.draw_colored_polygon(_corners(center, radius * 0.32, _flatten()), color.darkened(index * 0.04))
		"stage", "curtain", "audience":
			canvas.draw_rect(Rect2(at - Vector2(radius, radius * 0.8), Vector2(radius * 2, radius * 0.30)), color.darkened(0.2))
			for side: int in [-1, 1]:
				canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(side * radius, -radius), at + Vector2(side * radius * 0.35, -radius * 0.65), at + Vector2(side * radius * 0.7, radius * 0.2), at + Vector2(side * radius, radius * 0.2)]), color)
		"cage", "execution", "nail", "stele", "altar", "throne":
			canvas.draw_rect(Rect2(at + Vector2(-radius * 0.6, -radius * 0.2), Vector2(radius * 1.2, radius * 0.45)), color.darkened(0.38))
			for index: int in 4:
				var x: float = (index - 1.5) * radius * 0.32
				canvas.draw_line(at + Vector2(x, radius * 0.15), at + Vector2(x, -radius * (0.8 if kind in ["cage", "execution"] else 0.55)), color, 3, true)
			if kind == "cage": canvas.draw_arc(at + Vector2(0, -radius * 0.4), radius * 0.65, PI, TAU, 24, color, 3, true)
		"pipe", "valve", "furnace", "crane", "dock", "ship":
			canvas.draw_line(at + Vector2(-radius, radius * 0.25), at + Vector2(radius, radius * 0.25), color.darkened(0.3), 8, true)
			canvas.draw_line(at + Vector2(-radius * 0.6, radius * 0.25), at + Vector2(-radius * 0.6, -radius), color, 6, true)
			canvas.draw_line(at + Vector2(-radius * 0.6, -radius), at + Vector2(radius * 0.7, -radius), color, 5, true)
			canvas.draw_line(at + Vector2(radius * 0.5, -radius), at + Vector2(radius * 0.5, -radius * 0.1), color, 2, true)
			if kind == "valve": _gear(canvas, at, radius * 0.45, color.lightened(0.2), 8)
		"vine", "zither", "string", "echo", "neuron":
			for index: int in 4:
				var offset := Vector2(0, (index - 1.5) * radius * 0.23)
				canvas.draw_line(at + offset - Vector2(radius, 0), at + offset + Vector2(radius, 0), color, 1.8, true)
				canvas.draw_circle(at + offset, 3, color.lightened(0.3))
		"lighthouse", "lens", "lenses", "fog":
			canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-radius * 0.38, radius * 0.3), at + Vector2(-radius * 0.22, -radius), at + Vector2(radius * 0.22, -radius), at + Vector2(radius * 0.38, radius * 0.3)]), color.darkened(0.12))
			canvas.draw_circle(at + Vector2(0, -radius * 0.85), radius * 0.24, color.lightened(0.45))
		_: canvas.draw_arc(at, radius * 0.6, 0, TAU, 28, color, 2, true)

func draw_markers(canvas: Node2D) -> void:
	if not _usable(): return
	var grid: Node = controller.grid
	var blueprint: Resource = grid.blueprint
	var state: RefCounted = controller.state
	var warning: bool = state.phase == MechanismState.Phase.WARNING
	if show_range:
		var region: Array = state.warning_cells if warning else state.actual_cells
		for key: Vector2i in region:
			if not grid.cells.has(key) or not _visible(key): continue
			var polygon := _corners(_point(key), grid.hex_size * 0.84, _flatten())
			polygon.append(polygon[0])
			canvas.draw_polyline(polygon, Color("efc276") if warning else Color("8fd6c5"), 1.8, true)
		if warning and not blueprint.phase_effects.is_empty():
			var phase: Dictionary = controller.planned_effects() if controller.has_method("planned_effects") else blueprint.phase_effects[posmod(state.index, blueprint.phase_effects.size())]
			_draw_phase_warning(canvas, phase)
			_draw_future_connections(canvas)
	_draw_live_structure(canvas)
	for row: Dictionary in blueprint.interactions: _draw_interaction(canvas, row)
	for key: Vector2i in blueprint.goal_cells:
		if _visible(key):
			var at: Vector2 = _point(key) + Vector2(0, grid.hex_size * 0.68)
			canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -5), at + Vector2(5, 0), at + Vector2(0, 5), at + Vector2(-5, 0)]), Color("e2d29a"))
	if show_spawns and not is_instance_valid(controller.get("battle")):
		for key: Vector2i in grid.battlefield_data.default_spawns.values():
			if _visible(key): canvas.draw_arc(_point(key), grid.hex_size * 0.78, 0, TAU, 24, Color("a3d7b0"), 3, true)
	if show_coordinates:
		for key: Vector2i in blueprint.cells_info:
			if _visible(key):
				var data: Dictionary = blueprint.cells_info[key]
				_text(canvas, _point(key) + Vector2(-24, 12), "L%d %d,%d" % [int(data.floor), data.local.x, data.local.y], 11, Color("ede3ca"))
	_draw_local_fog(canvas)
	_draw_beams(canvas)

func _draw_beams(canvas: Node2D) -> void:
	var beam: Array = controller.get("beam_path")
	for index: int in range(1, beam.size()):
		if not _visible(beam[index - 1]) and not _visible(beam[index]): continue
		canvas.draw_line(_point(beam[index - 1]), _point(beam[index]), Color("c2e5ed"), 4, true)
		canvas.draw_line(_point(beam[index - 1]), _point(beam[index]), Color("fff2bd"), 1.4, true)
	if beam.size() > 1 and _visible(beam[-1]):
		_text(canvas, _point(beam[-1]) + Vector2(8, 17), "已生效光路", 12, Color("c2e5ed"))
	var preview: Array = controller.get("beam_preview_path")
	if not show_range or not controller.state.enabled or preview == beam: return
	for index: int in range(1, preview.size()):
		if not _visible(preview[index - 1]) and not _visible(preview[index]): continue
		_dashed_line(canvas, _point(preview[index - 1]), _point(preview[index]), Color("efc276"))
	if preview.size() > 1 and _visible(preview[-1]):
		canvas.draw_arc(_point(preview[-1]), controller.grid.hex_size * 0.62, 0, TAU, 24, Color("efc276"), 2, true)
		_text(canvas, _point(preview[-1]) + Vector2(8, -20), "待结算光路 · 不揭雾", 12, Color("efc276"))

func _draw_local_fog(canvas: Node2D) -> void:
	var grid: Node = controller.grid
	var revealed: Array = controller.get("revealed_cells")
	for key: Vector2i in grid.blueprint.map_rules.get("fog_cells", []):
		var visible_local: bool = controller.is_revealed(key) if controller.has_method("is_revealed") else revealed.has(key)
		if not _visible(key) or visible_local: continue
		var at: Vector2 = _point(key)
		canvas.draw_colored_polygon(_corners(at, grid.hex_size * 1.025, _flatten()), Color("202d3d"))
		canvas.draw_arc(at, grid.hex_size * 0.48, 0.2, PI - 0.2, 16, Color("586c80"), 2, true)
		_text(canvas, at + Vector2(-6, 5), "?", 17, Color("d6d9de"))

func _draw_phase_warning(canvas: Node2D, phase: Dictionary) -> void:
	var grid: Node = controller.grid
	for key: Vector2i in phase.get("push", {}):
		if not _visible(key): continue
		var direction: Vector2i = phase.push[key]
		var destination: Vector2i = key + direction
		for edge: Dictionary in grid.blueprint.fall_edges:
			if edge.from == key and edge.direction == direction: destination = edge.to; break
		var end: Vector2 = _point(destination)
		var delta: Vector2 = end - _point(key)
		var color := Color("efc276") if grid.cells.has(destination) else Color("e7a08f")
		_arrow(canvas, _point(key), _point(key) + delta.limit_length(grid.hex_size * 1.05), color)
		if grid.is_occupied(key):
			canvas.draw_arc(_point(key), grid.hex_size * 0.55, 0, TAU, 24, Color("fff0d0"), 2, true)
	for ray: Dictionary in phase.get("rays", []):
		var previous: Vector2i = ray.from
		var blocked: Array = phase.get("los", []) + phase.get("obstacles", [])
		for index: int in int(ray.get("length", 16)):
			var key: Vector2i = previous + Vector2i(ray.direction)
			if not grid.cells.has(key) or blocked.has(key) or grid.cells[key].terrain.blocks_los: break
			var object: Node = grid.get_object_at(key)
			if object != null and object.blocks_los: break
			if _visible(previous) or _visible(key): _arrow(canvas, _point(previous), _point(key), Color("e7a087"))
			previous = key
	for key: Vector2i in phase.get("close", []):
		if _visible(key): _cross(canvas, _point(key), grid.hex_size * 0.48, Color("efab8b"))
	for key: Vector2i in phase.get("obstacles", []):
		if _visible(key): canvas.draw_rect(Rect2(_point(key) - Vector2(12, 10), Vector2(24, 20)), Color("ebc17c"), false, 2)
	for id: String in phase.get("pulse", []):
		var route: Array = grid.blueprint.map_rules.get("pulse_routes", {}).get(id, [])
		for index: int in range(1, route.size()):
			if _visible(route[index - 1]) or _visible(route[index]):
				_arrow(canvas, _point(route[index - 1]), _point(route[index]), Color("d3addf"))

func _draw_live_structure(canvas: Node2D) -> void:
	var grid: Node = controller.grid
	var blueprint: Resource = grid.blueprint
	for key: Vector2i in controller.get("closed_cells"):
		if not _visible(key): continue
		var color := Color("c19270")
		if blueprint.mechanic_kind in ["cargo", "dock", "cargo_crane", "crane"]:
			var box := Rect2(_point(key) - Vector2(16, 18), Vector2(32, 28))
			canvas.draw_rect(box, color.darkened(0.25))
			canvas.draw_rect(box, color, false, 2)
			canvas.draw_line(box.position, box.end, color, 2, true)
			canvas.draw_line(Vector2(box.end.x, box.position.y), Vector2(box.position.x, box.end.y), color, 2, true)
		else: _cross(canvas, _point(key), grid.hex_size * 0.55, color)
	for key: Vector2i in controller.get("los_cells"):
		if _visible(key):
			_ellipse(canvas, _point(key), Vector2(grid.hex_size * 0.68, grid.hex_size * 0.44), Color("a8a18b", 0.38))
	var progress: Dictionary = controller.get("objective_progress")
	var route: Array = blueprint.objective_data.get("route", [])
	var escort_hex: Variant = progress.get("escort_hex", route[clampi(int(progress.get("cargo_index", 0)), 0, route.size() - 1)] if not route.is_empty() else null)
	if escort_hex is Vector2i and _visible(escort_hex):
		var at: Vector2 = _point(escort_hex)
		canvas.draw_rect(Rect2(at - Vector2(15, 12), Vector2(30, 24)), Color("b1c6a8"))
		canvas.draw_arc(at, grid.hex_size * 0.72, 0, TAU, 24, Color("c8e5af"), 3, true)
		_text(canvas, at + Vector2(-20, -25), "护送物", 14, Color("e3efcb"))

func _draw_interaction(canvas: Node2D, config: Dictionary) -> void:
	var grid: Node = controller.grid
	var key: Vector2i = config.hex
	if not _visible(key): return
	var states: Dictionary = controller.get("interaction_states")
	var item: Dictionary = states.get(str(config.id), config)
	var at: Vector2 = _point(key)
	var destroyed: bool = bool(item.get("destroyed", false))
	var disabled: bool = bool(item.get("disabled", false))
	var owner: String = str(item.get("owner", "NONE"))
	var color := Color("d8c58e")
	if owner == "PLAYER": color = Color("a6dce8")
	elif owner == "ENEMY": color = Color("e0a18b")
	if destroyed or disabled: color = Color("8b9396")
	var selected: bool = str(controller.get("selected_interaction")) == str(config.id)
	canvas.draw_arc(at, grid.hex_size * (0.78 if selected else 0.64), 0, TAU, 28, color, 3.5 if selected else 2, true)
	var kind: String = str(config.get("kind", "toggle"))
	if destroyed: _cross(canvas, at, 12, color)
	elif kind == "lens":
		canvas.draw_circle(at, 10, Color("536f88"))
		var directions: Array = config.get("directions", AXIAL_DIRECTIONS)
		var direction: Vector2i = directions[posmod(int(item.get("value", 0)), directions.size())] if not directions.is_empty() else Vector2i(1, 0)
		_arrow(canvas, at, at + (_point(key + direction) - at).normalized() * 24, color)
	elif kind in ["destroy", "chain", "disable"]:
		canvas.draw_rect(Rect2(at - Vector2(9, 19), Vector2(18, 24)), color.darkened(0.25))
		canvas.draw_line(at + Vector2(-6, -15), at + Vector2(6, 0), color, 2.5, true)
	elif kind == "rescue":
		for index: int in 3: canvas.draw_line(at + Vector2((index - 1) * 8, -24), at + Vector2((index - 1) * 8, 5), color, 2, true)
	elif kind == "transport":
		canvas.draw_colored_polygon(_corners(at, 13, _flatten()), color.darkened(0.3))
		if selected and config.has("destination") and _visible(config.destination):
			_dashed_line(canvas, at, _point(config.destination), color)
			_text(canvas, _point(config.destination) + Vector2(0, -24), "运输目的地", 13, color)
	else:
		canvas.draw_rect(Rect2(at + Vector2(-7, -18), Vector2(15, 12)), Color("3b4950"))
		canvas.draw_line(at + Vector2(0, -15), at + Vector2(5, -24), color, 3, true)
	var label: String = str(config.get("label", config.id))
	if destroyed: label += " · 已破坏"
	elif disabled: label += " · 关闭"
	elif item.get("used", false): label += " · " + owner
	if int(config.get("hp", 0)) > 0 and not destroyed: label += " %dHP" % int(item.get("hp", config.hp))
	_text(canvas, at + Vector2(-grid.hex_size * 0.65, -grid.hex_size - 10), label, 13, color)

func _arrow(canvas: Node2D, start: Vector2, finish: Vector2, color: Color) -> void:
	if start.distance_squared_to(finish) < 1: return
	var ray: Vector2 = (finish - start).normalized()
	canvas.draw_line(start, finish, color, 1.8, true)
	canvas.draw_line(finish - ray.rotated(0.55) * 7, finish, color, 1.8, true)
	canvas.draw_line(finish - ray.rotated(-0.55) * 7, finish, color, 1.8, true)

func _cross(canvas: Node2D, at: Vector2, radius: float, color: Color) -> void:
	canvas.draw_line(at + Vector2(-radius, -radius * 0.6), at + Vector2(radius, radius * 0.6), color, 2.4, true)
	canvas.draw_line(at + Vector2(radius, -radius * 0.6), at + Vector2(-radius, radius * 0.6), color, 2.4, true)

func _dashed_line(canvas: Node2D, start: Vector2, finish: Vector2, color: Color) -> void:
	var pieces: int = maxi(2, int(start.distance_to(finish) / 12))
	for index: int in range(0, pieces, 2):
		canvas.draw_line(start.lerp(finish, float(index) / pieces), start.lerp(finish, float(mini(index + 1, pieces)) / pieces), color, 2, true)

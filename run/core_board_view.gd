extends Control

signal target_chosen(at: Vector2i)
signal preview_changed(text: String)
signal cancel_requested

const Battle = preload("res://run/core_battle.gd")
const Grid = preload("res://run/core_arena_grid.gd")
const Field = preload("res://battlefields/battlefield_data.gd")
const Catalog = preload("res://run/core_demo_catalog.gd")
const Art = preload("res://presentation/demo_art.gd")
const Feedback = preload("res://presentation/core_battle_feedback.gd")
const TILE_RADIUS := 32.0

var grid := Grid.new()
var feedback := Feedback.new()
var markers := Node2D.new()
var intent_badges := Node2D.new()
var intents: Dictionary = {}
var battle: Battle
var selected_slot := -1
var action_mode := -1
var cursor := Battle.INVALID_HEX
var suspended := false
var demo_map := ""
var demo_spatial: Dictionary
var fixed_map := false
var skill_target := Battle.INVALID_HEX
var palette_index := 0
var stone_props := {}
var draw_order: Array[Vector2i] = []
var battlefield_art := Sprite2D.new()
var cursor_visible := false
var height_step := Art.RISER


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(380, 282)
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var map := Field.new()
	map.battlefield_id = "M01"
	map.layout_mode = Field.LayoutMode.OFFSET_RECT_ODD_R
	map.width = 8
	map.height = 6
	for item: Array in [[3, 1, "wall"], [4, 4, "wall"], [2, 1, "cover"], [3, 3, "cover"], [6, 4, "cover"]]:
		map.terrain_placements[Field.offset_to_axial(item[0], item[1])] = item[2]
	map.object_placements.append(Field.offset_to_axial(2, 4))
	if not demo_map.is_empty():
		map = Catalog.field(demo_map, demo_spatial)
	grid.battlefield_data = map
	palette_index = clampi(int(String(map.battlefield_id).trim_prefix("M")) - 1, 0, 7)
	fixed_map = Catalog.is_fixed_map(demo_map)
	if fixed_map:
		palette_index = int(Catalog.fixed_arenas()[demo_map].palette)
	else:
		var map_art: Dictionary = Catalog.arenas().maps.get(demo_map, {})
		palette_index = int(map_art.get("palette", palette_index))
	grid.hex_size = TILE_RADIUS
	add_child(grid)
	feedback.board = self
	grid.add_child(feedback)
	grid.add_child(battlefield_art)
	battlefield_art.centered = false
	battlefield_art.position = Vector2(-49, -72)
	if not demo_spatial.is_empty():
		battlefield_art.texture = Art.texture("battlefields", demo_map)
		if demo_map == "M05" and battlefield_art.texture != null:
			height_step = Art.TERRACE_RISER
	draw_order.assign(grid.cells.keys())
	grid.battlefield_changed.connect(_sync_art)
	add_child(markers)
	markers.z_index = 16
	markers.draw.connect(_draw_markers)
	add_child(intent_badges)
	intent_badges.z_index = 450
	intent_badges.draw.connect(_draw_intents)
	resized.connect(_fit)
	mouse_exited.connect(func() -> void:
		cursor_visible = false
		tooltip_text = ""
		if not has_focus():
			cursor = Battle.INVALID_HEX
		markers.queue_redraw())
	_sync_art()


func _fit() -> void:
	if grid.cells.is_empty():
		return
	var first := true
	var bounds := Rect2()
	for at: Vector2i in grid.cells:
		var top := surface(at)
		var visual := Rect2(top - Vector2(29, 84), Vector2(58, 120))
		bounds = visual if first else bounds.merge(visual)
		first = false
	if battlefield_art.texture != null:
		var room := battlefield_art.get_rect()
		room.position += battlefield_art.position
		bounds = bounds.merge(room)
	var fit := minf((size.x - 12.0) / bounds.size.x, (size.y - 12.0) / bounds.size.y)
	var zoom := clampf(floorf(fit * 4.0) / 4.0, 0.25, 1.75)
	if fit < 1.0:
		zoom = maxf(0.1, fit)
	grid.scale = Vector2.ONE * zoom
	grid.position = (size / 2.0 - bounds.get_center() * zoom).round()
	markers.position = grid.position
	markers.scale = grid.scale
	intent_badges.position = grid.position
	intent_badges.scale = grid.scale
	intent_badges.queue_redraw()
	queue_redraw()
	markers.queue_redraw()


func surface(at: Vector2i) -> Vector2:
	var origin := grid.hex_to_pixel(at)
	return Vector2(origin.x, origin.y * Art.Y_RATIO - grid.elevation(at) * height_step).round()


func _sync_art() -> void:
	draw_order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	for at: Vector2i in draw_order:
		var cell := grid.cells[at]
		cell.demo_art = true
		cell.art_level = grid.elevation(at)
		cell.art_water = at in grid.submerged
		cell.art_map = palette_index
		cell.art_continuous = battlefield_art.texture != null
		cell.position = surface(at)
		cell.z_index = 2 + at.y
		cell.queue_redraw()
		if cell.walkable and not cell.terrain.is_cover:
			if stone_props.has(at):
				stone_props[at].hide()
			continue
		if not stone_props.has(at):
			var prop := Node2D.new()
			grid.add_child(prop)
			prop.draw.connect(func() -> void:
				if cell.art_continuous:
					Art.masonry_prop(prop, not cell.walkable, palette_index)
				else:
					Art.stone_prop(prop, not cell.walkable, palette_index))
			stone_props[at] = prop
		var prop: Node2D = stone_props[at]
		prop.position = cell.position
		prop.z_index = 64 + int(cell.position.y)
		prop.show()
		prop.queue_redraw()
	for at: Vector2i in grid.objects:
		var object := grid.get_object_at(at)
		object.demo_art = true
		object.position = surface(at)
		object.z_index = 64 + int(object.position.y)
		object.queue_redraw()
	if battle != null and not feedback.playing:
		for unit in battle.actors:
			if is_instance_valid(unit.visual_root):
				var top := surface(unit.hex_coordinate)
				unit.visual_root.position = top - unit.position
				unit.visual_root.z_index = 64 + int(top.y)
				unit.visual_root.demo_sequenced = battle.record_feedback
				if unit.visual_root.animation_settings != feedback.settings:
					unit.visual_root.configure_presentation(feedback.settings)
				unit.visual_root.show_demo_unit(unit, top)
	_fit()


func _draw() -> void:
	var panel := Rect2(Vector2.ZERO, size)
	draw_rect(panel, Color("211b20").lerp(Art.MAP_STONE[palette_index], 0.08))
	draw_rect(panel.grow(-1), Color("5b453c"), false, 1)
	for y in range(15, int(size.y) - 10, 19):
		for x in range(11 + y % 7, int(size.x) - 10, 31):
			var dapple := (x * 37 + y * 17) % 11
			if dapple < 5:
				draw_rect(Rect2(x, y, 2 + dapple, 1), Color("32272b"))
	for x in [9.0, size.x - 21.0]:
		for y in [8.0, size.y - 10.0]:
			draw_rect(Rect2(x,y,12,2), Art.GOLD.darkened(0.25))


func _target_at(local: Vector2) -> Vector2i:
	var point := (local - grid.position) / grid.scale
	var corners := Art.hex(grid.hex_size)
	var index := draw_order.size() - 1
	var nearest := Battle.INVALID_HEX
	var distance := INF
	while index >= 0:
		var at := draw_order[index]
		var offset := point - surface(at)
		if Geometry2D.is_point_in_polygon(offset, corners):
			if height_step == Art.RISER:
				return at
			# The taller terraces overlap in projection. Both candidates retain the same hit shape.
			var candidate := Vector2(offset.x, offset.y / Art.Y_RATIO).length_squared()
			if candidate < distance:
				nearest = at
				distance = candidate
		index -= 1
	return nearest


func refresh(reset_cursor: bool = false) -> void:
	_sync_art()
	var unit := battle.active()
	var reachable: Array[Vector2i] = []
	var attackable: Array[Vector2i] = []
	var targets: Array[Vector2i] = []
	if unit != null and not suspended and not feedback.playing:
		if reset_cursor or not grid.cells.has(cursor):
			cursor = unit.hex_coordinate
			cursor_visible = false
		if selected_slot >= 0:
			if skill_target != Battle.INVALID_HEX:
				targets = battle.movement_choices(selected_slot, skill_target)
			else:
				for at: Vector2i in grid.cells:
					if not battle.skill_targets(selected_slot, at).is_empty():
						targets.append(at)
		elif action_mode == Battle.Action.MOVE:
			for at: Vector2i in grid.cells:
				if at != unit.hex_coordinate and battle.action_reason(Battle.Action.MOVE, at).is_empty():
					reachable.append(at)
		elif action_mode == Battle.Action.ATTACK:
			for at: Vector2i in grid.cells:
				if battle.action_reason(Battle.Action.ATTACK, at).is_empty():
					attackable.append(at)
		elif action_mode == Battle.Action.BRACE:
			if battle.action_reason(Battle.Action.BRACE, unit.hex_coordinate).is_empty():
				targets.append(unit.hex_coordinate)
	grid.show_movement_range(reachable)
	grid.show_attack_range(attackable)
	grid.show_skill_targets(targets)
	_preview()
	markers.queue_redraw()


func play_feedback() -> bool:
	if battle.feedback_events.is_empty():
		return false
	var events := battle.feedback_events
	battle.feedback_events = []
	if feedback.settings.should_skip():
		return false
	_sync_art()
	feedback.play(events)
	refresh()
	intent_badges.queue_redraw()
	return true


func _visual_unit_at(local: Vector2, badge_only: bool = false) -> Node:
	var front: Node
	var highest := -INF
	for unit in battle.actors:
		if not unit.is_alive() or not is_instance_valid(unit.visual_root):
			continue
		var point := (local - grid.position) / grid.scale - surface(unit.hex_coordinate)
		var hit: bool = _badge_hit(unit, point) if badge_only else unit.visual_root.demo_sprite_rect.has_point(point)
		var depth := surface(unit.hex_coordinate).y
		if hit and depth >= highest:
			front = unit
			highest = depth
	return front


func _badge_hit(unit: Node, point: Vector2) -> bool:
	return unit.enemy and intents.has(unit.name) and point.distance_squared_to(unit.visual_root.demo_badge_at) <= 121.0


func _draw_intents() -> void:
	if battle == null or feedback.playing:
		return
	for enemy in battle.enemy_units:
		if enemy.is_alive() and intents.has(enemy.name) and is_instance_valid(enemy.visual_root):
			Art.intent_badge(intent_badges, surface(enemy.hex_coordinate) + enemy.visual_root.demo_badge_at,
				intents[enemy.name].category)


func _hover_badge(local: Vector2) -> void:
	var enemy := _visual_unit_at(local, true)
	tooltip_text = ""
	if enemy != null:
		tooltip_text = "%s · 生命 %d/%d\n%s" % [enemy.display_name, enemy.hp, enemy.max_hp, intents[enemy.name].text]


func _preview() -> void:
	if suspended or feedback.playing or battle.active() == null or not grid.cells.has(cursor) or (action_mode >= 0 and not cursor_visible):
		preview_changed.emit("")
	elif selected_slot >= 0:
		if skill_target != Battle.INVALID_HEX:
			preview_changed.emit("选择高亮落点，随后结算技能。")
		else:
			var targets := battle.skill_targets(selected_slot, cursor)
			preview_changed.emit("合法目标 · 点击确认" if not targets.is_empty() else "请选择合法技能目标。")
	elif action_mode < 0 or (action_mode == Battle.Action.MOVE and cursor == battle.active().hex_coordinate):
		preview_changed.emit("")
	else:
		var mechanism: String = grid.cells[cursor].mechanism_hint
		if battle.arena != null and cursor == battle.arena.decoy_hex():
			mechanism = "替身诱饵 · 吸引射程内的非首领敌人。"
		var caption := battle.preview(action_mode, cursor)
		preview_changed.emit(caption + (" · " + mechanism if not mechanism.is_empty() else ""))


func _gui_input(event: InputEvent) -> void:
	if suspended or feedback.playing or battle == null or battle.active() == null:
		return
	if event is InputEventMouseMotion:
		_hover_badge(event.position)
		cursor = _target_at(event.position)
		cursor_visible = true
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if selected_slot >= 0 or action_mode >= 0:
				cancel_requested.emit()
			accept_event()
			return
		if event.button_index != MOUSE_BUTTON_LEFT:
			return
		grab_focus()
		cursor = _target_at(event.position)
		cursor_visible = true
		var picked := _visual_unit_at(event.position, true)
		if picked == null and cursor != battle.active().hex_coordinate and (action_mode != Battle.Action.MOVE
				or not grid.cells.has(cursor) or not grid.cells[cursor].reachable):
			picked = _visual_unit_at(event.position)
		if picked != null:
			cursor = picked.hex_coordinate
			target_chosen.emit(cursor)
		elif grid.cells.has(cursor):
			target_chosen.emit(cursor)
		accept_event()
	elif event is InputEventKey and event.pressed and not event.echo:
		var steps := {KEY_LEFT: Vector2i.LEFT, KEY_RIGHT: Vector2i.RIGHT, KEY_UP: Vector2i.UP, KEY_DOWN: Vector2i.DOWN}
		if steps.has(event.keycode):
			cursor_visible = true
			if not grid.cells.has(cursor):
				cursor = battle.active().hex_coordinate
			var step: Vector2i = steps[event.keycode]
			var tile := Field.axial_to_offset(cursor.x, cursor.y) + step
			if fixed_map:
				while Rect2i(0, 0, grid.columns, grid.rows).has_point(tile):
					var next := Field.offset_to_axial(tile.x, tile.y)
					if grid.cells.has(next):
						cursor = next
						break
					tile += step
			else:
				cursor = Field.offset_to_axial(clampi(tile.x, 0, grid.columns - 1), clampi(tile.y, 0, grid.rows - 1))
			accept_event()
		elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			target_chosen.emit(cursor)
			accept_event()
	_preview()
	markers.queue_redraw()


func _draw_markers() -> void:
	if feedback.playing:
		return
	if battle != null and battle.arena != null:
		for at: Vector2i in battle.arena.warning_cells():
			Art.ground_rune(markers, surface(at), Color("ffa07a"), true)
		var decoy := battle.arena.decoy_hex()
		if grid.cells.has(decoy):
			Art.ground_rune(markers, surface(decoy), Color("82c3d5"))
		if battle.special != null:
			var field := battle.special.markers()
			for tile: Vector2i in field:
				var position := surface(tile)
				markers.draw_string(get_theme_default_font(), position + Vector2(8, -8), field[tile], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("f7c686"))
		if battle.arena.ecology != null:
			var obstacles := battle.arena.ecology.marks()
			for tile: Vector2i in obstacles:
				var position := surface(tile)
				markers.draw_string(get_theme_default_font(), position + Vector2(8, 12), obstacles[tile], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("a5e9e4"))
	if battle == null or suspended:
		return
	var unit := battle.active()
	if unit == null:
		return
	if action_mode == Battle.Action.MOVE:
		var corners := Art.hex(grid.hex_size * 0.89)
		for at: Vector2i in draw_order:
			var reachable: bool = grid.cells[at].reachable
			var outline := PackedVector2Array()
			var top := surface(at)
			for corner: Vector2 in corners:
				outline.append(top + corner)
			markers.draw_colored_polygon(outline, Color("98db9770") if reachable else Color("19152280"))
			outline.append(outline[0])
			markers.draw_polyline(outline, Color("c7efb6") if reachable else Color("aaa1aa70"), 1.35, true)
	if action_mode == Battle.Action.ATTACK:
		for enemy in battle.enemy_units:
			var at: Vector2i = enemy.hex_coordinate
			if enemy.is_alive() and not battle.action_reason(Battle.Action.ATTACK, at).is_empty() and battle.can_attack_after_move(at):
				Art.ground_rune(markers, surface(at), Color("ec9c50"))
	if not cursor_visible or not grid.cells.has(cursor):
		return
	var center := surface(cursor)
	markers.draw_circle(center, 5, Color(0.1, 0.08, 0.1, 0.7))
	if demo_map == "M05":
		markers.draw_circle(center, 3, Color("fdf0d6"))
	else:
		markers.draw_circle(center, 2, Color("fbe1b2"))
	if action_mode == Battle.Action.MOVE and battle.action_reason(Battle.Action.MOVE, cursor).is_empty():
		var path := grid.get_shortest_path(unit.hex_coordinate, cursor, unit.move_range_per_ap)
		var points := PackedVector2Array([surface(unit.hex_coordinate)])
		for at: Vector2i in path:
			points.append(surface(at))
		if points.size() > 1:
			markers.draw_polyline(points, Color("dffdc9"), 2.0, true)

extends Control

signal inspected(id: String)

const Route = preload("res://run/core_route.gd")
const Art = preload("res://presentation/demo_art.gd")
const REACHABLE := Color("9cb799")
const COMPLETED := Color("718b71")
const LINE_DIM := Color("615047")

var graph: Dictionary
var reach: Array
var nodes := {}
var completed: Dictionary
var current_id := ""
var selected_id := ""


func configure(demo: Dictionary) -> void:
	graph = Route.current(demo)
	reach = Route.reachable(demo)
	completed = demo.completed
	current_id = demo.current
	resized.connect(_fit)
	for id: String in graph.nodes:
		var node: Dictionary = graph.nodes[id]
		var status := "locked"
		if id in reach:
			status = "reachable"
		elif completed.has(id):
			status = "completed"
		if id == current_id:
			status = "current"
		var view := MapNode.new(id, str(node.kind), status, _tint(str(node.kind)))
		view.tooltip_text = String(Route.NAMES[node.kind])
		view.activated.connect(select)
		add_child(view)
		nodes[id] = view
	_fit()
	call_deferred("_reveal")


func _tint(kind: String) -> Color:
	var colors: Dictionary = {"battle": Color("d16b6b"), "elite": Color("e0a35c"), "event": Color("7fa7d9"),
		"shop": Color("d8c06a"), "boss": Color("b07fd9"), "boundary": Color("77c7a0"),
		"camp": Color("8fbf8f"), "chest": Color("e7b777")}
	return colors.get(kind, Color("8fa3ba"))


func select(id: String) -> void:
	if id not in reach:
		return
	if nodes.has(selected_id):
		var previous: MapNode = nodes[selected_id]
		previous.selected = false
		previous.queue_redraw()
	selected_id = id
	var view: MapNode = nodes[id]
	view.selected = true
	view.queue_redraw()
	inspected.emit(id)


func _fit() -> void:
	if graph.is_empty() or nodes.is_empty():
		return
	var floors: int = graph.columns.size()
	var row_height := 84.0
	var inset := 46.0
	custom_minimum_size.y = inset * 2.0 + (floors - 1) * row_height
	var span := maxf(0.0, minf(size.x - inset * 2.0, 1000.0))
	for layer in floors:
		var column: Array = graph.columns[layer]
		for lane in column.size():
			var id: String = column[lane]
			var view: MapNode = nodes[id]
			var node: Dictionary = graph.nodes[id]
			var fraction := (float(lane) + 0.5) / float(column.size())
			if node.has("col"):
				fraction = float(node.col) / float(Route.GRID_WIDTH - 1)
			var x := size.x / 2.0 + span * (fraction - 0.5)
			var y := inset + float(floors - 1 - layer) * row_height
			view.position = (Vector2(x, y) - view.size / 2.0).round()
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("272125"))
	for y in range(12, int(size.y), 23):
		for x in range(6 + (y * 7) % 17, int(size.x), 27):
			if (x * 13 + y * 7) % 5 < 2:
				draw_rect(Rect2(x,y,3,1), Color("3f3030"))
	for id: String in nodes:
		var source: MapNode = nodes[id]
		for link: String in graph.nodes[id].next:
			var target: MapNode = nodes.get(link)
			if target == null:
				continue
			var available := (id == current_id or completed.has(id)) and link in reach
			var color := REACHABLE if available else LINE_DIM
			draw_line(source.position + source.size / 2.0, target.position + target.size / 2.0,
				color, 2.0 if completed.has(id) else 1.5, true)


func _reveal() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree() or nodes.is_empty():
		return
	var focus_id := selected_id if not selected_id.is_empty() else current_id
	if not nodes.has(focus_id):
		return
	var view: MapNode = nodes[focus_id]
	view.grab_focus()
	var scroll := get_parent() as ScrollContainer
	if scroll != null:
		var current: MapNode = nodes.get(current_id, view)
		scroll.scroll_vertical = int(current.position.y + current.size.y / 2.0 - scroll.size.y * 0.72)


class MapNode extends Control:
	signal activated(id: String)

	const Art = preload("res://presentation/demo_art.gd")
	const REACHABLE_C := Color("8fc6a6")
	const COMPLETED_C := Color("5f7d6c")
	const CURRENT_RING_C := Color("f2d98a")

	var id := ""
	var kind := "battle"
	var status := "locked"
	var tint := Color.WHITE
	var hovered := false
	var selected := false

	func _init(p_id: String, p_kind: String, p_status: String, p_tint: Color) -> void:
		id = p_id
		kind = p_kind
		status = p_status
		tint = p_tint
		custom_minimum_size = Vector2(76, 76)
		size = custom_minimum_size
		mouse_filter = MOUSE_FILTER_STOP
		focus_mode = FOCUS_ALL if status in ["reachable", "current"] else FOCUS_NONE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if status == "reachable" else CURSOR_ARROW
		mouse_entered.connect(func() -> void:
			hovered = true
			queue_redraw())
		mouse_exited.connect(func() -> void:
			hovered = false
			queue_redraw())
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _gui_input(event: InputEvent) -> void:
		if status != "reachable":
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			grab_focus()
			activated.emit(id)
			accept_event()
		elif event.is_action_pressed("ui_accept"):
			activated.emit(id)
			accept_event()

	func _draw() -> void:
		var center := size / 2.0
		var radius := 29.0
		var fill := tint.darkened(0.62)
		var ink := tint
		var border := tint
		if status == "locked":
			fill = Color("352b2d")
			ink = Color("55657a")
			border = Color("574546")
		elif status == "completed":
			fill = Color("1c2a2a")
			ink = COMPLETED_C
			border = COMPLETED_C
		elif status == "current":
			fill = tint.darkened(0.45)
			ink = Color.WHITE
		elif status == "reachable":
			fill = tint.darkened(0.5)
		if hovered and status != "locked":
			draw_circle(center, radius + 5.0, Color(tint.r, tint.g, tint.b, 0.18))
		draw_circle(center, radius, fill)
		draw_arc(center, radius, 0.0, TAU, 40, border, 2.4, true)
		if status == "reachable":
			draw_arc(center, radius + 5.0, 0.0, TAU, 48, REACHABLE_C, 2.0, true)
		elif status == "current":
			draw_arc(center, radius + 6.0, 0.0, TAU, 48, CURRENT_RING_C, 2.6, true)
			draw_arc(center, radius + 10.0, 0.0, TAU, 48, Color(CURRENT_RING_C.r, CURRENT_RING_C.g,
				CURRENT_RING_C.b, 0.35), 1.4, true)
		if selected:
			draw_arc(center, radius + 10.0, 0.0, TAU, 48, CURRENT_RING_C, 2.3, true)
		if has_focus():
			draw_arc(center, radius + 9.0, 0.0, TAU, 48, Color(1, 1, 1, 0.4), 1.2, true)
		var symbol := Art.icon(kind)
		if symbol != null:
			draw_texture_rect(symbol, Rect2(center - Vector2(22, 22), Vector2(44, 44)), false,
				Color(1,1,1,0.45 if status == "locked" else 1.0))
		else:
			_draw_icon(center, ink, fill)
		if status == "completed":
			_draw_check(center + Vector2(17, 17))

	func _draw_icon(center: Vector2, ink: Color, fill: Color) -> void:
		match kind:
			"battle":
				draw_line(center + Vector2(-11, -11), center + Vector2(9, 9), ink, 3.0, true)
				draw_line(center + Vector2(-11, 11), center + Vector2(9, -9), ink, 3.0, true)
				draw_line(center + Vector2(-12, -12), center + Vector2(-5, -12), ink, 3.0)
				draw_line(center + Vector2(-12, -12), center + Vector2(-12, -5), ink, 3.0)
				draw_line(center + Vector2(9, 9), center + Vector2(3, 9), ink, 3.0)
				draw_line(center + Vector2(9, 9), center + Vector2(9, 3), ink, 3.0)
			"elite":
				draw_circle(center + Vector2(0, -3), 11.0, ink)
				draw_rect(Rect2(center + Vector2(-7, 6), Vector2(14, 8)), ink)
				draw_circle(center + Vector2(-4, -4), 3.0, fill)
				draw_circle(center + Vector2(4, -4), 3.0, fill)
				draw_line(center + Vector2(0, 3), center + Vector2(0, 9), fill, 2.0)
			"event":
				var hook := center + Vector2(0, -6)
				draw_arc(hook, 8.5, PI * 1.05, PI * 1.95, 22, ink, 3.0, true)
				draw_line(hook + Vector2(8.4, 1.4), center + Vector2(0, 9), ink, 3.0)
				draw_line(center + Vector2(0, 9), center + Vector2(0, 12), ink, 3.0)
				draw_circle(center + Vector2(0, 18), 2.6, ink)
			"shop":
				draw_rect(Rect2(center + Vector2(-11, -2), Vector2(22, 16)), ink, false, 3.0)
				draw_arc(center + Vector2(0, -2), 7.0, PI, TAU, 18, ink, 3.0, true)
				draw_line(center + Vector2(-3, 5), center + Vector2(3, 5), ink, 2.0)
			"boss":
				var points := PackedVector2Array([center + Vector2(-13, 9), center + Vector2(-13, -5),
					center + Vector2(-6, 2), center + Vector2(0, -12), center + Vector2(6, 2),
					center + Vector2(13, -5), center + Vector2(13, 9), center + Vector2(-13, 9)])
				draw_polyline(points, ink, 3.0, true)
			"boundary":
				draw_line(center + Vector2(-6, -13), center + Vector2(-6, 13), ink, 3.0)
				draw_colored_polygon(PackedVector2Array([center + Vector2(-6, -13),
					center + Vector2(11, -8), center + Vector2(-6, -2)]), ink)
			"camp":
				draw_polyline(PackedVector2Array([center + Vector2(-13, 11), center + Vector2(0, -11),
					center + Vector2(13, 11), center + Vector2(-13, 11)]), ink, 3.0, true)
				draw_line(center + Vector2(0, -11), center + Vector2(0, 11), ink, 2.0)
			_:
				draw_circle(center, 7.0, ink)

	func _draw_check(at: Vector2) -> void:
		draw_circle(at, 9.0, Color("16212c"))
		draw_arc(at, 9.0, 0.0, TAU, 24, REACHABLE_C, 1.5, true)
		draw_polyline(PackedVector2Array([at + Vector2(-4, 0), at + Vector2(-1, 3),
			at + Vector2(4, -3)]), REACHABLE_C, 2.0, true)


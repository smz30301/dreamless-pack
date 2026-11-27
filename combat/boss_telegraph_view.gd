extends Node2D

var data: Dictionary = {}
var _grid_ref: WeakRef


func configure(grid: Node2D) -> void:
	_grid_ref = weakref(grid)
	z_index = 3


func present(snapshot: Dictionary) -> void:
	data = snapshot.duplicate(true)
	queue_redraw()


func _draw() -> void:
	var grid: Node2D = _grid_ref.get_ref() if _grid_ref != null else null
	if grid == null or data.is_empty(): return
	for field: String in ["effect_cells", "destination_cells"]:
		var color := Color(1.0, 0.55, 0.25, 0.8) if field == "effect_cells" else Color(0.3, 0.85, 1.0, 0.9)
		for cell: Array in data.get(field, []):
			var coordinate := Vector2i(int(cell[0]), int(cell[1]))
			if not grid.cells.has(coordinate): continue
			var center: Vector2 = grid.hex_to_pixel(coordinate)
			var points := PackedVector2Array()
			for i: int in 6:
				var angle := deg_to_rad(60.0 * i - 30.0)
				points.append(center + Vector2(cos(angle), sin(angle)) * grid.hex_size * 0.85)
			draw_colored_polygon(points, Color(color, 0.14))
			points.append(points[0])
			draw_polyline(points, color, 3.0, true)

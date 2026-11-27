extends Node2D
## 调试层只读地图元数据，不改变地形、占用或战斗高亮。
var grid: Node2D

func _draw() -> void:
	if grid == null or grid.battlefield_data == null or grid.battlefield_data.layout_mode == 0: return
	var map: Resource = grid.battlefield_data
	var font := ThemeDB.fallback_font
	for hex: Vector2i in grid.cells:
		var center: Vector2 = grid.hex_to_pixel(hex)
		var polygon := PackedVector2Array()
		for i in 7: polygon.append(center + Vector2.from_angle(deg_to_rad(60.0 * i - 30.0)) * (grid.hex_size - 2.0))
		var zone: int = map.deployment_zone(hex)
		draw_polyline(polygon, [Color.SKY_BLUE, Color.GRAY, Color.SALMON][zone], 2.0)
		var label: String = ["P", "N", "E"][zone]
		for role: int in map.spawn_slots:
			var index: int = map.spawn_slots[role].find(hex)
			if index >= 0: label = ["F", "M", "B", "FT", "FB"][role] + str(index + 1)
		var font_size := maxi(11, int(7.0 / grid.scale.x))
		var text_width := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
		draw_string(font, center + Vector2(-text_width * 0.5, 25), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)

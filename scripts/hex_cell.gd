extends Node2D
## 尖顶六边形；坐标数据始终使用 axial (q, r)。

const DemoArt = preload("res://presentation/demo_art.gd")
var demo_art := false
var art_level := 0
var art_water := false
var art_continuous := false
var art_map := 0
var terrain: Resource = preload("res://terrain/data/floor.tres")
var coordinate: Vector2i = Vector2i.ZERO
var radius: float = 32.0
var outline_width: float = 1.5
var mechanism_marker: String = ""
var mechanism_hint: String = ""
var walkable: bool = true
var occupied: bool = false
var reachable: bool = false
var attackable: bool = false
var hovered: bool = false
var move_threat: bool = false
var attack_threat: bool = false
var skill_target: bool = false
var pattern_preview: bool = false
var card_target: int = -1 # -1 none, 0 enemy, 1 empty hex, 2 friendly, 3 self.


func _draw() -> void:
	if demo_art:
		DemoArt.tile(self)
		return
	var corners := PackedVector2Array()
	for index in range(6):
		var angle := deg_to_rad(60.0 * index - 30.0)
		corners.append(Vector2(cos(angle), sin(angle)) * radius)
	var fill := Color("243446")
	# 技能目标 > 卡牌目标 > 普通攻击 > 障碍 > 占用 > 移动；hover 外框最后绘制。
	if skill_target:
		fill = Color("66548c")
	elif card_target >= 0:
		fill = [Color("a33d4c"), Color("176a88"), Color("56509a"), Color("56509a")][card_target]
	elif attackable:
		fill = Color("a33d4c")
	elif not walkable:
		fill = Color("121923")
	elif occupied:
		fill = Color("735629")
	elif reachable:
		fill = Color("206958")
	draw_colored_polygon(corners, fill)
	corners.append(corners[0])
	draw_polyline(corners, Color("62758a"), outline_width, true)
	if not walkable:
		draw_line(Vector2(-10, -10), Vector2(10, 10), Color("85919f"), 3.0, true)
		draw_line(Vector2(-10, 10), Vector2(10, -10), Color("85919f"), 3.0, true)
	if terrain.is_cover:
		var cover_points := PackedVector2Array([Vector2(-0.55,0.12),Vector2(-0.55,0.65),Vector2(0.55,0.65),Vector2(0.55,0.12)])
		for index in cover_points.size(): cover_points[index] *= radius
		draw_polyline(cover_points,Color("79c4ff"),3,true)
	if pattern_preview:
		draw_arc(Vector2.ZERO,radius * 0.62,0,TAU,32,Color("d49cff"),3,true)
	if terrain.is_hazard:
		for x in [-10.0, 0.0, 10.0]:
			draw_colored_polygon(PackedVector2Array([Vector2(x - 4, 8), Vector2(x, -6), Vector2(x + 4, 8)]), Color("ffb35c"))
	# 威胁只叠加内边框/顶部标记，不覆盖移动范围填充与外侧 hover。
	if move_threat:
		var inset := PackedVector2Array()
		for corner in corners:
			inset.append(corner * 0.86)
		draw_polyline(inset, Color("ffb64d"), 2.5, true)
	if attack_threat:
		var tip := Vector2(0, -radius * 0.92)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-7, 10), tip + Vector2(7, 10)]), Color("ff536b"))
	if attackable or card_target >= 0 or skill_target:
		# 额外目标圆环；白色 hover 边框仍可独立叠加。
		draw_arc(Vector2.ZERO, radius * 0.78, 0.0, TAU, 48, Color("ffb4b4"), 2.0, true)
	if not mechanism_marker.is_empty():
		draw_arc(Vector2.ZERO, radius * 0.68, 0, TAU, 24, Color("63e0d1"), 2.0, true)
		draw_string(ThemeDB.fallback_font, Vector2(-radius * 0.32, -radius * 0.25), mechanism_marker, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(10, int(radius * 0.42)), Color("b5fff1"))
	if hovered:
		draw_polyline(corners, Color("f7f3df"), 3.0, true)

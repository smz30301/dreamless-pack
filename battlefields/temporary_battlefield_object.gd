extends "res://battlefields/battlefield_object.gd"
## 配置只属于这个临时节点，不写回地图或物件模板。

enum Expiry { OWNER_NEXT_TURN_START }
var owner_stable_id: String = ""
var expires_at: Expiry = Expiry.OWNER_NEXT_TURN_START


func _init() -> void:
	data = Definition.new()
	data.object_id = "arcane_barrier"
	data.display_name = "奥术壁垒"
	data.visual_type = "arcane_barrier"
	data.max_hp = 3


func configure(owner_id: String, kind: String, hit_points: int, blocks_path: bool, blocks_sight: bool, expiry: int) -> void:
	owner_stable_id = owner_id
	expires_at = expiry
	data.object_id = kind
	data.visual_type = kind
	if kind == "ecology_trap": data.display_name = "蛛网孢雷"
	elif kind == "ecology_smoke": data.display_name = "湿纸烟囊"
	data.max_hp = maxi(1, hit_points)
	data.blocks_movement = blocks_path
	data.blocks_los = blocks_sight
	hp = data.max_hp


func _draw() -> void:
	if demo_art:
		super()
		return
	var vertices := PackedVector2Array()
	for index in 6:
		var angle := -PI / 2.0 + TAU * float(index) / 6.0
		vertices.append(Vector2(cos(angle), sin(angle)) * 17.0)
	draw_colored_polygon(vertices, Color("526edb"))
	vertices.append(vertices[0])
	draw_polyline(vertices, Color("aee6ff"), 2.0, true)
	draw_line(Vector2(-14, 21), Vector2(-14 + 28.0 * hp / max_hp, 21), Color("aee6ff"), 3.0)

extends RefCounted

const UiKit = preload("res://presentation/ui_kit.gd")
const ROOT := "res://assets/demo/"
const INK := Color("1d191d")
const GOLD := Color("e2ae70")
const CREAM := Color("f2dfc5")
const MUTED := Color("b8a596")
const GOOD := Color("a7c6a2")
const WARNING := Color("f2ac77")
const BACKGROUND := Color("1b171c")
const FLOOR := [Color("4a403b"), Color("443d39"), Color("47423c"), Color("4d453e")]
const Y_RATIO := 0.866
const RISER := 7
const TERRACE_RISER := 13
const COATS := ["gold", "russet", "ash", "bone"]
const MAP_STONE := [Color("775b43"), Color("6e5b56"), Color("62516b"), Color("5c5946"),
	Color("817461"), Color("53605d"), Color("4c6470"), Color("925a40"),
	Color("80705a"), Color("76604f"), Color("596d72"), Color("a06342"),
	Color("695d87"), Color("4f5c76")]

static var textures := {}
static var sprite_bounds := {}


static func texture(group: String, id: String) -> Texture2D:
	var path := ROOT + group + "/" + id + ".png"
	if not textures.has(path):
		textures[path] = load(path) if ResourceLoader.exists(path, "Texture2D") else null
	return textures[path]


static func icon(id: String) -> Texture2D:
	return texture("icons", id)


static func bounds(sprite: Texture2D) -> Rect2i:
	if not sprite_bounds.has(sprite):
		sprite_bounds[sprite] = sprite.get_image().get_used_rect()
	return sprite_bounds[sprite]


static func dog_layers(id: String, breed: String, direction: String, frame: int) -> Array[Texture2D]:
	var variation := absi(id.hash())
	var retriever := breed.to_upper() in ["DOG_B", "GOLDEN_RETRIEVER"]
	var body := "%s_%s_%s_%d" % ["retriever" if retriever else "corgi",
		COATS[variation % COATS.size()], direction, frame]
	var layers: Array[Texture2D] = [texture("dogs", body)]
	var suffix := "_" + direction + ("_retriever" if retriever else "")
	var pack := texture("parts", "pack" + suffix)
	if direction in ["left", "right"]:
		layers.push_front(pack)
	else:
		layers.append(pack)
	layers.append(texture("parts", "collar" + suffix))
	if variation % 3 != 1:
		layers.append(texture("parts", ("lantern" if variation % 3 == 0 else "hood") + suffix))
	return layers


static func style(color: Color, border: Color, padding: int = 10) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left = padding
	box.content_margin_right = padding
	box.content_margin_top = padding - 3
	box.content_margin_bottom = padding - 3
	return box


static func skin() -> Theme:
	return UiKit.theme()


static func hex(radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in 6:
		var angle := deg_to_rad(60.0 * index - 30.0)
		points.append(Vector2(cos(angle) * radius, sin(angle) * radius * Y_RATIO).round())
	return points


static func intent_badge(node: Node2D, center: Vector2, category: String) -> void:
	var tint: Color = {"attack": Color("ffae99"), "defend": Color("9cd4fc"),
		"move": Color("c9dfa3"), "debuff": Color("e4b2fa"), "buff": Color("f6d18c"),
		"other": Color("e0dbd1"), "hidden": Color("e0dbd1")}.get(category, CREAM)
	node.draw_circle(center, 10, INK, true, -1.0, true)
	node.draw_arc(center, 9, 0, TAU, 24, tint.darkened(0.22), 1.2, true)
	var lines: Array = []
	match category:
		"attack": lines = [[-4, 4, 4, -4, 0, -4], [-4, 0, 0, 4], [4, -4, 4, 0]]
		"defend": lines = [[-4, -4, 4, -4, 4, 1, 0, 5, -4, 1, -4, -4]]
		"move": lines = [[-5, 0, 5, 0, 1, -4], [5, 0, 1, 4]]
		"debuff": lines = [[-5, -3, 0, 2, 5, -3], [-3, 2, 0, 5, 3, 2]]
		"buff": lines = [[-5, 0, 5, 0], [0, -5, 0, 5]]
		"hidden":
			lines = [[-3, -3, 0, -5, 3, -3, 3, -1, 0, 1]]
			node.draw_circle(center + Vector2(0, 4), 1.25, tint)
		_:
			for x in [-4, 0, 4]:
				node.draw_circle(center + Vector2(x, 0), 1.25, tint)
	for line: Array in lines:
		var points := PackedVector2Array()
		for index in range(0, line.size(), 2):
			points.append(center + Vector2(line[index], line[index + 1]))
		node.draw_polyline(points, tint, 1.7, true)


static func tile(cell: Node2D) -> void:
	var size: float = cell.radius
	if cell.art_continuous:
		if cell.skill_target or cell.attackable:
			var color := Color("d5adeb") if cell.skill_target else Color("ffb0a2")
			var overlay := hex(size * 0.91)
			cell.draw_colored_polygon(overlay, Color(color, 0.22))
			overlay.append(overlay[0])
			cell.draw_polyline(overlay, color, 1.5)
		ground_details(cell)
		return
	var corners := hex(size)
	var variation := absi(cell.coordinate.x * 47 + cell.coordinate.y * 83 + 19)
	var fill: Color = FLOOR[variation % FLOOR.size()]
	var stone: Color = MAP_STONE[cell.art_map]
	fill = fill.lerp(stone, 0.24)
	if cell.art_level > 0:
		fill = fill.lightened(0.10 + 0.06 * cell.art_level)
	if cell.art_water:
		fill = Color("30484a")
	elif cell.terrain.is_hazard:
		fill = Color("684038")
	elif not cell.walkable:
		fill = Color("322b30")
	if cell.skill_target:
		fill = fill.lerp(Color("a274ac"), 0.66)
	elif cell.attackable:
		fill = fill.lerp(Color("ab5148"), 0.68)
	for index in [1, 2]:
		var a := corners[index]
		var b := corners[index + 1]
		var drop := Vector2(0, 6 + RISER * cell.art_level)
		cell.draw_colored_polygon(PackedVector2Array([a, b, b + drop, a + drop]), Color("272026") if index == 1 else Color("362b2c"))
		if cell.art_level > 0:
			for course in range(7, int(drop.y), RISER):
				cell.draw_line(a + Vector2(0,course), b + Vector2(0,course), Color("523a33"))
	cell.draw_colored_polygon(corners, fill)
	var loop := corners.duplicate()
	loop.append(corners[0])
	cell.draw_polyline(loop, Color("211c21"), 1)
	cell.draw_line(corners[3].lerp(corners[4],0.2), corners[4], fill.lightened(0.27))
	cell.draw_line(corners[4], corners[4].lerp(corners[5],0.74), fill.lightened(0.27))
	for mark in 5:
		var x := (variation + 17 * mark) % 37 - 18
		var y := (variation + 13 * mark) % 29 - 13
		var length := 2 + (variation + mark * 7) % 5
		cell.draw_rect(Rect2(x, y, length, 1), fill.darkened(0.14))
		if mark % 2 == 0:
			cell.draw_rect(Rect2(x + 1, y + 1, length - 1, 1), fill.lightened(0.10))
	if cell.art_map in [4, 7] and variation % 5 == 0 and not cell.art_water:
		var seam := Color("968473") if cell.art_map == 4 else Color("b96543")
		cell.draw_polyline(PackedVector2Array([Vector2(-18,-7),Vector2(-8,-8),Vector2(-5,-4),Vector2(3,-4)]), fill.lerp(seam,0.48), 1)
	if cell.art_water:
		for y in [-7, 2, 11]:
			var x: int = (variation + y * y) % 22 - 17
			cell.draw_line(Vector2(x, y), Vector2(x+12, y), Color("527377"))
	if cell.terrain.is_hazard:
		for x in [-11, 0, 11]:
			cell.draw_colored_polygon(PackedVector2Array([Vector2(x-4,8), Vector2(x,-6), Vector2(x+4,8)]), WARNING)
			cell.draw_line(Vector2(x+1,1), Vector2(x+4,8), Color("7b473d"), 2)
	if cell.move_threat:
		var inset := PackedVector2Array()
		for vertex in loop:
			inset.append(vertex * 0.83)
		cell.draw_polyline(inset, GOLD, 2)
	if cell.attack_threat:
		var tip := Vector2(0,-size * Y_RATIO + 2)
		cell.draw_colored_polygon(PackedVector2Array([tip, tip+Vector2(-6,8), tip+Vector2(6,8)]), Color("ff806b"))
	if cell.skill_target or cell.attackable:
		cell.draw_arc(Vector2.ZERO, size * 0.61, 0, TAU, 32, Color("e3abc5") if cell.skill_target else Color("f8ad97"), 1.5, true)
	if not cell.mechanism_marker.is_empty():
		cell.draw_rect(Rect2(-19, -15, 23, 17), Color(0.12,0.09,0.11,0.72))
		cell.draw_string(ThemeDB.fallback_font, Vector2(-16,-2), cell.mechanism_marker, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, GOOD)


static func ground_details(cell: Node2D) -> void:
	if cell.art_water:
		var pool := PackedVector2Array([Vector2(-23, 4), Vector2(-16, -7), Vector2(-3, -9),
			Vector2(5, -13), Vector2(17, -8), Vector2(24, 1), Vector2(17, 8), Vector2(-6, 12)])
		cell.draw_colored_polygon(pool, Color("30545d"))
		for y in [-4, 2, 6]:
			cell.draw_line(Vector2(-14 + y, y), Vector2(9 - y, y), Color("80b2b1"))
	if cell.terrain.is_hazard:
		ground_rune(cell, Vector2.ZERO, Color("ff9c65"), true)
	var caption: String = cell.mechanism_marker
	if caption.begins_with("↑") or caption.begins_with("坡") or caption.is_empty():
		return
	if caption == "◎":
		ground_rune(cell, Vector2(11, 4), Color("9fe0cb"))
		return
	if caption in ["灯", "S", "✓"]:
		fixture_decal(cell, caption)
		return
	if caption.begins_with("!"):
		ground_rune(cell, Vector2.ZERO, Color("ffa07a"), true)
		return
	ground_rune(cell, Vector2(-12, 4), Color("9fe0cb"))
	cell.draw_string(ThemeDB.fallback_font, Vector2(-17, 2), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, CREAM)


static func fixture_decal(node: Node2D, caption: String) -> void:
	node.draw_set_transform(Vector2(-8, 5))
	node.draw_colored_polygon(PackedVector2Array([Vector2(-13, 3), Vector2(-7, -3),
		Vector2(10, -3), Vector2(15, 3), Vector2(9, 8), Vector2(-10, 8)]), Color("292526"))
	if caption == "灯":
		node.draw_rect(Rect2(-6, -11, 12, 14), Color("422c2c"))
		node.draw_rect(Rect2(-4, -9, 8, 10), Color("ffb75a"))
		node.draw_rect(Rect2(-2, -5, 4, 5), Color("ffedaa"))
		node.draw_rect(Rect2(-7, -12, 14, 2), Color("a76b4b"))
		node.draw_rect(Rect2(-6, 2, 12, 2), Color("a76b4b"))
	else:
		var face := Color("7ad2ad") if caption == "S" else Color("526e68")
		node.draw_colored_polygon(PackedVector2Array([Vector2(-10, 1), Vector2(-5, -4),
			Vector2(11, -4), Vector2(7, 3), Vector2(-9, 4)]), face.darkened(0.35))
		node.draw_line(Vector2(-5, -4), Vector2(10, -4), face, 1)
		node.draw_line(Vector2(-4, -1), Vector2(5, -1), face.lightened(0.24), 2)
		node.draw_rect(Rect2(-8, 1, 2, 2), face)
		node.draw_rect(Rect2(6, 0, 2, 2), face)
	node.draw_set_transform(Vector2.ZERO)


static func ground_rune(node: Node2D, at: Vector2, color: Color, danger: bool = false) -> void:
	node.draw_set_transform(at)
	# Broken strokes and embers identify the ground effect without outlining the logical tile.
	var tint := Color(color, 0.20)
	var reach := 18 if danger else 10
	node.draw_colored_polygon(PackedVector2Array([Vector2(-reach, 1), Vector2(0, -9),
		Vector2(reach, 1), Vector2(0, 11)]), tint)
	for side in [-1, 1]:
		node.draw_polyline(PackedVector2Array([Vector2(side * reach, 1), Vector2(side * (reach - 7), 5),
			Vector2(side * (reach - 10), 5)]), color, 2)
		node.draw_rect(Rect2(side * (reach - 5), -5, 2, 2), color)
	if danger:
		node.draw_rect(Rect2(-1, -7, 3, 8), color)
		node.draw_rect(Rect2(-1, 4, 3, 3), color)
	node.draw_set_transform(Vector2.ZERO)


static func masonry_prop(node: Node2D, wall: bool, map_index: int) -> void:
	var width := 23 if wall else 13
	var height := (42 if map_index == 4 else 30) if wall else 12
	var stone: Color = MAP_STONE[map_index].lerp(Color("5f6974"), 0.66 if map_index == 4 else 0.18)
	node.draw_colored_polygon(PackedVector2Array([Vector2(-width, 6), Vector2(width, 6),
		Vector2(width + 9, 12), Vector2(-width + 3, 12)]), Color(0.08, 0.07, 0.09, 0.62))
	node.draw_rect(Rect2(-width, -height, width * 2, height + 7), stone.darkened(0.45))
	for course in range(-height + 2, 5, 8):
		for x in range(-width + 1 - (course % 3) * 5, width - 1, 13):
			var start := maxi(-width + 1, x)
			var end := mini(width - 1, x + 12)
			if end <= start:
				continue
			var block := stone.darkened(0.16 + float(absi(x + course) % 5) * 0.036)
			node.draw_rect(Rect2(start, course, end - start, 7), block)
			node.draw_line(Vector2(start, course), Vector2(end, course), block.lightened(0.17))
	var cap := PackedVector2Array([Vector2(-width - 2, -height), Vector2(-width + 5, -height - 8),
		Vector2(width + 6, -height - 8), Vector2(width + 1, -height)])
	node.draw_colored_polygon(cap, stone.lightened(0.23))
	node.draw_line(cap[1], cap[2], stone.lightened(0.48))
	for seam in range(-width + 15, width, 14):
		node.draw_line(Vector2(seam + 5, -height - 7), Vector2(seam, -height), stone.darkened(0.21))


static func stone_prop(node: Node2D, wall: bool, map_index: int) -> void:
	var width := 22 if wall else 15
	var height := 18 if wall else 10
	var cap := PackedVector2Array([Vector2(-width, -height-5), Vector2(-width+8,-height-12),
		Vector2(width-8,-height-12), Vector2(width,-height-5), Vector2(width-7,-height), Vector2(-width+8,-height)])
	var stone: Color = Color("756350").lerp(MAP_STONE[map_index], 0.55)
	node.draw_set_transform(Vector2(0, 7))
	node.draw_colored_polygon(PackedVector2Array([cap[0],cap[5],cap[4],cap[3],Vector2(width,0),
		Vector2(width-7,6),Vector2(-width+8,6),Vector2(-width,0)]), INK)
	node.draw_colored_polygon(PackedVector2Array([cap[5],cap[4],Vector2(width-7,5),Vector2(-width+8,5)]), stone.darkened(0.37))
	node.draw_colored_polygon(PackedVector2Array([cap[4],cap[3],Vector2(width-1,0),Vector2(width-7,5)]), stone.darkened(0.54))
	node.draw_colored_polygon(cap, stone)
	node.draw_line(cap[0],cap[1],stone.lightened(0.22))
	node.draw_line(cap[1],cap[2],stone.lightened(0.22))
	node.draw_line(Vector2(-width+9,-height+7),Vector2(width-8,-height+7),INK)
	node.draw_line(Vector2(-2,-height),Vector2(-2,-height+7),INK)
	if wall:
		node.draw_line(Vector2(-11,-height+7),Vector2(-11,5),INK)
		node.draw_line(Vector2(7,-height+7),Vector2(7,5),INK)
	node.draw_set_transform(Vector2.ZERO)


static func object(node: Node2D, id: String, hp: float) -> void:
	var color: Color = {"arcane_barrier": Color("7885ae"), "ecology_trap": Color("a583a0"),
		"ecology_smoke": Color("829477")}.get(id, Color("8f684c"))
	var top := PackedVector2Array([Vector2(-15,-14),Vector2(-9,-20),Vector2(9,-20),Vector2(15,-14),Vector2(9,-10),Vector2(-9,-10)])
	node.draw_rect(Rect2(-16,-15,32,23),INK)
	node.draw_colored_polygon(top,color.lightened(0.3))
	node.draw_rect(Rect2(-15,-13,30,19),color.darkened(0.19))
	node.draw_line(Vector2(-14,-7),Vector2(14,-7),INK)
	node.draw_line(Vector2(-14,-1),Vector2(14,-1),INK)
	node.draw_line(Vector2(-12,-12),Vector2(12,5),color.lightened(0.29),3)
	node.draw_line(Vector2(12,-12),Vector2(-12,5),color.lightened(0.29),3)
	node.draw_rect(Rect2(-12,10,24,3),INK)
	node.draw_rect(Rect2(-11,11,22*hp,1),GOLD)

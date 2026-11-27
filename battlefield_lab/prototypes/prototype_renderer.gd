extends Node2D

const MechanismState = preload("res://battlefield_lab/mechanism_state.gd")
const AXIAL_DIRECTIONS: Array[Vector2i] = [Vector2i(1,0),Vector2i(1,-1),Vector2i(0,-1),Vector2i(-1,0),Vector2i(-1,1),Vector2i(0,1)]

class FloorSurface extends Node2D:
	var renderer: Node2D
	var floor_index: int = 0
	func _draw() -> void:
		if is_instance_valid(renderer): renderer.draw_floor(self,floor_index)

class MarkerSurface extends Node2D:
	var renderer: Node2D
	func _draw() -> void:
		if is_instance_valid(renderer): renderer.draw_markers(self)

var controller: RefCounted
var show_range: bool = true
var show_coordinates: bool = false
var show_spawns: bool = true
var show_hazards: bool = true
var age: float = 0.0
var floor_surfaces: Dictionary = {}
var marker_surface: Node2D
var scene_font: Font
var cached_blueprint: Resource
var floor_keys: Dictionary = {}
var background_styles: Dictionary = {}
var mechanism_angle: float = 0.0

func _ready() -> void:
	z_index = -10
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC"])
	scene_font = font
	_sync_surfaces()

func _process(delta: float) -> void:
	age += delta
	if not _usable(): return
	_sync_surfaces()
	mechanism_angle = lerp_angle(mechanism_angle,float(controller.network_index) * TAU / 3.0,minf(1.0,delta * 4.0))
	queue_redraw()
	for surface: Node2D in floor_surfaces.values(): surface.queue_redraw()
	if is_instance_valid(marker_surface): marker_surface.queue_redraw()

func _usable() -> bool:
	return controller != null and is_instance_valid(controller.grid) and controller.grid.blueprint != null

func _sync_surfaces() -> void:
	if not _usable(): return
	var blueprint: Resource = controller.grid.blueprint
	if cached_blueprint == blueprint: return
	cached_blueprint = blueprint
	floor_keys.clear()
	for key: Vector2i in blueprint.cells_info:
		var floor_index: int = int(blueprint.cells_info[key].floor)
		if not floor_keys.has(floor_index): floor_keys[floor_index] = []
		floor_keys[floor_index].append(key)
	for floor_index: int in floor_keys:
		if not floor_surfaces.has(floor_index):
			var surface := FloorSurface.new()
			surface.name = "PrototypeFloor" + str(floor_index)
			surface.renderer = self
			surface.floor_index = floor_index
			surface.z_as_relative = false
			surface.z_index = floor_index * 10
			floor_surfaces[floor_index] = surface
			add_child(surface)
	if not is_instance_valid(marker_surface):
		var overlay := MarkerSurface.new()
		overlay.name = "PrototypeMarkers"
		overlay.renderer = self
		overlay.z_as_relative = false
		overlay.z_index = 200
		marker_surface = overlay
		add_child(overlay)

func _floor_visible(floor_index: int) -> bool:
	return controller.grid.active_floor < 0 or controller.grid.active_floor == floor_index

func _visible(key: Vector2i) -> bool:
	return controller.grid.blueprint.cells_info.has(key) and _floor_visible(int(controller.grid.blueprint.cells_info[key].floor))

func _flatten() -> float:
	return 0.72 if controller.grid.view_preset == 1 else 1.0

func _point(key: Vector2i) -> Vector2:
	return controller.grid.hex_to_pixel(key)

func _ellipse(canvas: Node2D, center: Vector2, extent: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i: int in 48:
		var angle: float = TAU * float(i) / 48.0
		points.append(center + Vector2(cos(angle),sin(angle)) * extent)
	canvas.draw_colored_polygon(points,color)

func _corners(point: Vector2, radius: float, flatten: float = 1.0) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i: int in 6:
		var angle: float = deg_to_rad(60.0 * i - 30.0)
		points.append(point + Vector2(cos(angle),sin(angle) * flatten) * radius)
	return points

func _draw() -> void:
	if not _usable(): return
	var bounds: Rect2 = controller.grid.get_board_bounds().grow(48)
	var center: Vector2 = bounds.get_center()
	match String(controller.grid.blueprint.objective_kind):
		"tidal":
			draw_style_box(_background_style(Color("102a36")),bounds)
			for i: int in 16:
				var at := Vector2(bounds.position.x + bounds.size.x * float((i * 37) % 101) / 101.0,bounds.position.y + bounds.size.y * float((i * 53 + 7) % 103) / 103.0)
				draw_arc(at,12 + float(i % 4) * 4,0.15,PI - 0.15,18,Color("284e5c"),1.2,true)
				if i % 3 == 0: draw_arc(at + Vector2(3,5),19 + float(i % 3) * 4,0.2,PI - 0.2,18,Color("1d4352"),1.0,true)
		"clock":
			draw_style_box(_background_style(Color("151b20")),bounds)
			_ellipse(self,center + Vector2(0,26),bounds.size * Vector2(0.43,0.40),Color("11161a"))
			for i: int in 12:
				var a: float = TAU * i / 12.0
				var ray := Vector2(cos(a),sin(a) * _flatten())
				draw_line(center + ray * bounds.size.x * 0.31,center + ray * bounds.size.x * 0.39,Color("3c3830"),5,true)
		"mine":
			draw_style_box(_background_style(Color("12191f")),bounds)
			_ellipse(self,center + Vector2(4,20),bounds.size * Vector2(0.27,0.38),Color("090e14"))
			for i: int in 11:
				var x: float = bounds.position.x + bounds.size.x * float(i + 1) / 12.0
				var top: Vector2 = Vector2(x,bounds.position.y + 18 + float(i % 3) * 13)
				draw_line(top,top + Vector2(13,31),Color("27313a"),2,true)
		_: pass

func _background_style(color: Color) -> StyleBoxFlat:
	if background_styles.has(color): return background_styles[color]
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(18)
	background_styles[color] = style
	return style

func draw_floor(canvas: Node2D, floor_index: int) -> void:
	if not _usable() or not _floor_visible(floor_index): return
	var grid: Node = controller.grid
	var blueprint: Resource = grid.blueprint
	var keys: Array = floor_keys.get(floor_index,[]).duplicate()
	keys.sort_custom(func(a: Vector2i,b: Vector2i) -> bool:
		var pa: Vector2 = grid.hex_to_pixel(a)
		var pb: Vector2 = grid.hex_to_pixel(b)
		return pa.y < pb.y if not is_equal_approx(pa.y,pb.y) else pa.x < pb.x)
	_draw_connections(canvas,floor_index)
	for key: Vector2i in keys:
		if not grid.cells.has(key): continue
		var data: Dictionary = blueprint.cells_info[key]
		var at: Vector2 = grid.hex_to_pixel(key)
		var material: String = str(data.material)
		var cell: Node = grid.cells[key]
		var submerged: bool = material == "wet_sand" and not cell.walkable
		var inactive_lift: bool = material == "lift" and not cell.walkable
		if submerged:
			if show_hazards:
				canvas.draw_arc(at,grid.hex_size * 0.56,0.1,PI - 0.1,14,Color("497589"),1.2,true)
			continue
		if inactive_lift:
			var outline := _corners(at,grid.hex_size * 0.78,_flatten())
			outline.append(outline[0])
			canvas.draw_polyline(outline,Color("53616c"),1.2,true)
			continue
		var ground: Color = _ground_color(material,floor_index)
		var variation: float = float(posmod(key.x * 19 + key.y * 31,7) - 3) * 0.008
		ground = ground.lightened(maxf(0,variation)).darkened(maxf(0,-variation))
		var polygon := _corners(at,grid.hex_size * 1.025,_flatten())
		var drop: float = 7.0 + float(data.height) * 3.0
		for side: int in 3:
			var neighbor: Vector2i = key + [Vector2i(1,0),Vector2i(0,1),Vector2i(-1,1)][side]
			var exposed: bool = not blueprint.cells_info.has(neighbor)
			if not exposed:
				var other: Dictionary = blueprint.cells_info[neighbor]
				exposed = other.floor != data.floor or other.height != data.height or not grid.cells[neighbor].walkable
			if exposed:
				var a: Vector2 = polygon[side]
				var b: Vector2 = polygon[side + 1]
				canvas.draw_colored_polygon(PackedVector2Array([a,b,b + Vector2(0,drop),a + Vector2(0,drop)]),ground.darkened(0.32 if side == 1 else 0.43))
		canvas.draw_colored_polygon(polygon,ground)
		if material == "island":
			for side: int in 6:
				var neighbor: Vector2i = key + [Vector2i(1,0),Vector2i(0,1),Vector2i(-1,1),Vector2i(-1,0),Vector2i(0,-1),Vector2i(1,-1)][side]
				if not blueprint.cells_info.has(neighbor):
					var a: Vector2 = polygon[side]
					var b: Vector2 = polygon[(side+1)%6]
					canvas.draw_line(a.lerp(b,.12),a.lerp(b,.88),Color("a9b7a0"),2,true)
		_draw_surface_detail(canvas,key,data,at,grid.hex_size)
		if not cell.walkable:
			_draw_boulder(canvas,at,grid.hex_size,Color("85817c"))
		elif cell.terrain.is_cover:
			var box := Rect2(at + Vector2(grid.hex_size * 0.19,-grid.hex_size * 0.50),Vector2(grid.hex_size * 0.42,grid.hex_size * 0.46))
			canvas.draw_rect(box,Color("506c70"))
			canvas.draw_line(box.position,box.end,Color("97afaa"),2,true)
		if show_hazards and cell.terrain.is_hazard:
			canvas.draw_arc(at,grid.hex_size * 0.65,0,TAU,24,Color("e4a16d"),2,true)
	_draw_lift_structure(canvas,floor_index)
	_draw_landmarks(canvas,floor_index)
	if controller.grid.active_floor >= 0 and not keys.is_empty():
		var anchor: Vector2 = grid.hex_to_pixel(keys[0]) + Vector2(-20,-grid.hex_size - 15)
		_text(canvas,anchor,"L%d" % floor_index,17,Color("e2d6ba"))

func _ground_color(material: String, floor_index: int) -> Color:
	match material:
		"island": return Color("6a7760")
		"stone_bridge": return Color("77786e")
		"wet_sand": return Color("9a9875")
		"lighthouse": return Color("b0a68e")
		"clock_stone": return Color("6c6256")
		"brass": return Color("968153")
		"gear": return Color("b09b68")
		"rock": return Color("686764")
		"wood": return Color("8a735a")
		"iron": return Color("7e8c91")
		"lift": return Color("a98c5b")
		_: return Color("626e78").lightened(float(floor_index) * 0.04)

func _draw_surface_detail(canvas: Node2D, key: Vector2i, data: Dictionary, at: Vector2, size: float) -> void:
	var material: String = str(data.material)
	var seed_value: int = posmod(key.x * 13 + key.y * 23,11)
	match material:
		"island":
			if seed_value < 4:
				var patch: Vector2 = at + Vector2(-size * 0.46,size * 0.26)
				canvas.draw_line(patch,patch + Vector2(-4,-8),Color("8b9a6c"),2,true)
				canvas.draw_line(patch + Vector2(4,0),patch + Vector2(5,-6),Color("9caa7b"),2,true)
			if seed_value == 7:
				canvas.draw_circle(at + Vector2(size * 0.41,size * 0.30),3.0,Color("97988a"))
		"stone_bridge","lighthouse","clock_stone":
			if seed_value % 3 == 0:
				canvas.draw_line(at + Vector2(-size * 0.45,size * 0.2),at + Vector2(size * 0.16,size * 0.2),Color(_ground_color(material,int(data.floor)).darkened(0.14),0.65),1,true)
		"wood","lift":
			for i: int in 3:
				var y: float = (i - 1) * size * 0.37
				canvas.draw_line(at + Vector2(-size * 0.65,y),at + Vector2(size * 0.65,y),Color("655443"),1.2,true)
			if seed_value < 3:
				canvas.draw_circle(at + Vector2(size * 0.5,-size * 0.35),1.5,Color("c4b18a"))
		"brass","gear","iron":
			if seed_value % 2 == 0:
				canvas.draw_circle(at + Vector2(-size * 0.52,-size * 0.27),1.5,Color("d3c99b"))
			if material == "iron":
				canvas.draw_line(at + Vector2(-size * 0.60,0),at + Vector2(size * 0.60,0),Color("58666e"),1.4,true)
		"wet_sand":
			if seed_value % 2 == 0:
				canvas.draw_arc(at,8.0,0.0,PI,12,Color("c0b998"),1.0,true)
		"rock":
			if seed_value % 3 == 0:
				canvas.draw_polyline(PackedVector2Array([at + Vector2(-12,4),at + Vector2(-3,-2),at + Vector2(8,1)]),Color("565b5d"),1.3,true)

func _draw_connections(canvas: Node2D, floor_index: int) -> void:
	var grid: Node = controller.grid
	for link: Dictionary in grid.blueprint.links:
		var a_key: Vector2i = link.a
		var b_key: Vector2i = link.b
		var fa: int = int(grid.blueprint.cells_info[a_key].floor)
		var fb: int = int(grid.blueprint.cells_info[b_key].floor)
		if maxi(fa,fb) != floor_index: continue
		if not _visible(a_key) and not _visible(b_key): continue
		var a: Vector2 = grid.hex_to_pixel(a_key)
		var b: Vector2 = grid.hex_to_pixel(b_key)
		var group: String = str(link.group)
		var enabled: bool = grid.edge_enabled(link)
		var direction: Vector2 = (b-a).normalized()
		var normal := direction.orthogonal()
		var width: float = grid.hex_size * (0.42 if group.begins_with("float") else 0.33)
		if not enabled:
			canvas.draw_line(a,a + direction * minf(14,a.distance_to(b) * 0.23),Color("625b4b"),width,true)
			canvas.draw_line(b,b - direction * minf(14,a.distance_to(b) * 0.23),Color("625b4b"),width,true)
			continue
		var color := Color("9e8b64")
		if group.begins_with("float"): color = Color("a0875c")
		elif group.begins_with("clock"): color = Color("b69c63")
		elif group.begins_with("lift"): color = Color("a1a4a0")
		canvas.draw_line(a + Vector2(0,4),b + Vector2(0,4),Color("20282c"),width + 4,true)
		canvas.draw_line(a,b,color,width,true)
		canvas.draw_line(a + normal * width * 0.47,b + normal * width * 0.47,color.lightened(0.17),1.6,true)
		canvas.draw_line(a - normal * width * 0.47,b - normal * width * 0.47,color.darkened(0.25),1.6,true)
		var pieces: int = maxi(2,mini(28,int(a.distance_to(b) / 12)))
		for i: int in range(1,pieces):
			var at: Vector2 = a.lerp(b,float(i)/pieces)
			canvas.draw_line(at - normal * width * 0.45,at + normal * width * 0.45,color.darkened(0.32),1.5,true)
		if fa != fb:
			var mid: Vector2 = a.lerp(b,0.5)
			_text(canvas,mid + normal * (width + 5),"L%d↔L%d" % [fa,fb],12,Color("e2d4b4"))
		elif group.begins_with("float"):
			var mid: Vector2 = a.lerp(b,0.5)
			canvas.draw_circle(mid,5,Color("537c84"))

func _draw_lift_structure(canvas: Node2D, floor_index: int) -> void:
	var grid: Node = controller.grid
	if String(grid.blueprint.objective_kind) != "mine": return
	for pair: Dictionary in grid.blueprint.lift_pairs:
		var low: Vector2i = pair.low
		var high: Vector2i = pair.high
		if floor_index != maxi(grid.layer_of(low),grid.layer_of(high)): continue
		var a: Vector2 = grid.hex_to_pixel(low)
		var b: Vector2 = grid.hex_to_pixel(high)
		var offset := Vector2(grid.hex_size * 0.72,0)
		canvas.draw_line(a - offset,b - offset,Color("b2a382"),2,true)
		canvas.draw_line(a + offset,b + offset,Color("b2a382"),2,true)
		for at: Vector2 in [a,b]:
			canvas.draw_line(at - offset - Vector2(0,8),at + offset - Vector2(0,8),Color("776249"),6,true)
			canvas.draw_circle(at - offset,5,Color("a7a58c"))

func _draw_landmarks(canvas: Node2D, floor_index: int) -> void:
	var grid: Node = controller.grid
	var kind: String = str(grid.blueprint.objective_kind)
	if kind == "tidal":
		for goal: Vector2i in grid.blueprint.goal_cells:
			if grid.layer_of(goal) != floor_index: continue
			var at: Vector2 = grid.hex_to_pixel(goal)
			canvas.draw_circle(at + Vector2(0,8),grid.hex_size * 0.57,Color("6c6e64"))
			canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-11,-3),at + Vector2(-7,-45),at + Vector2(8,-45),at + Vector2(12,-3)]),Color("d2c9ac"))
			canvas.draw_rect(Rect2(at + Vector2(-10,-48),Vector2(21,9)),Color("596e70"))
			canvas.draw_circle(at + Vector2(0,-44),4,Color("ffe4a0"))
			canvas.draw_line(at + Vector2(-17,-38),at + Vector2(17,-38),Color("a5b2ac"),2,true)
	elif kind == "clock":
		var goal_points: Array = []
		for key: Vector2i in grid.blueprint.goal_cells:
			if grid.layer_of(key) == floor_index: goal_points.append(grid.hex_to_pixel(key))
		if not goal_points.is_empty():
			var center := Vector2.ZERO
			for point: Vector2 in goal_points: center += point
			center /= goal_points.size()
			_gear(canvas,center,grid.hex_size * 0.9,Color("c6ad71"),12,mechanism_angle)
			canvas.draw_circle(center,grid.hex_size * 0.43,Color("405963"))
			canvas.draw_arc(center,grid.hex_size * 0.62,0,TAU,36,Color("efe1b2"),2,true)
	elif kind == "mine":
		var count: int = 0
		for key: Vector2i in floor_keys.get(floor_index,[]):
			if posmod(key.x * 7 + key.y * 11,17) != 0: continue
			var at: Vector2 = grid.hex_to_pixel(key)
			var offset := Vector2(grid.hex_size * 0.60,-grid.hex_size * 0.36)
			canvas.draw_line(at + offset,at + offset + Vector2(0,-24),Color("705d48"),5,true)
			canvas.draw_line(at + offset + Vector2(-8,-18),at + offset + Vector2(8,-18),Color("a18a66"),4,true)
			canvas.draw_circle(at + offset + Vector2(0,-15),2,Color("e4bd70"))
			count += 1
			if count >= 4: break

func _gear(canvas: Node2D, at: Vector2, radius: float, color: Color, teeth: int, rotation: float = 0.0) -> void:
	var points := PackedVector2Array()
	for i: int in teeth * 4:
		var angle: float = TAU * i / (teeth * 4) + rotation
		var reach: float = radius if i % 4 in [0,1] else radius * 0.81
		points.append(at + Vector2(cos(angle),sin(angle) * _flatten()) * reach)
	canvas.draw_colored_polygon(points,color)

func _draw_boulder(canvas: Node2D, at: Vector2, radius: float, color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-radius*.6,radius*.35),at + Vector2(-radius*.5,-radius*.35),at + Vector2(radius*.05,-radius*.75),at + Vector2(radius*.58,-radius*.2),at + Vector2(radius*.65,radius*.35)]),color.darkened(.2))
	canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-radius*.5,-radius*.35),at + Vector2(radius*.05,-radius*.75),at + Vector2(radius*.58,-radius*.2),at]),color)

func draw_markers(canvas: Node2D) -> void:
	if not _usable(): return
	var grid: Node = controller.grid
	var blueprint: Resource = grid.blueprint
	if show_range:
		var warning: bool = controller.state.phase == MechanismState.Phase.WARNING
		var region: Array = controller.state.warning_cells if warning else controller.state.actual_cells
		if warning or controller.state.phase == MechanismState.Phase.ACTIVE:
			var color := Color("edbd67") if warning else Color("7dd1c4")
			for key: Vector2i in region:
				if not grid.cells.has(key) or not _visible(key): continue
				var polygon := _corners(_point(key),grid.hex_size*.86,_flatten())
				polygon.append(polygon[0])
				canvas.draw_polyline(polygon,Color(color,.66 + .14 * sin(age*4.0)) if warning else Color(color,.65),2.4,true)
			_draw_future_connections(canvas)
	for id: String in blueprint.controls:
		var key: Vector2i = blueprint.controls[id]
		if not _visible(key): continue
		var at: Vector2 = _point(key)
		var color := Color("7adab0")
		if controller.owner == "ENEMY": color = Color("e0a18b")
		elif controller.owner == "PLAYER": color = Color("a6dce8")
		canvas.draw_arc(at,grid.hex_size*.69,0,TAU,28,color,3,true)
		canvas.draw_rect(Rect2(at + Vector2(-7,-18),Vector2(15,12)),Color("3b4950"))
		canvas.draw_line(at + Vector2(0,-15),at + Vector2(5,-24),color,3,true)
		if id == "winch":
			var wheel: Vector2 = at + Vector2(11,-20)
			canvas.draw_arc(wheel,10,0,TAU,24,Color("d3bd8b"),3,true)
			for spoke: int in 3:
				var a: float = TAU * spoke / 3.0 + mechanism_angle
				canvas.draw_line(wheel,wheel + Vector2(cos(a),sin(a))*10,Color("b7a17b"),2,true)
		var label: String = "信标" if id == "beacon" else ("制动台" if id == "brake" else "绞盘")
		_text(canvas,at + Vector2(-22,-grid.hex_size-9),label,14,color)
	for key: Vector2i in blueprint.goal_cells:
		if not _visible(key): continue
		var at: Vector2 = _point(key) + Vector2(0,grid.hex_size * .71)
		canvas.draw_colored_polygon(PackedVector2Array([at+Vector2(0,-6),at+Vector2(6,0),at+Vector2(0,6),at+Vector2(-6,0)]),Color("e2d29a"))
	if show_spawns and not is_instance_valid(controller.battle):
		for key: Vector2i in grid.battlefield_data.default_spawns.values():
			if _visible(key):canvas.draw_arc(_point(key),grid.hex_size*.78,0,TAU,24,Color("a3d7b0"),3,true)
	if show_hazards:
		for edge: Dictionary in blueprint.fall_edges:
			var source: Vector2i = edge["from"]
			if not _visible(source): continue
			var at: Vector2 = _point(source)
			var direction: Vector2 = Vector2(edge.direction)
			var ray := Vector2(direction.x + direction.y*.5,direction.y*.86).normalized()
			var tip: Vector2 = at + ray * grid.hex_size * .77
			canvas.draw_line(tip-ray.rotated(.6)*8,tip,Color("e0a575"),2.3,true)
			canvas.draw_line(tip-ray.rotated(-.6)*8,tip,Color("e0a575"),2.3,true)
	if show_coordinates:
		for key: Vector2i in blueprint.cells_info:
			if not _visible(key): continue
			var info: Dictionary = blueprint.cells_info[key]
			_text(canvas,_point(key) + Vector2(-24,12),"L%d %d,%d" % [int(info.floor),int(info.local.x),int(info.local.y)],11,Color("ede3ca"))

func _draw_future_connections(canvas: Node2D) -> void:
	if controller.state.phase != MechanismState.Phase.WARNING: return
	var grid: Node = controller.grid
	var target_index: int = int(controller.pending_network)
	if target_index < 0 or target_index >= grid.blueprint.networks.size(): return
	var future: Dictionary = grid.blueprint.networks[target_index]
	for link: Dictionary in grid.blueprint.links:
		var group: String = str(link.group)
		if group == "permanent": continue
		var now: bool = grid.edge_enabled(link)
		var later: bool = bool(future.get(group,false))
		if now == later: continue
		if not _visible(link.a) and not _visible(link.b): continue
		var a: Vector2 = _point(link.a)
		var b: Vector2 = _point(link.b)
		var color := Color("eacb78") if later else Color("df9f7f")
		var pieces: int = maxi(3,mini(36,int(a.distance_to(b)/10)))
		for i: int in range(0,pieces,2):
			canvas.draw_line(a.lerp(b,float(i)/pieces),a.lerp(b,float(mini(i+1,pieces))/pieces),color,2,true)
		_text(canvas,a.lerp(b,.5)+Vector2(3,-9),"将开" if later else "将闭",11,color)

func _text(canvas: Node2D, at: Vector2, text: String, font_size: int, color: Color) -> void:
	canvas.draw_string(scene_font if scene_font != null else ThemeDB.fallback_font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)

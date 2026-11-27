extends Node2D
## Pointy-top axial 网格。Vector2i.x = q，Vector2i.y = r。

signal battlefield_changed

const HexCell = preload("res://scripts/hex_cell.gd")
const BattlefieldData = preload("res://battlefields/battlefield_data.gd")
const BattlefieldObject = preload("res://battlefields/battlefield_object.gd")
const TemporaryObject = preload("res://battlefields/temporary_battlefield_object.gd")
const TERRAINS = {"cover": preload("res://terrain/data/cover.tres"), "floor": preload("res://terrain/data/floor.tres"), "wall": preload("res://terrain/data/wall.tres"), "spikes": preload("res://terrain/data/spikes.tres")}
@export var battlefield_data: BattlefieldData
const Mechanisms = preload("res://battlefields/battlefield_mechanisms.gd")
var mechanism_links: Dictionary = {}
var mechanism_state: Dictionary = {}
var objects: Dictionary = {}
var temporary_objects_created: int = 0
var temporary_objects_expired: int = 0

const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
	Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1),
]

@export_range(1, 30, 1) var columns: int = 9
@export_range(1, 30, 1) var rows: int = 7
@export_range(8.0, 80.0, 1.0) var hex_size: float = 32.0
@export var obstacle_hexes: Array[Vector2i] = []

var cells: Dictionary[Vector2i, HexCell] = {}


func _ready() -> void:
	if battlefield_data != null:
		columns = battlefield_data.width
		rows = battlefield_data.height
	for r in range(rows):
		for q in range(columns):
			var coordinate := BattlefieldData.offset_to_axial(q, r) if battlefield_data != null and battlefield_data.layout_mode == BattlefieldData.LayoutMode.OFFSET_RECT_ODD_R else Vector2i(q, r)
			if battlefield_data != null and not battlefield_data.cell_coordinates.is_empty() and not battlefield_data.cell_coordinates.has(coordinate): continue
			var cell := HexCell.new()
			cell.name = "Hex_%d_%d" % [q, r]
			cell.coordinate = coordinate
			cell.radius = hex_size
			var terrain_id: String = battlefield_data.terrain_placements.get(coordinate, "floor") if battlefield_data != null else ("wall" if obstacle_hexes.has(coordinate) else "floor")
			cell.terrain = TERRAINS[terrain_id]
			cell.walkable = cell.terrain.walkable
			cell.position = hex_to_pixel(coordinate)
			cells[coordinate] = cell
			add_child(cell)

	if battlefield_data != null:
		for coordinate: Vector2i in battlefield_data.object_placements:
			var object := BattlefieldObject.new()
			object.name = "Crate_%d_%d" % [coordinate.x, coordinate.y]
			object.hex_coordinate = coordinate
			object.position = hex_to_pixel(coordinate)
			object.scale = Vector2.ONE * hex_size / 32.0
			object.z_index = 1
			objects[coordinate] = object
			object.destroyed.connect(_remove_object.bind(coordinate))
			add_child(object)

	if battlefield_data != null and battlefield_data.layout_version == 2: Mechanisms.initialize(self)


func movement_neighbors(hex: Vector2i) -> Array[Vector2i]:
	var result := get_hex_neighbors(hex)
	if mechanism_links.has(hex): result.append(mechanism_links[hex])
	return result


func navigation_costs(target: Vector2i) -> Dictionary:
	var walkable: Dictionary = {}
	for hex: Vector2i in cells:
		var object := get_object_at(hex)
		if cells[hex].walkable and (object == null or not object.blocks_movement): walkable[hex] = true
	return preload("res://battlefields/battlefield_layout_validator.gd").distances(walkable, target, mechanism_links)


func _remove_object(coordinate: Vector2i) -> void:
	var object := get_object_at(coordinate)
	objects.erase(coordinate)
	if is_instance_valid(object):
		object.queue_free()
	battlefield_changed.emit()


func get_object_at(coordinate: Vector2i) -> BattlefieldObject:
	return objects.get(coordinate) as BattlefieldObject


func is_blocked(coordinate: Vector2i) -> bool:
	if not cells.has(coordinate) or not cells[coordinate].walkable or is_occupied(coordinate):
		return true
	var object := get_object_at(coordinate)
	return object != null and object.is_alive() and object.blocks_movement


func is_hazard(coordinate: Vector2i) -> bool:
	return cells.has(coordinate) and cells[coordinate].terrain.is_hazard


func hex_to_pixel(hex: Vector2i) -> Vector2:
	return hex_size * Vector2(sqrt(3.0) * (hex.x + hex.y * 0.5), 1.5 * hex.y)


func pixel_to_hex(pixel: Vector2) -> Vector2i:
	var q := (sqrt(3.0) / 3.0 * pixel.x - pixel.y / 3.0) / hex_size
	var r := (2.0 / 3.0 * pixel.y) / hex_size
	# Cube rounding：修正误差最大的轴，使 x + y + z = 0。
	var cube := Vector3(q, -q - r, r)
	var rounded := Vector3(roundf(cube.x), roundf(cube.y), roundf(cube.z))
	var error := (rounded - cube).abs()
	if error.x > error.y and error.x > error.z:
		rounded.x = -rounded.y - rounded.z
	elif error.y > error.z:
		rounded.y = -rounded.x - rounded.z
	else:
		rounded.z = -rounded.x - rounded.y
	return Vector2i(int(rounded.x), int(rounded.z))


func hex_distance(a: Vector2i, b: Vector2i) -> int:
	var delta := a - b
	return maxi(absi(delta.x), maxi(absi(delta.y), absi(delta.x + delta.y)))


func get_hex_neighbors(hex: Vector2i) -> Array[Vector2i]:
	var neighbors: Array[Vector2i] = []
	for direction in DIRECTIONS:
		neighbors.append(hex + direction)
	return neighbors


func get_reachable_costs(start: Vector2i, max_steps: int, blocked_hexes: Array[Vector2i] = [], ignore_units: bool = false, occupancy_override: Dictionary = {}, object_alive_override: Dictionary = {}) -> Dictionary[Vector2i, int]:
	var distances: Dictionary[Vector2i, int] = {}
	if not cells.has(start) or max_steps <= 0:
		return distances
	# 起点允许由当前单位占用；其他占用格与障碍格均不入队。
	distances[start] = 0
	var frontier: Array[Vector2i] = [start]
	var cursor: int = 0
	while cursor < frontier.size():
		var current: Vector2i = frontier[cursor]
		cursor += 1
		if distances[current] >= max_steps:
			continue
		for neighbor in movement_neighbors(current):
			if distances.has(neighbor) or not cells.has(neighbor):
				continue
			var occupied: bool = bool(occupancy_override.get(neighbor, is_occupied(neighbor)))
			var object := get_object_at(neighbor)
			var object_alive: bool = object != null and bool(object_alive_override.get(neighbor, object.is_alive()))
			var blocked: bool = not cells[neighbor].walkable or (occupied and not ignore_units) or (object_alive and object.blocks_movement)
			if blocked or blocked_hexes.has(neighbor):
				continue
			distances[neighbor] = distances[current] + 1
			frontier.append(neighbor)
	distances.erase(start)
	if ignore_units:
		for hex: Vector2i in distances.keys():
			if bool(occupancy_override.get(hex, is_occupied(hex))): distances.erase(hex)
	return distances


func get_movement_range(start: Vector2i, max_steps: int) -> Array[Vector2i]:
	var reachable_cells: Array[Vector2i] = []
	reachable_cells.assign(get_reachable_costs(start, max_steps).keys())
	return reachable_cells


func get_shortest_path(start: Vector2i, target: Vector2i, max_steps: int, blocked_hexes: Array[Vector2i] = [], ignore_units: bool = false) -> Array[Vector2i]:
	var occupancy: Dictionary = {}
	if ignore_units:
		if is_occupied(target): return []
		# Keep traversed occupied cells in the BFS distances for visual backtracking.
		for coordinate: Vector2i in cells: occupancy[coordinate] = false
	var costs := get_reachable_costs(start, max_steps, blocked_hexes, false, occupancy)
	var path: Array[Vector2i] = []
	if not costs.has(target):
		return path
	costs[start] = 0
	var current := target
	path.append(current)
	# 沿 BFS 距离逐层回退，得到不包含起点的最短路径。
	while current != start:
		for neighbor in movement_neighbors(current):
			if costs.has(neighbor) and costs[neighbor] == costs[current] - 1:
				current = neighbor
				if current != start:
					path.push_front(current)
				break
	return path


func show_movement_range(coordinates: Array[Vector2i]) -> void:
	for cell: HexCell in cells.values():
		cell.reachable = coordinates.has(cell.coordinate)
		cell.queue_redraw()


func show_hover(coordinate: Vector2i, active: bool) -> void:
	for cell: HexCell in cells.values():
		var next_hovered: bool = active and cell.coordinate == coordinate
		if cell.hovered != next_hovered:
			cell.hovered = next_hovered
			cell.queue_redraw()


func show_attack_range(coordinates: Array[Vector2i]) -> void:
	for cell: HexCell in cells.values():
		cell.attackable = coordinates.has(cell.coordinate)
		cell.queue_redraw()


func is_occupied(coordinate: Vector2i) -> bool:
	return cells.has(coordinate) and cells[coordinate].occupied


func set_occupied(coordinate: Vector2i, value: bool) -> bool:
	if not cells.has(coordinate) or (value and not cells[coordinate].walkable):
		return false
	if cells[coordinate].occupied != value:
		cells[coordinate].occupied = value
		cells[coordinate].queue_redraw()
		battlefield_changed.emit()
	return true


func set_walkable(coordinate: Vector2i, value: bool) -> bool:
	if not cells.has(coordinate) or (not value and cells[coordinate].occupied):
		return false
	if cells[coordinate].walkable != value:
		cells[coordinate].walkable = value
		cells[coordinate].terrain = TERRAINS["floor" if value else "wall"]
		cells[coordinate].queue_redraw()
		battlefield_changed.emit()
	return true


func show_threats(move_targets: Array[Vector2i], attack_targets: Array[Vector2i]) -> void:
	for cell: HexCell in cells.values():
		cell.move_threat = move_targets.has(cell.coordinate)
		cell.attack_threat = attack_targets.has(cell.coordinate)
		cell.queue_redraw()


func get_board_bounds() -> Rect2:
	var extent := Vector2(sqrt(3.0) * hex_size * 0.5, hex_size)
	var bounds := Rect2()
	var first := true
	for hex: Vector2i in cells:
		var cell_bounds := Rect2(hex_to_pixel(hex) - extent, extent * 2.0)
		bounds = cell_bounds if first else bounds.merge(cell_bounds)
		first = false
	return bounds


func show_card_targets(coordinates: Array[Vector2i], kind: int = -1) -> void:
	for cell: HexCell in cells.values():
		cell.card_target = kind if coordinates.has(cell.coordinate) else -1
		cell.queue_redraw()


func show_skill_targets(coordinates: Array[Vector2i]) -> void:
	for cell: HexCell in cells.values():
		cell.skill_target = coordinates.has(cell.coordinate)
		cell.queue_redraw()


static func _round_cube(cube: Vector3) -> Vector2i:
	var rounded := Vector3(roundf(cube.x),roundf(cube.y),roundf(cube.z))
	var error := (rounded - cube).abs()
	if error.x > error.y and error.x > error.z: rounded.x = -rounded.y - rounded.z
	elif error.y > error.z: rounded.y = -rounded.x - rounded.z
	else: rounded.z = -rounded.x - rounded.y
	return Vector2i(int(rounded.x),int(rounded.z))

func get_hex_line(start: Vector2i, finish: Vector2i) -> Array[Vector2i]:
	# 固定采样方向，使边界上的舍入结果在反向查询时完全一致。
	var reversed: bool = start.x > finish.x or (start.x == finish.x and start.y > finish.y)
	var a := finish if reversed else start
	var b := start if reversed else finish
	var steps := hex_distance(a,b)
	var result: Array[Vector2i] = []
	var nudge := Vector3(0.00001,0.00001,-0.00002)
	var cube_a := Vector3(a.x,-a.x-a.y,a.y) + nudge
	var cube_b := Vector3(b.x,-b.x-b.y,b.y) + nudge
	for i in range(steps + 1):
		result.append(_round_cube(cube_a.lerp(cube_b,float(i)/maxi(1,steps))))
	if reversed: result.reverse()
	return result

func blocks_los(hex: Vector2i) -> bool:
	if not cells.has(hex) or cells[hex].terrain.blocks_los: return true
	var object := get_object_at(hex)
	return object != null and object.is_alive() and object.blocks_los

func los_result(start: Vector2i, finish: Vector2i) -> Dictionary:
	if not cells.has(start) or not cells.has(finish): return {"clear": false, "reason": "目标超出棋盘"}
	var line := get_hex_line(start,finish)
	for i in range(1,line.size() - 1):
		var hex: Vector2i = line[i]
		if blocks_los(hex):
			var object := get_object_at(hex)
			return {"clear": false, "hex": hex, "reason": object.display_name + "阻挡视线" if object != null else "墙壁阻挡视线"}
	return {"clear": true, "reason": "视线通畅"}

func has_los(start: Vector2i, finish: Vector2i) -> bool:
	return los_result(start,finish).clear

func is_cover(hex: Vector2i) -> bool:
	return cells.has(hex) and cells[hex].terrain.is_cover

func set_terrain(hex: Vector2i, terrain_id: String) -> bool:
	if not cells.has(hex) or not TERRAINS.has(terrain_id) or (is_occupied(hex) and not TERRAINS[terrain_id].walkable): return false
	cells[hex].terrain = TERRAINS[terrain_id]
	cells[hex].walkable = cells[hex].terrain.walkable
	cells[hex].queue_redraw()
	battlefield_changed.emit()
	return true


func add_temporary_object(coordinate: Vector2i, owner_id: String, object_type: String, hit_points: int, blocks_movement: bool, blocks_los: bool, expires_at: int) -> Node2D:
	if owner_id.is_empty() or object_type.is_empty() or hit_points < 1 or expires_at != TemporaryObject.Expiry.OWNER_NEXT_TURN_START:
		return null
	if is_blocked(coordinate) or is_hazard(coordinate) or get_object_at(coordinate) != null:
		return null
	var object := TemporaryObject.new()
	object.configure(owner_id, object_type, hit_points, blocks_movement, blocks_los, expires_at)
	object.name = "Temporary_%s_%d" % [object_type, temporary_objects_created]
	object.hex_coordinate = coordinate
	object.position = hex_to_pixel(coordinate)
	object.scale = Vector2.ONE * hex_size / 32.0
	object.z_index = 1
	objects[coordinate] = object
	object.destroyed.connect(_remove_object.bind(coordinate))
	add_child(object)
	temporary_objects_created += 1
	battlefield_changed.emit()
	return object


func expire_owner_objects(owner_id: String) -> Array[Vector2i]:
	var removed: Array[Vector2i] = []
	for coordinate: Vector2i in objects.keys():
		var object := get_object_at(coordinate)
		if object is TemporaryObject and object.owner_stable_id == owner_id:
			removed.append(coordinate)
	for coordinate: Vector2i in removed:
		_remove_object(coordinate)
	temporary_objects_expired += removed.size()
	return removed


func clear_temporary_objects() -> Array[Vector2i]:
	var removed: Array[Vector2i] = []
	for coordinate: Vector2i in objects.keys():
		if get_object_at(coordinate) is TemporaryObject:
			removed.append(coordinate)
	for coordinate: Vector2i in removed:
		_remove_object(coordinate)
	temporary_objects_expired += removed.size()
	return removed


func swap_occupied_units(source: Node2D, target: Node2D) -> bool:
	if not is_instance_valid(source) or not is_instance_valid(target) or source == target or source.get_parent() != self or target.get_parent() != self:
		return false
	if not source.is_alive() or not target.is_alive() or source.statuses.has("rooted") or target.statuses.has("rooted"):
		return false
	var source_hex: Vector2i = source.hex_coordinate
	var target_hex: Vector2i = target.hex_coordinate
	if source_hex == target_hex or not cells.has(source_hex) or not cells.has(target_hex):
		return false
	if not cells[source_hex].walkable or not cells[target_hex].walkable or not is_occupied(source_hex) or not is_occupied(target_hex):
		return false
	for coordinate: Vector2i in [source_hex, target_hex]:
		var object := get_object_at(coordinate)
		if object != null and object.is_alive() and object.blocks_movement:
			return false
	# 两个格子始终保持占用，完成双方坐标后才通知外部。
	source.hex_coordinate = target_hex
	target.hex_coordinate = source_hex
	source.position = hex_to_pixel(target_hex)
	target.position = hex_to_pixel(source_hex)
	Mechanisms.enter(self, target_hex)
	Mechanisms.enter(self, source_hex)
	battlefield_changed.emit()
	return true

extends "res://battlefield_lab/prototypes/prototype_grid.gd"

const MapObject = preload("res://battlefields/battlefield_object.gd")
const ObjectData = preload("res://battlefields/battlefield_object_data.gd")
var closed_cells: Array = []
var los_cells: Array = []

func _ready() -> void:
	super._ready()
	set_meta("stage16dd", true)
	if not has_meta("managed_map_runtime"): reset_objectives()

func reset_objectives() -> void:
	for object: Node in objects.values():
		if is_instance_valid(object): object.free()
	objects.clear()
	for row: Dictionary in blueprint.interactions:
		if int(row.get("hp", 0)) <= 0: continue
		_add_map_target(row, int(row.hp))

func restore_map_target(saved: Dictionary) -> void:
	for row: Dictionary in blueprint.interactions:
		if row.id == saved.object_type:
			_add_map_target(row, saved.hp)
			return

func _add_map_target(row: Dictionary, hp: int) -> void:
	var data := ObjectData.new()
	data.object_id = str(row.id)
	data.display_name = str(row.label)
	data.max_hp = int(row.hp)
	data.blocks_movement = true
	data.blocks_los = false
	var object := MapObject.new()
	object.data = data
	object.hex_coordinate = row.hex
	object.name = "MapTarget_" + str(row.id)
	object.position = hex_to_pixel(row.hex)
	object.z_index = layer_of(row.hex) * 10 + 5
	objects[row.hex] = object
	add_child(object)
	object.hp = hp
	object.destroyed.connect(_map_target_destroyed.bind(str(row.id), row.hex))
	if runtime != null and is_instance_valid(runtime.battle):
		object.destroyed.connect(runtime.battle._on_object_destroyed.bind(object))

func _map_target_destroyed(id: String, coordinate: Vector2i) -> void:
	if runtime != null: runtime.on_target_destroyed(id)
	_remove_object(coordinate)

func set_network(value: Dictionary) -> void:
	super.set_network(value)
	for key: Vector2i in closed_cells:
		if cells.has(key): cells[key].walkable = false

func apply_blockers(closed: Array, sight: Array) -> void:
	closed_cells = closed.duplicate(); los_cells = sight.duplicate()
	set_network(network)

func movement_neighbors(key: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for direction: Vector2i in DIRECTIONS:
		var next: Vector2i = key + direction
		if cells.has(next) and layer_of(next) == layer_of(key) and height_of(next) == height_of(key) and _surface_open(key) and _surface_open(next): result.append(next)
	for edge: Dictionary in blueprint.links:
		if edge.get("interaction", false) or not edge_enabled(edge): continue
		if edge.a == key: result.append(edge.b)
		elif edge.b == key: result.append(edge.a)
	return result

func los_result(start: Vector2i, finish: Vector2i) -> Dictionary:
	if runtime != null and not runtime.is_revealed(finish): return {"clear":false,"reason":"浓雾尚未揭示"}
	var result: Dictionary = super.los_result(start, finish)
	if not result.clear: return result
	var line: Array[Vector2i] = super.get_hex_line(start, finish)
	for i: int in range(1, line.size() - 1):
		if los_cells.has(line[i]): return {"clear":false,"reason":"机关遮挡"}
		var object: Node = get_object_at(line[i])
		if object != null and object.blocks_los: return {"clear":false,"reason":"货箱遮挡"}
	return result

func lab_requires_objective() -> bool:
	return blueprint.battle_mode == "objective"

func is_cover(coordinate: Vector2i) -> bool:
	if super.is_cover(coordinate): return true
	if runtime != null and blueprint.mechanic_kind == "crane":
		for key: Vector2i in runtime.closed_cells:
			if layer_of(key) == layer_of(coordinate) and planar_distance(key,coordinate) == 1: return true
	return false

func navigation_costs(target: Vector2i) -> Dictionary:
	var costs: Dictionary = {target:0}
	var queue: Array[Vector2i] = [target]
	for current: Vector2i in queue:
		var neighbors: Array[Vector2i] = movement_neighbors(current)
		for item: Dictionary in blueprint.interactions:
			if item.kind == "transport" and item.get("destination") == current: neighbors.append(item.hex)
		for next: Vector2i in neighbors:
			if costs.has(next) or not cells.has(next) or not cells[next].walkable or get_object_at(next) != null: continue
			costs[next] = int(costs[current]) + 1; queue.append(next)
	return costs

func prototype_moved(actor: Node, previous: Vector2i) -> void:
	super.prototype_moved(actor, previous)
	if runtime != null: runtime.on_actor_moved(actor)

func prototype_enemy_action(actor: Node, plan: RefCounted) -> bool:
	return runtime.enemy_action(actor, plan) if runtime != null else false

func update_projection() -> void:
	super.update_projection()
	for object: Node in objects.values():
		if not is_instance_valid(object): continue
		object.position = hex_to_pixel(object.hex_coordinate)
		object.z_index = layer_of(object.hex_coordinate) * 10 + 5
		object.visible = object.is_alive() and (active_floor < 0 or layer_of(object.hex_coordinate) == active_floor)
	if runtime != null:
		for child: Node in get_children():
			if child.get("hex_coordinate") != null and child.has_method("is_alive") and child.has_meta("map_role"):
				child.visible = child.is_alive() and (active_floor < 0 or layer_of(child.hex_coordinate) == active_floor) and runtime.is_revealed(child.hex_coordinate)

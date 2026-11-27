extends RefCounted

static func trace(runtime: RefCounted, pending: bool = false) -> Array[Vector2i]:
	var config: Dictionary = runtime.blueprint.objective_data
	var result: Array[Vector2i] = []
	if not config.has("beam_source"): return result
	var key: Vector2i = config.beam_source
	var direction: Vector2i = config.get("beam_direction",Vector2i(1,0))
	var seen: Dictionary = {}
	for step: int in runtime.grid.cells.size() * 6:
		if not runtime.grid.cells.has(key): break
		if runtime.grid.cells[key].terrain.blocks_los or runtime.los_cells.has(key): break
		var object: Node = runtime.grid.get_object_at(key)
		if is_instance_valid(object) and object.blocks_los: break
		if not result.has(key): result.append(key)
		for item: Dictionary in runtime.interaction_states.values():
			if item.kind != "lens" or item.hex != key or item.destroyed: continue
			var directions: Array = item.get("directions",[])
			var value: int = int(item.value if pending else item.applied_value)
			if pending and item.owner == "NONE" and runtime.blueprint.map_rules.get("auto_lenses",[]).has(item.id): value += 1
			if not directions.is_empty(): direction = directions[posmod(value,directions.size())]
		var signature: String = str(key) + ":" + str(direction)
		if seen.has(signature): break
		seen[signature] = true
		var linked: bool = false
		for link: Dictionary in runtime.blueprint.map_rules.get("optic_links",[]):
			if link.from == key and link.direction == direction:
				key = link.to; direction = link.get("exit_direction",direction); linked = true; break
		if not linked:
			var next: Vector2i = key + direction
			if runtime.grid.cells.has(next) and runtime.grid.layer_of(next) != runtime.grid.layer_of(key): break
			key = next
	return result

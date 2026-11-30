extends RefCounted

const Field = preload("res://battlefields/battlefield_data.gd")
const PATH := "res://data/core_maps/maps.json"
static var _rules: Dictionary


static func data() -> Dictionary:
	if _rules.is_empty():
		var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if value is Dictionary:
			_rules = value
	return _rules


static func point(raw: Array) -> Vector2i:
	return Field.offset_to_axial(int(raw[0]), int(raw[1]))


static func profile(map_id: String, battle_seed: int) -> Dictionary:
	return {"version": 1, "layout": posmod(battle_seed, 3), "map": map_id}


static func compose(base: Dictionary, spatial: Dictionary) -> Dictionary:
	if spatial.is_empty():
		return base
	var definition: Dictionary = data().maps[spatial.map]
	var variant: Dictionary = definition.variants[int(spatial.layout)]
	var map := base.duplicate(true)
	map.description = definition.summary
	map.players = variant.get("players", base.players)
	map.enemies = variant.enemies
	for wall: Array in definition.get("walls", []):
		if wall not in map.walls:
			map.walls.append(wall)
	for at: Array in definition.get("clear", []):
		map.walls.erase(at)
	if definition.has("ramps"):
		map.ramps = definition.ramps
	if not definition.get("level", []).is_empty():
		map.raised = definition.level.map(func(row: Array) -> Array: return row.slice(0, 2))
	if definition.has("bridge"):
		map.cycles = definition.bridge
	return map


static func shape(field: Field, spatial: Dictionary) -> void:
	if spatial.is_empty():
		return
	var definition: Dictionary = data().maps[spatial.map]
	var cuts := {}
	for raw: Array in definition.cut:
		var omitted := point(raw)
		cuts[omitted] = true
		field.terrain_placements.erase(omitted)
	for r in field.height:
		for c in field.width:
			var tile := Field.offset_to_axial(c, r)
			if not cuts.has(tile):
				field.cell_coordinates.append(tile)
	var variant: Dictionary = definition.variants[int(spatial.layout)]
	for raw: Array in variant.cells:
		var tile := point(raw)
		if tile not in field.objective_cells:
			field.objective_cells.append(tile)


static func validate(maps: Dictionary) -> String:
	var rows: Dictionary = data().get("maps", {})
	if data().get("version") != 1 or rows.size() != maps.size():
		return "P5 地图配置无法读取。"
	var pools: Dictionary = data().get("normal_pools", {})
	var assigned := {}
	for chapter: String in ["1", "2", "3"]:
		var pool: Array = pools.get(chapter, [])
		if pool.size() < 6:
			return "普通战场数量错误：第 " + chapter + " 章"
		for map_id: String in pool:
			if not rows.has(map_id) or assigned.has(map_id):
				return "普通战场未定义或重复：" + map_id
			assigned[map_id] = true
	if assigned.size() != maps.size():
		return "存在未加入章节池的普通战场。"
	for id: String in maps:
		if not rows.has(id) or rows[id].variants.size() != 3:
			return "P5 地图缺少遭遇布局：" + id
		for i in 3:
			var map := compose(maps[id], {"map": id, "layout": i})
			var variant: Dictionary = rows[id].variants[i]
			var points: Array = map.players + map.enemies + map.crates.map(func(row: Array) -> Array: return row.slice(0, 2))
			if map.players.size() != 2 or map.enemies.size() != 2:
				return "P5 图缺少出生点：" + id
			for raw: Array in points + variant.cells + map.get("ramps", []):
				if raw[0] < 0 or raw[1] < 0 or raw[0] >= map.size[0] or raw[1] >= map.size[1] or raw in rows[id].cut or raw in map.walls:
					return "P5 坐标不可通行：" + id + " " + str(raw)
			for raw: Array in points:
				if points.count(raw) != 1:
					return "P5 部署重叠：" + id + " " + str(raw)
			if variant.goal not in ["control", "facility", "hold", "relay", "eliminate"]:
				return "P5 目标配置无效：" + id
	return ""

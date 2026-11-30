extends RefCounted

const Field = preload("res://battlefields/battlefield_data.gd")
const Layouts = preload("res://battlefields/battlefield_layout_catalog.gd")
const ARENAS := "res://data/core_demo/arenas.json"
const FIXED_ARENAS := "res://data/core_demo/fixed_arenas.json"
const BOSS_IDS := ["B01", "B02", "B03"]
const G09_BONUS_ECHOES := 14
const FixedMechanism = preload("res://run/core_fixed_map_mechanism.gd")
const LabMap = preload("res://battlefield_lab/map_definition.gd")
const CONTENT := "res://data/core_demo/content.json"
const Ecology = preload("res://run/core_ecology_catalog.gd")
const Maps = preload("res://run/core_map_catalog.gd")

static var _arenas: Dictionary
static var _content: Dictionary
static var _fixed_arenas: Dictionary


static func arenas() -> Dictionary:
	if _arenas.is_empty():
		_arenas = _load_data(ARENAS)
	return _arenas


static func content() -> Dictionary:
	if _content.is_empty():
		_content = _load_data(CONTENT)
	return _content


static func _load_data(path: String) -> Dictionary:
	var result: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return result if result is Dictionary else {}


static func seed_for(seed_value: int, domain: String, identity: String) -> int:
	return ("%d|%s|%s" % [seed_value, domain, identity]).sha256_text().substr(0, 8).hex_to_int()


static func shuffle(rows: Array, seed_value: int, domain: String, identity: String) -> Array:
	var result := rows.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_for(seed_value, domain, identity)
	for i in range(result.size() - 1, 0, -1):
		var other := rng.randi_range(0, i)
		var row: Variant = result[i]
		result[i] = result[other]
		result[other] = row
	return result


static func axial(point: Array) -> Vector2i:
	return Field.offset_to_axial(int(point[0]), int(point[1]))


static func points(rows: Array) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for row: Array in rows:
		result.append(axial(row))
	return result


static func fixed_arenas() -> Dictionary:
	if _fixed_arenas.is_empty():
		_fixed_arenas = _load_data(FIXED_ARENAS)
	return _fixed_arenas


static func is_fixed_map(map_id: String) -> bool:
	return fixed_arenas().has(map_id)


static func special_definition(map_id: String) -> LabMap:
	return load("res://battlefield_lab/definitions/%s.tres" % map_id) as LabMap


static func map_name(map_id: String) -> String:
	return special_definition(map_id).battlefield.display_name if is_fixed_map(map_id) else arenas().maps[map_id].name


static func _offset(at: Vector2i) -> Array:
	var raw := Field.axial_to_offset(at.x, at.y)
	return [raw.x, raw.y]


static func battle_map(map_id: String, spatial: Dictionary = {}) -> Dictionary:
	if not is_fixed_map(map_id):
		return Maps.compose(arenas().maps[map_id], spatial)
	var lab := special_definition(map_id)
	var row: Dictionary = fixed_arenas()[map_id]
	var source: Field = lab.battlefield
	var enemies: Array = lab.presets["默认"]
	return {"name": source.display_name, "description": "%s · %s" % [lab.mechanism.display_name, lab.mechanism.description],
		"players": [_offset(source.default_spawns.DogA), _offset(source.default_spawns.DogB)],
		"enemies": [_offset(enemies[0].hex), _offset(enemies[1].hex)],
		"cover": row.cover, "crates": row.crates, "switches": row.get("switches", []),
		"raised": row.get("raised", []), "ramps": row.get("ramps", [])}


static func field(map_id: String, spatial: Dictionary = {}) -> Field:
	var map := battle_map(map_id, spatial)
	if is_fixed_map(map_id):
		var result := special_definition(map_id).battlefield.duplicate(true) as Field
		for at: Vector2i in points(map.cover):
			result.terrain_placements[at] = "cover"
		for crate: Array in map.crates:
			result.object_placements.append(axial(crate))
		for gate: Dictionary in map.switches:
			result.objective_cells.append(axial(gate.at))
		return result
	var result := Layouts.get_layout(map.reference) as Field
	result.battlefield_id = map_id
	result.display_name = map.name
	result.layout_mode = Field.LayoutMode.OFFSET_RECT_ODD_R
	result.layout_version = 2
	result.cell_coordinates.clear()
	result.width = int(map.size[0])
	result.height = int(map.size[1])
	result.terrain_placements.clear()
	result.object_placements.clear()
	result.mechanisms.clear()
	result.objective_cells.clear()
	for cell: Vector2i in points(map.walls):
		result.terrain_placements[cell] = "wall"
	for cell: Vector2i in points(map.cover):
		result.terrain_placements[cell] = "cover"
	for crate: Array in map.crates:
		result.object_placements.append(axial(crate))
	if map.has("gate"):
		result.mechanisms.append({"id": map.gate.id, "kind": "gate", "plate": axial(map.gate.plate),
			"targets": points(map.gate.targets)})
	var has_tide: bool = not spatial.is_empty() and Maps.data().maps[map_id].has("bridge")
	var cycles: Array = [] if has_tide else map.get("cycles", [])
	for slot in cycles.size():
		result.mechanisms.append({"id": "cycle_%d" % slot, "kind": "cycle", "cells": points(cycles[slot]), "phase": slot})
	if map.has("rescue"):
		result.objective_cells.assign(points([map.rescue, map.exit]))
	Maps.shape(result, spatial)
	return result


static func encounter(id: String) -> Dictionary:
	if is_fixed_map(id):
		var fixed: Dictionary = fixed_arenas()[id]
		return {"id": id, "map": id, "kind": fixed.kind, "chapter": int(fixed.chapter),
			"enemies": fixed.enemies.duplicate(), "boss_key": fixed.get("boss_key", id)}
	var row: Array = arenas().encounters.get(id, [])
	if row.is_empty():
		return Ecology.encounter(id)
	return {"id": id, "map": row[0], "kind": row[1], "enemies": row[2].duplicate()}


static func enemy_spec(id: String) -> Array:
	if arenas().enemies.has(id):
		return arenas().enemies[id]
	var row := Ecology.enemy(id)
	return [row.name, int(row.hp), int(row.attack), int(row.speed), int(row.move), int(row.reach),
		row.get("op", "basic"), int(row.get("threat", 0))]


static func crate_sources(map_id: String, grid: Node) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var map := battle_map(map_id)
	for row: Array in map.crates:
		var origin := axial(row)
		if grid.get_object_at(grid.crate_location(origin) if grid.has_method("crate_location") else origin) != null:
			continue
		result.append({"id": "crate_%s_%d_%d" % [map_id, row[0], row[1]],
			"label": "%s木箱" % map.name,
			"condition": "击破木箱（%d, %d）" % [row[0], row[1]],
			"item": "" if row[2] == "echoes" else row[2], "amount": int(row[3]),
			"kind": "echoes" if row[2] == "echoes" else "item"})
	return result


static func validate() -> String:
	var data := arenas()
	var definitions := content()
	if not data.has_all(["maps", "enemies", "chapters", "encounters"]) or not definitions.has_all(
			["relics", "events", "merchants", "shop", "recruits", "memory", "rewards"]):
		return "核心 Demo 内容配置无法读取。"
	for id: String in data.maps:
		var map: Dictionary = data.maps[id]
		if not Layouts.LAYOUTS.has(map.reference):
			return "缺少参考地图 " + map.reference
		var board := field(id)
		var spawns := points(map.players + map.enemies)
		for at: Vector2i in spawns + board.object_placements:
			if not board.valid_cells().has(at) or board.terrain_placements.get(at) == "wall" or spawns.count(at) > 1:
				return "战场坐标无效 " + id
			if spawns.has(at) and board.object_placements.has(at):
				return "部署与木箱重叠 " + id
	for id: String in data.encounters:
		var row := encounter(id)
		if not data.maps.has(row.map) or not row.enemies.all(func(enemy: String) -> bool: return data.enemies.has(enemy)):
			return "遭遇缺少地图或敌人 " + id
	return _validate_fixed(data.chapters)


static func _validate_fixed(chapters: Array) -> String:
	var maps := {}
	var opponents := {}
	for index in chapters.size():
		var spec: Dictionary = chapters[index]
		for id: String in spec.elites + [spec.fixed_boss]:
			var row := encounter(id)
			if (row.is_empty() or not is_fixed_map(id) or maps.has(id) or int(row.chapter) != index + 1
					or row.kind != ("boss" if id == spec.fixed_boss else "elite") or row.enemies.size() != 1):
				return "专属遭遇未正确绑定章节：" + id
			var enemy: String = row.enemies[0]
			if opponents.has(enemy) or (not arenas().enemies.has(enemy) and Ecology.enemy(enemy).is_empty()):
				return "专属敌人未定义或重复：" + enemy
			opponents[enemy] = true
			maps[id] = true
			var lab := special_definition(id)
			if lab == null or not lab.validate().is_empty():
				return "专属战场实验室资源无效：" + id
			var map := battle_map(id)
			var board := field(id)
			var walkable := board.valid_cells()
			var spawns := points(map.players + map.enemies)
			var placements := spawns + board.object_placements + board.objective_cells
			for at: Vector2i in placements + points(map.cover + map.raised + map.ramps):
				if not walkable.has(at) or board.terrain_placements.get(at) == "wall" or placements.count(at) > 1:
					return "专属战场部署或设施无效：" + id
			for at: Vector2i in board.object_placements:
				walkable.erase(at)
			var distances := preload("res://battlefields/battlefield_layout_validator.gd").distances(walkable, spawns[0])
			if distances.size() != walkable.size():
				return "专属战场被设施分隔：" + id
	return "" if maps.size() == fixed_arenas().size() else "存在未接入路线的专属战场。"

extends RefCounted

const Data = preload("res://battlefields/battlefield_data.gd")
const DIRECTIONS: Array[Vector2i] = [Vector2i(1,0),Vector2i(1,-1),Vector2i(0,-1),Vector2i(-1,0),Vector2i(-1,1),Vector2i(0,1)]
const TERRAINS: Array[String] = ["floor", "wall", "cover", "spikes"]
const ARCHETYPES: Array[String] = ["open", "divided", "corridor", "ruins", "hazard", "objective"]


static func validate(map: Resource, players: Array = [], enemies: Array = []) -> String:
	if map == null or map.battlefield_id.is_empty() or map.layout_version not in [1, 2] or map.generator_version not in [1, 2]: return "地图身份或版本无效。"
	if map.layout_mode != 1 or map.map_archetype not in ARCHETYPES or map.map_seed < 0: return "地图坐标模式、原型或Seed无效。"
	if map.width < 6 or map.width > (19 if map.layout_version == 2 else 15) or map.height < 5 or map.height > (15 if map.layout_version == 2 else 10) or map.player_zone_end < 0 or map.enemy_zone_start <= map.player_zone_end or map.enemy_zone_start >= map.width: return "地图尺寸或部署区域无效。"
	var cells: Dictionary = map.valid_cells()
	if cells.size() > 160 or map.cell_coordinates.is_empty() or cells.size() != map.cell_coordinates.size(): return "地图缺少显式坐标或有重复坐标。"
	for hex: Vector2i in cells:
		var offset := Data.axial_to_offset(hex.x,hex.y)
		if offset.x < 0 or offset.x >= map.width or offset.y < 0 or offset.y >= map.height: return "地图格超出边界。"
	for hex: Variant in map.terrain_placements:
		if not hex is Vector2i or not cells.has(hex) or map.terrain_placements[hex] not in TERRAINS: return "地图地形无效。"
	var used: Dictionary = {}
	for hex: Vector2i in map.object_placements:
		if used.has(hex) or not cells.has(hex) or map.terrain_placements.get(hex,"floor") in ["wall","spikes"]: return "物件位置重复或与地形冲突。"
		used[hex] = true
	var walkable: Dictionary = {}
	var safe_player: int = 0
	var safe_enemy: int = 0
	for hex: Vector2i in cells:
		if map.terrain_placements.get(hex,"floor") == "wall" or used.has(hex): continue
		walkable[hex] = true
		if map.terrain_placements.get(hex,"floor") != "spikes":
			safe_player += int(map.deployment_zone(hex) == 0)
			safe_enemy += int(map.deployment_zone(hex) == 2)
	if safe_player < 4 or safe_enemy < 5: return "地图安全部署容量不足。"
	var mechanisms := preload("res://battlefields/battlefield_mechanisms.gd")
	var mechanism_error: String = mechanisms.validate(map, walkable)
	if not mechanism_error.is_empty(): return mechanism_error
	if map.layout_version == 1 and not map.mechanisms.is_empty(): return "旧布局不可包含机关。"
	if walkable.is_empty() or distances(walkable,walkable.keys()[0], mechanisms.links(map.mechanisms)).size() != walkable.size(): return "地图存在非设计允许的孤立可行走区。"
	if map.default_spawns.size() != 2 or not map.default_spawns.has("DogA") or not map.default_spawns.has("DogB"): return "地图玩家锚点不完整。"
	var anchors: Array = []
	for key: String in ["DogA","DogB"]:
		var hex: Variant = map.default_spawns[key]
		if not hex is Vector2i or not walkable.has(hex) or anchors.has(hex) or map.deployment_zone(hex) != 0 or map.terrain_placements.get(hex,"floor") == "spikes": return "地图玩家锚点非法。"
		anchors.append(hex)
	if map.spawn_slots.size() != 5: return "地图敌方职责区域不完整。"
	for role: Variant in map.spawn_slots:
		if not role is int or role < 0 or role > 4 or not map.spawn_slots[role] is Array or map.spawn_slots[role].is_empty(): return "地图敌方职责槽无效。"
		var seen: Dictionary = {}
		for hex: Variant in map.spawn_slots[role]:
			if not hex is Vector2i or not walkable.has(hex) or seen.has(hex) or map.deployment_zone(hex) != 2 or map.terrain_placements.get(hex,"floor") == "spikes": return "地图敌方职责格非法。"
			seen[hex] = true
	var objective_seen: Dictionary = {}
	for hex: Vector2i in map.objective_cells:
		if not walkable.has(hex) or objective_seen.has(hex) or map.terrain_placements.get(hex,"floor") == "spikes" or _neighbors(walkable,hex) < 2: return "地图目标不可达或操作空间不足。"
		objective_seen[hex] = true
	used.clear()
	for group: Array in [players,enemies]:
		for hex: Variant in group:
			if not hex is Vector2i or not walkable.has(hex) or used.has(hex) or map.terrain_placements.get(hex,"floor") == "spikes": return "实际部署重叠、越界或位于危险/阻挡格。"
			used[hex] = true
	for hex: Variant in players:
		if map.deployment_zone(hex) != 0 or _neighbors(walkable,hex,used) < 1: return "玩家部署区错误或出生后没有出口。"
	for hex: Variant in enemies:
		if map.deployment_zone(hex) != 2 or _neighbors(walkable,hex,used) < 1: return "敌方部署区错误或出生后没有出口。"
	return ""


static func distances(walkable: Dictionary, start: Vector2i, links: Dictionary = {}) -> Dictionary:
	var result: Dictionary = {start:0}
	var frontier: Array[Vector2i] = [start]
	var cursor: int = 0
	while cursor < frontier.size():
		var current: Vector2i = frontier[cursor]
		cursor += 1
		var neighbors: Array[Vector2i] = []
		for direction: Vector2i in DIRECTIONS: neighbors.append(current + direction)
		if links.has(current): neighbors.append(links[current])
		for next: Vector2i in neighbors:
			if walkable.has(next) and not result.has(next):
				result[next] = int(result[current])+1
				frontier.append(next)
	return result


static func _neighbors(walkable: Dictionary, hex: Vector2i, occupied: Dictionary = {}) -> int:
	var count: int = 0
	for direction: Vector2i in DIRECTIONS: count += int(walkable.has(hex+direction) and not occupied.has(hex+direction))
	return count

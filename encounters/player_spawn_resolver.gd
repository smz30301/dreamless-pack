extends RefCounted

const EnemyResolver = preload("res://encounters/formation_spawn_resolver.gd")
const Maps = preload("res://battlefields/battlefield_manager.gd")


static func resolve(map: Resource, encounter: Resource, count: int) -> Dictionary:
	var result := {"error": "", "positions": [], "enemy_positions": []}
	if map == null or encounter == null or count < 1 or count > 4:
		result.error = "玩家部署必须使用有效战场、遭遇和一至四名成员。"
		return result
	var anchors: Array[Vector2i] = []
	for key: String in ["DogA", "DogB"]:
		if map.default_spawns.has(key): anchors.append(map.default_spawns[key])
	if anchors.is_empty():
		result.error = "战场缺少玩家部署锚点。"
		return result
	var enemies := EnemyResolver.resolve(map, encounter, anchors)
	if not enemies.error.is_empty():
		result.error = enemies.error
		return result
	var reserved: Dictionary = {}
	for hex: Vector2i in enemies.positions: reserved[hex] = true
	var candidates: Array[Vector2i] = []
	for hex: Vector2i in map.valid_cells():
		if reserved.has(hex) or map.object_placements.has(hex) or map.terrain_placements.get(hex, "floor") == "wall": continue
		if map.layout_mode != 0 and map.deployment_zone(hex) != 0: continue
		candidates.append(hex)
	for index: int in count:
		var available: Array[Vector2i] = []
		for hex: Vector2i in candidates:
			if not result.positions.has(hex): available.append(hex)
		available.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var score_a := _score(map, a, anchors, result.positions)
			var score_b := _score(map, b, anchors, result.positions)
			if score_a != score_b: return score_a < score_b
			return a.y < b.y if a.y != b.y else a.x < b.x)
		if available.is_empty():
			result.error = "玩家部署区没有足够的合法出生格（需要 %d 名成员）。" % count
			result.positions.clear()
			return result
		var chosen: Vector2i = available[0]
		if index < anchors.size() and available.has(anchors[index]) and map.terrain_placements.get(anchors[index], "floor") != "spikes": chosen = anchors[index]
		result.positions.append(chosen)
	var actual_enemies := EnemyResolver.resolve(map, encounter, result.positions)
	if not actual_enemies.error.is_empty() or actual_enemies.positions != enemies.positions:
		result.error = "玩家部署无法保持原敌方阵型。"
		result.positions.clear()
		return result
	var all_spawns: Array = result.positions.duplicate()
	all_spawns.append_array(enemies.positions)
	result.error = Maps.validate_map(map, all_spawns)
	result.enemy_positions = enemies.positions.duplicate()
	return result


static func _score(map: Resource, hex: Vector2i, anchors: Array, players: Array) -> int:
	var score: int = 10000 if map.terrain_placements.get(hex, "floor") == "spikes" else 0
	for anchor: Vector2i in anchors: score += _distance(hex, anchor) * 10
	for player: Vector2i in players: score += _distance(hex, player)
	return score


static func _distance(a: Vector2i, b: Vector2i) -> int:
	var delta := a - b
	return maxi(absi(delta.x), maxi(absi(delta.y), absi(delta.x + delta.y)))

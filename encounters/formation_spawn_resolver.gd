extends RefCounted
const Formation = preload("res://encounters/formation_data.gd")
const Catalog = preload("res://enemy/enemy_catalog.gd")

static func resolve(map: Resource, encounter: Resource, players: Array) -> Dictionary:
	var result := {"error": "", "positions": [], "roles": [], "fallbacks": [], "spawn_fallback_count": 0, "hazard_spawn_avoided": 0, "neutral_zone_enemy_spawns": 0, "duplicate_spawn_attempts": 0, "formation_id": encounter.formation_id, "battlefield_layout_mode": map.layout_mode, "enemy_spawn_zone_count": {}, "enemy_spawn_role_count": {}}
	var reserved := {}
	for hex: Vector2i in players: reserved[hex] = true
	var valid: Dictionary = map.valid_cells()
	for entry: Resource in encounter.enemy_spawns:
		if entry == null or not Catalog.TYPES.has(entry.enemy_type):
			result.error = "未知敌人职业。"
			return result
		var role: int = entry.spawn_role if entry.spawn_role >= 0 else Catalog.TYPES[entry.enemy_type].preferred_spawn_role
		if role < 0 or role > 4: role = 0
		var candidates: Array = []
		if map.layout_mode == 0:
			candidates.append(entry.spawn_coordinate)
		else:
			var slots: Array = map.spawn_slots.get(role, [])
			var order: Array = Formation.slot_order(encounter.formation_id, role).duplicate()
			if entry.slot_priority >= 0:
				order.erase(entry.slot_priority)
				order.push_front(entry.slot_priority)
			for index: int in order:
				if index < slots.size(): candidates.append(slots[index])
			# 优先同侧邻近格，再相邻职责槽位，最后按行列扫描敌方区域。
			var neighbors: Array = []
			for slot: Vector2i in candidates:
				for direction: Vector2i in [Vector2i(1,0),Vector2i(1,-1),Vector2i(0,-1),Vector2i(-1,0),Vector2i(-1,1),Vector2i(0,1)]:
					var hex := slot + direction
					if valid.has(hex) and map.deployment_zone(hex) == 2 and not neighbors.has(hex): neighbors.append(hex)
			candidates.append_array(neighbors)
			for other: int in [maxi(0, role - 1), mini(4, role + 1)]: candidates.append_array(map.spawn_slots.get(other, []))
			for hex: Vector2i in valid:
				if map.deployment_zone(hex) == 2 or (encounter.allow_center_fallback and map.deployment_zone(hex) == 1): candidates.append(hex)
		var found := false
		var obstruction := false
		var visited := {}
		for index in candidates.size():
			var hex: Vector2i = candidates[index]
			if visited.has(hex): continue
			visited[hex] = true
			if reserved.has(hex): continue
			if not valid.has(hex) or map.object_placements.has(hex) or map.terrain_placements.get(hex, "floor") == "wall":
				obstruction = true
				continue
			if map.layout_mode != 0 and map.deployment_zone(hex) != 2 and not (encounter.allow_center_fallback and map.deployment_zone(hex) == 1): continue
			if not entry.allow_hazard_spawn and map.terrain_placements.get(hex, "floor") == "spikes":
				obstruction = true
				result.hazard_spawn_avoided += 1
				continue
			reserved[hex] = true
			result.positions.append(hex)
			result.roles.append(role)
			var fallback: bool = obstruction or (map.layout_mode != 0 and not map.spawn_slots.get(role, []).has(hex))
			result.fallbacks.append(fallback)
			result.spawn_fallback_count += int(fallback)
			var zone: int = map.deployment_zone(hex)
			result.enemy_spawn_zone_count[zone] = int(result.enemy_spawn_zone_count.get(zone, 0)) + 1
			result.enemy_spawn_role_count[role] = int(result.enemy_spawn_role_count.get(role, 0)) + 1
			result.neutral_zone_enemy_spawns += int(zone == 1)
			found = true
			break
		if not found:
			result.error = "敌方部署区没有足够的合法出生格；保留当前战斗。"
			return result
	return result

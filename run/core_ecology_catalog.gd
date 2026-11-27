extends RefCounted

const PATH := "res://data/core_ecology/ecology.json"
static var _data: Dictionary


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_data = parsed
	return _data


static func enemy(id: String) -> Dictionary:
	return data().get("enemies", {}).get(id, data().get("summons", {}).get(id, {}))


static func encounter(id: String) -> Dictionary:
	var row: Dictionary = data().get("encounters", {}).get(id, {})
	if row.is_empty():
		return {}
	var result := row.duplicate(true)
	result.id = id
	return result


static func validate(old: Dictionary) -> String:
	var config := data()
	if config.get("version") != 1 or not config.has_all(["enemies", "encounters", "relations", "maps", "budgets", "summons"]):
		return "P4 敌人生态配置无法读取。"
	if config.enemies.size() != 40 or config.relations.size() != 12 or config.maps.size() != 8:
		return "P4 敌人、组合或地图配置数量错误。"
	var operations := {}
	var assigned := {}
	for id: String in config.enemies:
		var unit: Dictionary = config.enemies[id]
		if operations.has(unit.op) or not unit.has_all(["name", "role", "theme", "intent", "behavior", "counter", "reward"]):
			return "P4 敌人机制或图鉴字段无效：" + id
		operations[unit.op] = true
		var role := String(unit.role)
		var hp := int(unit.hp)
		if role == "精英":
			if hp not in range(75, 101): return "P4 精英生命尺度无效：" + id
		elif role == "坦克":
			if hp not in range(65, 91): return "P4 坦克生命尺度无效：" + id
		elif hp not in range(25, 86):
			return "P4 普通敌人生命尺度无效：" + id
		if int(unit.attack) not in range(6, 19) or int(unit.power) not in range(8, 21):
			return "P4 敌人攻击或招式强度无效：" + id
	for id: String in config.encounters:
		var row: Dictionary = config.encounters[id]
		if not old.maps.has(row.map) or row.enemies.size() > old.maps[row.map].enemies.size():
			return "P4 遭遇超出战场部署：" + id
		for member: String in row.enemies:
			if not config.enemies.has(member) and not old.enemies.has(member):
				return "P4 遭遇含未知角色：" + id
			assigned[member] = true
		if id not in config.maps[row.map].pools[row.kind]:
			return "P4 地图池遗漏遭遇：" + id
		if not row.link.is_empty():
			var link: Dictionary = config.relations.get(row.link, {})
			if link.get("leader") != row.enemies[0] or link.get("partner") != row.enemies[1]:
				return "P4 协同关系不匹配：" + id
	if not config.enemies.keys().all(func(id: String) -> bool: return assigned.has(id)):
		return "存在缺少正式遭遇的新敌人。"
	return ""


static func choose(seed_value: int, node: Dictionary, base: String, arenas: Dictionary, used: Array) -> String:
	var old: Array = arenas.encounters.get(base, [])
	if old.is_empty():
		return base
	var config := data()
	if not config.maps.has(old[0]):
		return base
	var pool: Array = config.maps[old[0]].pools[old[1]]
	if pool.is_empty():
		return base
	var slot: int = int(node.get("slot", -1))
	if slot < 0:
		var layer: int = int(node.layer)
		slot = {0: 0, 1: 1, 4: 2, 6: 3}.get(layer, 0)
	var chapter := int(str(node.id).get_slice("-", 0))
	var budgets: Array = config.budgets.get(str(chapter), config.budgets["2"])
	var budget: int = int(budgets[mini(slot, budgets.size() - 1)])
	var blocked := {}
	for value: Variant in used:
		blocked[str(value)] = true
	var key := "%d|p4-encounter|%s|%s" % [seed_value, node.id, base]
	var roll := key.sha256_text().substr(0, 8).hex_to_int()
	var archived_rate: int = int(config.boss_baseline_chance if old[1] == "boss" else config.baseline_chance)
	if roll % 100 < archived_rate and not blocked.has(base):
		return base
	var half := 0 if slot <= 0 else 1
	var rows := _eligible(config, pool, chapter, budget, blocked, half)
	if rows.is_empty():
		rows = _eligible(config, pool, chapter, budget, blocked, -1)
	if rows.is_empty():
		rows = _eligible(config, pool, chapter, -1, blocked, -1)
	if rows.is_empty():
		rows = _eligible(config, pool, -1, budget, blocked, -1)
	if rows.is_empty():
		rows = _eligible(config, pool, -1, -1, blocked, -1)
	if rows.is_empty():
		return base
	rows.sort()
	var weight := 0
	for id: String in rows:
		weight += maxi(1, int(config.encounters[id].weight))
	var choice := int((key + "|formation").sha256_text().substr(0, 8).hex_to_int() % weight)
	for id: String in rows:
		choice -= maxi(1, int(config.encounters[id].weight))
		if choice < 0:
			return id
	return rows[rows.size() - 1]


static func _eligible(config: Dictionary, pool: Array, chapter: int, budget: int, blocked: Dictionary,
		half: int) -> Array:
	var result: Array = []
	for id: String in pool:
		if blocked.has(id) or not config.encounters.has(id):
			continue
		var row: Dictionary = config.encounters[id]
		if chapter >= 0 and int(row.get("chapter", 0)) != chapter:
			continue
		if budget >= 0 and int(row.level) > budget:
			continue
		if half >= 0 and int(row.get("half", half)) != half:
			continue
		result.append(id)
	return result


static func populate(demo: Dictionary, seed_value: int, arenas: Dictionary) -> void:
	demo.p4 = {"version": 1}
	for graph: Dictionary in demo.routes.values():
		var spec: Dictionary = arenas.chapters[int(graph.chapter) - 1]
		var base_pool: Array = spec.first.duplicate()
		for lane: Array in spec.paths:
			base_pool.append_array(lane)
		var paths: Array = graph.get("paths", [])
		var members := {}
		for index in paths.size():
			for id: String in paths[index]:
				if not members.has(id):
					members[id] = []
				members[id].append(index)
		var path_used: Array = []
		var path_maps: Array = []
		for index in paths.size():
			path_used.append({})
			path_maps.append({})
		var loose_used: Array = []
		for column: Array in graph.columns:
			for id: String in column:
				var node: Dictionary = graph.nodes[id]
				if node.kind not in ["battle", "elite", "boss"] or not arenas.encounters.has(node.content):
					continue
				if not node.has("slot"):
					if node.kind == "elite":
						node.slot = 2
					elif node.kind == "boss":
						node.slot = 3
					else:
						node.slot = 0 if int(node.layer) < int(graph.floors) / 2 else 1
				node.p4_base = node.content
				var lanes: Array = members.get(id, [])
				if node.kind == "battle":
					node.p4_base = _diverse_base(seed_value, node, node.content, base_pool, arenas, lanes, path_maps)
				var blocked := {}
				for index: int in lanes:
					for value: Variant in path_used[index]:
						blocked[value] = true
				if paths.is_empty():
					for value: Variant in loose_used:
						blocked[value] = true
				node.content = choose(seed_value, node, node.p4_base, arenas, blocked.keys())
				var base_row: Array = arenas.encounters.get(node.p4_base, [])
				for index: int in lanes:
					path_used[index][node.content] = true
					if node.kind == "battle" and not base_row.is_empty():
						path_maps[index][base_row[0]] = true
				if paths.is_empty():
					loose_used.append(node.content)


static func _diverse_base(seed_value: int, node: Dictionary, base: String, base_pool: Array,
		arenas: Dictionary, lanes: Array, path_maps: Array) -> String:
	var old: Array = arenas.encounters.get(base, [])
	if old.is_empty():
		return base
	var blocked_maps := {}
	for index: int in lanes:
		for map_id: String in path_maps[index]:
			blocked_maps[map_id] = true
	if not blocked_maps.has(old[0]):
		return base
	var candidates: Array = []
	for id: String in base_pool:
		var row: Array = arenas.encounters.get(id, [])
		if row.is_empty() or row[1] != "normal" or blocked_maps.has(row[0]):
			continue
		candidates.append(id)
	if candidates.is_empty():
		return base
	candidates.sort()
	var key := "%d|p4-map|%s|%s" % [seed_value, node.id, base]
	return candidates[int(key.sha256_text().substr(0, 8).hex_to_int()) % candidates.size()]

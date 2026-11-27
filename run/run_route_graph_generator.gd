extends RefCounted

const Graph = preload("res://run/run_route_graph_data.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Seeds = preload("res://run/run_seed.gd")
const Encounter = preload("res://encounters/encounter_data.gd")
const Encounters = preload("res://encounters/encounter_manager.gd")
const EnemyCatalog = preload("res://enemy/enemy_catalog.gd")
const Formation = preload("res://encounters/formation_data.gd")
const Profile = preload("res://run/run_route_profile.gd")
const ChapterConfig = preload("res://run/chapter_config.gd")


static func generate(run_seed: int, candidate_pool: Array = Encounters.ENCOUNTERS, profile: int = Profile.ROUTE_PROFILE_V1,
		chapter: int = 1, previous_layouts: Array = [], integrated: bool = false, previous_events: Array[String] = []) -> Graph:
	var graph := Graph.new()
	graph.run_seed = run_seed
	graph.route_profile = profile
	if not Profile.is_valid(profile):
		graph.validation_error = "路线配置版本无效。"
		return graph
	var definitions: Dictionary = {}
	for value: Variant in candidate_pool:
		if not value is Encounter or value.encounter_id.is_empty() or value.display_name.is_empty():
			graph.validation_error = "路线候选包含无效遭遇定义。"
			return graph
		var definition: Encounter = value as Encounter
		if definition.enemy_spawns.is_empty() or not Formation.NAMES.has(definition.formation_id):
			graph.validation_error = "路线遭遇缺少敌人或有效阵型：" + definition.encounter_id
			return graph
		for spawn: Resource in definition.enemy_spawns:
			if spawn == null or not EnemyCatalog.TYPES.has(spawn.enemy_type):
				graph.validation_error = "路线遭遇包含未知敌人：" + definition.encounter_id
				return graph
		definitions[definition.encounter_id] = definition
	if definitions.is_empty():
		graph.validation_error = "路线没有可用遭遇。"
		return graph
	if profile == Profile.ROUTE_PROFILE_CAMPAIGN_V4:
		return _generate_campaign(run_seed, definitions, chapter, previous_layouts, integrated, previous_events)
	if profile == Profile.ROUTE_PROFILE_DUNGEON_V3:
		return _generate_dungeon(run_seed, definitions)
	var rng := RandomNumberGenerator.new()
	rng.seed = Seeds.route_graph_seed(run_seed)
	var ids: Array[String] = []
	ids.assign(definitions.keys())
	ids.sort()
	var first_pool := _difficulty_pool(ids, definitions, 1, 1)
	var fallback_pool := _difficulty_pool(ids, definitions, 2, 2)
	var choices: Array = []
	if first_pool.size() >= 2:
		choices.append(first_pool.duplicate())
		choices.append(first_pool.duplicate())
	elif first_pool.size() == 1:
		choices.append(first_pool.duplicate())
		choices.append(fallback_pool.duplicate() if not fallback_pool.is_empty() else first_pool.duplicate())
	else:
		choices.append(fallback_pool.duplicate())
		choices.append(fallback_pool.duplicate())
	var battle_pools: Array = [
		first_pool + fallback_pool if first_pool.size() < 2 else first_pool,
		_difficulty_pool(ids, definitions, 1, 2),
		_difficulty_pool(ids, definitions, 2, 3),
		_difficulty_pool(ids, definitions, 3, 4),
	]
	for battle_index: int in range(1, 4):
		for _lane: int in 2:
			choices.append(battle_pools[battle_index].duplicate())
	var order: Array[int] = []
	for slot: int in choices.size():
		if choices[slot].is_empty():
			graph.validation_error = "第 %d 战没有符合难度范围的遭遇。" % [(slot >> 1) + 1]
			return graph
		_shuffle(choices[slot], rng)
		order.append(slot)
	order.sort_custom(func(a: int, b: int) -> bool:
		return choices[a].size() < choices[b].size() if choices[a].size() != choices[b].size() else a < b)
	var assignment: Array[String] = []
	assignment.resize(8)
	var claimed: Dictionary = {}
	for slot: int in order:
		_assign_unique(slot, choices, claimed, assignment, {})
	var unique_assignment_possible := claimed.size() == assignment.size()
	# 增广匹配穷尽唯一分配后，才给无匹配槽复用候选；不会因先抽走稀缺遭遇而误判不足。
	for slot: int in assignment.size():
		if not assignment[slot].is_empty():
			continue
		var other_slot := slot + 1 if slot % 2 == 0 else slot - 1
		for id: String in choices[slot]:
			if id != assignment[other_slot]:
				assignment[slot] = id
				break
		if assignment[slot].is_empty():
			assignment[slot] = choices[slot][0]
	for battle_index: int in 4:
		if rng.randi_range(0, 1) == 1:
			var first := battle_index * 2
			var previous := assignment[first]
			assignment[first] = assignment[first + 1]
			assignment[first + 1] = previous
	var counts: Dictionary = {}
	for id: String in assignment:
		counts[id] = int(counts.get(id, 0)) + 1
	var repeats: Array[String] = []
	for id: String in counts:
		if counts[id] > 1:
			repeats.append(id)
	repeats.sort()
	var pool_counts: Array[int] = []
	for pool: Array in battle_pools:
		pool_counts.append(pool.size())
	graph.diagnostics = {
		"candidate_count": definitions.size(), "unique_assignment_possible": unique_assignment_possible,
		"repeat_count": assignment.size() - counts.size(), "repeated_encounter_ids": repeats,
		"battle_layer_pool_counts": pool_counts, "assignment_order": assignment.duplicate(),
		"battle1_fallback_used": definitions[assignment[0]].difficulty == 2 or definitions[assignment[1]].difficulty == 2,
	}
	var utility_pairs: Array = Profile.utility_pairs(profile)
	for pair: Array in utility_pairs:
		_shuffle(pair, rng)
	for layer: int in 7:
		var layer_ids: Array[String] = []
		for lane: int in 2:
			var node := RouteNode.new()
			node.node_id = "L%d_N%d" % [layer, lane]
			node.layer_index = layer
			node.lane_index = lane
			if layer % 2 == 0:
				var definition: Encounter = definitions[assignment[(layer >> 1) * 2 + lane]] as Encounter
				node.node_type = RouteNode.NodeType.BATTLE
				node.payload_id = definition.encounter_id
				node.display_name = definition.display_name
				node.preview_data = _battle_preview(definition)
			else:
				node.node_type = utility_pairs[layer >> 1][lane]
				node.payload_id = ["", "REST", "CARD_REWARD", "TRAIT_REWARD", "RECRUIT"][node.node_type]
				node.display_name = ["", "休息", "卡牌奖励", "特质奖励", "招募新成员"][node.node_type]
				node.preview_data = {"node_type": node.node_type, "description": "恢复节点" if node.node_type == RouteNode.NodeType.REST else node.display_name}
			graph.nodes[node.node_id] = node
			layer_ids.append(node.node_id)
		graph.layers.append(layer_ids)
	for layer: int in 6:
		for id: String in graph.layers[layer]:
			graph.get_node(id).next_node_ids.assign(graph.layers[layer + 1])
	graph.validation_error = graph.validate()
	return graph


static func _generate_dungeon(run_seed: int, definitions: Dictionary) -> Graph:
	var graph := Graph.new()
	graph.run_seed = run_seed
	graph.route_profile = Profile.ROUTE_PROFILE_DUNGEON_V3
	var floors := Profile.dungeon_floors()
	var rng := RandomNumberGenerator.new()
	rng.seed = Seeds.route_graph_seed(run_seed)
	var ids: Array[String] = []
	ids.assign(definitions.keys())
	ids.sort()
	var battle_floors: Array[int] = [0, 2, 4, 7]
	var names := {RouteNode.NodeType.REST: "营地", RouteNode.NodeType.RECRUIT: "招募", RouteNode.NodeType.EVENT: "事件", RouteNode.NodeType.SHOP: "商店", RouteNode.NodeType.CARD_REWARD: "卡牌奖励", RouteNode.NodeType.TRAIT_REWARD: "特质奖励"}
	var descriptions := {RouteNode.NodeType.REST: "可以治疗伤势、稳定精神或收集补给。", RouteNode.NodeType.RECRUIT: "可能有新的普通小狗加入队伍。", RouteNode.NodeType.EVENT: "这里会发生特殊遭遇，需要作出选择。", RouteNode.NodeType.SHOP: "可以使用本局货币购买补给。", RouteNode.NodeType.CARD_REWARD: "获得共享牌库卡牌奖励。", RouteNode.NodeType.TRAIT_REWARD: "可以为队伍成员选择特质奖励。"}
	for floor_index: int in 8:
		var layer: Array[String] = []
		var pool: Array[String] = []
		if battle_floors.has(floor_index):
			var battle_index := battle_floors.find(floor_index)
			pool = _difficulty_pool(ids, definitions, [1, 1, 2, 3][battle_index], [1, 2, 3, 4][battle_index])
			if pool.is_empty():
				graph.validation_error = "地下城第 %d 战缺少合法遭遇。" % (battle_index + 1)
				return graph
			_shuffle(pool, rng)
		for lane: int in 3:
			var node := RouteNode.new()
			node.dungeon_node = true
			node.node_id = "L%d_N%d" % [floor_index, lane]
			node.layer_index = floor_index
			node.lane_index = lane
			node.node_type = floors[floor_index][lane]
			node.room_seed = Seeds.dungeon_room_seed(run_seed, node.node_id)
			if node.node_type == RouteNode.NodeType.BATTLE:
				var encounter: Encounter = definitions[pool[lane % pool.size()]]
				node.payload_id = encounter.encounter_id
				node.display_name = encounter.display_name
				node.preview_data = _battle_preview(encounter)
			else:
				node.payload_id = "DUNGEON_" + node.node_id
				node.display_name = names[node.node_type]
				node.preview_data = {"description": descriptions[node.node_type]}
			graph.nodes[node.node_id] = node
			layer.append(node.node_id)
		graph.layers.append(layer)
	graph.start_node = {"node_id": "START", "floor_index": -1, "room_type": "START", "incoming_node_ids": [], "outgoing_node_ids": graph.layers[0].duplicate()}
	graph.end_node = {"node_id": "END", "floor_index": 8, "room_type": "END", "incoming_node_ids": graph.layers[7].duplicate(), "outgoing_node_ids": []}
	for floor_index: int in 8:
		for lane: int in 3:
			var node := graph.get_node(graph.layers[floor_index][lane])
			if floor_index == 0: node.incoming_node_ids.append("START")
			if floor_index == 7:
				node.next_node_ids.append("END")
				continue
			# 两种无交叉模板交替：外侧汇入中路，中路再向两侧分叉。
			var next_lanes: Array = [[0, 1], [1], [1, 2]][lane] if floor_index % 2 == 0 else [[0], [0, 1, 2], [2]][lane]
			for next_lane: int in next_lanes:
				var next_id := "L%d_N%d" % [floor_index + 1, next_lane]
				node.next_node_ids.append(next_id)
				graph.get_node(next_id).incoming_node_ids.append(node.node_id)
	graph.diagnostics = {"topology": "DETERMINISTIC_BRANCH_MERGE_V1", "battle_floors": battle_floors, "candidate_count": definitions.size()}
	graph.validation_error = graph.validate()
	return graph


static func _generate_campaign(run_seed: int, definitions: Dictionary, chapter: int, previous_layouts: Array,
		integrated: bool, previous_events: Array[String]) -> Graph:
	var graph := Graph.new()
	graph.run_seed = run_seed
	graph.route_profile = Profile.ROUTE_PROFILE_CAMPAIGN_V4
	if not ChapterConfig.valid_chapter(chapter):
		graph.validation_error = "章节编号无效。"
		return graph
	var floors := ChapterConfig.floors(chapter)
	var rng := RandomNumberGenerator.new()
	rng.seed = Seeds.campaign_map_seed(run_seed, chapter)
	graph.diagnostics = {"chapter_index": chapter, "chapter_seed": Seeds.chapter_seed(run_seed, chapter),
		"map_seed": rng.seed, "topology": "CAMPAIGN_BRANCH_MERGE_V4", "candidate_count": definitions.size()}
	for floor_index: int in floors.size():
		var layer: Array[String] = []
		for lane: int in floors[floor_index].size():
			var node := RouteNode.new()
			node.dungeon_node = true
			node.node_id = "C%d_L%d_N%d" % [chapter, floor_index, lane]
			node.layer_index = floor_index
			node.lane_index = lane
			node.node_type = floors[floor_index][lane]
			node.room_seed = Seeds.campaign_room_seed(run_seed, chapter, node.node_id)
			if ChapterConfig.is_battle(node.node_type):
				var encounter_rng := RandomNumberGenerator.new()
				encounter_rng.seed = Seeds.campaign_domain_seed("ENCOUNTER", run_seed, chapter, node.node_id)
				var pool: Array = ChapterConfig.ENCOUNTER_POOLS[chapter]
				var id: String = pool[encounter_rng.randi_range(0, pool.size() - 1)]
				if node.node_type == RouteNode.NodeType.ELITE_BATTLE: id = ChapterConfig.ELITE_ENCOUNTERS[chapter]
				if node.node_type == RouteNode.NodeType.BOSS_BATTLE: id = ChapterConfig.BOSS_ENCOUNTERS[chapter]
				if not definitions.has(id):
					graph.validation_error = "章节缺少既有遭遇：" + id
					return graph
				var encounter: Encounter = definitions[id]
				node.payload_id = id
				node.preview_data = _battle_preview(encounter)
				node.preview_data["encounter_seed"] = encounter_rng.seed
				if node.node_type == RouteNode.NodeType.BATTLE:
					var map_seed := Seeds.campaign_domain_seed("BATTLEFIELD", run_seed, chapter, node.node_id)
					node.preview_data["battlefield_id"] = ["rect_compact_arena", "rect_expanded_arena"][map_seed % 2]
					node.preview_data["battlefield_seed"] = map_seed
				node.display_name = encounter.display_name
				if node.node_type != RouteNode.NodeType.BATTLE: node.display_name = ChapterConfig.room_name(node.node_type) + " · " + encounter.display_name
			else:
				node.payload_id = "CAMPAIGN_" + node.node_id
				node.display_name = ChapterConfig.room_name(node.node_type)
				node.preview_data = {"description": "每个房间只能完成一次；队伍与资源在整次冒险内保留。"}
			node.preview_data["chapter_index"] = chapter
			node.preview_data["event_seed"] = Seeds.campaign_domain_seed("EVENT", run_seed, chapter, node.node_id)
			node.preview_data["boss_seed"] = Seeds.campaign_domain_seed("BOSS", run_seed, chapter, node.node_id)
			node.preview_data["reward_seed"] = Seeds.campaign_domain_seed("REWARD", run_seed, chapter, node.node_id)
			graph.nodes[node.node_id] = node
			layer.append(node.node_id)
		graph.layers.append(layer)
	graph.start_node = {"node_id": "START", "floor_index": -1, "room_type": "START", "incoming_node_ids": [], "outgoing_node_ids": graph.layers[0].duplicate()}
	graph.end_node = {"node_id": "END", "floor_index": floors.size(), "room_type": "END", "incoming_node_ids": graph.layers.back().duplicate(), "outgoing_node_ids": []}
	for floor_index: int in floors.size():
		var layer: Array = graph.layers[floor_index]
		for lane: int in layer.size():
			var node := graph.get_node(layer[lane])
			if floor_index == 0: node.incoming_node_ids.append("START")
			if floor_index == floors.size() - 1:
				node.next_node_ids.append("END")
				continue
			var next_layer: Array = graph.layers[floor_index + 1]
			# Normalized adjacent lanes produce sparse, non-crossing branch/merge edges.
			var low := floori(float(lane) * next_layer.size() / layer.size())
			var high := ceili(float(lane + 1) * next_layer.size() / layer.size()) - 1
			for next_lane: int in range(low, high + 1):
				var next_id: String = next_layer[next_lane]
				node.next_node_ids.append(next_id)
				graph.get_node(next_id).incoming_node_ids.append(node.node_id)
	if integrated:
		graph.validation_error = preload("res://content_integration/adventure_routes.gd").configure(graph, chapter, previous_events)
	if graph.validation_error.is_empty():
		graph.validation_error = preload("res://battlefields/battlefield_layout_generator.gd").assign_graph(graph, definitions, previous_layouts)
	if graph.validation_error.is_empty(): graph.validation_error = graph.validate()
	return graph


static func _difficulty_pool(ids: Array[String], definitions: Dictionary, minimum: int, maximum: int) -> Array[String]:
	var selected: Array[String] = []
	for id: String in ids:
		var definition: Encounter = definitions[id] as Encounter
		if definition.difficulty >= minimum and definition.difficulty <= maximum:
			selected.append(id)
	return selected


static func _assign_unique(slot: int, choices: Array, claimed: Dictionary, assignment: Array[String], seen: Dictionary) -> bool:
	for id: String in choices[slot]:
		if seen.has(id):
			continue
		seen[id] = true
		if not claimed.has(id) or _assign_unique(int(claimed[id]), choices, claimed, assignment, seen):
			claimed[id] = slot
			assignment[slot] = id
			return true
	return false


static func _shuffle(values: Array, rng: RandomNumberGenerator) -> void:
	for index: int in range(values.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var value: Variant = values[index]
		values[index] = values[other]
		values[other] = value


static func _battle_preview(definition: Encounter) -> Dictionary:
	var counts: Dictionary = {}
	var types: Array[String] = []
	for spawn: Resource in definition.enemy_spawns:
		if not counts.has(spawn.enemy_type):
			types.append(spawn.enemy_type)
		counts[spawn.enemy_type] = int(counts.get(spawn.enemy_type, 0)) + 1
	var names: Array[String] = []
	var composition: Array[Dictionary] = []
	for id: String in types:
		var enemy_name := String(EnemyCatalog.TYPES[id].display_name)
		names.append(enemy_name)
		composition.append({"enemy_type": id, "display_name": enemy_name, "count": counts[id]})
	return {
		"encounter_id": definition.encounter_id, "display_name": definition.display_name,
		"battlefield_id": definition.battlefield_id, "difficulty": definition.difficulty,
		"enemy_count": definition.enemy_spawns.size(), "enemy_types": types, "enemy_names": names,
		"enemy_type_counts": counts, "enemy_composition": composition,
		"formation_id": definition.formation_id, "formation_name": Formation.NAMES[definition.formation_id],
	}

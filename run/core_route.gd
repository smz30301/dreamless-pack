extends RefCounted

const Catalog = preload("res://run/core_demo_catalog.gd")
const NAMES := {"battle": "普通战斗", "elite": "精英战斗", "event": "事件", "shop": "商店",
	"camp": "营地", "chest": "宝箱", "boss": "首领", "boundary": "撤离点"}
const WEIGHTS := {"battle": 2, "elite": 5, "event": 0, "shop": -5, "camp": -7, "chest": 0, "boss": 0, "boundary": 0}
const SCORE_MIN := -5
const SCORE_MAX := 5
const MAX_PATHS := 512
const PATH_LIMIT := 160
const SUB_BATTLE_CHANCE := 8
const SUB_SHOP_CHANCE := 8
const VERSION := 4
const GRID_WIDTH := 7
const ROOM_FLOORS := 15
const START_COUNT := 6
const CHEST_REWARDS := [8, 10, 12]
const FIXED := {0: "battle", 8: "chest", 14: "camp", 15: "boss", 16: "boundary"}
const NON_CONSECUTIVE := ["elite", "shop", "camp"]
const KINDS := ["battle", "elite", "event", "shop", "camp"]
const ROOM_ODDS := [45, 16, 22, 5, 12]
# Each count occupies three bits. Prefixes can be checked with one integer lookup.
const COUNT_STEP := {"battle": 1, "elite": 8, "event": 64, "shop": 512, "camp": 4096}
const COMPOSITIONS := [
	[5, 1, 5, 1, 2], [5, 1, 5, 2, 1], [5, 2, 4, 1, 2], [5, 2, 4, 2, 1],
	[6, 1, 4, 1, 2], [6, 1, 4, 2, 1], [6, 1, 5, 1, 1],
]
const MAX_SHAPES := 36
const ROOM_SEARCH_LIMIT := 5000
const CHAPTER_EVENT_COUNT := 3
const COMMON_EVENT_COUNT := 2


static var _prefixes: Array


static func generate(seed_value: int, chapter: int, event_definitions: Dictionary = {}) -> Dictionary:
	var chapters: Array = Catalog.arenas().chapters
	var spec: Dictionary = chapters[chapter - 1]
	var section := str(chapter)
	var pool: Array = spec.first.duplicate()
	for options: Array in spec.paths:
		for item: String in options:
			if item not in pool:
				pool.append(item)
	pool = Catalog.shuffle(pool, seed_value, "battle-pool", section)
	var scoped_events := not event_definitions.is_empty()
	var events := _event_pool(seed_value, chapter, chapters.size(), event_definitions) if scoped_events \
		else Catalog.shuffle(spec.events, seed_value, "event-pool", section)
	if events.is_empty():
		push_error("问号事件池不足：第 %d 章需要至少 %d 个专属事件，所有章节共需至少 %d 个通用事件。" % [
			chapter, CHAPTER_EVENT_COUNT, COMMON_EVENT_COUNT * chapters.size()])
		return {}
	if _prefixes.is_empty():
		_prefixes = _allowed_prefixes()
	var layout_rng := RandomNumberGenerator.new()
	layout_rng.seed = Catalog.seed_for(seed_value, "route-layout-v4", section)
	var room_rng := RandomNumberGenerator.new()
	room_rng.seed = Catalog.seed_for(seed_value, "route-rooms-v4", section)
	for attempt in MAX_SHAPES:
		var graph := _build_shape(chapter, spec.name, layout_rng)
		var paths := _paths(graph, PATH_LIMIT)
		if paths.size() < 8 or paths.size() > PATH_LIMIT or not _branching(graph):
			continue
		if _assign_rooms(graph, paths, room_rng):
			_decorate(graph, seed_value, spec, pool, events, paths, scoped_events)
			return graph
	push_error("路线生成失败，Seed %d，第 %d 章。" % [seed_value, chapter])
	return {}


static func _event_pool(seed_value: int, chapter: int, chapter_count: int, definitions: Dictionary) -> Array:
	var common: Array = []
	var exclusive: Array = []
	for id: String in definitions:
		var scope: Variant = definitions[id].get("chapter", -1)
		if scope == 0:
			common.append(id)
		elif scope == chapter:
			exclusive.append(id)
	if common.size() < chapter_count * COMMON_EVENT_COUNT or exclusive.size() < CHAPTER_EVENT_COUNT:
		return []
	common.sort()
	exclusive.sort()
	var start := (chapter - 1) * COMMON_EVENT_COUNT
	# Every chapter uses a different slice of the same deterministic shuffle.
	common = Catalog.shuffle(common, seed_value, "common-events", "run").slice(start, start + COMMON_EVENT_COUNT)
	exclusive = Catalog.shuffle(exclusive, seed_value, "chapter-events", str(chapter)).slice(0, CHAPTER_EVENT_COUNT)
	return Catalog.shuffle(common + exclusive, seed_value, "event-order", str(chapter))


static func _room_depths(nodes: Dictionary, paths: Array, kind: String) -> Dictionary:
	var depths := {}
	# A later room of the same kind always has a strictly greater maximum prefix count.
	for path: Array in paths:
		var depth := 0
		for id: String in path:
			if nodes[id].kind == kind:
				depths[id] = maxi(int(depths.get(id, 0)), depth)
				depth += 1
	return depths


static func assign_normal_battlefields(graph: Dictionary, seed_value: int) -> void:
	var pool: Array = Catalog.Maps.data().normal_pools[str(int(graph.chapter))]
	var nodes: Dictionary = graph.nodes
	var paths: Array = graph.paths
	var blocked := {}
	var ordered := Catalog.shuffle(pool, seed_value, "normal-battlefield-depth", str(int(graph.chapter)))
	var depths := _room_depths(nodes, paths, "battle")
	for id: String in depths:
		nodes[id].battlefield = ordered[depths[id]]
		blocked[id] = {}
	for path: Array in paths:
		var previous: Array = []
		for id: String in path:
			if not blocked.has(id):
				continue
			for earlier: String in previous:
				blocked[id][earlier] = true
				blocked[earlier][id] = true
			previous.append(id)
	# Depth gives every route distinct maps. Change individual assignments only when
	# they stay distinct from every other battle that shares a playable route.
	for column: Array in graph.columns:
		var at_layer := {}
		for id: String in column:
			if not blocked.has(id):
				continue
			var options := Catalog.shuffle(pool, seed_value, "normal-battlefield", id)
			for other: String in blocked[id]:
				options.erase(nodes[other].battlefield)
			var fresh := options.filter(func(map_id: String) -> bool: return not at_layer.has(map_id))
			var map_id: String = options[0] if fresh.is_empty() else fresh[0]
			at_layer[map_id] = true
			nodes[id].battlefield = map_id


static func _build_shape(chapter: int, name: String, rng: RandomNumberGenerator) -> Dictionary:
	var starts: Array = range(GRID_WIDTH)
	_shuffle(starts, rng)
	starts.resize(START_COUNT)
	var edges: Array = []
	var occupied: Array = []
	for rank in ROOM_FLOORS:
		edges.append([])
		occupied.append({})
	var splits_left := 4
	for start: int in starts:
		var col := start
		occupied[0][col] = true
		for rank in ROOM_FLOORS - 1:
			var options: Array[int] = []
			for target in range(maxi(0, col - 1), mini(GRID_WIDTH, col + 2)):
				if not _crosses(edges[rank], col, target):
					options.append(target)
			var existing: Array[int] = []
			for edge: Vector2i in edges[rank]:
				if edge.x == col:
					existing.append(edge.y)
			if not existing.is_empty() and (splits_left == 0 or existing.size() >= 2 or rng.randf() < 0.78):
				options = existing
			var target := options[rng.randi_range(0, options.size() - 1)]
			if not existing.is_empty() and target not in existing:
				splits_left -= 1
			var edge := Vector2i(col, target)
			if edge not in edges[rank]:
				edges[rank].append(edge)
			occupied[rank + 1][target] = true
			col = target
	var columns: Array = []
	var nodes := {}
	var ids := {}
	for rank in ROOM_FLOORS + 2:
		var row: Array = []
		columns.append(row)
		for col in GRID_WIDTH:
			var present: bool = occupied[rank].has(col) if rank < ROOM_FLOORS else col == GRID_WIDTH / 2
			if not present:
				continue
			var id := "%d-%d-%d" % [chapter, rank + 1, col + 1]
			row.append(id)
			ids[Vector2i(rank, col)] = id
			nodes[id] = {"id": id, "kind": FIXED.get(rank, ""), "content": "", "layer": rank,
				"col": col, "lane": row.size() - 1, "next": [], "seed": 0, "weight": 0}
	for rank in ROOM_FLOORS - 1:
		for edge: Vector2i in edges[rank]:
			var source: Dictionary = nodes[ids[Vector2i(rank, edge.x)]]
			source.next.append(ids[Vector2i(rank + 1, edge.y)])
		for id: String in columns[rank]:
			nodes[id].next.sort()
	for rank in [ROOM_FLOORS - 1, ROOM_FLOORS]:
		for id: String in columns[rank]:
			nodes[id].next = [columns[rank + 1][0]]
	return {"version": VERSION, "chapter": chapter, "name": name, "style": "spire",
		"first": columns[0][0], "entries": columns[0].duplicate(),
		"columns": columns, "nodes": nodes, "floors": columns.size()}


static func _crosses(edges: Array, from_col: int, to_col: int) -> bool:
	for edge: Vector2i in edges:
		if (from_col - edge.x) * (to_col - edge.y) < 0:
			return true
	return false


static func _allowed_prefixes() -> Array:
	var result: Array = []
	for rank in ROOM_FLOORS:
		result.append({})
		var room_count := rank + 1 - (1 if rank >= 8 else 0)
		for counts: Array in COMPOSITIONS:
			for battles in range(1, int(counts[0]) + 1):
				for elites in range(0, mini(int(counts[1]), maxi(0, rank - 4)) + 1):
					for events in int(counts[2]) + 1:
						for shops in int(counts[3]) + 1:
							var camps := room_count - battles - elites - events - shops
							var has_last := int(rank == ROOM_FLOORS - 1)
							if camps < has_last or camps > int(counts[4]) - 1 + has_last:
								continue
							if rank < 5 and camps != 0:
								continue
							result[rank][battles + elites * 8 + events * 64 + shops * 512 + camps * 4096] = true
	return result


static func _assign_rooms(graph: Dictionary, paths: Array, rng: RandomNumberGenerator) -> bool:
	var nodes: Dictionary = graph.nodes
	var members := {}
	var conflicts := {}
	var parents := {}
	for id: String in nodes:
		members[id] = []
		conflicts[id] = []
		parents[id] = []
	for id: String in nodes:
		for child: String in nodes[id].next:
			parents[child].append(id)
			for sibling: String in nodes[id].next:
				if child != sibling and sibling not in conflicts[child]:
					conflicts[child].append(sibling)
	for index in paths.size():
		for id: String in paths[index]:
			members[id].append(index)
	var schedule := _room_schedule(rng)
	var order: Array = []
	for rank in ROOM_FLOORS:
		for id: String in graph.columns[rank]:
			var options: Array = [FIXED[rank]] if FIXED.has(rank) else _room_choices(rank, rng)
			if schedule[rank] in options:
				options.erase(schedule[rank])
				options.push_front(schedule[rank])
			order.append({"node": nodes[id], "choices": options, "members": members[id],
				"parents": parents[id].map(func(key: String) -> Dictionary: return nodes[key]),
				"peers": conflicts[id].map(func(key: String) -> Dictionary: return nodes[key])})
	var counts: Array[int] = []
	counts.resize(paths.size())
	counts.fill(0)
	var remaining := [ROOM_SEARCH_LIMIT]
	return _place_room(order, 0, counts, remaining)


static func _room_schedule(rng: RandomNumberGenerator) -> Array:
	var composition: Array = COMPOSITIONS[rng.randi_range(0, COMPOSITIONS.size() - 1)]
	var bag: Array = []
	for index in KINDS.size():
		var count := int(composition[index]) - int(index in [0, 4])
		for copy in count:
			bag.append(KINDS[index])
	for attempt in 96:
		_shuffle(bag, rng)
		var schedule := ["battle"] + bag.slice(0, 7) + ["chest"] + bag.slice(7) + ["camp"]
		var valid := true
		for rank in range(1, ROOM_FLOORS):
			var kind: String = schedule[rank]
			if (rank < 5 and kind in ["elite", "camp"]) or (rank == 13 and kind == "camp"):
				valid = false
				break
			if kind in NON_CONSECUTIVE and schedule[rank - 1] == kind:
				valid = false
				break
		if valid:
			return schedule
	return ["battle", "battle", "event", "event", "shop", "battle", "elite", "event",
		"chest", "battle", "shop", "event", "battle", "event", "camp"]


static func _room_choices(rank: int, rng: RandomNumberGenerator) -> Array:
	var kinds := KINDS.duplicate()
	var odds := PackedFloat32Array(ROOM_ODDS)
	if rank < 5:
		odds[1] = 0
	if rank < 5 or rank == 13:
		odds[4] = 0
	var order: Array = []
	var choice_count := 3 if rank < 5 else (4 if rank == 13 else 5)
	for choice in choice_count:
		var index := rng.rand_weighted(odds)
		order.append(kinds[index])
		odds[index] = 0
	return order


static func _place_room(order: Array, index: int, counts: Array[int], remaining: Array) -> bool:
	if index == order.size():
		return true
	if remaining[0] <= 0:
		return false
	remaining[0] -= 1
	var row: Dictionary = order[index]
	var rank: int = row.node.layer
	for kind: String in row.choices:
		if kind in NON_CONSECUTIVE and row.parents.any(func(parent: Dictionary) -> bool: return parent.kind == kind):
			continue
		if not FIXED.has(rank) and row.peers.any(func(peer: Dictionary) -> bool: return peer.kind == kind):
			continue
		var step: int = COUNT_STEP.get(kind, 0)
		var valid := true
		for path: int in row.members:
			if (step != 0 and (counts[path] / step) % 8 == 7) or not _prefixes[rank].has(counts[path] + step):
				valid = false
				break
		if not valid:
			continue
		row.node.kind = kind
		for path: int in row.members:
			counts[path] += step
		if _place_room(order, index + 1, counts, remaining):
			return true
		for path: int in row.members:
			counts[path] -= step
		row.node.kind = "" if not FIXED.has(rank) else kind
	return false


static func _branching(graph: Dictionary) -> bool:
	var incoming := {}
	var branches := 0
	for rank in ROOM_FLOORS - 1:
		for id: String in graph.columns[rank]:
			var next: Array = graph.nodes[id].next
			branches += int(next.size() > 1)
			for child: String in next:
				incoming[child] = int(incoming.get(child, 0)) + 1
	return branches >= 2 and incoming.values().any(func(count: int) -> bool: return count > 1)


static func _decorate(graph: Dictionary, seed_value: int, spec: Dictionary, pool: Array, events: Array, paths: Array,
		scoped_events: bool) -> void:
	var nodes: Dictionary = graph.nodes
	var columns: Array = graph.columns
	var elite_pool := Catalog.shuffle(spec.elites, seed_value, "elite-pool", str(graph.chapter))
	var later_elites := {}
	for path: Array in paths:
		var seen_elite := false
		for id: String in path:
			if nodes[id].kind != "elite":
				continue
			if seen_elite:
				later_elites[id] = true
			seen_elite = true
	var battle_cursor := 0
	var event_cursor := 0
	var event_depths := _room_depths(nodes, paths, "event") if scoped_events else {}
	for rank in columns.size():
		for id: String in columns[rank]:
			var node: Dictionary = nodes[id]
			node.seed = Catalog.seed_for(seed_value, "node", id)
			var kind: String = node.kind
			node.weight = WEIGHTS[kind]
			if kind == "chest":
				node.reward = CHEST_REWARDS[int(graph.chapter) - 1]
			elif kind == "battle":
				node.content = pool[battle_cursor % pool.size()]
				battle_cursor += 1
				node.slot = 0 if rank <= int(columns.size() * 0.55) else 1
			elif kind == "elite":
				# A route has at most two elite nodes. Reserve the last opponent for downstream nodes.
				var choice := elite_pool.size() - 1 if later_elites.has(id) else int(node.seed) % (elite_pool.size() - 1)
				node.content = elite_pool[choice]
				node.slot = 2
			elif kind == "boss":
				node.content = spec.fixed_boss
				node.slot = 3
			elif kind == "event":
				var index := int(event_depths[id]) if scoped_events else event_cursor % events.size()
				node.content = events[index]
				event_cursor += 1
				var rng := RandomNumberGenerator.new()
				rng.seed = Catalog.seed_for(seed_value, "event-sub", id)
				var roll := rng.randi_range(0, 99)
				if not scoped_events and roll < SUB_BATTLE_CHANCE:
					node.sub = "battle"
					node.sub_encounter = pool[Catalog.seed_for(seed_value, "sub-battle", id) % pool.size()]
				elif not scoped_events and roll < SUB_BATTLE_CHANCE + SUB_SHOP_CHANCE:
					node.sub = "shop"
	paths.sort_custom(func(a: Array, b: Array) -> bool: return "/".join(a) < "/".join(b))
	graph.paths = paths
	graph.difficulty = _difficulty(graph, paths)


static func _shape_info(graph: Dictionary, paths: Array) -> Dictionary:
	var lengths := {}
	var signatures := {}
	var incoming := {}
	for id: String in graph.nodes:
		incoming[id] = 0
	for id: String in graph.nodes:
		for next: String in graph.nodes[id].next:
			incoming[next] = int(incoming.get(next, 0)) + 1
	var inner_branches := 0
	var inner_merges := 0
	for id: String in graph.nodes:
		var node: Dictionary = graph.nodes[id]
		if node.kind == "boss" or node.kind == "boundary":
			continue
		if id != graph.first and node.next.size() > 1:
			inner_branches += 1
		if int(incoming.get(id, 0)) > 1:
			inner_merges += 1
	for ids: Array in paths:
		lengths[ids.size()] = true
		var signature := ""
		for id: String in ids:
			signature += String(graph.nodes[id].kind) + "/"
		signatures[signature] = true
	return {"lengths": lengths.size(), "signatures": signatures.size(), "inner_branches": inner_branches,
		"inner_merges": inner_merges}


static func _difficulty(graph: Dictionary, paths: Array) -> Dictionary:
	if paths.is_empty():
		return {"count": 0, "min": 0, "max": 0, "mean": 0.0}
	var low := path_score(graph, paths[0])
	var high := low
	var total := 0
	for ids: Array in paths:
		var value := path_score(graph, ids)
		total += value
		if value < low:
			low = value
		if value > high:
			high = value
	return {"count": paths.size(), "min": low, "max": high, "mean": snappedf(float(total) / float(paths.size()), 0.1)}


static func path_score(graph: Dictionary, ids: Array) -> int:
	var total := 0
	for id: String in ids:
		total += int(graph.nodes[id].get("weight", 0))
	return total


static func _paths_valid(graph: Dictionary, paths: Array) -> bool:
	if paths.size() < 4 or paths.size() > PATH_LIMIT:
		return false
	for ids: Array in paths:
		if not _path_ok(graph, ids):
			return false
	return true


static func _path_ok(graph: Dictionary, ids: Array) -> bool:
	var counts := {"battle": 0, "elite": 0, "event": 0, "shop": 0, "camp": 0}
	for id: String in ids:
		var kind: String = graph.nodes[id].kind
		if counts.has(kind):
			counts[kind] = int(counts[kind]) + 1
	if int(counts.battle) < 5 or int(counts.battle) > 6:
		return false
	if int(counts.elite) < 1 or int(counts.elite) > 2:
		return false
	var grid := int(graph.get("version", 1)) == VERSION
	if int(counts.event) not in ([4, 5] if grid else [5, 6]):
		return false
	if int(counts.shop) < 1 or int(counts.shop) > 2:
		return false
	if int(counts.camp) < 1 or int(counts.camp) > 3:
		return false
	var value := path_score(graph, ids)
	return value >= SCORE_MIN and value <= SCORE_MAX


static func _paths(graph: Dictionary, limit: int = MAX_PATHS) -> Array:
	var result: Array = []
	if graph.is_empty() or not graph.has("first") or not graph.nodes.has(graph.first):
		return result
	var stack: Array = []
	for start: String in entries(graph):
		stack.append([start])
	while not stack.is_empty() and result.size() <= limit:
		var path: Array = stack.pop_back()
		var node: Dictionary = graph.nodes[path[path.size() - 1]]
		if node.kind == "boss":
			result.append(path)
			continue
		for next: String in node.next:
			if next in path:
				continue
			var extended := path.duplicate()
			extended.append(next)
			stack.append(extended)
	return result


static func paths(graph: Dictionary) -> Array:
	if graph.has("paths") and graph.paths is Array:
		return graph.paths
	return _paths(graph)


static func difficulty(graph: Dictionary) -> Dictionary:
	if graph.has("difficulty") and graph.difficulty is Dictionary:
		return graph.difficulty
	return _difficulty(graph, paths(graph))


static func _shuffle(rows: Array, rng: RandomNumberGenerator) -> void:
	for index in range(rows.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var row: Variant = rows[index]
		rows[index] = rows[other]
		rows[other] = row


static func nodes_of_kind(graph: Dictionary, kind: String) -> Array:
	var result: Array = []
	for id: String in graph.nodes:
		if graph.nodes[id].kind == kind:
			result.append(id)
	result.sort()
	return result


static func first_kind(graph: Dictionary, kind: String) -> String:
	var rows := nodes_of_kind(graph, kind)
	return "" if rows.is_empty() else str(rows[0])


static func current(demo: Dictionary) -> Dictionary:
	return demo.routes[str(int(demo.chapter))]


static func final_chapter(demo: Dictionary) -> bool:
	return int(demo.chapter) == demo.routes.size()


static func entries(graph: Dictionary) -> Array:
	return graph.get("entries", [graph.first])


static func reachable(demo: Dictionary) -> Array:
	var route := current(demo)
	if demo.current.is_empty():
		return entries(route).filter(func(id: String) -> bool: return not demo.completed.has(id))
	return route.nodes[demo.current].next.filter(func(id: String) -> bool: return not demo.completed.has(id))


static func encounter_id(node: Dictionary) -> String:
	if node.get("kind", "") == "event" and node.has("event_encounter"):
		return str(node.event_encounter)
	if node.get("kind", "") == "event" and node.get("sub", "") == "battle":
		return str(node.get("sub_encounter", ""))
	return str(node.get("content", ""))


static func battle_encounter(node: Dictionary) -> Dictionary:
	var row := Catalog.encounter(encounter_id(node))
	if not row.is_empty() and node.has("battlefield"):
		row.map = node.battlefield
	return row


static func entry_kind(node: Dictionary) -> String:
	var sub := str(node.get("sub", ""))
	if node.get("kind", "") == "event" and sub in ["battle", "shop"]:
		return sub
	return str(node.get("kind", ""))


static func describe(node: Dictionary) -> String:
	if node.get("kind", "") in ["battle", "elite", "boss"]:
		var row := battle_encounter(node)
		if not row.is_empty():
			return Catalog.map_name(row.map)
	if node.get("kind", "") == "event":
		return Catalog.content().events[node.content].name if str(node.content).begins_with("E") else "？／未知事件"
	return NAMES[node.kind]


static func graph_valid(route: Dictionary) -> bool:
	if not route.get("name") is String or not route.get("first") is String or not route.get("nodes") is Dictionary \
			or not route.get("columns") is Array or not route.nodes.has(route.first):
		return false
	var style := str(route.get("style", ""))
	var version := int(route.get("version", 1))
	if version == VERSION:
		return style == "spire" and _grid_valid(route)
	if style == "spire" and version == 3:
		return _spire_valid(route)
	return version < VERSION and _legacy_valid(route)


static func _grid_valid(route: Dictionary) -> bool:
	var nodes: Dictionary = route.nodes
	var columns: Array = route.columns
	if columns.size() != ROOM_FLOORS + 2 or int(route.get("floors", 0)) != columns.size():
		return false
	if not route.get("entries") is Array or route.entries != columns[0] or route.entries.size() != START_COUNT:
		return false
	if route.first != route.entries[0] or not columns[15] is Array or columns[15].size() != 1 \
			or not columns[16] is Array or columns[16].size() != 1:
		return false
	var seen := {}
	var incoming := {}
	for rank in columns.size():
		var last_col := -1
		var edges: Array = []
		if not columns[rank] is Array or columns[rank].is_empty():
			return false
		for id: String in columns[rank]:
			if not nodes.get(id) is Dictionary or seen.has(id):
				return false
			seen[id] = true
			var node: Dictionary = nodes[id]
			var col := int(node.get("col", -1))
			var kind := str(node.get("kind", ""))
			if int(node.get("layer", -1)) != rank or col <= last_col or col >= GRID_WIDTH:
				return false
			last_col = col
			if FIXED.has(rank):
				if kind != FIXED[rank]:
					return false
			elif kind not in KINDS or (rank < 5 and kind in ["elite", "camp"]) or (rank == 13 and kind == "camp"):
				return false
			if not node.get("next") is Array or node.get("weight") != WEIGHTS[kind] \
					or (kind == "chest" and node.get("reward") not in CHEST_REWARDS):
				return false
			if rank == ROOM_FLOORS + 1:
				if not node.next.is_empty():
					return false
				continue
			if node.next.is_empty():
				return false
			var siblings := {}
			var destinations := {}
			for child: String in node.next:
				if not nodes.get(child) is Dictionary or destinations.has(child):
					return false
				destinations[child] = true
				var target: Dictionary = nodes[child]
				var next_kind := str(target.get("kind", ""))
				var next_col := int(target.get("col", -1))
				if int(target.get("layer", -1)) != rank + 1:
					return false
				if rank < ROOM_FLOORS - 1 and (absi(col - next_col) > 1 or _crosses(edges, col, next_col)):
					return false
				if (kind == next_kind and kind in NON_CONSECUTIVE) or (not FIXED.has(rank + 1) and siblings.has(next_kind)):
					return false
				incoming[child] = true
				siblings[next_kind] = true
				edges.append(Vector2i(col, next_col))
	if seen.size() != nodes.size() or incoming.size() != nodes.size() - START_COUNT:
		return false
	return _branching(route) and _paths_valid(route, _paths(route, PATH_LIMIT))


static func _spire_valid(route: Dictionary) -> bool:
	var nodes: Dictionary = route.nodes
	var columns: Array = route.columns
	var seen := {}
	for rank in columns.size():
		if not columns[rank] is Array:
			return false
		for id: String in columns[rank]:
			if not nodes.has(id) or seen.has(id):
				return false
			seen[id] = true
			if int(nodes[id].get("layer", -1)) != rank:
				return false
	if seen.size() != nodes.size():
		return false
	var bosses: Array = []
	var boundaries: Array = []
	var incoming := {}
	for id: String in nodes:
		var node: Dictionary = nodes[id]
		if node.kind == "boss":
			bosses.append(id)
		elif node.kind == "boundary":
			boundaries.append(id)
		for next: String in node.next:
			if not nodes.has(next):
				return false
			if int(nodes[next].get("layer", -1)) <= int(node.get("layer", -1)):
				return false
			incoming[next] = int(incoming.get(next, 0)) + 1
	var starts := 0
	for id: String in nodes:
		if int(incoming.get(id, 0)) == 0:
			starts += 1
	if bosses.size() != 1 or boundaries.size() != 1 or starts != 1:
		return false
	var boss_id: String = bosses[0]
	var boundary_id: String = boundaries[0]
	if incoming.get(route.first, 0) != 0 or incoming.get(boss_id, 0) < 1 or incoming.get(boundary_id, 0) != 1:
		return false
	for id: String in nodes:
		var node: Dictionary = nodes[id]
		if id == boundary_id:
			if not node.next.is_empty():
				return false
		elif node.next.is_empty():
			return false
	if nodes[boss_id].next != [boundary_id]:
		return false
	if not _reachable_from(route.first, nodes, seen):
		return false
	if not _can_finish(route.first, nodes, boundary_id):
		return false
	var paths := paths(route)
	if not _paths_valid(route, paths):
		return false
	var lengths := {}
	for ids: Array in paths:
		lengths[ids.size()] = true
	if lengths.size() < 3:
		return false
	var info := _shape_info(route, paths)
	return int(info.inner_branches) >= 2 and int(info.inner_merges) >= 1


static func _reachable_from(start: String, nodes: Dictionary, expected: Dictionary) -> bool:
	var visited := {start: true}
	var stack: Array = [start]
	while not stack.is_empty():
		var id: String = stack.pop_back()
		for next: String in nodes[id].next:
			if not visited.has(next):
				visited[next] = true
				stack.append(next)
	return visited.size() == expected.size()


static func _can_finish(start: String, nodes: Dictionary, boundary_id: String) -> bool:
	return _finish_dfs(start, nodes, boundary_id, {}, {})


static func _finish_dfs(id: String, nodes: Dictionary, boundary_id: String, memo: Dictionary, visiting: Dictionary) -> bool:
	if memo.has(id):
		return bool(memo[id])
	if visiting.has(id):
		return false
	visiting[id] = true
	var ok := id == boundary_id
	if not ok and not nodes[id].next.is_empty():
		ok = true
		for next: String in nodes[id].next:
			if not _finish_dfs(next, nodes, boundary_id, memo, visiting):
				ok = false
	visiting.erase(id)
	memo[id] = ok
	return ok


static func _legacy_valid(route: Dictionary) -> bool:
	if not route.has_all(["name", "first", "columns", "nodes"]):
		return false
	var reversed: Array = route.columns.duplicate()
	reversed.reverse()
	var can_finish := {}
	for column: Array in reversed:
		for id: String in column:
			if not route.nodes.has(id):
				return false
			var node: Dictionary = route.nodes[id]
			if not node.has_all(["id", "layer", "kind", "content", "lane", "next", "seed"]) or not NAMES.has(node.kind):
				return false
			if node.kind == "boundary" or (not node.next.is_empty() and node.next.all(func(next: String) -> bool: return can_finish.has(next))):
				can_finish[id] = true
	return can_finish.size() == route.nodes.size()

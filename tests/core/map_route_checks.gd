extends SceneTree

const Route = preload("res://run/core_route.gd")
const Catalog = preload("res://run/core_demo_catalog.gd")
const EXAMPLE_SEEDS := [2235, 9087, 4021, 2147483647]
const COMMON_TEST_EVENTS := 8


func _initialize() -> void:
	var failures := 0
	var total := 0
	var path_total := 0
	var topologies := {}
	var common_coverage := {1: {}, 2: {}, 3: {}}
	var definitions := _event_definitions()
	var reversed_definitions := {}
	var reversed_ids := definitions.keys()
	reversed_ids.reverse()
	for id: String in reversed_ids:
		reversed_definitions[id] = definitions[id]
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for seed_value: int in range(256) + EXAMPLE_SEEDS:
		var used_events := {}
		for chapter in [1, 2, 3]:
			var graph := Route.generate(seed_value, chapter, definitions)
			var valid_graph := _valid(graph, chapter)
			var reproducible := valid_graph and graph == Route.generate(seed_value, chapter, reversed_definitions)
			var valid_events := reproducible and _valid_events(graph, definitions, used_events, common_coverage[chapter])
			total += 1
			if not valid_events:
				if failures < 10:
					print("ROUTE FAIL seed=%d chapter=%d graph=%s reproducible=%s events=%s" % [
						seed_value, chapter, valid_graph, reproducible, valid_events])
				failures += 1
				continue
			path_total += graph.paths.size()
			var topology: Array = []
			for id: String in graph.nodes:
				var row: Dictionary = graph.nodes[id]
				topology.append([row.layer, row.col, row.next])
			topologies[JSON.stringify(topology)] = true
			digest.update(JSON.stringify(graph).to_utf8_buffer())
	print("ROUTE RESULT %d/%d chapters, %d paths, %d distinct topologies, sha256=%s" % [
		total - failures, total, path_total, topologies.size(), digest.finish().hex_encode()])
	var coverage: Array = common_coverage.values().map(func(chapter: Dictionary) -> int: return chapter.size())
	var legacy_ok := _legacy_events_unchanged(definitions)
	print("EVENT POOL RESULT common IDs by chapter=%s, legacy and hidden rooms unchanged=%s" % [coverage, legacy_ok])
	quit(0 if failures == 0 and topologies.size() >= 750 and legacy_ok
		and coverage == [COMMON_TEST_EVENTS, COMMON_TEST_EVENTS, COMMON_TEST_EVENTS] else 1)


func _event_definitions() -> Dictionary:
	var definitions := {"LEGACY_EVENT": {}}
	for index in COMMON_TEST_EVENTS:
		definitions["COMMON_%d" % index] = {"chapter": 0.0}
	for chapter in [1, 2, 3]:
		for index in 3:
			definitions["CHAPTER_%d_%d" % [chapter, index]] = {"chapter": float(chapter)}
	return definitions


func _valid_events(graph: Dictionary, definitions: Dictionary, used_events: Dictionary, coverage: Dictionary) -> bool:
	var chapter: int = graph.chapter
	for id: String in Route.nodes_of_kind(graph, "event"):
		var content: String = graph.nodes[id].content
		var scope: Variant = definitions.get(content, {}).get("chapter", -1)
		if (scope != 0 and scope != chapter) or used_events.get(content, chapter) != chapter:
			return false
		used_events[content] = chapter
		if scope == 0:
			coverage[content] = true
	for path: Array in graph.paths:
		var seen := {}
		for id: String in path:
			var node: Dictionary = graph.nodes[id]
			if node.kind != "event":
				continue
			if seen.has(node.content):
				return false
			seen[node.content] = true
	return true


func _legacy_events_unchanged(definitions: Dictionary) -> bool:
	var hidden_kinds := {}
	for seed_value: int in EXAMPLE_SEEDS.slice(0, 2):
		for chapter in [1, 2, 3]:
			var previous := Route.generate(seed_value, chapter)
			var scoped := Route.generate(seed_value, chapter, definitions)
			if not _valid(previous, chapter) or previous.paths != scoped.paths or previous.difficulty != scoped.difficulty:
				return false
			for id: String in previous.nodes:
				var row: Dictionary = scoped.nodes[id].duplicate()
				var original: Dictionary = previous.nodes[id]
				if row.kind == "event":
					if original.content not in Catalog.arenas().chapters[chapter - 1].events:
						return false
					hidden_kinds[Route.entry_kind(row)] = true
					row.content = original.content
				if row != original:
					return false
	return hidden_kinds.has_all(["battle", "shop"])


func _valid(graph: Dictionary, chapter: int) -> bool:
	if not Route.graph_valid(graph) or graph.version != 4 or graph.columns.size() != 17:
		return false
	var nodes: Dictionary = graph.nodes
	if Route.entries(graph) != graph.columns[0] or Route.entries(graph).size() != 6:
		return false
	if Route.reachable({"chapter": chapter, "routes": {str(chapter): graph}, "current": "", "completed": {}}) != graph.entries:
		return false
	for layer in [0, 8, 14, 15, 16]:
		for id: String in graph.columns[layer]:
			if nodes[id].kind != Route.FIXED[layer]:
				return false
	for layer in range(14):
		var edges: Array[Vector2i] = []
		for id: String in graph.columns[layer]:
			for link: String in nodes[id].next:
				var line := Vector2i(int(nodes[id].col), int(nodes[link].col))
				for previous: Vector2i in edges:
					if (line.x < previous.x and line.y > previous.y) or (line.x > previous.x and line.y < previous.y):
						return false
				edges.append(line)
	var measured := graph.duplicate()
	measured.erase("paths")
	measured.erase("difficulty")
	var paths := Route.paths(measured)
	if paths.size() != graph.paths.size() or Route.difficulty(measured) != graph.difficulty:
		return false
	for ids: Array in paths:
		if ids.size() != 16 or ids not in graph.paths or not _valid_path(graph, ids, chapter):
			return false
	return true


func _valid_path(graph: Dictionary, ids: Array, chapter: int) -> bool:
	var counts := {"battle": 0, "elite": 0, "event": 0, "shop": 0, "camp": 0, "chest": 0, "boss": 0}
	var opponents := {}
	for id: String in ids:
		var node: Dictionary = graph.nodes[id]
		counts[node.kind] += 1
		if node.kind in ["elite", "boss"]:
			var row := Catalog.encounter(node.content)
			if row.is_empty() or row.chapter != chapter or row.kind != node.kind or opponents.has(row.map):
				return false
			opponents[row.map] = true
	var score := Route.path_score(graph, ids)
	return (counts.battle in [5, 6] and counts.elite in [1, 2] and counts.event in [4, 5]
		and counts.shop in [1, 2] and counts.camp in [1, 2, 3] and counts.chest == 1 and counts.boss == 1
		and score >= Route.SCORE_MIN and score <= Route.SCORE_MAX)

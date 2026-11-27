extends SceneTree

const Route = preload("res://run/core_route.gd")


func _initialize() -> void:
	for seed_value in [2235, 9087, 17, 4021]:
		for chapter in [1, 2]:
			var route: Dictionary = Route.generate(seed_value, chapter)
			var totals := {}
			for column: Array in route.columns:
				for id: String in column:
					var kind: String = route.nodes[id].kind
					totals[kind] = int(totals.get(kind, 0)) + 1
			var paths := _paths(route)
			var counts: Array = []
			for path: Array in paths:
				var row := {}
				for id: String in path:
					var kind: String = route.nodes[id].kind
					row[kind] = int(row.get(kind, 0)) + 1
				counts.append(row)
			print("SEED %d CH %d valid=%s floors=%d totals=%s paths=%d" % [seed_value, chapter,
				str(Route.graph_valid(route)), route.columns.size(), str(totals), paths.size()])
			if not counts.is_empty():
				print("  PATH ", str(counts[0]), " / ", str(counts[-1]))
	quit(0)


func _paths(route: Dictionary) -> Array:
	var result: Array = []
	_walk(route, route.first, [], result)
	return result


func _walk(route: Dictionary, id: String, trail: Array, result: Array) -> void:
	var next: Array = trail.duplicate()
	next.append(id)
	var node: Dictionary = route.nodes[id]
	if node.next.is_empty():
		result.append(next)
		return
	for link: String in node.next:
		_walk(route, link, next, result)

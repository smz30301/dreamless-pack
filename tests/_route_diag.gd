extends SceneTree

const Route = preload("res://run/core_route.gd")


func _initialize() -> void:
	var graph := Route.generate(2235, 1)
	print("valid=", Route.graph_valid(graph), " version=", graph.version, " style=", graph.style,
		" paths=", graph.paths.size(), " first=", graph.first, " floors=", graph.floors)
	print("paths_valid=", Route._paths_valid(graph, graph.paths), " info=", Route._shape_info(graph, graph.paths))
	var incoming := {}
	for id: String in graph.nodes:
		incoming[id] = 0
	for id: String in graph.nodes:
		for next: String in graph.nodes[id].next:
			incoming[next] = int(incoming.get(next, 0)) + 1
	for id: String in graph.nodes:
		var node: Dictionary = graph.nodes[id]
		if int(incoming.get(id, 0)) == 0:
			print("ZERO_IN ", id, " kind=", node.kind, " layer=", node.layer)
		if node.kind == "boss":
			print("BOSS ", id, " next=", node.next, " layer=", node.layer)
		if node.kind == "boundary":
			print("BOUNDARY ", id, " next=", node.next, " layer=", node.layer)
	print("reachable=", Route._reachable_from(graph.first, graph.nodes, graph.nodes))
	print("finish=", Route._can_finish(graph.first, graph.nodes, Route.first_kind(graph, "boundary")))
	quit(0)

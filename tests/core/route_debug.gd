extends SceneTree

const Route = preload("res://run/core_route.gd")


func _initialize() -> void:
	var graph := Route.generate(2235, 1)
	for id: String in graph.nodes:
		var node: Dictionary = graph.nodes[id]
		var incoming := 0
		for other: String in graph.nodes:
			if id in graph.nodes[other].next:
				incoming += 1
		print("%s kind=%s layer=%d in=%d out=%d next=%s" % [id, node.kind, node.layer, incoming, node.next.size(), str(node.next)])
	print("paths=", graph.paths.size())
	for p: Array in graph.paths:
		print("PATH ", "/".join(p))
	quit(0)

extends Control

var graph: Dictionary = {}
var centers: Dictionary = {}


func _draw() -> void:
	if centers.is_empty(): return
	var visited: Array = graph.get("visited_node_ids", [])
	var completed: Array = graph.get("completed_node_ids", [])
	var edges: Dictionary = {"START": graph.get("start_node", {}).get("outgoing_node_ids", [])}
	for id: String in graph.get("nodes", {}):
		edges[id] = graph.nodes[id].outgoing_node_ids
	for source: String in edges:
		for target: String in edges[source]:
			if not centers.has(source) or not centers.has(target): continue
			var chosen: bool = source == "START" and not visited.is_empty() and target == visited[0]
			if visited.has(source):
				var index: int = visited.find(source)
				chosen = (index + 1 < visited.size() and target == visited[index + 1]) or (target == "END" and completed.size() == graph.get("layers", []).size())
			var color := Color("65d6b0") if chosen else Color("334a5c")
			draw_line(centers[source], centers[target], color, 4.0 if chosen else 2.0, true)
	for id: String in ["START", "END"]:
		if centers.has(id):
			draw_circle(centers[id], 23.0, Color("182c3b"))
			draw_arc(centers[id], 23.0, 0.0, TAU, 48, Color("83a8bd"), 2.0, true)

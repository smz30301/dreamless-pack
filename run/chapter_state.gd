extends RefCounted

const Graph = preload("res://run/run_route_graph_data.gd")
var chapter_index: int = 1
var chapter_seed: int = 0
var graph: Graph
var status: String = "MAP"
var boss_result: Dictionary = {}
var clear_record: Dictionary = {}
var entry_snapshot: Dictionary = {}


func export_data() -> Dictionary:
	return {"chapter_index": chapter_index, "chapter_seed": chapter_seed, "status": status,
		"route_graph": graph.export_data() if graph != null else {},
		"boss_result": boss_result.duplicate(true), "clear_record": clear_record.duplicate(true), "entry_snapshot": entry_snapshot.duplicate(true)}

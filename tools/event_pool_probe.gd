extends SceneTree

## 事件池体检探针（只读，不改存档、不改数据）。
## 用法：
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tools/event_pool_probe.gd
## 输出：每章事件池、每条可走路线的事件节点数、同一条路线内重复事件的数量。

const Catalog = preload("res://run/core_demo_catalog.gd")
const Route = preload("res://run/core_route.gd")

const SEEDS := 200
const CHAPTERS := [1, 2, 3]


func _initialize() -> void:
	var total_paths := 0
	var duplicate_paths := 0
	var duplicate_events := 0
	var max_nodes := 0
	var chapter_pools := {}
	for chapter in CHAPTERS:
		var spec: Dictionary = Catalog.arenas().chapters[chapter - 1]
		chapter_pools[chapter] = spec.events.duplicate()
		print("CH%d POOL %s" % [chapter, str(spec.events)])
	for chapter in CHAPTERS:
		var spec: Dictionary = Catalog.arenas().chapters[chapter - 1]
		var pool_size: int = spec.events.size()
		var chapter_paths := 0
		var chapter_dup := 0
		var chapter_max := 0
		var chapter_events_total := 0
		for seed_value in SEEDS:
			var route := Route.generate(seed_value, chapter)
			if route.is_empty():
				print("FAIL 第 %d 章 Seed %d 生成失败" % [chapter, seed_value])
				quit(1)
				return
			for path: Array in route.paths:
				var seen := {}
				var events := 0
				for node_id: String in path:
					var node: Dictionary = route.nodes[node_id]
					if node.kind != "event":
						continue
					events += 1
					seen[node.content] = int(seen.get(node.content, 0)) + 1
				chapter_paths += 1
				chapter_events_total += events
				chapter_max = maxi(chapter_max, events)
				max_nodes = maxi(max_nodes, events)
				var repeats := 0
				for event_id: String in seen:
					repeats += int(seen[event_id]) - 1
				if repeats > 0:
					chapter_dup += 1
					duplicate_paths += 1
					duplicate_events += repeats
		total_paths += chapter_paths
		print("CH%d POOL=%d PATHS=%d MAX_EVENT_NODES=%d AVG_EVENT_NODES=%.2f DUP_PATHS=%d DUP_EVENTS=%d DUP_RATE=%.1f%%" % [
			chapter, pool_size, chapter_paths, chapter_max,
			float(chapter_events_total) / float(maxi(1, chapter_paths)),
			chapter_dup, duplicate_events, 100.0 * float(chapter_dup) / float(maxi(1, chapter_paths))])
	print("SUMMARY SEEDS=%d PATHS=%d MAX_EVENT_NODES=%d DUP_PATHS=%d DUP_EVENTS=%d DUP_RATE=%.1f%%" % [
		SEEDS, total_paths, max_nodes, duplicate_paths, duplicate_events,
		100.0 * float(duplicate_paths) / float(maxi(1, total_paths))])
	quit(0)

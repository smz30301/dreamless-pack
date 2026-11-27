extends RefCounted

const Config = preload("res://run/chapter_config.gd")
const Seeds = preload("res://run/run_seed.gd")
const Room = preload("res://run/run_route_node_data.gd")
const AdventureRoutes = preload("res://content_integration/adventure_routes.gd")


static func validate(graph: Variant) -> String:
	if not graph.validation_error.is_empty(): return graph.validation_error
	var chapter: int = int(graph.diagnostics.get("chapter_index", 0))
	if not Config.valid_chapter(chapter): return "章节编号无效。"
	var floors := Config.floors(chapter)
	if graph.layers.size() != floors.size(): return "章节地图层数无效。"
	if graph.start_node.get("outgoing_node_ids") != graph.layers[0] or graph.end_node.get("incoming_node_ids") != graph.layers.back(): return "章节起终点连接无效。"
	if graph.start_node.get("node_id") != "START" or graph.end_node.get("node_id") != "END" or graph.start_node.get("incoming_node_ids") != [] or graph.end_node.get("outgoing_node_ids") != []: return "章节起终点无效。"
	var seen: Dictionary = {}
	var events: Dictionary = {}
	var reached: Dictionary = {"START": true}
	for floor_index: int in floors.size():
		if graph.layers[floor_index].size() != floors[floor_index].size(): return "章节候选房间数量无效。"
		for lane: int in floors[floor_index].size():
			var id: String = graph.layers[floor_index][lane]
			var node: Variant = graph.get_node(id)
			if seen.has(id) or node == null or id != "C%d_L%d_N%d" % [chapter, floor_index, lane]: return "章节房间 ID 无效或重复。"
			seen[id] = true
			if AdventureRoutes.enabled(graph):
				var content_error := AdventureRoutes.validate_room(node, graph.run_seed, chapter)
				if not content_error.is_empty(): return content_error
				if node.node_type == Room.NodeType.EVENT:
					var event_id: String = node.preview_data.adventure_event_id
					if events.has(event_id): return "同一章节不能安排重复事件。"
					events[event_id] = true
			elif node.preview_data.has("reworked_selection") or node.preview_data.has("adventure_event_id"):
				return "重做遭遇和冒险事件仅属于内容整合路线。"
			if Config.is_battle(node.node_type) and not node.preview_data.has("reworked_selection"):
				var map_error := preload("res://battlefields/battlefield_layout_generator.gd").validate_preview(node,graph.run_seed,chapter)
				if not map_error.is_empty(): return map_error
			if node.node_id != id or node.layer_index != floor_index or node.lane_index != lane or node.node_type != floors[floor_index][lane] or not node.dungeon_node: return "章节房间配置无效。"
			if node.room_seed != Seeds.campaign_room_seed(graph.run_seed, chapter, id) or node.payload_id.is_empty() or node.display_name.is_empty(): return "章节房间内容或种子无效。"
			if node.incoming_node_ids.is_empty() or node.next_node_ids.is_empty(): return "章节存在死路。"
			var incoming: Dictionary = {}
			for source: String in node.incoming_node_ids:
				if incoming.has(source) or not reached.has(source): return "章节入边重复或不可达。"
				incoming[source] = true
				if floor_index == 0:
					if source != "START": return "章节起点入边无效。"
				else:
					var previous: Variant = graph.get_node(source)
					if previous == null or previous.layer_index != floor_index - 1 or not previous.next_node_ids.has(id): return "章节入边跨层或不对称。"
			var outgoing: Dictionary = {}
			for target: String in node.next_node_ids:
				if outgoing.has(target): return "章节出边重复。"
				outgoing[target] = true
				if floor_index == floors.size() - 1:
					if target != "END" or node.node_type != Room.NodeType.BOSS_BATTLE: return "章节出口必须通过唯一 Boss。"
				else:
					var next: Variant = graph.get_node(target)
					if next == null or next.layer_index != floor_index + 1 or not next.incoming_node_ids.has(id): return "章节出边跨层或不对称。"
			if node.node_type == Room.NodeType.BOSS_BATTLE and floor_index != floors.size() - 1: return "Boss 只能位于最后一层。"
			reached[id] = true
	if seen.size() != graph.nodes.size(): return "章节存在游离房间。"
	if graph.layers.back().size() != 1: return "章节必须只有一个 Boss 节点。"
	if graph.visited_node_ids.size() > floors.size() or graph.completed_node_ids.size() > graph.visited_node_ids.size(): return "章节访问计数无效。"
	if graph.visited_node_ids.size() != graph.completed_node_ids.size() + (0 if graph.current_node_id.is_empty() else 1): return "章节有未完成的历史房间。"
	for i: int in graph.visited_node_ids.size():
		var node: Variant = graph.get_node(graph.visited_node_ids[i])
		if node == null or node.layer_index != i or not node.visited: return "章节访问顺序无效。"
		if i > 0 and not graph.get_node(graph.visited_node_ids[i - 1]).next_node_ids.has(node.node_id): return "章节访问绕过连线。"
		if i < graph.completed_node_ids.size() and graph.completed_node_ids[i] != node.node_id: return "章节完成记录无效。"
	if not graph.current_node_id.is_empty() and (graph.visited_node_ids.is_empty() or graph.visited_node_ids.back() != graph.current_node_id): return "章节当前房间无效。"
	for id: String in graph.nodes:
		var node: Variant = graph.get_node(id)
		if node.visited != graph.visited_node_ids.has(id) or node.selected != (id == graph.current_node_id): return "章节房间状态与历史不一致。"
	return ""

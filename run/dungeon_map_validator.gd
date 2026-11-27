extends RefCounted

const Profile = preload("res://run/run_route_profile.gd")
const Room = preload("res://run/run_route_node_data.gd")


static func validate(graph: Variant) -> String:
	if not graph.validation_error.is_empty(): return graph.validation_error
	if graph.layers.size() != 8 or graph.nodes.size() != 24: return "地下城必须是八层二十四房间。"
	if graph.start_node.get("node_id") != "START" or graph.end_node.get("node_id") != "END": return "地下城缺少独立起点或终点。"
	if graph.start_node.get("floor_index") != -1 or graph.end_node.get("floor_index") != 8 or graph.start_node.get("room_type") != "START" or graph.end_node.get("room_type") != "END": return "地下城端点类型或位置无效。"
	if graph.start_node.get("incoming_node_ids") != [] or graph.end_node.get("outgoing_node_ids") != []: return "地下城端点不能形成回路。"
	if graph.start_node.get("outgoing_node_ids") != graph.layers[0] or graph.end_node.get("incoming_node_ids") != graph.layers[7]: return "地下城端点连接无效。"
	var floors := Profile.dungeon_floors()
	var reached: Dictionary = {"START": true}
	var recruitment_counts: Dictionary = {"START": [0]}
	var seen: Dictionary = {}
	for floor_index: int in 8:
		if not graph.layers[floor_index] is Array or graph.layers[floor_index].size() != 3: return "每层必须有三个房间。"
		for lane: int in 3:
			var id: String = graph.layers[floor_index][lane]
			var node: Variant = graph.get_node(id)
			if node == null or seen.has(id) or id != "L%d_N%d" % [floor_index, lane]: return "地下城房间 ID 无效或重复。"
			seen[id] = true
			if node.node_id != id or node.layer_index != floor_index or node.lane_index != lane or not node.dungeon_node: return "房间位置无效。"
			if node.node_type != floors[floor_index][lane] or node.payload_id.is_empty() or node.display_name.is_empty(): return "房间内容不符合 V3 配置。"
			if node.room_seed != preload("res://run/run_seed.gd").dungeon_room_seed(graph.run_seed, id): return "房间种子无效。"
			if node.incoming_node_ids.is_empty() or node.next_node_ids.is_empty(): return "地下城存在死路。"
			var incoming: Dictionary = {}
			var counts: Array[int] = []
			for source: String in node.incoming_node_ids:
				if incoming.has(source): return "房间存在重复入边。"
				incoming[source] = true
				if floor_index == 0:
					if source != "START": return "第一层只能连接起点。"
				else:
					var previous: Variant = graph.get_node(source)
					if previous == null or previous.layer_index != floor_index - 1 or not previous.next_node_ids.has(id): return "房间入边与出边不一致。"
				if not reached.has(source): return "房间无法从起点到达。"
				for value: int in recruitment_counts.get(source, []):
					var count: int = value + (1 if node.node_type == Room.NodeType.RECRUIT else 0)
					if not counts.has(count): counts.append(count)
			reached[id] = true
			recruitment_counts[id] = counts
			var outgoing: Dictionary = {}
			for target: String in node.next_node_ids:
				if outgoing.has(target): return "房间存在重复出边。"
				outgoing[target] = true
				if floor_index == 7:
					if target != "END": return "末层必须连接终点。"
				else:
					var next: Variant = graph.get_node(target)
					if next == null or next.layer_index != floor_index + 1 or not next.incoming_node_ids.has(id): return "非法跨层或不对称连接。"
		# 相邻房间的连线不能逆序交叉；允许共用起点或终点。
		if floor_index < 7:
			for left_lane: int in 2:
				for right_lane: int in range(left_lane + 1, 3):
					for a: String in graph.get_node(graph.layers[floor_index][left_lane]).next_node_ids:
						for b: String in graph.get_node(graph.layers[floor_index][right_lane]).next_node_ids:
							if graph.get_node(a).lane_index > graph.get_node(b).lane_index: return "地图连线存在交叉。"
	var has_three := false
	var has_none := false
	for id: String in graph.layers[7]:
		has_three = has_three or recruitment_counts[id].has(3)
		has_none = has_none or recruitment_counts[id].has(0)
	if not has_three or not has_none: return "地图必须同时允许三次招募及完全不招募。"
	if graph.visited_node_ids.size() > 8 or graph.completed_node_ids.size() > graph.visited_node_ids.size(): return "地下城访问记录数量无效。"
	if graph.visited_node_ids.size() != graph.completed_node_ids.size() + (0 if graph.current_node_id.is_empty() else 1): return "地下城存在未完成历史房间。"
	for index: int in graph.visited_node_ids.size():
		var node: Variant = graph.get_node(graph.visited_node_ids[index])
		if node == null or node.layer_index != index or not node.visited: return "地下城访问顺序无效。"
		if index > 0 and not graph.get_node(graph.visited_node_ids[index - 1]).next_node_ids.has(node.node_id): return "访问历史绕过了真实连接。"
		if index < graph.completed_node_ids.size() and graph.completed_node_ids[index] != node.node_id: return "地下城完成记录不一致。"
	if not graph.current_node_id.is_empty() and (graph.visited_node_ids.is_empty() or graph.visited_node_ids.back() != graph.current_node_id): return "地下城当前房间不属于路径。"
	for id: String in graph.nodes:
		var node: Variant = graph.get_node(id)
		if node.visited != graph.visited_node_ids.has(id) or node.selected != (id == graph.current_node_id): return "房间状态与路径记录不一致。"
	return ""

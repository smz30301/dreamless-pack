extends RefCounted

const RouteNode = preload("res://run/run_route_node_data.gd")
const Profile = preload("res://run/run_route_profile.gd")

var run_seed: int = 0
var route_profile: int = Profile.ROUTE_PROFILE_V1
var layers: Array = []
var nodes: Dictionary = {}
var current_node_id: String = ""
var visited_node_ids: Array[String] = []
var completed_node_ids: Array[String] = []
var validation_error: String = ""
var diagnostics: Dictionary = {}
var start_node: Dictionary = {}
var end_node: Dictionary = {}


func get_node(node_id: String) -> RouteNode:
	return nodes.get(node_id) as RouteNode


func get_available_node_ids() -> Array[String]:
	var available: Array[String] = []
	if not validation_error.is_empty() or not current_node_id.is_empty() or layers.is_empty():
		return available
	if completed_node_ids.is_empty():
		available.assign(layers[0])
	else:
		var previous := get_node(completed_node_ids.back())
		if previous != null:
			available.assign(previous.next_node_ids)
	if Profile.uses_dungeon(route_profile):
		available = available.filter(func(id: String) -> bool: return nodes.has(id))
	return available


func select_node(node_id: String) -> bool:
	if Profile.uses_dungeon(route_profile) and not validate().is_empty(): return false
	if not get_available_node_ids().has(node_id) or visited_node_ids.has(node_id):
		return false
	var node := get_node(node_id)
	if node == null:
		return false
	current_node_id = node_id
	node.visited = true
	node.selected = true
	visited_node_ids.append(node_id)
	return true


func complete_current_node() -> bool:
	var node := get_node(current_node_id)
	if node == null or not node.selected or not node.visited or completed_node_ids.has(current_node_id):
		return false
	if visited_node_ids.is_empty() or visited_node_ids.back() != current_node_id:
		return false
	completed_node_ids.append(current_node_id)
	node.selected = false
	current_node_id = ""
	return true


func validate() -> String:
	if route_profile == Profile.ROUTE_PROFILE_CAMPAIGN_V4:
		return preload("res://run/campaign_map_validator.gd").validate(self)
	if Profile.uses_dungeon(route_profile):
		return preload("res://run/dungeon_map_validator.gd").validate(self)
	if not Profile.is_valid(route_profile): return "路线配置版本无效。"
	if not validation_error.is_empty():
		return validation_error
	if layers.size() != 7 or nodes.size() != 14:
		return "分支路线必须包含七层，每层两个节点。"
	var known: Dictionary = {}
	var utility_types: Array = Profile.utility_pairs(route_profile)
	for layer_index: int in layers.size():
		if not layers[layer_index] is Array or layers[layer_index].size() != 2:
			return "路线层必须包含两个节点。"
		var actual_types: Array[int] = []
		for lane_index: int in 2:
			var id := String(layers[layer_index][lane_index])
			var node := get_node(id)
			if known.has(id) or node == null or node.node_id != id or id != "L%d_N%d" % [layer_index, lane_index]:
				return "路线节点 ID 无效或重复。"
			known[id] = true
			if node.layer_index != layer_index or node.lane_index != lane_index:
				return "路线节点的层或位置不一致。"
			if node.payload_id.is_empty() or node.display_name.is_empty():
				return "路线节点缺少内容或显示名。"
			var expected_next: Array = layers[layer_index + 1] if layer_index < 6 else []
			if node.next_node_ids != expected_next:
				return "路线节点只能连接下一层的两个节点。"
			if layer_index % 2 == 0:
				if node.node_type != RouteNode.NodeType.BATTLE:
					return "路线必须交替安排战斗与功能节点。"
			else:
				actual_types.append(node.node_type)
		if layer_index % 2 == 1:
			actual_types.sort()
			var expected_types: Array = utility_types[layer_index >> 1].duplicate()
			expected_types.sort()
			if actual_types != expected_types:
				return "功能层的节点类型组合不正确。"
	if visited_node_ids.size() > 7 or completed_node_ids.size() > visited_node_ids.size():
		return "路线访问记录数量无效。"
	if visited_node_ids.size() != completed_node_ids.size() + (0 if current_node_id.is_empty() else 1):
		return "路线存在未完成的历史节点。"
	if not current_node_id.is_empty() and (not nodes.has(current_node_id) or visited_node_ids.is_empty() or visited_node_ids.back() != current_node_id):
		return "路线当前节点不属于访问路径。"
	for index: int in visited_node_ids.size():
		var node := get_node(visited_node_ids[index])
		if node == null or node.layer_index != index or not node.visited:
			return "路线访问顺序必须逐层推进。"
		if index < completed_node_ids.size() and completed_node_ids[index] != node.node_id:
			return "路线完成记录与访问路径不一致。"
		if node.selected != (node.node_id == current_node_id):
			return "路线当前选中节点不一致。"
	for id: String in nodes:
		var node := get_node(id)
		if node.visited != visited_node_ids.has(id) or node.selected != (id == current_node_id):
			return "路线节点状态与访问记录不一致。"
	return ""


func export_data() -> Dictionary:
	var exported_nodes: Dictionary = {}
	for id: String in nodes:
		exported_nodes[id] = get_node(id).export_data()
	var data := {
		"run_seed": run_seed, "route_profile": route_profile, "layers": layers.duplicate(true), "nodes": exported_nodes,
		"current_node_id": current_node_id, "visited_node_ids": visited_node_ids.duplicate(),
		"completed_node_ids": completed_node_ids.duplicate(),
		"validation_error": validation_error, "diagnostics": diagnostics.duplicate(true),
	}
	if route_profile == Profile.ROUTE_PROFILE_DUNGEON_V3:
		data.merge({"start_node": start_node.duplicate(true), "end_node": end_node.duplicate(true),
			"route_seed": preload("res://run/run_seed.gd").route_graph_seed(run_seed)})
	return data

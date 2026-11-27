extends RefCounted

enum NodeType { BATTLE, REST, CARD_REWARD, TRAIT_REWARD, RECRUIT, EVENT, SHOP, ELITE_BATTLE, BOSS_BATTLE }

var node_id: String = ""
var node_type: NodeType = NodeType.BATTLE
var layer_index: int = 0
var lane_index: int = 0
var next_node_ids: Array[String] = []
var payload_id: String = ""
var display_name: String = ""
var preview_data: Dictionary = {}
var visited: bool = false
var selected: bool = false
var dungeon_node: bool = false
var room_seed: int = 0
var incoming_node_ids: Array[String] = []
var floor_index: int:
	get: return layer_index
var outgoing_node_ids: Array[String]:
	get: return next_node_ids.duplicate()
var visit_state: String:
	get: return "IN_PROGRESS" if selected else ("COMPLETED" if visited else "UNVISITED")


func export_data() -> Dictionary:
	var data := {
		"node_id": node_id, "node_type": node_type,
		"layer_index": layer_index, "lane_index": lane_index,
		"next_node_ids": next_node_ids.duplicate(),
		"payload_id": payload_id, "display_name": display_name,
		"preview_data": preview_data.duplicate(true),
		"visited": visited, "selected": selected,
	}
	if dungeon_node:
		data.merge({"floor_index": floor_index, "room_type": ["BATTLE", "CAMP", "CARD", "TRAIT", "RECRUIT", "EVENT", "SHOP", "ELITE_BATTLE", "BOSS_BATTLE"][node_type],
			"room_seed": room_seed, "incoming_node_ids": incoming_node_ids.duplicate(),
			"outgoing_node_ids": outgoing_node_ids, "visit_state": visit_state})
	return data

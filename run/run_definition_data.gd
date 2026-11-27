extends Resource

const Encounters = preload("res://encounters/encounter_manager.gd")

@export var run_definition_id: String = ""
@export var display_name: String = ""
@export var battle_nodes: Array[String] = []
@export var reward_after_battle: bool = true
@export var final_node_index: int = 3


func validate() -> String:
	if run_definition_id.strip_edges().is_empty() or display_name.strip_edges().is_empty():
		return "短 Run 路线必须有稳定 ID 和显示名。"
	if battle_nodes.size() != 4 or final_node_index != battle_nodes.size() - 1:
		return "Stage 12A 路线必须包含四场战斗，末节点索引为 3。"
	for id: String in battle_nodes:
		if not Encounters.ENCOUNTERS.any(func(definition: Resource) -> bool: return definition.encounter_id == id):
			return "短 Run 路线包含未知遭遇 ID：" + id
	return ""


func encounter_id_at(room_index: int) -> String:
	return battle_nodes[room_index] if room_index >= 0 and room_index < battle_nodes.size() else ""


func has_reward_after(room_index: int) -> bool:
	return reward_after_battle and room_index >= 0 and room_index < final_node_index


func export_data() -> Dictionary:
	return {
		"run_definition_id": run_definition_id,
		"display_name": display_name,
		"battle_nodes": battle_nodes.duplicate(),
		"reward_after_battle": reward_after_battle,
		"final_node_index": final_node_index,
	}

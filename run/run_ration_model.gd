extends RefCounted

const State = preload("res://run/run_state.gd")
const Profile = preload("res://run/run_route_profile.gd")

var state: State
var node_id: String = ""
var selected_ids: Array[String] = []
var _members: Array[Dictionary] = []
var _origin: Array[String] = []
var _food: int = -1


func _init(run_state: State) -> void:
	state = run_state


func begin(target: String) -> bool:
	if pending() or state == null or not Profile.uses_dungeon(state.route_profile) or state.supply.food >= state.route_food_cost(): return false
	if not state.start_ration_transaction(target): return false
	node_id = target
	_food = state.supply.food
	_origin = state.completed_node_ids
	for member: RefCounted in state.living_members(): _members.append(member.export_data())
	selected_ids.clear()
	return true


func pending() -> bool:
	return not node_id.is_empty()


func valid_pending() -> bool:
	if not pending() or not state.can_select_route_node(node_id) or state.supply.food != _food or state.completed_node_ids != _origin: return false
	var members: Array[Dictionary] = []
	for member: RefCounted in state.living_members(): members.append(member.export_data())
	return members == _members


func toggle_member(id: String) -> bool:
	if not valid_pending() or not state.active_party_member_ids.has(id): return false
	if selected_ids.has(id): selected_ids.erase(id)
	elif selected_ids.size() < max_fed(): selected_ids.append(id)
	else: return false
	return true


func max_fed() -> int:
	return floori(float(_food) / state.food_per_member())


func can_confirm() -> bool:
	return valid_pending() and selected_ids.size() == max_fed()


func confirm() -> bool:
	if not can_confirm() or not state.select_route_node_with_rations(node_id, selected_ids): return false
	cancel()
	return true


func cancel() -> bool:
	if not pending(): return false
	state.cancel_ration_transaction(node_id)
	node_id = ""
	selected_ids.clear()
	_members.clear()
	_origin.clear()
	_food = -1
	return true

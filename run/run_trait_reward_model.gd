extends RefCounted

const State = preload("res://run/run_state.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Character = preload("res://characters/character_data.gd")
const Traits = preload("res://traits/trait_catalog.gd")
const TraitData = preload("res://traits/trait_data.gd")
const Planner = preload("res://traits/trait_offer_planner.gd")
const Synergy = preload("res://run/run_offer_synergy.gd")
const Seeds = preload("res://run/run_seed.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const ResultData = preload("res://run/battle_result_data.gd")
const ContentAccess = preload("res://meta/meta_content_catalog.gd")

enum SelectionResult { INVALID, ADDED, NEEDS_REPLACEMENT }

var state: State
var candidate_pool: Array = []
var offers_cache: Dictionary = {}
var offer_history: Array[Dictionary] = []
var reward_generation_count: int = 0
var node_id: String = ""
var recipient_id: String = ""
var pending_trait_id: String = ""
var resolved: bool = false
var last_change: Dictionary = {}
var _pending_old_trait_id: String = ""


func _init(run_state: State, pool: Variant = null) -> void:
	state = run_state
	if pool == null:
		candidate_pool.assign(Traits.get_traits_by_scope(TraitData.AvailabilityScope.NORMAL_LIBRARY))
	elif pool is Array:
		candidate_pool = pool.duplicate()
	if state == null:
		return
	if state.trait_pool_snapshot() != null: candidate_pool = ContentAccess.filter_pool("traits", candidate_pool, state.trait_pool_snapshot())
	for entry: Dictionary in state.trait_offer_history:
		if not entry.get("node_id") is String or not entry.get("run_member_id") is String or not entry.get("plan") is Dictionary or not ResultData.is_plain(entry):
			continue
		var key := _offer_key(entry.node_id, entry.run_member_id)
		if offers_cache.has(key):
			continue
		offers_cache[key] = entry.plan.duplicate(true)
		offer_history.append(entry.duplicate(true))
		reward_generation_count = maxi(reward_generation_count, int(entry.get("generation_count", -1)) + 1)


func begin_node() -> bool:
	var node := _current_trait_node()
	var living := _living_normal_members()
	if node == null or living.is_empty():
		return false
	if node_id == node.node_id:
		return true
	node_id = node.node_id
	recipient_id = ""
	pending_trait_id = ""
	_pending_old_trait_id = ""
	resolved = false
	last_change.clear()
	for change: Dictionary in state.trait_reward_history:
		if change.get("node_id", "") == node_id:
			resolved = true
			recipient_id = String(change.get("run_member_id", ""))
			last_change = change.duplicate(true)
			return true
	if living.size() == 1:
		select_member(living[0].run_member_id)
	return true


func select_member(member_id: String) -> bool:
	if not _eligible() or not pending_trait_id.is_empty() or _member(member_id) == null:
		return false
	recipient_id = member_id
	get_offer()
	return true


func get_recipient() -> Member:
	return _member(recipient_id)


func get_offer(member_id: String = "") -> Dictionary:
	var id := recipient_id if member_id.is_empty() else member_id
	var key := _offer_key(node_id, id)
	if offers_cache.has(key):
		return offers_cache[key].duplicate(true)
	var member := _member(id)
	if not _eligible() or member == null:
		return {}
	var generation_count := reward_generation_count
	var reward_seed := Seeds.trait_reward_seed(state.run_seed, node_id, id, generation_count)
	if state.campaign != null: reward_seed = Seeds.campaign_domain_seed("TRAIT_REWARD", state.run_seed, state.campaign.current_chapter, "%s|%s|%d" % [node_id, id, generation_count])
	var plan := Planner.plan(candidate_pool, Synergy.build_context(state, id), reward_seed, member.trait_id, id)
	offers_cache[key] = plan.duplicate(true)
	var entry := {"node_id": node_id, "run_member_id": id, "generation_count": generation_count, "plan": plan.duplicate(true)}
	offer_history.append(entry.duplicate(true))
	state.trait_offer_history.append(entry.duplicate(true))
	reward_generation_count += 1
	return plan.duplicate(true)


func choose_trait(id: String) -> SelectionResult:
	if state != null and state.trait_pool_snapshot() != null and not state.trait_pool_snapshot().has(id): return SelectionResult.INVALID
	var member := get_recipient()
	if not _eligible() or member == null or not pending_trait_id.is_empty() or id == member.trait_id:
		return SelectionResult.INVALID
	if not Traits.is_equippable(Traits.get_trait(id)) or _selected_slot(id).is_empty():
		return SelectionResult.INVALID
	if not member.trait_id.is_empty():
		pending_trait_id = id
		_pending_old_trait_id = member.trait_id
		return SelectionResult.NEEDS_REPLACEMENT
	return SelectionResult.ADDED if _record_change("ADD", member, id) else SelectionResult.INVALID


func confirm_replacement() -> bool:
	if state != null and state.trait_pool_snapshot() != null and not state.trait_pool_snapshot().has(pending_trait_id): return false
	var member := get_recipient()
	if not _eligible() or member == null or pending_trait_id.is_empty() or member.trait_id.is_empty() or member.trait_id != _pending_old_trait_id:
		return false
	if member.trait_id == pending_trait_id or not Traits.is_equippable(Traits.get_trait(pending_trait_id)):
		return false
	return _record_change("REPLACE", member, pending_trait_id)


func cancel_replacement() -> void:
	if not _eligible():
		return
	pending_trait_id = ""
	_pending_old_trait_id = ""


func skip() -> bool:
	if not _eligible():
		return false
	var member := get_recipient()
	var before := member.trait_id if member != null else ""
	var node := _current_trait_node()
	last_change = {
		"type": "SKIP", "node_id": node_id, "layer_index": node.layer_index,
		"room_index": state.current_room_index, "run_member_id": recipient_id,
		"display_name": member.display_name if member != null else "未指定成员",
		"trait_id": "", "trait_display_name": "", "replaced_trait_id": "", "trait_before": before, "trait_after": before,
		"requested_role": "", "selected_role": "", "reward_seed": int(get_offer().get("seed", 0)),
	}
	state.trait_reward_history.append(last_change.duplicate(true))
	pending_trait_id = ""
	_pending_old_trait_id = ""
	resolved = true
	return true


func _current_trait_node() -> RouteNode:
	if state == null or state.run_phase != State.RunPhase.TRAIT_REWARD or state.route_graph == null:
		return null
	var node := state.route_graph.get_node(state.current_node_id)
	return node if node != null and node.node_type == RouteNode.NodeType.TRAIT_REWARD else null


func _living_normal_members() -> Array[Member]:
	var members: Array[Member] = []
	if state != null:
		for member: Member in state.living_members():
			if member.character_kind == Character.CharacterKind.NORMAL:
				members.append(member)
	return members


func _member(member_id: String) -> Member:
	for member: Member in _living_normal_members():
		if member.run_member_id == member_id:
			return member
	return null


func _eligible() -> bool:
	var node := _current_trait_node()
	if node == null or node.node_id != node_id or resolved or _living_normal_members().is_empty():
		return false
	for change: Dictionary in state.trait_reward_history:
		if change.get("node_id", "") == node_id:
			return false
	return true


func _selected_slot(id: String) -> Dictionary:
	for slot: Dictionary in get_offer().get("slots", []):
		if slot.get("trait_id", "") == id:
			return slot
	return {}


func _record_change(kind: String, member: Member, id: String) -> bool:
	var selected_slot := _selected_slot(id)
	if selected_slot.is_empty():
		return false
	var before := member.trait_id
	var node := _current_trait_node()
	member.trait_id = id
	last_change = {
		"type": kind, "node_id": node_id, "layer_index": node.layer_index,
		"room_index": state.current_room_index, "run_member_id": member.run_member_id, "display_name": member.display_name,
		"trait_id": id, "trait_display_name": Traits.get_trait(id).display_name,
		"replaced_trait_id": before if kind == "REPLACE" else "", "trait_before": before, "trait_after": id,
		"requested_role": selected_slot.get("requested_role", ""), "selected_role": selected_slot.get("selected_role", ""),
		"reward_seed": int(get_offer().get("seed", 0)),
	}
	state.trait_reward_history.append(last_change.duplicate(true))
	pending_trait_id = ""
	_pending_old_trait_id = ""
	resolved = true
	return true


static func _offer_key(route_node_id: String, member_id: String) -> String:
	return route_node_id + "|" + member_id

extends RefCounted

const State = preload("res://run/run_state.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Seeds = preload("res://run/run_seed.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Planner = preload("res://skills/skill_offer_planner.gd")
const RandomPlanner = preload("res://run/random_three_offer_planner.gd")
const OfferMode = preload("res://run/reward_offer_mode.gd")
const Synergy = preload("res://skills/skill_synergy.gd")

enum SelectionResult { INVALID, ADDED, NEEDS_REPLACEMENT }

var state: State
var candidate_pool: Array = []
var offers_cache: Dictionary = {}
var offer_history: Array[Dictionary] = []
var reward_generation_count: int = 0
var recipient_id: String = ""
var pending_skill_id: String = ""
var resolved: bool = false
var last_change: Dictionary = {}
var _active_room: int = -1


func _init(run_state: State, pool: Array) -> void:
	state = run_state
	candidate_pool = pool.duplicate()


func begin_reward() -> bool:
	if state.run_phase != State.RunPhase.SKILL_REWARD or not state.has_skill_reward(): return false
	if _active_room == state.current_room_index: return true
	_active_room = state.current_room_index
	recipient_id = ""
	pending_skill_id = ""
	resolved = false
	last_change.clear()
	if state.living_members().size() == 1:
		select_member(state.living_members()[0].run_member_id)
	return true


func _eligible() -> bool:
	return state.run_phase == State.RunPhase.SKILL_REWARD and _active_room == state.current_room_index and not resolved


func _member(id: String) -> Member:
	for member: Member in state.living_members():
		if member.run_member_id == id: return member
	return null


func get_recipient() -> Member:
	return _member(recipient_id)


func select_member(id: String) -> bool:
	if not _eligible() or not pending_skill_id.is_empty() or _member(id) == null: return false
	recipient_id = id
	get_offer(id)
	return true


func get_offer(id: String) -> Dictionary:
	var member := _member(id)
	if not _eligible() or member == null: return {}
	var key := "%d|%s" % [state.current_room_index, id]
	if not offers_cache.has(key):
		var generation_count := reward_generation_count
		var reward_seed := Seeds.reward_seed(state.run_seed, state.current_room_index, id, generation_count)
		if state.campaign != null: reward_seed = Seeds.campaign_domain_seed("REWARD", state.run_seed, state.campaign.current_chapter, "%s|%s|%d" % [state.completed_node_ids.back(), id, generation_count])
		var plan: Dictionary
		if state.reward_offer_mode == OfferMode.Mode.RANDOM_THREE:
			plan = RandomPlanner.plan_skills(candidate_pool, member.active_skill_ids, reward_seed, state.skill_pool_snapshot())
		else:
			plan = Planner.plan(candidate_pool, member.active_skill_ids, reward_seed, state.skill_pool_snapshot())
		offers_cache[key] = plan.duplicate(true)
		offer_history.append({"room_index": state.current_room_index, "run_member_id": id, "generation_count": generation_count, "reward_offer_mode": state.reward_offer_mode, "plan": plan.duplicate(true)})
		reward_generation_count += 1
	return offers_cache[key].duplicate(true)


func choose_skill(id: String) -> SelectionResult:
	var member := get_recipient()
	if not _eligible() or member == null or not pending_skill_id.is_empty(): return SelectionResult.INVALID
	var plan := get_offer(recipient_id)
	if not plan.get("ids", []).has(id) or member.active_skill_ids.has(id) or not Skills.is_equippable(Skills.get_skill(id)): return SelectionResult.INVALID
	var empty_slot := member.active_skill_ids.find("")
	if empty_slot < 0:
		pending_skill_id = id
		return SelectionResult.NEEDS_REPLACEMENT
	_record_change("ADD", member, id, empty_slot)
	return SelectionResult.ADDED


func confirm_replacement(slot_index: int) -> bool:
	var member := get_recipient()
	if not _eligible() or member == null or pending_skill_id.is_empty() or slot_index < 0 or slot_index >= member.active_skill_ids.size(): return false
	if member.active_skill_ids.has(pending_skill_id) or not get_offer(recipient_id).get("ids", []).has(pending_skill_id): return false
	_record_change("REPLACE", member, pending_skill_id, slot_index)
	return true


func cancel_replacement() -> void:
	if _eligible(): pending_skill_id = ""


func skip() -> bool:
	if not _eligible(): return false
	var member := get_recipient()
	var before: Array[String] = []
	if member != null: before.assign(member.active_skill_ids)
	last_change = {
		"type": "SKIP", "room_index": state.current_room_index, "run_member_id": recipient_id,
		"reward_offer_mode": state.reward_offer_mode,
		"display_name": member.display_name if member != null else "未指定成员",
		"skill_id": "", "replaced_skill_id": "", "slot_index": -1,
		"build_before": before, "build_after": before.duplicate(),
		"direct_edges_before": direct_edges(before), "direct_edges_after": direct_edges(before),
		"requested_role": "", "selected_role": "",
	}
	if member != null: member.skills_skipped += 1
	state.selected_rewards.append(last_change.duplicate(true))
	pending_skill_id = ""
	resolved = true
	return true


func _record_change(kind: String, member: Member, new_id: String, slot_index: int) -> void:
	var before := member.active_skill_ids.duplicate()
	var old_id := member.active_skill_ids[slot_index]
	var plan := get_offer(member.run_member_id)
	var role: Dictionary = {}
	for slot: Dictionary in plan.get("slots", []):
		if slot.skill_id == new_id: role = slot
	member.active_skill_ids[slot_index] = new_id
	member.skills_acquired += 1
	if kind == "REPLACE": member.skills_replaced += 1
	last_change = {
		"type": kind, "room_index": state.current_room_index, "run_member_id": member.run_member_id,
		"reward_offer_mode": state.reward_offer_mode,
		"display_name": member.display_name, "skill_id": new_id,
		"replaced_skill_id": old_id, "slot_index": slot_index,
		"build_before": before, "build_after": member.active_skill_ids.duplicate(),
		"direct_edges_before": direct_edges(before), "direct_edges_after": direct_edges(member.active_skill_ids),
		"requested_role": role.get("requested_role", ""), "selected_role": role.get("selected_role", ""),
		"reward_seed": plan.seed,
	}
	state.selected_rewards.append(last_change.duplicate(true))
	pending_skill_id = ""
	resolved = true


static func direct_edges(ids: Array) -> Array[Dictionary]:
	var definitions: Array = []
	for id: String in ids:
		var definition := Skills.get_skill(id)
		if definition != null: definitions.append(definition)
	return Synergy.get_direct_edges(definitions)

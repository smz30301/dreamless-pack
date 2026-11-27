extends RefCounted

const State = preload("res://run/run_state.gd")
const Member = preload("res://run/run_party_member_state.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Seeds = preload("res://run/run_seed.gd")
const Generator = preload("res://run/recruit_build_generator.gd")
const Candidate = preload("res://run/recruit_candidate_data.gd")
const Plain = preload("res://run/battle_result_data.gd")
const Opportunities = preload("res://run/recruitment_opportunity_model.gd")
const Profile = preload("res://run/run_route_profile.gd")

var state: State
var generator: Generator
var offers_cache: Dictionary = {}
var node_id: String = ""
var pending_candidate_id: String = ""
var pending_dismissed_member_id: String = ""
var resolved: bool = false
var last_change: Dictionary = {}
var generation_count: int = 0


func _init(run_state: State, build_generator: Generator = null) -> void:
	state = run_state
	generator = build_generator if build_generator != null else Generator.new(null, null, state.skill_pool_snapshot() if state != null else null, state.trait_pool_snapshot() if state != null else null)
	if state == null: return
	for entry: Dictionary in state.recruit_offer_history:
		if not Plain.is_plain(entry) or not entry.get("node_id") is String or not entry.get("plan") is Dictionary: continue
		var key: String = entry.get("source_id", entry.node_id)
		if offers_cache.has(key): continue
		offers_cache[key] = entry.plan.duplicate(true)
		generation_count = maxi(generation_count, int(entry.get("generation_count", -1)) + 1)


func begin_node() -> bool:
	if not state.active_recruitment_source.is_empty(): return _begin_opportunity()
	var node := _current_node()
	if node == null or state.living_members().is_empty(): return false
	if node_id != node.node_id:
		node_id = node.node_id
		pending_candidate_id = ""
		pending_dismissed_member_id = ""
		resolved = false
		last_change.clear()
	if not offers_cache.has(node_id):
		var recruit_seed := Seeds.recruit_offer_seed(state.run_seed, node_id, generation_count)
		if state.campaign != null: recruit_seed = Seeds.campaign_domain_seed("RECRUIT", state.run_seed, state.campaign.current_chapter, "%s|%d" % [node_id, generation_count])
		var plan: Dictionary
		if state.has_recruit_capacity() or replacement_enabled(): plan = generator.generate(state, recruit_seed, node_id, generation_count)
		else: plan = {"seed": recruit_seed, "candidates": [], "error": "", "full_party": true}
		offers_cache[node_id] = plan.duplicate(true)
		state.recruit_offer_history.append({"node_id": node_id, "generation_count": generation_count, "plan": plan.duplicate(true)})
		generation_count += 1
	for change: Dictionary in state.recruitment_history:
		if change.get("node_id", "") == node_id:
			resolved = true
			pending_candidate_id = ""
			pending_dismissed_member_id = ""
			last_change = change.duplicate(true)
			break
	return true


func opportunity() -> Dictionary:
	return state.recruit_opportunities.get(state.active_recruitment_source, {}) if state != null else {}


func cache_key() -> String:
	return state.active_recruitment_source if not opportunity().is_empty() else node_id


func _begin_opportunity() -> bool:
	var source := opportunity()
	var node := _current_node()
	if source.is_empty() or node == null or not source.eligibility or state.living_members().is_empty(): return false
	if node_id != node.node_id:
		node_id = node.node_id
		pending_candidate_id = ""
		pending_dismissed_member_id = ""
		last_change = {}
	var key := cache_key()
	if not offers_cache.has(key):
		offers_cache[key] = Opportunities.ensure_candidates(state, source)
		state.recruit_offer_history.append({"node_id": node_id, "source_id": source.source_id, "source_type": source.source_type, "generation_count": generation_count, "plan": offers_cache[key].duplicate(true)})
		generation_count += 1
	resolved = source.completed
	if resolved: last_change = source.recruitment_result.duplicate(true)
	return true


func get_offer() -> Dictionary:
	var key := cache_key()
	return offers_cache[key].duplicate(true) if offers_cache.has(key) else {}


func choose_candidate(id: String) -> bool:
	if not _eligible() or (not state.has_recruit_capacity() and not replacement_enabled()) or _candidate(id).is_empty(): return false
	pending_candidate_id = id
	pending_dismissed_member_id = ""
	return true


func replacement_enabled() -> bool:
	return state != null and Profile.uses_dungeon(state.route_profile)


func choose_dismissed_member(id: String) -> bool:
	if not _eligible() or not replacement_enabled() or state.living_members().size() != State.MAX_LIVING_MEMBERS or _candidate(pending_candidate_id).is_empty() or _active_member(id) == null: return false
	pending_dismissed_member_id = id
	return true


func reselect_dismissed_member() -> bool:
	if not _eligible() or pending_dismissed_member_id.is_empty(): return false
	pending_dismissed_member_id = ""
	return true


func _active_member(id: String) -> Member:
	for member: Member in state.living_members():
		if member.run_member_id == id: return member
	return null


func cancel() -> bool:
	if not _eligible() or pending_candidate_id.is_empty(): return false
	pending_candidate_id = ""
	pending_dismissed_member_id = ""
	return true


func confirm() -> bool:
	if not _eligible(): return false
	var candidate := _candidate(pending_candidate_id)
	if candidate.is_empty(): return false
	var full := state.living_members().size() == State.MAX_LIVING_MEMBERS
	var dismissed: Member
	if full:
		if not replacement_enabled(): return false
		dismissed = _active_member(pending_dismissed_member_id)
		if dismissed == null: return false
	elif not state.has_recruit_capacity() or not pending_dismissed_member_id.is_empty(): return false
	var ids: Array[String] = []
	ids.assign(candidate.active_skill_ids)
	if state.skill_pool_snapshot() != null:
		for id: String in ids:
			if not id.is_empty() and not state.skill_pool_snapshot().has(id): return false
	if state.trait_pool_snapshot() != null and not state.trait_pool_snapshot().has(candidate.trait_id): return false
	# Validate and construct before allocating an identity or changing the old member.
	var member := Member.create_from_persistent("PENDING_RECRUIT", candidate.persistent_dog, ids, candidate.trait_id) if candidate.has("persistent_dog") else Member.create_for_setup("PENDING_RECRUIT", candidate.template_id, ids, candidate.trait_id)
	if state.uses_individuals():
		if member == null or member.persistent_dog_id.is_empty(): return false
		for existing: Member in state.party_members:
			if existing.persistent_dog_id == member.persistent_dog_id: return false
	if member == null: return false
	var source := opportunity()
	if not source.is_empty():
		if not Opportunities.can_pay(state, source) or not state.supply.spend("COMPANION:" + source.source_id, "COMPANION_" + source.source_type, source.cost.food, source.cost.currency): return false
	member.run_member_id = state.allocate_member_id()
	member.source = "RECRUIT" if source.is_empty() else String(source.source_type)
	member.source_node_id = node_id
	member.joined_after_battle = state.current_room_index + 1
	var dismissed_snapshot: Dictionary = {}
	if dismissed != null:
		state.dismiss_member(dismissed, _current_node().layer_index)
		dismissed_snapshot = dismissed.export_data()
	state.party_members.append(member)
	_record("REPLACE" if full else "RECRUIT", candidate, member.run_member_id, dismissed_snapshot)
	return true


func skip() -> bool:
	if not _eligible(): return false
	_record("SKIP", {}, "")
	return true


func _candidate(id: String) -> Dictionary:
	for row: Dictionary in get_offer().get("candidates", []):
		if row.get("candidate_id", "") == id and Candidate.validate_data(row).is_empty(): return row
	return {}


func _current_node() -> RouteNode:
	if state == null or state.run_phase != State.RunPhase.RECRUITMENT or state.route_graph == null: return null
	var node := state.route_graph.get_node(state.current_node_id)
	if not opportunity().is_empty(): return node if node != null and opportunity().node_id == node.node_id else null
	return node if node != null and node.node_type == RouteNode.NodeType.RECRUIT else null


func _eligible() -> bool:
	var node := _current_node()
	if node == null or node.node_id != node_id or resolved or state.living_members().is_empty(): return false
	var source := opportunity()
	if not source.is_empty(): return source.eligibility and not source.completed
	return not state.recruitment_history.any(func(change: Dictionary) -> bool: return change.get("node_id", "") == node_id)


func _record(kind: String, candidate: Dictionary, member_id: String, dismissed: Dictionary = {}) -> void:
	var node := _current_node()
	last_change = {"type": kind, "node_id": node_id, "layer_index": node.layer_index,
		"after_battle": state.current_room_index + 1, "run_member_id": member_id,
		"candidate_id": candidate.get("candidate_id", ""), "candidate": candidate.duplicate(true),
		"recruit_seed": int(get_offer().get("seed", 0)), "living_count_after": state.living_members().size()}
	if not dismissed.is_empty():
		last_change["dismissed_member_id"] = dismissed.run_member_id
		last_change["dismissed_member"] = dismissed.duplicate(true)
	var source := opportunity()
	if not source.is_empty():
		last_change["source_id"] = source.source_id
		last_change["source_type"] = source.source_type
		last_change["cost"] = source.cost.duplicate(true) if kind != "SKIP" else {"food": 0, "currency": 0}
		source.completed = true
		source.recruitment_result = last_change.duplicate(true)
	state.recruitment_history.append(last_change.duplicate(true))
	pending_candidate_id = ""
	pending_dismissed_member_id = ""
	resolved = true

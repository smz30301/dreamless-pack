extends RefCounted

const State = preload("res://run/run_state.gd")
const Field = preload("res://run/run_save_fields.gd")
const Balance = preload("res://data/balance/balance_data_service.gd")
const Kennel = preload("res://meta/kennel_state.gd")
const Dogs = preload("res://meta/persistent_dog_service.gd")
const Persistence = preload("res://run/run_persistence.gd")
const Reward = preload("res://run/run_card_reward_model.gd")
const BattleSnapshot = preload("res://run/battle_save_snapshot.gd")
const MapSnapshot = preload("res://content_integration/map_checkpoint.gd")
const Content = preload("res://content_integration/battle_content.gd")
const Store = preload("res://content_integration/save_store.gd")
const START_SKILLS := [["heavy_blow", "arcane_bolt", ""], ["mend", "calm_rally", ""]]
const SNAPSHOT := {"state": TYPE_DICTIONARY, "members": TYPE_ARRAY, "deck": TYPE_DICTIONARY,
	"supply": TYPE_DICTIONARY, "selection": TYPE_DICTIONARY, "battle": TYPE_DICTIONARY, "map": TYPE_DICTIONARY}

var store: Store
var kennel: Dictionary = {}
var state: State
var reward: Reward
var selection: Dictionary = {}
var saved_battle: Dictionary = {}
var saved_map: Dictionary = {}
var error: String = ""


func _init(path: String = Store.DIRECTORY) -> void:
	store = Store.new(path)


func open() -> bool:
	if not Balance.prepare_runtime(): return _error(Balance.error_message)
	var profile := store.read_latest()
	if not store.error.is_empty(): return _error(store.error)
	if profile.is_empty():
		kennel = Kennel.defaults(true)
		var failure := Dogs.ensure_initialized(kennel)
		return checkpoint() if failure.is_empty() else _error(failure)
	var failure := Field.shape(profile, {"version": TYPE_INT, "kennel": TYPE_DICTIONARY, "run": TYPE_DICTIONARY}, "整合档案")
	if not failure.is_empty(): return _error(failure)
	if profile.version != 1: return _error("整合档案版本无效。")
	var reader := Kennel.new()
	if not reader.import_data(profile.kennel) or reader.data.kennel_version != Kennel.VERSION:
		return _error("整合犬舍档案不一致。")
	kennel = reader.data
	if profile.run.is_empty():
		if not kennel.individual_runs.values().all(func(row: Dictionary) -> bool: return row.settled):
			return _error("犬舍有未归档冒险，整合路线缺失。")
		return true
	return _load_run(profile.run)


func start(seed_value: int, ids: Array) -> bool:
	if state != null or ids.size() != 2 or ids[0] == ids[1]: return _error("请选择两只不同的待命小狗。")
	if seed_value < 0 or seed_value > 2147483647: return _error("Seed 超出范围。")
	var token := "INTEGRATION_" + Crypto.new().generate_random_bytes(16).hex_encode()
	var candidate := State.new(seed_value, token, State.OfferMode.Mode.RANDOM_THREE, State.RouteProfile.ROUTE_PROFILE_V1)
	for index: int in ids.size():
		var dog := Dogs.get_dog(kennel, ids[index])
		var skills: Array[String] = []
		skills.assign(START_SKILLS[index])
		var member := State.Member.create_from_persistent("RUN_DOG_%d" % (index + 1), dog, skills)
		if member == null: return _error("所选小狗当前不能出战。")
		candidate.party_members.append(member)
	candidate.survival_rules_version = 3
	candidate.individual_run_token = token
	candidate.run_phase = State.RunPhase.ROUTE_SELECTION
	candidate.route_graph = State.RouteGraph.new()
	state = candidate
	if not checkpoint():
		state = null
		return false
	return true


func begin_battle(map_id: String, enemy_ids: Array, seed_value: int) -> Node:
	if state == null or state.run_phase != State.RunPhase.ROUTE_SELECTION: return null
	var configured := {"map_id": map_id, "enemy_ids": enemy_ids.duplicate(), "seed": seed_value,
		"encounter_id": "INTEGRATION_BATTLE_%d" % (state.current_room_index + 1)}
	var failure := Content.selection_error(configured)
	if not failure.is_empty():
		_error(failure)
		return null
	var previous := selection
	selection = configured
	_set_node(false)
	state.run_phase = State.RunPhase.IN_BATTLE
	var prepared := Content.prepare(state, selection)
	if prepared.battle == null:
		state.run_phase = State.RunPhase.ROUTE_SELECTION
		selection = previous
		_clear_node()
		_error(prepared.error)
		return null
	error = ""
	return prepared.battle


func restore_battle() -> Node:
	if state == null or state.run_phase != State.RunPhase.IN_BATTLE or saved_battle.is_empty(): return null
	return Content.restore(state, selection, saved_battle, saved_map)


func settle(result: RefCounted) -> bool:
	if state == null or state.run_phase != State.RunPhase.IN_BATTLE: return _error("该战斗已经结算。")
	if not result.configuration_error.is_empty():
		state.run_phase = State.RunPhase.ROUTE_SELECTION
		_clear_node()
		return _error(result.configuration_error)
	var receipt := "VICTORY:" + state.current_node_id
	if result.result_type == "VICTORY" and not state.supply.can_grant(receipt, State.Survival.VICTORY_FOOD, State.Survival.VICTORY_CURRENCY):
		return _error("重复的测试战斗补给。")
	state.run_phase = State.RunPhase.BATTLE_RESULT
	var failure := Persistence.apply_result(state, result.export_data())
	if not failure.is_empty():
		state.run_phase = State.RunPhase.IN_BATTLE
		return _error(failure)
	var stored: Dictionary = state.completed_battles.back()
	stored["node_id"] = state.current_node_id
	stored["map_id"] = selection.map_id
	stored["seed"] = selection.seed
	stored["enemy_ids"] = selection.enemy_ids.duplicate()
	if result.result_type == "DEFEAT":
		state.transition_to(State.RunPhase.RUN_DEFEAT)
		_clear_node()
	else:
		state.supply.grant(receipt, "BATTLE_VICTORY", State.Survival.VICTORY_FOOD, State.Survival.VICTORY_CURRENCY)
		state.run_phase = State.RunPhase.CARD_REWARD
		_set_node(true)
		reward = Reward.new(state)
		if not reward.begin_node(): return _error("无法生成本场卡牌奖励。")
	return checkpoint()


func choose_card(id: String) -> bool:
	if reward == null or state.run_phase != State.RunPhase.CARD_REWARD: return false
	var accepted := reward.skip() if id.is_empty() else reward.choose_card(id)
	return checkpoint() if accepted else false


func return_to_route() -> bool:
	if state == null or state.run_phase != State.RunPhase.CARD_REWARD or reward == null or not reward.resolved:
		return _error("请先结算卡牌奖励。")
	state.current_room_index += 1
	state.transition_to(State.RunPhase.ROUTE_SELECTION)
	_clear_node()
	reward = null
	return checkpoint()


func dismiss(member_id: String) -> bool:
	if state == null or state.run_phase != State.RunPhase.ROUTE_SELECTION or state.living_members().size() < 2: return _error("至少保留一名可战斗成员。")
	for member: State.Member in state.living_members():
		if member.run_member_id != member_id: continue
		member.is_active = false
		member.departure_reason = "DISMISSED"
		state.recruitment_history.append({"dismissed_member_id": member_id, "node_id": "LEAVE_%d" % state.current_room_index, "chapter": 1})
		return checkpoint()
	return false


func finish() -> bool:
	if state == null or state.run_phase != State.RunPhase.ROUTE_SELECTION: return _error("请在整合路线结束测试。")
	state.transition_to(State.RunPhase.ABANDONED)
	if not state.completed_battles.is_empty(): state.run_outcome = "RETREATED"
	return checkpoint()


func new_session() -> bool:
	if state == null or state.run_outcome == "IN_PROGRESS": return false
	var candidate := kennel.duplicate(true)
	var failure := Dogs.ensure_minimum_departure(candidate)
	if not failure.is_empty(): return _error(failure)
	if not store.commit({"version": 1, "kennel": candidate, "run": {}}): return _error(store.error)
	kennel = candidate
	state = null
	selection = {}
	saved_battle = {}
	saved_map = {}
	reward = null
	error = ""
	return true


func checkpoint(battle: Node = null) -> bool:
	var run: Dictionary = {}
	var next_kennel := kennel.duplicate(true)
	if state != null:
		var battle_data: Dictionary = {}
		var map_data: Dictionary = {}
		if state.run_phase == State.RunPhase.IN_BATTLE:
			if not is_instance_valid(battle): return _error("当前战斗尚未到可保存阶段。")
			var failure := BattleSnapshot.safe_error(battle)
			if failure.is_empty(): failure = MapSnapshot.safe_error(battle.get_meta("lab_mechanism", null))
			if not failure.is_empty(): return _error(failure)
			battle_data = BattleSnapshot.capture(battle)
			map_data = MapSnapshot.capture(battle)
			failure = Content.checkpoint_error(state, selection, battle_data, map_data)
			if not failure.is_empty(): return _error(failure)
		var facts := state.export_data()
		var dog_error := Dogs.apply_run_checkpoint(next_kennel, state.individual_run_token, facts, battle_data) if state.run_outcome == "IN_PROGRESS" else Dogs.finish_run(next_kennel, state.individual_run_token, facts)
		if not dog_error.is_empty(): return _error(dog_error)
		var members: Array[Dictionary] = []
		for member: State.Member in state.party_members: members.append(Field.capture(member, Field.MEMBER))
		run = {"state": Field.capture(state, Field.RUN), "members": members, "deck": Field.capture(state.run_deck_state, Field.DECK),
			"supply": Field.capture(state.supply, Field.SUPPLY), "selection": selection.duplicate(true), "battle": battle_data, "map": map_data}
	if not store.commit({"version": 1, "kennel": next_kennel, "run": run}): return _error(store.error)
	kennel = next_kennel
	saved_battle = run.get("battle", {})
	saved_map = run.get("map", {})
	error = ""
	return true


func _load_run(saved: Dictionary) -> bool:
	var failure := Field.shape(saved, SNAPSHOT, "整合 Run")
	if not failure.is_empty(): return _error(failure)
	for field: String in ["state", "supply", "deck"]:
		var shape: Dictionary = {"state": Field.RUN, "supply": Field.SUPPLY, "deck": Field.DECK}[field]
		failure = Field.shape(saved[field], shape, field)
		if not failure.is_empty(): return _error(failure)
	var row: Dictionary = saved.state
	var phase: int = row.run_phase
	if phase not in [State.RunPhase.ROUTE_SELECTION, State.RunPhase.IN_BATTLE, State.RunPhase.CARD_REWARD, State.RunPhase.RUN_DEFEAT, State.RunPhase.ABANDONED]:
		return _error("整合 Run 不处于可恢复阶段。")
	if row.route_profile != State.RouteProfile.ROUTE_PROFILE_V1 or row.survival_rules_version != 3 or row._reward_offer_mode != State.OfferMode.Mode.RANDOM_THREE:
		return _error("整合 Run 使用了无效的规则配置。")
	var pending_reward := int(phase == State.RunPhase.CARD_REWARD or phase == State.RunPhase.RUN_DEFEAT)
	if row.current_room_index < 0 or row.completed_battles.size() != row.current_room_index + pending_reward:
		return _error("整合路线和战斗历史不一致。")
	if saved.members.size() != 2 or row.run_id != row.individual_run_token or not kennel.individual_runs.has(row.run_id):
		return _error("整合 Run 缺少两只独立个体或犬舍凭证。")
	if kennel.individual_runs[row.run_id].outcome != row.run_outcome or (row.run_outcome == "IN_PROGRESS") != (phase in [State.RunPhase.ROUTE_SELECTION, State.RunPhase.IN_BATTLE, State.RunPhase.CARD_REWARD]):
		return _error("整合 Run 和犬舍终局状态不一致。")
	if not Balance.validate_damage_profile(row.damage_profile).is_empty(): return _error("整合 Run 的伤害快照无效。")
	if not saved.selection.is_empty() or phase in [State.RunPhase.IN_BATTLE, State.RunPhase.CARD_REWARD]:
		failure = Content.selection_error(saved.selection)
		if not failure.is_empty(): return _error(failure)
	state = State.new(row.run_seed, row.run_id, row._reward_offer_mode, row.route_profile)
	Field.apply(state, row)
	Field.apply(state.supply, saved.supply)
	Field.apply(state.run_deck_state, saved.deck)
	if not state.supply.valid() or not state.run_deck_state.validate().is_empty(): return _error("整合 Run 的补给或牌库无效。")
	for entry: Variant in saved.members:
		failure = Field.shape(entry, Field.MEMBER, "整合成员")
		if not failure.is_empty(): return _error(failure)
		var member := State.Member.new()
		Field.apply(member, entry)
		if not member.validate_individual().is_empty() or member.current_hp < 0 or member.current_hp > int(member.stats_snapshot.max_hp):
			return _error("整合成员属性或生命状态无效。")
		state.party_members.append(member)
	state.route_graph = State.RouteGraph.new()
	selection = saved.selection.duplicate(true)
	if phase in [State.RunPhase.IN_BATTLE, State.RunPhase.CARD_REWARD]:
		if selection.encounter_id != "INTEGRATION_BATTLE_%d" % (state.current_room_index + 1): return _error("整合战斗身份无效。")
		_set_node(phase == State.RunPhase.CARD_REWARD)
	if phase == State.RunPhase.IN_BATTLE:
		failure = Content.checkpoint_error(state, selection, saved.battle, saved.map)
		if not failure.is_empty(): return _error(failure)
	elif not saved.battle.is_empty() or not saved.map.is_empty(): return _error("路线阶段包含未清理战斗。")
	failure = Dogs.restore_error(kennel, row.run_id, state.export_data(), saved.battle)
	if not failure.is_empty(): return _error(failure)
	if phase == State.RunPhase.CARD_REWARD:
		reward = Reward.new(state)
		if not reward.begin_node(): return _error("无法恢复卡牌候选。")
	saved_battle = saved.battle.duplicate(true)
	saved_map = saved.map.duplicate(true)
	return true


func _set_node(is_reward: bool) -> void:
	var node := State.RouteNode.new()
	node.node_id = "REWARD_%d" % (state.current_room_index + 1) if is_reward else selection.encounter_id
	node.node_type = State.RouteNode.NodeType.CARD_REWARD if is_reward else State.RouteNode.NodeType.BATTLE
	node.payload_id = "CARD_REWARD" if is_reward else selection.encounter_id
	node.display_name = "卡牌奖励" if is_reward else Content.map_by_id(selection.map_id).battlefield.display_name
	node.preview_data = {"battlefield_id": selection.map_id}
	state.route_graph.nodes = {node.node_id: node}
	state.route_graph.current_node_id = node.node_id


func _clear_node() -> void:
	state.route_graph.nodes.clear()
	state.route_graph.current_node_id = ""


func _error(message: String) -> bool:
	error = message
	return false

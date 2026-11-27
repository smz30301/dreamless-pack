extends Resource

const Diagnostics = preload("res://run/run_diagnostics.gd")
const State = preload("res://run/run_state.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Result = preload("res://run/battle_result_data.gd")
const Legacy = preload("res://tests/stage12a_metrics_checks.gd")
const NEW_METRICS: Array[String] = [
	"battle_nodes_visited", "rest_nodes_visited", "card_nodes_visited", "trait_nodes_visited",
	"cards_offered", "cards_offered_complement", "cards_offered_bridge", "cards_offered_wildcard",
	"cards_selected", "cards_skipped", "cards_selected_complement", "cards_selected_bridge", "cards_selected_wildcard",
	"traits_offered", "traits_offered_complement", "traits_offered_bridge", "traits_offered_wildcard",
	"traits_selected", "traits_replaced", "traits_skipped", "traits_selected_complement", "traits_selected_bridge", "traits_selected_wildcard",
	"rest_heal_single", "rest_stress_single", "rest_group", "rest_skipped", "hp_restored", "stress_removed",
]
var suite: Variant
var observations: Dictionary = {"controlled_record_replay_fixture": true, "natural_difficulty_inference": false}


func run(test_suite: Variant) -> void:
	suite = test_suite
	route_checks()
	replay_checks()
	suite.ecosystem_observations["branch_metrics_replay"] = observations.duplicate(true)


func visited_state(stop_layer: int) -> State:
	var state := State.new(42, "", preload("res://run/reward_offer_mode.gd").Mode.RANDOM_THREE, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	state.initialize_route_graph()
	var utility: Dictionary = {1: RouteNode.NodeType.REST, 3: RouteNode.NodeType.TRAIT_REWARD, 5: RouteNode.NodeType.CARD_REWARD}
	for layer: int in stop_layer + 1:
		var selected: String = ""
		for id: String in state.route_graph.get_available_node_ids():
			var node := state.route_graph.get_node(id)
			if layer % 2 == 0 or node.node_type == utility[layer]:
				selected = id
				break
		if not state.route_graph.select_node(selected): return state
		if layer < stop_layer: state.route_graph.complete_current_node()
	state.run_phase = State.RunPhase.ABANDONED
	return state


func route_checks() -> void:
	var diagnostics := Diagnostics.new()
	var fresh := State.new(42, "", preload("res://run/reward_offer_mode.gd").Mode.RANDOM_THREE, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	fresh.initialize_route_graph()
	var empty := diagnostics.rebuild(fresh, [], [])
	for field: String in NEW_METRICS:
		suite.check(empty.has(field) and empty[field] is int and empty[field] == 0, "New branch metric starts as an integer zero without any visits or rewards: " + field)
	for layer: int in [1, 3, 5, 6]:
		var state := visited_state(layer)
		var before := state.export_data()
		var metrics := diagnostics.rebuild(state, [], [])
		suite.check(state.route_graph.validate().is_empty() and not state.current_node_id.is_empty() and state.route_graph.completed_node_ids.size() == layer, "Controlled graph fixture has one selected but unfinished abandoned node at layer " + str(layer))
		suite.check(metrics.battle_nodes_visited == layer / 2 + 1 and metrics.rest_nodes_visited == 1 and metrics.trait_nodes_visited == (1 if layer >= 3 else 0) and metrics.card_nodes_visited == (1 if layer >= 5 else 0), "Node counters use actual visited IDs and include the currently abandoned Battle or Utility: " + str(layer))
		suite.check(metrics.battles_started == 0 and metrics.rooms_completed == 0 and state.export_data() == before, "Visiting a node does not invent Battle entries, completions or mutate Graph: " + str(layer))
		if layer == 6: observations["abandoned_full_path"] = {"visited_ids": state.visited_node_ids, "metrics": metrics}
	var no_graph := State.new(42, "", preload("res://run/reward_offer_mode.gd").Mode.RANDOM_THREE, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	var legacy := diagnostics.rebuild(no_graph, [], [])
	suite.check(NEW_METRICS.all(func(field: String) -> bool: return legacy[field] == 0), "Legacy Run state without a branch Graph retains zero branch counters")
	var null_metrics := diagnostics.rebuild(null, [], [])
	suite.check(NEW_METRICS.all(func(field: String) -> bool: return null_metrics[field] == 0) and Result.is_plain(null_metrics), "A null Run rebuild resets every branch metric and exports only plain values")


func offer(node_id: String, member_id: String, generation: int, roles: Array) -> Dictionary:
	var slots: Array[Dictionary] = []
	for role: String in roles:
		slots.append({"selected_role": role, "requested_role": "BRIDGE" if role == "WILDCARD" else role, "fallback": role == "WILDCARD"})
	return {"node_id": node_id, "run_member_id": member_id, "generation_count": generation, "plan": {"slots": slots}}


func add_histories(state: State) -> void:
	state.card_offer_history = [
		offer("CARD_A", "", 1, ["COMPLEMENT", "WILDCARD", "WILDCARD"]),
		offer("CARD_A", "", 2, ["WILDCARD"]), offer("CARD_B", "", 1, ["WILDCARD"]),
	]
	state.trait_offer_history = [
		offer("TRAIT_A", "RUN_DOG_1", 1, ["COMPLEMENT", "BRIDGE", "WILDCARD"]),
		offer("TRAIT_A", "RUN_DOG_2", 1, ["WILDCARD", "WILDCARD", "WILDCARD"]),
		offer("TRAIT_A", "RUN_DOG_1", 2, ["BRIDGE"]), offer("TRAIT_B", "RUN_DOG_1", 1, ["COMPLEMENT"]),
	]
	state.card_reward_history = [
		{"node_id": "CARD_A", "type": "ADD", "card_id": "distracting_bark", "requested_role": "BRIDGE", "selected_role": "WILDCARD"},
		{"node_id": "CARD_B", "type": "SKIP"},
	]
	state.trait_reward_history = [
		{"node_id": "TRAIT_A", "type": "REPLACE", "run_member_id": "RUN_DOG_1", "selected_role": "COMPLEMENT"},
		{"node_id": "TRAIT_B", "type": "ADD", "run_member_id": "RUN_DOG_2", "selected_role": "BRIDGE"},
		{"node_id": "TRAIT_C", "type": "SKIP"},
	]
	state.rest_history = [
		{"node_id": "REST_A", "type": "REST", "option_id": "HEAL_SINGLE", "hp_restored": 1, "stress_removed": 0, "member_changes": [{"run_member_id": "RUN_DOG_1", "hp_before": 9, "hp_after": 10, "stress_before": 0, "stress_after": 0, "hp_restored": 1, "stress_removed": 0}]},
		{"node_id": "REST_B", "type": "REST", "option_id": "STRESS_SINGLE", "hp_restored": 0, "stress_removed": 2, "member_changes": [{"run_member_id": "RUN_DOG_1", "hp_before": 10, "hp_after": 10, "stress_before": 2, "stress_after": 0, "hp_restored": 0, "stress_removed": 2}]},
		{"node_id": "REST_C", "type": "REST", "option_id": "GROUP", "hp_restored": 3, "stress_removed": 1, "member_changes": [{"run_member_id": "RUN_DOG_1", "hp_before": 8, "hp_after": 10, "stress_before": 1, "stress_after": 0, "hp_restored": 2, "stress_removed": 1}, {"run_member_id": "RUN_DOG_2", "hp_before": 9, "hp_after": 10, "stress_before": 0, "stress_after": 0, "hp_restored": 1, "stress_removed": 0}]},
		{"node_id": "REST_D", "type": "SKIP", "hp_restored": 0, "stress_removed": 0, "member_changes": []},
	]
	for history: Array in [state.card_offer_history, state.trait_offer_history, state.card_reward_history, state.trait_reward_history, state.rest_history]:
		var original := history.duplicate(true)
		for entry: Dictionary in original: history.append(entry.duplicate(true))


func replay_checks() -> void:
	var legacy := Legacy.new()
	legacy.suite = suite
	var state: State = legacy.completed_fixture()
	var entries: Array = legacy.entry_history(state)
	state.completed_battles[0]["debug_clear_used"] = true
	state.completed_battles[0]["debug_enemies_cleared"] = 3
	state.completed_battles[0].combat_diagnostics_snapshot.events.append({"kind": "DEBUG_CLEAR", "enemies_cleared": 3})
	var diagnostics := Diagnostics.new()
	var baseline := diagnostics.rebuild(state, [], entries)
	add_histories(state)
	var before := state.export_data()
	var entries_before := entries.duplicate(true)
	var metrics := diagnostics.rebuild(state, [], entries)
	suite.check(metrics.cards_offered == 5 and metrics.cards_offered_complement == 1 and metrics.cards_offered_bridge == 0 and metrics.cards_offered_wildcard == 4, "Card candidate replay counts unique node/generation slots using actual fallback roles, without inventing formal Bridge")
	suite.check(metrics.traits_offered == 8 and metrics.traits_offered_complement == 2 and metrics.traits_offered_bridge == 2 and metrics.traits_offered_wildcard == 4, "Trait replay distinguishes recipient and generation while ignoring cached duplicate offers")
	suite.check(metrics.cards_selected == 1 and metrics.cards_skipped == 1 and metrics.cards_selected_wildcard == 1 and metrics.cards_selected_complement == 0 and metrics.cards_selected_bridge == 0, "Card ADD and Skip count once per node, and a requested Bridge fallback is selected Wildcard")
	suite.check(metrics.traits_selected == 2 and metrics.traits_replaced == 1 and metrics.traits_skipped == 1 and metrics.traits_selected_complement == 1 and metrics.traits_selected_bridge == 1 and metrics.traits_selected_wildcard == 0, "Trait Replace counts once as both selected and replaced, independently from Add and Skip")
	suite.check(metrics.rest_heal_single == 1 and metrics.rest_stress_single == 1 and metrics.rest_group == 1 and metrics.rest_skipped == 1, "Each recorded Rest action or Skip counts once despite duplicate replay history")
	suite.check(metrics.hp_restored == 4 and metrics.stress_removed == 3, "Rest totals use actual clamped recovery records rather than theoretical percentages or per-member double counting")
	for field: String in baseline:
		if field in NEW_METRICS or field == "metric_definitions": continue
		suite.check(metrics[field] == baseline[field], "New reward and Rest replay preserves the existing combat/debug metric: " + field)
	suite.check(metrics.total_damage == 17 and metrics.total_damage_taken == 25 and metrics.total_stress_received == 5 and metrics.total_panics == 1 and metrics.debug_clear_count == 1 and metrics.debug_enemies_cleared == 3, "Rest and DebugClear do not create damage, healing combat events, Stress received or panic in the old verified fixture")
	suite.check(diagnostics.rebuild(state, [], entries) == metrics and state.export_data() == before and entries == entries_before and Result.is_plain(metrics), "New metric rebuild is idempotent, plain and read-only across all histories")
	var exposed := diagnostics.export_data()
	exposed.metric_definitions.hp_restored = "caller changed copy"
	exposed.member_metrics.RUN_DOG_1.damage_taken = 999
	exposed.cards_offered = 999
	suite.check(diagnostics.export_data() == metrics, "Nested definitions, members and new scalar fields are returned as independent caller copies")
	for field: String in ["nodes_visited", "cards_offered", "traits_offered", "reward_roles", "cards_selected", "traits_selected", "rest_actions", "hp_restored", "stress_removed"]:
		suite.check(metrics.metric_definitions.has(field) and not String(metrics.metric_definitions[field]).is_empty() and not String(metrics.metric_definitions[field]).contains("�"), "New metric definition is readable UTF-8 Chinese: " + field)
	observations["controlled_record_replay"] = metrics.duplicate(true)

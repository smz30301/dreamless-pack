extends Resource

const Helpers = preload("res://tests/stage12a_result_checks.gd")
const State = preload("res://run/run_state.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Generator = preload("res://run/run_route_graph_generator.gd")
const Seeds = preload("res://run/run_seed.gd")
const Setup = preload("res://run/battle_setup_data.gd")
const Result = preload("res://run/battle_result_data.gd")
const Battle = preload("res://scripts/battle_test.gd")
const Player = preload("res://scripts/test_unit.gd")
const Member = preload("res://run/run_party_member_state.gd")
var suite: Variant
var helpers: Resource
var observations: Dictionary = {"sample_type": "DEBUG_ASSISTED", "controlled_combat_fixture": true, "natural_difficulty_inference": false}


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	var before: Dictionary = suite.definitions_snapshot_12a()
	state_checks()
	await four_battle_checks()
	await defeat_checks()
	await abandon_checks()
	suite.check(suite.definitions_snapshot_12a() == before, "Run node selection, completion, abandonment and restart preserve all shared definitions")
	suite.ecosystem_observations["run_nodes"] = observations.duplicate(true)


func state_checks() -> void:
	var state := State.new(42, "", preload("res://run/reward_offer_mode.gd").Mode.RANDOM_THREE, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	state.party_members = helpers.members()
	suite.check(State.RunPhase.size() >= 14 and State.RunPhase.ROUTE_SELECTION == 10 and State.RunPhase.REST_NODE == 11 and State.RunPhase.CARD_REWARD == 12 and State.RunPhase.TRAIT_REWARD == 13, "RunState extends the ten legacy phases with four explicit node phases without renumbering them")
	suite.check(state.initialize_route_graph().is_empty() and state.route_graph != null and state.route_graph.validate().is_empty(), "Setup initializes a valid local route graph")
	var initial: Dictionary = state.export_data()
	suite.check(state.initialize_route_graph().is_empty() and state.export_data() == initial, "Repeated Setup initialization is idempotent and does not regenerate or reroll the graph")
	suite.check(state.transition_to(State.RunPhase.READY) and not state.transition_to(State.RunPhase.ENTERING_BATTLE) and state.transition_to(State.RunPhase.ROUTE_SELECTION), "A graph Run must select a route node before it can enter Battle")
	var invalid_before: Dictionary = state.export_data()
	suite.check(not state.select_route_node("UNKNOWN") and not state.select_route_node("L2_N0") and not state.complete_route_node() and state.export_data() == invalid_before, "Unknown, future-layer and completion-without-selection requests leave all Run data unchanged")
	var first_id: String = state.route_graph.get_available_node_ids()[0]
	var encounter: String = state.route_graph.get_node(first_id).payload_id
	suite.check(state.select_route_node(first_id) and state.run_phase == State.RunPhase.ENTERING_BATTLE and state.current_node_id == first_id and state.current_room_index == 0 and state.current_encounter_id() == encounter and state.has_skill_reward(), "Battle selection locks its node and resolves the encounter from the selected graph payload")
	var selected: Dictionary = state.export_data()
	suite.check(not state.select_route_node(first_id) and not state.select_route_node("L0_N1") and not state.complete_route_node() and not state.initialize_route_graph().is_empty() and state.export_data() == selected, "Selected Battle cannot be reentered, switched, prematurely completed or regenerated")
	suite.check(state.transition_to(State.RunPhase.IN_BATTLE) and not state.complete_route_node() and state.transition_to(State.RunPhase.BATTLE_RESULT), "Battle node completion requires the explicit result phase")
	var details := {"result_type": "VICTORY", "nested": [1]}
	suite.check(state.complete_route_node(details) and state.current_node_id.is_empty() and state.completed_node_ids == [first_id] and state.node_history.size() == 1 and not state.complete_route_node(details), "Result commits one completed Battle node and rejects duplicate completion")
	details.nested[0] = 99
	suite.check(state.node_history[0].details.nested == [1], "Node history owns a deep copy of its completion facts")
	suite.check(state.transition_to(State.RunPhase.SKILL_REWARD) and not state.transition_to(State.RunPhase.ADVANCING) and not state.select_route_node("L1_N0") and state.transition_to(State.RunPhase.ROUTE_SELECTION), "Graph Runs resolve Skill Reward before returning to route selection and cannot use legacy automatic advancement")
	var utility_id: String = state.route_graph.get_available_node_ids()[0]
	var utility: RouteNode = state.route_graph.get_node(utility_id)
	suite.check(state.select_route_node(utility_id) and state.run_phase == utility_phase(utility.node_type) and state.current_room_index == 0 and state.current_encounter_id().is_empty(), "Utility selection enters its explicit phase without incrementing the Battle index or creating an encounter")
	var before_bad_details: Dictionary = state.export_data()
	var runtime_reference := RefCounted.new()
	suite.check(not state.complete_route_node({"runtime": runtime_reference}) and state.export_data() == before_bad_details, "Node history rejects runtime references atomically")
	suite.check(state.complete_route_node({"type": "SKIP"}) and state.run_phase == utility_phase(utility.node_type) and state.transition_to(State.RunPhase.ROUTE_SELECTION), "Data-level node completion and controller phase advancement remain separate operations")
	var visited: Array[String] = state.visited_node_ids
	visited.clear()
	var completed: Array[String] = state.completed_node_ids
	completed.clear()
	var snapshot: Dictionary = state.export_data()
	snapshot.node_history.clear()
	snapshot.route_graph.layers[0].clear()
	suite.check(state.visited_node_ids.size() == 2 and state.completed_node_ids.size() == 2 and state.node_history.size() == 2 and state.route_graph.layers[0].size() == 2 and Result.is_plain(state.export_data()), "Read-only route history views and exported nested data cannot mutate live node progression")


func utility_phase(kind: int) -> int:
	return {RouteNode.NodeType.REST: State.RunPhase.REST_NODE, RouteNode.NodeType.CARD_REWARD: State.RunPhase.CARD_REWARD, RouteNode.NodeType.TRAIT_REWARD: State.RunPhase.TRAIT_REWARD}.get(kind, -1)


func choose_available(screen: Node, kind: int, lane: int = -1) -> String:
	for id: String in screen.run_state.route_graph.get_available_node_ids():
		var node: RouteNode = screen.run_state.route_graph.get_node(id)
		if node.node_type == kind and (lane < 0 or node.lane_index == lane):
			return id
	return ""


func party_facts(state: State) -> Array[Dictionary]:
	var facts: Array[Dictionary] = []
	for member: Member in state.party_members:
		facts.append({"id": member.run_member_id, "hp": member.current_hp, "stress": member.current_stress, "alive": member.is_alive, "skills": member.active_skill_ids.duplicate(), "trait": member.trait_id})
	return facts


func click_button(button: Button, label: String) -> void:
	suite.check(button != null and button.is_visible_in_tree() and not button.disabled and suite.root.get_visible_rect().encloses(button.get_global_rect()), "Node flow clicks a visible enabled real UI button: " + label)
	if button == null or not button.is_visible_in_tree() or button.disabled: return
	await suite.click_at(button.get_global_rect().get_center())
	await suite.process_frame


func start_route(screen: Node, seed_value: int = 42) -> bool:
	var started: bool = screen.start_run(seed_value, helpers.members())
	suite.check(started and screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.battle == null and screen.run_state.current_node_id.is_empty() and screen.run_state.route_graph.get_available_node_ids().size() == 2 and screen.started_entries.is_empty(), "Start presents an unselected first route layer without silently creating Battle")
	return started


func select_battle(screen: Node, lane: int = 0) -> Battle:
	var id: String = choose_available(screen, RouteNode.NodeType.BATTLE, lane)
	suite.check(not id.is_empty() and screen.select_route_node(id), "Route API explicitly selects a currently available Battle: " + id)
	if screen.battle == null: return null
	var battle: Battle = screen.battle
	var state: State = screen.run_state
	var setup: Setup = Setup.from_state(state) as Setup
	suite.check(state.run_phase == State.RunPhase.IN_BATTLE and state.current_node_id == id and battle.encounter_data.encounter_id == state.current_encounter_id() and setup.encounter_id == state.current_encounter_id() and setup.seed == Seeds.battle_seed(state.run_seed, state.current_room_index) and battle.debug_fixed_seed == setup.seed, "BattleSetup and actual Battle use the selected payload and the Battle ordinal seed")
	for member: Member in state.party_members:
		var actor: Player = battle.grid.get_node_or_null(NodePath(member.run_member_id)) as Player
		if member.is_alive:
			suite.check(actor != null and actor.hp == member.current_hp and actor.stress == member.current_stress and actor.ap == actor.max_ap and actor.statuses.entries.is_empty() and actor.skill_cooldowns.is_empty(), "Incoming living member preserves Run HP/Stress and receives fresh combat runtime: " + member.run_member_id)
		else:
			suite.check(actor == null, "A dead Run member does not reappear in a selected Battle: " + member.run_member_id)
	var before: Dictionary = state.export_data()
	suite.check(not screen.select_route_node(id) and not screen.select_route_node("L6_N0") and not screen.finish_utility_node() and not screen.advance_room() and state.export_data() == before, "An active Battle rejects duplicate selection, layer jumps, Utility completion and automatic advancement")
	return await helpers.bind_battle(screen)


func clear_battle(screen: Node, label: String) -> Dictionary:
	var battle: Battle = screen.battle
	var receipts: Array[Result] = []
	var source_id: int = battle.get_instance_id()
	var source_generation: int = screen.generation
	battle.battle_finished.connect(func(result: RefCounted) -> void:
		receipts.append(result as Result)
		screen._on_battle_finished(result, battle, source_generation))
	var completed_before: int = screen.run_state.completed_battles.size()
	await click_button(screen.debug_clear_button, "Debug Clear " + label)
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	suite.check(receipts.size() == 1 and not is_instance_valid(battle) and screen.battle == null and screen.run_state.completed_battles.size() == completed_before + 1, "One debug button action produces one result commit and releases the old Battle: " + label)
	if receipts.is_empty(): return {}
	var snapshot: Dictionary = receipts[0].export_data()
	var committed: Dictionary = screen.run_state.export_data()
	screen._release_finished_battle(source_id, source_generation)
	screen._on_battle_finished(receipts[0], null, source_generation)
	suite.check(screen.run_state.export_data() == committed and snapshot == screen.last_battle_result and Result.is_plain(snapshot), "Stale result/release callbacks cannot replay a completed graph Battle: " + label)
	return snapshot


func skip_skill_to_route(screen: Node) -> bool:
	suite.check(screen.run_state.run_phase == State.RunPhase.SKILL_REWARD and screen.battle == null and screen.reward_ui.visible and not screen.reward_model.resolved and not screen.advance_room() and not screen.select_route_node("L1_N0"), "Nonfinal Battle waits for its existing unresolved Skill Reward before route choice")
	await click_button(screen.reward_ui.skip_button, "Skill Reward Skip")
	await click_button(screen.reward_ui.next_button, "Skill Reward return to route")
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.battle == null and not screen.reward_ui.visible and not screen.advance_room(), "Explicit Next returns to the next route layer without entering Battle or advancing twice")
	return screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION


func complete_utility_skip(screen: Node, kind: int) -> bool:
	var id: String = choose_available(screen, kind)
	var previous_room: int = screen.run_state.current_room_index
	var facts: Array[Dictionary] = party_facts(screen.run_state)
	suite.check(not id.is_empty() and screen.select_route_node(id) and screen.run_state.run_phase == utility_phase(kind) and screen.battle == null and screen.run_state.current_node_id == id and screen.run_state.current_room_index == previous_room, "Explicit Utility choice enters its own phase without creating Battle or changing Battle ordinal: " + id)
	var before: Dictionary = screen.run_state.export_data()
	suite.check(not screen.select_route_node(id) and not screen.advance_room() and not screen.enter_battle() and screen.run_state.export_data() == before, "Locked Utility rejects reentry, Skill advancement and Battle creation")
	var completed: bool = resolve_current_utility_skip(screen)
	suite.check(completed and screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.run_state.current_node_id.is_empty() and screen.battle == null and party_facts(screen.run_state) == facts and screen.run_state.current_room_index == previous_room, "Explicit Utility Skip completes one node without automatic HP, Stress or Build recovery: " + id)
	var after: Dictionary = screen.run_state.export_data()
	suite.check(not screen.finish_utility_node({"type": "SKIP"}) and not screen.select_route_node(id) and screen.run_state.export_data() == after, "Completed Utility cannot be resolved twice or revisited: " + id)
	return completed


func resolve_current_utility_skip(screen: Node) -> bool:
	if screen.run_state.run_phase == State.RunPhase.CARD_REWARD:
		if not screen.skip_card_reward(): return false
	if screen.run_state.run_phase == State.RunPhase.TRAIT_REWARD:
		if not screen.skip_trait_reward(): return false
	if screen.run_state.run_phase == State.RunPhase.REST_NODE:
		if not screen.skip_rest_node(): return false
	return screen.finish_utility_node({"type": "SKIP"})


func four_battle_checks() -> void:
	var screen: Node = await helpers.fresh()
	if not await start_route(screen): return
	var initial_graph: Dictionary = screen.run_state.route_graph.export_data()
	var sequence: Array[String] = []
	var snapshots: Array[Dictionary] = []
	for room: int in 4:
		var battle: Battle = await select_battle(screen, room % 2)
		if battle == null:
			suite.check(false, "Four-Battle graph flow has a selected Battle: " + str(room))
			return
		suite.check(screen.run_state.current_room_index == room and screen.run_state.completed_battles.size() == room and screen.started_entries.size() == room + 1 and screen.run_state.has_skill_reward() == (room < 3), "Battle ordinal advances only when selecting the corresponding Battle layer: " + str(room))
		sequence.append(battle.encounter_data.encounter_id)
		if room == 0:
			battle.player_units[0].take_damage(3)
			battle.player_units[0].stress = 3
		elif room == 1:
			var fallen: Player = battle.grid.get_node("RUN_DOG_2") as Player
			fallen.take_damage(fallen.hp)
		if room > 0:
			var survivor: Player = battle.grid.get_node("RUN_DOG_1") as Player
			suite.check(survivor.hp == 9 and survivor.stress == 3, "Neither route selection nor Utility Skip automatically restores HP or Stress: " + str(room))
		if room > 1: suite.check(battle.player_units.size() == 1 and not screen.run_state.party_members[1].is_alive and screen.run_state.party_members[1].current_hp == 0, "A single surviving dog continues later Battle nodes without resurrection")
		snapshots.append(await clear_battle(screen, "room " + str(room + 1)))
		if room < 3:
			if not await skip_skill_to_route(screen): return
			if not complete_utility_skip(screen, [RouteNode.NodeType.REST, RouteNode.NodeType.TRAIT_REWARD, RouteNode.NodeType.CARD_REWARD][room]): return
	var state: State = screen.run_state
	suite.check(state.run_phase == State.RunPhase.RUN_VICTORY and state.completed_battles == snapshots and state.completed_battles.size() == 4 and state.node_history.size() == 7 and state.visited_node_ids.size() == 7 and state.completed_node_ids == state.visited_node_ids and state.route_graph.get_available_node_ids().is_empty(), "Four selected Battle victories and three selected Utility completions finish exactly one seven-node Run")
	suite.check(state.selected_rewards.size() == 3 and state.selected_rewards.all(func(row: Dictionary) -> bool: return row.type == "SKIP") and screen.result_ui.visible and not screen.reward_ui.visible and screen.battle == null and not screen.advance_room() and not screen.select_route_node("L6_N0") and not screen.finish_utility_node(), "Final Battle goes directly to Victory with exactly three Skill Rewards and rejects all further node input")
	suite.check(state.party_members[0].current_hp == 9 and state.party_members[0].current_stress == 3 and state.party_members[0].battles_survived == 4 and state.party_members[1].current_hp == 0 and not state.party_members[1].is_alive and state.debug_assisted and state.debug_clear_count == 4 and Result.is_plain(screen.summary_data()), "Final Summary retains attrition, death, survival history and explicit debug assistance as plain facts")
	observations["complete_run"] = {"seed": state.run_seed, "battle_sequence": sequence, "node_history": state.node_history.duplicate(true), "party": party_facts(state), "debug_clear_count": state.debug_clear_count}
	suite.check(screen.restart_same_seed() and screen.run_state.run_phase == State.RunPhase.SETUP and screen.run_state.completed_battles.is_empty() and screen.run_state.selected_rewards.is_empty() and screen.run_state.node_history.is_empty() and screen.run_state.visited_node_ids.is_empty() and not screen.run_state.debug_assisted and screen.run_state.debug_clear_count == 0 and screen.started_entries.is_empty() and screen.reward_model.offer_history.is_empty(), "Same-seed restart clears route, result, reward, debug and lifecycle history before Setup")
	suite.check(screen.run_state.party_members.all(func(member: Member) -> bool: return member.is_alive and member.current_stress == 0 and member.active_skill_ids[2].is_empty()) and screen.run_state.party_members[0].current_hp == 12 and screen.run_state.party_members[1].current_hp == 8, "Restart restores both initial living members at formal HP and zero Stress")
	await click_button(screen.setup_ui.start_button, "restart same-seed Setup Start")
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.battle == null and screen.run_state.route_graph.export_data() == initial_graph, "Same-seed Setup Start reproduces the original unvisited route and waits for a new manual node choice")


func defeat_checks() -> void:
	var screen: Node = await helpers.fresh()
	if not await start_route(screen, 43): return
	var battle: Battle = await select_battle(screen)
	if battle == null: return
	for actor: Player in battle.player_units.duplicate(): actor.take_damage(actor.hp)
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	suite.check(screen.run_state.run_phase == State.RunPhase.RUN_DEFEAT and screen.battle == null and screen.run_state.living_members().is_empty() and screen.run_state.completed_battles.size() == 1 and screen.run_state.selected_rewards.is_empty() and screen.run_state.node_history.size() == 1 and screen.result_ui.visible and not screen.run_state.debug_assisted, "Party wipe at a selected Battle creates one DEFEAT result and final Summary without a reward or debug label")
	suite.check(not screen.select_route_node("L1_N0") and not screen.finish_utility_node() and not screen.advance_room() and not screen.enter_battle(), "Defeat blocks every route, Utility, Skill and Battle command")
	observations["controlled_defeat"] = {"phase": screen.run_state.run_phase, "debug_assisted": screen.run_state.debug_assisted, "completed_battles": screen.run_state.completed_battles.size()}


func reach_utility(screen: Node, kind: int) -> bool:
	for step: int in 3:
		var battle: Battle = await select_battle(screen)
		if battle == null: return false
		await clear_battle(screen, "abandon preparation " + str(step))
		if not await skip_skill_to_route(screen): return false
		var id: String = choose_available(screen, kind)
		if not id.is_empty(): return screen.select_route_node(id)
		var alternative: String = screen.run_state.route_graph.get_available_node_ids()[0]
		if not screen.select_route_node(alternative) or not resolve_current_utility_skip(screen): return false
	return false


func abandon_checks() -> void:
	var rows: Array[Dictionary] = []
	for kind: int in [-1, RouteNode.NodeType.REST, RouteNode.NodeType.CARD_REWARD, RouteNode.NodeType.TRAIT_REWARD]:
		var screen: Node = await helpers.fresh()
		if not await start_route(screen, 44): return
		if kind >= 0 and not await reach_utility(screen, kind):
			suite.check(false, "Abandon fixture reaches Utility phase: " + str(kind))
			continue
		var phase: int = screen.run_state.run_phase
		var facts: Array[Dictionary] = party_facts(screen.run_state)
		var visited: Array[String] = screen.run_state.visited_node_ids
		suite.check(screen.request_abandon() and screen.abandon_confirmation.visible and not screen.select_route_node("L0_N0"), "Every new route/Utility phase supports an explicit modal abandonment request: " + str(phase))
		suite.check(screen.confirm_abandon() and screen.run_state.run_phase == State.RunPhase.ABANDONED and screen.result_ui.visible and screen.battle == null and party_facts(screen.run_state) == facts and screen.run_state.visited_node_ids == visited, "Abandonment ends the Run without healing, completing an unfinished node or changing its selected path: " + str(phase))
		suite.check(not screen.confirm_abandon() and not screen.finish_utility_node() and not screen.select_route_node("L2_N0") and not screen.advance_room() and not screen.enter_battle(), "Abandoned node phase rejects duplicate confirmation and later progression: " + str(phase))
		rows.append({"abandoned_from_phase": phase, "visited_nodes": visited.duplicate(), "completed_nodes": screen.run_state.completed_node_ids, "node_history": screen.run_state.node_history.duplicate(true)})
	observations["abandon_cases"] = rows

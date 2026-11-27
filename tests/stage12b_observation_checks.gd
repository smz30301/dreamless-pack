extends Resource

const Helpers = preload("res://tests/stage12a_result_checks.gd")
const CardChecks = preload("res://tests/stage12b_cards_checks.gd")
const RouteChecks = preload("res://tests/stage12b_ui_checks.gd")
const Integration = preload("res://tests/stage12b_integration_checks.gd")
const State = preload("res://run/run_state.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Result = preload("res://run/battle_result_data.gd")
const Battle = preload("res://scripts/battle_test.gd")
const Player = preload("res://scripts/test_unit.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Initiative = preload("res://scripts/initiative_entry.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const RUN_COUNT: int = 35
const RESTART_COUNT: int = 30
var suite: Variant
var helpers: Resource
var buttons: Resource
var route_checks: Resource
var integration: Resource
var counts: Dictionary = {"runs_completed": 0, "battle_created": 0, "battle_freed": 0, "utility_entered": 0, "utility_completed": 0, "debug_clear_victories": 0, "debug_clear_to_next_battle": 0, "same_seed_restarts": 0, "pending_timer_clears": 0, "pending_timer_abandons": 0, "single_survivor_battles": 0}
var roles: Dictionary = {"skills": {}, "cards": {}, "traits": {}, "rest": {}}
var owned_node_counts: Dictionary = {}
var observations: Dictionary = {"sample_type": "DEBUG_ASSISTED_AND_CONTROLLED_LIFECYCLE", "natural_difficulty_inference": false, "natural_runs": [], "debug_assisted_runs": [], "controlled_runs": []}


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	buttons = CardChecks.new()
	buttons.suite = suite
	buttons.helpers = helpers
	route_checks = RouteChecks.new()
	route_checks.suite = suite
	route_checks.helpers = helpers
	route_checks.buttons = buttons
	integration = Integration.new()
	integration.suite = suite
	integration.helpers = helpers
	integration.buttons = buttons
	var before: Dictionary = suite.definitions_snapshot_12a()
	for index: int in RUN_COUNT: await observe_actual_run(index)
	suite.check(counts.runs_completed == 35 and counts.battle_created == 170 and counts.battle_freed == 170 and counts.utility_entered == 105 and counts.utility_completed == 105 and counts.debug_clear_victories == 140 and counts.debug_clear_to_next_battle == 105 and counts.same_seed_restarts == 30, "Actual lifecycle stress executes thirty-five complete Runs, thirty restarts, 170 Battle create/free pairs, 105 Utility completions and 105 clear-to-next-Battle flows")
	suite.check(counts.pending_timer_clears == 10 and counts.pending_timer_abandons == 10 and observations.natural_runs.is_empty() and observations.debug_assisted_runs.size() == 35 and observations.controlled_runs.size() == 30, "Timer stress and observation labels record ten pending clears, ten pending abandons, thirty-five debug Runs and thirty controlled lifecycle samples without a natural-win claim")
	suite.check(suite.definitions_snapshot_12a() == before, "All real lifecycle and growth observations preserve the complete shared resource snapshot")
	observations["counts"] = counts.duplicate(true)
	observations["selection_counts"] = roles.duplicate(true)
	observations["stable_owned_node_counts"] = owned_node_counts.duplicate(true)
	observations["evidence_boundary"] = "自然玩家样本为0。35个完整Run使用一键清场，30个额外首战用于重开与放弃生命周期检查；受控伤害和Timer夹具均明确标注，不可用于自然胜率或数值平衡结论。"
	suite.ecosystem_observations["branch_run_observation"] = observations.duplicate(true)


func click(button: Button, label: String, scroll: ScrollContainer = null) -> void:
	await integration.click(button, "Observation " + label, scroll)


func initial_party() -> Array[Member]:
	var party: Array[Member] = helpers.members("HUSKY", "GERMAN_SHEPHERD")
	party[0].trait_id = "anchor_stance"
	return party


func record_selection(axis: String, change: Dictionary) -> void:
	var kind: String = String(change.get("option_id", "")) if axis == "rest" and change.get("type", "") != "SKIP" else String(change.get("type", "UNKNOWN"))
	roles[axis][kind] = int(roles[axis].get(kind, 0)) + 1
	var role: String = String(change.get("selected_role", ""))
	if not role.is_empty(): roles[axis][role] = int(roles[axis].get(role, 0)) + 1


func stable_nodes(screen: Node, signature: String) -> void:
	signature += "|phase=%d|skill_members=%d|skill_offers=%d|skill_replacements=%d|node_members=%d|node_choices=%d|route_nodes=%d" % [screen.run_state.run_phase, screen.reward_ui.recipient_buttons.size(), screen.reward_ui.offer_buttons.size(), screen.reward_ui.replacement_buttons.size(), screen.node_ui.member_buttons.size(), screen.node_ui.choice_buttons.size(), screen.route_ui.node_buttons.size()]
	var owned: int = screen.find_children("*", "", true, false).size()
	if not owned_node_counts.has(signature): owned_node_counts[signature] = owned
	suite.check(owned == int(owned_node_counts[signature]) and int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Repeated equivalent UI phase owns a stable node count and zero orphan nodes: " + signature)


func force_enemy_timer(battle: Battle, delay: float) -> void:
	var enemy: Node2D = battle.enemy_units[0]
	battle.turn_serial += 1
	for actor: Node2D in battle.player_units + battle.enemy_units: actor.set_acting(false)
	battle._clear_selection()
	battle.initiative_queue.clear()
	battle.initiative_queue.append(Initiative.new(enemy, 1))
	for actor: Node2D in battle.player_units + battle.enemy_units:
		if actor != enemy: battle.initiative_queue.append(Initiative.new(actor, 1))
	battle.current_turn_index = 0
	battle.battle_state = Battle.BattleState.TURN_TRANSITION
	battle.enemy_turn_delay = delay
	battle.start_current_unit_turn()
	suite.check(battle.battle_state == Battle.BattleState.ENEMY_UNIT_TURN and battle.current_enemy_action_snapshot != null, "Lifecycle Timer fixture starts the actual locked enemy-turn coroutine")


func dirty_outgoing_runtime(battle: Battle) -> WeakRef:
	var actor: Player = battle.player_units[0]
	battle.handle_hex_click(actor.hex_coordinate)
	actor.ap = 0
	actor.statuses.apply("guard", "stage12b_lifecycle")
	actor.statuses.apply("rooted", "stage12b_lifecycle")
	actor.skill_cooldowns[actor.loadout.active_skill_ids[0]] = 3
	actor.action_memory.record_active_move(2)
	actor.action_memory.record_card()
	actor.action_memory.record_active_skill(2)
	actor.action_memory.record_forced_move("stage12b_lifecycle")
	actor.trait_runtime.used = true
	actor.trait_runtime.trigger_count = 2
	battle.deck.discard_card(battle.deck.hand[0])
	for coordinate: Vector2i in battle.grid.cells:
		if not battle.grid.is_blocked(coordinate) and not battle.grid.is_hazard(coordinate):
			var barrier: Node2D = battle.grid.add_temporary_object(coordinate, String(actor.name), "arcane_barrier", 3, true, true, 0)
			if barrier != null: return weakref(barrier)
	return null


func clear_battle(screen: Node, index: int, room: int, pending: bool) -> Dictionary:
	var battle: Battle = screen.battle
	var refs: Array[WeakRef] = integration.runtime_weakrefs(battle)
	var barrier: WeakRef = dirty_outgoing_runtime(battle)
	suite.check(barrier != null and battle.deck.discard_pile.size() == 1, "Outgoing Battle owns real dirty piles, memory, cooldown, statuses and a temporary object to release")
	var events: Array[Dictionary] = []
	battle.combat_event.connect(func(event: Dictionary) -> void: events.append(event.duplicate(true)))
	var receipts: Array[Result] = []
	battle.battle_finished.connect(func(result: RefCounted) -> void: receipts.append(result as Result))
	if pending: force_enemy_timer(battle, 0.3)
	await click(screen.debug_clear_button, "actual clear seed %d Battle %d" % [index, room])
	if pending:
		suite.check(is_instance_valid(battle) and battle.debug_clear_pending and not battle.debug_clear_used and not battle.debug_clear_battle(), "Pending enemy Timer accepts only one queued clear and rejects a duplicate request")
		var deadline: int = Time.get_ticks_msec() + 4000
		while is_instance_valid(screen.battle) and Time.get_ticks_msec() < deadline: await suite.create_timer(0.01).timeout
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	suite.check(receipts.size() == 1 and not is_instance_valid(battle) and screen.battle == null and refs.all(func(reference: WeakRef) -> bool: return reference.get_ref() == null) and (barrier == null or barrier.get_ref() == null) and int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "One actual clear result frees every old physical card, TraitRuntime, memory, temporary object and Battle without orphans")
	if receipts.is_empty(): return {}
	counts.battle_freed += 1
	counts.debug_clear_victories += 1
	var snapshot: Dictionary = receipts[0].export_data()
	suite.check(snapshot.debug_clear_used and snapshot.debug_assisted and snapshot.result_type == "VICTORY" and screen.run_state.completed_battles[room] == snapshot and events.filter(func(event: Dictionary) -> bool: return event.get("kind", "") == "DEBUG_CLEAR").size() == 1 and events.filter(func(event: Dictionary) -> bool: return event.get("kind", "") == "BATTLE_END").size() == 1, "Actual deaths commit one normal Victory with one DEBUG_CLEAR event and one Battle end")
	if pending:
		var action_index: int = -1
		var clear_index: int = -1
		for event_index: int in events.size():
			if events[event_index].get("kind", "") == "ENEMY_ACTION": action_index = event_index
			if events[event_index].get("kind", "") == "DEBUG_CLEAR": clear_index = event_index
		suite.check(action_index >= 0 and clear_index > action_index, "Current locked enemy action completes before the queued development clear at its safe point")
		counts.pending_timer_clears += 1
	var before: Dictionary = screen.run_state.export_data()
	screen._on_battle_finished(receipts[0], null, screen.generation - 1)
	suite.check(screen.run_state.export_data() == before, "Stale lifecycle result notification cannot append a second result")
	return snapshot


func choose_skill(screen: Node, index: int, room: int) -> Dictionary:
	if room == 2 and index % 2 == 0:
		await click(screen.reward_ui.skip_button, "Skill explicit Skip")
	else:
		var recipient: String = "RUN_DOG_2" if room == 2 and screen.run_state.party_members[1].is_alive else "RUN_DOG_1"
		var member_button: Button = null
		for button: Button in screen.reward_ui.recipient_buttons:
			if button.get_meta("run_member_id", "") == recipient: member_button = button
		await click(member_button, "Skill recipient " + recipient, screen.reward_ui.scroll)
		var plan: Dictionary = screen.reward_model.get_offer(recipient)
		var choice: int = (index + room) % plan.slots.size()
		await click(screen.reward_ui.offer_buttons[choice], "Skill cached choice", screen.reward_ui.scroll)
		if not screen.reward_model.pending_skill_id.is_empty():
			await click(screen.reward_ui.replacement_buttons[(index + room) % 3], "old Skill replacement slot", screen.reward_ui.scroll)
			await click(screen.reward_ui.confirm_button, "confirm Skill replacement")
	var change: Dictionary = screen.reward_model.last_change.duplicate(true)
	suite.check(screen.reward_model.resolved and screen.run_state.selected_rewards.back() == change, "Fixed observation policy resolves one actual cached Skill choice or Skip")
	record_selection("skills", change)
	await click(screen.reward_ui.next_button, "Skill return to route")
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.battle == null and screen.route_ui.visible, "Skill Next returns to route before the observation's Utility choice")
	return change


func choose_utility(screen: Node, index: int, room: int) -> Dictionary:
	var kind: int = [RouteNode.NodeType.REST, RouteNode.NodeType.TRAIT_REWARD, RouteNode.NodeType.CARD_REWARD][room]
	var id: String = route_checks.available_type(screen, kind)
	if not await route_checks.click_route(screen, id): return {}
	counts.utility_entered += 1
	var change: Dictionary
	if kind == RouteNode.NodeType.REST:
		await click(screen.node_ui.member_buttons["RUN_DOG_1"], "Rest recipient")
		var option: String = ["HEAL_SINGLE", "STRESS_SINGLE", "GROUP", "SKIP"][index % 4]
		var button: Button = null if option == "SKIP" else buttons.choice_button(screen, option)
		if button == null or button.disabled: await click(screen.node_ui.skip_button, "Rest explicit Skip")
		else: await click(button, "Rest actual recovery")
		change = screen.rest_model.last_change.duplicate(true)
		record_selection("rest", change)
	elif kind == RouteNode.NodeType.TRAIT_REWARD:
		if index % 4 == 0: await click(screen.node_ui.skip_button, "Trait explicit Skip")
		else:
			await click(screen.node_ui.member_buttons["RUN_DOG_1"], "Trait recipient")
			var plan: Dictionary = screen.trait_reward_model.get_offer()
			var selected: String = plan.ids[index % plan.ids.size()]
			await click(buttons.choice_button(screen, selected), "Trait cached choice")
			if not screen.trait_reward_model.pending_trait_id.is_empty():
				if index % 5 == 0:
					await click(screen.node_ui.cancel_button, "Trait Cancel preserves cache")
					suite.check(screen.trait_reward_model.get_offer() == plan, "Observation replacement Cancel cannot reroll its Trait offer")
					await click(buttons.choice_button(screen, selected), "Trait same cached choice after Cancel")
				await click(screen.node_ui.confirm_button, "confirm Trait replacement")
		change = screen.trait_reward_model.last_change.duplicate(true)
		record_selection("traits", change)
	else:
		if index % 4 == 0: await click(screen.node_ui.skip_button, "Card explicit Skip")
		else:
			var plan: Dictionary = screen.card_reward_model.get_offer()
			await click(buttons.choice_button(screen, plan.ids[index % plan.ids.size()]), "Card actual acquisition")
		change = screen.card_reward_model.last_change.duplicate(true)
		record_selection("cards", change)
	suite.check(screen.run_state.run_phase in [State.RunPhase.REST_NODE, State.RunPhase.TRAIT_REWARD, State.RunPhase.CARD_REWARD] and not screen.node_ui.next_button.disabled and Result.is_plain(change), "One observed Utility action records its actual recovery or build change before explicit Next")
	await click(screen.node_ui.next_button, "Utility return to route")
	counts.utility_completed += 1
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.run_state.node_history.back().details == change and not screen.finish_utility_node(), "Observed Utility completes once using its real change facts and refuses duplicate completion")
	return change


func restart_and_abandon(screen: Node, index: int, graph: Dictionary, seed_value: int) -> void:
	var previous: State = screen.run_state
	await click(screen.result_ui.restart_button, "actual same-seed restart " + str(index))
	counts.same_seed_restarts += 1
	suite.check(screen.run_state != previous and screen.run_state.run_phase == State.RunPhase.SETUP and screen.run_state.run_seed == seed_value and helpers.route_topology(screen.run_state) == graph and screen.run_state.completed_battles.is_empty() and screen.run_state.node_history.is_empty() and screen.run_state.selected_rewards.is_empty() and screen.run_state.card_offer_history.is_empty() and screen.run_state.card_reward_history.is_empty() and screen.run_state.trait_offer_history.is_empty() and screen.run_state.trait_reward_history.is_empty() and screen.run_state.rest_history.is_empty() and screen.run_state.run_deck_state.card_definition_ids.size() == 12 and screen.run_state.run_deck_state.cards_acquired.is_empty() and not screen.run_state.debug_assisted and screen.run_state.debug_clear_count == 0 and screen.started_entries.is_empty(), "Real same-seed restart clears every route, reward, recovery, deck and development history")
	for member: Member in screen.run_state.party_members:
		suite.check(member.is_alive and member.current_hp == Normal.get_character(member.template_id).stats.max_hp and member.current_stress == 0 and member.active_skill_ids[2].is_empty() and member.skills_acquired == 0 and member.skills_replaced == 0 and member.battles_survived == 0, "Same-seed restart restores independent formal initial members without prior death or growth")
	stable_nodes(screen, "restart_setup")
	await click(screen.setup_ui.start_button, "actual restarted Setup Start")
	var id: String = screen.run_state.route_graph.get_available_node_ids()[0]
	if not await route_checks.click_route(screen, id): return
	counts.battle_created += 1
	integration.fresh_battle_checks(screen, 0, 12)
	var battle: Battle = await helpers.bind_battle(screen)
	var refs: Array[WeakRef] = integration.runtime_weakrefs(battle)
	var pending: bool = index % 3 == 0
	if pending: force_enemy_timer(battle, 0.35)
	await click(screen.abandon_button, "request restarted Battle abandon")
	var dialog: ConfirmationDialog = screen.abandon_confirmation
	suite.check(dialog.visible and screen._abandon_pending, "Restart stress uses the production abandonment confirmation modal")
	await suite.click_at(Vector2(dialog.position) + dialog.get_ok_button().get_global_rect().get_center())
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	if pending:
		await suite.create_timer(0.45).timeout
		counts.pending_timer_abandons += 1
	suite.check(not is_instance_valid(battle) and refs.all(func(reference: WeakRef) -> bool: return reference.get_ref() == null) and screen.battle == null and screen.run_state.run_phase == State.RunPhase.ABANDONED and screen.run_state.completed_battles.is_empty() and not screen.run_state.debug_assisted and int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Actual restarted Battle abandonment frees runtime even with an outstanding enemy Timer and cannot create a stale result")
	counts.battle_freed += 1
	var summary: Dictionary = screen.summary_data()
	observations.controlled_runs.append({"sample_type": "CONTROLLED_LIFECYCLE", "seed": seed_value, "same_seed_restart": true, "pending_enemy_timer": pending, "debug_assisted": false, "phase": screen.run_state.run_phase, "battle_created_freed": true, "summary": summary, "natural_difficulty_inference": false})
	stable_nodes(screen, "abandoned_summary")


func observe_actual_run(index: int) -> void:
	var seed_value: int = 500 + index
	var screen: Node = await helpers.fresh()
	suite.check(screen.prepare_run(seed_value, initial_party()), "Observation prepares formal persistent members for seed " + str(seed_value))
	screen.setup_ui.restore_setup(seed_value, screen.starting_party)
	await click(screen.setup_ui.start_button, "actual Setup Start " + str(seed_value))
	var graph: Dictionary = helpers.route_topology(screen.run_state)
	var rooms: Array[Dictionary] = []
	var skills: Array[Dictionary] = []
	var utilities: Array[Dictionary] = []
	var attrition: Dictionary = {}
	for room: int in 4:
		var id: String = screen.run_state.route_graph.get_available_node_ids()[(index + room) % 2]
		if not await route_checks.click_route(screen, id): return
		counts.battle_created += 1
		if room > 0: counts.debug_clear_to_next_battle += 1
		integration.fresh_battle_checks(screen, room, screen.run_state.run_deck_state.card_definition_ids.size())
		var battle: Battle = await helpers.bind_battle(screen)
		if battle == null: return
		if battle.player_units.size() == 1: counts.single_survivor_battles += 1
		if room == 0:
			attrition = integration.controlled_attrition(battle)
			if index % 7 == 0:
				var fallen: Player = battle.grid.get_node("RUN_DOG_2") as Player
				fallen.take_damage(fallen.hp)
		var incoming: Array = buttons.party_facts(screen.run_state)
		var pending: bool = room == 0 and index < 10
		var snapshot: Dictionary = await clear_battle(screen, index, room, pending)
		if snapshot.is_empty(): return
		rooms.append({"room_index": room, "node_id": id, "encounter_id": snapshot.encounter_id, "incoming_party": incoming, "pending_timer_clear": pending, "result": snapshot, "orphan_nodes_after_release": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))})
		if room < 3:
			skills.append(await choose_skill(screen, index, room))
			utilities.append(await choose_utility(screen, index, room))
			suite.check(helpers.route_topology(screen.run_state) == graph, "Full pre-generated route remains unchanged through actual observed choice and growth")
			stable_nodes(screen, "route_selection")
	suite.check(screen.run_state.run_phase == State.RunPhase.RUN_VICTORY and screen.run_state.completed_battles.size() == 4 and screen.run_state.selected_rewards.size() == 3 and screen.run_state.node_history.size() == 7 and screen.run_state.visited_node_ids.size() == 7 and screen.run_state.completed_node_ids.size() == 7 and screen.run_state.debug_assisted and screen.run_state.debug_clear_count == 4 and screen.battle == null, "Four actual clear victories and three actual Utility completions finish one real seven-node Run")
	counts.runs_completed += 1
	var summary: Dictionary = screen.summary_data()
	suite.check(summary.run_diagnostics.battle_nodes_visited == 4 and summary.run_diagnostics.rest_nodes_visited == 1 and summary.run_diagnostics.trait_nodes_visited == 1 and summary.run_diagnostics.card_nodes_visited == 1 and summary.run_diagnostics.debug_clear_count == 4 and Result.is_plain(summary), "Observed Summary counts the real chosen path and keeps development metadata separate from combat facts")
	observations.debug_assisted_runs.append({"sample_type": "DEBUG_ASSISTED", "seed": seed_value, "natural_difficulty_inference": false, "graph": graph, "rooms": rooms, "skill_changes": skills, "utility_changes": utilities, "controlled_attrition": attrition, "summary": summary})
	stable_nodes(screen, "victory_summary")
	if index < RESTART_COUNT: await restart_and_abandon(screen, index, graph, seed_value)

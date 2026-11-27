extends "res://tests/stage12a_reward_checks.gd"


func run(test_suite: Variant) -> void:
	suite = test_suite
	observations = {"controlled_combat_fixture": true}
	var before: Dictionary = suite.definitions_snapshot_12a()
	await four_battle_flow_checks()
	await defeat_and_new_run_checks()
	await abandon_battle_checks()
	await abandon_reward_checks()
	suite.check(suite.definitions_snapshot_12a() == before, "Complete Run flow, final screens, abandonment and fresh restarts preserve every shared definition")
	suite.ecosystem_observations["run_flow"] = observations


func assert_reward_fit(screen: Controller, size: Vector2i) -> void:
	var ui: Variant = screen.reward_ui
	var viewport: Rect2 = suite.root.get_visible_rect()
	suite.check(viewport.encloses(ui.scroll.get_global_rect()) and ui.scroll.visible and ui.scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, "Reward content remains accessible through its visible scroll: " + str(size))
	for button: Button in [ui.skip_button, ui.cancel_button, ui.confirm_button, ui.next_button]:
		suite.check(button.is_visible_in_tree() and viewport.encloses(button.get_global_rect()), "Reward footer button remains in the viewport: " + button.text + "/" + str(size))
	for button: Button in ui.offer_buttons:
		ui.scroll.ensure_control_visible(button)
		await suite.process_frame
		suite.check(viewport.encloses(button.get_global_rect()) and ui.scroll.get_global_rect().encloses(button.get_global_rect()), "A reward skill button can be reached by normal scrolling: " + str(size))
	ui.scroll.scroll_vertical = 0


func assert_summary_fit(screen: Controller, size: Vector2i) -> void:
	var ui: Variant = screen.result_ui
	var viewport: Rect2 = suite.root.get_visible_rect()
	suite.check(ui.visible and ui.scroll.visible and viewport.encloses(ui.scroll.get_global_rect()) and ui.scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, "Final Summary retains accessible scrollable content: " + str(size))
	for button: Button in [ui.restart_button, ui.new_run_button]:
		suite.check(button.is_visible_in_tree() and not button.disabled and viewport.encloses(button.get_global_rect()), "Final Summary action fits and stays reachable: " + button.text + "/" + str(size))
	suite.check(ui.title_label.text.contains("Run") and ui.summary_label.text.contains("种子") and ui.summary_label.text.contains("生命") and ui.summary_label.text.contains("压力") and not ui.summary_label.text.contains(String.chr(0xfffd)), "Final Summary presents intact Chinese Run facts: " + str(size))


func final_guards(screen: Controller, label: String) -> void:
	var before: Dictionary = screen.run_state.export_data()
	suite.check(not screen.enter_battle() and not screen.advance_room() and not screen.skip_reward() and not screen.request_abandon() and not screen.confirm_abandon() and screen.battle == null and screen.run_state.export_data() == before, "A terminal Run cannot resume Battle, reward or abandonment operations: " + label)


func assert_fresh_setup(screen: Controller, previous: State, initial: Array, expected_seed: int, label: String) -> void:
	suite.check(screen.run_state != previous and screen.run_state.run_phase == State.RunPhase.SETUP and screen.run_state.run_seed == expected_seed and screen.run_state.current_room_index == 0 and screen.run_state.completed_battles.is_empty() and screen.run_state.selected_rewards.is_empty() and int(screen.run_state.run_diagnostics.get("battles_started", 0)) == 0 and int(screen.run_state.run_diagnostics.get("rooms_completed", 0)) == 0 and int(screen.run_state.run_diagnostics.get("total_damage", 0)) == 0 and int(screen.run_state.run_diagnostics.get("total_damage_taken", 0)) == 0, "Restart creates a fresh Setup RunState with empty room, result, reward and diagnostic history: " + label)
	suite.check(screen.run_state.route_graph != previous.route_graph and screen.run_state.visited_node_ids.is_empty() and screen.run_state.completed_node_ids.is_empty() and screen.run_state.node_history.is_empty(), "Restart generates an independent graph with no prior node visits or rewards: " + label)
	suite.check(screen.battle == null and screen.setup_ui.visible and not screen.reward_ui.visible and not screen.result_ui.visible and screen.last_battle_result.is_empty() and screen.abandoned_battle_snapshot.is_empty() and screen.reward_model.offers_cache.is_empty() and screen.reward_model.offer_history.is_empty() and screen.reward_model.reward_generation_count == 0 and int(screen.setup_ui.seed_input.value) == expected_seed, "Restart clears runtime snapshots and offer caches and restores the visible seed input: " + label)
	var selected: Array = screen.setup_ui.get_members()
	for index: int in initial.size():
		var member: Member = screen.run_state.party_members[index]
		var original: Dictionary = initial[index]
		var definition := Normal.get_character(original.template_id)
		suite.check(member != previous.party_members[index] and member.run_member_id == original.run_member_id and member.template_id == original.template_id and member.active_skill_ids == original.active_skill_ids and member.trait_id == original.trait_id and member.active_skill_ids[2].is_empty() and member.current_hp == definition.stats.max_hp and member.current_stress == 0 and member.is_alive and member.battles_survived == 0 and member.skills_acquired == 0 and member.skills_replaced == 0 and member.skills_skipped == 0 and member.damage_taken_total == 0 and member.stress_received_total == 0, "Fresh member restores its original two skills, formal HP and empty counters without keeping the evolved Build: " + label + "/" + member.run_member_id)
		suite.check(selected[index].template_id == original.template_id and selected[index].active_skill_ids == original.active_skill_ids and selected[index].trait_id == original.trait_id, "Restored Setup dropdowns exactly match the initial member configuration: " + label + "/" + member.run_member_id)


func select_flow_reward(screen: Controller, room_index: int) -> void:
	var ui: Variant = screen.reward_ui
	await click_button(find_button(ui.recipient_buttons, "run_member_id", "RUN_DOG_1"), "flow recipient A")
	var plan: Dictionary = screen.reward_model.get_offer("RUN_DOG_1")
	if room_index == 0:
		await click_button(find_button(ui.recipient_buttons, "run_member_id", "RUN_DOG_2"), "flow recipient B inspection")
		await click_button(find_button(ui.recipient_buttons, "run_member_id", "RUN_DOG_1"), "flow cached recipient A")
		suite.check(plan.ids.has("hamstring"), "Complete-flow reward offers Hamstring for the initial Mark Prey and Backstab Build")
		await click_button(find_button(ui.offer_buttons, "skill_id", "hamstring"), "flow manual Add")
	elif room_index == 1:
		suite.check(plan.ids.has("binding_curse"), "Complete-flow replacement is generated against the updated full three-skill Build")
		await click_button(find_button(ui.offer_buttons, "skill_id", "binding_curse"), "flow replacement choice")
		await click_button(find_button(ui.replacement_buttons, "slot_index", 1), "flow old Slot 2")
		await click_button(ui.confirm_button, "flow manual replacement confirmation")
	else:
		await click_button(ui.skip_button, "flow manual Skip")
	var expected: String = ["ADD", "REPLACE", "SKIP"][room_index]
	suite.check(screen.reward_model.resolved and screen.run_state.selected_rewards.size() == room_index + 1 and screen.run_state.selected_rewards.back().type == expected and screen.run_state.current_room_index == room_index and screen.run_state.run_phase == State.RunPhase.SKILL_REWARD, "Each nonfinal room resolves exactly one manual reward and waits for explicit Next: " + expected)
	await click_button(ui.next_button, "flow explicit next room")
	suite.check(finish_route_fixture(screen), "Explicit reward Next follows a selected Utility Skip and selected next Battle")


func four_battle_flow_checks() -> void:
	var seed_value := evolution_seed()
	suite.check(seed_value >= 0, "The complete Run uses a reproducible formal-pool Build evolution seed")
	if seed_value < 0:
		return
	var screen := await fresh()
	suite.check(screen.set_reward_offer_mode(OfferMode12C.Mode.SMART_SYNERGY), "Legacy full-flow Build-evolution fixture explicitly enables SMART_SYNERGY")
	suite.check(start_battle_fixture(screen, seed_value, evolution_party()), "Complete four-Battle fixture starts a real Run")
	var initial: Array = screen.starting_party.duplicate(true)
	var initial_state: State = screen.run_state
	var route: Dictionary = route_topology(screen.run_state)
	var snapshots: Array[Dictionary] = []
	var sequence: Array[String] = []
	for room_index: int in 4:
		var battle: Battle = await bind_battle(screen)
		if battle == null:
			suite.check(false, "The next actual Battle exists at room " + str(room_index + 1))
			return
		sequence.append(battle.encounter_data.encounter_id)
		suite.check(screen.run_state.run_phase == State.RunPhase.IN_BATTLE and screen.run_state.current_room_index == room_index and screen.run_state.completed_battles.size() == room_index and screen.run_state.selected_rewards.size() == room_index and screen.run_header.text.contains("%d / 4" % (room_index + 1)), "Real Battle entry matches its ordered room, prior results and reward count: " + str(room_index + 1))
		var active_before: Dictionary = screen.run_state.export_data()
		suite.check(not screen.restart_same_seed() and not screen.new_run() and screen.run_state == initial_state and screen.run_state.export_data() == active_before, "Active Battle cannot restart or replace its RunState: " + str(room_index + 1))
		if room_index == 0:
			battle.player_units[0].take_damage(5)
			battle.player_units[0].stress = 4
		else:
			suite.check(battle.player_units[0].hp == 7 and battle.player_units[0].stress == 4, "Actual Battle preserves HP seven and Stress four throughout the four-room Run: " + str(room_index + 1))
		if room_index == 3:
			await suite.capture("12a-21-room-four")
		var receipts: Array[Result] = []
		battle.battle_finished.connect(func(value: RefCounted) -> void: receipts.append(value as Result))
		for enemy: Node2D in battle.enemy_units.duplicate():
			enemy.take_damage(enemy.hp)
		var source_id: int = battle.get_instance_id()
		var source_generation: int = screen.generation
		suite.check(receipts.size() == 1 and screen.run_state.run_phase == State.RunPhase.BATTLE_RESULT and screen.run_state.completed_battles.size() == room_index, "Real enemy deaths emit one result before the deferred commit: " + str(room_index + 1))
		if receipts.is_empty():
			return
		var result: Result = receipts[0]
		var snapshot: Dictionary = result.export_data()
		battle._finish_battle(Battle.BattleState.BATTLE_WON)
		battle._finish_battle(Battle.BattleState.BATTLE_LOST)
		screen._on_battle_finished(result, battle, source_generation)
		await suite.process_frame
		await suite.process_frame
		suite.battle = null
		suite.check(not is_instance_valid(battle) and screen.battle == null and receipts.size() == 1 and screen.run_state.completed_battles.size() == room_index + 1 and screen.run_state.completed_battles[room_index] == snapshot and result.export_data() == snapshot and Result.is_plain(snapshot), "Each finished Battle is released and stored exactly once as a usable plain snapshot: " + str(room_index + 1))
		var committed: Dictionary = screen.run_state.export_data()
		screen._release_finished_battle(source_id, source_generation)
		screen._on_battle_finished(result, null, source_generation)
		suite.check(screen.run_state.export_data() == committed, "Stale release and result callbacks cannot replay an already completed room: " + str(room_index + 1))
		snapshots.append(snapshot)
		if room_index < 3:
			suite.check(screen.run_state.run_phase == State.RunPhase.SKILL_REWARD and screen.reward_ui.visible and not screen.reward_model.resolved and not screen.advance_room(), "Nonfinal victory opens a required unresolved manual reward: " + str(room_index + 1))
			if room_index == 0:
				await click_button(find_button(screen.reward_ui.recipient_buttons, "run_member_id", "RUN_DOG_1"), "responsive reward recipient")
				for size: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
					suite.root.size = size
					await suite.process_frame
					await suite.process_frame
					await assert_reward_fit(screen, size)
			await select_flow_reward(screen, room_index)
	var final_state: State = screen.run_state
	suite.check(final_state.run_phase == State.RunPhase.RUN_VICTORY and final_state.current_room_index == 3 and final_state.completed_battles == snapshots and final_state.completed_battles.size() == 4 and final_state.selected_rewards.size() == 3 and not screen.reward_ui.visible and screen.result_ui.visible and screen.battle == null, "Four actual victories and three manual rewards finish directly in Run Victory without a fourth reward")
	suite.check(sequence == final_state.node_history.filter(func(node: Dictionary) -> bool: return node.node_type == RouteNode.NodeType.BATTLE).map(func(node: Dictionary) -> String: return node.payload_id) and final_state.party_members.all(func(member: Member) -> bool: return member.battles_survived == 4) and final_state.party_members[0].skills_acquired == 2 and final_state.party_members[0].skills_replaced == 1 and final_state.party_members[0].skills_skipped == 1 and final_state.party_members[0].active_skill_ids == ["mark_prey", "binding_curse", "hamstring"], "The full Run retains its exact route order, four survival credits and Add/Replace/Skip Build history")
	final_guards(screen, "Victory")
	var read_only_before: Dictionary = final_state.export_data()
	var provided: Dictionary = screen.summary_data()
	screen.result_ui.show_summary(provided)
	provided.party_members[0].current_hp = 0
	provided.completed_battles.clear()
	suite.check(screen.result_ui.snapshot == screen.summary_data() and final_state.export_data() == read_only_before and Result.is_plain(screen.result_ui.snapshot), "Final Summary copies plain facts and cannot mutate the final Run through its source dictionary")
	for size: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		suite.root.size = size
		await suite.process_frame
		await suite.process_frame
		assert_summary_fit(screen, size)
	await suite.capture("12a-22-run-victory")
	await suite.capture("12a-25-run-summary")
	observations["complete_run"] = {"seed": seed_value, "encounter_sequence": sequence, "completed_battles": 4, "manual_rewards": final_state.selected_rewards.duplicate(true), "final_phase": final_state.run_phase, "final_hp": final_state.party_members[0].current_hp, "final_stress": final_state.party_members[0].current_stress}
	await click_button(screen.result_ui.restart_button, "Restart Same Seed")
	assert_fresh_setup(screen, final_state, initial, seed_value, "same seed")
	suite.check(route_topology(screen.run_state) == route and screen.starting_party == initial, "Same-seed restart restores the original route and starting-party snapshot")
	await suite.capture("12a-26-restart-same-seed")
	await click_button(screen.setup_ui.start_button, "start restored initial party")
	suite.check(finish_route_fixture(screen), "Restored Setup requires selecting its first route Battle")
	var restarted_battle := await bind_battle(screen)
	suite.check(restarted_battle != null and restarted_battle.encounter_data.encounter_id == sequence[0] and restarted_battle.player_units[0].loadout.active_skill_ids == ["mark_prey", "backstab", ""] and restarted_battle.player_units[0].hp == 12 and restarted_battle.player_units[0].stress == 0, "The real restored Setup Start button enters the same first encounter with only the initial two skills and fresh HP/Stress")


func defeat_and_new_run_checks() -> void:
	var screen := await fresh()
	suite.check(start_battle_fixture(screen, 42, members()), "Defeat flow starts an actual Run")
	var battle := await bind_battle(screen)
	if battle == null:
		return
	var initial: Array = screen.starting_party.duplicate(true)
	var old_state: State = screen.run_state
	for actor: Player in battle.player_units.duplicate():
		actor.take_damage(actor.hp)
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	suite.check(old_state.run_phase == State.RunPhase.RUN_DEFEAT and old_state.completed_battles.size() == 1 and old_state.completed_battles[0].result_type == "DEFEAT" and old_state.living_members().is_empty() and old_state.selected_rewards.is_empty() and screen.result_ui.visible and not screen.reward_ui.visible and not is_instance_valid(battle), "All actual party deaths finish in Run Defeat with one completed failure and no reward")
	final_guards(screen, "Defeat")
	await suite.capture("12a-23-run-defeat")
	await click_button(screen.result_ui.new_run_button, "New Run")
	var new_seed: int = screen.run_state.run_seed
	suite.check(new_seed != 42, "New Run generates a different seed")
	assert_fresh_setup(screen, old_state, initial, new_seed, "new seed")
	observations["defeat"] = {"completed_battles": 1, "rewards": 0, "fresh_new_seed": new_seed}


func click_dialog_button(screen: Controller, confirm: bool) -> void:
	var dialog: ConfirmationDialog = screen.abandon_confirmation
	var button: Button = dialog.get_ok_button() if confirm else dialog.get_cancel_button()
	suite.check(dialog.visible and dialog.is_embedded() and not button.disabled, "Abandonment confirmation uses a visible embedded dialog and an enabled real button")
	await suite.click_at(Vector2(dialog.position) + button.get_global_rect().get_center())
	await suite.process_frame


func abandon_battle_checks() -> void:
	var screen := await fresh()
	suite.check(start_battle_fixture(screen, 42, members()), "Battle abandonment fixture starts an actual Run")
	var battle := await bind_battle(screen)
	if battle == null:
		return
	var initial: Array = screen.starting_party.duplicate(true)
	var old_state: State = screen.run_state
	battle.player_units[0].take_damage(5)
	battle.player_units[0].stress = 4
	battle.player_units[1].take_damage(battle.player_units[1].hp)
	var progress: Dictionary = battle.capture_run_progress()
	var state_before: Dictionary = old_state.export_data()
	suite.check(not screen.confirm_abandon() and old_state.export_data() == state_before and screen.battle == battle, "Abandonment cannot commit without a pending player confirmation")
	await click_button(screen.abandon_button, "request Battle abandonment")
	suite.check(screen._abandon_pending and screen.abandon_confirmation.visible and screen.battle == battle and old_state.export_data() == state_before and battle.capture_run_progress() == progress, "Requesting Battle abandonment leaves phase, HP/Stress/deaths and runtime intact until confirmation")
	await click_dialog_button(screen, false)
	suite.check(not screen._abandon_pending and not screen.abandon_confirmation.visible and screen.battle == battle and old_state.export_data() == state_before and battle.capture_run_progress() == progress, "Actual Cancel closes the dialog and resumes the same unmodified Battle and Run")
	await click_button(screen.abandon_button, "request Battle abandonment again")
	await suite.capture("12a-24-abandon-confirmation")
	await click_dialog_button(screen, true)
	suite.battle = null
	suite.check(not is_instance_valid(battle) and screen.battle == null and old_state.run_phase == State.RunPhase.ABANDONED and screen.result_ui.visible and not screen.reward_ui.visible and old_state.completed_battles.is_empty() and old_state.selected_rewards.is_empty(), "Actual confirmation releases Battle and shows Abandoned without awarding a victory, completed Battle or reward")
	var stored_progress := progress.duplicate(true)
	stored_progress["room_index"] = old_state.current_room_index
	suite.check(screen.abandoned_battle_snapshot == stored_progress and Result.is_plain(screen.abandoned_battle_snapshot) and progress.result_type == "IN_PROGRESS" and old_state.party_members[0].current_hp == 7 and old_state.party_members[0].current_stress == 4 and old_state.party_members[1].current_hp == 0 and not old_state.party_members[1].is_alive and old_state.party_members.all(func(member: Member) -> bool: return member.battles_survived == 0), "Battle abandonment separately snapshots partial HP, Stress and deaths without incrementing completion or survival")
	var snapshot: Dictionary = screen.result_ui.snapshot.duplicate(true)
	suite.check(snapshot.abandoned_battle_snapshot == stored_progress and snapshot.completed_battles.is_empty(), "Abandoned Summary retains usable partial Battle values after all old Nodes are freed")
	final_guards(screen, "Abandoned Battle")
	await suite.capture("12a-24-run-abandoned")
	observations["abandoned_battle"] = {"partial_result_type": progress.result_type, "completed_battles": 0, "partial_party_states": progress.party_states.duplicate(true)}
	await click_button(screen.result_ui.restart_button, "restart abandoned Run")
	assert_fresh_setup(screen, old_state, initial, 42, "abandoned same seed")


func abandon_reward_checks() -> void:
	var screen := await fresh()
	suite.check(start_battle_fixture(screen, 42, members()), "Reward abandonment fixture starts an actual Run")
	await bind_battle(screen)
	await finish_to_reward(screen)
	await click_button(find_button(screen.reward_ui.recipient_buttons, "run_member_id", "RUN_DOG_1"), "abandonment recipient inspection")
	var before: Dictionary = screen.run_state.export_data()
	var offer: Dictionary = screen.reward_model.get_offer("RUN_DOG_1")
	var count: int = screen.reward_model.reward_generation_count
	suite.check(not screen.restart_same_seed() and not screen.new_run() and screen.run_state.export_data() == before, "An unresolved reward cannot restart the active Run")
	await click_button(screen.abandon_button, "request Reward abandonment")
	await click_dialog_button(screen, false)
	suite.check(screen.run_state.export_data() == before and screen.reward_model.get_offer("RUN_DOG_1") == offer and screen.reward_model.reward_generation_count == count and screen.reward_ui.visible and not screen.reward_model.resolved, "Canceling Reward abandonment preserves the unresolved Build and its exact cached offer")
	await click_button(screen.abandon_button, "request Reward abandonment again")
	await click_dialog_button(screen, true)
	suite.check(screen.run_state.run_phase == State.RunPhase.ABANDONED and screen.run_state.completed_battles == before.completed_battles and screen.run_state.selected_rewards.is_empty() and screen.abandoned_battle_snapshot.is_empty() and screen.result_ui.visible and not screen.reward_ui.visible and screen.run_state.party_members[0].active_skill_ids == before.party_members[0].active_skill_ids, "Confirmed Reward abandonment preserves the prior completed victory and grants no skill, automatic Skip or partial Battle")
	final_guards(screen, "Abandoned Reward")
	observations["abandoned_reward"] = {"completed_battles": screen.run_state.completed_battles.size(), "selected_rewards": screen.run_state.selected_rewards.size(), "cached_generation_count": count}

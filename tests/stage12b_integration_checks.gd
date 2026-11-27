extends Resource

const Helpers = preload("res://tests/stage12a_result_checks.gd")
const CardChecks = preload("res://tests/stage12b_cards_checks.gd")
const RouteChecks = preload("res://tests/stage12b_ui_checks.gd")
const State = preload("res://run/run_state.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Result = preload("res://run/battle_result_data.gd")
const SkillModel = preload("res://run/run_reward_model.gd")
const TraitModel = preload("res://run/run_trait_reward_model.gd")
const Seeds = preload("res://run/run_seed.gd")
const Battle = preload("res://scripts/battle_test.gd")
const Player = preload("res://scripts/test_unit.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Memory = preload("res://combat/combat_action_memory.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Resolver = preload("res://combat/combat_effect_resolver.gd")
const Traits = preload("res://traits/trait_catalog.gd")
const Cards = preload("res://cards/card_catalog.gd")
var suite: Variant
var helpers: Resource
var buttons: Resource
var route_checks: Resource
var observations: Dictionary = {"sample_type": "DEBUG_ASSISTED", "controlled_combat_fixture": true, "natural_difficulty_inference": false, "natural_runs": [], "controlled_runs": [], "debug_assisted_runs": []}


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
	var before: Dictionary = suite.definitions_snapshot_12a()
	await complete_growth_run()
	var metrics_path := "res://tests/stage12b_metrics_checks.gd"
	suite.check(ResourceLoader.exists(metrics_path), "Stage12B integration includes the explicit history-derived Diagnostics regression helper")
	if ResourceLoader.exists(metrics_path): await load(metrics_path).new().run(suite)
	suite.check(suite.definitions_snapshot_12a() == before, "Full growth Run, summary, diagnostics and restart preserve Character, Skill, Trait, Card, Encounter, Battlefield and Special definitions")
	suite.ecosystem_observations["growth_run_integration"] = observations.duplicate(true)


func click(button: Button, label: String, scroll: ScrollContainer = null) -> void:
	if scroll != null and scroll.is_ancestor_of(button):
		scroll.ensure_control_visible(button)
		await suite.process_frame
	await buttons.click_button(button, "Integration " + label)


func member_button(screen: Node) -> Button:
	for button: Button in screen.reward_ui.recipient_buttons:
		if button.get_meta("run_member_id", "") == "RUN_DOG_1": return button
	return null


func phase_guards(screen: Node, label: String) -> void:
	var state: State = screen.run_state
	var before: Dictionary = state.export_data()
	var phase: int = state.run_phase
	suite.check(not screen.select_route_node("UNKNOWN") and not screen.enter_battle() and not screen.advance_room(), "Phase guards reject missing route, duplicate Battle entry and unrelated Skill advancement: " + label)
	if phase != State.RunPhase.CARD_REWARD:
		suite.check(not screen.choose_reward_card("strike") and not screen.skip_card_reward(), "Non-Card phase rejects Card reward commands: " + label)
	if phase != State.RunPhase.TRAIT_REWARD:
		suite.check(not screen.select_trait_reward_member("RUN_DOG_1") and screen.choose_reward_trait("field_medic") == TraitModel.SelectionResult.INVALID and not screen.confirm_trait_replacement() and not screen.skip_trait_reward(), "Non-Trait phase rejects Trait reward commands: " + label)
	if phase != State.RunPhase.REST_NODE:
		suite.check(not screen.select_rest_member("RUN_DOG_1") and not screen.choose_rest_option("GROUP") and not screen.skip_rest_node(), "Non-Rest phase rejects recovery commands: " + label)
	if phase != State.RunPhase.SKILL_REWARD:
		suite.check(not screen.select_reward_member("RUN_DOG_1") and screen.choose_reward_skill("inspire") == SkillModel.SelectionResult.INVALID and not screen.confirm_reward_replacement(0) and not screen.skip_reward(), "Non-Skill phase rejects existing reward commands: " + label)
	suite.check(not screen.finish_utility_node() and state.export_data() == before, "Invalid phase inputs preserve the entire Run and cannot prematurely complete a Utility: " + label)


func modal_guards(screen: Node, label: String) -> void:
	await click(screen.abandon_button, "open abandonment modal " + label)
	var dialog: ConfirmationDialog = screen.abandon_confirmation
	await suite.process_frame
	var before: Dictionary = screen.run_state.export_data()
	var pending_skill: String = screen.reward_model.pending_skill_id
	var pending_trait: String = screen.trait_reward_model.pending_trait_id
	suite.check(dialog.visible and screen._abandon_pending and (not is_instance_valid(screen.battle) or screen.debug_clear_button.disabled), "Abandonment modal visibly locks the development clear command: " + label)
	suite.check(not screen.select_route_node(screen.run_state.route_graph.get_available_node_ids()[0] if not screen.run_state.route_graph.get_available_node_ids().is_empty() else screen.run_state.current_node_id) and not screen.finish_utility_node() and not screen.enter_battle() and not screen.advance_room(), "Abandonment modal locks route and phase progression: " + label)
	suite.check(not screen.select_reward_member("RUN_DOG_1") and screen.choose_reward_skill("inspire") == SkillModel.SelectionResult.INVALID and not screen.confirm_reward_replacement(0) and not screen.skip_reward() and not screen.choose_reward_card("strike") and not screen.skip_card_reward() and not screen.select_trait_reward_member("RUN_DOG_1") and screen.choose_reward_trait("field_medic") == TraitModel.SelectionResult.INVALID and not screen.confirm_trait_replacement() and not screen.skip_trait_reward() and not screen.select_rest_member("RUN_DOG_1") and not screen.choose_rest_option("GROUP") and not screen.skip_rest_node(), "Abandonment modal locks every Skill, Card, Trait and Rest action: " + label)
	screen.cancel_reward_replacement()
	screen.cancel_trait_replacement()
	screen.debug_clear_button.pressed.emit()
	suite.check(screen.run_state.export_data() == before and screen.reward_model.pending_skill_id == pending_skill and screen.trait_reward_model.pending_trait_id == pending_trait, "Even stale cancel and clear signals cannot change build or pending replacement behind the abandonment modal: " + label)
	var cancel: Button = dialog.get_cancel_button()
	await suite.click_at(Vector2(dialog.position) + cancel.get_global_rect().get_center())
	await suite.process_frame
	suite.check(not dialog.visible and not screen._abandon_pending and screen.run_state.export_data() == before, "Actual modal Cancel restores the same unmodified Run phase: " + label)


func fresh_battle_checks(screen: Node, room: int, expected_deck_count: int) -> void:
	var battle: Battle = screen.battle
	var blank: Dictionary = Memory.new().snapshot()
	suite.check(battle != null and battle.battle_finished.get_connections().size() == 1 and battle.battle_finished.get_connections()[0].callable.get_object() == screen and battle.debug_fixed_seed == Seeds.battle_seed(screen.run_state.run_seed, room), "Selected Battle has one Controller result signal and the independent ordinal Battle seed: " + str(room))
	suite.check(battle.deck.total_cards == expected_deck_count and battle.deck.hand.size() == 5 and battle.deck.discard_pile.is_empty() and battle.deck.draw_pile.size() == expected_deck_count - 5 and battle.deck.validate_deck_integrity(), "Incoming Battle builds fresh physical hand, draw and discard from persistent deck IDs: " + str(room))
	for member: Member in screen.run_state.living_members():
		var actor: Player = battle.grid.get_node(NodePath(member.run_member_id)) as Player
		suite.check(actor.hp == member.current_hp and actor.stress == member.current_stress and actor.loadout.active_skill_ids == member.active_skill_ids and actor.loadout.trait_id == member.trait_id and actor.statuses.entries.is_empty() and actor.skill_cooldowns.is_empty() and actor.action_memory.snapshot() == blank and not actor.trait_runtime.used and actor.trait_runtime.trigger_count == 0, "Only persistent HP, Stress and build cross into fresh combat runtime: %d/%s" % [room, member.run_member_id])
	suite.check(battle.selected_unit == battle.current_acting_unit and not battle._actions_revealed and battle.movement_range.is_empty() and battle.attack_targets.is_empty() and battle.grid.cells.values().all(func(cell: Node2D) -> bool: return not cell.get("reachable") and not cell.get("attackable")), "Incoming acting-player focus stays separate from explicit action reveal; all movement and attack cells remain unhighlighted until player input: " + str(room))


func runtime_weakrefs(battle: Battle) -> Array[WeakRef]:
	var refs: Array[WeakRef] = []
	for card in battle.deck._all_cards: refs.append(weakref(card))
	for actor: Player in battle.player_units:
		refs.append(weakref(actor.trait_runtime))
		refs.append(weakref(actor.action_memory))
	return refs


func controlled_attrition(battle: Battle) -> Dictionary:
	var actor: Player = battle.player_units[0]
	var enemy: Node2D = battle.enemy_units[0]
	var dealt: Dictionary = battle.effects.resolve(actor, enemy, [Effect.make(Effect.Type.DAMAGE, 1)], enemy.hex_coordinate, "ATTACK", Resolver.action_context(actor, "ATTACK"))
	var taken: Dictionary = battle.effects.resolve(enemy, actor, [Effect.make(Effect.Type.DAMAGE, 5)], actor.hex_coordinate, "ENEMY", Resolver.action_context(enemy, "ENEMY"))
	var pressure: Dictionary = battle.effects.resolve(enemy, actor, [Effect.make(Effect.Type.ADD_STRESS, 2)], actor.hex_coordinate, "ENEMY", Resolver.action_context(enemy, "ENEMY"))
	suite.check(dealt.damage == 1 and taken.damage > 0 and pressure.stress == 2 and actor.hp < actor.max_hp and actor.stress == 2, "Controlled attrition uses the real damage and Stress resolver before development clear")
	return {"fixture_type": "CONTROLLED_ATTRITION", "actual_damage_dealt": dealt.damage, "actual_damage_taken": taken.damage, "actual_stress_received": pressure.stress, "hp_after": actor.hp, "stress_after": actor.stress}


func clear_selected_battle(screen: Node, room: int) -> Dictionary:
	var battle: Battle = screen.battle
	var weak_refs := runtime_weakrefs(battle)
	var source_id: int = battle.get_instance_id()
	var source_generation: int = screen.generation
	var receipts: Array[Result] = []
	battle.battle_finished.connect(func(result: RefCounted) -> void: receipts.append(result as Result))
	var expected_enemies: int = battle.enemy_units.size()
	await click(screen.debug_clear_button, "debug clear Battle " + str(room + 1))
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	suite.check(receipts.size() == 1 and not is_instance_valid(battle) and screen.battle == null and weak_refs.all(func(reference: WeakRef) -> bool: return reference.get_ref() == null), "One clear creates one result and frees old Battle, physical cards, memory and Trait runtimes: " + str(room))
	if receipts.is_empty(): return {}
	var snapshot: Dictionary = receipts[0].export_data()
	suite.check(snapshot.debug_assisted and snapshot.debug_clear_used and snapshot.debug_enemies_cleared == expected_enemies and snapshot == screen.run_state.completed_battles[room], "BattleResult and committed Run agree on development assistance without inventing combat damage: " + str(room))
	var before: Dictionary = screen.run_state.export_data()
	screen._release_finished_battle(source_id, source_generation)
	screen._on_battle_finished(receipts[0], null, source_generation)
	suite.check(screen.run_state.export_data() == before and int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Stale result and release callbacks cannot duplicate history or leave orphan nodes: " + str(room))
	return snapshot


func resolve_skill(screen: Node, room: int) -> Dictionary:
	suite.check(screen.run_state.run_phase == State.RunPhase.SKILL_REWARD and screen.reward_ui.visible and screen.run_state.selected_rewards.size() == room, "Each nonfinal Battle preserves one existing mandatory Skill reward: " + str(room))
	phase_guards(screen, "Skill reward " + str(room))
	if room == 2:
		await click(screen.reward_ui.skip_button, "third Skill reward Skip")
	else:
		await click(member_button(screen), "Skill recipient A", screen.reward_ui.scroll)
		var plan: Dictionary = screen.reward_model.get_offer("RUN_DOG_1")
		await click(screen.reward_ui.offer_buttons[0], "Skill choice " + String(plan.ids[0]), screen.reward_ui.scroll)
		if room == 1:
			suite.check(not screen.reward_model.pending_skill_id.is_empty() and not screen.reward_model.resolved, "Second Skill choice on a full loadout waits for an explicit replacement")
			await modal_guards(screen, "pending Skill replacement")
			await click(screen.reward_ui.replacement_buttons[0], "old Skill slot one", screen.reward_ui.scroll)
			await click(screen.reward_ui.confirm_button, "confirm Skill replacement")
	var change: Dictionary = screen.reward_model.last_change.duplicate(true)
	suite.check(screen.reward_model.resolved and change.type == ["ADD", "REPLACE", "SKIP"][room] and screen.run_state.selected_rewards.back() == change, "Skill Reward records the actual Add, Replace, Skip progression exactly once: " + str(room))
	await click(screen.reward_ui.next_button, "Skill return to route")
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.battle == null and screen.route_ui.visible, "Resolved Skill Next exposes route choice without entering Battle automatically")
	return change


func resolve_utility(screen: Node, room: int) -> Dictionary:
	var kind: int = [RouteNode.NodeType.REST, RouteNode.NodeType.TRAIT_REWARD, RouteNode.NodeType.CARD_REWARD][room]
	var id: String = route_checks.available_type(screen, kind)
	suite.check(await route_checks.click_route(screen, id), "Full growth Run explicitly chooses its Rest, Trait or Card node: " + id)
	phase_guards(screen, "Utility " + str(room))
	await modal_guards(screen, "Utility " + str(room))
	var change: Dictionary
	if room == 0:
		await click(screen.node_ui.member_buttons["RUN_DOG_1"], "Rest recipient A")
		await click(buttons.choice_button(screen, "HEAL_SINGLE"), "Rest single heal")
		change = screen.rest_model.last_change.duplicate(true)
		suite.check(screen.rest_model.resolved and change.hp_restored > 0 and screen.run_state.party_members[0].current_hp == 12, "Selected Rest applies actual clamped template recovery before the second Battle")
	elif room == 1:
		await click(screen.node_ui.member_buttons["RUN_DOG_1"], "Trait recipient A")
		var plan: Dictionary = screen.trait_reward_model.get_offer()
		var chosen: String = "field_medic" if plan.ids.has("field_medic") else String(plan.ids[0])
		await click(buttons.choice_button(screen, chosen), "personal Trait replacement")
		suite.check(not screen.trait_reward_model.resolved and screen.run_state.party_members[0].trait_id == "thick_fur", "Trait choice preserves the initial Trait while confirmation is pending")
		await modal_guards(screen, "pending Trait replacement")
		await click(screen.node_ui.confirm_button, "confirm personal Trait replacement")
		change = screen.trait_reward_model.last_change.duplicate(true)
		suite.check(change.type == "REPLACE" and change.trait_before == "thick_fur" and change.trait_after == chosen and screen.run_state.party_members[0].trait_id == chosen, "Trait reward records exactly the confirmed old-to-new personal Trait")
	else:
		var plan: Dictionary = screen.card_reward_model.get_offer()
		var chosen: String = String(plan.ids[0])
		await click(buttons.choice_button(screen, chosen), "shared Card addition")
		change = screen.card_reward_model.last_change.duplicate(true)
		suite.check(change.type == "ADD" and change.deck_size_before == 12 and change.deck_size_after == 13 and screen.run_state.run_deck_state.cards_acquired == [chosen], "Card reward adds one definition to the persistent shared deck before final Battle")
	await click(screen.node_ui.next_button, "Utility return to route")
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.route_ui.visible and screen.battle == null and screen.run_state.node_history.back().details == change, "Utility completion uses the same confirmed change data and returns to route once")
	return change


func metrics_checks(screen: Node, attrition: Dictionary) -> Dictionary:
	var summary: Dictionary = screen.summary_data()
	var diagnostics: Dictionary = summary.run_diagnostics
	suite.check(diagnostics.battles_started == 4 and diagnostics.battles_won == 4 and diagnostics.battles_lost == 0 and diagnostics.battle_nodes_visited == 4 and diagnostics.rest_nodes_visited == 1 and diagnostics.trait_nodes_visited == 1 and diagnostics.card_nodes_visited == 1, "Diagnostics count four actual Battle visits and the three different chosen Utility types")
	suite.check(diagnostics.cards_offered == 3 and diagnostics.cards_selected == 1 and diagnostics.cards_skipped == 0 and diagnostics.traits_offered == 3 and diagnostics.traits_selected == 1 and diagnostics.traits_replaced == 1 and diagnostics.traits_skipped == 0 and diagnostics.rest_heal_single == 1 and diagnostics.rest_group == 0 and diagnostics.rest_stress_single == 0 and diagnostics.rest_skipped == 0, "Diagnostics derive actual Card, Trait and Rest counts from locked offer and confirmed change history")
	suite.check(diagnostics.skills_replaced == 1 and diagnostics.skills_skipped == 1 and diagnostics.hp_restored == screen.run_state.rest_history[0].hp_restored and diagnostics.stress_removed == 0, "Existing Skill statistics and actual Rest recovery agree with recorded history")
	var enemies_cleared: int = 0
	for result: Dictionary in summary.completed_battles: enemies_cleared += result.debug_enemies_cleared
	suite.check(diagnostics.debug_clear_count == 4 and diagnostics.debug_enemies_cleared == enemies_cleared and diagnostics.total_damage == attrition.actual_damage_dealt and diagnostics.total_damage_taken == attrition.actual_damage_taken and diagnostics.total_stress_received == attrition.actual_stress_received and summary.debug_assisted, "Debug Clear count is independent of real damage and Stress; clearing never inflates ordinary combat totals")
	var before: Dictionary = screen.run_state.export_data()
	var repeated: Dictionary = screen.summary_data()
	for attempt: int in 10:
		suite.check(screen.summary_data() == repeated and screen.run_state.export_data() == before, "Repeated Summary and Diagnostics rebuild is idempotent without mutation or double counting: " + str(attempt))
	suite.check(summary == repeated and screen.result_ui.snapshot == repeated and Result.is_plain(repeated), "Final UI and exported Summary display the same pure Run histories and facts")
	return repeated


func capture_summary_section(screen: Node, heading: String, name: String) -> int:
	var label: RichTextLabel = screen.result_ui.summary_label
	var index: int = label.text.find(heading)
	suite.check(index >= 0, "Final Summary contains the actual required section: " + heading)
	if index < 0: return -1
	var line: int = label.get_character_line(index)
	var offset: int = int(label.get_line_offset(line))
	screen.result_ui.scroll.scroll_vertical = offset
	await suite.process_frame
	await suite.process_frame
	var y: float = label.get_global_rect().position.y + label.get_line_offset(line)
	var viewport: Rect2 = screen.result_ui.scroll.get_global_rect()
	suite.check(y >= viewport.position.y - 2 and y <= viewport.end.y and screen.result_ui.title_label.is_visible_in_tree(), "Summary screenshot really scrolls the requested section into view: " + heading)
	await suite.capture(name)
	return screen.result_ui.scroll.scroll_vertical


func complete_growth_run() -> void:
	var screen: Node = await helpers.fresh()
	var party: Array = helpers.members()
	party[0].trait_id = "thick_fur"
	suite.check(screen.prepare_run(42, party), "Full growth fixture prepares a formal NORMAL party with two initial Skills and Thick Fur")
	var initial_party: Array = screen.starting_party.duplicate(true)
	screen.setup_ui.restore_setup(42, initial_party)
	await click(screen.setup_ui.start_button, "actual Setup Start")
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.battle == null and screen.route_ui.visible, "Full growth Run starts at an unselected route rather than automatically opening Battle")
	var graph: Dictionary = helpers.route_topology(screen.run_state)
	var attrition: Dictionary = {}
	var rewards: Array[Dictionary] = []
	var utility_changes: Array[Dictionary] = []
	var snapshots: Array[Dictionary] = []
	var selected_ids: Array[String] = []
	for room: int in 4:
		phase_guards(screen, "route before Battle " + str(room))
		if room == 0: await modal_guards(screen, "initial route")
		var id: String = screen.run_state.route_graph.get_available_node_ids()[room % 2]
		selected_ids.append(id)
		if not await route_checks.click_route(screen, id): return
		fresh_battle_checks(screen, room, 13 if room == 3 else 12)
		var battle: Battle = await helpers.bind_battle(screen)
		if battle == null: return
		phase_guards(screen, "active Battle " + str(room))
		if room == 0:
			await modal_guards(screen, "active Battle")
			attrition = controlled_attrition(battle)
			observations.controlled_runs.append({"fixture_type": "CONTROLLED_ATTRITION_WITHIN_DEBUG_RUN", "facts": attrition.duplicate(true)})
		if room == 3:
			suite.check(battle.deck.total_cards == 13 and battle.player_units[0].loadout.trait_id == screen.run_state.party_members[0].trait_id and not battle.player_units[0].loadout.active_skill_ids.has(""), "Final Battle simultaneously receives Skill growth, changed Trait and thirteen-card persistent deck")
			await suite.capture("12b-29-final-battle")
		snapshots.append(await clear_selected_battle(screen, room))
		if room < 3:
			rewards.append(await resolve_skill(screen, room))
			utility_changes.append(await resolve_utility(screen, room))
			selected_ids.append(screen.run_state.completed_node_ids.back())
			suite.check(helpers.route_topology(screen.run_state) == graph, "Choosing, rewarding and recovering never reroll or mutate the pre-generated route graph")
	var state: State = screen.run_state
	suite.check(state.run_phase == State.RunPhase.RUN_VICTORY and state.completed_battles == snapshots and state.selected_rewards == rewards and state.node_history.size() == 7 and state.visited_node_ids == selected_ids and state.completed_node_ids == selected_ids and state.route_graph.get_available_node_ids().is_empty() and screen.result_ui.visible and screen.battle == null, "One full actual UI path reaches Victory with exactly four Battles, three Skill rewards and seven completed chosen nodes")
	phase_guards(screen, "terminal Victory")
	var summary: Dictionary = metrics_checks(screen, attrition)
	var scrolls: Array[int] = []
	scrolls.append(await capture_summary_section(screen, "已访问路线", "12b-30-victory-route-history"))
	scrolls.append(await capture_summary_section(screen, "最终共享牌库", "12b-31-summary-deck"))
	scrolls.append(await capture_summary_section(screen, "最终特质", "12b-32-summary-traits"))
	suite.check(scrolls[0] != scrolls[1] and scrolls[1] != scrolls[2], "Route, Deck and Trait evidence captures use three genuinely different Summary scroll positions")
	for id: String in state.visited_node_ids: suite.check(screen.result_ui.summary_label.text.contains(state.route_graph.get_node(id).display_name), "Summary route section includes the actual chosen node: " + id)
	for card_id: String in state.run_deck_state.card_definition_ids: suite.check(screen.result_ui.summary_label.text.contains(Cards.get_card(card_id).display_name), "Final deck section resolves a real formal Card name: " + card_id)
	suite.check(screen.result_ui.summary_label.text.contains(Traits.get_trait(state.party_members[0].trait_id).display_name) and screen.result_ui.summary_label.text.contains("DEBUG_ASSISTED") and not screen.result_ui.summary_label.text.contains("�"), "Summary exposes real final Trait and explicit Debug assistance with readable Chinese")
	observations.debug_assisted_runs.append({"seed": state.run_seed, "sample_type": "DEBUG_ASSISTED", "natural_difficulty_inference": false, "graph": graph, "route_ids": selected_ids, "skill_changes": rewards, "utility_changes": utility_changes, "summary": summary, "summary_scroll_positions": scrolls})
	await click(screen.result_ui.restart_button, "same-seed restart after complete growth")
	suite.check(screen.run_state != state and screen.run_state.run_phase == State.RunPhase.SETUP and screen.run_state.run_seed == 42 and helpers.route_topology(screen.run_state) == graph and screen.run_state.visited_node_ids.is_empty() and screen.run_state.completed_battles.is_empty() and screen.run_state.node_history.is_empty() and screen.run_state.selected_rewards.is_empty() and screen.run_state.card_offer_history.is_empty() and screen.run_state.card_reward_history.is_empty() and screen.run_state.trait_offer_history.is_empty() and screen.run_state.trait_reward_history.is_empty() and screen.run_state.rest_history.is_empty() and not screen.run_state.debug_assisted and screen.run_state.debug_clear_count == 0 and screen.run_state.run_deck_state.card_definition_ids.size() == 12 and screen.run_state.run_deck_state.cards_acquired.is_empty(), "Restart after all four growth axes clears every result, reward, deck, recovery, visit and Debug flag while preserving same-seed graph")
	for index: int in screen.run_state.party_members.size():
		var member: Member = screen.run_state.party_members[index]
		suite.check(member.active_skill_ids == initial_party[index].active_skill_ids and member.trait_id == initial_party[index].trait_id and member.is_alive and member.current_hp == [12, 8][index] and member.current_stress == 0 and member.skills_acquired == 0 and member.skills_replaced == 0, "Restart restores the original formal HP, zero Stress and original build without carrying new growth or meta progression")
	observations["evidence_boundary"] = "natural_runs 为空；完整流程为调试清场样本，受控伤害单独标注，不据此推断自然胜率或平衡。"

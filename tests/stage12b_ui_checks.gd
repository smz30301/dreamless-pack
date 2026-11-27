extends Resource

const Helpers = preload("res://tests/stage12a_result_checks.gd")
const CardChecks = preload("res://tests/stage12b_cards_checks.gd")
const State = preload("res://run/run_state.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Result = preload("res://run/battle_result_data.gd")
const Battle = preload("res://scripts/battle_test.gd")
var suite: Variant
var helpers: Resource
var buttons: Resource
var observations: Dictionary = {"sample_type": "DEBUG_ASSISTED", "controlled_combat_fixture": true, "natural_difficulty_inference": false}


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	buttons = CardChecks.new()
	buttons.suite = suite
	var before: Dictionary = suite.definitions_snapshot_12a()
	await route_ui_checks()
	suite.check(suite.definitions_snapshot_12a() == before, "Route presentation, real node clicks and fresh route restarts preserve shared definitions")
	suite.ecosystem_observations["route_ui"] = observations.duplicate(true)


func route_ui_checks() -> void:
	var screen: Node = await helpers.fresh()
	screen.setup_ui.seed_input.value = 42
	await buttons.click_button(screen.setup_ui.start_button, "Route UI actual Setup Start")
	if not _route_visible(screen): return
	var original_graph: Dictionary = helpers.route_topology(screen.run_state)
	assert_states(screen, "initial route")
	await public_preview_checks(screen)
	await initial_captures(screen)
	for size: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		await layout_checks(screen, size)
		await suite.capture("12b-35-route-1152x648" if size.x == 1152 else "12b-36-route-1280x800")
	await invalid_choice_checks(screen)
	var selected_ids: Array[String] = []
	var encounter_ids: Array[String] = []
	for room: int in 4:
		var available: Array[String] = screen.run_state.route_graph.get_available_node_ids()
		var battle_id: String = available[room % 2]
		selected_ids.append(battle_id)
		if not await click_route(screen, battle_id): return
		var battle: Battle = await helpers.bind_battle(screen)
		if battle == null:
			suite.check(false, "Actual route button opens Battle " + str(room + 1))
			return
		encounter_ids.append(battle.encounter_data.encounter_id)
		suite.check(screen.run_state.run_phase == State.RunPhase.IN_BATTLE and screen.run_state.current_node_id == battle_id and not screen.route_ui.visible and battle.encounter_data.encounter_id == screen.run_state.current_encounter_id(), "Actual Available button selects its published Battle and hides the route: " + battle_id)
		var locked: Dictionary = screen.run_state.export_data()
		suite.check(not screen.select_route_node(battle_id) and not screen.select_route_node("L6_N1") and screen.run_state.export_data() == locked, "A selected Battle rejects repeated selection and future-layer switching: " + battle_id)
		await buttons.click_button(screen.debug_clear_button, "Route UI controlled clear Battle " + str(room + 1))
		await suite.process_frame
		await suite.process_frame
		suite.battle = null
		suite.check(not is_instance_valid(battle) and screen.battle == null and screen.run_state.completed_battles.size() == room + 1, "One visible debug click completes and releases the selected Battle: " + battle_id)
		if room == 3: break
		suite.check(screen.run_state.run_phase == State.RunPhase.SKILL_REWARD and screen.reward_ui.visible and not screen.route_ui.visible, "Nonfinal Battle keeps the existing mandatory Skill Reward before route choice")
		await buttons.click_button(screen.reward_ui.skip_button, "Route UI existing Skill Reward Skip")
		await buttons.click_button(screen.reward_ui.next_button, "Route UI Skill Reward returns to route")
		if not _route_visible(screen): return
		assert_states(screen, "after Battle " + str(room + 1))
		if room == 0: await suite.capture("12b-12-skill-reward-to-route")
		var kind: int = [RouteNode.NodeType.REST, RouteNode.NodeType.TRAIT_REWARD, RouteNode.NodeType.CARD_REWARD][room]
		var utility_id := available_type(screen, kind)
		selected_ids.append(utility_id)
		if not await click_route(screen, utility_id): return
		suite.check(screen.battle == null and screen.node_ui.visible and not screen.route_ui.visible and screen.run_state.current_node_id == utility_id, "Actual route button locks and opens its published Utility without creating Battle: " + utility_id)
		var party_before: Array[Dictionary] = buttons.party_facts(screen.run_state)
		var deck_before: Dictionary = screen.run_state.run_deck_state.export_data()
		await buttons.click_button(screen.node_ui.skip_button, "Route UI actual Utility Skip")
		await buttons.click_button(screen.node_ui.next_button, "Route UI Utility returns to route")
		if not _route_visible(screen): return
		suite.check(buttons.party_facts(screen.run_state) == party_before and screen.run_state.run_deck_state.export_data() == deck_before and screen.run_state.node_history.back().details.type == "SKIP", "Actual Utility Skip preserves party and deck and records its chosen node once")
		assert_states(screen, "after Utility " + str(room + 1))
		if room == 0:
			var counts: Dictionary = status_counts(screen)
			suite.check(counts.CURRENT == 1 and counts.VISITED == 1 and counts.AVAILABLE == 2 and counts.LOCKED == 2 and counts.FUTURE == 8, "A real completed Battle and Utility expose all five route states together")
			screen.route_ui.preview_node(selected_ids[0])
			await suite.capture("12b-10-visited-path")
			screen.route_ui.preview_node(screen.run_state.route_graph.get_available_node_ids()[0])
			await suite.capture("12b-11-available-nodes")
			await suite.capture("12b-27-route-before-battle-two")
		elif room == 1: await suite.capture("12b-28-route-before-battle-three")
	var state: State = screen.run_state
	suite.check(state.run_phase == State.RunPhase.RUN_VICTORY and not screen.route_ui.visible and state.visited_node_ids == selected_ids and state.completed_node_ids == selected_ids and state.node_history.size() == 7 and state.completed_battles.size() == 4 and state.selected_rewards.size() == 3, "Four real route Battle clicks plus three real Utility Skip clicks finish exactly the selected seven-node path")
	observations["actual_path"] = {"seed": state.run_seed, "node_ids": selected_ids.duplicate(), "encounter_ids": encounter_ids.duplicate(), "history": state.node_history.duplicate(true), "debug_clear_count": state.debug_clear_count}
	await restart_checks(screen, original_graph)


func _route_visible(screen: Node) -> bool:
	var visible: bool = screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.battle == null and screen.route_ui.visible and not screen.node_ui.visible and not screen.reward_ui.visible
	suite.check(visible, "Route Selection displays the real route layer and no active Battle or reward")
	return visible


func available_type(screen: Node, kind: int) -> String:
	for id: String in screen.run_state.route_graph.get_available_node_ids():
		if screen.run_state.route_graph.get_node(id).node_type == kind: return id
	return ""


func expected_status(state: State, id: String) -> String:
	var current: String = state.current_node_id
	if current.is_empty() and not state.completed_node_ids.is_empty(): current = state.completed_node_ids.back()
	if id == current: return "CURRENT"
	if state.completed_node_ids.has(id): return "VISITED"
	if state.route_graph.get_available_node_ids().has(id): return "AVAILABLE"
	var progress: int = state.route_graph.get_node(current).layer_index if not current.is_empty() else -1
	return "FUTURE" if state.route_graph.get_node(id).layer_index > progress else "LOCKED"


func status_counts(screen: Node) -> Dictionary:
	var counts := {"CURRENT": 0, "VISITED": 0, "AVAILABLE": 0, "FUTURE": 0, "LOCKED": 0}
	for id: String in screen.run_state.route_graph.nodes:
		var status: String = screen.route_ui.node_status(id)
		if counts.has(status): counts[status] += 1
	return counts


func assert_states(screen: Node, label: String) -> void:
	var ui: Variant = screen.route_ui
	var state: State = screen.run_state
	suite.check(state.route_graph.layers.size() == 7 and state.route_graph.layers.all(func(layer: Array) -> bool: return layer.size() == 2) and ui.node_buttons.size() == 14 and ui.node_labels.size() == 14, "Route UI keeps all seven public two-node layers: " + label)
	for id: String in state.route_graph.nodes:
		var button: Button = ui.node_buttons[id]
		var node_label: Label = ui.node_labels[id]
		var status := expected_status(state, id)
		suite.check(ui.node_status(id) == status and button.get_meta("node_id", "") == id and button.get_meta("status", "") == status and button.disabled == (status != "AVAILABLE") and node_label.is_visible_in_tree() and not node_label.text.is_empty(), "Route node status, explicit metadata and real action availability agree with Graph: %s/%s" % [label, id])
	for id: String in state.visited_node_ids:
		var node: RouteNode = state.route_graph.get_node(id)
		var path_text: String = ui.path_label.text + "\n" + ui.path_label.tooltip_text
		suite.check(path_text.contains(node.display_name) or path_text.contains(id), "Visited path and its public tooltip retain the actual chosen node: " + id)
	var counts := status_counts(screen)
	suite.check(counts.AVAILABLE == 2 and counts.CURRENT == (0 if state.completed_node_ids.is_empty() else 1), "Only the next two choices are Available and the last completed node remains Current: " + label)
	var next_layer: int = state.route_graph.get_node(state.route_graph.get_available_node_ids()[0]).layer_index + 1
	suite.check(ui.status_label.text.contains("当前选择层 %d / 7" % next_layer) and (ui.title_label.text + ui.status_label.text).contains(str(state.run_seed)), "Route title/status reports the real seed and next selectable layer: " + label)
	for text: String in [ui.title_label.text, ui.status_label.text, ui.path_label.text, ui.preview_label.text]: suite.check(not text.contains(String.chr(0xfffd)), "Route labels retain valid Chinese text: " + label)


func public_preview_checks(screen: Node) -> void:
	var ui: Variant = screen.route_ui
	var before: Dictionary = screen.run_state.export_data()
	for id: String in screen.run_state.route_graph.nodes:
		var node: RouteNode = screen.run_state.route_graph.get_node(id)
		suite.check(ui.preview_node(id), "Every public route node, including Future, can be previewed without selection: " + id)
		var text: String = ui.preview_label.text
		var tooltip: String = ui.node_buttons[id].tooltip_text
		suite.check(text.contains(node.display_name) and tooltip.contains(node.display_name) and not text.contains(String.chr(0xfffd)), "Preview and actual node tooltip retain the public Graph name with intact Chinese: " + id)
		if node.node_type == RouteNode.NodeType.BATTLE:
			var preview: Dictionary = node.preview_data
			suite.check(text.contains(preview.formation_name) and text.contains("难度") and text.contains(str(preview.difficulty)) and tooltip.contains(preview.formation_name), "Battle preview reads its published formation and difficulty without recomputing an encounter: " + id)
			for enemy: Dictionary in preview.enemy_composition:
				var composition := "%s × %d" % [enemy.display_name, enemy.count]
				suite.check(text.contains(composition) and tooltip.contains(composition), "Public Battle composition retains its real enemy name and count: %s/%s" % [id, enemy.enemy_type])
		else:
			suite.check(text.contains(node.preview_data.description), "Utility preview reads its published type description: " + id)
		suite.check(screen.run_state.export_data() == before, "Reading a route preview does not mutate visits, party, deck or locked reward histories: " + id)
	var preview_before: String = ui.preview_label.text
	suite.check(not ui.preview_node("UNKNOWN") and ui.preview_label.text == preview_before, "Unknown preview cannot select or replace a published node")
	for repeat: int in 3: ui.show_route(screen.run_state)
	await suite.process_frame
	await suite.process_frame
	suite.check(screen.run_state.export_data() == before and Result.is_plain(before), "Refreshing the actual route UI never regenerates the graph or mutates Run data")
	observations["public_graph"] = before.route_graph.duplicate(true)


func initial_captures(screen: Node) -> void:
	var ui: Variant = screen.route_ui
	await suite.capture("12b-05-route-map")
	ui.preview_node(screen.run_state.route_graph.get_available_node_ids()[0])
	await suite.capture("12b-06-battle-preview")
	for pair: Array in [[RouteNode.NodeType.REST, "12b-07-rest-preview"], [RouteNode.NodeType.CARD_REWARD, "12b-08-card-preview"], [RouteNode.NodeType.TRAIT_REWARD, "12b-09-trait-preview"]]:
		for id: String in screen.run_state.route_graph.nodes:
			if screen.run_state.route_graph.get_node(id).node_type == pair[0]:
				ui.preview_node(id)
				await suite.capture(pair[1])
				break


func layout_checks(screen: Node, size: Vector2i) -> void:
	suite.root.size = size
	await suite.process_frame
	await suite.process_frame
	var ui: Variant = screen.route_ui
	var viewport: Rect2 = suite.root.get_visible_rect()
	suite.check(ui.visible and viewport.encloses(ui.route_scroll.get_global_rect()) and viewport.encloses(ui.preview_scroll.get_global_rect()) and ui.route_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO and ui.preview_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, "Both real route and preview scroll regions fit and remain accessible: " + str(size))
	for id: String in screen.run_state.route_graph.nodes:
		var button: Button = ui.node_buttons[id]
		ui.route_scroll.ensure_control_visible(button)
		await suite.process_frame
		await suite.process_frame
		suite.check(button.size.y >= 44 and button.size.x >= 120 and viewport.encloses(button.get_global_rect()) and ui.route_scroll.get_global_rect().encloses(button.get_global_rect()) and ui.node_labels[id].is_visible_in_tree(), "Each public route node can be normally scrolled into view as a readable click target: %s/%s" % [size, id])
		ui.preview_node(id)
		await suite.process_frame
		ui.preview_scroll.scroll_vertical = 100000
		await suite.process_frame
		suite.check(ui.preview_label.is_visible_in_tree() and ui.preview_label.size.x <= ui.preview_scroll.size.x + 1 and ui.preview_label.get_global_rect().end.y <= ui.preview_scroll.get_global_rect().end.y + 2, "Complete node details remain reachable through the preview scroll without horizontal clipping: %s/%s" % [size, id])
	ui.route_scroll.scroll_vertical = 0
	ui.preview_scroll.scroll_vertical = 0
	ui.preview_node(screen.run_state.route_graph.get_available_node_ids()[0])
	await suite.process_frame
	observations["layout_" + str(size.x)] = {"width": size.x, "height": size.y, "nodes": ui.node_buttons.size(), "reachable_nodes": 14, "preview_scroll": true}


func invalid_choice_checks(screen: Node) -> void:
	var before: Dictionary = screen.run_state.export_data()
	for id: String in screen.run_state.route_graph.nodes:
		if screen.route_ui.node_status(id) == "AVAILABLE": continue
		var button: Button = screen.route_ui.node_buttons[id]
		screen.route_ui.route_scroll.ensure_control_visible(button)
		await suite.process_frame
		await suite.click_at(button.get_global_rect().get_center())
		suite.check(button.disabled and screen.run_state.export_data() == before and screen.battle == null, "Real click on a Future node can inspect facts but cannot select or advance it: " + id)
	suite.check(not screen.select_route_node("UNKNOWN") and not screen.select_route_node("L6_N1") and screen.run_state.export_data() == before, "Route Controller rejects unknown and future selection APIs without state changes")


func click_route(screen: Node, id: String) -> bool:
	var ui: Variant = screen.route_ui
	if id.is_empty() or not ui.node_buttons.has(id):
		suite.check(false, "The requested published Available node exists: " + id)
		return false
	ui.route_scroll.ensure_control_visible(ui.node_buttons[id])
	await suite.process_frame
	await buttons.click_button(ui.node_buttons[id], "Available route node " + id)
	if screen.battle != null:
		screen.battle.enemy_turn_delay = 60.0
		helpers.force_turn(screen.battle, screen.battle.player_units[0])
	var selected: bool = screen.run_state.current_node_id == id and screen.run_state.run_phase != State.RunPhase.ROUTE_SELECTION
	suite.check(selected, "Real Available route button commits the exact published node once: " + id)
	return selected


func restart_checks(screen: Node, original_graph: Dictionary) -> void:
	await buttons.click_button(screen.result_ui.restart_button, "Route UI same-seed restart")
	suite.check(screen.run_state.run_phase == State.RunPhase.SETUP and screen.run_state.visited_node_ids.is_empty() and screen.run_state.node_history.is_empty() and screen.run_state.card_reward_history.is_empty() and screen.run_state.trait_reward_history.is_empty() and screen.run_state.rest_history.is_empty() and not screen.run_state.debug_assisted, "Same-seed restart clears node, reward, recovery and debug history before route selection")
	await buttons.click_button(screen.setup_ui.start_button, "Route UI same-seed Setup Start")
	if not _route_visible(screen): return
	suite.check(helpers.route_topology(screen.run_state) == original_graph and screen.run_state.run_seed == 42, "The real same-seed restart reproduces the exact unvisited published graph")
	assert_states(screen, "same-seed route restart")
	await suite.capture("12b-33-restart-same-seed")
	var previous_state: State = screen.run_state
	await buttons.click_button(screen.abandon_button, "Route UI request abandonment")
	var dialog: ConfirmationDialog = screen.abandon_confirmation
	var confirm_button: Button = dialog.get_ok_button()
	suite.check(dialog.visible and dialog.is_embedded() and not confirm_button.disabled, "Route abandonment uses its visible embedded confirmation button")
	await suite.click_at(Vector2(dialog.position) + confirm_button.get_global_rect().get_center())
	await suite.process_frame
	suite.check(previous_state.run_phase == State.RunPhase.ABANDONED and screen.result_ui.visible and not screen.route_ui.visible, "Route abandonment reaches a terminal screen through its real confirmation buttons")
	await buttons.click_button(screen.result_ui.new_run_button, "Route UI new-seed restart")
	await buttons.click_button(screen.setup_ui.start_button, "Route UI new-seed Setup Start")
	if not _route_visible(screen): return
	suite.check(screen.run_state != previous_state and screen.run_state.run_seed != previous_state.run_seed and screen.run_state.route_graph != previous_state.route_graph and screen.run_state.visited_node_ids.is_empty() and screen.run_state.completed_node_ids.is_empty() and screen.run_state.node_history.is_empty(), "The real new-Run button opens an independent graph under a different displayed seed")
	assert_states(screen, "different-seed route restart")
	await suite.capture("12b-34-restart-new-seed")
	observations["restarts"] = {"same_seed_matches": true, "old_seed": previous_state.run_seed, "new_seed": screen.run_state.run_seed, "new_graph": helpers.route_topology(screen.run_state)}

extends Resource

const Generator = preload("res://run/run_route_graph_generator.gd")
const Profile = preload("res://run/run_route_profile.gd")
const State = preload("res://run/run_state.gd")
const Room = preload("res://run/run_route_node_data.gd")
const Encounters = preload("res://encounters/encounter_manager.gd")
const Helpers = preload("res://tests/stage12a_result_checks.gd")
const RunScene = preload("res://scenes/run_test.tscn")

var suite: Variant
var path_counts: Dictionary = {}


func run(test_suite: Variant) -> void:
	suite = test_suite
	for seed_value: int in 120:
		var graph := Generator.generate(seed_value, Encounters.ENCOUNTERS, Profile.ROUTE_PROFILE_DUNGEON_V3)
		suite.check(graph.validate().is_empty() and graph.layers.size() == 8 and graph.nodes.size() == 24, "V3 validates eight floors and 24 rooms: " + str(seed_value))
		var replay := Generator.generate(seed_value, Encounters.ENCOUNTERS, Profile.ROUTE_PROFILE_DUNGEON_V3)
		suite.check(replay.export_data() == graph.export_data(), "Complete V3 graph replay is deterministic: " + str(seed_value))
		var all_paths: Array = []
		paths(graph, "START", [], all_paths)
		var three_recruits := false
		var no_recruit := false
		var covered: Dictionary = {}
		for path: Array in all_paths:
			var battles := 0
			var recruits := 0
			for id: String in path:
				var node := graph.get_node(id)
				covered[id] = true
				if node.node_type == Room.NodeType.BATTLE: battles += 1
				if node.node_type == Room.NodeType.RECRUIT: recruits += 1
			suite.check(path.size() == 8 and battles == 4, "Every complete path has eight rooms and four battles: %d" % seed_value)
			three_recruits = three_recruits or recruits == 3
			no_recruit = no_recruit or recruits == 0
		suite.check(covered.size() == 24 and three_recruits and no_recruit and all_paths.size() > 1, "All rooms lie on complete paths, including three/no recruit routes: " + str(seed_value))
		if seed_value == 0: path_counts = {"map_seeds": 120, "complete_paths_per_map": all_paths.size(), "rooms_covered": covered.size()}
	var invalid := Generator.generate(42, Encounters.ENCOUNTERS, Profile.ROUTE_PROFILE_DUNGEON_V3)
	invalid.get_node("L0_N0").next_node_ids.append("L3_N0")
	suite.check(not invalid.validate().is_empty() and not invalid.select_node("L0_N0"), "Illegal cross-floor topology is rejected before selection")
	var state := State.new(42)
	state.party_members = Helpers.new().members()
	suite.check(state.route_profile == Profile.ROUTE_PROFILE_DUNGEON_V3 and state.initialize_route_graph().is_empty(), "New Run defaults to V3")
	suite.check(state.transition_to(State.RunPhase.READY) and state.transition_to(State.RunPhase.ROUTE_SELECTION), "V3 enters route selection through existing FSM")
	suite.check(not state.select_route_node("L2_N0") and state.select_route_node("L0_N0"), "No cross-floor jump; first floor can be selected")
	suite.check(state.transition_to(State.RunPhase.IN_BATTLE) and state.transition_to(State.RunPhase.BATTLE_RESULT) and not state.complete_route_node(), "An uncommitted Battle cannot complete its map room")
	preload("res://tests/stage13a_supply_checks.gd").new().apply_victory(state)
	suite.check(state.complete_route_node(), "Graph records the first validated Battle result once")
	suite.check(state.transition_to(State.RunPhase.SKILL_REWARD) and state.transition_to(State.RunPhase.ROUTE_SELECTION), "Existing post-battle phase returns to the map")
	suite.check(not state.select_route_node("L1_N2") and not state.select_route_node("L0_N1"), "Disconnected next room and previous floor cannot be entered")
	var helpers := Helpers.new()
	helpers.suite = suite
	var screen: Variant = RunScene.instantiate()
	suite.run_screen = screen
	suite.root.add_child(screen)
	suite.current_scene = screen
	await frames()
	suite.check(screen.start_run(42, helpers.members()), "Actual default controller opens V3 without a profile override")
	await frames()
	var original: Dictionary = screen.run_state.export_data()
	for id: String in screen.route_ui.node_buttons:
		suite.check(screen.route_ui.preview_node(id), "Every room has a genuine read-only preview: " + id)
	suite.check(screen.run_state.export_data() == original and screen.recruitment_model.generation_count == 0, "Hover/previews consume no reward or recruitment RNG and change no business state")
	suite.check(screen.route_ui.node_buttons.size() == 24 and screen.route_ui.map_canvas.centers.size() == 26, "Native map renders all rooms plus independent endpoints")
	for viewport: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		suite.root.size = viewport
		await frames()
		screen.route_ui.show_route(screen.run_state)
		await frames()
		suite.check(screen.route_ui.route_scroll.size.y > 260 and screen.route_ui.node_buttons["L0_N0"].size.x > 100 and screen.route_ui.node_buttons["L0_N0"].size.y >= 70, "Map rooms remain readable and scrollable: " + str(viewport))
		await suite.capture("13a-map-" + str(viewport.x) + "x" + str(viewport.y))
		screen.route_ui.preview_node("L0_N0")
		await suite.capture("13a-battle-preview-" + str(viewport.x))
	suite.root.size = Vector2i(1280, 1700)
	await frames()
	screen.route_ui.show_route(screen.run_state)
	await frames()
	await suite.capture("13a-map-all-eight-floors")
	suite.root.size = Vector2i(1280, 800)
	await frames()
	for row: Array in [["L1_N0", "camp"], ["L1_N1", "recruit"], ["L1_N2", "event"], ["L3_N0", "shop"]]:
		screen.route_ui.preview_node(row[0])
		await suite.capture("13a-" + row[1] + "-preview")
	screen.route_ui.hide()
	screen.route_ui.show_route(screen.run_state)
	await frames()
	suite.check(screen.run_state.export_data() == original, "Closing and reopening map preserves exact business state")
	for iteration: int in 30:
		screen.route_ui.show_route(screen.run_state)
		await frames()
		suite.check(screen.route_ui.node_buttons["L0_N0"].pressed.get_connections().size() == 1, "Map rebuild has one node dispatch connection: " + str(iteration))
	suite.check(screen.route_ui.route_scroll.scroll_vertical == 0, "Initial map keeps its independent start marker visible")
	await click(screen.route_ui.node_buttons["L0_N0"])
	suite.check(screen.battle != null and screen.run_state.current_node_id == "L0_N0", "Actual map button enters the existing Battle")
	if screen.battle != null:
		screen.battle.enemy_turn_delay = 60.0
		await wait_until(func() -> bool: return not screen.battle.presentation_busy(), "Initial battle presentation drains")
		await click(screen.debug_clear_button)
		await wait_until(func() -> bool: return screen.battle == null and screen.run_state.run_phase == State.RunPhase.SKILL_REWARD, "Actual Battle finishes and releases")
		await click(screen.reward_ui.skip_button)
		await wait_until(func() -> bool: return not screen.reward_ui.next_button.disabled, "Skill reward result completes")
		await click(screen.reward_ui.next_button)
		await frames()
		suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.run_state.completed_node_ids == ["L0_N0"] and screen.run_state.debug_assisted, "Battle returns to the same map with its visited edge and honest debug label")
		await suite.capture("13a-map-after-battle")
		suite.check(screen.route_ui.node_buttons["L1_N2"].disabled and not screen.select_route_node("L1_N2"), "Disconnected next room is disabled and rejected by business navigation")
		await suite.capture("13a-map-unreachable-room")
		await click(screen.route_ui.node_buttons["L1_N1"])
		await wait_until(func() -> bool: return screen.recruitment_ui.is_visible_in_tree(), "Recruit room opens through real map input")
		await click(screen.recruitment_ui.choice_buttons[0])
		await wait_until(func() -> bool: return screen.recruitment_ui.confirm_button.visible and not screen.recruitment_ui.confirm_button.disabled, "Recruit confirmation becomes ready")
		await click(screen.recruitment_ui.confirm_button)
		await wait_until(func() -> bool: return screen.recruitment_model.resolved and not screen.recruitment_ui.next_button.disabled, "Recruit acquisition finishes")
		await click(screen.recruitment_ui.next_button)
		await frames()
		suite.check(screen.run_state.living_members().size() == 3 and screen.run_state.completed_node_ids == ["L0_N0", "L1_N1"] and screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION, "Recruit room returns to persistent map with a third actual member")
		await suite.capture("13a-map-after-recruit")
		var saved_graph: Dictionary = screen.run_state.route_graph.export_data()
		screen.route_ui.hide()
		screen.route_ui.show_route(screen.run_state)
		await frames()
		suite.check(screen.run_state.route_graph.export_data() == saved_graph and screen.route_ui.route_scroll.scroll_vertical > 0, "Mid-run map reopens at the actual current floor without regenerating")
	screen.route_ui.shutdown()
	suite.check(screen.route_ui.active_tween_count() == 0 and screen.route_ui.active_proxy_count() == 0, "Map shutdown stops every Tween and proxy")
	suite.ecosystem_observations["dungeon_map"] = path_counts


func paths(graph: RefCounted, id: String, path: Array, output: Array) -> void:
	if id == "END":
		output.append(path.duplicate())
		return
	var next_ids: Array = graph.start_node.outgoing_node_ids if id == "START" else graph.get_node(id).next_node_ids
	var next_path := path.duplicate()
	if id != "START": next_path.append(id)
	for next_id: String in next_ids: paths(graph, next_id, next_path, output)


func frames() -> void:
	await suite.process_frame
	await suite.process_frame
	await suite.process_frame


func click(button: Button) -> void:
	await frames()
	var valid: bool = is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled and suite.root.get_visible_rect().encloses(button.get_global_rect())
	suite.check(valid, "Real Godot input targets a visible enabled map/room button")
	if valid: await suite.click_at(button.get_global_rect().get_center())


func wait_until(predicate: Callable, description: String) -> void:
	var started := Time.get_ticks_msec()
	while not predicate.call() and Time.get_ticks_msec() - started < 10000:
		await suite.process_frame
	suite.check(predicate.call(), description)

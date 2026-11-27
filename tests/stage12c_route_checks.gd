extends Resource

const Helpers = preload("res://tests/stage12a_result_checks.gd")
const State = preload("res://run/run_state.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")

var suite: Variant
var helpers: Resource
var observations: Dictionary = {}


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	await route_interaction_checks()
	await speed_checks()
	await lifecycle_checks()
	suite.ecosystem_observations["animated_route"] = observations.duplicate(true)
	await suite.process_frame
	cleanup()
	await suite.process_frame


func fresh(mode: String = "1") -> Variant:
	await suite.process_frame
	var screen: Variant = await helpers.fresh()
	screen.animation_settings.headless_realtime = true
	screen.animation_settings.skip_animations = mode == "skip"
	screen.animation_settings.speed = float(mode) if mode != "skip" else 1.0
	suite.check(screen.start_run(42, helpers.members()), "Actual Run preparation starts a seeded seven-layer Route: " + mode)
	await frames()
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.route_ui.visible and screen.battle == null and screen.route_ui.animation_settings == screen.animation_settings, "Route owns the shared Run animation settings while the authoritative phase awaits a node choice")
	return screen


func route_interaction_checks() -> void:
	var screen: Variant = await fresh()
	var ui: Variant = screen.route_ui
	var topology: Dictionary = helpers.route_topology(screen.run_state)
	var initial: Dictionary = screen.run_state.export_data()
	var caches: Dictionary = offer_caches(screen)
	seed(712607)
	var expected: Array = [randi(), randi()]
	seed(712607)
	var actual: Array = [randi()]
	for size: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		await layout(screen, size)
		await suite.capture("12c-24-route-seven-by-two-" + str(size.x))
		for id: String in screen.run_state.route_graph.get_available_node_ids():
			await hover(ui, id, "12c-25-route-hover-middle-" + id + "-" + str(size.x))
	await breath(ui)
	for id: String in ui.node_buttons:
		var button: Button = ui.node_buttons[id]
		await suite.hover_at(button.get_global_rect().get_center())
		suite.check(ui.previewed_node_id == id and ui.preview_label.text.contains(screen.run_state.route_graph.get_node(id).display_name), "Real mouse hover previews each public node without entering it: " + id)
	await suite.hover_at(Vector2(8, 8))
	actual.append(randi())
	suite.check(actual == expected and screen.run_state.export_data() == initial and offer_caches(screen) == caches and helpers.route_topology(screen.run_state) == topology, "Hover, available-node breathing and all fourteen previews preserve the global RNG, complete Run, reward caches and graph")
	suite.check(ui.capture_selection("UNKNOWN").is_empty(), "A missing node cannot capture a selection confirmation")
	var invalid: String = String(screen.run_state.route_graph.layers[6][1])
	var signals: Dictionary = {"count": 0}
	ui.node_selected.connect(func(_id: String) -> void: signals.count += 1)
	await click(ui.node_buttons[invalid], "inspect disabled future node", false)
	suite.check(signals.count == 0 and screen.run_state.export_data() == initial and ui.capture_selection(invalid).is_empty() and ui.active_proxy_count() == 0, "Actual future-node click creates no selection, phase change or confirmation proxy")
	var chosen: String = screen.run_state.route_graph.get_available_node_ids()[0]
	var selection: Dictionary = ui.capture_selection(chosen)
	suite.check(not selection.is_empty() and selection.is_read_only() and pure_value(selection) and screen.run_state.export_data() == initial, "Available-node selection capture owns only immutable presentation values and does not mutate the Run")
	var expected_text: String = ui.node_labels[chosen].text
	await suite.hover_at(ui.node_buttons[chosen].get_global_rect().get_center())
	var started: int = Time.get_ticks_usec()
	push_click(ui.node_buttons[chosen].get_global_rect().get_center())
	suite.check(screen.run_state.run_phase == State.RunPhase.IN_BATTLE and screen.run_state.current_node_id == chosen and screen.run_state.visited_node_ids == [chosen] and screen.started_entries.size() == 1 and not ui.visible, "Actual available-node click commits the node and enters one Battle immediately before selection animation completion")
	suite.check(signals.count == 1 and ui.active_proxy_count() == 1 and ui.active_tween_count() >= 1, "Exactly one accepted node signal starts one confirmation proxy which survives Route hide")
	var locked: Dictionary = screen.run_state.export_data()
	push_click(ui.node_buttons[chosen].get_global_rect().get_center())
	suite.check(not screen.select_route_node(chosen) and not screen.select_route_node(invalid) and screen.run_state.export_data() == locked and screen.started_entries.size() == 1 and signals.count == 1, "Repeated real input and direct invalid commands cannot commit or enter a second Battle")
	suite.check(not ui.play_selection(selection), "An accepted view generation cannot replay its captured confirmation a second time")
	ui.node_labels[chosen].text = "Changed after logical commit"
	var middle: Dictionary = await selection_middle(ui, chosen, expected_text)
	suite.check(not middle.is_empty(), "Hidden Route confirmation has a real intermediate visible proxy frame copied from the accepted node")
	await suite.capture("12c-25b-route-selection-confirm-middle")
	await wait_until(func() -> bool: return ui.active_proxy_count() == 0 and ui.active_tween_count() == 0, "Accepted Route confirmation completes once with no remaining proxy or Tween")
	observations["initial_selection"] = {"node_id": chosen, "snapshot": selection, "middle": middle, "elapsed_seconds": (Time.get_ticks_usec() - started) / 1000000.0, "signals": signals.count}
	await complete_first_layers(screen)
	suite.check(helpers.route_topology(screen.run_state) == topology and screen.run_state.route_graph.validate().is_empty(), "Real Battle and Utility progression preserve the original seeded seven-by-two graph")
	var repeated: Variant = await fresh()
	suite.check(helpers.route_topology(repeated.run_state) == topology, "A fresh Run with the same seed reproduces the exact route graph after all visual interactions")


func layout(screen: Variant, size: Vector2i) -> void:
	suite.root.size = size
	await frames()
	if OS.get_cmdline_user_args().has("--capture"): await RenderingServer.frame_post_draw
	var ui: Variant = screen.route_ui
	var graph: Variant = screen.run_state.route_graph
	suite.check(graph.layers.size() == 7 and graph.layers.all(func(layer: Array) -> bool: return layer.size() == 2) and ui.node_buttons.size() == 14 and ui.node_labels.size() == 14, "Route keeps seven layers with exactly two real node Buttons at both window sizes: " + str(size))
	var previous_y: float = -INF
	for layer: Array in graph.layers:
		var left: Button = ui.node_buttons[layer[0]]
		var right: Button = ui.node_buttons[layer[1]]
		var left_rect: Rect2 = left.get_global_rect()
		var right_rect: Rect2 = right.get_global_rect()
		suite.check(is_equal_approx(left_rect.position.y, right_rect.position.y) and is_equal_approx(left_rect.size.y, right_rect.size.y) and left_rect.end.x < right_rect.position.x and left_rect.position.y > previous_y, "Fixed left and right route roots retain their row, lane order and spacing: " + String(layer[0]) + "/" + str(size))
		previous_y = left_rect.position.y
		for button: Button in [left, right]:
			var id: String = button.get_meta("node_id")
			var face: Control = button.visual_root
			suite.check(button.is_visible_in_tree() and ui.route_scroll.get_global_rect().encloses(button.get_global_rect()) and ui.route_scroll.get_global_rect().encloses(face.get_global_rect()) and button.scale.is_equal_approx(Vector2.ONE) and face.get_global_rect().encloses(ui.node_labels[id].get_global_rect()), "Each route Button, visual face and public label fits the actual route viewport: " + id + "/" + str(size))
			suite.check(button.disabled == (ui.node_status(id) != "AVAILABLE") and button.tooltip_text.contains(graph.get_node(id).display_name), "Availability and complete public preview remain truthful for every route node: " + id)
	if not observations.has("layout"): observations["layout"] = []
	observations.layout.append({"window_size": str(size), "ui_size": str(ui.size), "route_scroll": str(ui.route_scroll.get_global_rect()), "first_left": str(ui.node_buttons["L0_N0"].get_global_rect()), "last_right": str(ui.node_buttons["L6_N1"].get_global_rect())})


func hover(ui: Variant, id: String, screenshot: String) -> void:
	var button: Button = ui.node_buttons[id]
	var root_rect: Rect2 = button.get_global_rect()
	var intermediate := false
	var captured := false
	await suite.hover_at(root_rect.get_center())
	var deadline: int = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		push_hover(root_rect.get_center())
		var factor: float = button.visual_root.scale.x
		intermediate = intermediate or (factor > 1.001 and factor < 1.049)
		if not captured and factor > 1.01 and factor < 1.049:
			await suite.capture(screenshot)
			captured = true
		if is_equal_approx(factor, 1.05): break
		await suite.process_frame
	suite.check(intermediate and is_equal_approx(button.visual_root.scale.x, 1.05) and button.get_global_rect() == root_rect and button.scale.is_equal_approx(Vector2.ONE) and ui.route_scroll.get_global_rect().encloses(button.visual_root.get_global_rect()), "Real route hover interpolates to 1.05 inside its Scroll viewport while the Button root remains fixed: " + id)
	await suite.hover_at(Vector2(8, 8))
	await wait_until(func() -> bool: return button.visual_root.scale.is_equal_approx(Vector2.ONE) and button.interaction_tween_count() == 0, "Real mouse leave restores the route visual and stops its interaction Tween: " + id)
	suite.check(button.get_global_rect() == root_rect, "Route mouse leave preserves root position and size: " + id)


func breath(ui: Variant) -> void:
	await suite.hover_at(Vector2(8, 8))
	var id: String = ui._available_ids[0]
	var button: Button = ui.node_buttons[id]
	var minimum: float = INF
	var maximum: float = -INF
	var colors: Dictionary = {}
	var deadline: int = Time.get_ticks_msec() + 1300
	while Time.get_ticks_msec() < deadline:
		minimum = minf(minimum, button.breath_strength)
		maximum = maxf(maximum, button.breath_strength)
		var style: StyleBoxFlat = button.visual_root.get_theme_stylebox("panel") as StyleBoxFlat
		if style != null: colors[str(style.border_color)] = true
		await suite.process_frame
	suite.check(maximum - minimum > 0.05 and colors.size() > 2 and button.scale.is_equal_approx(Vector2.ONE) and button.visual_root.scale.is_equal_approx(Vector2.ONE), "Available nodes show sampled 1.2-second border breathing without moving or scaling their layout roots")
	observations["breathing"] = {"seconds_sampled": 1.3, "minimum": minimum, "maximum": maximum, "distinct_border_colors": colors.size()}


func complete_first_layers(screen: Variant) -> void:
	var battle: Variant = await helpers.bind_battle(screen)
	if battle == null:
		suite.check(false, "Route progression has the actual selected Battle")
		return
	await battle.presentation.drain()
	await click(screen.debug_clear_button, "complete selected Battle with the development clear")
	await wait_until(func() -> bool: return screen.battle == null and screen.run_state.run_phase == State.RunPhase.SKILL_REWARD, "Actual development clear completes and releases the selected Battle before Skill Reward")
	suite.battle = null
	await click(screen.reward_ui.skip_button, "skip existing Skill reward")
	await click(screen.reward_ui.next_button, "return from Skill reward to route")
	var card_id: String = ""
	for id: String in screen.run_state.route_graph.get_available_node_ids():
		if screen.run_state.route_graph.get_node(id).node_type == RouteNode.NodeType.CARD_REWARD: card_id = id
	suite.check(not card_id.is_empty(), "The actual first Utility layer contains its published Card reward node")
	if card_id.is_empty(): return
	await click(screen.route_ui.node_buttons[card_id], "enter the available Card utility")
	suite.check(screen.run_state.run_phase == State.RunPhase.CARD_REWARD and screen.run_state.current_node_id == card_id and screen.battle == null and not screen.route_ui.visible, "Utility node commits immediately and hides its Route while confirmation remains presentation only")
	await wait_until(func() -> bool: return screen.route_ui.active_proxy_count() == 0, "Utility selection confirmation finishes without delaying its reward phase")
	await click(screen.node_ui.skip_button, "skip actual Card utility")
	await click(screen.node_ui.next_button, "finish Card utility and return to route")
	var ui: Variant = screen.route_ui
	var before: Dictionary = screen.run_state.export_data()
	var counts: Dictionary = {"CURRENT": 0, "VISITED": 0, "AVAILABLE": 0, "FUTURE": 0, "LOCKED": 0}
	for id: String in ui.node_buttons:
		var button: Button = ui.node_buttons[id]
		var status: String = ui.node_status(id)
		counts[status] += 1
		if status == "AVAILABLE": continue
		await click(button, "inspect protected " + status + " node " + id, false)
		suite.check(button.disabled and screen.run_state.export_data() == before and ui.capture_selection(id).is_empty() and ui.active_proxy_count() == 0, "Actual Current, Visited, Locked and Future clicks cannot revisit or play a gain effect: " + status + "/" + id)
	suite.check(counts == {"CURRENT": 1, "VISITED": 1, "AVAILABLE": 2, "FUTURE": 8, "LOCKED": 2}, "Real Battle and Utility progression expose all five route statuses with the original fourteen-node structure")
	await suite.capture("12c-24b-route-five-authoritative-states")
	observations["progressed_states"] = counts


func speed_checks() -> void:
	var baseline: Dictionary = {}
	var rows: Array[Dictionary] = []
	for mode: String in ["1", "2", "4", "skip"]:
		var screen: Variant = await fresh(mode)
		var ui: Variant = screen.route_ui
		var id: String = screen.run_state.route_graph.get_available_node_ids()[0]
		var button: Button = ui.node_buttons[id]
		await suite.hover_at(button.get_global_rect().get_center())
		var started: int = Time.get_ticks_usec()
		push_click(button.get_global_rect().get_center())
		var committed: Dictionary = screen.run_state.export_data()
		suite.check(screen.run_state.run_phase == State.RunPhase.IN_BATTLE and screen.run_state.visited_node_ids == [id] and screen.started_entries.size() == 1 and not ui.visible, "1x, 2x, 4x and Skip all commit the same node and Battle synchronously: " + mode)
		if mode == "skip": suite.check(ui.active_proxy_count() == 0 and ui.active_tween_count() == 0, "Skip commits the actual route without a visual proxy or transient presentation lock")
		await wait_until(func() -> bool: return ui.active_proxy_count() == 0 and ui.active_tween_count() == 0, "Route speed mode leaves no selection proxy or Tween: " + mode)
		var elapsed: float = (Time.get_ticks_usec() - started) / 1000000.0
		var expected: float = 0.0 if mode == "skip" else 0.15 / float(mode)
		suite.check(elapsed <= expected + 0.10 and (mode == "skip" or elapsed >= expected * 0.5), "Measured Route confirmation follows the shared speed duration within frame tolerance: " + mode)
		suite.check(screen.run_state.export_data() == committed and screen.started_entries.size() == 1, "Finishing Route visuals cannot replay selection, modify a member or advance a phase: " + mode)
		var facts: Dictionary = {"run": committed, "started_entries": screen.started_entries.duplicate(true)}
		if baseline.is_empty(): baseline = facts
		else: suite.check(facts == baseline, "1x, 2x, 4x and Skip preserve identical complete Run and selected-encounter facts: " + mode)
		rows.append({"mode": mode, "expected_seconds": expected, "observed_seconds": elapsed, "phase": screen.run_state.run_phase, "selected": id, "proxy_count": ui.active_proxy_count(), "tween_count": ui.active_tween_count()})
	observations["speed_modes"] = rows


func lifecycle_checks() -> void:
	var rows: Array[Dictionary] = []
	for mode: String in ["hide_hover", "remove_hover", "shutdown_hover", "rebuild", "shutdown_selection", "remove_selection", "skip_selection"]:
		var screen: Variant = await fresh()
		var ui: Variant = screen.route_ui
		var id: String = screen.run_state.route_graph.get_available_node_ids()[0]
		var button: Button = ui.node_buttons[id]
		await suite.hover_at(button.get_global_rect().get_center())
		var snapshot: Dictionary = ui.capture_selection(id)
		if mode.ends_with("selection"): push_click(button.get_global_rect().get_center())
		var before: Dictionary = screen.run_state.export_data()
		if mode == "hide_hover": ui.hide()
		elif mode.begins_with("remove"): screen.remove_child(ui)
		elif mode.begins_with("shutdown"): ui.shutdown()
		elif mode == "rebuild":
			ui.show_route(screen.run_state)
			suite.check(not ui.play_selection(snapshot), "Rebuilding the same authoritative Route rejects an old view-generation snapshot")
		else: screen.animation_settings.skip_animations = true
		await frames()
		screen.animation_settings.speed = 4.0
		screen.animation_settings.skip_animations = false
		await frames()
		suite.check(ui.active_proxy_count() == 0 and ui.active_tween_count() == 0 and screen.run_state.export_data() == before, "Route hide, exit, shutdown and Skip clean presentation without stale callbacks or extra commits: " + mode)
		if mode == "shutdown_hover":
			push_click(button.get_global_rect().get_center())
			suite.check(button.disabled and ui.capture_selection(id).is_empty() and not ui.play_selection(snapshot) and screen.run_state.export_data() == before, "A retained visible Route Button cannot dispatch or animate after shutdown")
		rows.append({"mode": mode, "phase": screen.run_state.run_phase, "proxy_count": ui.active_proxy_count(), "tween_count": ui.active_tween_count()})
		if mode.begins_with("remove"):
			ui.free()
			screen.route_ui = null
	observations["lifecycle"] = rows


func selection_middle(ui: Variant, id: String, expected_text: String) -> Dictionary:
	var deadline: int = Time.get_ticks_msec() + 3000
	while ui.active_proxy_count() > 0 and Time.get_ticks_msec() < deadline:
		var proxy: Control = ui.selection_proxy
		var label: Label
		if is_instance_valid(proxy):
			for child: Node in proxy.get_children():
				if child is Label: label = child
			var progress: float = ui.selection_progress
			if label != null and label.text == expected_text and proxy.is_visible_in_tree() and progress > 0.01 and progress < 0.99 and proxy.scale.x > 1.001 and proxy.scale.x < 1.051 and proxy.modulate.a > 0.0 and proxy.modulate.a < 0.99:
				return {"node_id": id, "text": label.text, "progress": progress, "scale": proxy.scale.x, "alpha": proxy.modulate.a, "rect": str(proxy.get_global_rect()), "visible_after_route_hide": not ui.visible and proxy.is_visible_in_tree()}
		await suite.process_frame
	return {}


func offer_caches(screen: Variant) -> Dictionary:
	return {"skills": screen.reward_model.offers_cache.duplicate(true), "cards": screen.card_reward_model.offers_cache.duplicate(true), "traits": screen.trait_reward_model.offers_cache.duplicate(true), "skill_generation": screen.reward_model.reward_generation_count, "card_generation": screen.card_reward_model.reward_generation_count, "trait_generation": screen.trait_reward_model.reward_generation_count}


func pure_value(value: Variant) -> bool:
	if value is Dictionary:
		for key: Variant in value:
			if not pure_value(key) or not pure_value(value[key]): return false
		return true
	if value is Array:
		for item: Variant in value:
			if not pure_value(item): return false
		return true
	return typeof(value) in [TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_VECTOR2, TYPE_VECTOR2I, TYPE_RECT2, TYPE_RECT2I, TYPE_COLOR]


func click(button: Button, label: String, enabled: bool = true) -> void:
	await frames()
	var valid: bool = is_instance_valid(button) and button.is_visible_in_tree() and suite.root.get_visible_rect().encloses(button.get_global_rect()) and (not enabled or not button.disabled)
	suite.check(valid, "Actual route input targets a visible " + ("enabled" if enabled else "public") + " Button: " + label)
	if valid: await suite.click_at(button.get_global_rect().get_center())


func push_click(position: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = pressed
		suite.root.push_input(event, true)


func push_hover(position: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	suite.root.push_input(event, true)


func wait_until(predicate: Callable, label: String) -> bool:
	var deadline: int = Time.get_ticks_msec() + 4000
	while not predicate.call() and Time.get_ticks_msec() < deadline: await suite.process_frame
	var passed: bool = predicate.call()
	suite.check(passed, label)
	return passed


func frames() -> void:
	await suite.process_frame
	await suite.process_frame


func cleanup() -> void:
	if is_instance_valid(suite.run_screen):
		suite.run_screen.shutdown()
		suite.run_screen.free()
	suite.run_screen = null
	suite.battle = null

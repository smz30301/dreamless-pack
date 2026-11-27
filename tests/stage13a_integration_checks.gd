extends Resource

const State = preload("res://run/run_state.gd")
const Room = preload("res://run/run_route_node_data.gd")
const Helpers = preload("res://tests/stage12a_result_checks.gd")
const RunScene = preload("res://scenes/run_test.tscn")
const Plain = preload("res://run/battle_result_data.gd")
var suite: Variant
var screen: Variant
var observations: Dictionary = {}


func run(test_suite: Variant) -> void:
	suite = test_suite
	await route("A", ["L0_N0", "L1_N0", "L2_N0", "L3_N0", "L4_N0", "L5_N0", "L6_N0", "L7_N0"])
	suite.check(screen.run_state.living_members().size() == 2 and screen.run_state.supply.food_consumed_total == 14 and screen.run_state.recruitment_history.is_empty(), "Run A keeps two dogs and pays fourteen food across seven legal floor moves")
	await route("B", ["L0_N1", "L1_N1", "L2_N2", "L3_N2", "L4_N2", "L5_N1", "L6_N2", "L7_N2"])
	suite.check(screen.run_state.living_members().size() == 4 and screen.run_state.recruitment_history.size() == 2 and screen.run_state.supply.shortage_count == 1 and screen.run_state.supply.food_consumed_total > 14, "Run B grows to four dogs, spends more food and explicitly resolves its shortage")
	await route("T", ["L0_N2", "L1_N2", "L2_N2", "L3_N2", "L4_N2", "L5_N2", "L6_N2", "L7_N2"])
	suite.check(screen.run_state.card_reward_history.size() == 2 and screen.run_state.trait_reward_history.size() == 1 and screen.run_state.run_deck_state.card_definition_ids.size() == 14 and not screen.run_state.party_members[0].trait_id.is_empty(), "Card and Trait rooms use the original models and persist into the final Battle")
	suite.ecosystem_observations["integrated_runs"] = observations


func route(name: String, path: Array) -> void:
	if is_instance_valid(suite.run_screen):
		suite.run_screen.shutdown()
		suite.run_screen.free()
	screen = RunScene.instantiate()
	suite.run_screen = screen
	suite.root.add_child(screen)
	suite.current_scene = screen
	await frames()
	suite.check(screen.start_run(42, Helpers.new().members()), "Integrated controlled Run starts: " + name)
	for node_id: String in path:
		await frames()
		var food_before: int = screen.run_state.supply.food
		var living_before: int = screen.run_state.living_members().size()
		var visited_before: int = screen.run_state.visited_node_ids.size()
		var button: Button = screen.route_ui.node_buttons[node_id]
		screen.route_ui.route_scroll.ensure_control_visible(button)
		await click(button)
		if screen.ration_model.pending():
			var pending_before: Dictionary = screen.run_state.export_data()
			suite.check(not screen.select_route_node(node_id) and not screen.run_state.select_route_node(node_id) and screen.run_state.export_data() == pending_before, "Pending ration popup cannot be bypassed by controller or state")
			var recipients: Array[String] = screen.run_state.active_party_member_ids.slice(0, screen.run_state.supply.food)
			for id: String in recipients: await click(screen.ration_ui.member_buttons[id])
			await click(screen.ration_ui.confirm_button)
		var node: RefCounted = screen.run_state.route_graph.get_node(node_id)
		suite.check(screen.run_state.current_node_id == node_id and screen.run_state.supply.food == food_before - (mini(food_before, living_before) if visited_before > 0 else 0) and not screen.run_state.complete_route_node() and not screen.run_state.select_route_node("L7_N0"), "Room entry pays once and refuses unfinished-room completion or another room: " + node_id)
		if node.node_type != Room.NodeType.BATTLE:
			await wait_until(func() -> bool: return screen.route_ui.active_proxy_count() == 0 and screen.route_ui.active_tween_count() == 0, "Room map transition settles before input and screenshots")
		match node.node_type:
			Room.NodeType.BATTLE: await battle_room(name)
			Room.NodeType.RECRUIT:
				await click(screen.recruitment_ui.choice_buttons[0])
				await wait_until(func() -> bool: return not screen.recruitment_ui.presentation_busy(), "Integrated Recruit confirmation is ready")
				await click(screen.recruitment_ui.confirm_button)
				await wait_until(func() -> bool: return not screen.recruitment_ui.next_button.disabled, "Integrated Recruit acquisition drains")
				await click(screen.recruitment_ui.next_button)
			Room.NodeType.REST:
				await click(screen.node_ui.choice_buttons[2])
				await click(screen.node_ui.next_button)
			Room.NodeType.SHOP:
				await click(screen.shop_ui.choice_buttons[0])
				await wait_until(func() -> bool: return not screen.shop_ui.presentation_busy(), "Integrated Shop confirmation is ready")
				await click(screen.shop_ui.confirm_button)
				await click(screen.shop_ui.skip_button)
			Room.NodeType.EVENT:
				var choices: Array = screen.event_ui.choice_buttons
				var selected: Button = choices[0] if not choices[0].disabled else choices[1]
				await click(selected)
				await click(screen.event_ui.next_button)
			Room.NodeType.CARD_REWARD:
				await suite.capture("13a-card-room-" + name.to_lower() + "-" + str(node.layer_index))
				await click(screen.node_ui.choice_buttons[0])
				await wait_until(func() -> bool: return not screen.node_ui.next_button.disabled, "Original Card acquisition drains")
				await click(screen.node_ui.next_button)
			Room.NodeType.TRAIT_REWARD:
				await click(screen.node_ui.member_buttons["RUN_DOG_1"])
				await suite.capture("13a-trait-room")
				await click(screen.node_ui.choice_buttons[0])
				await wait_until(func() -> bool: return not screen.node_ui.next_button.disabled, "Original Trait acquisition drains")
				await click(screen.node_ui.next_button)
		if node.layer_index < 7:
			var after: Dictionary = screen.run_state.export_data()
			suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.run_state.completed_node_ids.size() == node.layer_index + 1 and not screen.select_route_node(node_id) and screen.run_state.export_data() == after, "Completed room cannot be reopened or pay twice: " + node_id)
			await suite.capture("13a-integrated-" + name.to_lower() + "-floor-" + str(node.layer_index + 1))
	var battle_income: Array = screen.run_state.supply.currency_gains.filter(func(row: Dictionary) -> bool: return row.source == "BATTLE_VICTORY")
	suite.check(screen.run_state.run_phase == State.RunPhase.RUN_VICTORY and screen.run_state.completed_battles.size() == 4 and screen.run_state.node_history.size() == 8 and screen.run_state.supply.movement_history.size() == 8 and battle_income.size() == 4 and screen.run_state.debug_clear_count == 4 and screen.run_state.debug_assisted and Plain.is_plain(screen.summary_data()), "Eight real rooms finish exactly four Battles with independent income and honest DEBUG_ASSISTED: " + name)
	suite.check(battle_income.all(func(row: Dictionary) -> bool: return int(row.food_after) - int(row.food_before) == 2 and int(row.currency_after) - int(row.currency_before) == 3), "Each formal victory has its own exact configured resource receipt")
	observations[name] = {"run_seed": 42, "route": path, "debug_assisted": true, "battles": 4,
		"active_count": screen.run_state.living_members().size(), "food": screen.run_state.supply.export_data(), "elapsed_playtime_claim": false}
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	suite.write_json_11bc("controlled-run-" + name.to_lower() + "-" + mode + ".json", screen.summary_data())
	await suite.capture("13a-integrated-" + name.to_lower() + "-summary")


func battle_room(name: String) -> void:
	if not is_instance_valid(screen.battle):
		suite.check(false, "Integrated Battle exists")
		return
	screen.battle.enemy_turn_delay = 60.0
	await wait_until(func() -> bool: return not screen.battle.presentation_busy(), "Integrated Battle initial presentation drains")
	suite.check(screen.battle.player_units.size() == screen.run_state.living_members().size() and screen.battle.deck.total_cards == screen.run_state.run_deck_state.card_definition_ids.size(), "Existing Battle uses the current real squad and shared physical deck")
	for actor: Node2D in screen.battle.player_units:
		for member: RefCounted in screen.run_state.living_members():
			if String(actor.name) == member.run_member_id:
				suite.check(actor.hp == member.current_hp and actor.stress == member.current_stress and actor.loadout.active_skill_ids == member.active_skill_ids and actor.loadout.trait_id == member.trait_id, "Persistent resources and formal builds reach fresh runtime: " + member.run_member_id)
	await suite.capture("13a-integrated-" + name.to_lower() + "-battle-" + str(screen.run_state.current_room_index + 1))
	await click(screen.debug_clear_button)
	await wait_until(func() -> bool: return screen.battle == null, "Integrated Battle result releases runtime")
	if screen.run_state.has_skill_reward():
		if screen.run_state.current_room_index == 0:
			suite.check(screen.select_reward_member("RUN_DOG_1"), "Original Skill Reward selects an active member")
			await suite.capture("13a-skill-reward-" + name.to_lower())
			await click(screen.reward_ui.offer_buttons[0])
		else: await click(screen.reward_ui.skip_button)
		await wait_until(func() -> bool: return not screen.reward_ui.next_button.disabled, "Original Skill Reward acquisition drains")
		await click(screen.reward_ui.next_button)


func frames() -> void:
	await suite.process_frame
	await suite.process_frame
	await suite.process_frame


func click(button: Button) -> void:
	await frames()
	var valid: bool = is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled
	suite.check(valid, "Integrated real Godot input targets a visible enabled button")
	if valid: await suite.click_at(button.get_global_rect().get_center())


func wait_until(predicate: Callable, description: String) -> void:
	var started := Time.get_ticks_msec()
	while not predicate.call() and Time.get_ticks_msec() - started < 10000: await suite.process_frame
	suite.check(predicate.call(), description)

extends "res://tests/card_test_checks.gd"

const SandboxScene = preload("res://scenes/combat_sandbox.tscn")
const Sandbox = preload("res://sandbox/combat_sandbox.gd")
const Diagnostics = preload("res://sandbox/combat_diagnostics.gd")
var sandbox: Sandbox
var observations: Dictionary = {}


func open_scenario(index: int) -> void:
	sandbox.select_scenario(index)
	bind_battle()
	await process_frame
	await process_frame


func bind_battle() -> void:
	battle = sandbox.battle
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)
	battle.enemy_turn_delay = 0.01


func click_hex(coordinate: Vector2i) -> void:
	var offset: Vector2 = sandbox.viewport.get_parent().get_global_position()
	await click_at(offset + battle.grid.to_global(battle.grid.hex_to_pixel(coordinate)))


func click_card(index: int) -> void:
	await process_frame
	await process_frame
	var button: Button = battle.hand_ui.cards_row.get_child(index)
	await click_at(sandbox.viewport.get_parent().get_global_position() + button.get_global_rect().get_center())


func signature() -> Array:
	var data: Array = []
	for entry in battle.initiative_queue:
		data.append([String(entry.unit.name), entry.hidden_roll, entry.initiative_score])
	return data


func save_observation(name: String) -> void:
	observations[name] = sandbox.diagnostics.export_data()


func _run() -> void:
	if report_dir == "res://../reports/battle-stage5/battle/":
		report_dir = "res://../reports/battle-stage6/sandbox/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir))
	root.size = Vector2i(1280, 800)
	sandbox = SandboxScene.instantiate()
	root.add_child(sandbox)
	bind_battle()
	await process_frame
	await process_frame
	var normal_battle := BattleScene.instantiate()
	for i in range(5):
		await open_scenario(i)
		for dog in dogs:
			var baseline: Player = normal_battle.get_node("HexGrid/" + String(dog.name))
			check([dog.max_hp, dog.max_ap, dog.speed, dog.move_range_per_ap, dog.attack_damage, dog.attack_range, dog.attack_ap_cost] == [baseline.max_hp, baseline.max_ap, baseline.speed, baseline.move_range_per_ap, baseline.attack_damage, baseline.attack_range, baseline.attack_ap_cost], "Battle entry and scenario %d share %s base attributes" % [i + 1, dog.name])
		check(sandbox.last_error.is_empty() and battle.grid.cells.size() == 63, "Scenario %d loads valid map and resource" % (i + 1))
		check(dogs.size() == 2 and enemies.size() == 3 and occupied_hexes().size() == 5, "Scenario %d has unique occupancy" % (i + 1))
		check(battle.deck.hand.size() == 5 and battle.deck.validate_deck_integrity(), "Scenario %d has five physical opening cards" % (i + 1))
		check([dogs[0].max_hp, dogs[0].max_ap, dogs[0].speed, dogs[0].move_range_per_ap, dogs[0].attack_damage, dogs[0].attack_range] == [12, 3, 4, 2, 4, 1], "Dog A prototype in scenario %d" % (i + 1))
		check([dogs[1].max_hp, dogs[1].max_ap, dogs[1].speed, dogs[1].move_range_per_ap, dogs[1].attack_damage, dogs[1].attack_range] == [8, 3, 6, 3, 2, 2], "Dog B prototype in scenario %d" % (i + 1))
		check(not battle.order_label.text.contains("Roll") and not battle.order_label.text.contains("Total"), "Scenario %d hides rolls/totals" % (i + 1))
		await capture("0%d-scenario" % (i + 1))
		var fonts_ok := true
		for control in battle.find_children("*", "Control", true, false):
			if control is Label or control is Button:
				for character in control.text:
					var code: int = character.unicode_at(0)
					if code >= 0x4E00 and code <= 0x9FFF:
						fonts_ok = fonts_ok and control.get_theme_font("font").has_char(code)
		check(fonts_ok, "Scenario %d Chinese glyph coverage is complete" % (i + 1))
	normal_battle.free()

	# 调试初始 HP/AP 不被 _ready 或首次回合恢复覆盖，之后恢复正常规则。
	var setup_resource: Resource = sandbox.SCENARIOS[0]
	var original_setup: Array = setup_resource.player_setup.duplicate(true)
	setup_resource.player_setup[0].hp = 7
	setup_resource.player_setup[0].ap = 1
	await open_scenario(0)
	setup_resource.player_setup.assign(original_setup)
	check(dogs[0].hp == 7 and dogs[0].ap == 1, "Configured current HP/AP survive scene readiness and first own turn")
	await next_unit()
	await next_unit()
	await wait_enemy()
	if battle.current_acting_unit == dogs[1]: await next_unit()
	await wait_enemy()
	check(battle.current_acting_unit == dogs[0] and dogs[0].ap == 3, "Subsequent own turn restores normal maximum AP")
	await open_scenario(0)
	var live_id := battle.get_instance_id()
	var original_hex: Vector2i = setup_resource.player_setup[0].hex
	setup_resource.player_setup[0].hex = setup_resource.enemy_setup[0].hex
	sandbox.restart_scenario()
	check(not sandbox.last_error.is_empty() and sandbox.battle.get_instance_id() == live_id, "Invalid overlapping setup is rejected before destroying current battle")
	setup_resource.player_setup[0].hex = original_hex

	await open_scenario(0)
	var fixed := signature()
	var deck_order: Array = battle.deck.draw_pile.map(func(card): return card.data.id)
	var orphan_baseline: int = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	for restart in range(10):
		battle.handle_hex_click(dogs[0].hex_coordinate)
		battle.select_card(battle.deck.hand[0])
		battle.play_selected_card(enemies[0].hex_coordinate)
		var old_battle: WeakRef = weakref(battle)
		var old_card: WeakRef = weakref(battle.deck.hand[0])
		sandbox.restart_scenario()
		bind_battle()
		await process_frame
		await process_frame
		check(old_battle.get_ref() == null and old_card.get_ref() == null, "Restart %d releases old battle and card instances" % (restart + 1))
		check(signature() == fixed and battle.round_number == 1 and battle.current_acting_unit == dogs[0], "Restart %d restores exact seed/queue/actor" % (restart + 1))
		check(dogs[0].hp == 12 and dogs[0].ap == 3 and enemies[0].hp == 8 and occupied_hexes().size() == 5 and battle.deck.hand.size() == 5 and battle.deck.discard_pile.is_empty() and clear_ranges() and battle.selected_card == null, "Restart %d clears previous gameplay state" % (restart + 1))
		check(sandbox.diagnostics.cards_played == 0 and sandbox.diagnostics.intent_changes == 0 and battle.combat_event.get_connections().size() == 1, "Restart %d resets diagnostics without duplicate connection" % (restart + 1))
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == orphan_baseline, "Ten restarts leave no additional orphan nodes")
	check(battle.deck.draw_pile.map(func(card): return card.data.id) == deck_order, "Debug draw pile reproduces ordered physical cards")
	observations["restart_stress"] = {"restarts": 10, "orphan_baseline": orphan_baseline, "orphan_after": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))}
	var old_generation := sandbox.generation
	await click_at(sandbox.restart_button.get_global_rect().get_center())
	bind_battle()
	check(sandbox.generation == old_generation + 1 and signature() == fixed, "Actual Restart button rebuilds exactly once with same seed")

	var distinct: Array = []
	for seed_value in [1, 2, 3, 64]:
		sandbox.seed_input.value = seed_value
		sandbox.restart_scenario()
		bind_battle()
		var order := signature().map(func(row): return row[0])
		if not distinct.has(order):
			distinct.append(order)
	check(distinct.size() > 1, "Different seeds permit different orders")
	sandbox.fixed_seed.button_pressed = false
	sandbox.restart_scenario()
	bind_battle()
	check(battle.debug_fixed_seed == -1 and battle.deck.shuffle_seed == -1, "Random mode enables independent randomized generators")
	await open_scenario(4)
	var before_rng: int = battle._initiative_rng.state
	var before_order := signature()
	var simulation := sandbox.simulate_initiative(1000, 12345)
	check(battle._initiative_rng.state == before_rng and signature() == before_order and battle.round_number == 1, "1000-round simulation never mutates live RNG/queue/round")
	check(simulation == sandbox.simulate_initiative(1000, 12345), "Simulation seed reproduces statistics")
	check(simulation.units.DogA.first > 0 and simulation.units.DogB.first > 0, "Higher speed does not guarantee earlier position every round")
	observations["initiative_simulation"] = simulation
	sandbox.show_simulation()
	await capture("06-initiative-simulation")
	sandbox.summary_dialog.hide()

	await open_scenario(0)
	check(battle.current_acting_unit == dogs[0], "AP decision fixture begins with Dog A using legitimate fixed seed")
	await click_hex(dogs[0].hex_coordinate)
	check(not battle.movement_range.is_empty() and battle.attack_targets.has(enemies[0].hex_coordinate), "Actual SubViewport mouse input selects current actor and reveals actions")
	var previous_intent := sandbox.diagnostics.intent_changes
	var event_count := sandbox.diagnostics.events.size()
	await hover_at(sandbox.viewport.get_parent().get_global_position() + battle.grid.to_global(dogs[1].position))
	check(battle.preview_label.text.contains("小狗 B") and battle.preview_label.text.contains("速度 6") and battle.preview_label.text.contains("移动 3"), "Hover inspects non-current dog stats")
	await click_hex(dogs[1].hex_coordinate)
	check(battle.current_acting_unit == dogs[0] and battle.selected_unit == dogs[0] and dogs[1].ap == 3, "Inspecting Dog B never transfers control or spends its AP")
	check(sandbox.diagnostics.events.size() == event_count, "Hover/select operations are not diagnostic actions")
	for repeat in range(5):
		battle.refresh_enemy_intents()
	check(sandbox.diagnostics.intent_changes == previous_intent, "Identical intent refreshes do not count changes")
	await click_card(0)
	check(battle.selected_card != null, "Actual card button in embedded battle accepts input")
	check(not battle.play_selected_card(Vector2i(8, 6)) and sandbox.diagnostics.cards_played == 0, "Invalid target records no card/AP/effect")
	battle.cancel_card_targeting()
	check(sandbox.diagnostics.cards_played == 0, "Cancel targeting is not a played card")
	battle.handle_hex_click(enemies[0].hex_coordinate)
	check(sandbox.diagnostics.normal_attacks == 1 and sandbox.diagnostics.damage_basic == 4 and sandbox.diagnostics.ap_spent.basic_attack == 1, "Basic attack records exactly one action, actual four damage and one AP")
	battle.select_card(battle.deck.hand[0])
	check(battle.play_selected_card(enemies[0].hex_coordinate), "Strike resolves normally after basic attack")
	check(sandbox.diagnostics.cards_played == 1 and sandbox.diagnostics.damage_cards == 4 and sandbox.diagnostics.normal_attacks == 1, "Strike damage is recorded once, not duplicated by damage signal")
	battle.handle_hex_click(Vector2i(1, 2))
	check(sandbox.diagnostics.normal_moves == 1 and sandbox.diagnostics.ap_spent.movement == 1 and sandbox.diagnostics.ap_spent.cards == 1, "Normal movement AP category is separate from cards and attack")
	check(dogs[0].ap == 0 and battle.current_acting_unit == dogs[0], "Zero AP never auto-ends actor")
	var step: CardInstance = null
	for card in battle.deck.hand:
		if card.data.id == "tactical_step": step = card
	battle.select_card(step)
	check(battle.play_selected_card(Vector2i(0, 2)), "Zero AP Tactical Step succeeds")
	check(sandbox.diagnostics.normal_moves == 1 and sandbox.diagnostics.cards_played == 2 and sandbox.diagnostics.ap_spent.cards == 1, "Card movement counts only as card; free card spends zero AP")
	await next_unit()
	check(battle.current_acting_unit == dogs[1] and battle.deck.hand.size() == 3, "Dog B inherits remaining three cards without refilling")
	check(sandbox.diagnostics.turn_history[0].started_ap == 3 and sandbox.diagnostics.turn_history[0].spent == 3 and sandbox.diagnostics.turn_history[0].unused_ap == 0, "Turn AP accounting reconciles starting/spent/unused")
	save_observation("ap_decision_actions")

	await open_scenario(1)
	var comparison := {"dog_a_basic": {"ap": dogs[0].attack_ap_cost, "damage": dogs[0].attack_damage}, "strike": {"ap": Deck.STRIKE.ap_cost, "damage": Deck.STRIKE.effects[0].amount}, "dog_b_move": dogs[1].move_range_per_ap, "dash_range": Deck.DASH.range}
	check(comparison.dog_a_basic == comparison.strike and comparison.dog_b_move == comparison.dash_range, "Action/card comparison preserves specified numbers without auto-balancing")
	observations["action_card_comparison"] = comparison
	battle.handle_hex_click(dogs[0].hex_coordinate)
	battle.handle_hex_click(enemies[0].hex_coordinate)
	save_observation("action_vs_card")
	await next_unit()
	battle.handle_hex_click(dogs[1].hex_coordinate)
	check(battle.grid.hex_distance(dogs[1].hex_coordinate, enemies[1].hex_coordinate) == 2 and battle.attack_targets.has(enemies[1].hex_coordinate), "Dog B ordinary attack can target at axial distance two")
	var hp_before: int = enemies[1].hp
	battle.handle_hex_click(enemies[1].hex_coordinate)
	check(enemies[1].hp == hp_before - 2 and dogs[1].ap == 2, "Dog B ordinary attack uses its own two damage and one AP")
	var dash: CardInstance = battle.deck.hand[1]
	battle.select_card(dash)
	var normal_range := battle.grid.get_movement_range(dogs[1].hex_coordinate, dogs[1].move_range_per_ap)
	check(battle.card_targets == normal_range, "Dog B move and Dash currently share three-step BFS destinations")

	await open_scenario(2)
	check(enemies[0].intent.type == Intent.Type.ATTACK and enemies[0].intent.target_unit == dogs[0], "Manipulation scenario starts ATTACK Dog A")
	battle.handle_hex_click(dogs[0].hex_coordinate)
	battle.handle_hex_click(Vector2i(1, 2))
	check(enemies[0].intent.target_unit == dogs[1], "Dog A moving switches enemy target to Dog B")
	await next_unit()
	check(battle.current_acting_unit == dogs[1], "Dog B follows Dog A through actual initiative")
	battle.handle_hex_click(dogs[1].hex_coordinate)
	battle.handle_hex_click(Vector2i(1, 4))
	check(enemies[0].intent.target_unit == dogs[0], "Dog B moving switches target back to Dog A")
	check(sandbox.diagnostics.units.EnemyA.target_changes == 2 and sandbox.diagnostics.units.EnemyA.intent_changes == 2, "Semantic intent and target changes count each actual switch once")
	save_observation("intent_manipulation")
	await capture("07-intent-changes")
	sandbox.show_event_log()
	await capture("07b-event-log")
	sandbox.summary_dialog.hide()

	await open_scenario(0)
	var shove: CardInstance = battle.deck.hand[2]
	battle.select_card(shove)
	check(battle.play_selected_card(enemies[0].hex_coordinate), "Shove remains available to current Dog A")
	check(sandbox.diagnostics.cards_by_type.shove == 1 and sandbox.diagnostics.normal_moves == 0 and sandbox.diagnostics.damage_cards == 0, "Shove counts as one card, not normal movement or damage")
	var push_event: Dictionary = sandbox.diagnostics.events.filter(func(event): return event.kind == "CARD")[-1]
	check(push_event.movement.from == Vector2i(3, 2) and push_event.movement.to == Vector2i(4, 2), "Push diagnostic records exact old and new hex")
	check(sandbox.diagnostics.event_log_text().contains("(4, 2)"), "Human-readable event log includes displacement endpoint")
	save_observation("shove")
	await open_scenario(0)
	battle.select_card(battle.deck.hand[1])
	battle.play_selected_card(Vector2i(0, 1))
	check(sandbox.diagnostics.cards_by_type.dash == 1 and sandbox.diagnostics.normal_moves == 0 and sandbox.diagnostics.ap_spent.cards == 1, "Dash spends card AP without increasing basic movement count")
	save_observation("dash")

	await open_scenario(3)
	var aid: CardInstance = battle.deck.hand[3]
	battle.select_card(aid)
	check(battle.play_selected_card(dogs[1].hex_coordinate), "Dog A heals non-current Dog B")
	check(dogs[1].hp == 8 and dogs[0].ap == 2 and dogs[1].ap == 3 and sandbox.diagnostics.healing_cards == 3, "Healing records actual HP increase once and charges only actor")
	battle.select_card(battle.deck.hand[0])
	battle.play_selected_card(enemies[0].hex_coordinate)
	await next_unit()
	check(battle.deck.hand.size() == 3 and sandbox.diagnostics.units.DogA.cards == 2, "Shared hand pressure records Dog A consuming two cards")
	check(sandbox.diagnostics.units.DogA.unused_ap == 1, "Manual End Turn records unused AP")
	var saved_hand := battle.deck.hand.duplicate()
	await next_unit()
	await wait_enemy()
	check(battle.round_number == 2 and battle.deck.hand.size() == 5, "Only new round refills shared hand")
	check(battle.deck.hand.has(saved_hand[0]) and sandbox.diagnostics.round_end_hands[0].count == 3, "Round-end hand fact captured before refill")
	check(sandbox.diagnostics.turn_order_history.size() == 2, "Order history records each actual round")
	save_observation("shared_hand_pressure")
	sandbox.show_summary()
	await capture("08-live-summary")
	sandbox.summary_dialog.hide()

	# 伤害与治疗统计按实际变化，不按名义卡牌数值。
	await open_scenario(0)
	enemies[0].take_damage(7)
	dogs[0].take_damage(1)
	battle.select_card(battle.deck.hand[0])
	battle.play_selected_card(enemies[0].hex_coordinate)
	battle.select_card(battle.deck.hand[2]) # 急救；打击已从手牌移出。
	battle.play_selected_card(dogs[0].hex_coordinate)
	check(sandbox.diagnostics.damage_cards == 1 and sandbox.diagnostics.healing_cards == 1, "Overkill and overheal record actual one HP each")
	check(sandbox.diagnostics.units.DogA.damage_taken == 1, "Dog damage intake recorded once by damage signal")
	var detached: Dictionary = sandbox.diagnostics.export_data()
	check(JSON.stringify(detached).find("<Node") == -1, "Export stores identifiers and values, not freed node references")

	# 在敌人等待期间重开，旧 Timer 不得影响新战斗。
	await open_scenario(0)
	battle.enemy_turn_delay = 0.15
	await next_unit()
	await next_unit()
	check(battle.battle_state == Battle.BattleState.ENEMY_UNIT_TURN, "Restart timer fixture is inside enemy turn")
	sandbox.restart_scenario()
	bind_battle()
	var new_signature := signature()
	await create_timer(0.25).timeout
	check(signature() == new_signature and battle.current_acting_unit == dogs[0] and dogs[0].hp == 12 and sandbox.diagnostics.enemy_turns == 0, "Old timer cannot act or advance restarted battle")

	# 每个场景完整地通过现有正常行动接口运行；报告不推导平衡建议。
	for index in range(5):
		await open_scenario(index)
		var deadline := Time.get_ticks_msec() + 12000
		while battle.battle_state not in [Battle.BattleState.BATTLE_WON, Battle.BattleState.BATTLE_LOST] and Time.get_ticks_msec() < deadline:
			if battle._can_player_act():
				var actor := battle.current_acting_unit as Player
				battle.handle_hex_click(actor.hex_coordinate)
				if actor.ap == 0:
					battle._on_end_turn_pressed()
				elif not battle.attack_targets.is_empty():
					battle.handle_hex_click(battle.attack_targets[0])
				else:
					var best: Array[Vector2i] = []
					for enemy in battle.enemy_units:
						for goal in battle.grid.get_hex_neighbors(enemy.hex_coordinate):
							var route := battle.grid.get_shortest_path(actor.hex_coordinate, goal, 100)
							if not route.is_empty() and (best.is_empty() or route.size() < best.size()): best = route
					if best.is_empty(): battle._on_end_turn_pressed()
					else: battle.handle_hex_click(best[mini(actor.move_range_per_ap, best.size()) - 1])
			await create_timer(0.01).timeout
		check(battle.battle_state in [Battle.BattleState.BATTLE_WON, Battle.BattleState.BATTLE_LOST], "Scenario %d reaches terminal result using legal ordinary actions" % (index + 1))
		check(sandbox.diagnostics.result != "进行中" and sandbox.diagnostics.round_end_hands[-1].completed == false, "Scenario %d finalizes diagnostics including interrupted final round" % (index + 1))
		var summary_copy := sandbox.diagnostics.export_data()
		battle._check_battle_end()
		battle._on_end_turn_pressed()
		check(sandbox.diagnostics.export_data() == summary_copy, "Scenario %d terminal summary is idempotent" % (index + 1))
		save_observation("completed_scenario_%d" % (index + 1))
		if index == 0:
			await process_frame
			check(sandbox.summary_dialog.visible, "Battle end automatically shows summary")
			await capture("09-victory-summary")
		sandbox.summary_dialog.hide()

	await open_scenario(0)
	var timeout := Time.get_ticks_msec() + 12000
	while battle.battle_state != Battle.BattleState.BATTLE_LOST and Time.get_ticks_msec() < timeout:
		if battle._can_player_act(): battle._on_end_turn_pressed()
		await create_timer(0.01).timeout
	check(battle.battle_state == Battle.BattleState.BATTLE_LOST and sandbox.diagnostics.result == "失败", "Skipping actions reaches defeat and final summary")
	check(sandbox.diagnostics.units.DogA.damage_taken == 12 and sandbox.diagnostics.units.DogB.damage_taken == 8, "Dead dogs retain exact accumulated actual damage")
	save_observation("completed_defeat")
	await capture("10-defeat-summary")
	sandbox.restart_scenario()
	bind_battle()
	await process_frame
	check(not sandbox.summary_dialog.visible and sandbox.diagnostics.result == "进行中", "Restart from terminal result clears summary and all old stats")
	sandbox.show_event_log()
	await capture("11-event-log")
	sandbox.summary_dialog.hide()

	var name := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	var file := FileAccess.open(report_dir + "checks-" + name + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine": Engine.get_version_info().string, "checks": results.size(), "failures": failures, "passed": failures == 0, "results": results}, "\t") + "\n")
	file.close()
	file = FileAccess.open(report_dir + "observations-" + name + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(observations, "\t") + "\n")
	file.close()
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	sandbox.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)

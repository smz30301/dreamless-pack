extends Resource

const Helpers = preload("res://tests/stage12a_result_checks.gd")
const CardHelpers = preload("res://tests/stage12b_cards_checks.gd")
const State = preload("res://run/run_state.gd")
const Member = preload("res://run/run_party_member_state.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Result = preload("res://run/battle_result_data.gd")
const Initiative = preload("res://scripts/initiative_entry.gd")
const Player = preload("res://scripts/test_unit.gd")
const Enemy = preload("res://scripts/enemy_unit.gd")
const Temporary = preload("res://battlefields/temporary_battlefield_object.gd")
const Skills = preload("res://skills/skill_catalog.gd")

var suite: Variant
var helpers: Resource
var cards: Resource
var observations: Dictionary = {"fixtures_are_controlled": true}
var _event_timings: Array[Dictionary] = []
var _lock_intervals: Array[float] = []
var _lock_started: int = 0
var _step_started: int = 0
var _last_drain: Dictionary = {}
var _step_metrics: Array[Dictionary] = []
var _step_queue_max: int = 0
var _step_adapter_max: int = 0
var _step_proxy_endpoints: Dictionary = {}
var _seen_motion_tweens: Array[Tween] = []
var _step_motion_tweens_max: int = 0


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	cards = CardHelpers.new()
	cards.suite = suite
	await four_mode_checks()
	await speed_control_checks()
	await complete_run_checks()
	await debug_result_checks()
	await interruption_checks()
	suite.ecosystem_observations["integration"] = observations.duplicate(true)
	await suite.process_frame
	cleanup()
	await suite.process_frame


func fresh(mode: String = "1", start: bool = true) -> Variant:
	await suite.process_frame
	var screen: Variant = await helpers.fresh()
	screen.animation_settings.headless_realtime = true
	screen.animation_settings.speed = 1.0 if mode == "skip" else float(mode)
	screen.animation_settings.skip_animations = mode == "skip"
	if start:
		suite.check(screen.start_run(42, helpers.members()), "Seeded integration Run begins in Route Selection: " + mode)
		await frames()
	return screen


func controlled_battle(mode: String) -> Variant:
	var screen: Variant = await fresh(mode, false)
	var party: Array[Member] = [
		Member.create_for_setup("RUN_DOG_1", "DOG_A", ["mark_prey", "arcane_barrier"]),
		Member.create_for_setup("RUN_DOG_2", "DOG_B", ["fortifying_hymn", "inspire"]),
	]
	party[0].trait_id = "momentum"
	suite.check(screen.start_run(42, party), "Controlled legal-action fixture accepts formal party definitions: " + mode)
	await choose_route(screen, RouteNode.NodeType.BATTLE)
	var battle: Variant = screen.battle
	if battle == null: return screen
	await drain_battle(battle)
	battle.enemy_turn_delay = 0.01
	for coordinate: Vector2i in battle.grid.objects.keys(): battle.grid._remove_object(coordinate)
	for coordinate: Vector2i in battle.grid.cells:
		battle.grid.set_terrain(coordinate, "floor")
		battle.grid.set_occupied(coordinate, false)
	var first: Node2D = battle.player_units[0]
	var second: Node2D = battle.player_units[1]
	place(battle, first, Vector2i(2, 2))
	place(battle, second, Vector2i(1, 1))
	first.hp = first.max_hp - 4
	first.stress = 3
	second.hp = second.max_hp - 2
	second.stress = 2
	first.speed = 100
	second.speed = 80
	var far: Array[Vector2i] = []
	for coordinate: Vector2i in battle.grid.cells:
		if battle.grid.hex_distance(Vector2i(2, 1), coordinate) >= 6: far.append(coordinate)
	far.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x if a.x != b.x else a.y < b.y)
	for index: int in battle.enemy_units.size():
		var enemy: Node2D = battle.enemy_units[index]
		place(battle, enemy, Vector2i(3, 0) if index == 0 else far[index - 1])
		enemy.max_hp = 100
		enemy.hp = 100
		enemy.speed = 90 if index == 0 else 10
	var order: Array[Node2D] = [first, battle.enemy_units[0], second]
	for index: int in range(1, battle.enemy_units.size()): order.append(battle.enemy_units[index])
	for actor: Node2D in order: actor.set_acting(false)
	battle.initiative_queue.clear()
	for actor: Node2D in order: battle.initiative_queue.append(Initiative.new(actor, 1))
	battle.current_turn_index = 0
	battle.battle_state = battle.BattleState.TURN_TRANSITION
	battle.start_current_unit_turn()
	suite.battle = battle
	suite.dogs.assign(battle.player_units)
	suite.enemies.assign(battle.enemy_units)
	var hand_ids: Array[String] = ["strike", "first_aid", "dash", "tactical_step", "shove"]
	suite.give_hand(hand_ids)
	battle._clear_selection()
	battle.presentation.record_event_history = true
	battle.presentation.event_history.clear()
	_event_timings.clear()
	_lock_intervals.clear()
	_step_metrics.clear()
	_lock_started = 0
	_step_started = Time.get_ticks_usec()
	_step_queue_max = 0
	_step_adapter_max = 0
	_step_proxy_endpoints.clear()
	_seen_motion_tweens.clear()
	_step_motion_tweens_max = 0
	var sampler: Callable = _sample_presentation.bind(battle)
	suite.process_frame.connect(sampler)
	battle.tree_exiting.connect(func() -> void:
		if suite.process_frame.is_connected(sampler): suite.process_frame.disconnect(sampler))
	var settings: RefCounted = battle.animation_settings
	battle.presentation.event_started.connect(func(event: Dictionary) -> void:
		_event_timings.append({"kind": String(event.kind), "unit_id": event.get("unit_id", ""), "speed": settings.speed, "skipped": settings.should_skip(), "started_usec": Time.get_ticks_usec(), "finished_usec": 0, "observed_seconds": 0.0}))
	battle.presentation.event_completed.connect(func(event: Dictionary) -> void:
		for timing: Dictionary in _event_timings:
			if timing.kind == String(event.kind) and timing.finished_usec == 0:
				timing.finished_usec = Time.get_ticks_usec()
				timing.observed_seconds = float(int(timing.finished_usec) - int(timing.started_usec)) / 1000000.0
				break)
	battle.presentation.busy_changed.connect(func(busy: bool) -> void:
		if busy: _lock_started = Time.get_ticks_usec()
		elif _lock_started > 0:
			_lock_intervals.append(float(Time.get_ticks_usec() - _lock_started) / 1000000.0)
			_lock_started = 0)
	await frames()
	return screen


func four_mode_checks() -> void:
	var baseline: Array[Dictionary] = []
	var rows: Array[Dictionary] = []
	seed(812607)
	var expected_global: Array = [randi(), randi()]
	for mode: String in ["1", "2", "4", "skip"]:
		seed(812607)
		var global_probe: Array = [randi()]
		var screen: Variant = await controlled_battle(mode)
		var battle: Variant = screen.battle
		if battle == null: continue
		var first: Node2D = battle.player_units[0]
		var second: Node2D = battle.player_units[1]
		var enemy: Node2D = battle.enemy_units[0]
		var snapshots: Array[Dictionary] = []
		await checkpoint(screen, snapshots, "initial")
		await helpers.click_hex(screen, first.hex_coordinate)
		await helpers.click_hex(screen, Vector2i(2, 0))
		suite.check(first.hex_coordinate == Vector2i(2, 0) and first.ap == 2, "Legal two-hex movement spends exactly one AP: " + mode)
		await checkpoint(screen, snapshots, "move")
		await click_battle_button(screen, battle.skill_ui.buttons[0], "select Mark Prey")
		await helpers.click_hex(screen, enemy.hex_coordinate)
		suite.check(enemy.statuses.has("vulnerable") and first.skill_cooldowns.has("mark_prey") and first.ap == 1, "Actual Skill applies status and cooldown before presentation finishes: " + mode)
		await checkpoint(screen, snapshots, "skill_status")
		var strike: RefCounted = find_card(battle.deck.hand, "strike")
		var hp: int = enemy.hp
		if strike != null:
			suite.check(await cards.click_hand_card(screen, strike), "Actual Card selection retains its physical identity: " + mode)
			await helpers.click_hex(screen, enemy.hex_coordinate)
		suite.check(enemy.hp < hp and first.ap == 0 and battle.deck.discard_pile.has(strike), "Actual Card damage pays AP and discards once: " + mode)
		await checkpoint(screen, snapshots, "card_damage")
		var serial: int = battle.turn_serial
		await click_battle_button(screen, battle.end_turn_button, "actual first End Turn")
		await wait_until(func() -> bool: return battle.current_acting_unit == second and battle.battle_state == battle.BattleState.PLAYER_UNIT_TURN and not battle.presentation_busy(), "Real AI resolves its locked action and advances to the next player checkpoint: " + mode)
		suite.check(battle.turn_serial == serial + 2 and battle.initiative_queue[1].completed, "One actual enemy turn advances serial exactly twice after End Turn: " + mode)
		await checkpoint(screen, snapshots, "enemy_ai")
		var healing_before: int = first.hp + second.hp
		var stress_before: int = first.stress + second.stress
		await click_battle_button(screen, battle.skill_ui.buttons[0], "select Fortifying Hymn")
		await helpers.click_hex(screen, second.hex_coordinate)
		suite.check(first.hp + second.hp > healing_before and first.stress + second.stress < stress_before and second.skill_cooldowns.has("fortifying_hymn"), "Actual friendly Skill heals, removes Stress and starts its cooldown: " + mode)
		await checkpoint(screen, snapshots, "heal_and_calm")
		var aid: RefCounted = find_card(battle.deck.hand, "first_aid")
		hp = first.hp
		if aid != null:
			suite.check(await cards.click_hand_card(screen, aid), "Actual physical First Aid is selected: " + mode)
			await helpers.click_hex(screen, first.hex_coordinate)
		suite.check(first.hp > hp and second.ap == 0 and battle.deck.discard_pile.has(aid), "Actual First Aid performs positive healing and one physical discard: " + mode)
		await checkpoint(screen, snapshots, "card_heal")
		await click_battle_button(screen, battle.end_turn_button, "actual second End Turn")
		await wait_until(func() -> bool: return battle.round_number == 2 and battle.current_acting_unit == first and battle.battle_state == battle.BattleState.PLAYER_UNIT_TURN and not battle.presentation_busy(), "Actual remaining AI and round transition reach the deterministic next-round checkpoint: " + mode)
		await checkpoint(screen, snapshots, "next_round")
		await click_battle_button(screen, battle.skill_ui.buttons[1], "select Arcane Barrier")
		var targets: Array[Vector2i] = battle.get_valid_skill_targets(Skills.get_skill("arcane_barrier"))
		suite.check(not targets.is_empty(), "The formal barrier Skill has a legal empty target: " + mode)
		if not targets.is_empty(): await helpers.click_hex(screen, targets[0])
		suite.check(battle.grid.temporary_objects_created == 1 and battle.grid.objects.size() == 1, "Actual Skill creates one owned temporary object with formal expiry: " + mode)
		await checkpoint(screen, snapshots, "temporary_object")
		# This separate fixture step exercises real DeckManager operations, not player action input.
		battle.deck.discard_hand()
		while not battle.deck.draw_pile.is_empty():
			var drawn: RefCounted = battle.deck.draw_card()
			battle.deck.discard_card(drawn)
		battle.deck.draw_cards(5)
		await checkpoint(screen, snapshots, "controlled_physical_shuffle")
		suite.check(battle.deck.validate_deck_integrity() and battle.deck.hand.size() == 5 and battle.presentation.event_history.any(func(event: Dictionary) -> bool: return event.kind == "DECK_SHUFFLE"), "Actual exhausted-pile shuffle preserves every physical Card and presents a real shuffle: " + mode)
		var final_battle: Dictionary = await finish_controlled_battle(screen, "four_mode_" + mode)
		snapshots.append({"label": "ordinary_result", "battle_before_release": final_battle, "run": run_snapshot(screen)})
		global_probe.append(randi())
		suite.check(global_probe == expected_global, "The complete presentation and action sequence consumes no global RNG: " + mode)
		if baseline.is_empty(): baseline = snapshots.duplicate(true)
		else:
			for index: int in snapshots.size():
				suite.check(index < baseline.size() and snapshots[index] == baseline[index], "Full business snapshot equals 1x at every legal-action checkpoint: " + mode + "/" + String(snapshots[index].label))
			suite.check(snapshots.size() == baseline.size(), "Four-mode comparison covers the same complete checkpoint set: " + mode)
		for kind: String in ["UNIT_HIT", "UNIT_HEAL"]:
			var measured: Array = _event_timings.filter(func(timing: Dictionary) -> bool: return timing.kind == kind)
			suite.check(not measured.is_empty(), "Replay records actual start and completion timestamps for feedback: " + mode + "/" + kind)
			if mode != "skip":
				var expected: float = (0.16 if kind == "UNIT_HIT" else 0.22) / float(mode)
				suite.check(measured.all(func(timing: Dictionary) -> bool: return timing.finished_usec > timing.started_usec and absf(timing.observed_seconds - expected) < 0.12), "Measured individual feedback playback duration follows the chosen mode: " + mode + "/" + kind)
		if mode == "skip":
			suite.check(_step_metrics.all(func(metric: Dictionary) -> bool: return metric.action_queue_tweens_max == 0 and metric.action_adapter_active_handles_max == 0), "Skip records zero actual presentation Tweens and adapter handles throughout the action script")
		rows.append({"mode": mode, "checkpoints": snapshots, "global_rng_probe": global_probe, "per_event_playback": _event_timings.duplicate(true), "input_lock_wait_seconds": _lock_intervals.duplicate(), "action_metrics": _step_metrics.duplicate(true)})
	observations["four_mode_replay"] = {"controlled_initial_fixture": true, "actions_are_real_input": true, "shuffle_is_controlled_deck_operation": true, "completion_method": "controlled_ordinary_result", "runs": rows}


func speed_control_checks() -> void:
	var screen: Variant = await controlled_battle("1")
	var battle: Variant = screen.battle
	if battle == null: return
	var rows: Array[Dictionary] = []
	for index: int in [1, 2, 0]:
		var selector: OptionButton = battle.animation_speed_control
		var before: Dictionary = battle_snapshot(battle)
		await choose_battle_speed(screen, selector, index)
		var speed: float = [1.0, 2.0, 4.0][index]
		suite.check(not selector.get_popup().visible and selector.selected == index and screen.animation_settings.speed == speed and battle.animation_settings == screen.animation_settings and battle_snapshot(battle) == before, "Real mouse selection changes only the shared speed setting: " + str(speed))
		var clock: Dictionary = {"start": 0, "end": 0}
		battle.presentation.register_runner("SPEED_GUI_PROBE", func(_event: Dictionary, owner: Node) -> Tween:
			clock.start = Time.get_ticks_usec()
			var tween: Tween = owner.create_tween()
			tween.tween_interval(owner.duration(0.6))
			return tween,
			func(_event: Dictionary) -> void: clock.end = Time.get_ticks_usec())
		battle.presentation.enqueue({"kind": "SPEED_GUI_PROBE"})
		await drain_battle(battle)
		var elapsed: float = float(int(clock.end) - int(clock.start)) / 1000000.0
		suite.check(absf(elapsed - 0.6 / speed) < 0.12 and clock.end > clock.start, "The actual queued Tween follows the speed selected through GUI: " + str(speed))
		rows.append({"selected_index": selector.selected, "speed": speed, "observed_seconds": elapsed, "expected_seconds": 0.6 / speed})
		await suite.capture("12c-41b-speed-selected-" + str(index))
	observations["actual_speed_gui"] = rows


func choose_battle_speed(screen: Variant, selector: OptionButton, index: int) -> void:
	await click_battle_button(screen, selector, "open actual Animation Speed dropdown")
	var popup: PopupMenu = selector.get_popup()
	suite.check(popup.visible, "Real mouse opens the Animation Speed PopupMenu")
	await suite.process_frame
	await suite.capture("12c-41-speed-dropdown-" + str(index))
	var menu_scroll: ScrollContainer = suite.popup_scroll_v2(popup)
	var row_height: float = ceilf(popup.get_theme_font("font").get_height(popup.get_theme_font_size("font_size"))) + popup.get_theme_constant("v_separation")
	var items: Control = menu_scroll.get_child(0, true) as Control
	var point: Vector2 = items.get_global_rect().position + Vector2(items.size.x / 2.0, row_height * (index + 0.5))
	if not observations.has("speed_popup_geometry"): observations["speed_popup_geometry"] = []
	observations.speed_popup_geometry.append({"index": index, "embedded": popup.is_embedded(), "position": popup.position, "size": popup.size, "items_rect": items.get_global_rect(), "row_height": row_height, "local_click": point, "battle_container_transform": screen.battle_container.get_global_transform()})
	await suite.click_in_window_v2(popup, point)
	suite.check(selector.selected == index, "Real Popup row input selects the requested Battle speed index: " + str(index))


func complete_run_checks() -> void:
	var screen: Variant = await fresh("1", false)
	await click(screen.setup_ui.start_button, "real Setup Start")
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.battle == null, "Actual Setup Start opens explicit Route Selection before creating a Battle")
	var history: Array[Dictionary] = [{"label": "setup_to_route", "snapshot": run_snapshot(screen)}]
	var gained_card: String = ""
	var gained_trait: String = ""
	var gained_skill: String = ""
	for room: int in 4:
		await choose_route(screen, RouteNode.NodeType.BATTLE)
		var battle: Variant = screen.battle
		if battle == null: break
		await drain_battle(battle)
		suite.check(not screen.reward_background.visible and battle.animation_settings == screen.animation_settings and battle.deck.total_cards == (12 if room == 0 else 13), "Next actual Battle hides the captured background and uses the shared settings and physical Run Deck: " + str(room))
		if room > 0:
			suite.check(battle.player_units[0].loadout.active_skill_ids.has(gained_skill), "The accepted Skill is instantiated in the next real Battle: " + str(room))
			var physical: RefCounted = cards.ensure_drawn(battle.deck, gained_card, 13)
			await drain_battle(battle)
			suite.check(physical != null and physical.instance_id == 13 and battle.deck.hand.has(physical), "The accepted thirteenth definition becomes one exact physical hand Card in the next Battle: " + str(room))
			if room == 1 and physical != null: await play_acquired_shove(screen, physical)
		if room == 3:
			suite.check(battle.player_units[0].loadout.trait_id == gained_trait, "The accepted Trait is instantiated in the next actual Battle")
		# The full-Run fixture uses ordinary controlled damage, without calling Debug Clear.
		battle.player_units[0].take_damage(1)
		battle.player_units[0].add_stress(1, "integration_fixture")
		await drain_battle(battle)
		await finish_controlled_battle(screen, "full_run_" + str(room))
		history.append({"label": "battle_result_" + str(room), "snapshot": run_snapshot(screen)})
		if room == 3: break
		await click(screen.reward_ui.recipient_buttons[0], "actual Skill recipient")
		var ui: Variant = screen.reward_ui
		var chosen: String = String(ui.offer_buttons[0].get_meta("skill_id"))
		await click(ui.offer_buttons[0], "actual Skill reward choice")
		await settled(ui)
		if not screen.reward_model.pending_skill_id.is_empty():
			await click(ui.cancel_button, "cancel pending replacement without reroll")
			await click(find_button(ui.offer_buttons, "skill_id", chosen), "reselect cached Skill")
			await settled(ui)
			await click(ui.replacement_buttons[2], "choose old third Skill slot")
			await click(ui.confirm_button, "confirm Skill replacement")
			await settled(ui)
		gained_skill = chosen
		suite.check(screen.reward_model.resolved and screen.run_state.selected_rewards.size() == room + 1, "Actual Skill reward commits once before route return: " + str(room))
		await click(ui.next_button, "return to actual Route after Skill")
		var kind: int = [RouteNode.NodeType.CARD_REWARD, RouteNode.NodeType.REST, RouteNode.NodeType.TRAIT_REWARD][room]
		await choose_route(screen, kind)
		var node_ui: Variant = screen.node_ui
		if kind == RouteNode.NodeType.CARD_REWARD:
			gained_card = String(node_ui.choice_buttons[0].get_meta("choice_id"))
			await click(node_ui.choice_buttons[0], "gain an actual Card definition")
			await settled(node_ui)
			suite.check(screen.run_state.run_deck_state.card_definition_ids.size() == 13 and screen.run_state.card_reward_history.size() == 1, "The actual Card node commits twelve-to-thirteen exactly once")
		elif kind == RouteNode.NodeType.REST:
			var before: Array = screen.run_state.party_members.map(func(member: RefCounted) -> Array: return [member.current_hp, member.current_stress])
			await click(find_button(node_ui.choice_buttons, "choice_id", "GROUP"), "actual group Rest")
			suite.check(screen.run_state.rest_history.size() == 1 and screen.run_state.rest_history[0].hp_restored + screen.run_state.rest_history[0].stress_removed > 0, "Actual Rest applies positive persisted recovery once")
			history.append({"label": "rest_before", "values": before})
		else:
			await click(node_ui.member_buttons["RUN_DOG_1"], "actual Trait recipient")
			gained_trait = String(node_ui.choice_buttons[0].get_meta("choice_id"))
			await click(node_ui.choice_buttons[0], "gain an actual Trait")
			await settled(node_ui)
			suite.check(screen.run_state.party_members[0].trait_id == gained_trait and screen.run_state.trait_reward_history.size() == 1, "Actual Trait node commits one recipient's Trait exactly once")
		history.append({"label": "utility_" + str(room), "snapshot": run_snapshot(screen)})
		await suite.capture("12c-42-run-utility-result-" + str(room))
		await click(node_ui.next_button, "finish actual utility node")
		suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and not screen.reward_background.visible, "Utility completion hides its captured background before the next Route")
	suite.check(screen.run_state.run_phase == State.RunPhase.RUN_VICTORY and screen.result_ui.visible and screen.run_state.completed_battles.size() == 4 and screen.run_state.node_history.size() == 7 and screen.run_state.debug_clear_count == 0 and not screen.run_state.debug_assisted, "Four controlled ordinary Battle Results and three real Utility nodes reach one unassisted Run Victory")
	await suite.capture("12c-43-controlled-run-victory")
	observations["complete_run"] = {"completion_method": "controlled_ordinary_result", "natural_gameplay_clear_claimed": false, "actual_setup_route_reward_inputs": true, "history": history, "final": run_snapshot(screen)}


func play_acquired_shove(screen: Variant, physical: RefCounted) -> void:
	var battle: Variant = screen.battle
	await wait_until(func() -> bool: return battle.battle_state == battle.BattleState.PLAYER_UNIT_TURN and not battle.presentation_busy(), "Acquired Card play waits for an actual Player turn")
	var actor: Node2D = battle.current_acting_unit
	var enemy: Node2D = battle.enemy_units[0]
	var origin: Vector2i = enemy.hex_coordinate
	var destination: Vector2i = Vector2i(-999, -999)
	# Controlled placement supplies a legal target; selecting and playing remain real inputs.
	for coordinate: Vector2i in battle.grid.get_hex_neighbors(actor.hex_coordinate):
		if not battle.grid.cells.has(coordinate) or not battle.grid.cells[coordinate].walkable or battle.grid.is_occupied(coordinate): continue
		battle._move_actor(enemy, coordinate)
		if battle.get_valid_card_targets(physical.data, actor).has(coordinate):
			destination = coordinate
			break
		battle._move_actor(enemy, origin)
	battle._resolve_battlefield_change()
	suite.check(physical.data.id == "shove" and destination != Vector2i(-999, -999), "The actual accepted Shove receives a legal controlled adjacent target")
	if destination == Vector2i(-999, -999): return
	var before_ap: int = actor.ap
	suite.check(await cards.click_hand_card(screen, physical) and battle.card_targets.has(destination), "The actual hand Button selects the newly acquired physical Card for legal play")
	await helpers.click_hex(screen, destination)
	await drain_battle(battle)
	suite.check(enemy.hex_coordinate != destination and actor.ap == before_ap - physical.data.ap_cost and battle.deck.discard_pile.has(physical) and not battle.deck.hand.has(physical) and battle.deck.total_cards == 13 and battle.deck.validate_deck_integrity(), "Acquired Shove actually pushes, pays AP and discards the same thirteenth physical copy once")
	observations["next_battle_acquired_card_play"] = {"definition": physical.data.id, "physical_id": physical.instance_id, "ap_paid": before_ap - actor.ap, "target_before": destination, "target_after": enemy.hex_coordinate, "placement_is_controlled": true, "play_is_actual_input": true}
	await suite.capture("12c-42b-acquired-card-next-battle-play")


func debug_result_checks() -> void:
	var screen: Variant = await fresh()
	await choose_route(screen, RouteNode.NodeType.BATTLE)
	var battle: Variant = screen.battle
	if battle == null: return
	await drain_battle(battle)
	var count: int = battle.enemy_units.size()
	battle.presentation.record_event_history = true
	battle.presentation.event_history.clear()
	var old: WeakRef = weakref(battle)
	await click(screen.debug_clear_button, "actual Debug Clear")
	await wait_until(func() -> bool: return old.get_ref() == null and screen.run_state.run_phase == State.RunPhase.SKILL_REWARD, "Debug Clear passes through the ordinary release contract into Skill Reward")
	suite.battle = null
	suite.check(screen.last_battle_result.debug_assisted and screen.last_battle_result.debug_clear_used and screen.last_battle_result.debug_enemies_cleared == count and screen.run_state.debug_clear_count == 1, "Debug completion remains explicitly DEBUG_ASSISTED with its exact enemy count")
	observations["debug_completion"] = {"completion_method": "DEBUG_ASSISTED", "final": run_snapshot(screen)}
	await suite.capture("12c-44-debug-assisted-result")


func interruption_checks() -> void:
	var screen: Variant = await controlled_battle("1")
	var battle: Variant = screen.battle
	if battle == null: return
	var stale_generation: int = screen.generation
	var stale_result: RefCounted = Result.new()
	var old_battle: WeakRef = weakref(battle)
	await helpers.click_hex(screen, battle.player_units[0].hex_coordinate)
	await helpers.click_hex(screen, Vector2i(2, 0))
	suite.check(battle.presentation_busy(), "Abandon fixture has an actual movement Tween in progress")
	await click(screen.abandon_button, "actual Abandon while movement is in progress")
	var dialog: ConfirmationDialog = screen.abandon_confirmation
	suite.check(dialog.visible and dialog.is_embedded(), "Actual Abandon opens its real confirmation dialog")
	await suite.click_at(Vector2(dialog.position) + dialog.get_ok_button().get_global_rect().get_center())
	await wait_until(func() -> bool: return old_battle.get_ref() == null and screen.run_state.run_phase == State.RunPhase.ABANDONED, "Confirmed Abandon cancels the moving Battle and releases all runtime Nodes")
	suite.battle = null
	var abandoned: Dictionary = run_snapshot(screen)
	await frames()
	suite.check(run_snapshot(screen) == abandoned and screen.battle == null, "Canceled movement callbacks cannot persist another result or reopen rewards after Abandon")
	await click(screen.result_ui.restart_button, "actual same-seed Restart")
	await frames()
	suite.check(screen.setup_ui.visible and screen.run_state.run_phase == State.RunPhase.SETUP and screen.run_state.run_seed == 42 and screen.run_state.completed_battles.is_empty() and screen.run_state.selected_rewards.is_empty(), "Actual Restart returns the same seed to fresh Setup without carrying canceled results or rewards")
	await click(screen.setup_ui.start_button, "actual restarted Setup Start")
	await choose_route(screen, RouteNode.NodeType.BATTLE)
	var fresh_battle: Variant = screen.battle
	await drain_battle(fresh_battle)
	var resumed: Dictionary = run_snapshot(screen)
	screen._on_battle_finished(stale_result, fresh_battle, stale_generation)
	screen._release_finished_battle(fresh_battle.get_instance_id(), stale_generation)
	await frames()
	suite.check(run_snapshot(screen) == resumed and screen.battle == fresh_battle, "Stale generation result and release callbacks cannot replace or free the restarted Battle")
	observations["abandon_restart"] = {"abandoned": abandoned, "fresh_run": resumed}
	var detached: Variant = await fresh("skip")
	await choose_route(detached, RouteNode.NodeType.BATTLE)
	var detached_battle: Variant = detached.battle
	await drain_battle(detached_battle)
	await wait_until(func() -> bool: return detached_battle.battle_state == detached_battle.BattleState.PLAYER_UNIT_TURN and not detached_battle.presentation_busy(), "Detach fixture waits for a real Player turn before synchronous Debug Clear")
	suite.check(detached_battle.debug_clear_battle() and detached.run_state.run_phase == State.RunPhase.BATTLE_RESULT, "Skip result schedules release while the Controller is still in BATTLE_RESULT")
	var before_exit: Dictionary = run_snapshot(detached)
	var state_before: Dictionary = detached.run_state.export_data()
	var last_before: Dictionary = detached.last_battle_result.duplicate(true)
	suite.root.remove_child(detached)
	await frames()
	suite.check(detached.run_state.export_data() == state_before and detached.last_battle_result == last_before and detached.run_state.run_phase == State.RunPhase.BATTLE_RESULT and detached.run_state.completed_battles.is_empty() and detached.run_state.selected_rewards.is_empty(), "A same-frame Controller detach invalidates its deferred result release before persistence or Reward entry")
	detached.shutdown()
	detached.free()
	suite.run_screen = null
	suite.battle = null
	await frames()
	observations["detached_result"] = {"before": before_exit, "business_unchanged_after_detach": true}


func finish_controlled_battle(screen: Variant, tag: String) -> Dictionary:
	var battle: Variant = screen.battle
	await drain_battle(battle)
	var old: WeakRef = weakref(battle)
	var count: int = screen.run_state.completed_battles.size()
	var callbacks: Array = battle.battle_finished.get_connections()
	var callback: Callable = callbacks[0].callable
	var receipt: Dictionary = {"count": 0, "result": null}
	battle.battle_finished.connect(func(value: RefCounted) -> void:
		receipt.count += 1
		receipt.result = value)
	for enemy: Node2D in battle.enemy_units.duplicate(): enemy.take_damage(enemy.hp)
	var final_battle: Dictionary = battle_snapshot(battle)
	suite.check(final_battle.units.filter(func(unit: Dictionary) -> bool: return unit.actor_type == "ENEMY" and not unit.alive).size() > 0, "The final business snapshot includes dead actors before their runtime Battle is released: " + tag)
	suite.check(receipt.count == 1 and screen.run_state.run_phase == State.RunPhase.BATTLE_RESULT and old.get_ref() != null and screen.run_state.completed_battles.size() == count, "Ordinary lethal events capture one result before persistence and Battle release: " + tag)
	var result: Dictionary = screen.last_battle_result.duplicate(true)
	suite.check(not result.debug_assisted and not result.debug_clear_used and result.debug_enemies_cleared == 0, "Controlled ordinary completion carries no Debug Assisted flag: " + tag)
	callback.call(receipt.result)
	suite.check(screen.last_battle_result == result and receipt.count == 1 and screen.run_state.completed_battles.size() == count, "Repeated result delivery is ignored before the last death presentation drains: " + tag)
	if not screen.animation_settings.should_skip():
		suite.check(battle.presentation_busy(), "The last ordinary lethal feedback remains queued while RunPhase already equals BATTLE_RESULT: " + tag)
		await suite.capture("12c-45-last-lethal-before-release-" + tag)
		await battle.presentation.drain()
		suite.check(old.get_ref() != null and screen.run_state.completed_battles.size() == count, "The old Battle remains alive inside drain completion until the next safe frame: " + tag)
	await suite.process_frame
	await wait_until(func() -> bool: return old.get_ref() == null and screen.battle == null, "The drained Battle is released after a safe frame: " + tag)
	suite.battle = null
	suite.check(screen.run_state.completed_battles.size() == count + 1 and screen.last_battle_result == result and Result.is_plain(result), "One immutable Battle Result is persisted exactly once after visual release: " + tag)
	await frames()
	if DisplayServer.get_name() != "headless" and screen.run_state.run_phase == State.RunPhase.SKILL_REWARD:
		suite.check(screen.reward_background.visible and screen.reward_background.texture != null and not screen.reward_background.texture.get_image().is_empty(), "Actual Battle release leaves a visible captured background without retaining its Battle: " + tag)
	await suite.capture("12c-46-captured-battle-background-" + tag)
	return final_battle


func checkpoint(screen: Variant, rows: Array[Dictionary], label: String) -> void:
	await drain_battle(screen.battle)
	rows.append({"label": label, "battle": battle_snapshot(screen.battle), "run": run_snapshot(screen)})
	var metric: Dictionary = _last_drain.duplicate(true)
	metric["label"] = label
	metric["action_total_wall_seconds_including_input_and_frame_overhead"] = float(Time.get_ticks_usec() - _step_started) / 1000000.0
	metric["action_queue_tweens_max"] = _step_queue_max
	metric["action_adapter_active_handles_max"] = _step_adapter_max
	metric["action_motion_adapter_tweens_max"] = _step_motion_tweens_max
	metric["motion_tween_finished_proxy_endpoint_error_px"] = _step_proxy_endpoints.duplicate(true)
	_step_metrics.append(metric)
	_step_started = Time.get_ticks_usec()
	_step_queue_max = 0
	_step_adapter_max = 0
	_step_motion_tweens_max = 0
	_step_proxy_endpoints.clear()
	suite.check(metric.visual_endpoint_error_px.values().all(func(error: float) -> bool: return error <= 0.5) and metric.motion_tween_finished_proxy_endpoint_error_px.values().all(func(error: float) -> bool: return error <= 0.5), "Measured actor and finished motion-proxy endpoints stay within half a logical viewport pixel: " + label)
	suite.check(not screen.battle.presentation_busy() and screen.battle.presentation.active_tween_count() == 0 and screen.battle.unit_animator.active_proxy_count() == 0 and screen.battle.card_animator.active_proxy_count() == 0 and screen.battle.feedback_animator.active_feedback_count() == 0, "Every checkpoint drains its visual queue and releases proxies and locks: " + label)


func battle_snapshot(battle: Variant) -> Dictionary:
	var units: Array[Dictionary] = []
	for actor: Node in battle.grid.get_children():
		if not actor is Player and not actor is Enemy: continue
		var row: Dictionary = {"id": String(actor.name), "actor_type": "PLAYER" if actor is Player else "ENEMY", "hex": actor.hex_coordinate, "hp": actor.hp, "alive": actor.is_alive(), "statuses": actor.statuses.entries.duplicate(true), "status_own_turns": actor.statuses.own_turns_started, "memory": actor.action_memory.snapshot()}
		if actor is Player:
			row.merge({"ap": actor.ap, "stress": actor.stress, "cd": actor.skill_cooldowns.duplicate(true), "skills": actor.loadout.active_skill_ids.duplicate(), "trait": actor.loadout.trait_id, "trait_used": actor.trait_runtime.used, "trait_count": actor.trait_runtime.trigger_count, "special": {"state": actor.special_rule_runtime.predatory_state, "armed": actor.special_rule_runtime.frenzy_armed, "risk": actor.special_rule_runtime.initialized_risk, "counts": actor.special_rule_runtime.trigger_counts.duplicate(true)}})
		else:
			row.merge({"cd": actor.ability_cooldowns.duplicate(true), "intent": battle._intent_data(actor.intent), "aim": actor.aim_active, "aim_target": actor.aim_target_stable_id, "death_reason": actor.death_reason})
		units.append(row)
	units.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id)
	var initiative: Array = []
	for entry: RefCounted in battle.initiative_queue:
		initiative.append({"id": String(entry.unit.name), "roll": entry.hidden_roll, "score": entry.initiative_score, "speed": entry.speed, "stable_order": entry.stable_order, "completed": entry.completed})
	var cells: Array[Dictionary] = []
	for hex: Vector2i in battle.grid.cells:
		var cell: Node = battle.grid.cells[hex]
		cells.append({"hex": hex, "terrain": cell.terrain.terrain_id, "walkable": cell.walkable, "occupied": cell.occupied})
	var objects: Array[Dictionary] = []
	for hex: Vector2i in battle.grid.objects:
		var object: Node = battle.grid.get_object_at(hex)
		if object == null: continue
		objects.append({"hex": hex, "type": object.object_type, "hp": object.hp, "max_hp": object.max_hp, "movement": object.blocks_movement, "los": object.blocks_los, "owner": object.owner_stable_id if object is Temporary else "", "expiry": int(object.expires_at) if object is Temporary else -1})
	var piles: Array = []
	for pile: Array in [battle.deck.draw_pile, battle.deck.hand, battle.deck.discard_pile]:
		piles.append(pile.map(func(card: RefCounted) -> Array: return [card.instance_id, card.data.id]))
	var reserved: Dictionary = {}
	for hex: Vector2i in battle.reserved_hexes: reserved[str(hex)] = String(battle.reserved_hexes[hex].name)
	var registered: Array = battle.unit_animator._registry.keys()
	registered.sort()
	return {"units": units, "registered_actor_ids": registered, "live_players": battle.player_units.map(func(actor: Node2D) -> String: return String(actor.name)), "live_enemies": battle.enemy_units.map(func(actor: Node2D) -> String: return String(actor.name)), "initiative": initiative, "round": battle.round_number, "turn_index": battle.current_turn_index, "serial": battle.turn_serial, "actor": String(battle.current_acting_unit.name) if is_instance_valid(battle.current_acting_unit) else "", "state": battle.battle_state, "locked_intent": battle._intent_data(battle.current_enemy_action_snapshot), "reserved": reserved, "cells": cells, "objects": objects, "created": battle.grid.temporary_objects_created, "expired": battle.grid.temporary_objects_expired, "piles": piles, "total_cards": battle.deck.total_cards, "initiative_rng": battle._initiative_rng.state, "deck_rng": battle.deck._rng.state, "diagnostics": battle._run_diagnostics.export_data() if battle._run_diagnostics != null else {}}.duplicate(true)


func run_snapshot(screen: Variant) -> Dictionary:
	var models: Dictionary = {}
	for name: String in ["reward_model", "card_reward_model", "trait_reward_model", "rest_model"]:
		var model: Variant = screen.get(name)
		if model == null: continue
		var row: Dictionary = {"resolved": model.resolved, "last_change": model.last_change.duplicate(true)}
		for property: String in ["offers_cache", "offer_history", "reward_generation_count", "recipient_id", "pending_skill_id", "pending_trait_id", "node_id", "_active_room", "_pending_old_trait_id"]:
			var value: Variant = model.get(property)
			if value != null: row[property] = value.duplicate(true) if value is Array or value is Dictionary else value
		models[name] = row
	return {"state": screen.run_state.export_data(), "models": models, "generation": screen.generation, "last_result": screen.last_battle_result.duplicate(true), "started_entries": screen.started_entries.duplicate(true), "abandoned_snapshot": screen.abandoned_battle_snapshot.duplicate(true)}.duplicate(true)


func choose_route(screen: Variant, kind: int) -> void:
	await frames()
	var chosen: String = ""
	for id: String in screen.run_state.route_graph.get_available_node_ids():
		if screen.run_state.route_graph.get_node(id).node_type == kind:
			chosen = id
			break
	suite.check(not chosen.is_empty(), "The actual next Route layer offers the required node type: " + str(kind))
	if chosen.is_empty(): return
	await click(screen.route_ui.node_buttons[chosen], "actual Route node " + chosen)
	await frames()
	suite.check(screen.run_state.current_node_id == chosen, "Actual Route input commits exactly the chosen available node: " + chosen)
	var committed: Dictionary = screen.run_state.export_data()
	await wait_until(func() -> bool: return screen.route_ui.active_proxy_count() == 0 and screen.route_ui.active_tween_count() == 0, "Route confirmation drains before final destination evidence: " + chosen)
	suite.check(screen.run_state.export_data() == committed, "Finishing the Route confirmation causes no additional business commit: " + chosen)
	if kind != RouteNode.NodeType.BATTLE and DisplayServer.get_name() != "headless":
		var modal: Rect2 = screen.node_ui.modal_panel.get_global_rect()
		var viewport: Rect2 = suite.root.get_visible_rect()
		suite.check(screen.reward_background.visible and screen.reward_background.texture != null and not screen.reward_background.texture.get_image().is_empty() and modal.position.x > viewport.position.x and modal.position.y > viewport.position.y and modal.end.x < viewport.end.x and modal.end.y < viewport.end.y, "Actual Utility entry shows its captured Route around all four sides of the compact modal")
		await suite.capture("12c-47-captured-route-background-" + chosen)


func place(battle: Variant, actor: Node2D, hex: Vector2i) -> void:
	actor.hex_coordinate = hex
	actor.position = battle.grid.hex_to_pixel(hex)
	battle.grid.set_occupied(hex, true)


func find_card(pile: Array, id: String) -> RefCounted:
	for card: RefCounted in pile:
		if card.data.id == id: return card
	return null


func find_button(buttons: Array, key: String, id: String) -> Button:
	for button: Button in buttons:
		if String(button.get_meta(key, "")) == id: return button
	return null


func click(button: Button, label: String) -> void:
	suite.check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled and suite.root.get_visible_rect().encloses(button.get_global_rect()), "Actual integration input targets a visible enabled Button: " + label)
	if is_instance_valid(button): await suite.click_at(button.get_global_rect().get_center())


func click_battle_button(screen: Variant, button: Button, label: String) -> void:
	suite.check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled, "Actual Battle GUI input targets an enabled Button: " + label)
	if is_instance_valid(button): await suite.click_at(screen.battle_container.get_global_transform() * button.get_global_rect().get_center())


func wait_until(predicate: Callable, label: String, timeout_ms: int = 8000) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while not predicate.call() and Time.get_ticks_msec() < deadline: await suite.process_frame
	var passed: bool = predicate.call()
	suite.check(passed, label)
	return passed


func _sample_presentation(battle: Variant) -> void:
	if not is_instance_valid(battle) or not battle.presentation_busy(): return
	_step_queue_max = maxi(_step_queue_max, battle.presentation.active_tween_count())
	_step_adapter_max = maxi(_step_adapter_max, battle.unit_animator.active_proxy_count() + battle.card_animator.active_proxy_count() + battle.feedback_animator.active_feedback_count())
	_step_motion_tweens_max = maxi(_step_motion_tweens_max, battle.unit_animator._motion_tweens.filter(func(tween: Tween) -> bool: return tween.is_valid()).size())
	for tween: Tween in battle.unit_animator._motion_tweens:
		if not tween.is_valid() or _seen_motion_tweens.has(tween): continue
		_seen_motion_tweens.append(tween)
		tween.finished.connect(_measure_proxy_endpoints.bind(battle), CONNECT_ONE_SHOT)


func _measure_proxy_endpoints(battle: Variant) -> void:
	if not is_instance_valid(battle): return
	for id: String in battle.unit_animator._proxies:
		var actor: Node2D = battle.unit_animator._registry[id].get_ref()
		var proxy: Node2D = battle.unit_animator._proxies[id]
		if is_instance_valid(actor) and is_instance_valid(proxy): _step_proxy_endpoints[id] = proxy.position.distance_to(battle.grid.hex_to_pixel(actor.hex_coordinate))


func drain_battle(battle: Variant) -> void:
	var started: int = Time.get_ticks_usec()
	var busy: bool = is_instance_valid(battle) and battle.presentation_busy()
	var queue_max: int = 0
	var adapter_max: int = 0
	var last_proxy_error: Dictionary = {}
	while is_instance_valid(battle) and battle.presentation_busy():
		queue_max = maxi(queue_max, battle.presentation.active_tween_count())
		var adapters: int = battle.unit_animator._motion_tweens.filter(func(tween: Tween) -> bool: return tween.is_valid()).size() + battle.feedback_animator.active_feedback_count() + battle.card_animator.active_proxy_count()
		adapter_max = maxi(adapter_max, adapters)
		for id: String in battle.unit_animator._proxies:
			var actor: Node2D = battle.unit_animator._registry[id].get_ref()
			var proxy: Node2D = battle.unit_animator._proxies[id]
			if is_instance_valid(actor) and is_instance_valid(proxy): last_proxy_error[id] = proxy.position.distance_to(battle.grid.hex_to_pixel(actor.hex_coordinate))
		await suite.process_frame
	var queue_seconds: float = float(Time.get_ticks_usec() - started) / 1000000.0 if busy else 0.0
	await suite.process_frame
	var errors: Dictionary = {}
	if is_instance_valid(battle):
		for actor: Node in battle.grid.get_children():
			if (actor is Player or actor is Enemy) and is_instance_valid(actor.visual_root): errors[String(actor.name)] = actor.visual_root.global_position.distance_to(actor.global_position)
	_last_drain = {"queue_busy_on_entry": busy, "remaining_input_lock_wait_seconds": queue_seconds, "drain_wall_seconds_including_safe_frame": float(Time.get_ticks_usec() - started) / 1000000.0, "queue_tweens_max": queue_max, "adapter_active_handles_max": adapter_max, "visual_endpoint_error_px": errors, "last_active_proxy_distance_to_authoritative_center_px": last_proxy_error, "coordinate_space": "logical viewport pixels", "proxy_sample_is_before_finalizer": true}


func settled(ui: Variant) -> void:
	await wait_until(func() -> bool: return not ui.presentation_busy(), "Reward presentation finishes before its next actual input")
	await frames()


func frames() -> void:
	await suite.process_frame
	await suite.process_frame


func cleanup() -> void:
	if is_instance_valid(suite.run_screen):
		suite.run_screen.shutdown()
		suite.run_screen.free()
	suite.run_screen = null
	suite.battle = null

extends Resource

const RunScene = preload("res://scenes/run_test.tscn")
const Controller = preload("res://run/run_controller.gd")
const State = preload("res://run/run_state.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Setup = preload("res://run/battle_setup_data.gd")
const Result = preload("res://run/battle_result_data.gd")
const Adapter = preload("res://run/run_battle_adapter.gd")
const Seeds = preload("res://run/run_seed.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Battle = preload("res://scripts/battle_test.gd")
const BattleScene = preload("res://scenes/battle_test.tscn")
const Player = preload("res://scripts/test_unit.gd")
const Initiative = preload("res://scripts/initiative_entry.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
var suite: Variant
var observations: Dictionary = {"controlled_combat_fixture": true}


func run(test_suite: Variant) -> void:
	suite = test_suite
	var before: Dictionary = suite.definitions_snapshot_12a()
	setup_contract_checks()
	await roster_checks()
	await invalid_controller_checks()
	await victory_result_checks()
	await defeat_result_checks()
	await standalone_checks()
	suite.check(suite.definitions_snapshot_12a() == before, "Battle input/output contracts and controlled result fixtures preserve all shared definitions")
	suite.ecosystem_observations["battle_result_contract"] = observations


func members(first_template: String = "DOG_A", second_template: String = "DOG_B") -> Array[Member]:
	return [
		Member.create_for_setup("RUN_DOG_1", first_template, ["bodyguard", "battering_ram"]),
		Member.create_for_setup("RUN_DOG_2", second_template, ["mark_prey", "rescue_step"]),
	]


func data_state() -> State:
	var state := State.new(42, "", preload("res://run/reward_offer_mode.gd").Mode.RANDOM_THREE, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	state.party_members = members()
	return state


func start_battle_fixture(screen: Controller, seed_value: int, party: Array) -> bool:
	return screen.start_run(seed_value, party) and finish_route_fixture(screen)


func enter_prepared_fixture(screen: Controller) -> bool:
	return screen.begin_route_selection() and finish_route_fixture(screen)


func advance_battle_fixture(screen: Controller) -> bool:
	return screen.advance_room() and finish_route_fixture(screen)


func finish_route_fixture(screen: Controller) -> bool:
	# 旧回归只跳过功能奖励，以保留生命、压力与构筑断言的原有含义。
	for step: int in 3:
		if screen.run_state.run_phase == State.RunPhase.IN_BATTLE: return true
		if screen.run_state.run_phase != State.RunPhase.ROUTE_SELECTION: return false
		var available: Array[String] = screen.run_state.route_graph.get_available_node_ids()
		var chosen_id: String = ""
		for node_id: String in available:
			var node: RefCounted = screen.run_state.route_graph.get_node(node_id)
			if node.node_type != RouteNode.NodeType.REST:
				chosen_id = node_id
				break
		if chosen_id.is_empty() or not screen.select_route_node(chosen_id): return false
		if screen.run_state.run_phase == State.RunPhase.IN_BATTLE: return true
		if screen.run_state.run_phase not in [State.RunPhase.CARD_REWARD, State.RunPhase.TRAIT_REWARD]: return false
		if screen.run_state.run_phase == State.RunPhase.CARD_REWARD and not screen.skip_card_reward(): return false
		if screen.run_state.run_phase == State.RunPhase.TRAIT_REWARD and not screen.skip_trait_reward(): return false
		if not screen.finish_utility_node({"type": "SKIP"}): return false
	return screen.run_state.run_phase == State.RunPhase.IN_BATTLE


func route_topology(state: State) -> Dictionary:
	var topology: Dictionary = state.route_graph.export_data()
	topology.current_node_id = ""
	topology.visited_node_ids.clear()
	topology.completed_node_ids.clear()
	for node: Dictionary in topology.nodes.values():
		node.visited = false
		node.selected = false
	return topology


func fresh(size: Vector2i = Vector2i(1280, 800)) -> Controller:
	if is_instance_valid(suite.run_screen):
		suite.run_screen.shutdown()
		suite.run_screen.free()
	if is_instance_valid(suite.battle):
		suite.battle.shutdown()
		suite.battle.free()
	suite.battle = null
	suite.root.size = size
	var screen: Controller = RunScene.instantiate() as Controller
	suite.run_screen = screen
	suite.root.add_child(screen)
	screen.set_route_profile(preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	suite.current_scene = screen
	await suite.process_frame
	await suite.process_frame
	return screen


func bind_battle(screen: Controller) -> Battle:
	var battle: Battle = screen.battle
	if battle == null:
		return null
	suite.battle = battle
	suite.dogs.assign(battle.player_units)
	suite.enemies.assign(battle.enemy_units)
	battle.enemy_turn_delay = 60.0
	if not battle.player_units.is_empty():
		force_turn(battle, battle.player_units[0])
	await suite.process_frame
	await suite.process_frame
	return battle


func force_turn(battle: Battle, actor: Player) -> void:
	for unit: Node2D in battle.player_units + battle.enemy_units:
		unit.set_acting(false)
	battle._clear_selection()
	battle.initiative_queue.clear()
	battle.initiative_queue.append(Initiative.new(actor, 1))
	for unit: Node2D in battle.player_units + battle.enemy_units:
		if unit != actor:
			battle.initiative_queue.append(Initiative.new(unit, 1))
	battle.current_turn_index = 0
	battle.battle_state = Battle.BattleState.TURN_TRANSITION
	battle.start_current_unit_turn()


func click_hex(screen: Controller, coordinate: Vector2i) -> void:
	var position: Vector2 = screen.battle.grid.to_global(screen.battle.grid.hex_to_pixel(coordinate))
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	screen.battle_viewport.push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = pressed
		screen.battle_viewport.push_input(event, true)
	await suite.process_frame


func assert_battle_fit(screen: Controller, size: Vector2i) -> void:
	var battle: Battle = screen.battle
	var viewport: Rect2 = screen.battle_viewport.get_visible_rect()
	suite.check(suite.root.get_visible_rect().encloses(screen.run_header.get_global_rect()) and suite.root.get_visible_rect().encloses(screen.battle_container.get_global_rect()), "Run Header and Battle container remain inside viewport: " + str(size))
	for control: Control in [battle.end_turn_button, battle.skill_ui, battle.hand_ui]:
		suite.check(control.is_visible_in_tree() and viewport.encloses(control.get_global_rect()), "Run Battle keeps End Turn, Skills and Hand visible and reachable: " + str(size))
	var bounds: Rect2 = battle.grid.get_board_bounds()
	var board := Rect2(battle.grid.to_global(bounds.position), bounds.size * battle.grid.scale)
	suite.check(viewport.encloses(board) and board.end.y <= battle.preview_label.get_global_rect().position.y + 1.0, "Run board fits its SubViewport without entering the bottom preview area: " + str(size))


func setup_contract_checks() -> void:
	var state := data_state()
	var setup: Setup = Setup.from_state(state) as Setup
	suite.check(setup.validate().is_empty() and setup.player_party_entries.size() == 2 and setup.encounter_id == state.route_definition.encounter_id_at(0) and setup.seed == Seeds.battle_seed(42, 0), "BattleSetup derives a valid encounter, battlefield and independent seed from the Run")
	suite.check(Result.is_plain(setup.export_data()), "BattleSetup exports plain player values without Runtime or Resource references")
	setup.player_party_entries[0].active_skill_ids[0] = "backstab"
	setup.player_party_entries[0].current_hp = 1
	suite.check(state.party_members[0].active_skill_ids[0] == "bodyguard" and state.party_members[0].current_hp == Normal.get_character("DOG_A").stats.max_hp, "BattleSetup owns copied skills and starting values without mutating Run members")
	var bad_fields: Array[Dictionary] = [
		{"run_member_id": ""}, {"run_member_id": "RUN_DOG_2"},
		{"template_id": "UNKNOWN_TEMPLATE"}, {"template_id": "HEAVY_MASTIFF"},
		{"current_hp": 0}, {"current_hp": Normal.get_character("DOG_A").stats.max_hp + 1},
		{"current_hp": 1.5}, {"current_stress": -1}, {"current_stress": 7},
		{"trait_id": "blood_scent"}, {"active_skill_ids": ["bodyguard", "bodyguard", ""]},
		{"active_skill_ids": ["bodyguard", "ground_slam_test", ""]},
		{"active_skill_ids": ["bodyguard", "battering_ram"]},
		{"active_skill_ids": ["bodyguard", 7, ""]},
	]
	for fields: Dictionary in bad_fields:
		var invalid: Setup = Setup.from_state(state) as Setup
		invalid.player_party_entries[0].merge(fields, true)
		var rejected := Adapter.prepare(invalid)
		suite.check(not invalid.validate().is_empty() and rejected.battle == null and not String(rejected.error).is_empty(), "Invalid battle entry is rejected before creating nodes: " + str(fields))
	var missing: Setup = Setup.from_state(state) as Setup
	missing.player_party_entries[0].erase("trait_id")
	suite.check(not missing.validate().is_empty() and Adapter.prepare(missing).battle == null, "An incomplete PlayerBattleEntry is rejected before creating a Battle")
	var unknown: Setup = Setup.from_state(state) as Setup
	unknown.encounter_id = "UNKNOWN_ENCOUNTER"
	suite.check(not unknown.validate().is_empty() and Adapter.prepare(unknown).battle == null, "Unknown encounter ID cannot reach Battle initialization")
	unknown = Setup.from_state(state) as Setup
	unknown.battlefield_id = "UNKNOWN_BATTLEFIELD"
	suite.check(not unknown.validate().is_empty() and Adapter.prepare(unknown).battle == null, "Mismatched battlefield ID cannot reach Battle initialization")
	unknown = Setup.from_state(state) as Setup
	unknown.player_party_entries.clear()
	suite.check(not unknown.validate().is_empty() and Adapter.prepare(unknown).battle == null, "A zero-living-member BattleSetup does not create a Battle")


func roster_checks() -> void:
	var entered: Array[String] = []
	for id: String in Normal.CHARACTERS:
		var screen := await fresh()
		suite.check(start_battle_fixture(screen, 42, members(id)), "Every NORMAL Slot 1 template accepts the real Run-to-Battle contract: " + id)
		var battle := await bind_battle(screen)
		suite.check(battle != null and screen.run_state.run_phase == State.RunPhase.IN_BATTLE, "Every NORMAL template enters an actual Battle: " + id)
		if battle == null:
			continue
		var actor: Player = battle.player_units[0]
		var definition := Normal.get_character(id)
		var stats: Array = [actor.max_hp, actor.attack_power, actor.agility, actor.spell_power, actor.composure, actor.max_ap, actor.move_range_per_ap, actor.attack_range]
		var expected: Array = [definition.stats.max_hp, definition.stats.attack_power, definition.stats.agility, definition.stats.spell_power, definition.stats.composure, definition.max_ap, definition.move_range, definition.attack_range]
		suite.check(actor.character_id == id and stats == expected and actor.hp == definition.stats.max_hp and actor.loadout.active_skill_ids == ["bodyguard", "battering_ram", ""], "Run Battle uses the formal template stats and the Run-specific two-skill build: " + id)
		suite.check(String(actor.name) == "RUN_DOG_1" and actor.build_slot_id == "RUN_DOG_1" and battle.player_units.size() == 2 and battle.grid.is_occupied(actor.hex_coordinate), "Run Battle keys Runtime identity and occupancy by the independent member ID: " + id)
		entered.append(id)
	var screen := await fresh()
	await suite.click_at(screen.setup_ui.start_button.get_global_rect().get_center())
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.battle == null, "The real Setup Start button opens explicit Route Selection before Battle")
	suite.check(finish_route_fixture(screen), "A selected initial route Battle enters the actual combat layer")
	var battle := await bind_battle(screen)
	suite.check(battle != null and not screen.setup_ui.visible and screen.run_state.run_phase == State.RunPhase.IN_BATTLE, "The real Setup Start button opens the Battle layer")
	if battle == null:
		return
	suite.check(screen.run_header.text.contains("1 / 4") and screen.run_header.text.contains("分支路线") and screen.run_header.text.contains("2 / 2"), "Run Header exposes room, actual branching route and living party count")
	suite.check(suite.root.get_visible_rect().encloses(screen.run_header.get_global_rect()) and suite.root.get_visible_rect().encloses(screen.battle_container.get_global_rect()), "Run Header and Battle container fit the active viewport")
	suite.check(battle.run_mode and not battle.test_controls_enabled and battle.battlefield_selector == null and battle.character_lab == null, "Run Battle disables standalone testing controls without disabling combat input")
	var old_battle: Battle = battle
	battle.select_battlefield(0)
	battle.show_character_lab()
	battle.show_special_lab()
	suite.check(not battle.load_encounter(battle.encounter_data) and not battle.apply_builds({}, {}), "Run Battle rejects debug encounter and build restart APIs")
	await suite.process_frame
	suite.check(screen.battle == old_battle and not battle._map_switch_pending, "Disabled debug APIs cannot replace or detach the Run Battle")
	await suite.capture("12a-04-run-start")
	await suite.capture("12a-05-room-one-header")
	await suite.capture("12a-29-rect-expanded-run-battle")
	assert_battle_fit(screen, Vector2i(1280, 800))
	suite.root.size = Vector2i(1152, 648)
	await suite.process_frame
	await suite.process_frame
	assert_battle_fit(screen, Vector2i(1152, 648))
	await suite.capture("12a-29-rect-expanded-run-battle-1152")
	suite.root.size = Vector2i(1280, 800)
	await suite.process_frame
	await suite.process_frame
	var actor: Player = battle.player_units[0]
	await click_hex(screen, actor.hex_coordinate)
	suite.check(battle.selected_unit == actor and not battle.movement_range.is_empty(), "Real SubViewport mouse input selects the acting Run member and computes movement")
	if not battle.movement_range.is_empty():
		var origin: Vector2i = actor.hex_coordinate
		var destination: Vector2i = battle.movement_range[0]
		var ap_before: int = actor.ap
		await click_hex(screen, destination)
		suite.check(actor.hex_coordinate == destination and actor.ap == ap_before - 1 and not battle.grid.is_occupied(origin) and battle.grid.is_occupied(destination), "Real SubViewport mouse input moves the Run member, updates occupancy and spends AP")
	await duplicate_roster_checks()
	await single_roster_checks()
	observations["templates_entered"] = entered
	observations["battlefield_id"] = "rect_expanded_arena"


func duplicate_roster_checks() -> void:
	var screen := await fresh()
	var party: Array[Member] = [
		Member.create_for_setup("RUN_DOG_1", "POODLE", ["inspire", "arcane_bolt"], "tactical_relay"),
		Member.create_for_setup("RUN_DOG_2", "POODLE", ["bodyguard", "mark_prey"], "anchor_stance"),
	]
	suite.check(start_battle_fixture(screen, 42, party), "A duplicate-Poodle Run enters the actual Battle adapter")
	var battle := await bind_battle(screen)
	if battle == null:
		suite.check(false, "Duplicate-Poodle Battle exists")
		return
	var first: Player = battle.player_units[0]
	var second: Player = battle.player_units[1]
	suite.check(first.character_id == second.character_id and first.build_slot_id != second.build_slot_id and first.marker == "A" and second.marker == "B" and first.hex_coordinate == battle.grid.battlefield_data.default_spawns.DogA and second.hex_coordinate == battle.grid.battlefield_data.default_spawns.DogB, "Duplicate templates preserve independent member slots, A/B markers and stable spawn positions")
	suite.check(first.loadout != second.loadout and first.trait_runtime != second.trait_runtime and first.action_memory != second.action_memory and first.statuses != second.statuses and first.combat_stress != second.combat_stress, "Duplicate templates own separate loadout, Trait, Action Memory, Status and Stress Runtime")
	var other_before: Array = [second.hp, second.stress, second.loadout.active_skill_ids.duplicate(), second.loadout.trait_id, second.action_memory.snapshot(), second.trait_runtime.used]
	first.hp = 4
	first.stress = 3
	first.loadout.active_skill_ids[0] = "backstab"
	first.trait_runtime.used = true
	first.action_memory.record_card()
	suite.check([second.hp, second.stress, second.loadout.active_skill_ids, second.loadout.trait_id, second.action_memory.snapshot(), second.trait_runtime.used] == other_before and party[0].current_hp == Normal.get_character("POODLE").max_hp and party[0].active_skill_ids == ["inspire", "arcane_bolt", ""], "Runtime edits remain local to one duplicate actor and do not alter its Run input member")
	await suite.capture("12a-27-duplicate-template-run")


func single_roster_checks() -> void:
	var screen := await fresh()
	suite.check(screen.prepare_run(42, members()), "A legal initial party reaches READY before the single-survivor fixture")
	screen.run_state.party_members[0].is_alive = false
	screen.run_state.party_members[0].current_hp = 0
	suite.check(enter_prepared_fixture(screen), "A single living member can enter a selected route Battle")
	var battle := await bind_battle(screen)
	if battle == null:
		suite.check(false, "Single-survivor Battle exists")
		return
	var actor: Player = battle.player_units[0]
	suite.check(battle.player_units.size() == 1 and String(actor.name) == "RUN_DOG_2" and actor.hex_coordinate == battle.grid.battlefield_data.default_spawns.DogA and actor.marker == "B", "Only the survivor spawns, in Player Slot 1, while keeping its Run ID and marker")
	suite.check(battle.grid.get_node_or_null("RUN_DOG_1") == null and screen.run_header.text.contains("1 / 2") and battle.initiative_queue.any(func(entry: Initiative) -> bool: return entry.unit == actor), "A dead member is absent from Nodes and Initiative, and Header reports one survivor")
	await click_hex(screen, actor.hex_coordinate)
	suite.check(battle.selected_unit == actor and not battle._check_battle_end(), "Single-member selection and the existing victory/defeat rule remain functional")


func invalid_controller_checks() -> void:
	var screen := await fresh()
	suite.check(not screen.start_run(42, []) and screen.battle == null, "Invalid initial party cannot instantiate a Run Battle")
	suite.check(screen.prepare_run(42, members()), "Zero-survivor fixture begins from a legal READY party")
	for member: Member in screen.run_state.party_members:
		member.is_alive = false
		member.current_hp = 0
	suite.check(not screen.enter_battle() and screen.battle == null, "READY cannot bypass route selection through direct Battle entry")
	suite.check(not enter_prepared_fixture(screen) and screen.battle == null and not screen.validation_error.is_empty(), "Zero living members cannot instantiate a selected Battle")


func victory_result_checks() -> void:
	var screen := await fresh()
	suite.check(start_battle_fixture(screen, 42, members()), "Victory result fixture enters a real Battle")
	var battle := await bind_battle(screen)
	if battle == null:
		return
	var connections: Array = battle.battle_finished.get_connections()
	suite.check(connections.size() == 1 and connections[0].callable.get_object() == screen, "A new Run Battle connects its Controller result listener exactly once")
	var controller_callback: Callable = connections[0].callable
	# 留住真实胜利画面完成截图，再把同一结果交给正式 Controller。
	battle.battle_finished.disconnect(controller_callback)
	var receipts: Array[Result] = []
	var collect: Callable = func(value: RefCounted) -> void: receipts.append(value as Result)
	battle.battle_finished.connect(collect)
	var first: Player = battle.player_units[0]
	var second: Player = battle.player_units[1]
	first.take_damage(first.hp - 7)
	first.stress = 4
	second.take_damage(second.hp)
	suite.check(battle.player_units.size() == 1 and battle.battle_state not in [Battle.BattleState.BATTLE_WON, Battle.BattleState.BATTLE_LOST], "One party death leaves the Battle in progress while a teammate survives")
	for enemy: Node2D in battle.enemy_units.duplicate():
		enemy.take_damage(enemy.hp)
	suite.check(receipts.size() == 1 and battle.battle_state == Battle.BattleState.BATTLE_WON, "Actual unit-death events produce exactly one VICTORY result")
	if receipts.is_empty():
		return
	var result: Result = receipts[0]
	var captured: Dictionary = result.export_data()
	suite.check(captured.result_type == "VICTORY" and captured.encounter_id == battle.encounter_data.encounter_id and captured.round_count >= 1 and String(captured.configuration_error).is_empty(), "Victory result records its real encounter, rounds and successful configuration")
	suite.check(captured.party_states.size() == 2 and captured.surviving_party_states.size() == 1 and captured.dead_run_member_ids == ["RUN_DOG_2"], "Victory result contains every original entrant once, including the dead member")
	suite.check(captured.party_states[0].run_member_id == "RUN_DOG_1" and captured.party_states[0].current_hp == 7 and captured.party_states[0].current_stress == 4 and captured.party_states[0].is_alive and captured.party_states[1].current_hp == 0 and not captured.party_states[1].is_alive, "Battle Result reports current HP, Stress and life state under stable member IDs")
	suite.check(Result.is_plain(captured) and captured.combat_diagnostics_snapshot.result == "胜利" and captured.combat_diagnostics_snapshot.units.has("RUN_DOG_1"), "Victory diagnostics export plain values and index player metrics by stable Run IDs")
	var serial: int = battle.turn_serial
	battle.end_current_unit_turn(serial - 1, "stale_fixture")
	battle._finish_battle(Battle.BattleState.BATTLE_WON)
	battle._finish_battle(Battle.BattleState.BATTLE_LOST)
	await click_hex(screen, first.hex_coordinate)
	suite.check(receipts.size() == 1 and not battle._can_player_act() and battle.end_turn_button.disabled and battle.selected_unit == null and battle.movement_range.is_empty() and first.hp == 7, "Finished Battle input and stale transition callbacks cannot resume actions or emit another result")
	await suite.capture("12a-06-battle-one-victory")
	battle.battle_finished.disconnect(collect)
	battle.battle_finished.connect(controller_callback)
	controller_callback.call(result)
	suite.check(screen.run_state.run_phase == State.RunPhase.BATTLE_RESULT and screen.last_battle_result == captured, "Controller receives the finished Battle's plain result before releasing its Nodes")
	controller_callback.call(result)
	suite.check(screen.last_battle_result == captured, "A repeated result delivery cannot replace the already accepted snapshot")
	await suite.process_frame
	await suite.process_frame
	suite.check(not is_instance_valid(battle) and screen.battle == null and screen.last_battle_result == captured and result.export_data() == captured, "Battle release leaves an unchanged result and diagnostic snapshot without old Node references")
	suite.battle = null
	var changed: Dictionary = result.export_data()
	changed.party_states[0].current_hp = 99
	changed.combat_diagnostics_snapshot.events.clear()
	suite.check(result.export_data() == captured and screen.last_battle_result == captured, "Caller edits to exported result values cannot poison the stored result")
	observations["victory"] = {"encounter_id": captured.encounter_id, "round_count": captured.round_count, "party_states": captured.party_states, "result_signal_count": receipts.size()}


func defeat_result_checks() -> void:
	var screen := await fresh()
	suite.check(start_battle_fixture(screen, 42, members()), "Defeat result fixture enters a real Battle")
	var battle := await bind_battle(screen)
	if battle == null:
		return
	var receipts: Array[Dictionary] = []
	battle.battle_finished.connect(func(value: RefCounted) -> void: receipts.append((value as Result).export_data()))
	for actor: Player in battle.player_units.duplicate():
		actor.take_damage(actor.hp)
	suite.check(receipts.size() == 1 and receipts[0].result_type == "DEFEAT" and receipts[0].party_states.size() == 2 and receipts[0].surviving_party_states.is_empty() and receipts[0].dead_run_member_ids == ["RUN_DOG_1", "RUN_DOG_2"], "All players dying produces DEFEAT with both original entrants and no survivors")
	suite.check(screen.run_state.run_phase == State.RunPhase.BATTLE_RESULT and Result.is_plain(screen.last_battle_result), "Controller captures the defeat contract as plain Battle Result data")
	var captured: Dictionary = screen.last_battle_result.duplicate(true)
	await suite.process_frame
	await suite.process_frame
	suite.check(not is_instance_valid(battle) and screen.battle == null and screen.last_battle_result == captured, "Defeat releases the Battle while keeping its immutable values")
	suite.battle = null
	observations["defeat"] = {"result_type": captured.result_type, "dead_run_member_ids": captured.dead_run_member_ids}


func standalone_checks() -> void:
	if is_instance_valid(suite.run_screen):
		suite.run_screen.shutdown()
		suite.run_screen.free()
	suite.run_screen = null
	var battle: Battle = BattleScene.instantiate() as Battle
	battle.debug_events = false
	battle.debug_fixed_seed = 42
	battle.enemy_turn_delay = 60.0
	suite.battle = battle
	suite.root.add_child(battle)
	suite.current_scene = battle
	await suite.process_frame
	await suite.process_frame
	suite.dogs.assign(battle.player_units)
	suite.enemies.assign(battle.enemy_units)
	suite.check(not battle.run_mode and battle.test_controls_enabled and battle.player_units.size() == 2 and battle.player_units[0].character_id == "DOG_A" and battle.player_units[1].character_id == "DOG_B", "Standalone battle_test still initializes its original A/B fixture and testing controls")
	suite.check(battle.player_units[0].loadout.active_skill_ids == ["bodyguard", "battering_ram", ""] and battle.player_units[1].loadout.active_skill_ids == ["mark_prey", "rescue_step", ""], "Standalone battle_test retains its original default builds")
	await suite.capture("12a-30-original-battle-entry")

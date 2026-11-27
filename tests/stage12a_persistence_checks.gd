extends "res://tests/stage12a_result_checks.gd"

const Persistence12A = preload("res://run/run_persistence.gd")
const Memory12A = preload("res://combat/combat_action_memory.gd")
const Status12A = preload("res://combat/status_state.gd")
const Temporary12A = preload("res://battlefields/temporary_battlefield_object.gd")


func run(test_suite: Variant) -> void:
	suite = test_suite
	observations = {"controlled_combat_fixture": true}
	var before: Dictionary = suite.definitions_snapshot_12a()
	persistence_contract_checks()
	await cross_battle_checks()
	await panic_persistence_checks()
	await death_persistence_checks()
	await total_defeat_checks()
	suite.check(suite.definitions_snapshot_12a() == before, "Persistence fixtures and rejected results preserve all shared definitions")
	suite.ecosystem_observations["run_persistence"] = observations


func result_state() -> State:
	var state := data_state()
	state.run_phase = State.RunPhase.BATTLE_RESULT
	return state


func result_snapshot(state: State, outcome: String = "VICTORY") -> Dictionary:
	var result := Result.new()
	result.result_type = outcome
	result.encounter_id = state.route_definition.encounter_id_at(state.current_room_index)
	result.round_count = 1
	for member: Member in state.living_members():
		var alive := outcome == "VICTORY"
		var row: Dictionary = {
			"run_member_id": member.run_member_id, "template_id": member.template_id,
			"current_hp": member.current_hp if alive else 0, "current_stress": member.current_stress,
			"is_alive": alive, "active_skill_ids": member.active_skill_ids.duplicate(), "trait_id": member.trait_id,
		}
		result.party_states.append(row)
		if alive:
			result.surviving_party_states.append(row.duplicate(true))
		else:
			result.dead_run_member_ids.append(member.run_member_id)
	return result.export_data()


func reject_result(state: State, result: Dictionary, label: String) -> void:
	var before: Dictionary = state.export_data()
	suite.check(not Persistence12A.validate_result(state, result).is_empty() and not Persistence12A.apply_result(state, result).is_empty() and state.export_data() == before, "Rejected persistence result has no state side effects: " + label)


func persistence_contract_checks() -> void:
	var state := result_state()
	var original: Dictionary = state.export_data()
	var valid: Dictionary = result_snapshot(state)
	suite.check(Persistence12A.validate_result(state, valid).is_empty() and state.export_data() == original, "Validating a complete matching result is read-only")
	for phase: int in State.RunPhase.values():
		if phase == State.RunPhase.BATTLE_RESULT:
			continue
		var wrong_phase := result_state()
		wrong_phase.run_phase = phase as State.RunPhase
		reject_result(wrong_phase, result_snapshot(wrong_phase), "phase " + str(phase))
	for key: String in valid:
		var incomplete: Dictionary = valid.duplicate(true)
		incomplete.erase(key)
		if key in ["debug_assisted", "debug_clear_used", "debug_enemies_cleared"]:
			suite.check(Persistence12A.validate_result(state, incomplete).is_empty() and state.export_data() == original, "Optional debug result metadata preserves older normal results without validation side effects: " + key)
		else:
			reject_result(state, incomplete, "missing " + key)
	var legacy: Dictionary = valid.duplicate(true)
	for key: String in ["debug_assisted", "debug_clear_used", "debug_enemies_cleared"]:
		legacy.erase(key)
	var legacy_state := result_state()
	suite.check(Persistence12A.apply_result(legacy_state, legacy).is_empty() and not legacy_state.debug_assisted and legacy_state.debug_clear_count == 0 and legacy_state.debug_enemies_cleared_total == 0 and legacy_state.completed_battles == [legacy], "Older normal results without debug metadata still commit once without gaining debug credit")
	var wrong_fields: Array[Dictionary] = [
		{"result_type": "CONFIGURATION_ERROR"}, {"result_type": 1},
		{"encounter_id": "UNKNOWN_ENCOUNTER"}, {"encounter_id": 1},
		{"round_count": 0}, {"round_count": 1.5},
		{"configuration_error": "Controlled invalid configuration"}, {"configuration_error": false},
		{"party_states": {}}, {"party_states": []}, {"surviving_party_states": {}},
		{"dead_run_member_ids": {}}, {"combat_diagnostics_snapshot": []},
		{"combat_diagnostics_snapshot": {"forbidden_resource": Resource.new()}},
		{"debug_assisted": 1}, {"debug_clear_used": 1}, {"debug_enemies_cleared": 1.5},
		{"debug_enemies_cleared": -1}, {"debug_clear_used": true},
		{"debug_assisted": true}, {"debug_enemies_cleared": 2},
	]
	for fields: Dictionary in wrong_fields:
		var invalid: Dictionary = valid.duplicate(true)
		invalid.merge(fields, true)
		reject_result(state, invalid, str(fields.keys()))
	var wrong_rows: Array[Dictionary] = [
		{"run_member_id": "UNKNOWN_MEMBER"}, {"run_member_id": "RUN_DOG_2"},
		{"template_id": "DOG_B"}, {"template_id": 1},
		{"current_hp": -1}, {"current_hp": 13}, {"current_hp": 1.5},
		{"current_stress": -1}, {"current_stress": 7}, {"current_stress": 1.5},
		{"is_alive": false}, {"is_alive": 1},
		{"active_skill_ids": ["bodyguard", "mark_prey", ""]}, {"active_skill_ids": {}},
		{"trait_id": "anchor_stance"}, {"trait_id": 1},
	]
	for fields: Dictionary in wrong_rows:
		var invalid: Dictionary = valid.duplicate(true)
		invalid.party_states[0].merge(fields, true)
		reject_result(state, invalid, "member " + str(fields.keys()))
	for key: String in valid.party_states[0]:
		var incomplete: Dictionary = valid.duplicate(true)
		incomplete.party_states[0].erase(key)
		reject_result(state, incomplete, "member missing " + key)
	var invalid: Dictionary = valid.duplicate(true)
	invalid.party_states[0] = "invalid row"
	reject_result(state, invalid, "non-dictionary member")
	invalid = valid.duplicate(true)
	invalid.party_states.append(valid.party_states[0].duplicate(true))
	reject_result(state, invalid, "extra entrant")
	invalid = valid.duplicate(true)
	invalid.surviving_party_states.pop_back()
	reject_result(state, invalid, "missing survivor")
	invalid = valid.duplicate(true)
	invalid.surviving_party_states[0].current_hp = 1
	reject_result(state, invalid, "survivor snapshot differs")
	invalid = valid.duplicate(true)
	invalid.surviving_party_states.append(valid.surviving_party_states[0].duplicate(true))
	reject_result(state, invalid, "duplicate survivor")
	invalid = valid.duplicate(true)
	invalid.surviving_party_states[0] = "invalid survivor"
	reject_result(state, invalid, "non-dictionary survivor")
	invalid = valid.duplicate(true)
	invalid.dead_run_member_ids = ["RUN_DOG_1"]
	reject_result(state, invalid, "living entrant listed dead")
	invalid = result_snapshot(state, "DEFEAT")
	invalid.dead_run_member_ids.pop_back()
	reject_result(state, invalid, "missing dead entrant")
	invalid = result_snapshot(state, "DEFEAT")
	invalid.dead_run_member_ids.append("RUN_DOG_1")
	reject_result(state, invalid, "duplicate dead entrant")
	invalid = result_snapshot(state, "DEFEAT")
	invalid.dead_run_member_ids[0] = 1
	reject_result(state, invalid, "non-string dead ID")
	invalid = result_snapshot(state, "DEFEAT")
	invalid.result_type = "VICTORY"
	reject_result(state, invalid, "victory without survivor")
	invalid = valid.duplicate(true)
	invalid.result_type = "DEFEAT"
	reject_result(state, invalid, "defeat with survivor")
	var unordered := result_state()
	unordered.current_room_index = 1
	reject_result(unordered, result_snapshot(unordered), "room index exceeds completed results")
	var already_completed := result_state()
	already_completed.completed_battles.append(valid.duplicate(true))
	reject_result(already_completed, valid, "room already completed")
	state.party_members[0].skills_acquired = 2
	state.party_members[0].damage_taken_total = 9
	state.party_members[0].stress_received_total = 5
	var fixed_member: Dictionary = state.party_members[0].export_data()
	valid.party_states[0].current_hp = 7
	valid.party_states[0].current_stress = 4
	valid.surviving_party_states[0] = valid.party_states[0].duplicate(true)
	suite.check(Persistence12A.apply_result(state, valid).is_empty() and state.party_members[0].current_hp == 7 and state.party_members[0].current_stress == 4 and state.party_members[0].battles_survived == 1 and state.party_members[1].battles_survived == 1, "Persistence commits HP, Stress, life state and survivor counters once")
	fixed_member.current_hp = 7
	fixed_member.current_stress = 4
	fixed_member.battles_survived = 1
	fixed_member.battles_participated = 1
	suite.check(state.party_members[0].export_data() == fixed_member and state.run_phase == State.RunPhase.BATTLE_RESULT and state.current_room_index == 0 and state.completed_battles.size() == 1 and state.selected_rewards.is_empty(), "Persistence does not rewrite builds, other metrics, phase, room or rewards")
	reject_result(state, valid, "duplicate application")
	var stored: Dictionary = state.completed_battles[0].duplicate(true)
	valid.party_states[0].current_hp = 1
	valid.surviving_party_states.clear()
	suite.check(state.completed_battles[0] == stored and Result.is_plain(stored), "Stored completion is an independent plain snapshot")
	var defeat_state := result_state()
	suite.check(Persistence12A.apply_result(defeat_state, result_snapshot(defeat_state, "DEFEAT")).is_empty() and defeat_state.living_members().is_empty() and defeat_state.party_members.all(func(member: Member) -> bool: return member.current_hp == 0 and not member.is_alive and member.battles_survived == 0) and defeat_state.run_phase == State.RunPhase.BATTLE_RESULT, "Pure defeat commit persists deaths without granting survival or changing phase")


func assert_fresh_runtime(battle: Battle, label: String, old_cards: Array = []) -> void:
	var blank_memory: Dictionary = Memory12A.new().snapshot()
	for actor: Player in battle.player_units:
		suite.check(actor.ap == actor.max_ap and actor.statuses.entries.is_empty() and actor.skill_cooldowns.is_empty() and actor.action_memory.snapshot() == blank_memory and not actor.trait_runtime.used and actor.trait_runtime.trigger_count == 0, "New Battle resets AP, Status, cooldown, Memory and Trait Runtime before forced turns: " + label + "/" + String(actor.name))
	suite.check(battle.deck.total_cards == 12 and battle.deck.hand.size() == 5 and battle.deck.draw_pile.size() == 7 and battle.deck.discard_pile.is_empty() and battle.deck.validate_deck_integrity(), "New Battle owns the default twelve-card deck, five-card hand and empty discard: " + label)
	suite.check(battle.deck._all_cards.all(func(card: RefCounted) -> bool: return not old_cards.has(card)), "New Battle creates fresh CardInstance objects: " + label)
	suite.check(battle.grid.temporary_objects_created == 0 and battle.grid.objects.values().all(func(object: Node2D) -> bool: return not object is Temporary12A), "New Battle contains no temporary barriers from the previous Battle: " + label)
	suite.check(not battle._actions_revealed and battle.movement_range.is_empty() and battle.attack_targets.is_empty() and battle.grid.cells.values().all(func(cell: Node2D) -> bool: return not cell.get("reachable") and not cell.get("attackable")), "New Battle does not automatically display green movement or attack ranges: " + label)


func continue_without_reward(screen: Controller) -> bool:
	if not screen.skip_reward():
		return false
	if screen.run_state.run_phase == State.RunPhase.SKILL_REWARD:
		return advance_battle_fixture(screen)
	return screen.run_state.run_phase == State.RunPhase.IN_BATTLE


func finish_victory(battle: Battle) -> void:
	for enemy: Node2D in battle.enemy_units.duplicate():
		enemy.take_damage(enemy.hp)


func cross_battle_checks() -> void:
	var screen := await fresh()
	var party: Array[Member] = [Member.create_for_setup("RUN_DOG_1", "DOG_A", ["bodyguard", "battering_ram"], "anchor_stance"), Member.create_for_setup("RUN_DOG_2", "DOG_B", ["mark_prey", "rescue_step"])]
	suite.check(start_battle_fixture(screen, 42, party), "HP and Stress persistence fixture enters room one")
	var battle: Battle = screen.battle
	if battle == null:
		return
	battle.enemy_turn_delay = 60.0
	assert_fresh_runtime(battle, "room one")
	battle = await bind_battle(screen)
	var first: Player = battle.player_units[0]
	var old_cards: Array = battle.deck._all_cards.duplicate()
	var old_runtime: Array = [first.statuses, first.action_memory, first.trait_runtime, first.combat_stress, first.loadout]
	suite.check(first.hp == 12 and first.stress == 0, "DOG_A enters room one with twelve HP and zero Stress")
	first.take_damage(5)
	first.stress = 4
	first.ap = 0
	for id: String in Status12A.DEFINITIONS:
		first.statuses.apply(id, "persistence_fixture")
	first.skill_cooldowns["bodyguard"] = 3
	first.action_memory.record_active_move(2)
	first.action_memory.record_card()
	first.action_memory.record_active_skill(1)
	first.action_memory.record_forced_move("fixture")
	first.trait_runtime.used = true
	first.trait_runtime.trigger_count = 2
	battle.deck.discard_card(battle.deck.hand[0])
	var barrier: Node2D
	for coordinate: Vector2i in battle.grid.cells:
		if not battle.grid.is_blocked(coordinate) and not battle.grid.is_hazard(coordinate):
			barrier = battle.grid.add_temporary_object(coordinate, String(first.name), "arcane_barrier", 3, true, true, 0)
			if barrier != null:
				break
	suite.check(barrier != null and battle.deck.discard_pile.size() == 1 and first.statuses.has("panicked") and first.skill_cooldowns.bodyguard == 3 and first.trait_runtime.used, "Room-one fixture has non-default transient combat state to discard")
	var receipts: Array[Result] = []
	battle.battle_finished.connect(func(value: RefCounted) -> void: receipts.append(value as Result))
	finish_victory(battle)
	suite.check(screen.run_state.run_phase == State.RunPhase.BATTLE_RESULT and party[0].current_hp == 12 and party[0].current_stress == 0 and screen.run_state.completed_battles.is_empty(), "Battle result is captured before deferred release and persistence")
	var snapshot: Dictionary = screen.last_battle_result.duplicate(true)
	await suite.process_frame
	await suite.process_frame
	suite.check(not is_instance_valid(battle) and not is_instance_valid(barrier) and screen.battle == null and screen.run_state.run_phase == State.RunPhase.SKILL_REWARD and party[0].current_hp == 7 and party[0].current_stress == 4 and party[0].battles_survived == 1 and screen.run_state.completed_battles == [snapshot], "After real Battle release, HP seven and Stress four persist once into Skill Reward")
	suite.check(receipts.size() == 1 and Result.is_plain(snapshot) and receipts[0].export_data() == snapshot and screen.last_battle_result == snapshot, "Released Battle Result and diagnostics remain an unchanged usable plain snapshot")
	suite.battle = null
	suite.check(continue_without_reward(screen), "Skipping the reward allows room two to start")
	battle = screen.battle
	if battle == null:
		return
	battle.enemy_turn_delay = 60.0
	assert_fresh_runtime(battle, "room two", old_cards)
	first = battle.player_units[0]
	suite.check(first.hp == 7 and first.stress == 4 and first.loadout.active_skill_ids == party[0].active_skill_ids and first.loadout.trait_id == "anchor_stance", "Room two preserves the same member's HP seven, Stress four, skills and Trait configuration")
	suite.check(first.statuses != old_runtime[0] and first.action_memory != old_runtime[1] and first.trait_runtime != old_runtime[2] and first.combat_stress != old_runtime[3] and first.loadout != old_runtime[4], "Room two creates independent Runtime objects rather than reusing the released actor")
	await bind_battle(screen)
	suite.check(battle.team_label.text.contains("生命 7/12") and battle.team_label.text.contains("压力 4/6") and battle.stats_label.text.contains("生命：7 / 12"), "Real room-two HUD displays persisted HP and Stress")
	await suite.capture("12a-13-hp-persistence")
	await suite.capture("12a-14-stress-persistence")
	observations["hp_stress"] = {"room_one_hp": 12, "room_two_hp": first.hp, "room_two_stress": first.stress, "runtime_reset_before_forced_turn": true, "deck_total": battle.deck.total_cards, "opening_hand": battle.deck.hand.size()}


func panic_persistence_checks() -> void:
	var screen := await fresh()
	suite.check(start_battle_fixture(screen, 42, members()), "Panic persistence fixture enters a real Battle")
	var battle := await bind_battle(screen)
	if battle == null:
		return
	var first: Player = battle.player_units[0]
	var panic: Dictionary = first.add_stress(6, "panic_persistence_fixture")
	suite.check(panic.panic and first.stress == 3 and first.statuses.has("panicked"), "Actual Stress threshold resets numeric Stress to three and adds Panicked")
	finish_victory(battle)
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	suite.check(screen.run_state.party_members[0].current_stress == 3 and continue_without_reward(screen), "Panic's current numeric Stress three persists to the next Battle")
	battle = screen.battle
	if battle == null:
		return
	battle.enemy_turn_delay = 60.0
	assert_fresh_runtime(battle, "after panic")
	first = battle.player_units[0]
	suite.check(first.stress == 3 and not first.statuses.has("panicked") and first.ap == first.max_ap, "New Battle keeps Stress three without Panicked or an AP penalty before forced turns")
	await bind_battle(screen)
	suite.check(first.ap == first.max_ap and not first.statuses.has("panicked"), "A real new own turn has no stale Panic AP penalty")
	observations["panic"] = {"stress_after_threshold": 3, "next_battle_stress": first.stress, "next_battle_panicked": first.statuses.has("panicked"), "next_battle_ap": first.ap}


func death_persistence_checks() -> void:
	var screen := await fresh()
	suite.check(start_battle_fixture(screen, 42, members()), "Death persistence fixture enters a two-member Battle")
	var battle := await bind_battle(screen)
	if battle == null:
		return
	var dead: Player = battle.player_units[0]
	var survivor: Player = battle.player_units[1]
	dead.take_damage(dead.hp)
	suite.check(battle.player_units.size() == 1 and battle.player_units[0] == survivor and not battle._check_battle_end(), "One real party death keeps combat running for the survivor")
	force_turn(battle, survivor)
	battle._update_ui()
	await suite.capture("12a-15-party-death")
	finish_victory(battle)
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	var dead_member: Member = screen.run_state.party_members[0]
	var live_member: Member = screen.run_state.party_members[1]
	suite.check(dead_member.current_hp == 0 and not dead_member.is_alive and dead_member.battles_survived == 0 and live_member.is_alive and live_member.battles_survived == 1, "Real victory persists the dead member at zero HP and only credits the survivor")
	suite.check(screen.last_battle_result.dead_run_member_ids == ["RUN_DOG_1"] and continue_without_reward(screen), "A victory with one survivor can advance to the next Battle")
	battle = screen.battle
	if battle == null:
		return
	battle.enemy_turn_delay = 60.0
	assert_fresh_runtime(battle, "single survivor")
	survivor = battle.player_units[0]
	suite.check(battle.player_units.size() == 1 and String(survivor.name) == "RUN_DOG_2" and survivor.marker == "B" and battle.grid.get_node_or_null("RUN_DOG_1") == null and survivor.hex_coordinate == battle.grid.battlefield_data.default_spawns.DogA and battle.initiative_queue.all(func(entry: Initiative) -> bool: return String(entry.unit.name) != "RUN_DOG_1"), "The next Battle excludes the dead member from Nodes, spawn and Initiative without revival")
	await bind_battle(screen)
	suite.check(screen.run_header.text.contains("1 / 2") and battle.team_label.text.contains(live_member.display_name) and not battle.team_label.text.contains(dead_member.display_name) and not battle.end_turn_button.disabled, "Single-survivor Header, team HUD and own turn remain usable")
	await suite.capture("12a-16-single-survivor")
	finish_victory(battle)
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	suite.check(screen.run_state.completed_battles.size() == 2 and screen.run_state.completed_battles[1].party_states.size() == 1 and dead_member.current_hp == 0 and not dead_member.is_alive and dead_member.battles_survived == 0 and live_member.battles_survived == 2, "A second real victory records only its entrant and never resurrects or credits the earlier dead member")
	observations["single_survivor"] = {"dead_member_id": dead_member.run_member_id, "dead_member_hp": dead_member.current_hp, "survivor_id": live_member.run_member_id, "survivor_battles_survived": live_member.battles_survived, "completed_battles": screen.run_state.completed_battles.size()}


func total_defeat_checks() -> void:
	var screen := await fresh()
	suite.check(start_battle_fixture(screen, 42, members()), "Total-death persistence fixture enters a real Battle")
	var battle := await bind_battle(screen)
	if battle == null:
		return
	for actor: Player in battle.player_units.duplicate():
		actor.take_damage(actor.hp)
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	var before: Dictionary = screen.run_state.export_data()
	suite.check(screen.run_state.run_phase == State.RunPhase.RUN_DEFEAT and screen.run_state.living_members().is_empty() and screen.run_state.completed_battles.size() == 1 and screen.run_state.party_members.all(func(member: Member) -> bool: return member.current_hp == 0 and not member.is_alive and member.battles_survived == 0), "Actual total death persists every death and reaches terminal Run Defeat")
	suite.check(not screen.skip_reward() and not screen.advance_room() and not screen.enter_battle() and screen.battle == null and screen.run_state.export_data() == before, "Run Defeat cannot open a reward or create another Battle")
	observations["defeat"] = {"phase": screen.run_state.run_phase, "completed_battles": screen.run_state.completed_battles.size(), "living_members": 0}

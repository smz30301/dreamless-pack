extends "res://tests/stage12a_reward_checks.gd"

const MemoryObservation12A = preload("res://combat/combat_action_memory.gd")
const TemporaryObservation12A = preload("res://battlefields/temporary_battlefield_object.gd")

var stable_node_counts: Dictionary = {}
var selection_counts: Dictionary = {"COMPLEMENT": 0, "BRIDGE": 0, "WILDCARD": 0, "DIVERSITY": 0, "ADD": 0, "REPLACE": 0, "SKIP": 0}


func run(test_suite: Variant) -> void:
	suite = test_suite
	observations = {"summary": {"controlled_combat_fixture": true, "balance_inference": false}}
	var before: Dictionary = suite.definitions_snapshot_12a()
	await hundred_seed_checks()
	await restart_stress_checks()
	suite.check(suite.definitions_snapshot_12a() == before, "Hundred-seed actual Run observations and thirty lifecycle restarts preserve shared definitions")
	observations.summary["selection_counts"] = selection_counts.duplicate(true)
	observations.summary["stable_owned_node_counts"] = stable_node_counts.duplicate(true)
	suite.ecosystem_observations["short_run_observation"] = observations


func observation_party() -> Array[Member]:
	return [Member.create_for_setup("RUN_DOG_1", "DOG_A", ["mark_prey", "backstab"], "anchor_stance"), Member.create_for_setup("RUN_DOG_2", "DOG_B", ["bodyguard", "battering_ram"], "anchor_stance")]


func build_observation(state: State, checkpoint: String) -> Dictionary:
	var rows: Array[Dictionary] = []
	for member: Member in state.party_members:
		var edges: Array[Dictionary] = Synergy12A.get_direct_edges(definitions(member.active_skill_ids))
		rows.append({"run_member_id": member.run_member_id, "template_id": member.template_id, "is_alive": member.is_alive, "hp": member.current_hp, "stress": member.current_stress, "active_skill_ids": member.active_skill_ids.duplicate(), "trait_id": member.trait_id, "direct_edges": edges, "direct_edge_count": edges.size()})
	return {"checkpoint": checkpoint, "members": rows}


func check_owned_nodes(screen: Controller, phase: String) -> void:
	var ui: Variant = screen.reward_ui
	var signature := "%s|phase=%d|skill_members=%d|skill_offers=%d|skill_replacements=%d|node_members=%d|node_choices=%d|route_nodes=%d" % [phase, screen.run_state.run_phase, ui.recipient_buttons.size(), ui.offer_buttons.size(), ui.replacement_buttons.size(), screen.node_ui.member_buttons.size(), screen.node_ui.choice_buttons.size(), screen.route_ui.node_buttons.size()]
	var count: int = screen.find_children("*", "", true, false).size()
	if not stable_node_counts.has(signature):
		stable_node_counts[signature] = count
	suite.check(count == int(stable_node_counts[signature]) and int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Owned UI node count stays stable and leaves zero orphan nodes: " + signature)


func assert_incoming(screen: Controller, previous_cards: Array, label: String) -> void:
	var battle: Battle = screen.battle
	var blank: Dictionary = MemoryObservation12A.new().snapshot()
	var living: Array = screen.run_state.living_members()
	suite.check(battle != null and battle.player_units.size() == living.size() and battle.battle_finished.get_connections().size() == 1 and battle.battle_finished.get_connections()[0].callable.get_object() == screen, "Each actual Battle has exactly its living entrants and one Controller result listener: " + label)
	for member: Member in screen.run_state.party_members:
		var actor: Player = battle.grid.get_node_or_null(NodePath(member.run_member_id)) as Player
		if member.is_alive:
			suite.check(actor != null and actor.hp == member.current_hp and actor.stress == member.current_stress and actor.loadout.active_skill_ids == member.active_skill_ids and actor.loadout.trait_id == member.trait_id and actor.ap == actor.max_ap and actor.statuses.entries.is_empty() and actor.skill_cooldowns.is_empty() and actor.action_memory.snapshot() == blank and not actor.trait_runtime.used and actor.trait_runtime.trigger_count == 0, "Incoming member preserves only HP, Stress and Build and resets combat runtime before forced turns: " + label + "/" + member.run_member_id)
		else:
			suite.check(actor == null and member.current_hp == 0 and battle.initiative_queue.all(func(entry: Initiative) -> bool: return String(entry.unit.name) != member.run_member_id), "A dead Run member is never resurrected in Nodes or Initiative: " + label + "/" + member.run_member_id)
	suite.check(battle.deck.total_cards == 12 and battle.deck.hand.size() == 5 and battle.deck.draw_pile.size() == 7 and battle.deck.discard_pile.is_empty() and battle.deck.validate_deck_integrity() and battle.deck._all_cards.all(func(card: RefCounted) -> bool: return not previous_cards.has(card)), "Every Battle owns a fresh default twelve-card deck with five opening cards and no stale CardInstance: " + label)
	suite.check(battle.grid.temporary_objects_created == 0 and battle.grid.objects.values().all(func(object: Node2D) -> bool: return not object is TemporaryObservation12A) and not battle._actions_revealed and battle.movement_range.is_empty() and battle.attack_targets.is_empty() and battle.grid.cells.values().all(func(cell: Node2D) -> bool: return not cell.get("reachable") and not cell.get("attackable")), "No barrier, revealed action state or automatic green range crosses Battle boundaries: " + label)
	var before: Dictionary = screen.run_state.export_data()
	suite.check(not screen.prepare_run(999, observation_party()) and not screen.start_run(999, observation_party()) and screen.run_state.export_data() == before, "An active Battle rejects another prepare/start without replacing its Run: " + label)


func small_actual_effects(battle: Battle) -> Dictionary:
	var actor: Player = battle.player_units[0]
	var enemy: Node2D = battle.enemy_units[0]
	var damage: Resource = Effect12A.make(Effect12A.Type.DAMAGE, 1)
	var pressure: Resource = Effect12A.make(Effect12A.Type.ADD_STRESS, 2)
	var dealt: Dictionary = battle.effects.resolve(actor, enemy, [damage], enemy.hex_coordinate, "ATTACK", Resolver12A.action_context(actor, "ATTACK"))
	var taken: Dictionary = battle.effects.resolve(enemy, actor, [damage], actor.hex_coordinate, "ENEMY", Resolver12A.action_context(enemy, "ENEMY"))
	var mental: Dictionary = battle.effects.resolve(enemy, actor, [pressure], actor.hex_coordinate, "ENEMY", Resolver12A.action_context(enemy, "ENEMY"))
	suite.check(int(dealt.damage) == 1 and int(taken.damage) == 1 and int(mental.stress) == 2, "Controlled attrition uses the real resolver for one damage dealt, one damage taken and two Stress")
	return {"damage_dealt": dealt.damage, "damage_taken": taken.damage, "stress_received": mental.stress, "panics": mental.panic_trigger_count, "hp_after": actor.hp, "stress_after": actor.stress}


func dirty_runtime(battle: Battle) -> Node2D:
	var actor: Player = battle.player_units[0]
	battle.handle_hex_click(actor.hex_coordinate)
	actor.ap = 0
	actor.statuses.apply("guard", "observation_fixture")
	actor.statuses.apply("rooted", "observation_fixture")
	actor.skill_cooldowns[actor.loadout.active_skill_ids[0]] = 3
	actor.action_memory.record_active_move(2)
	actor.action_memory.record_card()
	actor.action_memory.record_active_skill(2)
	actor.action_memory.record_forced_move("observation_fixture")
	actor.trait_runtime.used = true
	actor.trait_runtime.trigger_count = 2
	battle.deck.discard_card(battle.deck.hand[0])
	for coordinate: Vector2i in battle.grid.cells:
		if not battle.grid.is_blocked(coordinate) and not battle.grid.is_hazard(coordinate):
			return battle.grid.add_temporary_object(coordinate, String(actor.name), "arcane_barrier", 3, true, true, 0)
	return null


func finish_actual(screen: Controller, defeat: bool, label: String) -> Dictionary:
	var battle: Battle = screen.battle
	var barrier := dirty_runtime(battle)
	suite.check(barrier != null and battle.deck.discard_pile.size() == 1, "The outgoing Battle contains actual transient barrier and card piles to release: " + label)
	var receipts: Array[Result] = []
	battle.battle_finished.connect(func(value: RefCounted) -> void: receipts.append(value as Result))
	if defeat:
		for actor: Player in battle.player_units.duplicate():
			actor.take_damage(actor.hp)
	else:
		for enemy: Node2D in battle.enemy_units.duplicate():
			enemy.take_damage(enemy.hp)
	var completed_before: int = screen.run_state.completed_battles.size()
	suite.check(receipts.size() == 1 and screen.run_state.run_phase == State.RunPhase.BATTLE_RESULT, "Actual deaths produce exactly one normal result before deferred persistence: " + label)
	if receipts.is_empty():
		return {}
	var snapshot: Dictionary = receipts[0].export_data()
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	suite.check(not is_instance_valid(battle) and not is_instance_valid(barrier) and screen.battle == null and screen.run_state.completed_battles.size() == completed_before + 1 and screen.run_state.completed_battles.back() == snapshot and Result.is_plain(snapshot), "Old Battle and barrier are freed after one independent plain result commit: " + label)
	check_owned_nodes(screen, "released")
	return snapshot


func choose_observed_reward(screen: Controller, seed_value: int, room: int) -> Dictionary:
	var state_before: Dictionary = screen.run_state.export_data()
	suite.check(not screen.prepare_run(777, observation_party()) and not screen.start_run(777, observation_party()) and screen.run_state.export_data() == state_before, "Reward phase rejects replacing the current Run through prepare/start")
	suite.check(screen.select_reward_member("RUN_DOG_1"), "Fixed reward policy manually selects the living initial member")
	var plan: Dictionary = screen.reward_model.get_offer("RUN_DOG_1")
	var before: Dictionary = screen.run_state.party_members[0].export_data()
	var requested: String = ["COMPLEMENT", "BRIDGE", "WILDCARD"][(seed_value + room) % 3]
	var chosen: Dictionary = {}
	for slot: Dictionary in plan.slots:
		if slot.selected_role == requested:
			chosen = slot
			break
	if chosen.is_empty() and not plan.slots.is_empty():
		chosen = plan.slots[0]
	if (room == 2 and seed_value % 2 == 0) or (room == 1 and seed_value % 7 == 0) or chosen.is_empty():
		suite.check(screen.skip_reward(), "Fixed observation policy resolves an explicit manual Skip")
	else:
		var selection: int = screen.choose_reward_skill(chosen.skill_id)
		if selection == Reward12A.SelectionResult.NEEDS_REPLACEMENT:
			suite.check(screen.confirm_reward_replacement((seed_value + room) % 3), "Fixed observation policy explicitly confirms a full-slot replacement")
		else:
			suite.check(selection == Reward12A.SelectionResult.ADDED, "Fixed observation policy explicitly adds a skill into the empty slot")
		suite.check(screen.reward_model.last_change.selected_role == chosen.selected_role, "Selected reward role remains the actual cached planner role")
	var change: Dictionary = screen.reward_model.last_change.duplicate(true)
	suite.check(screen.reward_model.resolved and screen.run_state.selected_rewards.back() == change and screen.run_state.party_members[0].current_hp == before.current_hp and screen.run_state.party_members[0].current_stress == before.current_stress and Result.is_plain(change), "Manual reward records one plain change without healing or resetting Stress")
	selection_counts[change.type] = int(selection_counts.get(change.type, 0)) + 1
	if not String(change.selected_role).is_empty():
		selection_counts[change.selected_role] = int(selection_counts.get(change.selected_role, 0)) + 1
	return {"requested_policy_role": requested, "offer": plan, "change": change}


func fallback_pool() -> Array:
	var build: Array = definitions(["mark_prey", "backstab"])
	var pool: Array = []
	for skill: Skill12A in Catalog12A.SKILLS.values():
		if not ["mark_prey", "backstab"].has(skill.id) and not Synergy12A.is_complement(skill, build) and not Synergy12A.is_bridge(skill, build):
			pool.append(skill)
	return pool


func hundred_seed_checks() -> void:
	var rows: Array[Dictionary] = []
	var started: int = 0
	var transitions: int = 0
	var victories: int = 0
	var defeats: int = 0
	var single_battles: int = 0
	var restricted_pool: Array = fallback_pool()
	suite.check(restricted_pool.size() >= 3, "A formal metadata-filtered injected pool supports explicit fallback observations")
	for seed_value: int in 100:
		var screen := await fresh()
		suite.check(screen.set_reward_offer_mode(preload("res://run/reward_offer_mode.gd").Mode.SMART_SYNERGY), "Legacy synergy observation explicitly enables SMART_SYNERGY: " + str(seed_value))
		var fallback_fixture: bool = seed_value % 25 == 24
		if fallback_fixture:
			suite.check(screen.set_reward_candidate_pool(restricted_pool), "Controlled fallback seed injects only the externally supplied formal candidates")
		suite.check(start_battle_fixture(screen, seed_value, observation_party()), "Actual observation Run starts from its formal two-member build: " + str(seed_value))
		var checkpoints: Array[Dictionary] = [build_observation(screen.run_state, "initial")]
		var rooms: Array[Dictionary] = []
		var rewards: Array[Dictionary] = []
		var previous_cards: Array = []
		for room: int in 4:
			var label := "seed %d room %d" % [seed_value, room + 1]
			var battle: Battle = screen.battle
			if battle == null:
				suite.check(false, "Observation fixture has an actual Battle: " + label)
				break
			battle.enemy_turn_delay = 60.0
			assert_incoming(screen, previous_cards, label)
			var incoming_party: Array[Dictionary] = []
			for member: Member in screen.run_state.party_members: incoming_party.append(member.export_data())
			previous_cards = battle.deck._all_cards.duplicate()
			started += 1
			if battle.player_units.size() == 1:
				single_battles += 1
			await bind_battle(screen)
			var effects: Dictionary = small_actual_effects(battle)
			if seed_value % 10 == 0 and room == 0:
				battle.player_units[1].take_damage(battle.player_units[1].hp)
			var should_defeat: bool = seed_value % 10 == 1 and room == 2
			var snapshot: Dictionary = await finish_actual(screen, should_defeat, label)
			rooms.append({"room_index": room, "incoming_party": incoming_party, "incoming_single_survivor": snapshot.party_states.size() == 1, "actual_effects": effects, "result": snapshot, "orphan_nodes_after_release": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))})
			if should_defeat:
				defeats += 1
				suite.check(screen.run_state.run_phase == State.RunPhase.RUN_DEFEAT and screen.run_state.current_room_index == 2 and screen.run_state.completed_battles.size() == 3 and screen.run_state.living_members().is_empty(), "Selected controlled observation seeds finish by actual total death in room three")
				break
			if room == 3:
				victories += 1
				suite.check(screen.run_state.run_phase == State.RunPhase.RUN_VICTORY and screen.run_state.completed_battles.size() == 4 and screen.run_state.selected_rewards.size() == 3 and not screen.reward_ui.visible, "Controlled four-room completion has exactly three manual rewards and no final reward")
				break
			var reward: Dictionary = await choose_observed_reward(screen, seed_value, room)
			rewards.append(reward)
			checkpoints.append(build_observation(screen.run_state, "after_reward_%d" % (room + 1)))
			suite.check(advance_battle_fixture(screen), "An explicitly resolved observation reward advances through the real Controller")
			transitions += 1
		var terminal_before: Dictionary = screen.run_state.export_data()
		suite.check(not screen.prepare_run(888, observation_party()) and not screen.start_run(888, observation_party()) and screen.run_state.export_data() == terminal_before, "A terminal observation Run rejects silent prepare/start replacement")
		var summary: Dictionary = screen.summary_data()
		rows.append({"seed": seed_value, "fixture": "CONTROLLED_COMBAT", "fallback_pool_fixture": fallback_fixture, "phase": screen.run_state.run_phase, "route": route_topology(screen.run_state), "rooms": rooms, "rewards": rewards, "build_checkpoints": checkpoints, "offer_history": screen.reward_model.offer_history.duplicate(true), "summary": summary})
		suite.check(Result.is_plain(rows.back()) and int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Observation record remains plain and the released terminal Run leaves zero orphans: " + str(seed_value))
	suite.check(rows.size() == 100 and started == 390 and transitions == 290 and victories == 90 and defeats == 10 and single_battles == 30, "One hundred actual seeds execute 390 Battles, 290 explicit transitions, ninety completions, ten controlled defeats and thirty single-survivor Battles")
	suite.check(selection_counts.COMPLEMENT > 0 and selection_counts.BRIDGE > 0 and selection_counts.WILDCARD > 0 and selection_counts.DIVERSITY > 0 and selection_counts.ADD > 0 and selection_counts.REPLACE > 0 and selection_counts.SKIP > 0, "Fixed observation policy covers actual Complement, Bridge, Wildcard, fallback, Add, Replace and Skip outcomes")
	observations["runs"] = rows
	observations.summary.merge({"seeds": rows.size(), "battles_started": started, "next_room_transitions": transitions, "run_victories": victories, "run_defeats": defeats, "single_survivor_battles": single_battles})


func terminal_stress_fixture(screen: Controller, outcome: int) -> void:
	await bind_battle(screen)
	if outcome == 0:
		var battle: Battle = screen.battle
		small_actual_effects(battle)
		suite.check(screen.request_abandon() and screen.confirm_abandon(), "Lifecycle stress confirms a requested actual Battle abandonment")
		suite.battle = null
		await suite.process_frame
		await suite.process_frame
	elif outcome == 1:
		await finish_actual(screen, true, "lifecycle defeat")
	else:
		for room: int in 4:
			if room > 0:
				await bind_battle(screen)
			small_actual_effects(screen.battle)
			await finish_actual(screen, false, "lifecycle finish room " + str(room + 1))
			if room < 3:
				suite.check(screen.skip_reward() and advance_battle_fixture(screen), "Lifecycle completion manually skips and advances each nonfinal reward")


func restart_stress_checks() -> void:
	var rows: Array[Dictionary] = []
	for index: int in 30:
		var screen := await fresh()
		var seed_value: int = 200 + index
		suite.check(start_battle_fixture(screen, seed_value, observation_party()), "Lifecycle stress starts its actual initial Battle: " + str(index))
		var initial: Array = screen.starting_party.duplicate(true)
		await terminal_stress_fixture(screen, index % 3)
		var old_state: State = screen.run_state
		var route: Dictionary = route_topology(old_state)
		var terminal_phase: int = old_state.run_phase
		suite.check(terminal_phase == [State.RunPhase.ABANDONED, State.RunPhase.RUN_DEFEAT, State.RunPhase.RUN_VICTORY][index % 3] and screen.result_ui.visible and screen.battle == null, "Lifecycle stress reaches its intended real terminal outcome: " + str(index))
		suite.check(screen.restart_same_seed() and screen.run_state != old_state and screen.run_state.run_phase == State.RunPhase.SETUP and screen.run_state.run_seed == seed_value and route_topology(screen.run_state) == route and screen.run_state.completed_battles.is_empty() and screen.run_state.selected_rewards.is_empty() and int(screen.run_state.run_diagnostics.get("battles_started", 0)) == 0 and screen.started_entries.is_empty() and screen.reward_model.offers_cache.is_empty() and screen.reward_model.offer_history.is_empty() and screen.last_battle_result.is_empty() and screen.abandoned_battle_snapshot.is_empty(), "Same-seed lifecycle restart creates fresh state and clears results, diagnostics, started entries and reward caches: " + str(index))
		for member_index: int in 2:
			var member: Member = screen.run_state.party_members[member_index]
			suite.check(member != old_state.party_members[member_index] and member.active_skill_ids == initial[member_index].active_skill_ids and member.active_skill_ids[2].is_empty() and member.is_alive and member.current_hp == Normal.get_character(member.template_id).stats.max_hp and member.current_stress == 0 and member.battles_survived == 0 and member.skills_acquired == 0 and member.skills_replaced == 0 and member.skills_skipped == 0 and member.damage_taken_total == 0 and member.stress_received_total == 0, "Lifecycle restart restores an independent initial member without dead, HP, Stress or Build carry-over: " + str(index) + "/" + member.run_member_id)
		suite.check(start_battle_fixture(screen, seed_value, screen.setup_ui.get_members()), "Fresh lifecycle Setup can actually start again: " + str(index))
		var restarted: Battle = screen.battle
		assert_incoming(screen, [], "lifecycle restart " + str(index))
		suite.check(restarted.encounter_data.encounter_id == route.nodes[route.layers[0][0]].payload_id and restarted.battle_finished.get_connections().size() == 1 and screen.started_entries.size() == 1, "Restarted Battle uses the same first encounter and one new listener and started record: " + str(index))
		suite.check(screen.request_abandon() and screen.confirm_abandon(), "Lifecycle stress disposes the restarted Battle through the production confirmation path")
		suite.battle = null
		await suite.process_frame
		await suite.process_frame
		suite.check(not is_instance_valid(restarted), "Restarted Battle Node is released completely: " + str(index))
		check_owned_nodes(screen, "lifecycle released")
		rows.append({"cycle": index, "seed": seed_value, "terminal_phase_before_restart": terminal_phase, "fresh_state": true, "same_first_encounter": route.nodes[route.layers[0][0]].payload_id, "orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))})
	suite.check(rows.size() == 30 and rows.all(func(row: Dictionary) -> bool: return row.orphan_nodes == 0), "Thirty production same-seed restarts and real restarted Battles complete without orphan Nodes")
	observations["lifecycle"] = rows
	observations.summary["same_seed_restarts"] = rows.size()

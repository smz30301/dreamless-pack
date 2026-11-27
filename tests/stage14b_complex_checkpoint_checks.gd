extends "res://tests/stage14b_battle_restore_checks.gd"

const ForceTurn = preload("res://tests/stage12a_result_checks.gd")


func _run() -> void:
	var state: RefCounted = Fixture.make_state(4242)
	var ids: Array[String] = ["arcane_barrier", "brace"]
	state.party_members[0] = state.Member.create_for_setup("RUN_DOG_1", "DOG_A", ids, "steady_nerves")
	check(state.select_route_node(state.route_graph.layers[0][0]), "Complex fixture enters original encounter")
	var prepared := Adapter.prepare(Setup.from_state(state))
	check(prepared.error.is_empty(), "Complex fixture prepares original skill and Trait resources")
	var original: Node = prepared.battle
	original.animation_settings.skip_animations = true
	original.enemy_turn_delay = 0.001
	root.add_child(original)
	state.run_phase = state.RunPhase.IN_BATTLE
	await _stable(original)
	var actor: Node = original.player_units[0]
	ForceTurn.new().force_turn(original, actor)
	await _stable(original)
	var skill: Resource = Skills.get_skill("arcane_barrier")
	var targets: Array = original.get_valid_skill_targets(skill)
	check(not targets.is_empty(), "Formal barrier skill has legal targets")
	original.select_skill(skill)
	check(original.play_selected_skill(targets[0]), "Actual skill creates temporary object and consumes AP/CD")
	await _stable(original)
	actor.add_stress(4, "CHECKPOINT_FIXTURE")
	actor.add_stress(6, "CHECKPOINT_FIXTURE")
	check(actor.trait_runtime.used and actor.statuses.has("panicked"), "Real Stress API consumes Trait and applies Panic")
	var departed: Node = original.player_units[1]
	departed.take_damage(departed.hp)
	original._resolve_battlefield_change()
	await _stable(original)
	check(original.player_units.size() == 1 and not original.grid.is_occupied(departed.hex_coordinate), "Dead player removed from occupancy before checkpoint")
	var snapshot := BattleSnapshot.capture(original)
	var error := BattleValidator.validate(snapshot, state)
	check(error.is_empty(), "Complex runtime validates: " + error)
	if not error.is_empty(): original.shutdown(); original.free(); _finish(); return
	var restored: Node = Restore.prepare_unchecked(snapshot)
	restored.animation_settings.skip_animations = true
	restored.enemy_turn_delay = 0.001
	root.add_child(restored)
	await process_frame
	check(BattleSnapshot.capture(restored) == snapshot, "AP/CD, Panic, Trait usage, dead player and barrier survive restoration")
	for coordinate: Vector2i in original.grid.objects:
		check(original.grid.objects[coordinate].name == restored.grid.objects[coordinate].name, "Crates and barriers retain stable event identities")
	var restored_actor: Node = restored.player_units[0]
	check(restored_actor.skill_cooldowns.arcane_barrier == actor.skill_cooldowns.arcane_barrier and restored_actor.action_memory.used_active_skill_this_turn, "Actual spent skill retains cooldown and action memory")
	check(restored_actor.add_stress(1, "AFTER_RESTORE") == actor.add_stress(1, "AFTER_RESTORE"), "Next Stress application has identical Trait/Panic behavior")
	ForceTurn.new().force_turn(original, actor)
	ForceTurn.new().force_turn(restored, restored_actor)
	await _stable(original)
	await _stable(restored)
	check(original.grid.temporary_objects_expired == 1 and restored.grid.temporary_objects_expired == 1, "Barrier expires exactly once at owner next turn in both scenes")
	var expected := BattleSnapshot.capture(original)
	var actual := BattleSnapshot.capture(restored)
	check(expected == actual, "Following turn matches original after restore, including RNG and diagnostics")
	if expected != actual:
		for key: String in expected:
			if actual.get(key) != expected[key]: print("COMPLEX_DIFFERENCE ", key, " BEFORE=", expected[key], " AFTER=", actual.get(key))
	original.shutdown(); original.free(); restored.shutdown(); restored.free()
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Complex checkpoint releases all nodes")
	_finish()

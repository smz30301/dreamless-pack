extends "res://tests/stage14b_mental_checks.gd"


func _run() -> void:
	for iteration: int in 100:
		sandbox = report_path.get_base_dir().path_join("fixture-%03d" % iteration)
		DirAccess.make_dir_recursive_absolute(sandbox)
		screen = _fresh()
		check(screen.start_run(4242, screen.setup_ui.get_members()), "Start isolated flee lifecycle")
		var count: int = 4 if iteration % 2 == 0 else 2
		# Controlled roster fixture, separate from recruitment coverage.
		for index: int in range(2, count):
			screen.run_state.party_members.append(Fixture.State.Member.create_for_setup("RUN_DOG_%d" % (index + 1), "DOG_A", ["mark_prey", "rescue_step"]))
		check(screen.select_route_node(screen.run_state.route_graph.layers[0][0]), "Real battle deploys controlled two/four-member roster")
		var engine: Node = screen.battle
		engine.enemy_turn_delay = 60.0
		ForceTurn.new().force_turn(engine, engine.player_units[0])
		await _stable(engine)
		var first: Node = engine.player_units[0]
		first.add_stress(6)
		await _stable(engine)
		check(engine.player_units.size() == count - 1 and screen.run_state.living_members().size() == count - 1, "Four-to-three and two-to-one flee preserves remaining legal team")
		check(engine._run_diagnostics.events.all(func(event: Dictionary) -> bool: return event.get("kind") != "DEATH"), "Flee emits no death event or death-trigger pipeline")
		check(engine._run_diagnostics.events.filter(func(event: Dictionary) -> bool: return event.get("kind") == "FLED").size() == 1, "Committed departure emits exactly one FLED event")
		check(not screen.run_state.record_flee(String(first.name), first.hp, first.stress) and screen.run_state.flee_history.size() == 1, "Repeated callback cannot commit flee twice")
		for actor: Node in engine.player_units.duplicate(): actor.add_stress(6)
		for frame: int in 500:
			await process_frame
			if screen.battle == null: break
		check(screen.battle == null and screen.run_state.run_outcome == "DEFEAT" and screen.validation_error.is_empty(), "Every final flee resolves battle rather than waiting forever")
		check(screen.run_state.flee_history.size() == count and screen.run_state.death_history.is_empty(), "Every departure has one FLED record and zero false deaths")
		check(not screen._summary_pending and screen.run_store.inspect().get("status") == "CLOSED", "Flee terminal journal and archive complete")
		var history: Dictionary = screen.ownership.state_data().character_history
		check(history.DOG_A.get("fled", 0) == count - 1 and history.DOG_B.get("fled", 0) == 1 and history.DOG_A.deaths == 0, "Repeated lifecycle archives exact template-level flee counts")
		var permanent: Dictionary = screen.meta.state_data()
		screen._show_summary()
		check(screen.meta.state_data() == permanent, "Duplicate terminal view cannot archive flee twice")
		screen.shutdown(); screen.free(); screen = null
		await process_frame
		check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Every flee lifecycle releases all scene nodes")
		if not failures.is_empty(): break
	_finish()

extends "res://tests/stage14b_full_campaign_restore_checks.gd"

const Mental = preload("res://combat/mental_state_model.gd")
const Stress = preload("res://combat/stress_state.gd")
const Status = preload("res://combat/status_state.gd")
const Unit = preload("res://scripts/test_unit.gd")


func _run() -> void:
	for iteration: int in 100:
		var legacy := Stress.new()
		var legacy_status := Status.new()
		check(legacy.add(6, legacy_status).panic and legacy.stress == 3, "Legacy Stress reset and panic remain unchanged")
		var stress := Stress.new()
		stress.deep_survival = true
		var status := Status.new()
		check(stress.preview_add(3, false).after == 3 and stress.stress == 0, "Mental preview is pure and deterministic")
		stress.add(3, status)
		check(Mental.state(stress.stress) == "SHAKEN" and Mental.movement(2, stress.stress) == 1, "Stress three has bounded movement consequence")
		stress.add(2, status)
		check(Mental.state(stress.stress) == "PANICKED" and status.has("panicked"), "Stress five uses original panic status")
		var result := stress.add(1, status)
		check(result.breakdown and stress.stress == 6, "Stress six exposes deterministic breakdown without exceeding cap")
		stress.remove(6)
		check(Mental.state(stress.stress) == "STABLE", "Same Stress removal model restores stability")
	var protected := Unit.new()
	protected.character_data = Fixture.State.NormalCatalog.get_character("DOG_A")
	protected.mental_rules_enabled = true
	protected.loadout.trait_id = "steady_nerves"
	var protection: Dictionary = protected.add_stress(6)
	check(protection.trait_triggered and protected.stress == 5 and not protection.get("breakdown", false), "Existing stress-reduction Trait can prevent breakdown")
	protected.remove_stress(5)
	check(protected.stress == 0 and protected.statuses.has("panicked"), "Calming lowers Stress while preserving original pending panic status")
	check(protected.refresh_ap() == 1 and protected.statuses.end_turn().has("panicked"), "Original panic is consumed and expires through own turn rules")
	protected.free()
	await _flee_campaign()
	if DisplayServer.get_name() != "headless": await _four_member_layout()
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Mental and flee lifecycle has no orphan nodes")
	_finish()


func _flee_campaign() -> void:
	sandbox = report_path.get_base_dir().path_join("flee-campaign")
	DirAccess.make_dir_recursive_absolute(sandbox)
	screen = _fresh()
	check(screen.start_run(4242, screen.setup_ui.get_members()), "Start formal Campaign with deep mental rules")
	check(screen.select_route_node(screen.run_state.route_graph.layers[0][0]), "Enter actual Battle for flee lifecycle")
	var engine: Node = screen.battle
	engine.enemy_turn_delay = 60.0
	ForceTurn.new().force_turn(engine, engine.player_units[0])
	await _stable(engine)
	var actor: Node = engine.player_units[0]
	check(actor.mental_rules_enabled, "New formal Battle receives mental rule version")
	actor.add_stress(3)
	await _settle()
	engine.handle_hex_click(actor.hex_coordinate)
	check(engine.movement_range == engine.grid.get_movement_range(actor.hex_coordinate, 1), "Actual shaken movement targets use mental allowance")
	if DisplayServer.get_name() != "headless": await _capture_ui("mental-shaken", [])
	actor.remove_stress(3)
	await _settle()
	engine.handle_hex_click(actor.hex_coordinate)
	check(engine.movement_range == engine.grid.get_movement_range(actor.hex_coordinate, actor.move_range_per_ap), "Calming restores original movement through same business API")
	actor.add_stress(5)
	await _settle()
	if DisplayServer.get_name() != "headless": await _capture_ui("mental-panicked", [])
	check(actor.refresh_ap() == 1 and actor.ap == actor.max_ap - 1, "Original panic AP consumption applies in deep rules")
	actor.remove_stress(5)
	await _settle()
	var id: String = String(actor.name)
	var coordinate: Vector2i = actor.hex_coordinate
	var hp: int = actor.hp
	actor.add_stress(6)
	await _stable(engine)
	await _settle()
	var departed: RefCounted = screen.run_state.party_members[0]
	check(actor.fled and actor.hp == hp and not actor.visible and not engine.grid.cells[coordinate].occupied, "Flee retains HP while removing actor and occupancy")
	check(engine.initiative_queue.all(func(entry: RefCounted) -> bool: return entry.unit != actor), "Flee removes actor from initiative queue")
	check(departed.departure_reason == "FLED" and departed.is_alive and not departed.is_active and screen.run_state.flee_history.size() == 1 and screen.run_state.death_history.is_empty(), "Run immediately distinguishes FLED from death and dismissal")
	check(engine.enemy_units.all(func(enemy: Node) -> bool: return enemy.intent == null or enemy.intent.target_unit != actor), "Enemy planning no longer targets fled member")
	check(screen.run_state.living_members().size() == 1 and screen.run_state.has_recruit_capacity(), "Flee frees deployment and recruitment capacity")
	if DisplayServer.get_name() != "headless": await _capture_ui("mental-fled", [])
	check(await _checkpoint(), "Committed flee survives full scene teardown and storage restore")
	engine = screen.battle
	actor = engine.grid.get_node(NodePath(id))
	check(actor.fled and not actor.visible and screen.run_state.party_members[0].departure_reason == "FLED", "Restoration cannot rejoin previously fled member")
	var remaining: Node = engine.player_units[0]
	ForceTurn.new().force_turn(engine, remaining)
	remaining.add_stress(6)
	for frame: int in 500:
		await process_frame
		if screen.battle == null: break
	check(screen.battle == null and screen.run_state.run_outcome == "DEFEAT" and screen.validation_error.is_empty(), "Last member fleeing terminates Battle with legitimate defeat")
	check(screen.run_state.death_history.is_empty() and screen.run_state.flee_history.size() == 2, "All-fled defeat does not create false deaths")
	check(not screen._summary_pending and screen.run_store.inspect().get("status") == "CLOSED", "All-fled terminal checkpoint and permanent ledgers finalize")
	var history: Dictionary = screen.ownership.state_data().character_history
	check(history.DOG_A.get("fled", 0) == 1 and history.DOG_B.get("fled", 0) == 1 and history.DOG_A.deaths == 0 and history.DOG_A.dismissed == 0, "Kennel history distinguishes fled from death and dismissal")
	if DisplayServer.get_name() != "headless": await _capture_ui("mental-all-fled-summary", [])
	var permanent: Dictionary = screen.meta.state_data()
	screen._show_summary()
	check(screen.meta.state_data() == permanent, "Repeated all-fled Summary does not duplicate archives")
	screen.shutdown(); screen.free(); screen = null


func _four_member_layout() -> void:
	sandbox = report_path.get_base_dir().path_join("four-member-ui")
	DirAccess.make_dir_recursive_absolute(sandbox)
	screen = _fresh()
	check(screen.start_run(4242, screen.setup_ui.get_members()), "Controlled four-member mental UI fixture starts")
	for index: int in [3, 4]: screen.run_state.party_members.append(Fixture.State.Member.create_for_setup("RUN_DOG_%d" % index, "DOG_A", ["mark_prey", "rescue_step"]))
	check(screen.select_route_node(screen.run_state.route_graph.layers[0][0]), "Formal battle deploys controlled four-member roster")
	ForceTurn.new().force_turn(screen.battle, screen.battle.player_units[0])
	await _stable(screen.battle)
	screen.battle.player_units[0].add_stress(5)
	await _settle()
	await _capture_ui("mental-four-member", [])
	screen.shutdown(); screen.free(); screen = null

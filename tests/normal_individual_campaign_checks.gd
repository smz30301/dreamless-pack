extends "res://tests/stage14b_full_campaign_restore_checks.gd"

const RunStore = preload("res://run/run_save_service.gd")
var independent_fixtures: Array[Dictionary] = []


func _run() -> void:
	sandbox = report_path.get_base_dir().path_join("preflight")
	DirAccess.make_dir_recursive_absolute(sandbox)
	screen = _fresh()
	await _settle()
	if not screen.start_run(42, screen.setup_ui.get_members()):
		check(false, "Formal individual entry preflight: " + screen.validation_error + " | " + screen.setup_ui.error_label.text + " | " + screen.save_error)
		_finish_full()
		return
	check(screen.run_state != null and screen.run_state.uses_individuals(), "Formal preflight starts actual permanent individuals")
	screen.shutdown(); screen.free(); screen = null
	await process_frame
	await super._run()


func _checkpoint() -> bool:
	var restored: bool = await super._checkpoint()
	if not restored: return false
	var state: RefCounted = screen.run_state
	check(state.uses_individuals() and screen.meta.state_data().meta_version == 2, "Full Campaign uses formal Meta2 permanent individuals")
	var snapshot: Dictionary = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle) if is_instance_valid(screen.battle) else {})
	var directory: String = report_path.get_base_dir().path_join("independent-fixtures").path_join("point-%03d" % restored_points)
	DirAccess.make_dir_recursive_absolute(directory)
	check(DirAccess.copy_absolute(screen.meta_save_path, directory.path_join("meta.json")) == OK, "Archive exact Meta bytes for independent process restoration")
	var store := RunStore.new(directory.path_join("run"))
	check(store.save_snapshot(snapshot), "Archive valid independent-process Campaign checkpoint: " + store.error_message)
	var phase: int = int(snapshot.battle.get("boss", {}).get("phase", {}).get("current_phase", 0))
	var dogs: Array = []
	for member: RefCounted in state.party_members: dogs.append({"run_member_id": member.run_member_id, "persistent_dog_id": member.persistent_dog_id, "base_stats": member.stats_snapshot.duplicate(true), "reveal_mask": member.persistent_dog_snapshot.reveal_mask})
	independent_fixtures.append({"fixture": directory, "point": restored_points, "chapter": state.campaign.current_chapter, "boss_phase": phase, "run_phase": state.run_phase, "battle": not snapshot.battle.is_empty(), "dogs": dogs})
	_write_index()
	return true


func _managed_battle(helper: RefCounted) -> void:
	var engine: Node = screen.battle
	await _calm_party(engine)
	if engine.boss_runtime != null:
		var actor: Node = engine.boss_runtime.carrier()
		check(await helper.combat.place_player(self, engine, actor, 2), "Individual Campaign mechanism has a controlled legal target")
		if engine.boss_runtime.config.kind == "BOSS" and engine.boss_runtime.config.chapter_index == 2:
			check(await helper.combat.place_for_ability(self, engine, actor, "hook"), "Individual Campaign spatial Boss keeps original pull legality")
		await helper.combat.act(self, engine)
		if engine.boss_runtime.config.kind == "BOSS":
			await _calm_party(engine)
			ForceTurn.new().force_turn(engine, engine.player_units[0])
			await _stable(engine)
			if not await _checkpoint(): return
			engine = screen.battle
			actor = engine.boss_runtime.carrier()
			engine.enemy_turn_delay = 60.0
			var hits: int = 0
			while actor.is_alive() and engine.boss_runtime.phase.current_phase == 1 and hits < 20:
				if not await helper.combat.hit(self, engine, actor): break
				hits += 1
			check(actor.is_alive() and engine.boss_runtime.phase.current_phase == 2, "Individual live Boss reaches second phase through actual skill damage")
			await _calm_party(engine)
			ForceTurn.new().force_turn(engine, engine.player_units[0])
			await _stable(engine)
			if not await _checkpoint(): return
			engine = screen.battle
			engine.enemy_turn_delay = 60.0
			await helper.combat.act(self, engine)
	await helper.defeat(self, engine)
	await wait13b(func() -> bool: return screen.battle == null, "Individual battle drains before Campaign transition")
	check(screen.validation_error.is_empty(), "Individual Campaign accepts actual Battle result")
	if screen.run_state.run_phase == screen.run_state.RunPhase.SKILL_REWARD:
		check(screen.skip_reward() and screen.advance_room(), "Individual skill reward resolves through original workflow")


func _write_index() -> void:
	var file := FileAccess.open(report_path.get_base_dir().path_join("independent-fixtures.json"), FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(independent_fixtures, "\t")); file.close()


func _finish_full() -> void:
	_write_index()
	super._finish_full()

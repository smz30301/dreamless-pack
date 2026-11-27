extends "res://tests/stage14b_battle_restore_checks.gd"

const Progression = preload("res://run/chapter_progression_service.gd")
var battle_count: int = 0
var boss_count: int = 0
var chapter_count: int = 0


func _run() -> void:
	for index: int in 100:
		var state: RefCounted = Fixture.make_state(index)
		for chapter: int in [1, 2, 3]:
			Fixture.clear_data_fixture(state)
			check(Progression.complete_chapter(state), "Controlled data fixture commits chapter %d/%d" % [index, chapter])
			var data: Dictionary = Snapshot.capture_run(state)
			check(Validator.validate_run(data).is_empty(), "Completed chapter save contract validates")
			state = Snapshot.restore_run_unchecked(data)
			check(Snapshot.capture_run(state) == data, "Chapter boundary survives reconstruction without regeneration")
			chapter_count += 1
			if chapter < 3: check(Progression.continue_chapter(state), "Restored chapter continues through original progression service")
	for index: int in 200:
		var boss_sample: bool = index >= 100
		var state: RefCounted = Fixture.make_state(index)
		if boss_sample:
			var chapter: int = 1 + index % 4
			state.campaign.current_chapter = chapter
			state.route_graph = state.campaign.generate_chapter(chapter).graph
			# Controlled encounter fixture; not recorded as a naturally completed Campaign.
			state.route_graph.current_node_id = state.route_graph.layers.back()[0]
			state.run_phase = state.RunPhase.ENTERING_BATTLE
		else: check(state.select_route_node(state.route_graph.layers[0][index % 3]), "Normal checkpoint enters actual route node")
		var prepared := Adapter.prepare(Setup.from_state(state))
		check(prepared.error.is_empty() and prepared.battle != null, "Pressure fixture builds real Battle")
		if prepared.battle == null: continue
		var original: Node = prepared.battle
		original.animation_settings.skip_animations = true
		original.enemy_turn_delay = 0.001
		root.add_child(original)
		state.run_phase = state.RunPhase.IN_BATTLE
		await _stable(original)
		if boss_sample and index % 2 == 0:
			var carrier: Node = original.boss_runtime.carrier()
			carrier.take_damage(ceili(carrier.max_hp / 2.0))
			original.boss_runtime.refresh_phase()
			original._resolve_battlefield_change()
			await _stable(original)
		var data := BattleSnapshot.capture(original)
		var error := BattleValidator.validate(data, state)
		check(not data.is_empty() and error.is_empty(), "Checkpoint pressure validates %d: %s" % [index, error])
		if data.is_empty() or not error.is_empty(): original.shutdown(); original.free(); continue
		var restored: Node = Restore.prepare_unchecked(data)
		restored.animation_settings.skip_animations = true
		restored.enemy_turn_delay = 0.001
		root.add_child(restored)
		await process_frame
		var after := BattleSnapshot.capture(restored)
		check(after == data, "Exact real Battle restore pressure %d" % index)
		if after != data:
			for key: String in data:
				if after.get(key) != data[key]: print("PRESSURE_DIFFERENCE ", index, " ", key)
		if boss_sample:
			check(restored.boss_runtime.phase.current_phase == original.boss_runtime.phase.current_phase and restored.boss_runtime.phase.trigger_state == original.boss_runtime.phase.trigger_state, "Boss trigger identity survives reconstruction")
			boss_count += 1
		else: battle_count += 1
		original.shutdown(); original.free(); restored.shutdown(); restored.free()
		await process_frame
	check(battle_count == 100 and boss_count == 100 and chapter_count == 300, "Required restoration pressure counts completed")
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Restoration pressure has no orphan nodes")
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "normal_battle_restores": battle_count,
		"boss_restores": boss_count, "chapter_restores": chapter_count, "scope": "CONTROLLED_RESTORATION_PRESSURE", "natural_campaign_samples": 0}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(result, "\t")); file.close()
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)

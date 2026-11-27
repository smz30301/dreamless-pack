extends RefCounted

const Fixture = preload("res://tests/stage14a_combat_fixture.gd")
const Data = preload("res://tests/stage14a_campaign_data_checks.gd")
const Phase = preload("res://combat/boss_phase_controller.gd")
const Persistence = preload("res://run/run_persistence.gd")
const Result = preload("res://run/battle_result_data.gd")


func run(suite: Variant) -> void:
	for index: int in 1000:
		var phase := Phase.new({"max_phase": 2, "phase_hp_ratio": 0.5})
		suite.check(not phase.update(60, 100) and phase.update(50, 100) and not phase.update(40, 100) and not phase.update(100, 100) and not phase.update(25, 100) and phase.current_phase == 2 and phase.trigger_state.size() == 1, "Half-health phase threshold triggers once across damage/heal/repeated checks %d" % index)
		var dying := Phase.new({"max_phase": 2})
		suite.check(not dying.update(0, 100) and dying.current_phase == 1, "Lethal damage cannot trigger a post-death phase %d" % index)
	var helper := Fixture.new()
	var observations: Dictionary = {}
	var expected: Dictionary = {}
	for mode: String in ["1", "2", "4", "skip"]:
		var mode_results: Dictionary = {}
		for chapter: int in range(1, 5):
			var fixture := await helper.create(suite, chapter, Data.Room.NodeType.BOSS_BATTLE, 4.0 if mode == "skip" else float(mode), mode == "skip")
			var engine: Variant = fixture.engine
			var actor: Variant = engine.boss_runtime.carrier()
			suite.check(engine.boss_runtime.phase.current_phase == 1 and engine.boss_runtime.config.max_phase == 2, "Boss starts with the real first of two phases %d/%s" % [chapter, mode])
			suite.check(await helper.place_player(suite, engine, actor, 2), "Boss fixture has a legal visible target")
			if chapter == 2: suite.check(await helper.place_for_ability(suite, engine, actor, "hook"), "Second Boss fixture satisfies original pull path, occupancy and LOS validation")
			if mode == "1": await suite.capture("14a-boss-%d-phase1" % chapter)
			var first: Dictionary = await helper.act(suite, engine)
			suite.check(first.phase == 1 and first.effects > 0 and not first.telegraph.effect_cells.is_empty(), "Boss first phase produces real effects using the displayed target cells %d/%s" % [chapter, mode])
			if chapter == 2: suite.check(first.ability_id == "hook" and not first.telegraph.destination_cells.is_empty(), "Second Boss executes actual pull with its real landing-cell telegraph")
			var hits := 0
			while actor.is_alive() and engine.boss_runtime.phase.current_phase == 1 and hits < 20:
				if not await helper.hit(suite, engine, actor): break
				hits += 1
			suite.check(actor.is_alive() and engine.boss_runtime.phase.current_phase == 2 and engine.boss_runtime.phase.trigger_state.size() == 1, "Original legal damage crosses the Boss threshold once %d/%s" % [chapter, mode])
			if mode == "1": await suite.capture("14a-boss-%d-phase2" % chapter)
			var second: Dictionary = await helper.act(suite, engine)
			suite.check(second.phase == 2 and second.effects > first.effects and second.ability_id != first.ability_id, "Second phase executes its configured different mechanism %d/%s" % [chapter, mode])
			suite.check(second.telegraph.locked and second.telegraph.action_cost == 1 and Result.is_plain(second.telegraph) and second.telegraph.timing.contains("已锁定"), "Boss telegraph exposes committed real timing, area and original action cost")
			if mode == "1": await suite.capture("14a-boss-%d-telegraph" % chapter)
			for enemy: Node2D in engine.enemy_units.duplicate():
				if enemy == actor: continue
				var attempts := 0
				while enemy.is_alive() and attempts < 60:
					if not await helper.hit(suite, engine, enemy): break
					attempts += 1
				suite.check(actor.is_alive() and fixture.receipts.is_empty(), "Defeating adds cannot produce victory while Boss is alive")
			await helper.defeat_all(suite, engine)
			suite.check(fixture.receipts.size() == 1 and fixture.receipts[0].result_type == "VICTORY" and fixture.receipts[0].mechanic_result.defeated, "Real Boss defeat produces exactly one winning Battle result %d/%s" % [chapter, mode])
			var snapshot: Dictionary = fixture.receipts[0]
			suite.check(snapshot.mechanic_result.pending_mechanic.is_empty() and engine.boss_runtime.telegraph.is_empty() and engine.grid.is_occupied(actor.hex_coordinate) == false, "Boss death clears pending mechanics, telegraph and occupancy")
			fixture.state.run_phase = Data.State.RunPhase.BATTLE_RESULT
			var invalid: Dictionary = snapshot.duplicate(true)
			invalid.mechanic_result.defeated = false
			suite.check(not Persistence.validate_result(fixture.state, invalid).is_empty(), "Persistence rejects a forged win with a living Boss")
			suite.check(Persistence.apply_result(fixture.state, snapshot).is_empty() and fixture.state.campaign.current().boss_result.defeated, "Boss result adapter writes the completed phase facts into this chapter")
			var committed: Dictionary = fixture.state.export_data()
			suite.check(not Persistence.apply_result(fixture.state, snapshot).is_empty() and fixture.state.export_data() == committed, "Duplicate Boss result cannot grant reward or complete another chapter")
			var normalized := {"result_type": snapshot.result_type, "party_states": snapshot.party_states,
				"phase_history": snapshot.mechanic_result.phase_history, "first": first.ability_id, "second": second.ability_id,
				"defeated": snapshot.mechanic_result.defeated, "effects": snapshot.mechanic_result.effects}
			if mode == "1": expected[str(chapter)] = normalized
			else: suite.check(normalized == expected[str(chapter)], "Boss business outcomes are identical at 1x/2x/4x/Skip chapter %d mode %s" % [chapter, mode])
			mode_results[str(chapter)] = {"phase_history": snapshot.mechanic_result.phase_history, "actions": snapshot.mechanic_result.actions,
				"effect_count": snapshot.mechanic_result.effects.size(), "result_type": snapshot.result_type, "sample_kind": fixture.sample_kind}
			if mode == "1": await suite.capture("14a-boss-%d-victory" % chapter)
			await helper.release(suite, fixture)
		observations[mode] = mode_results
	suite.observations14["boss"] = {"modes": observations, "phase_guard_iterations": 1000,
		"actual_two_phase_victories": 16, "natural_play_samples": 0, "debug_clear_used": false}

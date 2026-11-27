extends RefCounted

const Fixture = preload("res://tests/stage14a_combat_fixture.gd")
const Data = preload("res://tests/stage14a_campaign_data_checks.gd")
const Persistence = preload("res://run/run_persistence.gd")


func run(suite: Variant) -> void:
	var helper := Fixture.new()
	var observations: Dictionary = {}
	for chapter: int in range(1, 5):
		var fixture := await helper.create(suite, chapter, Data.Room.NodeType.ELITE_BATTLE)
		var engine: Variant = fixture.engine
		var actor: Variant = engine.boss_runtime.carrier()
		suite.check(await helper.place_player(suite, engine, actor, 2), "Elite has a controlled legal target position")
		var action: Dictionary = await helper.act(suite, engine)
		suite.check(action.effects > 0 and not action.telegraph.is_empty(), "Elite performs actual additional mechanic effects and telegraph in chapter %d" % chapter)
		await suite.capture("14a-elite-chapter-%d" % chapter)
		await helper.defeat_all(suite, engine)
		suite.check(fixture.receipts.size() == 1 and fixture.receipts[0].result_type == "VICTORY" and fixture.receipts[0].mechanic_result.defeated, "Real Elite death and battle result occur once in chapter %d" % chapter)
		var state: Variant = fixture.state
		state.run_phase = Data.State.RunPhase.BATTLE_RESULT
		var before: Dictionary = state.supply.export_data()
		var error := Persistence.apply_result(state, fixture.receipts[0])
		suite.check(error.is_empty() and state.supply.food == before.food + 4 and state.supply.currency == before.currency + 6 and state.campaign.elite_results.size() == 1, "Elite grants base and extra Run supplies through separate receipts")
		var committed: Dictionary = state.export_data()
		suite.check(not Persistence.apply_result(state, fixture.receipts[0]).is_empty() and state.export_data() == committed, "Repeated Elite result cannot duplicate history, supplies or permanent reward")
		observations[str(chapter)] = {"action": action, "result": fixture.receipts[0].mechanic_result, "food_delta": 4, "currency_delta": 6, "sample_kind": fixture.sample_kind}
		await helper.release(suite, fixture)
	suite.observations14["elites"] = observations

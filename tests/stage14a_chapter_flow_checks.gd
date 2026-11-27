extends RefCounted

const Fixture = preload("res://tests/stage14a_campaign_fixture.gd")
const Data = preload("res://tests/stage14a_campaign_data_checks.gd")


func run(suite: Variant) -> void:
	var helper := Fixture.new()
	var runs: Dictionary = {}
	for scenario: String in ["A", "B", "C"]:
		var screen: Variant = await helper.fresh(suite, "campaign-" + scenario)
		var start := Time.get_ticks_msec()
		if scenario == "A": await suite.capture("14a-campaign-start")
		for chapter: int in range(1, 4):
			await helper.chapter(suite, screen, scenario != "A", false, scenario == "A")
			if chapter < 3: await helper.continue_next(suite, screen)
		if scenario == "A":
			suite.check(screen.run_state.run_outcome == "VICTORY" and screen.run_state.campaign.completed_chapters == [1, 2, 3] and not screen.run_state.campaign.secret_entered, "Scenario A completes exactly three standard chapters")
			await suite.capture("14a-standard-final-victory")
		else:
			suite.check(screen.run_state.run_phase == Data.State.CampaignPhase.SECRET_CHOICE and screen.run_state.campaign.secret_eligible() and screen.meta.reward(screen.meta_run_token).is_empty(), "Actual clue actions unlock a choice before final reward")
			await suite.capture("14a-hidden-choice-" + scenario)
			if scenario == "B":
				suite.check(screen.finish_campaign() and not screen.finish_campaign(), "Qualified player may decline hidden chapter and finish standard victory")
			else:
				var retained: Dictionary = screen.run_state.supply.export_data()
				suite.check(screen.enter_secret_chapter() and not screen.enter_secret_chapter() and screen.run_state.supply.export_data() == retained, "Hidden entry is optional, playable, idempotent and has no duplicate transition charge")
				await helper.chapter(suite, screen, false, false, true)
				suite.check(screen.run_state.run_outcome == "VICTORY" and screen.run_state.campaign.secret_chapter_completed and screen.run_state.campaign.completed_chapters == [1, 2, 3, 4], "Scenario C completes the actual secret Boss and hidden ending")
				await suite.capture("14a-secret-final-victory")
		runs[scenario] = helper.finish_record(suite, screen, scenario, start)
		if scenario == "C":
			await suite.capture("14a-full-run-summary")
			screen.open_meta_reward()
			await suite.capture("14a-final-research-claimed")
			screen.meta_panel.close()
	suite.observations14["runs"] = runs

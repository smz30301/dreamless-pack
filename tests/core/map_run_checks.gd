extends "res://tests/core/ecology_run_checks.gd"

var captures := OS.get_environment("DOGDUNGEON_ART_CAPTURES")
var screens_taken := {}

func run() -> void:
	open_app(true, true, true, true)
	var args := OS.get_cmdline_user_args()
	scenario = args[0] if not args.is_empty() else "normal"
	if args.size() > 1:
		run_seed = int(args[1])
	if args.size() > 2:
		strategy = args[2]
	alternate = run_seed % 2 == 0
	if scenario in ["normal", "normal_alt"]:
		await _opening()
	else:
		var pair: Array = PAIRS.get(scenario, Enhanced.get(scenario, []))
		var roster: Array = pair.map(func(key: String) -> Dictionary: return Specials.member(key))
		var initial := Adventure.create(run_seed, roster, {}, {}, true, true, true)
		check(Save.commit(initial) == OK, "隔离队伍经过正式 V1 入口")
		app._resume()
		_press("选择 门槛布" if run_seed % 3 == 0 else "选择 逐猎铜环")
	for step in 200:
		var data := _data()
		if data.is_empty() or data.run.status == "ended":
			break
		if data.run.status in ["shop", "event", "camp", "boundary", "settlement"]:
			await _capture(data.run.status)
		match data.run.status:
			"battle": await _fight(data)
			"settlement": _settle(data)
			"failed": _settlement("complete")
			_:
				if not _play_room(data):
					check(false, "无法继续 " + str(data.run.status))
					break
		await process_frame
	var end := _data()
	var final: Dictionary = end.get("run", {}).get("demo", {}).get("final", {})
	check(final.get("outcome", "") in ["victory", "defeat"] and not encounters.is_empty(), "P5 实际冒险完成终局")
	if final.get("outcome", "") == "victory":
		check(encounters.size() >= 21 and encounters.size() <= 38 and end.run.demo.bosses == ["clock_boss", "furnace_boss", "dread_boss"],
			"三章战斗和首领路线保持完整")
	if final.get("outcome", "") == "defeat":
		check(end.run.profile.failures == 1 and end.run.echoes == 0, "失败仅结算一次")
	if final.get("outcome", "") == "victory":
		await _capture("victory")
	print("P5_RUN ", JSON.stringify({"seed": run_seed, "scenario": scenario, "strategy": strategy,
		"outcome": final.get("outcome", "incomplete"), "battles": encounters, "decisions": decisions}))
	finish()


func _capture(stage: String) -> void:
	if captures.is_empty() or DisplayServer.get_name() == "headless" or screens_taken.has(stage):
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image != null and image.save_png(captures.path_join("campaign-" + stage + ".png")) == OK,
		"实机截图 " + stage)
	screens_taken[stage] = true


func _fight(data: Dictionary) -> void:
	var battle := app.battle_view.battle
	var spatial := battle.arena.spatial
	var ids := battle.player_units.map(func(dog: Unit) -> String: return battle.special.identity(dog))
	var measures: Dictionary = battle.special.state.metrics
	var saved := Save.read()
	if spatial == null:
		check(saved.error.is_empty() and saved.payload.arena.get("fixed_map", {}) == battle.arena.fixed_mechanism.snapshot(),
			"专属战场和机关状态可保存")
	else:
		check(saved.error.is_empty() and saved.payload.arena.get("spatial", {}) == spatial.state, "战场变体和地格可保存")
	await super._fight(data)
	if spatial != null:
		encounters[-1]["spatial"] = spatial.state.duplicate(true)
		encounters[-1]["goal"] = spatial.variant.goal
	else:
		encounters[-1]["goal"] = "eliminate"
	encounters[-1]["damage_taken"] = 0
	for id: String in ids:
		encounters[-1]["damage_taken"] += int(measures.get(id, {}).get("received", 0))

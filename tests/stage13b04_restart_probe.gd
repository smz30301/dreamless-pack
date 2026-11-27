extends SceneTree

const Research = preload("res://meta/meta_content_research_service.gd")
const Builds = preload("res://meta/meta_build_service.gd")
const Store = preload("res://meta/meta_store.gd")
const Scene = preload("res://scenes/build_run_test.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: Dictionary = {}
	for argument: String in OS.get_cmdline_user_args():
		var pair: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		if pair.size() == 2: args[pair[0]] = pair[1]
	var research := Research.new(Store.new(args["save-path"]))
	var builds := Builds.new(research.store)
	var passed: bool = research.open() and builds.open()
	var mode: String = args["mode"]
	var actual_battle: bool = false
	if mode == "before":
		var pending: Dictionary = research.store.state.export_data()
		pending.currency.research_points -= 12
		pending.unlocked_content.traits.append("guardian_instinct")
		pending.build_data.presets[builds.selected_id()].display_name = "未提交构筑"
		var temp := FileAccess.open(research.store.save_path + ".tmp", FileAccess.WRITE)
		temp.store_string(JSON.stringify(pending))
		temp.flush()
		temp.close()
		passed = passed and research.points() == 36 and not research.unlocked_ids("traits").has("guardian_instinct")
	elif mode == "after":
		passed = passed and research.research("traits", "guardian_instinct") and research.points() == 24
		var record: Dictionary = builds.get_preset(builds.selected_id())
		record.display_name = "重启构筑"
		record.starting_skill_loadouts[0] = ["mend", "calm_rally", ""]
		record.starting_trait_config[0] = "guardian_instinct"
		passed = passed and not builds.save_preset(record).is_empty()
	else:
		var before: Dictionary = research.store.state.export_data()
		passed = passed and not research.research("traits", "guardian_instinct") and research.store.state.export_data() == before and research.points() == 24
		var screen: Control = Scene.instantiate()
		screen.meta_save_path = args["save-path"]
		root.add_child(screen)
		await process_frame
		await process_frame
		passed = passed and screen.builds.get_preset(screen.builds.selected_id()).display_name == "重启构筑" and screen.start_run(42, screen.setup_ui.get_members()) and screen.select_route_node("L0_N1")
		await process_frame
		await process_frame
		actual_battle = screen.battle != null and screen.battle.player_units[0].loadout.active_skill_ids == ["mend", "calm_rally", ""] and screen.battle.player_units[0].loadout.trait_id == "guardian_instinct" and screen.battle.deck.total_cards == 12
		passed = passed and actual_battle
		screen.shutdown()
		screen.free()
		await process_frame
	var file := FileAccess.open(args["output"], FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed": passed, "mode": mode, "balance": research.points(), "trait_owned": research.unlocked_ids("traits").has("guardian_instinct"), "build_name": builds.get_preset(builds.selected_id()).display_name, "actual_restarted_battle": actual_battle, "pid": OS.get_process_id(), "kill_requested": mode != "replay"}))
	file.flush()
	file.close()
	if mode != "replay":
		OS.kill(OS.get_process_id())
		var unexpected := FileAccess.open(args["output"] + ".normal-exit", FileAccess.WRITE)
		unexpected.store_string("Self termination returned unexpectedly")
		unexpected.close()
		quit(1)
	else: quit(0 if passed else 1)

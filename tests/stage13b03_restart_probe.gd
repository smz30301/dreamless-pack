extends SceneTree

const Service = preload("res://meta/skill_research_service.gd")
const Store = preload("res://meta/meta_store.gd")


func _initialize() -> void:
	var args: Dictionary = {}
	for argument: String in OS.get_cmdline_user_args():
		var pair := argument.trim_prefix("--").split("=", true, 1)
		if pair.size() == 2: args[pair[0]] = pair[1]
	var service := Service.new(Store.new(args["save-path"]))
	var passed: bool = service.open()
	var mode: String = args["mode"]
	if mode == "before":
		var pending: Dictionary = service.store.state.export_data()
		pending.currency.research_points -= 12
		pending.unlocked_content.skills.append("execute")
		var temp := FileAccess.open(service.store.save_path + ".tmp", FileAccess.WRITE)
		temp.store_string(JSON.stringify(pending))
		temp.flush()
		temp.close()
		passed = passed and service.points() == 36 and not service.unlocked_ids().has("execute")
	elif mode == "after":
		passed = passed and service.research("execute") and service.points() == 24 and service.unlocked_ids().has("execute")
	else:
		var before: Dictionary = service.store.state.export_data()
		passed = passed and not service.research("execute") and service.store.state.export_data() == before and service.points() == 24
	var file := FileAccess.open(args["output"], FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed": passed, "mode": mode, "balance": service.points(), "unlocked": service.unlocked_ids(), "pid": OS.get_process_id(), "kill_requested": mode != "replay"}))
	file.flush()
	file.close()
	if mode != "replay":
		OS.kill(OS.get_process_id())
		var unexpected := FileAccess.open(args["output"] + ".normal-exit", FileAccess.WRITE)
		unexpected.store_string("Self termination returned unexpectedly")
		unexpected.close()
		quit(1)
	else: quit(0 if passed else 1)

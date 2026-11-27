extends SceneTree

const Service = preload("res://meta/meta_service.gd")


func _initialize() -> void:
	var args: Dictionary = {}
	for argument: String in OS.get_cmdline_user_args():
		var pair := argument.trim_prefix("--").split("=", true, 1)
		if pair.size() == 2: args[pair[0]] = pair[1]
	var service := Service.new(args["save-path"])
	var loaded := service.open()
	var before := service.research_points()
	var claimed := service.claim(args["token"])
	var expected: int = int(args["expected"])
	var passed: bool = loaded and service.research_points() == expected and claimed == (args.get("mode") == "claim")
	var file := FileAccess.open(args["output"], FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed": passed, "before": before, "after": service.research_points(), "claimed": claimed, "debug_assisted": service.reward(args["token"]).get("debug_assisted", false)}))
	file.close()
	quit(0 if passed else 1)

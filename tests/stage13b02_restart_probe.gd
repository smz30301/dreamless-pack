extends SceneTree

const Ownership = preload("res://meta/character_ownership_manager.gd")
const Store = preload("res://meta/meta_store.gd")


func _initialize() -> void:
	var args: Dictionary = {}
	for argument: String in OS.get_cmdline_user_args():
		var pair := argument.trim_prefix("--").split("=", true, 1)
		if pair.size() == 2: args[pair[0]] = pair[1]
	var manager := Ownership.new(Store.new(args["save-path"]))
	var loaded: bool = manager.open()
	var before: Dictionary = manager.state_data()
	var snapshot: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args["snapshot"]))
	var success: bool = manager.commit_run(args["token"], snapshot)
	var expected: int = int(args["expected-runs"])
	var passed: bool = loaded and success and manager.history("DOG_A").runs == expected and manager.owns("HUSKY")
	if args.get("mode") == "duplicate": passed = passed and manager.state_data() == before
	var file := FileAccess.open(args["output"], FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed": passed, "runs": manager.history("DOG_A").runs,
		"history": manager.history("DOG_A"), "owned": manager.available_characters(), "mode": args.get("mode")}))
	file.close()
	quit(0 if passed else 1)

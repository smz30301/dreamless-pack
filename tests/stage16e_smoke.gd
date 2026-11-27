extends SceneTree
const Balance=preload("res://data/balance/balance_data_service.gd")
const Enemies=preload("res://enemy/enemy_catalog.gd")
const Scene=preload("res://scenes/battle_test.tscn")
func _initialize() -> void:
	var ok: bool=Balance.prepare_runtime() and Enemies.TYPES.size()==49
	var scene: Node=Scene.instantiate()
	scene.free()
	var output: String=""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):output=arg.trim_prefix("--report=")
	FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify({"passed":ok,"checks":[{"check":"49 enemies, scene compile, numeric schema","passed":ok}],"error":Balance.error_message},"\t"))
	quit(0 if ok else 1)

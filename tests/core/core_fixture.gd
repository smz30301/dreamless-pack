extends SceneTree

const Scene = preload("res://scenes/core_campaign.tscn")
const Controller = preload("res://run/core_campaign_controller.gd")
const Battle = preload("res://run/core_battle.gd")
const Board = preload("res://run/core_board_view.gd")
const Save = preload("res://run/core_save.gd")
const Roster = preload("res://run/core_roster.gd")
const Unit = preload("res://run/core_unit.gd")

var checks := 0
var failed := 0
var app: Controller


func _initialize() -> void:
	var temporary := OS.get_environment("TEMP").replace("\\", "/").simplify_path().trim_suffix("/")
	var profile := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path()
	if temporary.is_empty() or not profile.to_lower().begins_with(temporary.to_lower() + "/dogdungeon-"):
		push_error("核心测试需要临时 Godot 用户目录，正式存档未打开。")
		quit(2)
		return
	call_deferred("run")


func open_app(demo_enabled: bool = false, p3_enabled: bool = false, ecology_enabled: bool = false,
		spatial_enabled: bool = false) -> void:
	app = Scene.instantiate()
	app.demo_enabled = demo_enabled
	app.p3_enabled = p3_enabled
	app.ecology_enabled = ecology_enabled
	app.spatial_enabled = spatial_enabled
	root.add_child(app)
	current_scene = app
	check(app.load_error.is_empty(), "核心入口载入数据")


func legacy_routes(data: Dictionary) -> Dictionary:
	var catalog = preload("res://run/core_demo_catalog.gd")
	var demo: Dictionary = data.run.demo
	demo.routes.erase("3")
	for chapter: String in demo.routes:
		var spec: Dictionary = catalog.arenas().chapters[int(chapter) - 1]
		for row: Dictionary in demo.routes[chapter].nodes.values():
			row.erase("battlefield")
			if row.kind in ["elite", "boss"]:
				row.content = spec[row.kind]
			elif row.has("p4_base"):
				row.content = row.p4_base
	if demo.has("p4"):
		catalog.Ecology.populate(demo, int(data.run.seed), catalog.arenas())
	return data


func start(team: Array = ["CORGI", "GOLDEN_RETRIEVER"], seed_value: int = 2235) -> Battle:
	app._start(team, seed_value)
	await process_frame
	check(is_instance_valid(app.battle_view), "可以进入盐灯院")
	if not is_instance_valid(app.battle_view):
		return null
	return app.battle_view.battle


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failed += 1
	print(("%s " % ("PASS" if condition else "FAIL")) + label)


func finish() -> void:
	print("CORE RESULT %d passed / %d total" % [checks - failed, checks])
	quit(1 if failed > 0 else 0)

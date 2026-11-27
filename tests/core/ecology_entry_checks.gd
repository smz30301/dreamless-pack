extends "res://tests/core/core_fixture.gd"

const Catalog = preload("res://run/core_demo_catalog.gd")
const Route = preload("res://run/core_route.gd")


func run() -> void:
	open_app(true, true, true)
	app.show_team()
	var departure := app.setup_ui.departure
	var ids := departure.eligible_ids().slice(0, 2)
	app.pending_ids = ids
	app.pending_kits = [departure.initial_loadout(ids[0]), departure.initial_loadout(ids[1])]
	app.pending_seed = 2235
	app._launch_departure()
	var demo: Dictionary = Save.read().payload.get("run", {}).get("demo", {})
	check(demo.has("p4"), "正式新冒险保存 P4 生态版本")
	if demo.has("p4"):
		app.adventure_view.action_requested.emit("starting", {"id": "R06"})
		var first: String = Route.reachable(demo)[0]
		app.adventure_view.action_requested.emit("enter", {"id": first})
		check(is_instance_valid(app.battle_view) and app.battle_view.battle.arena.ecology != null, "正式入口进入 P4 战斗和统一队列")
		var checkpoint := Save.read()
		check(checkpoint.error == "" and checkpoint.payload.arena.has("ecology"), "战斗生态运行状态能够读回")
	finish()

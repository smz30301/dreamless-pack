extends "res://tests/core/core_fixture.gd"

const Route = preload("res://run/core_route.gd")


func run() -> void:
	var formal := Scene.instantiate()
	root.add_child(formal)
	check(formal.get("spatial_enabled") == true and formal.load_error.is_empty(), "正式入口载入八张新地图")
	formal.show_team()
	var departure = formal.setup_ui.departure
	var ids = departure.eligible_ids().slice(0, 2)
	formal.pending_ids = ids
	formal.pending_kits = [departure.initial_loadout(ids[0]), departure.initial_loadout(ids[1])]
	formal.pending_seed = 2235
	formal._launch_departure()
	var data: Dictionary = Save.read().payload
	check(data.get("run", {}).get("demo", {}).has("p5"), "正式新冒险保存 P5 版本")
	if not data.is_empty() and data.run.demo.has("p5"):
		formal.adventure_view.action_requested.emit("starting", {"id": "R06"})
		var first: String = Route.reachable(data.run.demo)[0]
		formal.adventure_view.action_requested.emit("enter", {"id": first})
		check(is_instance_valid(formal.battle_view) and formal.battle_view.battle.arena.spatial != null, "正式入口实际进入 P5 战斗")
		var saved := Save.read()
		check(saved.error.is_empty() and saved.payload.has("arena") and saved.payload.arena.has("spatial"), "P5 地图状态通过正式 V1 校验")
	formal.queue_free()
	await process_frame
	finish()

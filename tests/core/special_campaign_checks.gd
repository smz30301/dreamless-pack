extends "res://tests/core/core_fixture.gd"


func run() -> void:
	open_app(true, true)
	app.show_team()
	var setup := app.setup_ui
	var ids := setup.departure.eligible_ids().slice(0, 2)
	app.pending_ids = ids
	app.pending_kits = [setup.departure.initial_loadout(ids[0]), setup.departure.initial_loadout(ids[1])]
	app.pending_seed = 2235
	app._launch_departure()
	var saved := Save.read()
	check(saved.error.is_empty() and saved.payload.get("run", {}).get("demo", {}).has("p3"),
		"正式新冒险保存 P3 版本")
	check(saved.payload.get("departure", []).size() == 2 and saved.payload.departure.all(
		func(member: Dictionary) -> bool: return int(member.stats.max_hp) in range(20, 41)),
		"正式开局两名普通犬均采用 20 至 40 生命尺度")
	app.adventure_view.action_requested.emit("starting", {"id": "R06"})
	var first := String(Save.read().payload.run.demo.routes["1"].first)
	app.adventure_view.action_requested.emit("enter", {"id": first})
	check(is_instance_valid(app.battle_view), "新数值接入实际六边形战斗")
	if is_instance_valid(app.battle_view):
		check(app.battle_view.battle.enemy_units.all(func(unit: Node) -> bool: return unit.max_hp in range(20, 31)),
			"首战普通敌人生命采用 20 至 30 尺度")
	finish()

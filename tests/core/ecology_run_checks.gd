extends "res://tests/core/special_run_checks.gd"

const Enhanced := {
	"lightning_order": ["THUNDER", "PENDULUM"], "firewall": ["ASH_FIRE", "HALBERD"], "bone_grip": ["BONE_PRIEST", "IRON_JAW"],
}
const Starter = preload("res://tests/core/demo_combat_driver.gd")

var strategy := "advance"
var decisions := {}


func run() -> void:
	open_app(true, true, true)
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
		var initial := Adventure.create(run_seed, roster, {}, {}, true, true)
		check(Save.commit(initial) == OK, "隔离测试的指定队伍通过正式开局读档")
		app._resume()
		_press("选择 门槛布" if run_seed % 3 == 0 else "选择 逐猎铜环")
	for step in 200:
		var data := _data()
		if data.is_empty() or data.run.status == "ended":
			break
		match data.run.status:
			"battle": await _fight(data)
			"settlement": _settle(data)
			"failed": _settlement("complete")
			"chest": await _open_chest(data)
			_:
				if not _play_room(data):
					check(false, "不能继续的流程步骤 " + str(data.run.status))
					break
		await process_frame
	var end := _data()
	var final: Dictionary = end.get("run", {}).get("demo", {}).get("final", {})
	check(final.get("outcome", "") in ["victory", "defeat"] and not encounters.is_empty(),
		"真实冒险完成正式终局")
	if final.get("outcome") == "victory":
		check(encounters.size() >= 21 and encounters.size() <= 38 and end.run.demo.bosses == ["clock_boss", "furnace_boss", "dread_boss"],
			"长地图战斗与首领首次奖励使用稳定身份")
	if final.get("outcome") == "defeat":
		check(end.run.profile.failures == 1 and end.run.echoes == 0, "失败使用既有一次结算")
	print("P4_SAMPLE ", JSON.stringify({"seed": run_seed, "scenario": scenario, "strategy": strategy,
		"outcome": final.get("outcome", "incomplete"), "battles": encounters, "decisions": decisions}))
	finish()


func _fight(data: Dictionary) -> void:
	var battle := app.battle_view.battle
	var location := Adventure.node(data)
	var turns := 0
	var start := Time.get_ticks_msec()
	var team_rows: Array = data.departure.map(func(member: Dictionary) -> String: return member.id)
	var enemies := battle.enemy_units.map(func(unit: Node) -> String: return unit.template_id)
	var start_hp: int = battle.player_units[0].hp + battle.player_units[1].hp
	while battle.outcome.is_empty() and turns < 160:
		if strategy == "fuse":
			_fuse_actions(battle)
		elif strategy == "avoid":
			_evade(battle)
		if battle.outcome.is_empty():
			Player.turn(battle)
		turns += 1
	var ecology: Dictionary = battle.arena.ecology.state
	var metrics: Dictionary = battle.special.state.metrics
	var measures := {"player_output": 0, "enemy_output": 0, "healing": 0, "control": int(ecology.control), "summon_output": 0}
	for id: String in metrics:
		var source: Dictionary = metrics[id]
		if id.begins_with("E") and id.trim_prefix("E").is_valid_int():
			measures.enemy_output += int(source.get("damage", 0))
		elif id.ends_with("/bone") or id.ends_with("/rock"):
			measures.summon_output += int(source.get("damage", 0))
		else:
			measures.player_output += int(source.get("damage", 0))
			measures.healing += int(source.get("healing", 0))
			measures.control += int(source.get("control", 0))
	var summary := {"encounter": location.content, "map": battle.arena.config.map, "boss": location.kind == "boss",
		"rounds": battle.round_number, "turns": turns, "phase": battle.arena.state.phase, "outcome": battle.outcome,
		"elapsed_ms": Time.get_ticks_msec() - start, "team": team_rows, "enemies": enemies, "measures": measures,
		"hp_lost_net": start_hp - battle.player_units[0].hp - battle.player_units[1].hp,
		"triggered": ecology.triggered.duplicate(), "countered": ecology.counters.duplicate(), "links": ecology.links.duplicate(),
	}
	encounters.append(summary)
	check(not battle.outcome.is_empty(), "实际战斗结束 " + String(location.content))
	if location.kind == "boss":
		check(battle.enemy_units[0].max_hp >= 120 and (battle.outcome == "defeat" or int(summary.phase) == 2),
			"首领生命规范与第二阶段")
	var view := app.battle_view
	await process_frame
	await process_frame
	if not String(summary.outcome).is_empty():
		check(not is_instance_valid(view), "战后战斗视图正常释放")
	summary["nodes"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	summary["orphans"] = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _fuse_actions(battle: Battle) -> void:
	var actor := battle.active()
	if actor == null:
		return
	_evade(battle)
	if battle.active() != actor or actor.ap <= 0:
		return
	var mines: Dictionary = battle.special.state.mines
	if actor.special_id == "PENDULUM":
		for target: Unit in battle.enemy_units:
			if not target.is_alive():
				continue
			var at := target.hex_coordinate
			var key := "%d,%d" % [at.x, at.y]
			var mine: Dictionary = mines.get(key, {})
			if mine.is_empty() or int(mine.armed) <= battle.round_number:
				continue
			if battle.cast(0, at).is_empty():
				_count("delay_armed")
				return
	if actor.special_id != "DEMOLITION":
		return
	for mine: Dictionary in mines.values():
		if int(mine.armed) > battle.round_number:
			continue
		var at := Vector2i(int(mine.at[0]), int(mine.at[1]))
		var danger: bool = battle.allies().any(func(unit: Unit) -> bool:
			return unit.is_alive() and battle.grid.hex_distance(unit.hex_coordinate, at) <= 1)
		var hit: bool = battle.enemy_units.any(func(unit: Unit) -> bool:
			return unit.is_alive() and battle.grid.hex_distance(unit.hex_coordinate, at) <= 1)
		if not danger and hit and battle.cast(1, at).is_empty():
			_count("clear_blast")
			return
	if actor.ap < 2 or not mines.is_empty():
		return
	for target: Unit in battle.enemy_units:
		if not target.is_alive() or battle.grid.hex_distance(actor.hex_coordinate, target.hex_coordinate) > 4:
			continue
		for at: Vector2i in battle.grid.get_hex_neighbors(target.hex_coordinate):
			if not battle.skill_targets(0, at).is_empty() and battle.grid.hex_distance(actor.hex_coordinate, at) > 1:
				if battle.cast(0, at).is_empty():
					_count("planned_mine")
					return


func _evade(battle: Battle) -> void:
	var actor := battle.active()
	if actor == null or actor.ap <= 1 or actor.hex_coordinate not in battle.arena.warning_cells():
		return
	var warning := battle.arena.warning_cells()
	var end := Battle.INVALID_HEX
	var best := 999
	for at: Vector2i in battle.grid.get_movement_range(actor.hex_coordinate, actor.move_range_per_ap):
		if at in warning or battle.grid.is_hazard(at):
			continue
		for enemy: Unit in battle.enemy_units:
			if not enemy.is_alive():
				continue
			var distance := battle.grid.hex_distance(at, enemy.hex_coordinate)
			if distance < best:
				best = distance
				end = at
	if end != Battle.INVALID_HEX and battle.act(Battle.Action.MOVE, end).is_empty():
		_count("evade")


func _count(key: String) -> void:
	decisions[key] = int(decisions.get(key, 0)) + 1

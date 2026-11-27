extends "res://tests/core/map_fixture.gd"


func run() -> void:
	open_app(true, true, true, true)
	if OS.get_cmdline_user_args().has("restore"):
		_restore()
		finish()
		return
	catalog()
	await _goals()
	_tide()
	_height()
	_mechanisms()
	await _environmental_defeat()
	finish()


func _goals() -> void:
	for key in ["M01:0", "M03:0", "M06:0", "M01:2"]:
		var battle := open_map(key)
		check(battle != null, key + " 目标验证进入真实战斗")
		if battle == null:
			continue
		var spatial := battle.arena.spatial
		var kind: String = spatial.variant.goal
		var points := spatial.cells(spatial.variant.cells)
		var dog := battle.player_units[0]
		if kind != "hold":
			for actor: Unit in battle.actors:
				if actor == dog or not actor.is_alive() or actor.hex_coordinate not in points:
					continue
				for tile: Vector2i in battle.grid.cells:
					if tile not in points and not battle.grid.is_blocked(tile) and not battle.grid.is_hazard(tile):
						place(battle, actor, tile)
						break
			var launch := adjacent(battle, points[0])
			check(launch != Battle.INVALID_HEX and place(battle, dog, launch), key + " 可从相邻格触发")
			activate(battle, dog)
			check(battle.act(Battle.Action.MOVE, points[0]).is_empty(), key + " 使用正式移动触发目标")
		if kind == "facility":
			check(battle.arena.switch_off("cycle_a"), "关闭设施同步停止针脚北组")
		elif kind == "control":
			_next(battle)
			battle._check_outcome()
		elif kind == "relay":
			check(int(spatial.state.progress) == battle.round_number and not spatial.state.complete, "同轮交接未直接胜利")
			_next(battle)
			place(battle, dog, adjacent(battle, points[1]))
			activate(battle, dog)
			check(battle.act(Battle.Action.MOVE, points[1]).is_empty(), "后续轮实际走回撤离格")
		else:
			for index in int(spatial.variant.limit):
				_next(battle)
			battle._check_outcome()
		check(spatial.state.complete and battle.outcome == "victory" and battle.enemy_units.any(func(enemy: Unit) -> bool: return enemy.is_alive()),
			key + " 敌人存活时也通过本图目标结束战斗")
		if is_instance_valid(app.battle_view):
			battle._finish()
		await process_frame
		await process_frame
		var saved := Save.read()
		check(saved.error.is_empty() and saved.payload.run.status == "settlement", key + " 实际目标胜利接入战后奖励")


func _next(battle: Battle) -> void:
	battle.round_number += 1
	battle._build_order()


func _tide() -> void:
	var battle := open_map("M07:0", ["THUNDER", "ASH_FIRE"])
	if battle == null:
		check(false, "潮桥专项地图可读取")
		return
	var spatial := battle.arena.spatial
	var ferry := Maps.point([3, 2])
	var bank := Maps.point([2, 2])
	var dry := Maps.point([1, 2])
	var south := Maps.point([3, 5])
	check(ferry not in battle.grid.submerged and south in battle.grid.submerged and spatial.marks()[ferry][0] == "!潮",
		"北桥开放，南桥淹没，下一次关闭有预警")
	var dog := battle.player_units[0]
	place(battle, dog, bank)
	activate(battle, dog)
	check(battle.act(Battle.Action.MOVE, ferry).is_empty() and int(battle.special.flags(dog).wet) > 0,
		"开放桥面实际通行并留下潮湿")
	var hp := dog.hp
	_next(battle)
	activate(battle, dog)
	check(ferry in battle.grid.submerged and south not in battle.grid.submerged and dog.hp == hp and dog.hex_coordinate == ferry,
		"换潮闭北开南，桥上单位保留占格且无伤")
	check(battle.action_reason(Battle.Action.MOVE, bank).is_empty() and dry not in battle.grid.submerged,
		"淹没桥上的单位可撤到岸边，岛面保持可用")
	var order := battle.order.duplicate()
	var stamp: Dictionary = battle.snapshot()
	battle.committed.emit()
	var saved := Save.read()
	check(saved.error.is_empty() and saved.payload.arena.spatial == stamp.arena.spatial and saved.payload.order == order,
		"涨潮状态和行动顺序写入正式 V1")
	var checkpoint := OS.get_environment("DOGDUNGEON_P5_CHECKPOINT")
	if not checkpoint.is_empty():
		var file := FileAccess.open(checkpoint, FileAccess.WRITE)
		file.store_string(FileAccess.get_file_as_string(Save.PATH))
		file.close()
	app.show_home()
	app._resume()
	if not is_instance_valid(app.battle_view):
		check(false, "桥上单位可以恢复")
		return
	battle = app.battle_view.battle
	check(battle.player_units[0].hex_coordinate == ferry and battle.grid.submerged.has(ferry)
		and battle.order == order, "桥上单位、当前水位和队列可恢复")
	check(battle.act(Battle.Action.MOVE, bank).is_empty(), "恢复后可从淹没处撤上岸")
	var now: int = int(battle.arena.spatial.state.phase)
	battle.arena.spatial.tide_hold()
	check(battle.arena.spatial.state.hold_tide and battle.arena.spatial.marks()[south][0] == "桥",
		"中岛阀把原先的下轮关闭预警改成延潮")
	_next(battle)
	check(int(battle.arena.spatial.state.phase) == now and not battle.arena.spatial.state.hold_tide, "延潮仅持续一轮")


func _restore() -> void:
	var snapshot := Save.read()
	check(snapshot.error.is_empty(), "新进程读取潮汐快照")
	app._resume()
	if not is_instance_valid(app.battle_view):
		check(false, "新进程恢复进真实战斗")
		return
	var battle := app.battle_view.battle
	var landed := battle.player_units[0]
	check(battle.arena.spatial.state == snapshot.payload.arena.spatial and battle.order == snapshot.payload.order,
		"跨进程保留水位、回合和先攻")
	check(landed.hex_coordinate in battle.grid.submerged and int(battle.special.flags(landed).wet) > 0,
		"跨进程保持桥上占格和潮湿")
	check(battle.act(Battle.Action.MOVE, Maps.point([2, 2])).is_empty(), "跨进程仍可沿岸撤离")


func _height() -> void:
	var battle := open_map("M05:0", ["ASH_FIRE", "THUNDER"], true)
	if battle == null:
		check(false, "叠墙专项地图可读取")
		return
	var grid := battle.grid
	var crest := Maps.point([6, 1])
	var high := Maps.point([5, 1])
	var lower := Maps.point([7, 1])
	var plain := Maps.point([8, 1])
	var cliff := Maps.point([6, 0])
	check(grid.elevation(crest) == 3 and grid.elevation(high) == 2 and grid.elevation(plain) == 0,
		"叠墙真实拥有三级高差")
	check(grid.get_shortest_path(crest, cliff, 1).is_empty() and grid.get_shortest_path(crest, lower, 2).size() == 1,
		"走路不能沿悬崖直跨，可经坡口下一级")
	check(grid.spatial_range(3, crest, plain) == 4 and grid.spatial_range(1, crest, plain) == 1
		and grid.spatial_range(3, crest, plain, "p3_bolt") == 4 and grid.spatial_range(3, crest, plain, "p3_water_cannon") == 3,
		"高打低只增加远程普攻和配置技能的射程")
	check(grid.spatial_range(3, plain, crest) == 3 and grid.has_los(plain, crest), "低处合法目标仍可抬头射击")
	var source := battle.player_units[0]
	var target := battle.enemy_units[0]
	check(place(battle, source, high) and place(battle, target, crest), "沿六向轴布置水炮与上层目标")
	activate(battle, source)
	target.statuses.remove("braced")
	var hp := target.hp
	check(battle.cast(0, crest).is_empty() and target.hp < hp and target.hex_coordinate != crest
		and int(battle.arena.spatial.state.metrics.falls) == 1, "消防犬水炮实际造成坠落")
	if target.is_alive():
		check(target.statuses.has("weak"), "落地后的目标处于虚弱状态")
	var boss := open_map("M08:0", ["IRON_JAW", "MIND_GAP"])
	if boss != null and boss.arena.config.kind == "boss":
		var leader := boss.enemy_units[0]
		var anchor := boss.player_units[0]
		place(boss, anchor, adjacent(boss, leader.hex_coordinate))
		check(not boss.apply_forced_move(anchor, leader, 2), "首领原有抗位移约束保留")


func _mechanisms() -> void:
	var battle := open_map("M04:0")
	if battle == null:
		check(false, "周期机关地图可读取")
		return
	var spatial := battle.arena.spatial
	var lane := spatial._lane(battle.round_number + 1)
	var point := Maps.point(lane.cells[0])
	var enemy := battle.enemy_units[0]
	check(place(battle, enemy, point) and spatial.marks()[point][0] == "!钟", "钟摆在换轮前标记实际危格")
	var hp := enemy.hp
	_next(battle)
	check(enemy.hp == hp - spatial.definition.fixture.damage, "钟摆可实际击中敌方")
	var later := spatial._lane(battle.round_number + 1)
	var target := Maps.point(later.cells[0])
	place(battle, enemy, target)
	var dog := battle.player_units[0]
	var switch := Maps.point([2, 2] if later.id == "west" else [6, 5])
	place(battle, dog, adjacent(battle, switch))
	activate(battle, dog)
	check(battle.act(Battle.Action.MOVE, switch).is_empty() and battle.arena.switch_off(later.id), "踏板实际停摆对应侧")
	hp = enemy.hp
	_next(battle)
	check(enemy.hp == hp, "停摆侧的预告伤害被取消")


func _environmental_defeat() -> void:
	var battle := open_map("M08:0")
	if battle == null:
		check(false, "炉火败局验证进入正式战斗")
		return
	var spatial := battle.arena.spatial
	var lane := spatial._lane(battle.round_number + 1)
	var warned := spatial.cells(lane.cells)
	var placed := 0
	for dog: Unit in battle.player_units:
		for tile: Vector2i in warned:
			if spatial.marks()[tile][0] == "!炉" and place(battle, dog, tile):
				dog.hp = 1
				placed += 1
				break
	check(placed == 2, "两名队员实际位于下一轮火线预警中")
	_next(battle)
	battle._finish()
	check(battle.outcome == "defeat", "炉火可通过正式生命结算导致败局")
	await process_frame
	await process_frame
	var saved := Save.read()
	check(saved.error.is_empty() and saved.payload.run.status == "failed", "地图败局写入原战后存档")

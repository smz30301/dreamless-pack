extends "res://tests/core/map_fixture.gd"


func run() -> void:
	open_app(true, true, true, true)
	catalog()
	var outlines := {}
	var result: Array[Dictionary] = []
	for key: String in proposals:
		var layout := int(key.get_slice(":", 1))
		var map_order := int(key.substr(1, 2))
		var pair: Array = [] if layout == 0 else PAIRS[(map_order + layout * 2) % PAIRS.size()]
		var battle := open_map(key, pair)
		check(battle != null and battle.arena.spatial != null, key + " 实际从正式路线建战")
		if battle == null or battle.arena.spatial == null:
			continue
		var spatial := battle.arena.spatial
		var settings: Dictionary = battle.arena.config
		var start_hp: int = battle.player_units[0].hp + battle.player_units[1].hp
		outlines[settings.map] = str(battle.grid.cells.keys())
		check(battle.actors.all(func(unit: Unit) -> bool: return not unit.is_alive() or battle.grid.cells.has(unit.hex_coordinate)),
			key + " 出生和占格有效")
		var goals: Array[Vector2i] = spatial.cells(spatial.variant.cells)
		if goals.is_empty():
			goals.append(battle.enemy_units[0].hex_coordinate)
		var connected := true
		for point: Vector2i in goals:
			var costs := battle.grid.navigation_costs(point)
			for dog: Unit in battle.player_units:
				connected = connected and costs.has(dog.hex_coordinate)
		check(connected, key + " 两个出生区均有通往目标的地形路径")
		var turns := 0
		while battle.outcome.is_empty() and turns < 160:
			Driver.turn(battle)
			turns += 1
		check(not battle.outcome.is_empty(), key + " 实际战斗有效结束")
		var metrics: Dictionary = spatial.state.metrics.duplicate()
		metrics["hp_lost_net"] = start_hp - battle.player_units[0].hp - battle.player_units[1].hp
		metrics["damage_taken"] = 0
		for dog: Unit in battle.player_units:
			metrics.damage_taken += int(battle.special.state.metrics.get(battle.special.identity(dog), {}).get("received", 0))
		result.append({"key": key, "seed": proposals[key].seed, "team": pair, "enemy": settings.enemies,
			"encounter": settings.id, "goal": spatial.variant.goal, "goal_complete": spatial.state.complete,
			"rounds": battle.round_number, "turns": turns, "metrics": metrics, "outcome": battle.outcome})
		await process_frame
		await process_frame
		check(not is_instance_valid(app.battle_view), key + " 结算后地图正常释放")
	check(outlines.size() == 8 and _unique(outlines.values()).size() == 8, "八图使用不同实际空间轮廓")
	print("P5_MAPS ", JSON.stringify(result))
	finish()


func _unique(items: Array) -> Dictionary:
	var result := {}
	for item: String in items:
		result[item] = true
	return result

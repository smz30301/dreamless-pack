extends "res://tests/core/core_fixture.gd"

const Adventure = preload("res://run/core_adventure.gd")
const Special = preload("res://run/core_special_catalog.gd")
const SpecialRun = preload("res://run/core_special_adventure.gd")
const Catalog = preload("res://run/core_demo_catalog.gd")
const Economy = preload("res://run/core_economy.gd")
const Route = preload("res://run/core_route.gd")
const Driver = preload("res://tests/core/demo_combat_driver.gd")

var cast_ids := {}


func run() -> void:
	open_app(true, true)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0] == "resume":
		_resume_helpers()
	elif not args.is_empty() and args[0] == "resume-route":
		_resume_route()
	else:
		_recruitment()
		_grip()
		_formation()
		_companions()
		_water()
		_time()
		_medic()
		_carter()
		_counter_and_echo()
		var uncovered: Array = Special.roster().skills.keys().filter(func(id: String) -> bool: return not cast_ids.has(id))
		print("P3_CASTS ", JSON.stringify(cast_ids))
		print("P3_UNCOVERED ", JSON.stringify(uncovered))
		check(uncovered.is_empty(), "33 项专属技能至少一次实际施放")
	finish()


func _recruitment() -> void:
	var roles := {}
	var members := [Special.member("IRON_JAW"), Special.member("THUNDER")]
	for seed_value in range(31, 80):
		var start := Adventure.create(seed_value, members, {}, {}, true)
		start.run.demo.special.clear()
		start.run.demo.participants.clear()
		for route: Dictionary in start.run.demo.routes.values():
			for node: Dictionary in route.nodes.values():
				if node.kind != "event" or roles.has(node.recruit):
					continue
				var scenario := start.duplicate(true)
				scenario.run.demo.chapter = route.chapter
				scenario.run.demo.active = node.id
				scenario.run.status = "event"
				var rejected := Adventure.apply(scenario, "event", {"choice": 0, "member": 0, "confirmed": true})
				check(not String(rejected.error).is_empty() and scenario.run.echoes == 0, node.recruit + " 余额不足时保留档案")
				Economy.change(scenario, "echoes", "fixture", "fixture", "test", 48)
				var result := Adventure.apply(scenario, "event", {"choice": 0, "member": 0, "confirmed": true})
				var row: Dictionary = result.payload
				var id := Special.member_id(node.recruit)
				var accepted: bool = result.error == "" and row.departure[0].id == id and row.departure.size() == 2 and row.units[0].hp == row.departure[0].stats.max_hp
				check(accepted, node.recruit + " 招募成功并进入正式席位")
				if accepted:
					check(row.run.echoes == 48 - int(Special.roster().roles[node.recruit].cost) and row.run.demo.completed.has(node.id),
						node.recruit + " 招募扣款与节点凭证同批提交")
					row.run.status = "camp"
					row.run.demo.active = Route.first_kind(Route.current(row.run.demo), "camp")
					var trained := Adventure.apply(row, "specialize", {"target": 0, "option": 1})
					check(trained.error == "" and trained.payload.run.demo.p3.growth[id] == 1
						and Adventure.apply(trained.payload, "specialize", {"target": 0, "option": 2}).error != "",
						node.recruit + " 专精费用和互斥记录")
				roles[node.recruit] = true
		if roles.size() == 12:
			break
	check(roles.size() == 12, "多个 Seed 的实际候选覆盖全部 12 个不同招募事件")


func _battle(keys: Array, encounter: String = "salt") -> Battle:
	var members := keys.map(func(key: String) -> Dictionary: return Special.member(key))
	var data := Adventure.create(2235, members, {}, {}, true)
	data = Adventure.apply(data, "starting", {"id": "R06"}).payload
	var route := Route.current(data.run.demo)
	var kind: String = Catalog.encounter(encounter).kind
	var node_id: String = route.first if kind == "normal" else Route.first_kind(route, kind)
	var node: Dictionary = route.nodes[node_id]
	node.content = encounter
	for previous: Dictionary in route.nodes.values():
		if node_id in previous.next:
			data.run.demo.current = previous.id
			data.run.demo.completed[previous.id] = true
			break
	var result := Adventure.apply(data, "enter", {"id": node.id})
	check(result.error == "" and Save.commit(result.payload) == OK, "合法战斗入口 " + "/".join(keys))
	app.show_home()
	app._resume()
	check(is_instance_valid(app.battle_view), "实际战斗实例 " + "/".join(keys))
	return app.battle_view.battle if is_instance_valid(app.battle_view) else null


func _position(battle: Battle, positions: Array) -> void:
	for unit: Node in battle.actors:
		if unit.is_alive():
			battle.grid.set_occupied(unit.hex_coordinate, false)
	for i in positions.size():
		var unit := battle.actors[i]
		if positions[i] == null or not unit.is_alive():
			continue
		var at := Catalog.axial(positions[i])
		unit.hex_coordinate = at
		unit.position = battle.grid.hex_to_pixel(at)
		battle.grid.set_occupied(at, true)
	for i in range(positions.size(), battle.actors.size()):
		var unit := battle.actors[i]
		if not unit.is_alive():
			continue
		for at: Vector2i in battle.grid.get_hex_neighbors(battle.player_units[unit.owner_slot].hex_coordinate):
			if not battle.grid.is_blocked(at):
				unit.hex_coordinate = at
				unit.position = battle.grid.hex_to_pixel(at)
				battle.grid.set_occupied(at, true)
				break


func _turn(battle: Battle, slot: int) -> void:
	battle.turn_index = 0
	battle.order.clear()
	battle.order.append(slot)
	for unit: Node in battle.actors:
		unit.set_acting(unit.stable_order == slot)
		if unit.stable_order != slot and unit.is_alive():
			battle.order.append(unit.stable_order)
	battle.actors[slot].ap = 4


func _cast(battle: Battle, slot: int, at: Vector2i, destination: Vector2i = Battle.INVALID_HEX) -> bool:
	var skill := battle.skill_for(slot)
	if destination == Battle.INVALID_HEX and battle.needs_destination(slot):
		var options := battle.movement_choices(slot, at)
		if not options.is_empty():
			destination = options[0]
	var error := battle.cast(slot, at, destination)
	check(error.is_empty(), skill.display_name + (" 实际施放" if error.is_empty() else " " + error))
	if error.is_empty():
		cast_ids[skill.id] = true
	return error.is_empty()


func _grip() -> void:
	var battle := _battle(["IRON_JAW", "MIND_GAP"])
	if battle == null:
		return
	_position(battle, [[3, 3], [2, 3], [4, 3], [5, 2]])
	_turn(battle, 0)
	var enemy := battle.enemy_units[0]
	var target := enemy.hex_coordinate
	_cast(battle, 0, target)
	_cast(battle, 2, target)
	_turn(battle, 1)
	var before := enemy.hp
	_cast(battle, 1, target, Catalog.axial([6, 3]))
	check(enemy.hp < before and battle.special.state.links.get("grip_psychic") == 1,
		"铁颚抓取后念隙完成一次共享投掷")
	var crate := Catalog.axial([2, 4])
	_cast(battle, 0, crate)
	battle.actors[1].skill_cooldowns.clear()
	_cast(battle, 1, crate, Catalog.axial([3, 3]))
	check(battle.grid.get_object_at(crate) == null, "念力物件撞击移除原木箱")
	_cast(battle, 2, battle.enemy_units[1].hex_coordinate)
	var separate := _battle(["IRON_JAW", "MIND_GAP"])
	if separate == null:
		return
	_position(separate, [[3, 3], [2, 3], [4, 3], [5, 2]])
	_turn(separate, 0)
	var at := separate.enemy_units[0].hex_coordinate
	_cast(separate, 0, at)
	_cast(separate, 1, at, Catalog.axial([6, 3]))
	check(separate.enemy_units[0].hex_coordinate != at, "过肩摔真实改变单位占格")


func _formation() -> void:
	var battle := _battle(["HALBERD", "SHADOW"])
	if battle == null:
		return
	_position(battle, [[3, 3], [2, 3], [4, 3], [5, 2]])
	_turn(battle, 0)
	var enemy := battle.enemy_units[0]
	_cast(battle, 0, enemy.hex_coordinate)
	_cast(battle, 1, enemy.hex_coordinate)
	_cast(battle, 2, battle.active().hex_coordinate)
	_turn(battle, 1)
	_cast(battle, 1, battle.active().hex_coordinate)
	check(battle.special.state.links.get("halberd_shadow") == 1, "影刃收割赤戟击倒目标")
	var other := battle.enemy_units[1]
	if other.is_alive():
		_cast(battle, 0, other.hex_coordinate)
		_cast(battle, 2, other.hex_coordinate)


func _companions() -> void:
	var battle := _battle(["ROCK_TAMER", "BONE_PRIEST"])
	if battle == null:
		return
	_position(battle, [[3, 3], [2, 3], [4, 3], [5, 2]])
	_turn(battle, 1)
	_cast(battle, 0, Catalog.axial([5, 3]))
	var rock := battle.actors[4]
	var bone := battle.actors[5]
	var enemy := battle.enemy_units[0]
	check(rock.is_alive() and bone.is_alive() and battle.allies().size() == 5 and battle.player_units.size() == 2,
		"岩伴和骨犬有占位与生命，正式队伍维持两席")
	var saved := Save.read()
	check(saved.error == "" and saved.payload.units[bone.stable_order].hp > 0, "活骨犬写入战斗存档")
	rock.statuses.apply("guard", "fixture", 1, true)
	rock.statuses.guard_power = 4
	battle.committed.emit()
	var checkpoint := OS.get_environment("DOGDUNGEON_P3_CHECKPOINT")
	if not checkpoint.is_empty():
		var file := FileAccess.open(checkpoint, FileAccess.WRITE)
		file.store_string(FileAccess.get_file_as_string(Save.PATH))
		file.close()
	_turn(battle, 0)
	_cast(battle, 0, enemy.hex_coordinate)
	check(battle.special.state.links.get("rock_bone") == 1, "岩伴攻击邻骨敌人后为骨犬护盾")
	battle.round_number += 1
	_cast(battle, 1, battle.active().hex_coordinate)
	battle.round_number += 1
	_cast(battle, 2, enemy.hex_coordinate)
	_turn(battle, 1)
	_cast(battle, 1, bone.hex_coordinate)
	_cast(battle, 2, bone.hex_coordinate)
	check(not bone.is_alive() and not battle.grid.is_occupied(bone.hex_coordinate), "献祭释放骨犬占格")


func _water() -> void:
	var battle := _battle(["ASH_FIRE", "THUNDER"])
	if battle == null:
		return
	_position(battle, [[3, 3], [2, 3], [4, 3], [5, 2]])
	_turn(battle, 0)
	var enemy := battle.enemy_units[0]
	var at := enemy.hex_coordinate
	var fire := Catalog.axial([4, 2])
	battle.special.add_fire([[fire.x, fire.y]])
	_cast(battle, 1, at)
	check(not battle.special.markers().has(fire), "扇形水流扑灭机关火格")
	_turn(battle, 1)
	_cast(battle, 0, at)
	_cast(battle, 1, at)
	check(int(battle.special.state.links.get("water_thunder", 0)) == 1, "潮湿只被一次雷击消耗")
	var other := battle.enemy_units[1]
	if other.is_alive():
		battle.actors[1].skill_cooldowns.clear()
		battle.actors[1].ap = 4
		_cast(battle, 0, other.hex_coordinate)
		_cast(battle, 2, other.hex_coordinate)
	var extra := _battle(["ASH_FIRE", "THUNDER"])
	if extra == null:
		return
	_position(extra, [[3, 3], [2, 3], [4, 3], [3, 4]])
	_turn(extra, 0)
	_cast(extra, 0, extra.enemy_units[0].hex_coordinate)
	_cast(extra, 2, extra.active().hex_coordinate)
	_turn(extra, 1)
	_cast(extra, 0, extra.enemy_units[0].hex_coordinate)
	_cast(extra, 2, extra.enemy_units[0].hex_coordinate)


func _time() -> void:
	var battle := _battle(["DEMOLITION", "PENDULUM"])
	if battle == null:
		return
	_position(battle, [[3, 3], [2, 3], [4, 3], [5, 2]])
	_turn(battle, 0)
	var tile := Catalog.axial([4, 2])
	var target := battle.enemy_units[0]
	_cast(battle, 0, tile)
	_cast(battle, 2, battle.active().hex_coordinate)
	battle._move_actor(target, tile)
	_turn(battle, 1)
	battle.order.assign([1, 2, 3, 0])
	_cast(battle, 0, tile)
	check(battle.special.state.links.get("mine_time") == 1 and battle.order.find(target.stable_order) > 1
		and battle.order.size() == 4, "迟滞提前点燃引信且无重复行动")
	_cast(battle, 2, battle.player_units[0].hex_coordinate)
	_cast(battle, 1, battle.player_units[0].hex_coordinate)
	_turn(battle, 0)
	_cast(battle, 1, tile)
	check(not battle.special.markers().has(tile), "地雷仅爆炸一次")


func _medic() -> void:
	var battle := _battle(["ASH_MEDIC", "ROCK_TAMER"])
	if battle == null:
		return
	_position(battle, [[3, 3], [2, 3], [4, 3], [5, 2]])
	_turn(battle, 0)
	var pet := battle.actors[4]
	pet.take_damage(10)
	pet.statuses.apply("bleeding", "fixture")
	_cast(battle, 0, pet.hex_coordinate)
	_cast(battle, 2, pet.hex_coordinate)
	_cast(battle, 1, battle.enemy_units[0].hex_coordinate)
	check(pet.hp == pet.max_hp and pet.statuses.has("guard") and not pet.statuses.has("bleeding")
		and battle.special.state.links.get("medic_rock") == 1, "医疗包扎完整作用于独立岩伴")


func _carter() -> void:
	var members := [Special.member("CARTER"), Special.member("ASH_FIRE")]
	var data := Adventure.create(2235, members, {}, {}, true)
	data = Adventure.apply(data, "starting", {"id": "R06"}).payload
	var id: String = Route.reachable(data.run.demo)[0]
	var old: String = Route.current(data.run.demo).nodes[id].content
	var result := Adventure.apply(data, "reroll", {"id": id})
	check(result.error == "" and Route.current(result.payload.run.demo).nodes[id].content != old
		and SpecialRun.rerolls_left(result.payload) == 0, "卡特用一章一次重选改变遭遇但保持连接")
	if result.error == "":
		check(Adventure.apply(data, "reroll", {"id": id}).payload.run.demo.routes == result.payload.run.demo.routes
			and Adventure.apply(result.payload, "reroll", {"id": id}).error != "", "相同 Seed 复现卡特结果且次数持久")
		var route_state: Dictionary = result.payload
		var demo: Dictionary = route_state.run.demo
		route_state.run.status = "camp"
		demo.active = Route.first_kind(Route.current(demo), "camp")
		Economy.change(route_state, "echoes", "test/camp", "test", "test", 18)
		var trained := Adventure.apply(route_state, "specialize", {"target": 0, "option": 2})
		var departure := Adventure.apply(trained.payload, "leave")
		check(departure.error == "" and SpecialRun.rerolls_left(departure.payload) == 1, "备用图卷实际提高每章剩余机会")
		var checkpoint := OS.get_environment("DOGDUNGEON_P3_CHECKPOINT")
		if not checkpoint.is_empty():
			check(Save.commit(departure.payload) == OK, "写入卡特专精与已重选路线")
			var file := FileAccess.open(checkpoint + ".route", FileAccess.WRITE)
			file.store_string(FileAccess.get_file_as_string(Save.PATH))
			file.close()
	var battle := _battle(["CARTER", "ASH_FIRE"])
	if battle != null:
		check(battle.skill_at(0, 0).id == "arcane_bolt" and battle.player_units[0].max_hp == int(Special.roster().roles.CARTER.stats[0]),
			"卡特在战斗里是正常有生命和三槽的角色")


func _resume_helpers() -> void:
	app._resume()
	check(is_instance_valid(app.battle_view), "跨进程恢复带两类伙伴的战斗")
	if not is_instance_valid(app.battle_view):
		return
	var battle := app.battle_view.battle
	var helpers := battle.allies().filter(func(unit: Node) -> bool: return unit.is_alive() and not unit.auxiliary.is_empty())
	check(helpers.size() == 2 and helpers.all(func(unit: Node) -> bool: return battle.grid.is_occupied(unit.hex_coordinate)),
		"跨进程恢复岩伴和召唤物的生命与占格")
	var before: Array = helpers.map(func(unit: Node) -> int: return unit.statuses.own_turns_started)
	check(helpers[0].core_guard_value() == 8, "跨进程恢复岩伴的强化护盾")
	for turn in 9:
		if not battle.outcome.is_empty():
			break
		battle.end_turn()
	check(helpers[0].statuses.own_turns_started > before[0] and helpers[1].statuses.own_turns_started > before[1],
		"独立伙伴与召唤物从恢复后队列获得本身行动")


func _resume_route() -> void:
	var saved := Save.read()
	app._resume()
	check(is_instance_valid(app.adventure_view) and app.adventure_view.data == saved.payload, "跨进程打开相同卡特路线")
	var p3: Dictionary = saved.payload.run.demo.p3
	check(p3.growth.get("special/CARTER") == 2 and int(p3.rerolls.get("1")) == 1
		and SpecialRun.rerolls_left(saved.payload) == 1, "专精和已消费的一次重选均持久化")


func _counter_and_echo() -> void:
	var battle := _battle(["HALBERD", "PENDULUM"])
	if battle == null:
		return
	_position(battle, [[3, 3], [2, 3], [4, 3], [5, 2]])
	var halberd := battle.player_units[0]
	var enemy := battle.enemy_units[0]
	_turn(battle, 0)
	_cast(battle, 2, halberd.hex_coordinate)
	var before := enemy.hp
	battle._attack(enemy, halberd.hex_coordinate)
	check(enemy.hp < before, "铁壁架戟通过实际直伤反击")
	before = enemy.hp
	battle._attack(enemy, halberd.hex_coordinate)
	check(enemy.hp == before, "同轮第二次近战受击不会再反击")
	_turn(battle, 1)
	_cast(battle, 1, halberd.hex_coordinate)
	_turn(battle, 0)
	check(battle.act(Battle.Action.ATTACK, enemy.hex_coordinate).is_empty() and battle.special.state.echoes.size() == 1,
		"队友实际直伤产生一次延迟残影")
	before = enemy.hp
	battle.round_number += 1
	battle.special.round_started()
	check(enemy.hp < before and battle.special.state.echoes.is_empty(), "残影下一轮实际命中并消费记录")
	var boss := _battle(["IRON_JAW", "MIND_GAP"], "clock_boss")
	if boss == null:
		return
	var enemy_boss := boss.enemy_units[0]
	var free: Array[Vector2i] = boss.grid.get_hex_neighbors(enemy_boss.hex_coordinate).filter(
		func(at: Vector2i) -> bool: return not boss.grid.is_blocked(at))
	if free.is_empty():
		check(false, "首领附近需要一个可用测试格")
		return
	boss._move_actor(boss.player_units[0], free[0])
	_turn(boss, 0)
	check(boss.skill_targets(0, enemy_boss.hex_coordinate).is_empty(), "首领相邻仍不能被抓取")

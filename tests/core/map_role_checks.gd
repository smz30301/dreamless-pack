extends "res://tests/core/map_fixture.gd"


func run() -> void:
	open_app(true, true, true, true)
	catalog()
	_throw_and_move_crate()
	_halberd_and_shadow()
	_rock_and_bone()
	_water_and_lightning()
	_mine_and_time()
	_medic_and_carter()
	finish()


func _throw_and_move_crate() -> void:
	var fight := open_map("M05:0", PAIRS[0], true)
	var jaw := fight.player_units[0]
	var enemy := fight.enemy_units[0]
	var first := Maps.point([5, 1])
	var crest := Maps.point([6, 1])
	var drop := Maps.point([7, 1])
	check(place(fight, jaw, first) and place(fight, enemy, crest), "铁颚测试有合法崖边站位")
	activate(fight, jaw)
	enemy.statuses.remove("braced")
	check(fight.cast(0, crest).is_empty() and fight.cast(1, crest, drop).is_empty()
		and int(fight.arena.spatial.state.metrics.falls) > 0, "铁颚抓投接入真实坠落")
	fight = open_map("M05:0", PAIRS[0])
	var mind := fight.player_units[1]
	var origin := Maps.point([3, 5])
	var landing := Maps.point([4, 5])
	place(fight, mind, Maps.point([3, 4]))
	activate(fight, mind)
	check(fight.cast(0, origin).is_empty() and fight.cast(1, origin, landing).is_empty(),
		"念隙使用正式举物和定点投掷")
	check(fight.grid.get_object_at(origin) == null and fight.grid.get_object_at(landing) != null
		and Catalog.crate_sources("M05", fight.grid).is_empty(), "木箱真实移动、原格可走、未虚领战利品")
	var saved := Save.read()
	check(saved.error.is_empty() and saved.payload.arena.spatial.crate_moves.size() == 1, "移动后的木箱纳入 V1 快照")
	app.show_home()
	app._resume()
	if not is_instance_valid(app.battle_view):
		check(false, "木箱恢复的战斗可继续")
		return
	fight = app.battle_view.battle
	check(fight.grid.get_object_at(landing) != null and fight.grid.crate_location(origin) == landing, "恢复后木箱保留同一奖励身份和新阻挡格")
	var crate := fight.grid.get_object_at(landing)
	crate.take_damage(crate.hp)
	check(Catalog.crate_sources("M05", fight.grid).size() == 1, "摧毁移走的木箱仍只生成一份原奖励")


func _halberd_and_shadow() -> void:
	var fight := open_map("M05:0", PAIRS[1], true)
	var halberd := fight.player_units[0]
	var shadow := fight.player_units[1]
	var enemy := fight.enemy_units[0]
	var crest := Maps.point([6, 1])
	place(fight, halberd, Maps.point([5, 1]))
	place(fight, enemy, crest)
	activate(fight, halberd)
	enemy.hp = enemy.max_hp
	check(fight.cast(0, crest).is_empty() and int(fight.special.flags(enemy).get("balance", 0)) > 0,
		"赤戟卫崖边突刺服从体型失衡规则")
	enemy.hp = enemy.max_hp
	check(fight.cast(1, crest).is_empty() and int(fight.arena.spatial.state.metrics.falls) > 0,
		"失衡目标被扫到合法崖下")
	fight = open_map("M05:0", PAIRS[1])
	shadow = fight.player_units[1]
	enemy = fight.enemy_units[0]
	var start := Maps.point([3, 1])
	var ledge := Maps.point([4, 1])
	var target := Maps.point([5, 1])
	place(fight, shadow, start)
	place(fight, enemy, target)
	activate(fight, shadow)
	var places := fight.movement_choices(0, target)
	check(fight.grid.get_shortest_path(start, ledge, 2).is_empty() and ledge in places
		and fight.cast(0, target, ledge).is_empty() and shadow.hex_coordinate == ledge, "影刃可沿一层崖边突袭")


func _rock_and_bone() -> void:
	var fight := open_map("M02:0", PAIRS[2])
	var priest := fight.player_units[1]
	var rock: Unit = fight.allies().filter(func(unit: Unit) -> bool: return unit.auxiliary == "rock")[0]
	var gate := Maps.point([4, 2])
	var plate := Maps.point([3, 2])
	check(fight.grid.is_blocked(gate), "窄口闸关闭时阻断岩伴寻路")
	var summoning := adjacent(fight, priest.hex_coordinate)
	activate(fight, priest)
	check(fight.cast(0, summoning).is_empty() and fight.grid.is_occupied(summoning), "骨灯祭司召唤真实占住窄口格")
	var dog := fight.player_units[0]
	var entry := adjacent(fight, plate)
	place(fight, dog, entry)
	activate(fight, dog)
	check(fight.act(Battle.Action.MOVE, plate).is_empty() and not fight.grid.is_blocked(gate),
		"踏板在小队含岩伴及骨犬时仍打开窄口")
	check(rock.is_alive() and fight.grid.is_occupied(rock.hex_coordinate), "岩伴占用合法格并与骨犬共用队列")


func _water_and_lightning() -> void:
	var fight := open_map("M07:0", PAIRS[3])
	var fire := fight.player_units[0]
	var thunder := fight.player_units[1]
	var valve := Maps.point([4, 1])
	var bridge := Maps.point([3, 2])
	place(fight, fire, Maps.point([4, 2]))
	fight.special.add_fire([[valve.x, valve.y]], true)
	var fire_key := "%d,%d" % [valve.x, valve.y]
	activate(fight, fire)
	check(fight.cast(1, valve).is_empty() and not fight.special.state.fire.has(fire_key) and fight.arena.spatial.state.hold_tide,
		"消防犬水扇灭火并触发真实延潮阀")
	var enemy := fight.enemy_units[0]
	place(fight, enemy, bridge)
	fight.special.landed(enemy)
	place(fight, thunder, Maps.point([2, 2]))
	activate(fight, thunder)
	check(int(fight.special.flags(enemy).wet) > 0 and fight.cast(1, bridge).is_empty()
		and int(fight.special.flags(enemy).get("wet", 0)) == 0, "雷核犬实际消耗桥面施加的潮湿")


func _mine_and_time() -> void:
	var fight := open_map("M05:0", PAIRS[4], true)
	var miner := fight.player_units[0]
	var pendulum := fight.player_units[1]
	var enemy := fight.enemy_units[0]
	var mine := Maps.point([5, 1])
	var crest := Maps.point([6, 1])
	place(fight, miner, Maps.point([4, 1]))
	place(fight, enemy, crest)
	activate(fight, miner)
	check(fight.cast(0, mine).is_empty(), "震矿工兵可在崖沿布雷")
	fight.round_number += 1
	fight._build_order()
	activate(fight, miner)
	var hp := enemy.hp
	check(fight.cast(1, mine).is_empty() and enemy.hp < hp and int(fight.arena.spatial.state.metrics.forced) > 0,
		"震矿爆破由爆心推下相邻崖沿")
	fight = open_map("M04:1", PAIRS[4], true)
	pendulum = fight.player_units[1]
	enemy = fight.enemy_units[0]
	place(fight, pendulum, Maps.point([2, 2]))
	place(fight, enemy, Maps.point([3, 2]))
	activate(fight, pendulum)
	fight.order.erase(enemy.stable_order)
	fight.order.insert(1, enemy.stable_order)
	var rounds := int(fight.arena.spatial.state.round)
	var queue_size := fight.order.size()
	enemy.statuses.remove("braced")
	check(fight.cast(0, enemy.hex_coordinate).is_empty() and fight.order.size() == queue_size
		and fight.order.find(enemy.stable_order) > 1 and int(fight.arena.spatial.state.round) == rounds,
		"钟摆师调整行动顺序而钟摆仍按轮推进")


func _medic_and_carter() -> void:
	var fight := open_map("M06:0", PAIRS[5])
	var medic := fight.player_units[0]
	var carter := fight.player_units[1]
	var lamp := Maps.point([5, 2])
	place(fight, carter, Maps.point([4, 2]))
	carter.hp = maxi(1, carter.max_hp - 8)
	var hp := carter.hp
	activate(fight, carter)
	check(fight.act(Battle.Action.MOVE, lamp).is_empty() and carter.hp == hp + 3, "卡特用普通移动实际使用驿站医灯")
	place(fight, medic, Maps.point([4, 2]))
	hp = carter.hp
	activate(fight, medic)
	check(fight.cast(0, lamp).is_empty() and carter.hp > hp, "灰袍医师在设施耗尽后继续按既有技能治疗")

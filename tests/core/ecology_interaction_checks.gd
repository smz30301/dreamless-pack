extends "res://tests/core/ecology_mechanism_checks.gd"


func run() -> void:
	open_app(true, true, true)
	_catalog()
	_grapple()
	_halberd()
	_auxiliaries()
	_medic()
	_fluid()
	_trap_and_time()
	_scout()
	_bosses()
	finish()


func _party(id: String, keys: Array) -> Battle:
	var selected := keys.map(func(key: String) -> Dictionary: return Specials.member(key))
	var battle := open_formation(id, selected)
	check(battle != null, "正式阵型 " + id + " 接受 " + "/".join(keys))
	if battle != null:
		arrange(battle)
	return battle


func _player(battle: Battle, index: int) -> void:
	battle.order.assign([index, 2, 3, 1 - index])
	battle.turn_index = 0
	for actor: Unit in battle.actors:
		actor.set_acting(actor.stable_order == index)
	battle.active().ap = 3


func _act(battle: Battle, slot: int, at: Vector2i) -> bool:
	if battle.skill_targets(slot, at).is_empty():
		return false
	if not battle.needs_destination(slot):
		return battle.cast(slot, at) == ""
	for destination: Vector2i in battle.movement_choices(slot, at):
		if not battle.grid.is_blocked(destination) and not battle.grid.is_hazard(destination):
			return battle.cast(slot, at, destination) == ""
	return false


func _grapple() -> void:
	var battle := _party("ecology_01", ["IRON_JAW", "MIND_GAP"])
	if battle == null:
		return
	var enemy := battle.enemy_units[0]
	_player(battle, 0)
	var held := enemy.hex_coordinate
	check(_act(battle, 0, held), "铁颚能抓住轻型盐牙夹客")
	_player(battle, 1)
	check(_act(battle, 1, held) and int(battle.special.state.links.get("grip_psychic", 0)) == 1,
		"念隙能消费对新敌人的友军抓取并真实投掷")
	for at: Vector2i in battle.grid.objects:
		var near := _safe_neighbor(battle, at)
		if near != Battle.INVALID_HEX:
			battle._move_actor(battle.player_units[1], near)
			check(_act(battle, 0, at), "念隙能在新阵容中操作现有场景木箱")
			break


func _halberd() -> void:
	var battle := _party("ecology_09", ["HALBERD", "SHADOW"])
	if battle == null:
		return
	_player(battle, 0)
	var heavy := battle.enemy_units[1]
	check(_act(battle, 0, heavy.hex_coordinate) and int(battle.special.flags(heavy).get("balance", 0)) == 0,
		"赤戟卫可击中新精英且新重型单位抵抗失衡")
	_player(battle, 1)
	var before := heavy.hp
	check(_act(battle, 0, heavy.hex_coordinate) and _act(battle, 2, heavy.hex_coordinate) and heavy.hp < before,
		"影刃武士对新精英实际完成突击与终式")


func _auxiliaries() -> void:
	var battle := _party("ecology_11", ["ROCK_TAMER", "BONE_PRIEST"])
	if battle == null:
		return
	var source := battle.enemy_units[0]
	var bone_hex := _safe_neighbor(battle, source.hex_coordinate)
	_player(battle, 1)
	check(_act(battle, 0, bone_hex), "新支援阵容允许骨犬占格入场")
	var rock := battle.actors[4]
	var bone := battle.actors[5]
	var targets := battle.allies().filter(func(unit: Unit) -> bool:
		return unit.is_alive() and not unit.auxiliary.is_empty())
	check(targets.size() == 2, "新敌人的共有目标池包含岩伴和骨犬")
	var far := battle.grid.get_movement_range(battle.player_units[0].hex_coordinate, 6)
	for at: Vector2i in far:
		if battle.grid.hex_distance(source.hex_coordinate, at) > 3 and not battle.grid.is_hazard(at):
			battle._move_actor(battle.player_units[0], at)
			break
	var before := bone.hp + rock.hp
	var plan: Dictionary = battle.arena._prepare(source)
	battle.arena.state.plans[String(source.name)] = plan
	battle.arena.end_player(battle.player_units[0])
	if not plan.is_empty():
		battle.arena.execute(source)
	check(bone.hp + rock.hp < before, "新敌人实际选择并命中辅助单位")


func _medic() -> void:
	var battle := open_formation("ecology_17", [Specials.member("ASH_MEDIC"), Specials.member("ROCK_TAMER")])
	check(battle != null, "正式阵型 ecology_17 接受 ASH_MEDIC/ROCK_TAMER")
	if battle == null:
		return
	var actor := battle.player_units[0]
	var enemy := battle.enemy_units[0]
	var reachable := battle.grid.get_movement_range(actor.hex_coordinate, actor.move_range_per_ap)
	var candidates := reachable.filter(func(at: Vector2i) -> bool:
		return not battle.grid.is_hazard(at) and not battle.arena.ecology.marks().has(at))
	check(not candidates.is_empty(), "医师周围有可布绊线的合法移动格")
	if candidates.is_empty():
		return
	var trap: Vector2i = candidates[0]
	check(battle.arena.ecology.tile(enemy, trap, "wire", 3), "尾信绳的实际绊线可布在现有棋盘")
	_player(battle, 0)
	check(battle.act(Battle.Action.MOVE, trap) == "" and actor.statuses.has("bleeding"), "踩踏新绊线实际流血")
	check(_act(battle, 0, actor.hex_coordinate) and not actor.statuses.has("bleeding"), "灰袍医师实际处理新敌人流血")


func _fluid() -> void:
	var battle := _party("ecology_19", ["ASH_FIRE", "THUNDER"])
	if battle == null:
		return
	var enemy := battle.enemy_units[1]
	var source := battle.player_units[0]
	var target := battle.arena._prepare(enemy)
	if target.is_empty():
		check(false, "炭絮工蜂无法生成火线")
		return
	battle.arena.state.plans[String(enemy.name)] = target
	battle.arena.end_player(source)
	battle.arena.execute(enemy)
	var had: int = battle.special.state.fire.size()
	var line := battle.grid.get_hex_line(source.hex_coordinate, enemy.hex_coordinate)
	_player(battle, 0)
	var aimed := line[1] if line.size() > 1 else enemy.hex_coordinate
	check(had > 0 and _act(battle, 1, aimed) and battle.special.state.fire.size() < had,
		"消防犬可扑灭新敌人的真实地格火焰")
	_player(battle, 1)
	check(_act(battle, 0, enemy.hex_coordinate) and _act(battle, 1, enemy.hex_coordinate)
		and int(battle.special.state.links.get("water_thunder", 0)) > 0, "雷核犬实际消耗新敌人身上的潮湿")


func _trap_and_time() -> void:
	var battle := _party("ecology_14", ["DEMOLITION", "PENDULUM"])
	if battle == null:
		return
	var tank := battle.enemy_units[1]
	var tile := _safe_neighbor(battle, tank.hex_coordinate)
	_player(battle, 0)
	check(_act(battle, 0, tile) and not battle.special.state.mines.is_empty(), "新重装阵容旁实际布雷")
	battle.special.begin(tank)
	check(battle.special.state.mines.is_empty(), "卡栓鼋拆除邻格布雷")
	battle = _party("ecology_01", ["DEMOLITION", "PENDULUM"])
	if battle == null:
		return
	var target := battle.enemy_units[0]
	var mine_hex := _safe_neighbor(battle, target.hex_coordinate)
	_player(battle, 0)
	check(_act(battle, 0, mine_hex), "新敌人接近前可按合法格布下延时地雷")
	var mine_key := "%d,%d" % [mine_hex.x, mine_hex.y]
	var mine: Dictionary = battle.special.state.mines.get(mine_key, {})
	if not mine.is_empty():
		battle._move_actor(target, mine_hex)
		battle._landing(target)
		check(battle.special.state.mines.has(mine_key) and int(mine.armed) > battle.round_number,
			"未到时引信不会因新敌人踩过提前爆炸")
	_player(battle, 1)
	var position := battle.order.find(target.stable_order)
	check(_act(battle, 0, target.hex_coordinate) and battle.order.find(target.stable_order) > position
		and battle.order.size() == 4, "钟摆师只移动尚未行动的新敌人且队列不重复")
	check(not mine.is_empty() and int(mine.get("armed", 0)) == battle.round_number and battle.special.state.links.has("mine_time"),
		"迟滞新敌人实际点燃工兵的未到时引信")
	var previous := target.hp
	battle.special.landed(target)
	check(not battle.special.state.mines.has(mine_key) and target.hp < previous, "引信点燃后真实爆炸且消耗唯一记录")


func _scout() -> void:
	var battle := _party("ecology_01", ["CARTER", "ASH_FIRE"])
	if battle == null:
		return
	_player(battle, 0)
	var opponent := battle.enemy_units[0]
	check(battle.skill_at(0, 0).id == "arcane_bolt" and _act(battle, 0, opponent.hex_coordinate),
		"卡特仍以通用技能攻击新敌人")


func _bosses() -> void:
	for id in ["ecology_clock", "ecology_furnace"]:
		var battle := _party(id, ["CARTER", "ASH_FIRE"])
		if battle == null:
			continue
		var enemy := battle.enemy_units[0]
		enemy.take_damage(ceili(enemy.max_hp * 0.51))
		check(int(battle.arena.state.phase) == 2 and enemy.max_hp >= 120, id + " 保留原首领相变与生命")
		battle.round_number = int(battle.arena.state.transition_until) + 1
		var plan: Dictionary = battle.arena._prepare(enemy)
		check(not String(plan.get("aide", "")).is_empty(), id + " 预警公开二阶段同伴协同")
		if plan.is_empty():
			continue
		battle.round_number = maxi(int(plan.not_before), battle.round_number)
		battle.arena.state.plans[String(enemy.name)] = plan
		battle.arena.end_player(battle.player_units[0])
		battle.arena.execute(enemy)
		var benefit: bool = (enemy.statuses.has("guard") if enemy.template_id == "B01" else (
			not plan.get("embers", []).is_empty() and battle.special.markers().size() > 0))
		check(benefit and battle.arena.ecology.state.links.has("boss/" + enemy.template_id), id + " 同伴提供真实护盾或新增火格")


func _safe_neighbor(battle: Battle, origin: Vector2i) -> Vector2i:
	for at: Vector2i in battle.grid.get_hex_neighbors(origin):
		if not battle.grid.is_blocked(at) and not battle.grid.is_hazard(at):
			return at
	return Battle.INVALID_HEX

extends "res://tests/core/core_fixture.gd"

const Catalog = preload("res://run/core_demo_catalog.gd")
const Ecology = preload("res://run/core_ecology_catalog.gd")
const Adventure = preload("res://run/core_adventure.gd")
const Route = preload("res://run/core_route.gd")
const Specials = preload("res://run/core_special_catalog.gd")
const CANONICAL := [
	"ecology_01", "ecology_02", "ecology_03", "ecology_04", "ecology_05", "ecology_06", "ecology_07",
	"ecology_08", "ecology_09", "ecology_10", "ecology_11", "ecology_12", "ecology_13", "ecology_14",
	"ecology_15", "ecology_16", "ecology_17", "ecology_18", "ecology_19", "ecology_20",
	"ecology_clock", "ecology_furnace",
]

var proposals := {}
var completed_links := {}
var witnessed := {}
var members := [Specials.member("CARTER"), Specials.member("SHADOW")]


func run() -> void:
	open_app(true, true, true)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0] == "restore":
		_restore()
		finish()
		return
	_catalog()
	for id: String in Ecology.data().encounters:
		if id not in ["ecology_clock", "ecology_furnace"] and proposals.has(id):
			var layout: Dictionary = Ecology.data().encounters[id]
			for index in layout.enemies.size():
				await _probe(id, index)
	check(witnessed.size() == 40, "40 种独立机制完成正向触发")
	check(completed_links.size() == 12, "12 组实际配对全部触发协同")
	print("P4_TRIGGERS ", JSON.stringify(witnessed))
	print("P4_LINKS ", JSON.stringify(completed_links))
	finish()


func _catalog() -> void:
	var legacy := {}
	var changed := false
	for seed_value in range(1, 240):
		var data := legacy_routes(Adventure.create(seed_value, members, {}, {}, true, true))
		for graph: Dictionary in data.run.demo.routes.values():
			for node: Dictionary in graph.nodes.values():
				if not node.has("p4_base"):
					continue
				var id: String = node.content
				changed = changed or id != node.p4_base
				var setup := Catalog.encounter(id)
				for key: String in setup.enemies:
					if Catalog.arenas().enemies.has(key):
						legacy[key] = true
				if Ecology.data().encounters.has(id) and id in CANONICAL and not proposals.has(id):
					proposals[id] = {"seed": seed_value, "node": node.id, "chapter": graph.chapter}
		if proposals.size() == CANONICAL.size() and legacy.size() >= 18:
			break
	var control := Adventure.create(2235, members, {}, {}, true, true)
	check(control.run.demo.routes == Adventure.create(2235, members, {}, {}, true, true).run.demo.routes, "同 Seed 三章敌人阵型可重现")
	check(changed and proposals.size() == 22, "兼容旧路线覆盖 20 个生态阵型与两场首领变式")
	check(range(1, 17).all(func(index: int) -> bool: return legacy.has("EN%02d" % index)), "兼容旧路线能生成原有 16 种普通敌人")


func open_formation(id: String, team: Array = []) -> Battle:
	var marker: Dictionary = proposals[id]
	var data := legacy_routes(Adventure.create(int(marker.seed), members if team.is_empty() else team, {}, {}, true, true))
	data = Adventure.apply(data, "starting", {"id": "R08"}).payload
	var demo: Dictionary = data.run.demo
	demo.chapter = marker.chapter
	var graph := Route.current(demo)
	var node: Dictionary = graph.nodes[marker.node]
	for previous: Dictionary in graph.nodes.values():
		if node.id in previous.next:
			demo.current = previous.id
			demo.completed[previous.id] = true
			break
	var chosen := Adventure.apply(data, "enter", {"id": node.id})
	if chosen.error != "" or Save.commit(chosen.payload) != OK:
		return null
	app.show_home()
	app._resume()
	return app.battle_view.battle if is_instance_valid(app.battle_view) else null


func arrange(battle: Battle) -> void:
	var positions: Array[Vector2i] = []
	var grid := battle.grid
	for at: Vector2i in grid.cells:
		if not grid.cells[at].walkable or grid.is_hazard(at) or grid.get_object_at(at) != null:
			continue
		var neighbors := grid.get_hex_neighbors(at).filter(func(cell: Vector2i) -> bool:
			return grid.cells.has(cell) and grid.cells[cell].walkable and not grid.is_hazard(cell) and grid.get_object_at(cell) == null)
		if neighbors.size() >= 4:
			positions = [at, neighbors[0], neighbors[2], neighbors[3]]
			break
	if positions.is_empty():
		check(false, "未找到棋盘上的合法验证位置")
		return
	for unit: Node in battle.actors:
		if unit.is_alive():
			grid.set_occupied(unit.hex_coordinate, false)
	for index in 4:
		var unit := battle.actors[index]
		unit.hex_coordinate = positions[index]
		unit.position = grid.hex_to_pixel(positions[index])
		grid.set_occupied(positions[index], true)
	for index in range(4, battle.actors.size()):
		var unit := battle.actors[index]
		if not unit.is_alive():
			continue
		for at: Vector2i in grid.get_hex_neighbors(positions[0]):
			if not grid.is_blocked(at):
				unit.hex_coordinate = at
				unit.position = grid.hex_to_pixel(at)
				grid.set_occupied(at, true)
				break


func _turn(battle: Battle, first: int) -> void:
	var last := 3 if first == 2 else 2
	battle.turn_index = 0
	battle.order.assign([first, 0, 1, last] if first >= 2 else [0, 1, 2, 3])
	for unit: Node in battle.actors:
		unit.set_acting(unit.stable_order == first)


func _probe(id: String, index: int) -> void:
	var battle := open_formation(id)
	var spec_id: String = Ecology.data().encounters[id].enemies[index]
	check(battle != null, spec_id + " 从真实已生成的路线进入战斗")
	if battle == null:
		return
	var defender := battle.enemy_units[index]
	var key := String(defender.name)
	var row := Ecology.enemy(spec_id)
	var elite := String(row.get("role", "")) == "精英"
	var hp_low: int = maxi(75 if elite else 25, int(row.hp) - 5)
	var hp_high: int = mini(100 if elite else 85, int(row.hp) + 5)
	check(defender.max_hp in range(hp_low, hp_high + 1) and defender.stable_order in battle.order,
		spec_id + " 生命浮动和统一先攻")
	var origin_steps := battle.grid.get_movement_range(defender.hex_coordinate, defender.move_range_per_ap)
	var moved_at_start := false
	if not origin_steps.is_empty():
		var step: Vector2i = origin_steps[0]
		battle._move_actor(defender, step)
		battle._landing(defender)
		moved_at_start = defender.hex_coordinate == step and battle.grid.is_occupied(step)
	check(moved_at_start, spec_id + " 从正式出生格能够步行并占格")
	arrange(battle)
	if row.op == "tow":
		_prepare_tow(battle)
	_turn(battle, defender.stable_order)
	var available := battle.player_units.filter(func(unit: Unit) -> bool:
		return battle._attack_reason(defender, unit.hex_coordinate).is_empty())
	var basic_hit := false
	if not available.is_empty():
		var goal: Unit = available[0]
		goal.statuses.remove("guard")
		var original := goal.hp
		battle._attack(defender, goal.hex_coordinate)
		basic_hit = goal.hp < original
		goal.hp = original
	check(basic_hit, spec_id + " 能完成合法普攻")
	var other := battle.enemy_units[1 - index]
	var fresh: Dictionary = battle.arena._prepare(defender) if row.role == "精英" else {}
	defender.hp = ceili(defender.max_hp * 0.48)
	other.hp = ceili(other.max_hp * 0.5)
	other.statuses.apply("weak", "fixture")
	for unit: Node in battle.player_units:
		unit.statuses.remove("braced")
		unit.statuses.apply("guard", "fixture")
		battle.arena.ecology.record(unit).moved = 3
		battle.special.flags(unit).wet = 2
	battle.arena.state.plans.clear()
	var intent: Dictionary = battle.arena._prepare(defender)
	check(not intent.is_empty(), spec_id + " 生成专属行动条件")
	if intent.is_empty():
		return
	if row.role == "精英":
		check(int(fresh.get("phase", 0)) == 1 and int(intent.get("phase", 0)) == 2,
			spec_id + " 同一精英跨半血发生变阵")
	battle.arena.state.plans[key] = intent
	check(battle.visible_intents().get(key, "").contains(row.intent), spec_id + " Intent 由实际 HUD 读取")
	var old := battle.arena.ecology
	var aimed: Node = old.unit(intent.target)
	if row.op == "mute" and aimed != null:
		old.skill_used(aimed)
	battle.arena.end_player(battle.player_units[0])
	battle.arena.execute(defender)
	var verified: bool = old.state.triggered.has(spec_id)
	check(verified, spec_id + " 专属机制真正执行 " + String(row.op))
	if verified:
		witnessed[spec_id] = String(row.op)
	if row.op in ["nest", "sentinel"]:
		check(battle.enemy_units.filter(func(unit: Unit) -> bool:
			return unit.template_id == intent.reserve and unit.is_alive()).size() == 1 and battle.arena._prepare(defender).is_empty(),
			spec_id + " 召唤上限锁住后续孵化")
	completed_links.merge(old.state.links, true)
	var link: String = String(Ecology.data().encounters[id].link)
	var pair: Dictionary = Ecology.data().relations.get(link, {})
	if pair.get("leader", "") == spec_id:
		var linked: int = int(old.state.links.get(link, 0))
		old._support_link(defender, aimed)
		check(linked == 1 and int(old.state.links[link]) == linked, link + " 同轮重复行动不会再触发协同")
		old.record(defender).erase("link_round")
		other.statuses.apply("disrupted", "fixture")
		old._support_link(defender, aimed)
		check(int(old.state.links[link]) == linked, link + " 搭档被扰乱时协同中止")
		other.statuses.remove("disrupted")
	if defender.is_alive():
		battle.arena.state.plans[key] = intent.duplicate(true)
		defender.statuses.apply("disrupted", "fixture")
		var start: int = int(old.state.counters.get(spec_id, 0))
		battle.arena.execute(defender)
		check(int(old.state.counters.get(spec_id, 0)) == start + 1 and not battle.arena.state.plans.has(key),
			spec_id + " 现有扰乱能取消意图")
		defender.statuses.remove("disrupted")
		var target: Node = battle.player_units[0]
		var cells := battle.grid.get_movement_range(defender.hex_coordinate, defender.move_range_per_ap)
		if not cells.is_empty():
			var destination: Vector2i = cells[0]
			battle._move_actor(defender, destination)
			battle._landing(defender)
			check(defender.hex_coordinate == destination, spec_id + " 六边格合法移动")
		if defender.is_alive():
			var before: int = defender.hp
			battle._attack(target, defender.hex_coordinate)
			check(defender.hp < before, spec_id + " 真实伤害结算")
	_turn(battle, 0)
	battle.committed.emit()
	var saved := Save.read()
	check(saved.error == "" and saved.payload.arena.ecology.triggered == old.state.triggered,
		spec_id + " V1 持久化具名机制")
	var checkpoint := OS.get_environment("DOGDUNGEON_P4_CHECKPOINT")
	if spec_id == "EC34" and not checkpoint.is_empty():
		var file := FileAccess.open(checkpoint, FileAccess.WRITE)
		file.store_string(FileAccess.get_file_as_string(Save.PATH))
		file.close()
	app.show_home()
	app._resume()
	check(is_instance_valid(app.battle_view) and app.battle_view.battle.arena.ecology.state.triggered == saved.payload.arena.ecology.triggered,
		spec_id + " 从正式继续入口恢复")
	if not is_instance_valid(app.battle_view):
		return
	battle = app.battle_view.battle
	for unit: Node in battle.enemy_units:
		if unit.is_alive():
			unit.take_damage(unit.hp)
	battle._finish()
	await process_frame
	var reward := Save.read()
	var settlement: Dictionary = reward.payload.get("settlement", {})
	check(reward.error == "" and settlement.get("result", {}).get("outcome") == "victory"
		and not settlement.get("rewards", []).is_empty(), spec_id + " 死亡后复用正式结算和掉落")


func _restore() -> void:
	var saved := Save.read()
	app._resume()
	check(is_instance_valid(app.battle_view), "生态战斗跨进程恢复")
	if not is_instance_valid(app.battle_view):
		return
	var battle := app.battle_view.battle
	check(battle.arena.ecology.state == saved.payload.arena.ecology, "生态陷阱、反制计数和冷却相同")
	check(battle.visible_intents() == saved.payload.intents, "锁定 Intent 跨进程保持不变")
	var marks := battle.arena.ecology.marks()
	var traps := marks.keys().filter(func(tile: Vector2i) -> bool: return marks[tile] == "针")
	check(not traps.is_empty(), "恢复后存活的毒刺仍有棋盘标志")
	if traps.is_empty():
		return
	var trap: Vector2i = traps[0]
	var occupant: Unit = battle.unit_at(trap)
	var target: Unit = occupant if occupant in battle.player_units else battle.player_units[0]
	if occupant == null:
		battle._move_actor(target, trap)
	elif occupant != target:
		var exits := battle.grid.get_movement_range(occupant.hex_coordinate, occupant.move_range_per_ap)
		check(not exits.is_empty(), "恢复的毒刺格可由队员进入")
		if exits.is_empty():
			return
		battle._move_actor(occupant, exits[0])
		battle._move_actor(target, trap)
	var hp := target.hp
	target.statuses.remove("guard")
	battle.arena.ecology.begin(target)
	check(not battle.arena.ecology.marks().has(trap) and target.hp < hp
		and target.statuses.has("vulnerable"), "恢复后的毒刺在回合开始真实结算一次")


func _prepare_tow(battle: Battle) -> void:
	var grid := battle.grid
	var legal: Array = grid.cells.keys().filter(func(at: Vector2i) -> bool:
		return grid.cells[at].walkable and not grid.is_hazard(at) and grid.get_object_at(at) == null)
	for at: Vector2i in legal:
		for line: Vector2i in grid.DIRECTIONS:
			var target := at + line * 2
			if target not in legal or at + line not in legal:
				continue
			var others := legal.filter(func(cell: Vector2i) -> bool:
				return cell not in [at, at + line, target] and grid.hex_distance(cell, at) > 2)
			var near := legal.filter(func(cell: Vector2i) -> bool:
				return cell not in [at, at + line, target] and grid.hex_distance(cell, at) == 1)
			if others.is_empty() or near.is_empty():
				continue
			for unit: Node in battle.actors:
				if unit.is_alive():
					grid.set_occupied(unit.hex_coordinate, false)
			var placements: Array = [target, others[0], at, near[0]]
			for index in 4:
				var unit := battle.actors[index]
				unit.hex_coordinate = placements[index]
				unit.position = grid.hex_to_pixel(unit.hex_coordinate)
				grid.set_occupied(unit.hex_coordinate, true)
			return

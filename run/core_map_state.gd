extends RefCounted

const Maps = preload("res://run/core_map_catalog.gd")

var battle: Node:
	get: return owner.get_ref()
var owner: WeakRef
var definition: Dictionary
var variant: Dictionary
var profile: Dictionary
var state: Dictionary


func _init(controller: Node, settings: Dictionary, saved: Dictionary) -> void:
	owner = weakref(controller)
	profile = settings
	definition = Maps.data().maps[profile.map]
	variant = definition.variants[int(profile.layout)]
	state = saved.duplicate(true) if not saved.is_empty() else {
		"profile": profile.duplicate(true), "phase": int(variant.get("shift", 0)), "round": 0, "hold_tide": false,
		"used": {}, "crate_moves": {}, "progress": 0, "complete": false, "metrics": {
			"moved": 0, "elevated": 0, "mechanism": 0, "forced": 0, "falls": 0, "tides": 0, "objective": 0,
		},
	}
	battle.grid.configure_spatial(definition, Maps.data().height)
	if not state.has("crate_moves"):
		state.crate_moves = {}
	for row: Array in state.crate_moves.values():
		var start := Vector2i(int(row[0]), int(row[1]))
		var finish := Vector2i(int(row[2]), int(row[3]))
		battle.grid.relocate_crate(start, finish)


func transport_crate(object: Node2D, to: Vector2i) -> bool:
	var from: Vector2i = object.hex_coordinate
	var origin: Vector2i = object.get_meta("crate_origin", from)
	if not battle.grid.relocate_crate(from, to):
		return false
	state.crate_moves["%d,%d" % [origin.x, origin.y]] = [origin.x, origin.y, to.x, to.y]
	count("mechanism")
	battle._note("念动力移走木箱，旧落脚格重新可走。")
	return true


func count(metric: String, amount: int = 1) -> void:
	state.metrics[metric] = int(state.metrics[metric]) + amount


func round_started() -> void:
	var now: int = battle.round_number
	if int(state.round) >= now:
		refresh()
		return
	if int(state.round) > 0:
		_complete_round()
		if definition.has("bridge"):
			if state.hold_tide:
				state.hold_tide = false
			else:
				state.phase = 1 - int(state.phase)
				count("tides")
		_pulse()
	state.round = now
	refresh()


func _complete_round() -> void:
	match String(variant.goal):
		"control":
			var tiles := cells(variant.cells)
			var allies: bool = battle.player_units.any(func(unit: Node) -> bool: return unit.is_alive() and unit.hex_coordinate in tiles)
			var foes: bool = battle.enemy_units.any(func(unit: Node) -> bool: return unit.is_alive() and unit.hex_coordinate in tiles)
			state.progress = int(state.progress) + 1 if allies and not foes else 0
			if int(state.progress) >= int(variant.limit):
				_complete("已控制目标区。")
		"hold":
			state.progress = mini(int(variant.limit), int(state.progress) + 1)
			if int(state.progress) >= int(variant.limit):
				_complete("已坚守指定回合。")


func _complete(message: String) -> void:
	if not state.complete:
		state.complete = true
		count("objective")
		battle._note(message)


func cells(raw: Array) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for point: Array in raw:
		result.append(Maps.point(point))
	return result


func _lane(round_number: int) -> Dictionary:
	var lanes: Array = definition.fixture.get("lanes", [])
	return {} if lanes.is_empty() else lanes[posmod(round_number + int(variant.get("shift", 0)) - 2, lanes.size())]


func _pulse() -> void:
	var lane := _lane(battle.round_number)
	if lane.is_empty() or _pulse_off(lane.id, battle.round_number):
		return
	var area := cells(lane.cells)
	var changed := false
	for unit: Node in battle.actors:
		if not unit.is_alive() or not unit.hex_coordinate in area:
			continue
		unit.take_damage(int(definition.fixture.damage))
		if unit.is_alive() and definition.fixture.get("heat", false):
			unit.statuses.apply("weak", "furnace")
		changed = true
	if changed:
		count("mechanism")
		battle._note(_pulse_label() + "扫过预警区域。")


func _pulse_label() -> String:
	return str(definition.fixture.get("label", "火线" if definition.fixture.get("heat", false) else "钟摆"))


func _pulse_off(id: String, round_number: int) -> bool:
	return int(battle.arena.state.switches.get(id, 0)) >= round_number


func tide_hold() -> void:
	if definition.has("bridge") and not state.hold_tide and int(state.used.get("tide", -3)) + 3 <= battle.round_number:
		state.used.tide = battle.round_number
		state.hold_tide = true
		count("mechanism")
		refresh()


func damp(at: Vector2i) -> bool:
	if not definition.has("bridge"):
		return false
	return at in cells(definition.bridge[0]) or at in cells(definition.bridge[1])


func enemy_position_score(unit: Node, at: Vector2i) -> int:
	var score: int = battle.grid.elevation(at) if unit.attack_range >= 3 else int(battle.grid.is_cover(at))
	if definition.fixture.get("kind") == "clinic" and Maps.point(definition.fixture.at) == at and unit.hp < unit.max_hp:
		score += 2
	if variant.goal == "control" and at in cells(variant.cells):
		score += 1
	var next := _lane(battle.round_number + 1)
	if not next.is_empty() and not _pulse_off(next.id, battle.round_number + 1) and at in cells(next.cells):
		score -= 3
	return score


func refresh() -> void:
	var grid: Node = battle.grid
	var markers := marks()
	if definition.has("bridge"):
		grid.submerged.assign(cells(definition.bridge[1 - int(state.phase)]))
	for tile: Vector2i in markers:
		var cell: Node = grid.cells[tile]
		cell.mechanism_marker = markers[tile][0]
		cell.mechanism_hint = markers[tile][1]
		cell.queue_redraw()


func marks() -> Dictionary:
	var result := {}
	for tile: Vector2i in cells(variant.cells):
		result[tile] = ["◎", goal_label()]
	if definition.has("bridge"):
		for tile: Vector2i in cells(definition.bridge[int(state.phase)]):
			result[tile] = ["桥", "桥面可通行。本轮延潮。"] if state.hold_tide else ["!潮", "下一轮淹没。桥上可沿任一岸撤离。"]
		for tile: Vector2i in cells(definition.bridge[1 - int(state.phase)]):
			result[tile] = ["潮", "当前水面，不能进入与落地。下次换潮开放。"]
	var lane := _lane(battle.round_number + 1)
	if not lane.is_empty() and not _pulse_off(lane.id, battle.round_number + 1):
		var marker := str(definition.fixture.get("label", "炉" if definition.fixture.get("heat", false) else "钟"))
		for tile: Vector2i in cells(lane.cells):
			result[tile] = ["!" + marker.left(1), "下轮开场%s扫过此处，敌我均会受伤。" % _pulse_label()]
	if definition.fixture.has("at"):
		var site := Maps.point(definition.fixture.at)
		var label: String = {"lantern": "灯", "clinic": "医", "tide": "阀"}.get(definition.fixture.kind, "")
		if not label.is_empty():
			var hint: String = {"lantern": "每轮先到的单位获得站位护盾。", "clinic": "首位受伤单位恢复生命，敌我均可。", "tide": "步行踏入前先看水位。此阀延后一轮换潮。"}.get(definition.fixture.kind, "")
			result[site] = [label, hint]
	return result


func landed(unit: Node, distance: int, forced: bool) -> void:
	if distance > 0:
		if forced:
			count("forced")
		elif not unit.enemy:
			count("moved", distance)
	if not unit.is_alive() or distance == 0:
		return
	if not unit.enemy and battle.grid.elevation(unit.hex_coordinate) > 0:
		count("elevated")
	var at: Vector2i = unit.hex_coordinate
	var fixture: Dictionary = definition.fixture
	if fixture.has("at") and Maps.point(fixture.at) == at:
		match String(fixture.kind):
			"lantern":
				if int(state.used.get("lantern", 0)) != battle.round_number:
					unit.statuses.apply("guard", "lantern")
					state.used.lantern = battle.round_number
					count("mechanism")
			"clinic":
				if not state.used.has("clinic") and unit.hp < unit.max_hp:
					unit.hp = mini(unit.max_hp, unit.hp + int(fixture.power))
					state.used.clinic = 1
					count("mechanism")
					battle._note("%s使用医灯恢复生命。" % unit.display_name)
			"tide": tide_hold()
	if unit.enemy or not unit.auxiliary.is_empty() or state.complete:
		return
	var targets := cells(variant.cells)
	match String(variant.goal):
		"facility":
			if at in targets:
				_complete("已关闭目标设施。")
				count("mechanism")
				battle.arena.mechanism_used(unit)
		"relay":
			if at == targets[0] and int(state.progress) == 0:
				state.progress = battle.round_number
				battle._note("已完成交接，下一轮可返回撤离格。")
			elif at == targets[1] and int(state.progress) > 0 and int(state.progress) < battle.round_number:
				_complete("已完成交接并撤回。")


func goal_label() -> String:
	if state.complete:
		return "目标已完成"
	match String(variant.goal):
		"control": return "控制目标区 · 轮末占领且无敌人 %d/%d" % [state.progress, variant.limit]
		"facility": return "关闭设施 · 犬队踏入标记格"
		"hold": return "坚守 · %d/%d 轮" % [state.progress, variant.limit]
		"relay": return "交接完成 · 下一轮踏回撤离格" if int(state.progress) > 0 else "交接 · 先到接应格，再于后续轮撤回"
		_: return "目标 · 歼灭敌人"


func display() -> String:
	var extra := ""
	if definition.has("bridge"):
		extra = " · 延潮一轮" if state.hold_tide else (" · 北桥开放" if int(state.phase) == 0 else " · 南桥开放")
	return "%s · %s%s" % [variant.name, goal_label(), extra]

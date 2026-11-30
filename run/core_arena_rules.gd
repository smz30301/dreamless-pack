extends RefCounted

const Catalog = preload("res://run/core_demo_catalog.gd")
const Field = preload("res://battlefields/battlefield_data.gd")
const Mechanisms = preload("res://battlefields/battlefield_mechanisms.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Relics = preload("res://run/core_relics.gd")
const EcologyBattle = preload("res://run/core_ecology_battle.gd")
const MapState = preload("res://run/core_map_state.gd")
const INVALID := Vector2i(999, 999)

var battle: Node
var config: Dictionary
var map: Dictionary
var state: Dictionary
var ecology: EcologyBattle
var spatial: MapState
var fixed_mechanism: Catalog.FixedMechanism


func _init(controller: Node, settings: Dictionary, saved: Dictionary = {}) -> void:
	battle = controller
	config = settings
	map = Catalog.battle_map(settings.map, settings.get("p5", {}))
	state = saved.duplicate(true) if not saved.is_empty() else {
		"plans": {}, "phase": 1, "transition_until": 0, "turns_done": 0,
		"open_gates": [], "switches": {}, "temporary_spikes": {}, "tide_flip": 0,
		"rescue_round": 0, "rescued": false, "brood_spawned": false, "first_panic": false,
		"first_death": false, "kill_round": 0, "last_action": {}, "banked_ap": {},
		"unit_flags": {}, "waiting_order": false, "decoy": {}, "crossed": [],
		"relic_flags": {}, "defer_pending": {},
	}
	battle.grid.arena_units = battle.actors
	battle.grid.configure(Catalog.points(map.get("raised", [])), Catalog.points(map.get("ramps", [])))
	battle.grid.pass_allies = owns("R03")
	if Catalog.is_fixed_map(config.map):
		fixed_mechanism = Catalog.FixedMechanism.new()
		fixed_mechanism.bind(Catalog.special_definition(config.map).mechanism, battle.grid)
	if config.has("p4") or (fixed_mechanism != null and config.enemies.any(
			func(id: String) -> bool: return not Catalog.Ecology.enemy(id).is_empty())):
		ecology = EcologyBattle.new(self, saved.get("ecology", {}))
	if config.has("p5"):
		spatial = MapState.new(controller, config.p5, saved.get("spatial", {}))


func owns(id: String) -> bool:
	return Relics.enabled(config.relics, id)


func _flag(key: String) -> bool:
	return bool(state.get("relic_flags", {}).get(key, false))


func _set_flag(key: String) -> void:
	var flags: Dictionary = state.get("relic_flags", {})
	flags[key] = true
	state.relic_flags = flags


func anchor_after_displacement(unit: Node) -> void:
	if not unit.relic_anchor or unit.relic_anchor_used:
		return
	unit.relic_anchor_used = true
	unit.statuses.apply("braced", "R13")
	battle._note("反牵铆钉触发，%s获得锚定。" % unit.display_name)


func heal_item_used(actor: Node, target: Node, healing: int) -> void:
	if not owns("R16") or _flag("heal_item_used") or healing <= 0 or actor == target:
		return
	var before: int = target.hp - healing
	if before * 2 >= target.max_hp:
		return
	target.remove_stress(5)
	_set_flag("heal_item_used")
	battle._note("余粮封签触发，%s压力 −5。" % target.display_name)


func mechanism_used(unit: Node) -> void:
	if not owns("R15") or unit.enemy or _flag("mechanism_used"):
		return
	unit.remove_stress(10)
	_set_flag("mechanism_used")
	battle._note("哑铃塞触发，%s压力 −10。" % unit.display_name)


func attach(unit: Node, carry: Dictionary = {}) -> void:
	if unit.enemy:
		if unit.template_id in Catalog.BOSS_IDS:
			unit.damaged.connect(_boss_damaged.bind(unit))
		return
	var id := String(unit.get_meta("persistent_dog_id", ""))
	unit.special_id = config.special.get(id, "")
	unit.low_hp_percent = 20 if owns("R04") else 30
	unit.relic_damage = Relics.enabled(config.relics, "R09", id)
	unit.relic_guard = Relics.enabled(config.relics, "R10", id)
	unit.relic_climb = Relics.enabled(config.relics, "R11", id)
	unit.relic_calm = Relics.enabled(config.relics, "R12", id)
	unit.relic_anchor = Relics.enabled(config.relics, "R13", id)
	unit.statuses.reject_guard = unit.special_id == "MAGNET"
	unit.core_panic.connect(_on_panic.bind(unit))
	var key := String(unit.name)
	var current: Dictionary = state.unit_flags.get(key, {})
	if current.is_empty():
		current = carry.get("unit_flags", {}).get(key, {})
	unit.statuses.guard_power = int(current.get("guard", 2))
	unit.relic_damage_used = bool(current.get("damage_used", false))
	unit.relic_anchor_used = bool(current.get("anchor_used", false))
	unit.quick_climb = bool(current.get("quick_climb", false))


func snapshot() -> Dictionary:
	for unit: Node in battle.player_units:
		state.unit_flags[String(unit.name)] = {"guard": unit.statuses.guard_power,
			"damage_used": unit.relic_damage_used, "anchor_used": unit.relic_anchor_used,
			"quick_climb": unit.quick_climb}
	if ecology != null:
		state.ecology = ecology.state
	if fixed_mechanism != null:
		state.fixed_map = fixed_mechanism.snapshot()
	if spatial != null:
		state.spatial = spatial.state
	return state.duplicate(true)


func start() -> void:
	for player: Node in battle.player_units:
		if not player.is_alive():
			continue
		player.add_stress(5, "room")
		if config.debt > 0:
			player.add_stress(5, "debt")
		if owns("R08"):
			player.statuses.apply("braced", "R08", 1)
	if owns("R08"):
		battle._note("门槛布为存活队员施加锚定。")


func prepare_round() -> void:
	var previous: Array = state.temporary_spikes.keys()
	for label: String in previous:
		if int(state.temporary_spikes[label]) <= battle.round_number:
			state.temporary_spikes.erase(label)
			var hex := _parse_key(label)
			battle.grid.set_terrain(hex, battle.grid.battlefield_data.terrain_placements.get(hex, "floor"))
	_sync_ground()
	if fixed_mechanism != null:
		fixed_mechanism.advance(battle.round_number)
		fixed_mechanism.mark_warnings()
	if spatial != null:
		spatial.round_started()
	if ecology != null:
		ecology.round_started()
	if not state.decoy.is_empty() and state.decoy.until < battle.round_number:
		state.decoy = {}
	for enemy: Node in battle.enemy_units:
		var key := String(enemy.name)
		if not enemy.is_alive() or state.plans.has(key):
			continue
		var plan := _prepare(enemy)
		if not plan.is_empty():
			state.plans[key] = plan
	var conduct: bool = battle.player_units.any(func(unit: Node) -> bool: return unit.is_alive() and unit.special_id == "CONDUCTOR")
	state.waiting_order = conduct and battle.player_units.filter(func(unit: Node) -> bool: return unit.is_alive()).size() >= 2


func restore_ground() -> bool:
	_sync_ground()
	if fixed_mechanism != null and not fixed_mechanism.restore(state.get("fixed_map"), battle.round_number):
		return false
	if ecology != null:
		ecology.apply_walls()
	if spatial != null:
		spatial.refresh()
	return true


func _sync_ground() -> void:
	var grid: Node = battle.grid
	var round_value: int = battle.round_number
	grid.mechanism_state.opened = state.open_gates.duplicate()
	for gate: Dictionary in grid.battlefield_data.mechanisms:
		if gate.kind == "gate":
			for at: Vector2i in gate.targets:
				grid.set_terrain(at, "floor" if gate.id in state.open_gates else "wall")
	var phase_shift := int(spatial.variant.get("shift", 0)) if spatial != null and config.map == "M03" else 0
	Mechanisms.begin_round(grid, round_value + int(state.tide_flip == round_value) + phase_shift)
	if state.switches.has("cycle_a"):
		for at: Vector2i in Catalog.points(map.cycles[0]):
			grid.set_terrain(at, "floor")
	for label: String in state.temporary_spikes:
		grid.set_terrain(_parse_key(label), "spikes")
	for item: Dictionary in map.get("switches", []):
		var cell: Node = grid.cells[Catalog.axial(item.at)]
		var disabled := switch_off(item.id)
		cell.mechanism_marker = "✓" if disabled else "S"
		cell.mechanism_hint = item.label
		cell.queue_redraw()
	for at: Vector2i in grid.heights:
		var cell: Node = grid.cells[at]
		if String(cell.mechanism_marker).is_empty():
			cell.mechanism_marker = "↑" if spatial == null else "↑%d" % grid.elevation(at)
			cell.mechanism_hint = "高地 · 经坡口通行，上坡消耗两步。"
			cell.queue_redraw()
	for at: Vector2i in grid.ramps:
		var cell: Node = grid.cells[at]
		cell.mechanism_marker = "坡" if spatial == null or grid.elevation(at) == 0 else "坡%d" % grid.elevation(at)
		cell.mechanism_hint = "可通行坡口。"
		cell.queue_redraw()
	if map.has("rescue") and spatial == null:
		for point: String in ["rescue", "exit"]:
			var cell: Node = grid.cells[Catalog.axial(map[point])]
			cell.mechanism_marker = "救" if point == "rescue" else "出"
			cell.mechanism_hint = "踩踏接应，下一轮返回出口。" if point == "rescue" else "救援已启动后，下一轮踩回此处。"
			cell.queue_redraw()
	if fixed_mechanism != null:
		fixed_mechanism.mark_warnings()


func switch_off(id: String) -> bool:
	return int(state.switches.get(id, 0)) >= int(battle.round_number)


func landed(unit: Node) -> void:
	var grid: Node = battle.grid
	var at: Vector2i = unit.hex_coordinate
	var opened: int = state.open_gates.size()
	Mechanisms.enter(grid, at)
	state.open_gates = grid.mechanism_state.opened.duplicate()
	if spatial != null and state.open_gates.size() != opened:
		spatial.count("mechanism")
	for item: Dictionary in map.get("switches", []):
		if Catalog.axial(item.at) == at:
			var was_off := switch_off(item.id)
			state.switches[item.id] = 1000000 if item.id in ["reflector", "cycle_a"] else int(battle.round_number) + 1
			_sync_ground()
			if spatial != null:
				spatial.count("mechanism")
				spatial.refresh()
			battle._note(item.label + "。")
			if not was_off:
				mechanism_used(unit)
	if spatial != null or unit.enemy or not map.has("rescue"):
		return
	if at == Catalog.axial(map.rescue) and state.rescue_round == 0:
		state.rescue_round = battle.round_number
		battle._note("接应已启动。下一轮踏回出口可解救。")
	if at == Catalog.axial(map.exit) and state.rescue_round > 0 and battle.round_number > state.rescue_round:
		state.rescued = true
		battle._note("接应队员已回到出口。")


func begin_player(unit: Node) -> void:
	var key := String(unit.name)
	if state.banked_ap.erase(key):
		unit.ap = mini(4, unit.ap + 1)
		battle._note("余步计时器返还 1 AP。")
	var deferrals: Dictionary = state.get("defer_pending", {})
	if deferrals.erase(key):
		state.defer_pending = deferrals
		unit.remove_stress(10)
		battle._note("押后凭证结算，%s压力 −10。" % unit.display_name)
	unit.relic_damage_used = false
	unit.quick_climb = unit.relic_climb
	state.last_action.erase(key)


func end_player(unit: Node) -> void:
	var key := String(unit.name)
	if owns("R02") and state.last_action.get(key) == "move" and unit.ap >= 1:
		state.banked_ap[key] = true
	if owns("R17") and not _flag("defer_used") and unit.ap >= 1 and unit.stress >= 50:
		_set_flag("defer_used")
		var deferrals: Dictionary = state.get("defer_pending", {})
		deferrals[key] = true
		state.defer_pending = deferrals
		battle._note("押后凭证记下%s的退路。" % unit.display_name)
	state.turns_done = int(state.turns_done) + 1


func acted(unit: Node, action: String) -> void:
	state.last_action[String(unit.name)] = action


func moved(unit: Node) -> void:
	if unit.enemy and unit.template_id == "EN01" and String(unit.name) not in state.crossed:
		state.crossed.append(String(unit.name))


func _on_panic(unit: Node) -> void:
	if owns("R05") and not state.first_panic:
		state.first_panic = true
		unit.statuses.apply("guard", "R05")
		battle._note("刻痕护镜触发。")


func death(unit: Node) -> void:
	state.plans.erase(String(unit.name))
	if unit.enemy:
		return
	if unit.special_id == "DECOY":
		state.decoy = {"at": _coords(unit.hex_coordinate), "until": int(battle.round_number) + 1}
	if owns("R07") and not state.first_death:
		state.first_death = true
		for survivor: Node in battle.player_units:
			if survivor.is_alive():
				survivor.remove_stress(5)
		battle._note("守夜铃触发，存活队员压力 −5。")


func combat_event(kind: String, event: Dictionary) -> void:
	if kind == "EFFECT" and int(event.get("effect", -1)) == Effect.Type.DAMAGE \
			and int(event.get("actual", 0)) > 0 and String(event.get("source_type", "")) == "ATTACK" \
			and owns("R14") and not _flag("high_attack_used"):
		_high_ground_attack(event)
	if kind != "EFFECT" or not event.get("killed", false) or not owns("R06"):
		return
	if state.kill_round == battle.round_number:
		return
	var source: Node = _unit(event.unit.id)
	var target: Node = _unit(event.target)
	if source == null or target == null or source.enemy or not target.enemy:
		return
	state.kill_round = battle.round_number
	if source.ap < 3:
		source.ap += 1
		battle._note("逐猎铜环触发，%s获得 1 AP。" % source.display_name)


func _high_ground_attack(event: Dictionary) -> void:
	var source: Node = _unit(event.unit.id)
	var target: Node = _unit(event.target)
	if source == null or target == null or source.enemy or not target.enemy or not target.is_alive():
		return
	if battle.grid.elevation(source.hex_coordinate) <= battle.grid.elevation(target.hex_coordinate):
		return
	target.statuses.apply("vulnerable", "R14", 1)
	_set_flag("high_attack_used")
	battle._note("高台点名牌触发，%s陷入易伤。" % target.display_name)


func _boss_damaged(_amount: int, unit: Node) -> void:
	if state.phase == 1 and unit.hp > 0 and unit.hp * 2 <= unit.max_hp:
		state.phase = 2
		state.transition_until = int(battle.round_number) + 1
		state.plans.erase(String(unit.name))
		battle._note("%s进入第二阶段，下一轮留出应对时间。" % unit.display_name)


func _prepare(enemy: Node) -> Dictionary:
	var context := String(enemy.template_id)
	if enemy.statuses.has("disrupted"):
		return {}
	if context == "B03":
		return _dread_plan() if battle.round_number > state.transition_until else {}
	if context in Catalog.BOSS_IDS:
		var plan := _boss_plan(enemy) if battle.round_number > state.transition_until else {}
		return ecology.extend_boss(enemy, plan) if ecology != null else plan
	if ecology != null and not Catalog.Ecology.enemy(context).is_empty():
		var plan := ecology.prepare(enemy)
		if not plan.is_empty():
			plan.ready = int(state.turns_done) + 1
		return plan
	var spec: Array = Catalog.arenas().enemies[context]
	var can_target := _targets(enemy)
	var target: Node = can_target[0] if not can_target.is_empty() else null
	var key: String = spec[6]
	var grid: Node = battle.grid
	match key:
		"heal", "buff":
			var allies: Array = battle.enemy_units.filter(func(ally: Node) -> bool:
				return ally != enemy and ally.is_alive() and _can_target(enemy, ally) and (
					ally.hp < ally.max_hp if key == "heal" else not ally.statuses.has("enraged")))
			allies.sort_custom(func(a: Node, b: Node) -> bool: return a.hp < b.hp if a.hp != b.hp else a.stable_order < b.stable_order)
			if not allies.is_empty():
				return _plan(key, "治疗 3" if key == "heal" else "赋予狂怒", allies[0])
		"hatch", "hatch_double":
			if battle.enemy_units[-1].template_id == "BROOD" and not battle.enemy_units[-1].is_alive():
				var candidates: Array[Vector2i] = []
				for at: Vector2i in grid.get_hex_neighbors(enemy.hex_coordinate):
					if not grid.is_blocked(at) and not grid.is_hazard(at):
						candidates.append(at)
				if not candidates.is_empty():
					return _area(key, "预告孵化格", candidates.slice(0, 1 if key == "hatch" else 2), 0, true)
		"spike":
			if target != null:
				for at: Vector2i in grid.get_hex_neighbors(target.hex_coordinate):
					if not grid.is_blocked(at) and not grid.is_hazard(at) and not grid.heights.has(at):
						return _area(key, "预告施工尖刺", [at], 0, true)
		"tide":
			if map.has("cycles") and battle.round_number % 2 == 0:
				var groups: Array = map.cycles
				return _area(key, "改写下一轮潮汐", Catalog.points(groups[battle.round_number % groups.size()]), 0, true)
		"reflect":
			if map.has("reflector") and not switch_off("reflector"):
				var pivot := Catalog.axial(map.reflector)
				var origin: Vector2i = enemy.hex_coordinate
				if grid.hex_distance(origin, pivot) <= enemy.attack_range and grid.has_los(origin, pivot):
					for dog: Node in battle.player_units:
						if dog.is_alive() and grid.has_los(pivot, dog.hex_coordinate) and grid.hex_distance(pivot, dog.hex_coordinate) <= enemy.attack_range:
							var cells: Array = grid.get_hex_line(origin, pivot) + grid.get_hex_line(pivot, dog.hex_coordinate)
							cells.erase(origin)
							return _area(key, "折线预警", cells, enemy.attack_power, true)
		"beam":
			for dog: Node in can_target:
				var line := _ray(enemy.hex_coordinate, dog.hex_coordinate, enemy.attack_range)
				if not line.is_empty():
					return _area(key, "盐灰射线", line, enemy.attack_power, true)
		"sweep", "double_hit":
			if target != null:
				var cells: Array[Vector2i] = [target.hex_coordinate]
				for at: Vector2i in grid.get_hex_neighbors(target.hex_coordinate):
					if grid.cells.has(at) and grid.has_los(enemy.hex_coordinate, at) and grid.hex_distance(enemy.hex_coordinate, at) <= enemy.attack_range:
						cells.append(at)
				var attack := _area(key, "近身横扫" if key == "sweep" else "扇面两段", cells, enemy.attack_power, true)
				if key == "double_hit":
					var distance: int = grid.hex_distance(enemy.hex_coordinate, target.hex_coordinate)
					var near: Array = []
					var far: Array = [_coords(target.hex_coordinate)]
					for at: Vector2i in cells:
						if grid.hex_distance(enemy.hex_coordinate, at) <= distance:
							near.append(_coords(at))
						else:
							far.append(_coords(at))
					attack.segments = [{"cells": near, "damage": enemy.attack_power}, {"cells": far, "damage": enemy.attack_power}]
				return attack
			if key == "sweep" and not enemy.statuses.has("rooted"):
				var charge := _charge_plan(enemy)
				if not charge.is_empty():
					return charge
		"stress":
			var mental := _mental_target(can_target)
			if mental != null:
				return _plan(key, "精神压力 +22", mental, true)
		"root", "lash", "pull":
			if target != null:
				var label: String = {"root": "缠足 · 定身", "lash": "牵引 1 格 · 相邻再攻击", "pull": "牵引 2 格"}[key]
				return _plan(key, label, target)
		"mark_stress":
			var marked := _mental_target(can_target)
			if marked != null:
				return _plan(key, "精神弹 · 压力 +14", marked)
		"bite_guard":
			if target != null and String(enemy.name) in state.crossed:
				return _plan(key, "撞咬 · 随后护盾", target)
	return {}


func prepare_after_approach(enemy: Node) -> void:
	if ecology == null or not enemy.is_alive() or not Catalog.Ecology.enemy(enemy.template_id).has("op"):
		return
	var key := String(enemy.name)
	if not state.plans.has(key):
		var intent := _prepare(enemy)
		if not intent.is_empty():
			state.plans[key] = intent


func _charge_plan(enemy: Node) -> Dictionary:
	var grid: Node = battle.grid
	var origin: Vector2i = enemy.hex_coordinate
	for landing: Vector2i in grid.get_movement_range(origin, enemy.move_range_per_ap):
		if grid.is_hazard(landing):
			continue
		for dog: Node in battle.player_units:
			if not dog.is_alive() or grid.hex_distance(landing, dog.hex_coordinate) != 1:
				continue
			var cells: Array[Vector2i] = []
			for at: Vector2i in grid.get_hex_neighbors(landing):
				if grid.cells.has(at) and grid.hex_distance(at, dog.hex_coordinate) <= 1:
					cells.append(at)
			var plan := _area("charge_sweep", "越步后横扫", cells, enemy.attack_power, true)
			var path: Array = grid.get_shortest_path(origin, landing, enemy.move_range_per_ap)
			plan.advance = path.map(func(at: Vector2i) -> Array: return _coords(at))
			return plan
	return {}


func _mental_target(candidates: Array) -> Node:
	if candidates.is_empty():
		return null
	var pool: Array = candidates.filter(func(unit: Node) -> bool: return not unit.statuses.has("panicked"))
	if pool.is_empty():
		pool = candidates.duplicate()
	pool.sort_custom(func(a: Node, b: Node) -> bool:
		var ar := float(a.stress) / maxi(1, int(a.max_stress))
		var br := float(b.stress) / maxi(1, int(b.max_stress))
		if not is_equal_approx(ar, br):
			return ar > br
		var ac := int(a.get("composure")) if a.get("composure") != null else 0
		var bc := int(b.get("composure")) if b.get("composure") != null else 0
		if ac != bc:
			return ac < bc
		return a.stable_order < b.stable_order)
	return pool[0]


func _targets(enemy: Node) -> Array:
	var rows: Array = battle.allies().filter(func(unit: Node) -> bool: return unit.is_alive() and _can_target(enemy, unit))
	rows.sort_custom(func(a: Node, b: Node) -> bool:
		var ad: int = battle.grid.hex_distance(enemy.hex_coordinate, a.hex_coordinate)
		var bd: int = battle.grid.hex_distance(enemy.hex_coordinate, b.hex_coordinate)
		if ad != bd:
			return ad < bd
		var priority := ["DECOY", "MINDREADER"]
		if (a.special_id in priority) != (b.special_id in priority):
			return a.special_id in priority
		return a.stable_order < b.stable_order)
	return rows


func _can_target(source: Node, target: Node) -> bool:
	return (battle.grid.hex_distance(source.hex_coordinate, target.hex_coordinate) <= source.attack_range
		and battle.grid.has_los(source.hex_coordinate, target.hex_coordinate))


func _plan(kind: String, label: String, unit: Node, danger: bool = false) -> Dictionary:
	return {"kind": kind, "text": label, "target": String(unit.name),
		"cells": [_coords(unit.hex_coordinate)], "danger": danger, "damage": 0, "ready": 0, "segments": []}


func _area(kind: String, label: String, cells: Array, damage: int, danger: bool) -> Dictionary:
	var warning: Array = cells.map(func(at: Vector2i) -> Array: return _coords(at))
	return {"kind": kind, "text": label, "target": "", "cells": warning,
		"danger": danger, "damage": damage, "ready": int(state.turns_done) + 1, "segments": []}


func _boss_plan(enemy: Node) -> Dictionary:
	var sides: Array = ["west" if battle.round_number % 2 == 1 else "east"] if state.phase == 1 else ["east", "west"]
	if enemy.template_id == "B02" and battle.round_number % 2 == 0:
		sides.reverse()
	var plan := _area("boss", "第 %d 阶段 · 锁格预警" % state.phase, [], 0, true)
	plan.not_before = int(battle.round_number) + int(enemy.template_id == "B02")
	var grid: Node = battle.grid
	var width: int = grid.columns
	var height: int = grid.rows
	for side: String in sides:
		var cells: Array[Vector2i] = []
		var damage := 0
		if enemy.template_id == "B01" and fixed_mechanism != null:
			var row: int = 4 if side == "east" else 5
			for at: Vector2i in grid.cells:
				if at.y == row and not grid.blocks_los(at):
					cells.append(at)
			damage = int(enemy.attack_power) if state.phase == 1 else maxi(1, int(enemy.attack_power) - 2)
		elif enemy.template_id == "B01":
			var row: int = 2 if state.phase == 2 and side == "east" else (3 if side == "east" else 4)
			var line: Array = grid.get_hex_line(Catalog.axial([width - 1, row] if side == "east" else [0, row]),
				Catalog.axial([0, row] if side == "east" else [width - 1, 0]))
			for at: Vector2i in line:
				if grid.blocks_los(at):
					break
				cells.append(at)
			damage = int(enemy.attack_power) if state.phase == 1 else maxi(1, int(enemy.attack_power) - 2)
		else:
			var anchor := Catalog.axial(map.switches[0 if side == "west" else 1].at)
			for row in range(1, height - 1):
				for column in range(1, width - 1):
					var at := Catalog.axial([column, row])
					if grid.cells.has(at) and grid.hex_distance(anchor, at) <= 3 and grid.has_los(enemy.hex_coordinate, at):
						cells.append(at)
			damage = int(enemy.attack_power) if state.phase == 1 else maxi(1, int(enemy.attack_power) - 2)
		var packed := cells.map(func(at: Vector2i) -> Array: return _coords(at))
		plan.segments.append({"side": side, "cells": packed, "damage": damage})
		plan.cells.append_array(packed)
	return plan


func _dread_plan() -> Dictionary:
	var candidates: Array = battle.player_units.filter(func(dog: Node) -> bool: return dog.is_alive())
	var target := _mental_target(candidates)
	if target == null:
		return {}
	var cells: Array[Vector2i] = [target.hex_coordinate]
	if state.phase == 2:
		cells.append_array(battle.grid.get_hex_neighbors(target.hex_coordinate))
	var stress := 10 if state.phase == 1 else 15
	var plan := _area("dread", "第 %d 阶段 · %s · 压力 +%d" % [state.phase,
		"恐惧低语" if state.phase == 1 else "噩梦扩散", stress], cells, 8 if state.phase == 1 else 11, true)
	plan.stress = stress
	return plan


func _ray(from: Vector2i, toward: Vector2i, limit: int) -> Array[Vector2i]:
	var grid: Node = battle.grid
	var distance: int = grid.hex_distance(from, toward)
	var result: Array[Vector2i] = []
	if distance <= 0:
		return result
	var delta := toward - from
	var direction := Vector2i(delta.x / distance, delta.y / distance)
	if direction not in grid.DIRECTIONS or direction * distance != delta:
		return result
	for step in range(1, limit + 1):
		var at := from + direction * step
		if not grid.cells.has(at) or grid.blocks_los(at):
			break
		result.append(at)
	return result


func execute(unit: Node) -> bool:
	var key := String(unit.name)
	var plan: Dictionary = state.plans.get(key, {})
	if unit.statuses.has("disrupted"):
		if ecology != null and plan.get("kind") == "ecology":
			ecology.counter(unit, "扰乱")
		state.plans.erase(key)
		return false
	if unit.template_id not in Catalog.BOSS_IDS and _decoy_interrupt(unit):
		state.plans.erase(key)
		return true
	if plan.is_empty():
		if unit.template_id in Catalog.BOSS_IDS:
			return true
		return false
	if int(state.turns_done) < int(plan.ready) or int(plan.get("not_before", 0)) > int(battle.round_number):
		return true
	state.plans.erase(key)
	var target := _unit(plan.target)
	var cue_hex: Vector2i = unit.hex_coordinate
	if target != null:
		cue_hex = target.hex_coordinate
	elif not plan.get("cells", []).is_empty():
		cue_hex = _hex(plan.cells[0])
	battle.record_cue(unit, cue_hex, "skill")
	match plan.kind:
		"ecology":
			ecology.execute(unit, plan)
			return true
		"boss":
			for part: Dictionary in plan.segments:
				if not switch_off(part.side):
					_hit_cells(unit, part.cells, int(part.damage))
					if battle.special != null and unit.template_id == "B02":
						battle.special.add_fire(part.cells)
			if ecology != null:
				ecology.boss_after(unit, plan)
		"dread":
			_hit_cells(unit, plan.cells, int(plan.damage))
			for dog: Node in battle.player_units:
				if dog.is_alive() and _coords(dog.hex_coordinate) in plan.cells:
					dog.add_stress(int(plan.stress), "dread_whisperer")
		"double_hit":
			for part: Dictionary in plan.segments:
				_hit_cells(unit, part.cells, int(part.damage))
		"charge_sweep":
			if not unit.statuses.has("rooted") and not plan.advance.any(func(point: Array) -> bool: return battle.grid.is_blocked(_hex(point))):
				var path: Array[Vector2i] = []
				path.assign(plan.advance.map(_hex))
				battle._move_actor(unit, path[-1], path)
				battle._landing(unit)
				if unit.is_alive():
					_hit_cells(unit, plan.cells, plan.damage)
		"beam", "sweep", "reflect":
			if plan.kind != "reflect" or not switch_off("reflector"):
				_hit_cells(unit, plan.cells, plan.damage)
		"hatch", "hatch_double":
			_hatch(plan.cells)
		"spike":
			var hex := _hex(plan.cells[0])
			if not battle.grid.is_blocked(hex) and not battle.grid.is_hazard(hex):
				state.temporary_spikes[_key(hex)] = int(battle.round_number) + 2
				battle.grid.set_terrain(hex, "spikes")
		"tide":
			if spatial != null and spatial.definition.has("bridge"):
				spatial.tide_hold()
			else:
				state.tide_flip = int(battle.round_number) + 1
		_:
			if target != null and target.is_alive() and _can_target(unit, target):
				_execute_target(unit, target, plan.kind)
	battle._note("%s执行%s。" % [unit.display_name, plan.text])
	return true


func _execute_target(source: Node, target: Node, kind: String) -> void:
	match kind:
		"heal": _effect(source, target, Effect.make(Effect.Type.HEAL, 3))
		"buff": _status(source, target, "enraged")
		"root": _status(source, target, "rooted")
		"stress": _effect(source, target, Effect.make(Effect.Type.ADD_STRESS, 22))
		"pull": battle.apply_forced_move(source, target, 2, true)
		"lash":
			battle.apply_forced_move(source, target, 1, true)
			if target.is_alive() and battle.grid.hex_distance(source.hex_coordinate, target.hex_coordinate) <= 1:
				battle._attack(source, target.hex_coordinate)
		"mark_stress":
			var high: bool = target.stress >= 50
			battle._attack(source, target.hex_coordinate)
			if target.is_alive():
				_effect(source, target, Effect.make(Effect.Type.ADD_STRESS, 14))
				if high:
					_status(source, target, "vulnerable")
		"bite_guard":
			battle._attack(source, target.hex_coordinate)
			source.statuses.apply("guard", String(source.name))


func _status(source: Node, target: Node, status: String) -> void:
	var effect := Effect.make(Effect.Type.APPLY_STATUS)
	effect.status_id = status
	_effect(source, target, effect)


func _effect(source: Node, target: Node, effect: Effect) -> void:
	battle.resolver.resolve(source, target, [effect], target.hex_coordinate, "ENEMY")


func _hit_cells(source: Node, cells: Array, damage: int) -> void:
	for target: Node in battle.allies():
		if target.is_alive() and _coords(target.hex_coordinate) in cells:
			_effect(source, target, Effect.make(Effect.Type.DAMAGE, damage + int(target.statuses.has("panicked"))))


func _hatch(cells: Array) -> void:
	var brood: Node = battle.enemy_units[-1]
	if brood.template_id != "BROOD" or brood.is_alive():
		return
	for point: Array in cells:
		var at := _hex(point)
		if battle.grid.is_blocked(at):
			continue
		brood.hex_coordinate = at
		brood.position = battle.grid.hex_to_pixel(at)
		brood.hp = brood.max_hp
		brood.show()
		battle.grid.set_occupied(at, true)
		battle.context.entry_hp[String(brood.name)] = brood.hp
		state.brood_spawned = true
		break


func _decoy_interrupt(unit: Node) -> bool:
	if state.decoy.is_empty():
		return false
	var at := _hex(state.decoy.at)
	if battle.grid.hex_distance(unit.hex_coordinate, at) > unit.attack_range or not battle.grid.has_los(unit.hex_coordinate, at):
		return false
	battle._note("%s把攻击用在替身留下的诱饵上。" % unit.display_name)
	return true


func decoy_hex() -> Vector2i:
	return INVALID if state.decoy.is_empty() else _hex(state.decoy.at)


func warning_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if fixed_mechanism != null:
		cells.append_array(fixed_mechanism.warnings())
	if spatial != null:
		var terrain_warnings := spatial.marks()
		for at: Vector2i in terrain_warnings:
			if String(terrain_warnings[at][0]).begins_with("!"):
				cells.append(at)
	for plan: Dictionary in state.plans.values():
		if not plan.danger:
			continue
		if plan.kind == "boss":
			for part: Dictionary in plan.segments:
				if not switch_off(part.side):
					for point: Array in part.cells:
						cells.append(_hex(point))
			for ember: Dictionary in plan.get("embers", []):
				if not switch_off(ember.side):
					cells.append(_hex(ember.cell))
		else:
			for point: Array in plan.cells:
				cells.append(_hex(point))
			for point: Array in plan.get("advance", []):
				cells.append(_hex(point))
	return cells


func label(enemy: Node, fallback: Dictionary, obscure: bool) -> String:
	var show_all: bool = battle.player_units.any(func(unit: Node) -> bool: return unit.is_alive() and unit.special_id == "MINDREADER")
	var plan: Dictionary = state.plans.get(String(enemy.name), {})
	if enemy.statuses.has("disrupted"):
		plan = {}
	if plan.is_empty():
		if enemy.template_id in Catalog.BOSS_IDS:
			return "阶段转换 · 本轮可准备" if state.transition_until >= battle.round_number else "等待下一次预警"
		if obscure and not show_all:
			return "？（高压）"
		if owns("R01") and not show_all and fallback.has("target"):
			var subject := _unit(fallback.target)
			var damage := " · 基础直伤 %d" % enemy.attack_power if fallback.action == "attack" else ""
			return fallback.label.get_slice(" → ", 0) + " · " + _region(subject) + damage
		return fallback.label
	if obscure and not show_all and not plan.danger:
		return "？（高压）"
	var value: String = plan.text
	var target := _unit(plan.target)
	if target != null:
		value += " · " + _region(target) if owns("R01") and not show_all and not plan.danger else " → " + target.display_name
	if plan.kind == "ecology":
		value += _ecology_hint(plan)
		if int(plan.ready) > int(state.turns_done):
			value += " · 准备中"
	elif plan.damage > 0:
		value += " · %d 伤害" % _preview_amount(int(plan.damage))
	if plan.kind == "boss":
		for part: Dictionary in plan.segments:
			value += " · %s侧 %s" % ["东" if part.side == "east" else "西",
				"停摆" if switch_off(part.side) else "%d 伤害" % _preview_amount(int(part.damage))]
	return value


func intent_category(enemy: Node, fallback: Dictionary) -> String:
	var plan: Dictionary = state.plans.get(String(enemy.name), {})
	if plan.is_empty() or enemy.statuses.has("disrupted"):
		if enemy.template_id in Catalog.BOSS_IDS or fallback.action == "wait":
			return "other"
		return fallback.action
	var kind: String = plan.kind
	if kind == "ecology":
		kind = plan.op
		if kind in EcologyBattle.Plans.SUPPORT:
			return "buff"
		if kind == "threshold" and int(plan.phase) == 1:
			return "defend"
		match kind:
			"bulwark", "mirror": return "defend"
			"pincer", "sunder", "challenge", "snare", "mute", "tow", "tempo", "still", "tide", "shutter":
				return "debuff"
			"nest", "sentinel": return "other"
		return "attack"
	match kind:
		"heal", "buff": return "buff"
		"stress", "mark_stress", "root", "pull", "spike", "tide", "dread": return "debuff"
		"hatch", "hatch_double": return "other"
	return "attack"


func _preview_amount(amount: int) -> int:
	return roundi(amount * float(battle.special.rules.enemy_damage)) if ecology != null and battle.special != null else amount


func _ecology_hint(plan: Dictionary) -> String:
	match String(plan.op):
		"triage", "gift": return " · 治疗 %d" % plan.damage
		"nest", "sentinel": return " · 孵化格"
		"wire", "stinger": return " · 触发时 %d 伤害" % maxi(1, int(plan.damage) - 2)
		"fire": return " · 落地火格"
		"shutter": return " · 封格"
		"bulwark": return " · 远程减伤"
		"mirror": return " · 首次远程直伤反制"
		"threshold":
			if int(plan.phase) == 1:
				return " · 护盾与锚定"
		"mortar": return " · 中心 %d 伤害，边缘虚弱" % plan.damage
	if plan.op in EcologyBattle.Plans.SUPPORT:
		return ""
	return " · %d 基础伤害" % plan.damage


func _region(target: Node) -> String:
	var at: Vector2i = target.hex_coordinate
	var offset := Field.axial_to_offset(at.x, at.y)
	return "西侧区域" if offset.x < battle.grid.columns / 2.0 else "东侧区域"


func _unit(key: String) -> Node:
	for unit: Node in battle.actors:
		if String(unit.name) == key:
			return unit
	return null


func _coords(at: Vector2i) -> Array:
	return [at.x, at.y]


func _hex(row: Array) -> Vector2i:
	return Vector2i(int(row[0]), int(row[1]))


func _key(at: Vector2i) -> String:
	return "%d,%d" % [at.x, at.y]


func _parse_key(value: String) -> Vector2i:
	return Vector2i(value.get_slice(",", 0).to_int(), value.get_slice(",", 1).to_int())

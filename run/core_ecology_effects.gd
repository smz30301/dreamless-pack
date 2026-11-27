extends RefCounted

const Plans = preload("res://run/core_ecology_plans.gd")


static func execute(rules: RefCounted, actor: Node, plan: Dictionary) -> Dictionary:
	var grid: Node = rules.grid
	var op: String = plan.op
	var target: Node = rules.unit(plan.target)
	var point: Vector2i = rules.at(plan.point)
	var landing: Vector2i = rules.at(plan.landing)
	var origin: Vector2i = rules.at(plan.origin)
	var power: int = int(plan.damage)
	var phase: int = int(plan.phase)
	if op in Plans.SUPPORT:
		return _support(rules, actor, target, landing, op, power)
	if op in Plans.LEAPS:
		var stride: int = actor.move_range_per_ap + 1 if op in ["weave", "chase"] else 0
		if actor.hex_coordinate != origin or not rules.move(actor, landing, stride):
			return _result(false, null, "接近路线")
		if target == null or target.hex_coordinate != point or grid.hex_distance(actor.hex_coordinate, point) > 1:
			return _result(false, null, "锁定落脚格")
		match op:
			"vault": rules.status(actor, target, "vulnerable")
			"weave": rules.status(actor, target, "weak")
			"caster_hunt": power += 2 if rules.flag(target, "cast") > 0 else 0
		rules.hit(actor, target, power)
		if op == "weave":
			for retreat: Vector2i in grid.get_hex_neighbors(actor.hex_coordinate):
				if not grid.is_blocked(retreat) and not grid.is_hazard(retreat) and grid.hex_distance(retreat, point) > 1:
					rules.move(actor, retreat, 1)
					break
		return _result(true, target)
	if op in ["nest", "sentinel"]:
		return _result(rules.deploy(actor, plan.reserve, landing, op == "sentinel"), null, "孵化落点")
	if op == "bulwark":
		rules.record(actor).bulwark = rules.round_number() + 1
		rules.status(actor, actor, "braced")
		return _result(true)
	if op == "mirror":
		rules.record(actor).mirror = rules.round_number() + 1
		rules.status(actor, actor, "guard")
		return _result(true)
	if op == "threshold" and phase == 1:
		rules.status(actor, actor, "guard")
		rules.status(actor, actor, "braced")
		return _result(true)
	if op == "shutter":
		return _result(rules.tile(actor, landing, "wall", 0), null, "板栅落点")
	if op == "wire" or op == "stinger":
		var laid := false
		var tiles: Array = plan.cells if op == "wire" else [plan.point]
		for raw: Array in tiles:
			laid = rules.tile(actor, rules.at(raw), op, power - 2) or laid
		return _result(laid, target, "布设地格")
	if op == "fire":
		if actor.hex_coordinate != origin or rules.battle.special == null:
			return _result(false, null, "炭线方向")
		rules.battle.special.add_fire(plan.cells, true)
		return _result(true, target)
	if op == "tide":
		if rules.arena.spatial != null and rules.arena.spatial.definition.has("bridge"):
			rules.arena.spatial.tide_hold()
		else:
			rules.arena.state.tide_flip = rules.round_number() + 1
		for unit: Node in rules.actors_in(plan.cells):
			rules.hit(actor, unit, power)
			if unit.is_alive():
				rules.battle.special.flags(unit).wet = 2
		return _result(true, target)
	if op in Plans.PIERCE:
		return _projectile(rules, actor, plan)
	if op in ["mortar", "still", "sever", "pain", "reaper"]:
		return _area(rules, actor, plan)
	if target == null or target.hex_coordinate != point or not grid.has_los(actor.hex_coordinate, point):
		return _result(false, null, "锁定目标")
	if grid.hex_distance(actor.hex_coordinate, point) > actor.attack_range + int(phase == 2):
		return _result(false, null, "预警射程")
	match op:
		"pincer":
			var side: Node = rules.nearby_enemy(actor, 4)
			if side == null or grid.hex_distance(side.hex_coordinate, target.hex_coordinate) > 4:
				return _result(false, null, "夹击角度")
			rules.status(actor, target, "vulnerable")
		"sunder":
			if not target.statuses.has("guard"):
				return _result(false, null, "剥扣目标")
			target.statuses.remove("guard")
		"challenge":
			rules.status(actor, target, "rooted")
		"grief":
			if rules.defeated_enemies() > int(plan.ko_before):
				rules.status(actor, actor, "enraged")
				power += 3
		"hound":
			power += 3 if int(plan.moved) >= 2 else 0
		"snare":
			if not grid.is_cover(point):
				rules.status(actor, target, "rooted")
		"mute":
			if rules.flag(target, "cast") > int(plan.cast):
				rules.status(actor, target, "disrupted")
			else:
				return _result(false, null, "断鸣印")
		"tow":
			var travel: int = mini(2, grid.hex_distance(actor.hex_coordinate, target.hex_coordinate) - 1)
			if travel < 1 or not rules.battle.apply_forced_move(actor, target, travel, true):
				return _result(false, null, "牵桩线")
		"tempo":
			if not rules.shift(target, 2 if phase == 2 else 1):
				return _result(false, null, "先攻调整")
			rules.state.control = int(rules.state.control) + 1
		"threshold":
			rules.battle.apply_forced_move(actor, target, 2)
		"ridge":
			if grid.elevation(actor.hex_coordinate) > grid.elevation(point) or grid.is_cover(point):
				rules.battle.apply_forced_move(actor, target, 2 if phase == 2 else 1)
				power += 2
		"drain":
			if rules.wet(target):
				rules.battle.special.flags(target).wet = 0
				rules.status(actor, actor, "guard")
				power += 2
	rules.hit(actor, target, power)
	return _result(true, target)


static func _support(rules: RefCounted, actor: Node, target: Node, landing: Vector2i, op: String, power: int) -> Dictionary:
	if op == "relay" and (target == null or actor.hp * 2 <= actor.max_hp):
		target = actor
	if op == "rescue_dash" and not rules.move(actor, landing):
		return _result(false, null, "援驰落点")
	if not rules.support_valid(actor, target):
		return _result(false, null, "支援连线")
	match op:
		"relay", "rescue_dash":
			rules.status(actor, target, "guard")
		"triage":
			if target.hp >= target.max_hp:
				return _result(false, null, "急缝条件")
			rules.heal(actor, target, power)
		"rinse":
			var cleaned := false
			for id: String in ["bleeding", "weak"]:
				if target.statuses.has(id):
					target.statuses.remove(id)
					cleaned = true
			if rules.wet(target):
				rules.battle.special.flags(target).wet = 0
				cleaned = true
			if not cleaned:
				rules.status(actor, target, "guard")
		"reserve":
			if not rules.shift(target, -1):
				rules.status(actor, target, "enraged")
		"gift":
			if actor.hp < 8 or target.hp >= target.max_hp:
				return _result(false, null, "灯芯条件")
			actor.take_damage(8)
			rules.heal(actor, target, power)
			rules.status(actor, target, "guard")
		"body":
			var ward: Dictionary = rules.record(target)
			ward.body = String(actor.name)
			ward.body_until = rules.round_number() + 1
			rules.status(actor, actor, "guard")
	return _result(true, target)


static func _projectile(rules: RefCounted, actor: Node, plan: Dictionary) -> Dictionary:
	var grid: Node = rules.grid
	var origin: Vector2i = rules.at(plan.origin)
	var point: Vector2i = rules.at(plan.point)
	var pivot: Vector2i = rules.at(plan.pivot)
	if actor.hex_coordinate != origin:
		return _result(false, null, "弹道起点")
	var rays: Array = [grid.get_hex_line(origin, point).slice(1)]
	if plan.op == "skipshot" and pivot != Plans.INVALID:
		if not grid.has_los(origin, pivot) or not grid.has_los(pivot, point):
			return _result(false, null, "跳弹线路")
		rays = [grid.get_hex_line(pivot, point).slice(1)]
	if plan.op == "crossfire":
		var second: Vector2i = rules.at(plan.secondary)
		var aide: Node = rules.battle.unit_at(second)
		if aide != null and aide.enemy and not aide.statuses.has("disrupted"):
			rays.append(grid.get_hex_line(second, point).slice(1))
	var first: Node
	var matched := {}
	for ray: Array in rays:
		for at: Vector2i in ray:
			if not grid.cells.has(at) or grid.blocks_los(at):
				break
			var unit: Node = rules.battle.unit_at(at)
			if unit == null:
				continue
			if not unit.enemy and not matched.has(unit.name):
				rules.hit(actor, unit, plan.damage)
				matched[unit.name] = true
				if first == null:
					first = unit
			break
	return _result(first != null, first, "弹道")


static func _area(rules: RefCounted, actor: Node, plan: Dictionary) -> Dictionary:
	var grid: Node = rules.grid
	var center: Vector2i = rules.at(plan.point)
	var op: String = plan.op
	var chosen: Node = rules.unit(plan.target)
	if op == "still" and (chosen == null or chosen.hex_coordinate != center):
		return _result(false, null, "驻足格")
	var rows: Array = rules.actors_in(plan.cells)
	var first: Node
	var impact := int(plan.damage)
	if op == "pain":
		impact += rules.flag(actor, "pain") * 2
		rules.record(actor).pain = 0
	for unit: Node in rows:
		if op != "mortar" and not grid.has_los(actor.hex_coordinate, unit.hex_coordinate):
			continue
		if first == null:
			first = unit
		match op:
			"mortar":
				if unit.hex_coordinate != center:
					rules.status(actor, unit, "weak")
					continue
			"still":
				if unit != chosen:
					continue
				rules.status(actor, unit, "rooted")
			"sever":
				rules.status(actor, unit, "weak")
				if int(plan.phase) == 2 and unit.hex_coordinate == center:
					rules.status(actor, unit, "disrupted")
		rules.hit(actor, unit, impact)
	return _result(first != null, first, "已公开区域")


static func _result(ok: bool, target: Node = null, reason: String = "") -> Dictionary:
	return {"success": ok, "target": target, "reason": reason}

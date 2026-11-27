extends RefCounted

const Catalog = preload("res://run/core_demo_catalog.gd")
const Ecology = preload("res://run/core_ecology_catalog.gd")
const INVALID := Vector2i(999, 999)
const SUPPORT := ["rescue_dash", "relay", "triage", "rinse", "reserve", "gift", "body"]
const LEAPS := ["chase", "vault", "weave", "caster_hunt", "rescue_dash"]
const PIERCE := ["ballista", "crossfire", "skipshot"]


static func build(rules: RefCounted, actor: Node) -> Dictionary:
	var spec := Ecology.enemy(actor.template_id)
	if not spec.has("op") or rules.round_number() < rules.flag(actor, "ready_round"):
		return {}
	var op: String = spec.op
	var grid: Node = rules.grid
	var origin: Vector2i = actor.hex_coordinate
	var phase := 2 if spec.role == "精英" and actor.hp * 2 <= actor.max_hp else 1
	var source: Node = _ally(rules, actor, spec.reach, op) if op in SUPPORT else _foe(rules, actor, spec, phase)
	if source == null and op not in ["bulwark", "mirror", "relay", "nest", "sentinel"]:
		return {}
	var target: Vector2i = origin if source == null else source.hex_coordinate
	var cells: Array[Vector2i] = [target]
	var landing := INVALID
	var pivot := INVALID
	var secondary := INVALID
	var reserve := ""
	match op:
		"chase", "vault", "weave", "caster_hunt", "rescue_dash":
			if actor.statuses.has("rooted"):
				return {}
			landing = _landing(rules, actor, target, op, source)
			if landing == INVALID and grid.hex_distance(origin, target) > 1:
				return {}
		"ballista":
			cells.assign(grid.get_hex_line(origin, target).slice(1))
		"mortar", "still", "sever", "pain", "reaper":
			cells = _radius(grid, target, 1 + int(phase == 2))
			if op == "reaper" and phase == 2:
				cells.erase(target)
		"crossfire":
			cells.assign(grid.get_hex_line(origin, target).slice(1))
			var partner: Node = rules.nearby_enemy(actor, 5)
			if partner != null and grid.has_los(partner.hex_coordinate, target):
				secondary = partner.hex_coordinate
				for at: Vector2i in grid.get_hex_line(secondary, target).slice(1):
					if at not in cells:
						cells.append(at)
		"skipshot":
			for at: Vector2i in grid.get_hex_neighbors(target):
				if grid.is_cover(at) and grid.has_los(origin, at) and grid.has_los(at, target):
					pivot = at
					break
			if pivot != INVALID:
				cells.assign(grid.get_hex_line(origin, pivot).slice(1))
				for at: Vector2i in grid.get_hex_line(pivot, target).slice(1):
					if at not in cells:
						cells.append(at)
		"nest", "sentinel":
			if rules.flag(actor, "summoned") > 0:
				return {}
			reserve = "EC_WISP" if op == "nest" else "EC_SHELL"
			if rules.reserve(reserve) == null:
				return {}
			landing = _empty_near(grid, origin)
			if landing == INVALID:
				return {}
			cells = [landing]
		"wire", "fire":
			cells.assign(grid.get_hex_line(origin, target).slice(1))
			cells = cells.filter(func(at: Vector2i) -> bool: return grid.cells.has(at) and grid.cells[at].walkable)
		"shutter":
			landing = _shutter(rules, origin, target)
			if landing == INVALID:
				return {}
			cells = [landing]
		"tide":
			var groups: Array = rules.arena.map.get("cycles", [])
			if not groups.is_empty():
				cells = Catalog.points(groups[rules.round_number() % groups.size()])
		"bulwark", "mirror":
			cells = [origin]
	if cells.is_empty():
		return {}
	var warning: bool = op not in SUPPORT and op not in ["mirror", "bulwark"]
	var label: String = spec.intent
	if phase == 2:
		label += " · 变阵"
	if op in ["mortar", "still", "sever", "pain", "reaper"] and not cells.is_empty():
		label += " · %d 格" % cells.size()
	return {"kind": "ecology", "op": op, "text": label, "danger": warning, "ready": 0, "segments": [],
		"target": "" if source == null else String(source.name), "damage": int(spec.power),
		"cells": cells.map(_coords), "origin": _coords(origin), "point": _coords(target),
		"landing": _coords(landing), "pivot": _coords(pivot), "secondary": _coords(secondary),
		"phase": phase, "ko_before": rules.defeated_enemies(), "reserve": reserve,
		"moved": rules.flag(source, "moved") if source != null else 0,
		"cast": rules.flag(source, "cast") if source != null else 0,
		"advance": [_coords(landing)] if landing != INVALID and warning else []}


static func _foe(rules: RefCounted, actor: Node, spec: Dictionary, phase: int) -> Node:
	var grid: Node = rules.grid
	var op: String = spec.op
	var options: Array = rules.battle.allies().filter(func(unit: Node) -> bool: return unit.is_alive())
	var origin: Vector2i = actor.hex_coordinate
	var featured: Node
	var best := -1000
	for target: Node in options:
		var at: Vector2i = target.hex_coordinate
		var distance: int = grid.hex_distance(origin, at)
		var reach: int = int(spec.reach) + int(phase == 2)
		if op in PIERCE:
			reach = grid.spatial_range(reach, origin, at)
		if distance > reach:
			continue
		if op == "tow":
			var delta := at - origin
			if distance < 2 or (delta.x != 0 and delta.y != 0 and delta.x != -delta.y):
				continue
		if op not in LEAPS and op not in ["mortar", "skipshot", "tide"] and not grid.has_los(origin, at):
			continue
		var score: int = -3 * distance - target.stable_order
		if op == "sunder":
			score += 8 * int(target.statuses.has("guard"))
		elif op == "hound":
			score += 4 * rules.flag(target, "moved")
		elif op in ["caster_hunt", "mute"]:
			score += 3 * int(target.spell_power) - 7 * int(not target.auxiliary.is_empty())
		elif op in ["mortar", "sever", "reaper"]:
			score += 7 * options.filter(func(unit: Node) -> bool:
				return unit != target and grid.hex_distance(unit.hex_coordinate, at) <= 1).size()
		elif op == "ridge":
			score += 4 * int(grid.elevation(at) < grid.elevation(origin) or grid.is_cover(at))
		elif op == "tempo":
			score += 7 * int(rules.battle.order.find(target.stable_order) > rules.battle.turn_index)
		elif op == "skipshot":
			score += 7 * int(grid.is_cover(at))
		elif op == "drain":
			score += 8 * int(rules.wet(target))
		elif op in ["still", "pincer"]:
			score += 5 * int(not target.auxiliary.is_empty())
		if score > best:
			best = score
			featured = target
	return featured


static func _ally(rules: RefCounted, actor: Node, distance: int, op: String) -> Node:
	var grid: Node = rules.grid
	var featured: Node
	var best := -1000
	for ally: Node in rules.battle.enemy_units:
		if ally == actor or not ally.is_alive() or not Ecology.data().summons.get(ally.template_id, {}).is_empty():
			continue
		var gap: int = grid.hex_distance(actor.hex_coordinate, ally.hex_coordinate)
		if gap > distance or (op != "rescue_dash" and not grid.has_los(actor.hex_coordinate, ally.hex_coordinate)):
			continue
		var triage_limit: int = int(Ecology.enemy(actor.template_id).get("triage_percent", 75))
		if op == "triage" and ally.hp * 100 > ally.max_hp * triage_limit:
			continue
		if op == "gift" and (actor.hp < 8 or ally.hp >= ally.max_hp):
			continue
		var score: int = (ally.max_hp - ally.hp) * 2 - gap
		if op == "rinse":
			score += 15 * int(ally.statuses.has("bleeding") or ally.statuses.has("weak") or rules.wet(ally))
		if op == "reserve":
			score += 6 * rules.battle.order.find(ally.stable_order)
		if op in ["body", "relay", "rescue_dash"]:
			score += 2 * ally.attack_range - 6 * int(ally.statuses.has("guard"))
		if score > best:
			best = score
			featured = ally
	return featured


static func _landing(rules: RefCounted, actor: Node, target: Vector2i, op: String, aimed: Node) -> Vector2i:
	var grid: Node = rules.grid
	var origin: Vector2i = actor.hex_coordinate
	var options: Array = grid.get_hex_neighbors(target)
	var best := 999
	var output := INVALID
	for at: Vector2i in options:
		if not grid.cells.has(at) or grid.is_blocked(at) or grid.is_hazard(at):
			continue
		var distance: int = grid.hex_distance(origin, at)
		if distance > actor.move_range_per_ap + 1 or (op in ["chase", "weave"] and grid.get_shortest_path(origin, at, actor.move_range_per_ap + 1).is_empty()):
			continue
		var score: int = distance + (2 if aimed != null and grid.is_cover(aimed.hex_coordinate) and grid.is_cover(at) else 0)
		if op == "weave" and grid.has_los(origin, at):
			score += 2
		if score < best:
			best = score
			output = at
	return output


static func _empty_near(grid: Node, origin: Vector2i) -> Vector2i:
	for at: Vector2i in grid.get_hex_neighbors(origin):
		if grid.cells.has(at) and not grid.is_blocked(at) and not grid.is_hazard(at):
			return at
	return INVALID


static func _shutter(rules: RefCounted, origin: Vector2i, target: Vector2i) -> Vector2i:
	var grid: Node = rules.grid
	for at: Vector2i in grid.get_hex_line(origin, target).slice(1, -1):
		if grid.cells.has(at) and not grid.is_blocked(at) and not grid.is_hazard(at) and not rules.sensitive(at):
			return at
	for at: Vector2i in grid.get_hex_neighbors(target):
		if grid.cells.has(at) and not grid.is_blocked(at) and not grid.is_hazard(at) and not rules.sensitive(at):
			return at
	return INVALID


static func _radius(grid: Node, center: Vector2i, distance: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for at: Vector2i in grid.cells:
		if grid.cells[at].walkable and grid.hex_distance(center, at) <= distance:
			out.append(at)
	return out


static func _coords(at: Vector2i) -> Array:
	return [at.x, at.y]

extends RefCounted

const Catalog = preload("res://run/core_demo_catalog.gd")
const Ecology = preload("res://run/core_ecology_catalog.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Resolver = preload("res://combat/combat_effect_resolver.gd")
const Plans = preload("res://run/core_ecology_plans.gd")
const Actions = preload("res://run/core_ecology_effects.gd")
const INVALID := Vector2i(999, 999)

var arena: RefCounted:
	get: return _arena_ref.get_ref()
var _arena_ref: WeakRef
var battle: Node
var grid: Node
var state: Dictionary


func _init(host: RefCounted, saved: Dictionary) -> void:
	_arena_ref = weakref(host)
	battle = host.battle
	grid = battle.grid
	state = saved.duplicate(true) if not saved.is_empty() else {
		"units": {}, "tiles": {}, "links": {}, "triggered": {}, "counters": {}, "control": 0,
	}
	grid.set_meta("p4_ecology", self)


func round_number() -> int:
	return int(battle.round_number)


func prepare(actor: Node) -> Dictionary:
	return Plans.build(self, actor)


func execute(actor: Node, plan: Dictionary) -> void:
	var row := Ecology.enemy(actor.template_id)
	var op: String = plan.op
	record(actor)["ready_round"] = round_number() + int(row.cooldown)
	var touched := Actions.execute(self, actor, plan)
	if not touched.success:
		counter(actor, touched.get("reason", "离开预警或中断行动"))
		return
	_increment(state.triggered, actor.template_id)
	if actor.is_alive():
		_support_link(actor, touched.target)
	battle._note("%s执行%s。" % [actor.display_name, plan.text])


func counter(actor: Node, reason: String) -> void:
	_increment(state.counters, actor.template_id)
	battle._note("%s的%s被反制。" % [actor.display_name, "预警" if reason == "" else reason])


func _increment(target: Dictionary, key: String) -> void:
	target[key] = int(target.get(key, 0)) + 1


func record(unit: Node) -> Dictionary:
	var id := String(unit.name)
	if not state.units.has(id):
		state.units[id] = {}
	return state.units[id]


func flag(unit: Node, key: String, fallback: int = 0) -> int:
	return int(state.units.get(String(unit.name), {}).get(key, fallback))


func wet(unit: Node) -> bool:
	return battle.special != null and battle.special.flags(unit).get("wet", 0) > 0


func unit(id: String) -> Node:
	for actor: Node in battle.actors:
		if String(actor.name) == id and actor.is_alive():
			return actor
	return null


func reserve(id: String) -> Node:
	for actor: Node in battle.enemy_units:
		if actor.template_id == id and not actor.is_alive():
			return actor
	return null


func defeated_enemies() -> int:
	return battle.enemy_units.filter(func(actor: Node) -> bool:
		return not actor.is_alive() and not Ecology.data().summons.has(actor.template_id) and actor.template_id != "BROOD").size()


func nearby_enemy(source: Node, radius: int, template: String = "") -> Node:
	for actor: Node in battle.enemy_units:
		if actor != source and actor.is_alive() and (template.is_empty() or actor.template_id == template):
			if grid.hex_distance(source.hex_coordinate, actor.hex_coordinate) <= radius and grid.has_los(source.hex_coordinate, actor.hex_coordinate):
				return actor
	return null


func at(raw: Array) -> Vector2i:
	return Vector2i(int(raw[0]), int(raw[1]))


func actors_in(cells: Array) -> Array:
	var coordinates: Array = cells.map(at)
	return battle.allies().filter(func(actor: Node) -> bool: return actor.is_alive() and actor.hex_coordinate in coordinates)


func support_valid(source: Node, target: Node) -> bool:
	if target == null or not target.is_alive():
		return false
	var row := Ecology.enemy(source.template_id)
	return grid.hex_distance(source.hex_coordinate, target.hex_coordinate) <= int(row.get("reach", source.attack_range)) and grid.has_los(source.hex_coordinate, target.hex_coordinate)


func hit(source: Node, target: Node, amount: int, backed: bool = false) -> void:
	if not source.is_alive() or not target.is_alive():
		return
	var effect := Effect.make(Effect.Type.DAMAGE, maxi(1, amount))
	_resolve(source, target, effect, "ECO_LINK" if backed else "ECOLOGY")


func status(source: Node, target: Node, id: String) -> void:
	if target == null or not target.is_alive():
		return
	var effect := Effect.make(Effect.Type.APPLY_STATUS)
	effect.status_id = id
	if id == "guard":
		effect.timed_guard = true
	_resolve(source, target, effect)
	if id in ["rooted", "disrupted", "weak", "vulnerable", "bleeding"]:
		state.control = int(state.get("control", 0)) + 1


func heal(source: Node, target: Node, amount: int) -> void:
	if target != null and target.is_alive():
		_resolve(source, target, Effect.make(Effect.Type.HEAL, amount))


func _resolve(source: Node, target: Node, effect: Effect, label: String = "ECOLOGY") -> void:
	var context := Resolver.action_context(source, label)
	context["p3_final"] = true
	battle.resolver.resolve(source, target, [effect], target.hex_coordinate, label, context)


func shift(source: Node, amount: int) -> bool:
	var index: int = battle.order.find(source.stable_order)
	var first: int = battle.turn_index + 1
	if index < first:
		return false
	var final: int = clampi(index + amount, first, battle.order.size() - 1)
	if final == index or flag(source, "shifted", -1) == round_number():
		return false
	battle.order.remove_at(index)
	battle.order.insert(final, source.stable_order)
	record(source).shifted = round_number()
	return true


func move(source: Node, destination: Vector2i, stride: int = 0) -> bool:
	if destination == INVALID:
		return true
	if source.statuses.has("rooted") or grid.is_blocked(destination):
		return false
	var path: Array[Vector2i] = []
	if stride > 0:
		path = grid.get_shortest_path(source.hex_coordinate, destination, stride)
		if path.is_empty():
			return false
	battle._move_actor(source, destination, path)
	battle._landing(source)
	return source.is_alive()


func deploy(source: Node, id: String, destination: Vector2i, shield: bool) -> bool:
	var helper := reserve(id)
	if helper == null or grid.is_blocked(destination):
		return false
	var state_row := record(source)
	state_row.summoned = 1
	helper.hp = helper.max_hp
	helper.ap = 0
	helper.hex_coordinate = destination
	helper.position = grid.hex_to_pixel(destination)
	grid.set_occupied(destination, true)
	helper.show()
	if shield:
		status(source, helper, "guard")
		status(source, source, "guard")
	return true


func sensitive(tile: Vector2i) -> bool:
	if tile in grid.battlefield_data.objective_cells:
		return true
	for gate: Dictionary in grid.battlefield_data.mechanisms:
		if tile in gate.get("targets", []) or tile in gate.get("cells", []) or tile == gate.get("plate", INVALID):
			return true
	var region: Array = arena.map.get("switches", [])
	return region.any(func(row: Dictionary) -> bool: return Catalog.axial(row.at) == tile)


func tile(source: Node, cell: Vector2i, kind: String, amount: int) -> bool:
	if not grid.cells.has(cell) or not grid.cells[cell].walkable or grid.get_object_at(cell) != null:
		return false
	if kind == "wall" and (grid.is_blocked(cell) or sensitive(cell)):
		return false
	var key := _key(cell)
	if state.tiles.has(key):
		return false
	state.tiles[key] = {"at": [cell.x, cell.y], "kind": kind, "owner": String(source.name),
		"until": round_number() + (1 if kind == "wall" else 2), "amount": amount}
	if kind == "wall":
		grid.set_terrain(cell, "wall")
	return true


func _key(hex: Vector2i) -> String:
	return "%s,%s" % [hex.x, hex.y]


func round_started() -> void:
	for key: String in state.tiles.keys():
		var row: Dictionary = state.tiles[key]
		if int(row.until) >= round_number():
			continue
		if row.kind == "wall":
			var hex := at(row.at)
			grid.set_terrain(hex, grid.battlefield_data.terrain_placements.get(hex, "floor"))
		state.tiles.erase(key)
	apply_walls()


func apply_walls() -> void:
	for row: Dictionary in state.tiles.values():
		if row.kind == "wall":
			grid.set_terrain(at(row.at), "wall")


func marks() -> Dictionary:
	var shown := {}
	for row: Dictionary in state.tiles.values():
		shown[at(row.at)] = {"wall": "栅", "wire": "绊", "stinger": "针"}[row.kind]
	return shown


func landed(actor: Node, step: int = 0) -> void:
	if not actor.is_alive() or step == 0:
		return
	var stats := record(actor)
	stats.moved = step
	_tile_hit(actor, "wire")


func begin(actor: Node) -> void:
	_tile_hit(actor, "stinger")


func _tile_hit(actor: Node, effect: String) -> void:
	var key := _key(actor.hex_coordinate)
	var row: Dictionary = state.tiles.get(key, {})
	if row.get("kind") != effect or actor.enemy:
		return
	var source := unit(row.owner)
	state.tiles.erase(key)
	if source == null:
		return
	hit(source, actor, int(row.amount))
	status(source, actor, "bleeding" if effect == "wire" else "vulnerable")


func skill_used(unit: Node) -> void:
	var stats := record(unit)
	stats.cast = int(stats.get("cast", 0)) + 1


func protection(source: Node, target: Node) -> int:
	if not target.enemy or grid.hex_distance(source.hex_coordinate, target.hex_coordinate) <= 1:
		return 0
	var reduction := 3 if flag(target, "bulwark") >= round_number() else 0
	var body := unit(String(state.units.get(String(target.name), {}).get("body", "")))
	if body != null and flag(target, "body_until") >= round_number() and grid.hex_distance(body.hex_coordinate, target.hex_coordinate) <= 2:
		reduction += 2
	return reduction


func combat_event(kind: String, event: Dictionary) -> void:
	if kind != "EFFECT" or event.get("effect") != Effect.Type.DAMAGE or int(event.get("actual", 0)) <= 0:
		return
	var target := unit(event.target)
	var source := unit(event.unit.id)
	if target == null or source == null or not target.enemy or source.enemy:
		return
	if target.template_id == "EC28":
		var info := record(target)
		info.pain = mini(2, int(info.get("pain", 0)) + 1)
	if target.template_id == "EC29" and flag(target, "mirror") >= round_number() and flag(target, "mirror_used", -1) != round_number():
		if grid.hex_distance(target.hex_coordinate, source.hex_coordinate) >= 2:
			record(target).mirror_used = round_number()
			status(target, source, "weak")


func extend_boss(boss: Node, plan: Dictionary) -> Dictionary:
	if plan.is_empty() or int(arena.state.phase) != 2:
		return plan
	var support := nearby_enemy(boss, 5, "EC21" if boss.template_id == "B01" else "EC38")
	if support != null and not support.statuses.has("disrupted"):
		plan["aide"] = String(support.name)
		plan.text += " · " + ("递盾" if boss.template_id == "B01" else "残炭")
		if boss.template_id == "B02":
			var embers: Array[Dictionary] = []
			for part: Dictionary in plan.segments:
				for point: Array in part.cells:
					if grid.hex_distance(at(point), support.hex_coordinate) > 3:
						continue
					var extra := _ember_near(at(point), plan.cells)
					if extra != INVALID:
						embers.append({"side": part.side, "cell": [extra.x, extra.y]})
						break
			plan["embers"] = embers
	return plan


func _ember_near(center: Vector2i, warned: Array) -> Vector2i:
	for tile: Vector2i in grid.get_hex_neighbors(center):
		if grid.cells.has(tile) and grid.cells[tile].walkable and not sensitive(tile):
			if [tile.x, tile.y] not in warned:
				return tile
	return INVALID


func boss_after(source: Node, plan: Dictionary) -> void:
	var support := unit(plan.get("aide", ""))
	if support == null or support.statuses.has("disrupted") or grid.hex_distance(source.hex_coordinate, support.hex_coordinate) > 5:
		return
	if source.template_id == "B01":
		status(support, source, "guard")
	elif battle.special != null:
		for ember: Dictionary in plan.get("embers", []):
			if not arena.switch_off(ember.side):
				battle.special.add_fire([ember.cell], true)
	_increment(state.links, "boss/" + source.template_id)


func _support_link(leader: Node, target: Node) -> void:
	var id: String = arena.config.get("link", "")
	var pair: Dictionary = Ecology.data().relations.get(id, {})
	if pair.get("leader") != leader.template_id or flag(leader, "link_round", -1) == round_number():
		return
	var support := nearby_enemy(leader, int(pair.distance), pair.partner)
	if support == null or support.statuses.has("disrupted"):
		return
	var valid_target: bool = target != null and target.is_alive() and not target.enemy
	if pair.mode not in ["guard", "heal", "rage"] and not valid_target:
		return
	match String(pair.mode):
		"pin": hit(support, target, 2, true)
		"root": status(support, target, "rooted")
		"rage": status(support, leader, "enraged")
		"mark": status(support, target, "bleeding")
		"guard": status(support, leader, "guard")
		"weak": status(support, target, "weak")
		"ray":
			if not grid.has_los(support.hex_coordinate, target.hex_coordinate):
				return
			hit(support, target, 3, true)
		"seal": status(support, target, "weak")
		"pull":
			if not shift(target, 1):
				status(support, target, "weak")
		"heal": heal(support, leader, 4)
	record(leader).link_round = round_number()
	_increment(state.links, id)

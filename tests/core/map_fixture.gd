extends "res://tests/core/core_fixture.gd"

const Catalog = preload("res://run/core_demo_catalog.gd")
const Maps = preload("res://run/core_map_catalog.gd")
const Specials = preload("res://run/core_special_catalog.gd")
const Adventure = preload("res://run/core_adventure.gd")
const Route = preload("res://run/core_route.gd")
const Driver = preload("res://tests/core/special_battle_driver.gd")
const PAIRS := [["IRON_JAW", "MIND_GAP"], ["HALBERD", "SHADOW"], ["ROCK_TAMER", "BONE_PRIEST"],
	["ASH_FIRE", "THUNDER"], ["DEMOLITION", "PENDULUM"], ["ASH_MEDIC", "CARTER"]]

var proposals := {}
var movable_proposals := {}


func catalog() -> void:
	var seen := {}
	for seed_value in range(1, 240):
		var data := legacy_routes(Adventure.create(seed_value, party(PAIRS[0]), {}, {}, true, true, true))
		for graph: Dictionary in data.run.demo.routes.values():
			for node: Dictionary in graph.nodes.values():
				if node.kind not in ["battle", "elite", "boss"]:
					continue
				var ec := Catalog.encounter(node.content)
				var profile := Maps.profile(ec.map, int(node.seed))
				for id: String in ec.enemies:
					seen[id] = true
				var key := "%s:%d" % [ec.map, profile.layout]
				var marker := {"seed": seed_value, "node": node.id, "chapter": graph.chapter, "encounter": node.content}
				if not proposals.has(key):
					proposals[key] = marker
				if key in ["M04:1", "M05:0"] and not movable_proposals.has(key):
					var enemy: String = ec.enemies[0]
					if int(Catalog.Ecology.enemy(enemy).get("size", 1)) < 3 and enemy not in Specials.balance().heavy:
						movable_proposals[key] = marker
		if proposals.size() == 24 and seen.size() == 58 and movable_proposals.size() == 2:
			break
	check(proposals.size() == 24, "正式 Seed 生成触及八图各三种部署及目标")
	check(seen.size() == 58, "兼容旧路线仍可生成 56 种敌人与 2 个首领")


func party(ids: Array) -> Array:
	if not ids.is_empty():
		return ids.map(func(id: String) -> Dictionary: return Specials.member(id))
	var departure := Controller.Setup.Departure.new()
	departure.p3_enabled = false
	if not departure.open().is_empty():
		return []
	var ids_actual := departure.eligible_ids().slice(0, 2)
	return departure.build_members(ids_actual, ids_actual.map(func(id: String) -> Array: return departure.initial_loadout(id))).members


func open_map(key: String, ids: Array = [], movable: bool = false) -> Battle:
	var candidates := movable_proposals if movable else proposals
	if not candidates.has(key):
		return null
	var marker: Dictionary = candidates[key]
	var data := legacy_routes(Adventure.create(int(marker.seed), party(ids), {}, {}, true, true, true))
	var starting := Adventure.apply(data, "starting", {"id": "R06"})
	if not starting.error.is_empty():
		return null
	data = starting.payload
	var demo: Dictionary = data.run.demo
	demo.chapter = marker.chapter
	var graph := Route.current(demo)
	var target: Dictionary = graph.nodes[marker.node]
	for previous: Dictionary in graph.nodes.values():
		if target.id in previous.next:
			demo.current = previous.id
			demo.completed[previous.id] = true
			break
	var entered := Adventure.apply(data, "enter", {"id": target.id})
	if not entered.error.is_empty() or Save.commit(entered.payload) != OK:
		return null
	app.show_home()
	app._resume()
	return app.battle_view.battle if is_instance_valid(app.battle_view) else null


func activate(battle: Battle, unit: Unit) -> void:
	battle.arena.state.waiting_order = false
	battle.turn_index = 0
	battle.order.assign([unit.stable_order])
	for other: Unit in battle.actors:
		if other != unit:
			other.set_acting(false)
			if other.is_alive():
				battle.order.append(other.stable_order)
	unit.set_acting(true)
	unit.ap = unit.max_ap
	unit.statuses.remove("rooted")


func place(battle: Battle, unit: Unit, at: Vector2i) -> bool:
	if unit.hex_coordinate == at:
		return true
	if battle.grid.is_blocked(at):
		return false
	battle._move_actor(unit, at)
	battle.movement_origin.erase(String(unit.name))
	return true


func adjacent(battle: Battle, anchor: Vector2i) -> Vector2i:
	for at: Vector2i in battle.grid.get_hex_neighbors(anchor):
		if not battle.grid.is_blocked(at) and not battle.grid.is_hazard(at) and battle.grid.elevation(at) == battle.grid.elevation(anchor):
			return at
	return Battle.INVALID_HEX

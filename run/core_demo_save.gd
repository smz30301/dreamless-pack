extends RefCounted

const Route = preload("res://run/core_route.gd")
const Catalog = preload("res://run/core_demo_catalog.gd")
const Economy = preload("res://run/core_economy.gd")
const Roster = preload("res://run/core_roster.gd")
const Loot = preload("res://run/core_loot.gd")
const Specials = preload("res://run/core_special_catalog.gd")


static func valid(data: Dictionary) -> bool:
	var run: Dictionary = data.run
	var demo: Variant = run.demo
	var profile: Variant = run.profile
	if not demo is Dictionary or not profile is Dictionary or demo.get("version") != 1:
		return false
	if not demo.has_all(["chapter", "routes", "current", "active", "visited", "completed", "battles", "bosses", "shops",
			"event_receipts", "camp_receipts", "chapter_relief", "ledger", "special", "relics", "lessons", "upgrades",
			"debt", "debt_default", "scout", "pending_ap", "participants", "resting_at_start", "final", "notice", "starting"]):
		return false
	if not demo.routes is Dictionary or demo.routes.size() not in [2, 3] or not _integer(demo.chapter, 1, demo.routes.size()):
		return false
	for chapter in range(1, demo.routes.size() + 1):
		var route: Variant = demo.routes.get(str(chapter))
		if not route is Dictionary or not Route.graph_valid(route):
			return false
		var pool: Array = Catalog.Maps.data().normal_pools[str(chapter)]
		for room: Dictionary in route.nodes.values():
			if room.has("battlefield") and (not demo.has("p5") or room.kind != "battle"
					or not room.battlefield is String or room.battlefield not in pool):
				return false
	var graph: Dictionary = demo.routes[str(int(demo.chapter))].nodes
	if not demo.current is String or not demo.active is String:
		return false
	if (not demo.current.is_empty() and not graph.has(demo.current)) or (not demo.active.is_empty() and not graph.has(demo.active)):
		return false
	if not demo.battles is Array or demo.battles.size() > 30 * demo.routes.size() or not demo.ledger is Dictionary:
		return false
	for key in ["completed", "shops", "event_receipts", "camp_receipts", "chapter_relief", "special", "lessons", "upgrades", "final"]:
		if not demo[key] is Dictionary:
			return false
	for key in ["visited", "bosses", "relics", "participants", "resting_at_start", "starting"]:
		if not demo[key] is Array:
			return false
	if not _integer(demo.pending_ap, -1, data.team.size() - 1) or not _integer(demo.debt, 0, 30) or not demo.notice is String:
		return false
	if not profile.has_all(["memory", "ledger", "history", "unlocks", "banked", "bosses", "dogs", "successes", "failures"]):
		return false
	if not profile.ledger is Dictionary or not Economy.valid_ledger(profile.ledger, "memory", int(profile.memory)):
		return false
	if not profile.history is Dictionary or not profile.dogs is Dictionary or not profile.banked is Dictionary:
		return false
	if not profile.bosses is Array or not profile.unlocks is Array:
		return false
	if profile.has("specials") and (not profile.specials is Array or not profile.specials.all(func(id: Variant) -> bool:
		return id is String and not Specials.role(id).is_empty() and profile.dogs.has(id))):
		return false
	if demo.has("p3") and not _valid_specials(data, demo):
		return false
	if demo.has("p4") and not _valid_ecology(data, demo):
		return false
	if demo.has("p5") and not _valid_spatial(data, demo, graph):
		return false
	if not Economy.valid_ledger(demo.ledger, "echoes", int(run.echoes)) or not _valid_chests(demo, run.id):
		return false
	if not data.get("departure") is Array or not data.get("units") is Array or data.units.size() < Roster.MIN_PARTY_SIZE:
		return false
	if not data.get("backpack") is Array or data.backpack.size() != 9:
		return false
	for row: Variant in data.backpack:
		if not row is Dictionary or (not row.is_empty() and (not row.get("id") is String or
				not _integer(row.get("count"), 1, Loot.stack_limit(row.id)))):
			return false
	if data.units.size() < data.departure.size():
		return false
	for i in data.departure.size():
		var row: Variant = data.units[i]
		if not row is Dictionary or not row.has_all(["id", "hp", "stress", "statuses", "turns", "panic_slot", "cooldowns"]):
			return false
		if not _integer(row.hp, 0, int(data.departure[i].stats.max_hp)) or not _integer(row.stress, 0, 200):
			return false
	if run.status in ["settlement", "failed"]:
		return data.has("settlement") and graph.has(demo.active)
	if data.has("settlement"):
		return false
	match run.status:
		"starting", "route": return demo.active.is_empty()
		"battle_pending", "battle":
			return (graph.has(demo.active) and not Route.battle_encounter(graph[demo.active]).is_empty()
				and data.outcome == "" and data.seed == (int(graph[demo.active].seed) & 0x7fffffff)
				and (run.status == "battle_pending" or (_runtime(data.get("arena"))
					and _valid_fixed_battle(data, Route.battle_encounter(graph[demo.active])))))
		"chest":
			return graph.has(demo.active) and graph[demo.active].kind == "chest" and not demo.completed.has(demo.active) \
				and demo.active in Route.reachable(demo)
		"shop", "event", "camp", "boundary":
			return (graph.has(demo.active) and Route.entry_kind(graph[demo.active]) == run.status
				and graph[demo.active].kind in [run.status, "event"])
		"ended": return profile.history.has(run.id) and not demo.final.is_empty()
	return false


static func _valid_chests(demo: Dictionary, run_id: String) -> bool:
	for chapter: String in demo.routes:
		var route: Dictionary = demo.routes[chapter]
		if int(route.get("version", 1)) != Route.VERSION:
			continue
		for id: String in route.columns[8]:
			var reward: int = Route.CHEST_REWARDS[int(chapter) - 1]
			var receipt := "%s/chest/%s" % [run_id, id]
			if route.nodes[id].reward != reward or demo.completed.has(id) != demo.ledger.has(receipt):
				return false
			if demo.ledger.has(receipt) and (demo.ledger[receipt].amount != reward or id not in demo.visited):
				return false
	return true


static func _valid_fixed_battle(data: Dictionary, encounter: Dictionary) -> bool:
	if not Catalog.is_fixed_map(encounter.map):
		return true
	var mechanism := Catalog.special_definition(encounter.map).mechanism
	return Catalog.FixedMechanism.valid(data.arena.get("fixed_map"), mechanism, int(data.get("round", 0)))


static func _runtime(arena: Variant) -> bool:
	if not arena is Dictionary or not arena.has_all(["phase", "transition_until", "turns_done", "tide_flip",
			"rescue_round", "rescued", "brood_spawned", "first_panic", "first_death", "kill_round", "waiting_order"]):
		return false
	for key in ["plans", "switches", "temporary_spikes", "last_action", "banked_ap", "unit_flags", "decoy"]:
		if not arena.get(key) is Dictionary:
			return false
	return arena.get("open_gates") is Array and arena.get("crossed") is Array and _integer(arena.phase, 1, 2)


static func _valid_spatial(data: Dictionary, demo: Dictionary, graph: Dictionary) -> bool:
	var version: Variant = demo.p5
	if not demo.has("p4") or not version is Dictionary or version.get("version") != 1:
		return false
	if data.run.status != "battle":
		return true
	if not graph.has(demo.active) or not data.get("arena") is Dictionary:
		return false
	var node: Dictionary = graph[demo.active]
	var selected := Route.battle_encounter(node)
	if selected.is_empty():
		return false
	if Catalog.is_fixed_map(selected.map):
		return true
	var state: Variant = data.arena.get("spatial")
	if not state is Dictionary or state.get("profile") != Catalog.Maps.profile(selected.map, int(node.seed)):
		return false
	if not state.get("complete") is bool or not state.get("hold_tide") is bool:
		return false
	if not _integer(state.get("round"), 1, 10000) or state.round != data.get("round") or not _integer(state.get("phase"), 0, 1):
		return false
	if not _integer(state.get("progress"), 0, 10000) or not state.get("used") is Dictionary or not state.get("metrics") is Dictionary:
		return false
	var crates: Variant = state.get("crate_moves", {})
	if not crates is Dictionary or crates.size() > 2:
		return false
	for move: Variant in crates.values():
		if not move is Array or move.size() != 4 or not move.all(func(axis: Variant) -> bool: return _integer(axis, -12, 30)):
			return false
	return ["moved", "elevated", "mechanism", "forced", "falls", "tides", "objective"].all(
		func(key: String) -> bool: return _integer(state.metrics.get(key), 0, 1000000))


static func _valid_specials(data: Dictionary, demo: Dictionary) -> bool:
	var p3: Variant = demo.p3
	if not p3 is Dictionary or p3.get("version") != 1:
		return false
	for key in ["growth", "rerolls", "partners"]:
		if not p3.get(key) is Dictionary:
			return false
	for id: String in p3.growth:
		if Specials.role(id).is_empty() or not _integer(p3.growth[id], 1, 2):
			return false
	for chapter: String in p3.rerolls:
		if not demo.routes.has(chapter) or not _integer(p3.rerolls[chapter], 1, 2):
			return false
	for id: String in p3.partners:
		var row: Variant = p3.partners[id]
		if Specials.role(id) != "ROCK_TAMER" or not row is Dictionary or not _integer(row.get("hp"), 0, 80):
			return false
		if not row.get("revived") is bool or not row.get("condition") is Dictionary:
			return false
	for route: Dictionary in demo.routes.values():
		for node: Dictionary in route.nodes.values():
			if node.kind == "event" and node.has("recruit") and node.recruit not in Specials.roster().encounters.get(node.content, []):
				return false
	if data.run.status == "battle":
		var state: Variant = data.get("arena", {}).get("p3")
		if not state is Dictionary or not state.get("echoes") is Array:
			return false
		for key in ["flags", "holds", "mines", "fire", "metrics", "links", "partners"]:
			if not state.get(key) is Dictionary:
				return false
	return true


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(value) and floor(value) == value and value >= low and value <= high


static func _valid_ecology(data: Dictionary, demo: Dictionary) -> bool:
	var value: Variant = demo.p4
	if not demo.has("p3") or not value is Dictionary or value.get("version") != 1:
		return false
	for graph: Dictionary in demo.routes.values():
		for node: Dictionary in graph.nodes.values():
			if node.kind not in ["battle", "elite", "boss"]:
				continue
			var selected := Catalog.encounter(node.content)
			if not selected.is_empty() and Catalog.is_fixed_map(selected.map):
				if int(selected.chapter) != int(graph.chapter) or selected.kind != node.kind:
					return false
				continue
			var base: Array = Catalog.arenas().encounters.get(node.get("p4_base", ""), [])
			if base.is_empty() or selected.is_empty() or base[0] != selected.map or base[1] != selected.kind:
				return false
	if data.run.status == "battle":
		var runtime: Variant = data.get("arena", {}).get("ecology")
		return runtime is Dictionary and ["units", "tiles", "links", "triggered", "counters"].all(
			func(key: String) -> bool: return runtime.get(key) is Dictionary)
	return true

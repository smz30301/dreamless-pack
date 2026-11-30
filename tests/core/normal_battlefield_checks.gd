extends "res://tests/core/map_fixture.gd"

const SEEDS := 200
const TEAM := ["HALBERD", "SHADOW", "ASH_MEDIC", "THUNDER"]


func run() -> void:
	open_app(true, true, true, true)
	if not app.load_error.is_empty():
		check(false, app.load_error)
		finish()
		return
	var coverage := {}
	var count := 0
	var same_entries := 0
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for seed_value in SEEDS:
		var data := Adventure.create(seed_value, party(TEAM), {}, {}, true, true, true)
		for graph: Dictionary in data.run.demo.routes.values():
			count += graph.paths.size()
			var pool: Array = Maps.data().normal_pools[str(graph.chapter)]
			check(_check_routes(graph, pool), "Seed %d · 第 %d 章所有路线地图归章且无重复" % [seed_value, graph.chapter])
			var entrances := {}
			for id: String in graph.entries:
				entrances[graph.nodes[id].battlefield] = true
			same_entries += int(entrances.size() == 1)
			for id: String in Route.nodes_of_kind(graph, "battle"):
				var node: Dictionary = graph.nodes[id]
				var map_id: String = node.battlefield
				var layout: int = Maps.profile(map_id, int(node.seed)).layout
				var key := "%s:%d" % [map_id, layout]
				digest.update(("%s/%s/%s\n" % [seed_value, id, key]).to_utf8_buffer())
				if not coverage.has(key):
					coverage[key] = {"seed": seed_value, "chapter": graph.chapter, "node": id}
	print("NORMAL ROUTES %d seeds / %d paths / %d variants / SHA-256 %s" % [
		SEEDS, count, coverage.size(), digest.finish().hex_encode()])
	print("NORMAL ENTRIES %d chapters have only one map across entrances" % same_entries)
	check(same_entries == 0, "每张章图的六个入口至少提供两种普通战场")
	check(coverage.size() == 90, "30 张普通战场的 90 种部署全部可由新档抽到")
	var shapes := {}
	var keys := coverage.keys()
	keys.sort()
	for key: String in keys:
		await _open_battle(key, coverage[key], shapes)
	check(shapes.size() == 30, "30 张地图的可走轮廓、墙与高地组合各不相同")
	_check_legacy()
	finish()


func _check_routes(graph: Dictionary, pool: Array) -> bool:
	for path: Array in graph.paths:
		var seen := {}
		for id: String in path:
			var node: Dictionary = graph.nodes[id]
			if node.kind != "battle":
				if node.has("battlefield"):
					return false
				continue
			var map_id: String = node.get("battlefield", "")
			if map_id not in pool or seen.has(map_id):
				return false
			seen[map_id] = true
	return true


func _open_battle(key: String, marker: Dictionary, shapes: Dictionary) -> void:
	var map_id := key.get_slice(":", 0)
	var layout := int(key.get_slice(":", 1))
	var data := Adventure.create(marker.seed, party(TEAM), {}, {}, true, true, true)
	data = Adventure.apply(data, "starting", {"id": "R06"}).payload
	var demo: Dictionary = data.run.demo
	demo.chapter = marker.chapter
	var graph := Route.current(demo)
	var node: Dictionary = graph.nodes[marker.node]
	for previous: Dictionary in graph.nodes.values():
		if node.id in previous.next:
			demo.current = previous.id
			break
	var entered := Adventure.apply(data, "enter", {"id": node.id})
	var saved: bool = entered.error.is_empty() and Save.commit(entered.payload) == OK
	check(saved, key + " 正式路线进入，待战档可保存")
	if not saved:
		return
	app.show_home()
	app._resume()
	if not is_instance_valid(app.battle_view):
		check(false, key + " 未部署战斗")
		return
	var battle := app.battle_view.battle
	var grid: Node = battle.grid
	var spatial := battle.arena.spatial
	check(spatial != null and grid.battlefield_data.battlefield_id == map_id
		and spatial.profile.layout == layout and Route.describe(node) == grid.battlefield_data.display_name
		and battle.arena.config.enemies == Catalog.encounter(node.content).enemies,
		key + " 棋盘、变体、节点标题与敌方阵容一致")
	if spatial == null:
		return
	var occupied := {}
	var alive := 0
	var safe := true
	for unit: Unit in battle.actors:
		if unit.is_alive():
			var at := unit.hex_coordinate
			occupied[at] = true
			alive += 1
			safe = (safe and grid.cells.has(at) and grid.cells[at].walkable
				and at not in grid.submerged and grid.get_object_at(at) == null)
	check(battle.player_units.size() == 4 and occupied.size() == alive and safe,
		key + " 四犬与全部存活敌人安全部署")
	check(_connected(battle), key + " 所有犬、敌人与目标可达，潮桥两相均可跨越")
	if layout == 0:
		shapes[str([grid.cells.keys(), battle.arena.map.walls, grid.heights])] = true
	var folder := OS.get_environment("DOGDUNGEON_ART_CAPTURES")
	if key in ["M22:0", "M26:0", "M28:0"] and not folder.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		RenderingServer.force_draw(false)
		var image := root.get_texture().get_image()
		check(image != null and image.save_png(folder.path_join("battle-" + map_id + ".png")) == OK, key + " 实机截图")
	var snapshot: Dictionary = Save.read().get("payload", {})
	check(snapshot.get("arena", {}).get("spatial", {}).get("profile", {}) == spatial.profile,
		key + " 战中快照保留地图和布局")
	if key in ["M11:0", "M14:1", "M19:2", "M22:0", "M26:1", "M30:2"]:
		app.show_home()
		app._resume()
		check(is_instance_valid(app.battle_view) and app.battle_view.battle.snapshot().arena == snapshot.arena,
			key + " 战中续档恢复机关和布局")
		app.show_home()
	if key == "M28:0":
		var patient := battle.player_units[0]
		patient.hp -= 6
		var before_hp := patient.hp
		var clinic := Maps.point(spatial.definition.fixture.at)
		battle._move_actor(patient, clinic)
		spatial.landed(patient, 1, false)
		check(patient.hp == before_hp + 4 and spatial.state.used.get("clinic") == 1, "M28 医灯首次实际回复 4 生命")
	await process_frame


func _connected(battle: Battle) -> bool:
	var spatial := battle.arena.spatial
	var targets := spatial.cells(spatial.variant.cells)
	for unit: Unit in battle.enemy_units + battle.player_units:
		if unit.is_alive():
			targets.append(unit.hex_coordinate)
	var phases := 2 if spatial.definition.has("bridge") else 1
	for phase in phases:
		if phases == 2:
			battle.grid.submerged.assign(spatial.cells(spatial.definition.bridge[phase]))
		var distances := battle.grid.navigation_costs(battle.player_units[0].hex_coordinate)
		if not targets.all(func(at: Vector2i) -> bool: return distances.has(at)):
			spatial.refresh()
			return false
	spatial.refresh()
	return true


func _check_legacy() -> void:
	var data := legacy_routes(Adventure.create(2235, party(TEAM), {}, {}, true, true, true))
	data = Adventure.apply(data, "starting", {"id": "R06"}).payload
	var id: String = Route.reachable(data.run.demo)[0]
	var entered := Adventure.apply(data, "enter", {"id": id})
	var saved: bool = entered.error.is_empty() and Save.commit(entered.payload) == OK
	check(saved, "无战场字段的旧两章档仍可保存")
	if not saved:
		return
	var expected: String = Catalog.encounter(Adventure.node(entered.payload).content).map
	app.show_home()
	app._resume()
	check(is_instance_valid(app.battle_view) and app.battle_view.battle.arena.config.map == expected,
		"旧两章档继续使用原遭遇地图")

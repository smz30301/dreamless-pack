extends RefCounted

const Catalog = preload("res://battlefields/battlefield_layout_catalog.gd")
const Seeds = preload("res://run/run_seed.gd")
const Room = preload("res://run/run_route_node_data.gd")
const Config = preload("res://run/chapter_config.gd")
const Players = preload("res://encounters/player_spawn_resolver.gd")
const Validator = preload("res://battlefields/battlefield_layout_validator.gd")


static func map_seed(run_seed: int, chapter: int, node_id: String, encounter_id: String, version: int = 2) -> int:
	return Seeds.campaign_domain_seed("BATTLEFIELD_LAYOUT_V%d|" % version + encounter_id,run_seed,chapter,node_id)


static func assign_graph(graph: RefCounted, definitions: Dictionary, history: Array = []) -> String:
	if OS.get_environment("DOGDUNGEON_LEGACY_MAP_FIXTURE") == "1": return ""
	var compatible: Dictionary = {}
	for layer: Array in graph.layers:
		for id: String in layer:
			var node: RefCounted = graph.get_node(id)
			if not Config.is_battle(node.node_type) or node.preview_data.has("reworked_selection"): continue
			if not compatible.has(node.payload_id):
				var available: Array = []
				for layout_id: String in Catalog.ids():
					var map: Resource = Catalog.get_layout(layout_id)
					if (map.height<7 or map.layout_version == 2) and definitions[node.payload_id].enemy_spawns.any(func(spawn: Resource) -> bool: return spawn.enemy_type=="chain_warden"): continue
					var deployed := Players.resolve(map,definitions[node.payload_id],4)
					if deployed.error.is_empty() and Validator.validate(map,deployed.positions,deployed.enemy_positions).is_empty(): available.append(layout_id)
				compatible[node.payload_id] = available
			var pool: Array = compatible[node.payload_id].duplicate()
			if node.node_type == Room.NodeType.BOSS_BATTLE:
				pool = pool.filter(func(layout_id: String) -> bool: return Catalog.LAYOUTS[layout_id].layout_version == 1 and Catalog.LAYOUTS[layout_id].height>=7 and Catalog.LAYOUTS[layout_id].map_archetype in ["objective","open","divided"])
			if pool.is_empty(): return "遭遇没有可兼容的战场布局："+node.payload_id
			var recent := _ancestors(graph,node,2,history)
			var choices: Array = pool.filter(func(layout_id: String) -> bool: return not recent.has(layout_id))
			if choices.is_empty():
				var immediate := _ancestors(graph,node,1,history)
				choices = pool.filter(func(layout_id: String) -> bool: return not immediate.has(layout_id))
			if choices.is_empty(): choices=pool
			var seed_value := map_seed(graph.run_seed,int(graph.diagnostics.chapter_index),node.node_id,node.payload_id)
			var rng := RandomNumberGenerator.new()
			rng.seed=seed_value
			node.preview_data["battlefield_id"]=choices[rng.randi_range(0,choices.size()-1)]
			node.preview_data["battlefield_seed"]=seed_value
			node.preview_data["battlefield_generator_version"]=2
	return ""


static func validate_preview(node: RefCounted, run_seed: int, chapter: int) -> String:
	if not node.preview_data.has("battlefield_generator_version"):
		return "新地图缺少生成版本。" if Catalog.LAYOUTS.has(node.preview_data.get("battlefield_id","")) else ""
	if not node.preview_data.battlefield_generator_version is int or node.preview_data.battlefield_generator_version not in [1, 2]: return "地图生成版本无效。"
	if not node.preview_data.get("battlefield_id") is String or not Catalog.LAYOUTS.has(node.preview_data.battlefield_id): return "地图选择ID无效。"
	if not node.preview_data.get("battlefield_seed") is int or node.preview_data.battlefield_seed != map_seed(run_seed,chapter,node.node_id,node.payload_id,node.preview_data.battlefield_generator_version): return "地图独立Seed无效。"
	return ""


static func _ancestors(graph: RefCounted, node: RefCounted, remaining: int, history: Array) -> Array:
	var result: Array = []
	for id: String in node.incoming_node_ids:
		if id == "START":
			result.append_array(history.slice(maxi(0,history.size()-remaining)))
			continue
		var previous: RefCounted = graph.get_node(id)
		var next_remaining: int = remaining
		if Config.is_battle(previous.node_type):
			result.append(previous.preview_data.battlefield_id)
			next_remaining-=1
		if next_remaining>0: result.append_array(_ancestors(graph,previous,next_remaining,history))
	return result

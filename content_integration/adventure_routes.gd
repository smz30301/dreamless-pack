extends RefCounted

const Seeds = preload("res://run/run_seed.gd")
const Room = preload("res://run/run_route_node_data.gd")
const Events = preload("res://content_integration/adventure_events.gd")
const PROFILE := "CONTENT_ADVENTURE_V1"
const MAPS := {
	1: ["behemoth_ribcage_rework", "inverted_garden_rework", "folded_theatre_rework", "tidal_archipelago_rework", "winch_mine_rework"],
	2: ["queen_bee_conservatory_rework", "brain_chamber_circuit_rework", "broken_clock_gallery_rework", "mirror_lake_platform_rework", "molten_pipeworks_rework"],
	3: ["fallen_throne_court_rework", "saint_nail_execution_ground_rework", "twin_altars_rift_rework", "starwell_observatory_rework", "spine_thorn_altar_rework"],
	4: ["prison_moon_platform_rework", "wind_eroded_zither_bridge_rework", "lighthouse_tide_ring_rework", "black_sail_shipyard_rework", "sin_stele_maze_rework"],
}
const PRESETS := {1: ["n01", "n02", "n03", "n04"], 2: ["n05", "n06", "h03"], 3: ["n07", "h04", "h05", "h06"], 4: ["n08", "e05", "e06"]}


static func enabled(graph: RefCounted) -> bool:
	return graph != null and graph.diagnostics.get("adventure_profile") == PROFILE


static func configure(graph: RefCounted, chapter: int, used_events: Array[String]) -> String:
	var assets: Script = load("res://content_integration/battle_content.gd")
	var available_maps: Array = MAPS[chapter].duplicate()
	var events: Array = Events.BY_CHAPTER[chapter].filter(func(id: String) -> bool: return not used_events.has(id))
	graph.diagnostics["adventure_profile"] = PROFILE
	for layer: Array in graph.layers:
		for id: String in layer:
			var node: RefCounted = graph.get_node(id)
			var rng := RandomNumberGenerator.new()
			rng.seed = Seeds.campaign_domain_seed("INTEGRATION_ROUTE", graph.run_seed, chapter, id)
			if node.node_type == Room.NodeType.EVENT:
				if events.is_empty(): return "本章事件不足。"
				var event_index := rng.randi_range(0, events.size() - 1)
				var event_id: String = events[event_index]
				events.remove_at(event_index)
				node.preview_data["adventure_event_id"] = event_id
			elif node.node_type == Room.NodeType.BATTLE:
				var eligible: Array = available_maps.duplicate()
				if layer.size() == 1: eligible.erase("twin_altars_rift_rework")
				if eligible.is_empty(): eligible = MAPS[chapter].filter(func(value: String) -> bool: return value != "twin_altars_rift_rework")
				var introductory: bool = chapter == 1 and node.layer_index == 0 and node.lane_index == 0
				if not introductory and chapter == 1 and node.layer_index == 0: eligible.erase("behemoth_ribcage_rework")
				var map_id: String = "behemoth_ribcage_rework" if introductory else eligible[rng.randi_range(0, eligible.size() - 1)]
				available_maps.erase(map_id)
				var definition: Resource = assets.map_by_id(map_id)
				if definition == null: return "冒险路线引用未知地图：" + map_id
				var presets: Array = PRESETS[chapter]
				var preset: String = "intro" if introductory else presets[rng.randi_range(0, presets.size() - 1)]
				var enemies: Array = ["grunt"] if introductory else assets.preset_ids(definition, preset)
				node.payload_id = "ADVENTURE_" + id
				var seed_value: int = battle_seed(graph.run_seed, chapter, id)
				var selection := {"map_id": map_id, "encounter_id": node.payload_id, "seed": seed_value, "enemy_ids": enemies}
				var failure: String = assets.selection_error(selection)
				if not failure.is_empty(): return failure
				node.display_name = definition.battlefield.display_name
				var counts: Dictionary = {}
				for enemy_id: String in enemies: counts[enemy_id] = int(counts.get(enemy_id, 0)) + 1
				var groups: Array[Dictionary] = []
				var threat_groups: Array[Dictionary] = []
				var names: Array[String] = []
				for enemy_id: String in counts:
					var enemy_name: String = assets.Catalog.TYPES[enemy_id].display_name
					names.append(enemy_name)
					groups.append({"enemy_type": enemy_id, "display_name": enemy_name, "count": counts[enemy_id]})
					threat_groups.append({"enemy_id": enemy_id, "count": counts[enemy_id]})
				node.preview_data.merge({"encounter_id": node.payload_id, "display_name": node.display_name,
					"battlefield_id": map_id, "battlefield_name": node.display_name, "enemy_count": enemies.size(),
					"enemy_composition": groups, "formation_name": definition.mechanism.display_name, "reworked_selection": selection,
					"enemy_types": counts.keys(), "enemy_names": names, "enemy_type_counts": counts, "encounter_seed": rng.seed,
					"objective": definition.objective_text, "preset_id": preset, "minimum_party": 2 if map_id == "twin_altars_rift_rework" else 1,
					"threat": assets.Threat.evaluate(threat_groups).score}, true)
	return ""


static func battle_seed(run_seed: int, chapter: int, node_id: String) -> int:
	return Seeds.campaign_domain_seed("BATTLE", run_seed, chapter, node_id) & 0x7fffffff


static func current_battle(state: RefCounted) -> Dictionary:
	if state == null or not enabled(state.route_graph): return {}
	var node: RefCounted = state.route_graph.get_node(state.current_node_id)
	return node.preview_data.get("reworked_selection", {}) if node != null else {}


static func validate_room(node: RefCounted, run_seed: int, chapter: int) -> String:
	if node.node_type == Room.NodeType.EVENT:
		if not Events.BY_CHAPTER[chapter].has(node.preview_data.get("adventure_event_id")): return "独立冒险事件身份无效。"
	if node.node_type != Room.NodeType.BATTLE:
		return "功能或 Boss 房间不能装配重做遭遇。" if node.preview_data.has("reworked_selection") else ""
	var selection: Variant = node.preview_data.get("reworked_selection")
	if not selection is Dictionary: return "普通房间缺少固定的重做遭遇。"
	if selection.get("map_id") != node.preview_data.get("battlefield_id") or not MAPS[chapter].has(selection.get("map_id")):
		return "重做地图与房间或章节不一致。"
	var minimum := 2 if selection.map_id == "twin_altars_rift_rework" else 1
	if node.preview_data.get("minimum_party") != minimum: return "地图目标的最低队伍人数无效。"
	if node.payload_id != "ADVENTURE_" + node.node_id or selection.get("encounter_id") != node.payload_id or selection.get("seed") != battle_seed(run_seed, chapter, node.node_id):
		return "重做遭遇身份或种子不一致。"
	return load("res://content_integration/battle_content.gd").selection_error(selection)

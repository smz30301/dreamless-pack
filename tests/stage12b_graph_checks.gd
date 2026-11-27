extends Resource

const Generator = preload("res://run/run_route_graph_generator.gd")
const Graph = preload("res://run/run_route_graph_data.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Seeds = preload("res://run/run_seed.gd")
const Encounters = preload("res://encounters/encounter_manager.gd")
const Enemies = preload("res://enemy/enemy_catalog.gd")
const Formation = preload("res://encounters/formation_data.gd")
const Plain = preload("res://run/battle_result_data.gd")
var suite: Variant
var encounter_by_id: Dictionary = {}
var observations: Dictionary = {
	"seed_count": 1000, "first_seed": 0, "last_seed": 999,
	"battle_node_count": 0, "utility_node_count": 0,
	"encounter_counts": {}, "difficulty_counts_by_battle_layer": {},
	"utility_lane_counts": {}, "graphs_with_repeats": 0,
	"repeated_battle_nodes": 0, "unreachable_nodes": 0,
	"executed_paths": 0, "exhaustive_seed": 42, "exhaustive_paths": 128,
	"balance_inference": false, "source": "GENERATED_ROUTE_GRAPH",
}


func run(test_suite: Variant) -> void:
	suite = test_suite
	for encounter: Resource in Encounters.ENCOUNTERS:
		encounter_by_id[encounter.encounter_id] = encounter
	var before: Dictionary = suite.definitions_snapshot_12a()
	thousand_seed_checks()
	exhaustive_path_checks()
	pool_checks()
	rng_checks()
	plain_data_checks()
	suite.check(suite.definitions_snapshot_12a() == before, "Route generation and graph traversal preserve every shared Character, Skill, Trait, Card, Enemy, Encounter and Battlefield definition")
	suite.ecosystem_observations["route_graph"] = observations.duplicate(true)
	await suite.process_frame


func thousand_seed_checks() -> void:
	var signatures: Dictionary = {}
	for value: int in 1000:
		var graph: Graph = generate_v1(value)
		var label := "seed " + str(value)
		suite.check(graph.validation_error.is_empty() and graph.validate().is_empty(), "Generated route graph validates: " + label)
		var correct_shape: bool = graph.layers.size() == 7 and graph.nodes.size() == 14 and graph.layers.all(func(layer: Array) -> bool: return layer.size() == 2)
		suite.check(correct_shape, "Fixed topology contains seven layers with two choices each: " + label)
		if not correct_shape or not graph.validation_error.is_empty():
			continue
		suite.check(graph.run_seed == value and graph.current_node_id.is_empty() and graph.visited_node_ids.is_empty() and graph.completed_node_ids.is_empty() and graph.get_available_node_ids() == graph.layers[0], "Fresh graph exposes only the first Battle layer without selecting a node: " + label)
		var snapshot: Dictionary = graph.export_data()
		var replay: Graph = generate_v1(value)
		suite.check(replay.export_data() == snapshot and Plain.is_plain(snapshot), "Same seed reproduces identical pure graph data: " + label)
		var battle_ids: Array[String] = []
		var first_difficulties: Array[int] = []
		var signature_rows: Array = []
		for layer_index: int in 7:
			var layer: Array = graph.layers[layer_index]
			var utility_types: Array[int] = []
			for lane_index: int in 2:
				var id: String = layer[lane_index]
				var node: RouteNode = graph.get_node(id)
				var expected_next: Array = graph.layers[layer_index + 1] if layer_index < 6 else []
				suite.check(node != null and id == "L%d_N%d" % [layer_index, lane_index] and node.node_id == id and node.layer_index == layer_index and node.lane_index == lane_index and not node.visited and not node.selected and node.next_node_ids == expected_next, "Stable node IDs and directed links preserve fixed next-layer connectivity: " + label + "/" + id)
				if node == null:
					continue
				signature_rows.append([node.node_type, node.payload_id, node.next_node_ids.duplicate()])
				if layer_index % 2 == 0:
					observations.battle_node_count += 1
					var encounter: Resource = encounter_by_id.get(node.payload_id)
					suite.check(node.node_type == RouteNode.NodeType.BATTLE and encounter != null, "Battle node references a formal existing encounter: " + label + "/" + id)
					if encounter == null:
						continue
					battle_ids.append(node.payload_id)
					var battle_layer: int = layer_index >> 1
					var allowed: Array = [[1, 2], [1, 2], [2, 3], [3, 4]][battle_layer]
					suite.check(allowed.has(encounter.difficulty), "Encounter difficulty belongs to its Battle layer pool: " + label + "/" + id)
					if layer_index == 0: first_difficulties.append(encounter.difficulty)
					preview_check(node, encounter, label)
					increment(observations.encounter_counts, node.payload_id)
					var key := str(battle_layer + 1)
					if not observations.difficulty_counts_by_battle_layer.has(key): observations.difficulty_counts_by_battle_layer[key] = {}
					increment(observations.difficulty_counts_by_battle_layer[key], str(encounter.difficulty))
				else:
					observations.utility_node_count += 1
					utility_types.append(node.node_type)
					increment(observations.utility_lane_counts, "%d|%d|%s" % [layer_index, lane_index, RouteNode.NodeType.keys()[node.node_type]])
					suite.check(not node.display_name.is_empty() and Plain.is_plain(node.preview_data), "Utility node has a public value-only preview: " + label + "/" + id)
				if layer_index > 0:
					var reachable: bool = graph.layers[layer_index - 1].all(func(previous_id: String) -> bool: return graph.get_node(previous_id).next_node_ids.has(id))
					if not reachable: observations.unreachable_nodes += 1
					suite.check(reachable, "Every offered node is reachable from both previous-layer choices: " + label + "/" + id)
			if layer_index % 2 == 1:
				utility_types.sort()
				var expected: Array = utility_pair(layer_index)
				expected.sort()
				suite.check(utility_types == expected, "Utility layer contains its approved pair in either seeded lane order: " + label + "/layer " + str(layer_index))
		first_difficulties.sort()
		suite.check(first_difficulties == [1, 2] and graph.diagnostics.get("battle1_fallback_used", false), "The formal pool offers its sole difficulty-one encounter plus a difficulty-two fallback in Battle 1: " + label)
		var unique_ids: Dictionary = {}
		for id: String in battle_ids: unique_ids[id] = true
		var repeats: int = battle_ids.size() - unique_ids.size()
		if repeats > 0: observations.graphs_with_repeats += 1
		observations.repeated_battle_nodes += repeats
		suite.check(battle_ids.size() == 8 and repeats == 0 and int(graph.diagnostics.get("repeat_count", -1)) == 0 and graph.diagnostics.get("unique_assignment_possible", false), "An adequate formal pool assigns eight distinct encounters without a greedy false shortage: " + label)
		signatures[JSON.stringify(signature_rows)] = true
		walk_path(graph, value % 128, label)
	observations["unique_content_signatures"] = signatures.size()
	observations["repeat_graph_rate"] = float(observations.graphs_with_repeats) / 1000.0
	suite.check(signatures.size() > 1 and int(observations.unreachable_nodes) == 0 and int(observations.graphs_with_repeats) == 0, "One thousand seeds vary route content while retaining full reachability and zero encounter repeats")
	for layer: int in [1, 3, 5]:
		for kind: int in utility_pair(layer):
			var name: String = RouteNode.NodeType.keys()[kind]
			suite.check(int(observations.utility_lane_counts.get("%d|0|%s" % [layer, name], 0)) > 0 and int(observations.utility_lane_counts.get("%d|1|%s" % [layer, name], 0)) > 0, "Seed variation places each Utility type in both left and right lanes: " + str(layer) + "/" + name)


func preview_check(node: RouteNode, encounter: Resource, label: String) -> void:
	var counts: Dictionary = {}
	var types: Array[String] = []
	for spawn: Resource in encounter.enemy_spawns:
		increment(counts, spawn.enemy_type)
		if not types.has(spawn.enemy_type): types.append(spawn.enemy_type)
	var preview: Dictionary = node.preview_data
	var actual_types: Array = preview.get("enemy_types", []).duplicate()
	types.sort()
	actual_types.sort()
	suite.check(preview.get("encounter_id", "") == encounter.encounter_id and preview.get("display_name", "") == encounter.display_name and preview.get("battlefield_id", "") == encounter.battlefield_id and int(preview.get("enemy_count", -1)) == encounter.enemy_spawns.size() and actual_types == types and preview.get("enemy_type_counts", {}) == counts and int(preview.get("difficulty", -1)) == encounter.difficulty and preview.get("formation_id", "") == encounter.formation_id and preview.get("formation_name", "") == Formation.NAMES[encounter.formation_id], "Battle preview reads real encounter count, archetypes, formation and difficulty: " + label + "/" + node.node_id)
	var composition: Dictionary = {}
	for row: Dictionary in preview.get("enemy_composition", []):
		composition[row.get("enemy_type", "")] = int(row.get("count", -1))
		suite.check(Enemies.TYPES.has(row.get("enemy_type", "")) and row.get("display_name", "") == Enemies.TYPES[row.enemy_type].display_name, "Preview archetype name comes from its real EnemyData: " + label + "/" + node.node_id + "/" + String(row.get("enemy_type", "")))
	var names: Array[String] = []
	for type_id: String in preview.get("enemy_types", []): names.append(Enemies.TYPES[type_id].display_name)
	suite.check(preview.get("enemy_names", []) == names, "Public preview names preserve the matching enemy-type order: " + label + "/" + node.node_id)
	suite.check(composition == counts and Plain.is_plain(preview) and not node.display_name.is_empty(), "Preview composition totals match actual spawn definitions without retaining Resource references: " + label + "/" + node.node_id)


func utility_pair(layer: int) -> Array:
	match layer:
		1: return [RouteNode.NodeType.REST, RouteNode.NodeType.CARD_REWARD]
		3: return [RouteNode.NodeType.TRAIT_REWARD, RouteNode.NodeType.REST]
		5: return [RouteNode.NodeType.CARD_REWARD, RouteNode.NodeType.TRAIT_REWARD]
	return []


func walk_path(graph: Graph, mask: int, label: String) -> void:
	var selected_ids: Array[String] = []
	var battles: int = 0
	var utility: int = 0
	suite.check(not graph.select_node("UNKNOWN") and not graph.select_node(String(graph.layers[2][0])) and not graph.complete_current_node(), "Fresh graph rejects unknown nodes, future-layer jumps and completion without selection: " + label)
	for layer_index: int in 7:
		var available: Array[String] = graph.get_available_node_ids()
		suite.check(available == graph.layers[layer_index], "Only the connected next layer is selectable: " + label + "/" + str(layer_index))
		var id: String = graph.layers[layer_index][(mask >> layer_index) & 1]
		var node: RouteNode = graph.get_node(id)
		var selected: bool = graph.select_node(id)
		suite.check(selected and graph.current_node_id == id and node.visited and node.selected and graph.get_available_node_ids().is_empty() and not graph.select_node(id) and not graph.select_node(String(graph.layers[layer_index][1 - node.lane_index])), "Selecting one node marks it visited and locks every further choice until completion: " + label + "/" + id)
		if not selected:
			return
		selected_ids.append(id)
		if node.node_type == RouteNode.NodeType.BATTLE: battles += 1
		else: utility += 1
		suite.check(graph.complete_current_node() and graph.current_node_id.is_empty() and not graph.complete_current_node() and not graph.select_node(id), "Node completes once and cannot be reentered or completed twice: " + label + "/" + id)
		for previous_id: String in selected_ids:
			suite.check(not graph.select_node(previous_id), "Visited route cannot be revisited or used for backtracking: " + label + "/" + previous_id)
	suite.check(battles == 4 and utility == 3 and graph.visited_node_ids == selected_ids and graph.completed_node_ids == selected_ids and graph.get_available_node_ids().is_empty() and graph.validate().is_empty(), "A completed branch contains exactly four Battles and three Utility nodes and has no further choices: " + label)
	observations.executed_paths += 1


func exhaustive_path_checks() -> void:
	for mask: int in 128:
		walk_path(generate_v1(42), mask, "exhaustive branch " + str(mask))
	suite.check(int(observations.executed_paths) == 1128, "Every one of the 128 complete branches and one path for each of one thousand seeds executes legal selection and completion")


func pool_checks() -> void:
	var small: Array = []
	for id: String in ["first_contact", "iron_wall", "dark_squad", "dark_company"]: small.append(encounter_by_id[id])
	var graph: Graph = generate_v1(42, small)
	suite.check(graph.validation_error.is_empty() and graph.validate().is_empty() and not graph.diagnostics.get("unique_assignment_possible", true) and int(graph.diagnostics.get("repeat_count", 0)) > 0 and not graph.diagnostics.get("repeated_encounter_ids", []).is_empty(), "An actually insufficient legal encounter pool permits explicit diagnosed repeats instead of deadlocking route generation")
	if graph.validation_error.is_empty(): walk_path(graph, 85, "insufficient-pool traversal")
	var empty: Graph = generate_v1(42, [])
	suite.check(not empty.validation_error.is_empty() and not empty.validate().is_empty() and empty.get_available_node_ids().is_empty(), "Empty encounter pool produces an explicit invalid nonselectable graph")
	var no_final: Graph = generate_v1(42, [encounter_by_id.first_contact, encounter_by_id.iron_wall])
	suite.check(not no_final.validation_error.is_empty() and not no_final.validate().is_empty() and no_final.get_available_node_ids().is_empty(), "A pool without any legal final-Battle candidate fails explicitly")
	var matching_pool: Array = []
	for id: String in ["first_contact", "iron_wall", "assassin_hunt", "cursed_ground", "dark_squad", "cursed_shot", "dark_company", "execution_team"]: matching_pool.append(encounter_by_id[id])
	for value: int in 32:
		var matched: Graph = generate_v1(value, matching_pool)
		suite.check(matched.validation_error.is_empty() and matched.diagnostics.get("unique_assignment_possible", false) and int(matched.diagnostics.get("repeat_count", -1)) == 0, "A tight but sufficient eight-encounter pool never misreports shortage after overlapping difficulty choices: " + str(value))
	var reversed_pool: Array = Encounters.ENCOUNTERS.duplicate()
	reversed_pool.reverse()
	suite.check(generate_v1(42, reversed_pool).export_data() == generate_v1(42).export_data(), "Candidate input order does not change the same-seed route graph")
	var two_easy: Array = Encounters.ENCOUNTERS.duplicate()
	for index: int in two_easy.size():
		if two_easy[index].encounter_id == "iron_wall":
			two_easy[index] = two_easy[index].duplicate(true)
			two_easy[index].difficulty = 1
	var easy: Graph = generate_v1(42, two_easy)
	var easy_difficulties: Array[int] = []
	for id: String in easy.layers[0]: easy_difficulties.append(int(easy.get_node(id).preview_data.difficulty))
	suite.check(easy.validation_error.is_empty() and easy_difficulties == [1, 1] and not easy.diagnostics.get("battle1_fallback_used", true), "A copied fixture with two legal difficulty-one encounters keeps Battle 1 entirely in that preferred pool")
	observations["shortage_fixture"] = graph.diagnostics.duplicate(true)
	observations["empty_pool_error"] = empty.validation_error
	observations["missing_final_pool_error"] = no_final.validation_error


func rng_checks() -> void:
	suite.check(Seeds.route_seed(42) == 1343563022 and Seeds.battle_seed(42, 0) == 912583171 and Seeds.skill_reward_seed(42, 0, "RUN_DOG_1", 0) == 866064516 and Seeds.skill_reward_seed(42, 0, "RUN_DOG_1", 0) == Seeds.reward_seed(42, 0, "RUN_DOG_1", 0), "New RNG domains preserve all Stage 12A recorded vectors and the Skill Reward alias")
	for value: int in 64:
		var expected: Dictionary = generate_v1(value).export_data()
		var battle_rng := RandomNumberGenerator.new()
		battle_rng.seed = Seeds.battle_seed(value, 2)
		var control := RandomNumberGenerator.new()
		control.seed = Seeds.battle_seed(value, 2)
		var first: int = battle_rng.randi()
		for generation: int in 4:
			for domain_seed: int in [Seeds.skill_reward_seed(value, 1, "RUN_DOG_1", generation), Seeds.card_reward_seed(value, "L1_N0", generation), Seeds.trait_reward_seed(value, "L3_N1", "RUN_DOG_1", generation)]:
				var reward_rng := RandomNumberGenerator.new()
				reward_rng.seed = domain_seed
				for draw: int in 8: reward_rng.randi()
		generate_v1(value + 1)
		suite.check(generate_v1(value).export_data() == expected and first == control.randi() and battle_rng.randi() == control.randi(), "Reward generation streams and other route queries cannot alter replayed graph content or Battle RNG: " + str(value))
		var seeds: Array[int] = [Seeds.route_graph_seed(value), Seeds.battle_seed(value, 0), Seeds.skill_reward_seed(value, 0, "RUN_DOG_1", 0), Seeds.card_reward_seed(value, "L1_N0", 0), Seeds.trait_reward_seed(value, "L3_N0", "RUN_DOG_1", 0)]
		var unique: Dictionary = {}
		for derived: int in seeds: unique[derived] = true
		suite.check(unique.size() == seeds.size(), "Route Graph, Battle, Skill, Card and Trait seeds occupy separate stable domains: " + str(value))
	seed(91273)
	var expected_first: int = randi()
	var expected_second: int = randi()
	seed(91273)
	var actual_first: int = randi()
	generate_v1(-42)
	Seeds.route_graph_seed(42)
	Seeds.card_reward_seed(42, "L1_N0", 1)
	Seeds.trait_reward_seed(42, "L3_N0", "RUN_DOG_2", 1)
	suite.check(actual_first == expected_first and randi() == expected_second and generate_v1(-42).export_data() == generate_v1(-42).export_data(), "Graph generation supports negative replay seeds without consuming global randomness")


func plain_data_checks() -> void:
	var graph: Graph = generate_v1(42)
	var snapshot: Dictionary = graph.export_data()
	var baseline: Dictionary = graph.export_data()
	suite.check(Plain.is_plain(snapshot), "Graph export includes values only and no Node, Resource, RNG or runtime references")
	snapshot.layers[0].clear()
	var first_id: String = graph.layers[0][0]
	snapshot.nodes[first_id].preview_data.enemy_types.clear()
	snapshot.nodes[first_id].preview_data.enemy_type_counts.clear()
	snapshot.nodes[first_id].next_node_ids.clear()
	snapshot.visited_node_ids.append("UNKNOWN")
	snapshot.diagnostics.clear()
	suite.check(graph.export_data() == baseline, "Mutating exported layers, nested previews, links, history and diagnostics cannot alter the live route graph")
	var available: Array[String] = graph.get_available_node_ids()
	available.clear()
	suite.check(graph.get_available_node_ids() == graph.layers[0] and graph.get_node("UNKNOWN") == null, "Available-node queries return independent arrays and unknown node lookup returns null")
	var broken: Graph = generate_v1(42)
	broken.get_node(first_id).next_node_ids.assign(["UNKNOWN"])
	suite.check(not broken.validate().is_empty(), "Graph validation rejects a dangling directed edge before it can become a route choice")


func increment(counts: Dictionary, key: String) -> void:
	counts[key] = int(counts.get(key, 0)) + 1


func generate_v1(value: int, pool: Array = Encounters.ENCOUNTERS) -> Graph:
	return Generator.generate(value, pool, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)

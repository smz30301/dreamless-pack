extends RefCounted

const State = preload("res://run/run_state.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Profile = preload("res://run/run_route_profile.gd")
const Generator = preload("res://run/run_route_graph_generator.gd")
const Config = preload("res://run/chapter_config.gd")
const Room = preload("res://run/run_route_node_data.gd")
const Seeds = preload("res://run/run_seed.gd")
const Progression = preload("res://run/chapter_progression_service.gd")


func run(suite: Variant) -> void:
	suite.check(State.RunPhase.RECRUITMENT == 14 and State.RunPhase.ABANDONED == 9 and Room.NodeType.SHOP == 6, "Existing phase and room ordinals are preserved")
	var unique_seeds: Dictionary = {}
	for seed_value: int in 1000:
		var all_ids: Dictionary = {}
		for chapter: int in range(1, 5):
			var graph := Generator.generate(seed_value, Generator.Encounters.ENCOUNTERS, Profile.ROUTE_PROFILE_CAMPAIGN_V4, chapter)
			var repeated := Generator.generate(seed_value, Generator.Encounters.ENCOUNTERS, Profile.ROUTE_PROFILE_CAMPAIGN_V4, chapter)
			suite.check(graph.validate().is_empty() and graph.export_data() == repeated.export_data(), "Campaign chapter deterministic valid DAG seed %d chapter %d" % [seed_value, chapter])
			var routes: Array = []
			for id: String in graph.layers[0]: _routes(graph, id, [], routes)
			var normal_count := 1 if chapter == 4 else 2
			var floor_count := 4 if chapter == 4 else 6
			var reached: Dictionary = {}
			var has_elite := false
			var avoids_elite := false
			var valid_paths := not routes.is_empty()
			for path: Array in routes:
				var normals := 0
				var bosses := 0
				var elites := 0
				for id: String in path:
					reached[id] = true
					var kind: int = graph.get_node(id).node_type
					normals += 1 if kind == Room.NodeType.BATTLE else 0
					bosses += 1 if kind == Room.NodeType.BOSS_BATTLE else 0
					elites += 1 if kind == Room.NodeType.ELITE_BATTLE else 0
				valid_paths = valid_paths and normals == normal_count and bosses == 1 and elites <= 1 and path.size() == floor_count
				has_elite = has_elite or elites == 1
				avoids_elite = avoids_elite or elites == 0
			suite.check(valid_paths and has_elite and avoids_elite and reached.size() == graph.nodes.size(), "Every complete route has mandatory Boss, optional Elite, exact battle budget and no inaccessible rooms %d/%d" % [seed_value, chapter])
			var isolated := true
			for id: String in graph.nodes:
				isolated = isolated and not all_ids.has(id)
				all_ids[id] = true
			suite.check(isolated, "Chapter node and cache identities never collide %d/%d" % [seed_value, chapter])
			unique_seeds[Seeds.chapter_seed(seed_value, chapter)] = true
		if seed_value < 20:
			for profile: int in [Profile.ROUTE_PROFILE_V1, Profile.ROUTE_PROFILE_RECRUITMENT_V2, Profile.ROUTE_PROFILE_DUNGEON_V3]:
				var legacy := Generator.generate(seed_value, Generator.Encounters.ENCOUNTERS, profile)
				suite.check(legacy.validate().is_empty() and legacy.nodes.size() == (24 if profile == 2 else 14), "Explicit legacy graph fixtures remain valid %d/%d" % [seed_value, profile])
	suite.check(unique_seeds.size() == 4000, "Chapter seed domains are distinct in the audited seed set")
	var corrupted := Generator.generate(42, Generator.Encounters.ENCOUNTERS, Profile.ROUTE_PROFILE_CAMPAIGN_V4)
	corrupted.get_node(corrupted.layers[0][0]).next_node_ids.assign(corrupted.layers.back())
	suite.check(not corrupted.validate().is_empty(), "Validator rejects bypassing floors and the mandatory Boss")
	seed(42)
	var expected_global := randi()
	seed(42)
	Generator.generate(500, Generator.Encounters.ENCOUNTERS, Profile.ROUTE_PROFILE_CAMPAIGN_V4, 3)
	suite.check(randi() == expected_global, "Campaign generation never advances the global RNG")
	for iteration: int in 100:
		var state := make_state(iteration)
		suite.check(state.run_phase == State.RunPhase.ROUTE_SELECTION and state.campaign.current_chapter == 1 and not Progression.continue_chapter(state) and not Progression.finish(state) and not Progression.enter_secret(state), "Chapter progression rejects premature continue, victory and secret entry %d" % iteration)
		var party := state.party_members.duplicate()
		var deck := state.run_deck_state
		var supply := state.supply
		state.party_members[0].current_hp -= 1
		state.party_members[0].current_stress = 2
		state.party_members[0].hunger = 1
		for chapter: int in range(1, 4):
			clear_data_fixture(state)
			suite.check(Progression.complete_chapter(state) and not Progression.complete_chapter(state), "Chapter clear is committed once from a complete Boss result %d/%d" % [iteration, chapter])
			var snapshot := state.export_data()
			suite.check(State.ResultData.is_plain(snapshot) and snapshot.campaign.completed_chapters.size() == chapter, "Campaign exports pure serializable chapter history %d/%d" % [iteration, chapter])
			if chapter < 3:
				var old := state.route_graph
				var before := supply.export_data()
				suite.check(Progression.continue_chapter(state) and not Progression.continue_chapter(state), "Continue creates exactly one next chapter %d/%d" % [iteration, chapter])
				suite.check(state.route_graph != old and state.campaign.chapters[chapter].graph == old and state.party_members == party and state.run_deck_state == deck and state.supply == supply and supply.export_data() == before, "Chapter transition preserves archived maps, member identities, deck and resources %d/%d" % [iteration, chapter])
				suite.check(state.party_members[0].current_stress == 2 and state.party_members[0].hunger == 1 and state.party_members[0].current_hp == party[0].current_hp, "Chapter transition does not heal, revive, reset hunger or stress %d/%d" % [iteration, chapter])
			suite.check(state.campaign.generate_chapter(chapter) == state.campaign.chapters[chapter], "Previously generated chapter is cached without regeneration %d/%d" % [iteration, chapter])
		suite.check(not state.campaign.secret_eligible() and Progression.finish(state) and state.run_outcome == "VICTORY" and state.campaign.final_ending == "STANDARD_VICTORY" and not Progression.finish(state), "Three chapters end a standard Campaign exactly once %d" % iteration)
	var secret := make_state(42)
	for chapter: int in range(1, 4):
		clear_data_fixture(secret)
		suite.check(Progression.complete_chapter(secret), "Secret condition data fixture clears chapter %d" % chapter)
		if chapter < 3: suite.check(Progression.continue_chapter(secret), "Secret condition fixture advances chapter %d" % chapter)
	secret.campaign.clues = {"fixture_1": {}, "fixture_2": {}, "fixture_3": {}}
	suite.check(Progression.offer_secret(secret) and Progression.enter_secret(secret) and not Progression.enter_secret(secret) and secret.campaign.current_chapter == 4 and secret.campaign.secret_entered, "Qualified secret choice creates playable four-floor chapter once")
	clear_data_fixture(secret)
	suite.check(Progression.complete_chapter(secret) and Progression.finish(secret) and secret.campaign.secret_chapter_completed and secret.campaign.final_ending == "SECRET_VICTORY", "Secret completion retains standard victory facts and selects secret ending")
	suite.observations14["data"] = {"map_seeds": 1000, "chapter_graphs": 4000, "chapter_transitions": 200, "chapter_completions": 300,
		"standard_rooms": 18, "standard_normal_battles": 6, "standard_bosses": 3, "optional_elites": [0, 3],
		"sample_kind": "CONTROLLED_DATA_FIXTURE", "natural_play_samples": 0}


static func make_state(seed_value: int) -> State:
	var state := State.new(seed_value, "DATA_FIXTURE", 0, Profile.ROUTE_PROFILE_CAMPAIGN_V4)
	state.party_members.append(Member.create_for_setup("RUN_DOG_1", "DOG_A", ["bodyguard", "battering_ram"]))
	state.party_members.append(Member.create_for_setup("RUN_DOG_2", "DOG_B", ["mark_prey", "rescue_step"]))
	assert(state.initialize_route_graph().is_empty())
	assert(state.transition_to(State.RunPhase.READY) and state.transition_to(State.RunPhase.ROUTE_SELECTION))
	return state


static func clear_data_fixture(state: State) -> void:
	var graph := state.route_graph
	while graph.completed_node_ids.size() < graph.layers.size():
		var id: String = graph.get_available_node_ids()[0]
		assert(graph.select_node(id))
		var node := graph.get_node(id)
		if Config.is_battle(node.node_type):
			state.completed_battles.append({"node_id": id, "chapter_index": state.campaign.current_chapter, "room_type": node.node_type, "result_type": "VICTORY"})
		assert(graph.complete_current_node())
	state.run_phase = State.RunPhase.BATTLE_RESULT
	state.campaign.current().boss_result = {"result_type": "VICTORY", "defeated": true, "sample_kind": "CONTROLLED_DATA_FIXTURE"}


func _routes(graph: Variant, id: String, previous: Array, result: Array) -> void:
	if id == "END": result.append(previous); return
	var path := previous.duplicate()
	path.append(id)
	for next: String in graph.get_node(id).next_node_ids: _routes(graph, next, path, result)

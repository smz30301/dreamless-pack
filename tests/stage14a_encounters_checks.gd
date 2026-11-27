extends RefCounted

const Data = preload("res://tests/stage14a_campaign_data_checks.gd")
const Setup = preload("res://run/battle_setup_data.gd")
const Adapter = preload("res://run/run_battle_adapter.gd")
const Maps = preload("res://battlefields/battlefield_manager.gd")
const Players = preload("res://encounters/player_spawn_resolver.gd")
const Encounters = preload("res://encounters/encounter_manager.gd")
const Mechanic = preload("res://combat/boss_encounter_definition.gd")
const Member = preload("res://run/run_party_member_state.gd")


func run(suite: Variant) -> void:
	var encounters_seen: Dictionary = {}
	var maps_seen: Dictionary = {}
	for seed_value: int in 64:
		var state := Data.make_state(seed_value)
		for chapter: int in range(1, 5):
			state.campaign.current_chapter = chapter
			state.route_graph = state.campaign.generate_chapter(chapter).graph
			for id: String in state.route_graph.nodes:
				var node := state.route_graph.get_node(id)
				if not Data.Config.is_battle(node.node_type): continue
				# Configuration fixtures inspect each generated candidate without pretending it was visited.
				state.route_graph.current_node_id = id
				state.run_phase = Data.State.RunPhase.ENTERING_BATTLE
				for count: int in [1, 2, 4]:
					state.party_members.clear()
					for slot: int in count:
						var member := Member.create_for_setup("RUN_DOG_%d" % (slot + 1), "DOG_A" if slot % 2 == 0 else "DOG_B", ["bodyguard", "battering_ram"])
						member.current_hp = 1 if seed_value % 2 == 0 else member.current_hp
						member.current_stress = 6 if seed_value % 3 == 0 else 0
						member.hunger = seed_value % 4
						state.party_members.append(member)
					var setup: RefCounted = Setup.from_state(state)
					var encounter: Resource = setup.get_encounter()
					var map: Resource = Maps.load_map(Maps.index_of(setup.battlefield_id))
					var positions := Players.resolve(map, encounter, count)
					suite.check(setup.validate().is_empty() and positions.error.is_empty() and Encounters.validate(encounter, map, positions.positions).is_empty(), "Chapter candidate has legal deployment for HP/stress/hunger and %d members seed %d node %s" % [count, seed_value, id])
					encounters_seen[encounter.encounter_id] = true
					maps_seen[setup.battlefield_id] = true
					if not setup.mechanic_config.is_empty():
						suite.check(Mechanic.validate(setup.mechanic_config).is_empty() and encounter.enemy_spawns.any(func(spawn: Resource) -> bool: return spawn.enemy_type == setup.mechanic_config.carrier_id), "Mechanic references existing carrier and registered abilities " + id)
					if seed_value == 0:
						var prepared := Adapter.prepare(setup)
						suite.check(prepared.error.is_empty() and prepared.battle != null and prepared.battle.run_initial_members.size() == count and prepared.battle.campaign_mechanic_config == setup.mechanic_config, "Original BattleAdapter creates configured Campaign actor and deck inputs " + id)
						if prepared.battle != null: prepared.battle.free()
			state.route_graph.current_node_id = ""
	suite.check(encounters_seen.size() >= 12 and maps_seen.size() == 2, "Chapter pools provide distinct existing encounters and two legal rectangular maps")
	var protected: Dictionary = {}
	for encounter: Resource in Encounters.ENCOUNTERS:
		protected[encounter.encounter_id] = encounter.battlefield_id
		suite.check(encounter.battlefield_id == "rect_expanded_arena", "Private runtime map choice never changes original Encounter " + encounter.encounter_id)
	suite.observations14["encounters"] = {"candidate_seeds": 64, "party_sizes": [1, 2, 4], "encounters_seen": encounters_seen.keys(), "maps_seen": maps_seen.keys(),
		"formal_encounters": protected.size(), "formal_battlefields": Maps.MAPS.size(), "sample_kind": "CONTROLLED_CONFIGURATION_FIXTURE", "runtime_hp_scaling": false}

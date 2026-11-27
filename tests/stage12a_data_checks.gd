extends Resource

const Run = preload("res://run/run_state.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Definition = preload("res://run/run_definition_data.gd")
const Routes = preload("res://run/run_catalog.gd")
const RunSeed = preload("res://run/run_seed.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Character = preload("res://characters/character_data.gd")
const Traits = preload("res://traits/trait_catalog.gd")
const Presets = preload("res://sandbox/character_stat_presets.gd")
const EXPECTED_ROUTES: Dictionary = {
	"ROUTE_A": ["first_contact", "hook_and_fang", "cursed_shot", "dark_company"],
	"ROUTE_B": ["iron_wall", "nightmare_hunt", "kill_zone", "split_formation"],
	"ROUTE_C": ["assassin_hunt", "plague_line", "mental_collapse", "support_battery"],
}
var suite: Variant


func run(test_suite: Variant) -> void:
	suite = test_suite
	var definitions_before: Dictionary = suite.definitions_snapshot_11e()
	var routes_before: Variant = suite.resource_snapshot_11e(Routes.ROUTES)
	route_checks()
	member_checks()
	phase_checks()
	seed_checks()
	plain_data_checks()
	suite.check_resource_purity_11e(definitions_before, "Run data construction and mutation preserve every existing shared definition")
	suite.check(suite.resource_snapshot_11e(Routes.ROUTES) == routes_before, "Run Runtime never writes to shared route definitions")
	suite.ecosystem_observations["run_data"] = {
		"normal_template_count": Normal.CHARACTERS.size(),
		"routes": Routes.get_routes().map(func(definition: Definition) -> Dictionary: return definition.export_data()),
		"phase_count": Run.RunPhase.size(),
		"seed_derivation_queries": 64,
		"runtime_only": true,
		"permanent_dog_id": "",
	}


func setup(seed_value: int = 42) -> Run:
	var state := Run.new(seed_value, "RUN_DATA_FIXTURE", preload("res://run/reward_offer_mode.gd").Mode.RANDOM_THREE, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	state.party_members.append(Member.create_for_setup("RUN_DOG_1", "DOG_A", ["bodyguard", "battering_ram"]))
	state.party_members.append(Member.create_for_setup("RUN_DOG_2", "DOG_B", ["mark_prey", "rescue_step"]))
	return state


func route_checks() -> void:
	suite.check(Routes.ROUTES.size() == 3 and Routes.validate_all().is_empty(), "Three curated four-battle routes resolve real stable encounter IDs")
	suite.check(Routes.get_route("UNKNOWN_ROUTE") == null, "Unknown route ID returns null")
	for id: String in EXPECTED_ROUTES:
		var definition := Routes.get_route(id)
		suite.check(definition != null and definition.battle_nodes == EXPECTED_ROUTES[id] and definition.final_node_index == 3, "Route preserves the approved encounter sequence: " + id)
		if definition == null:
			continue
		suite.check(definition.has_reward_after(0) and definition.has_reward_after(1) and definition.has_reward_after(2) and not definition.has_reward_after(3), "Only nonfinal route nodes declare a reward: " + id)
		suite.check(definition.encounter_id_at(-1).is_empty() and definition.encounter_id_at(4).is_empty() and not definition.has_reward_after(-1) and not definition.has_reward_after(4), "Out-of-range route queries cannot select a battle or reward: " + id)
		var copy: Dictionary = definition.export_data()
		copy.battle_nodes.clear()
		suite.check(definition.battle_nodes.size() == 4, "Exported route data owns its encounter array: " + id)
	var invalid := Definition.new()
	invalid.run_definition_id = "INVALID_ROUTE_FIXTURE"
	invalid.display_name = "数据测试路线"
	invalid.battle_nodes.assign(["first_contact", "iron_wall", "assassin_hunt", "unknown_encounter"])
	suite.check(not invalid.validate().is_empty(), "A route containing an unknown encounter is rejected")
	invalid.battle_nodes.assign(["first_contact", "iron_wall", "assassin_hunt"])
	suite.check(not invalid.validate().is_empty(), "A route containing fewer than four battles is rejected")
	invalid.battle_nodes.assign(EXPECTED_ROUTES.ROUTE_A)
	invalid.final_node_index = 2
	suite.check(not invalid.validate().is_empty(), "The declared final node must be the fourth battle")
	var returned := Routes.get_routes()
	returned.clear()
	suite.check(Routes.get_routes().size() == 3, "Caller mutation of the returned route list cannot alter the catalog")


func member_checks() -> void:
	for id: String in Normal.CHARACTERS:
		var member := Member.create_for_setup("RUN_DOG_1", id, ["bodyguard", "battering_ram"])
		var definition := Normal.get_character(id)
		suite.check(member != null and member.template_id == id and member.current_hp == definition.stats.max_hp and member.display_name == definition.display_name, "Every NORMAL template initializes from its formal definition: " + id)
		if member == null:
			continue
		suite.check(member.active_skill_ids == ["bodyguard", "battering_ram", ""] and member.trait_id.is_empty() and member.persistent_dog_id.is_empty() and member.current_stress == 0 and member.is_alive, "Every starting member has two skills, an empty third slot, optional Trait and fresh Runtime: " + id)
	for id: String in Traits.TRAITS:
		suite.check(Member.create_for_setup("RUN_DOG_1", "DOG_A", ["bodyguard", "battering_ram"], id) != null, "Every formal NORMAL Trait is legal in initial data: " + id)
	var invalid_builds: Array[Array] = [[], ["bodyguard"], ["bodyguard", "battering_ram", "mark_prey"], ["bodyguard", "bodyguard"], ["bodyguard", "ground_slam_test"], ["bodyguard", "unknown_skill"], ["", ""]]
	for values: Array in invalid_builds:
		var ids: Array[String] = []
		ids.assign(values)
		suite.check(not Member.validate_setup("RUN_DOG_1", "DOG_A", ids).is_empty() and Member.create_for_setup("RUN_DOG_1", "DOG_A", ids) == null, "Invalid initial skill count, duplicate, test or unknown Skill is rejected: " + str(values))
	for id: String in ["HEAVY_MASTIFF", "KILLER_HOUND", "UNKNOWN_TEMPLATE"]:
		suite.check(Member.create_for_setup("RUN_DOG_1", id, ["bodyguard", "battering_ram"]) == null, "SPECIAL or unknown template cannot initialize the Stage 12A party: " + id)
	for id: String in Presets.PRESETS:
		suite.check(Member.create_for_setup("RUN_DOG_1", "DOG_A", ["bodyguard", "battering_ram"], "", id) == null, "Sandbox stat preset cannot initialize a Run member: " + id)
	suite.check(Member.create_for_setup("", "DOG_A", ["bodyguard", "battering_ram"]) == null, "Empty Run member ID is rejected")
	suite.check(Member.create_for_setup("RUN_DOG_1", "DOG_A", ["bodyguard", "battering_ram"], "blood_scent") == null and Member.create_for_setup("RUN_DOG_1", "DOG_A", ["bodyguard", "battering_ram"], "unknown_trait") == null, "SPECIAL and unknown Traits cannot initialize a NORMAL Run member")
	var state := setup()
	state.party_members[1] = Member.create_for_setup("RUN_DOG_2", "DOG_A", ["bodyguard", "mark_prey"], "thick_fur")
	suite.check(state.validate_setup().is_empty(), "Two members may independently equip the same template and the same Skill")
	var first := state.party_members[0]
	var second := state.party_members[1]
	var second_before := second.export_data()
	first.current_hp = 1
	first.current_stress = 4
	first.active_skill_ids[0] = "backstab"
	first.trait_id = "steady_nerves"
	first.skills_acquired = 1
	first.damage_taken_total = 3
	suite.check(first.run_member_id != second.run_member_id and first.template_id == second.template_id and second.export_data() == second_before, "Duplicate templates retain independent IDs, HP, Stress, Build, Trait and statistics")
	var input_ids: Array[String] = ["bodyguard", "battering_ram", ""]
	var member := Member.create_for_setup("COPY_DOG", "DOG_A", input_ids)
	input_ids[0] = "mark_prey"
	suite.check(member.active_skill_ids == ["bodyguard", "battering_ram", ""], "Initial Runtime owns its skill array and accepts two occupied slots")
	var future_special := Member.new()
	future_special.character_kind = Character.CharacterKind.SPECIAL
	future_special.template_id = "HEAVY_MASTIFF"
	suite.check(future_special.export_data().character_kind == Character.CharacterKind.SPECIAL and future_special.persistent_dog_id.is_empty(), "Member data can represent a future SPECIAL kind without inventing a permanent individual")


func phase_checks() -> void:
	var original_names: Array[String] = ["SETUP", "READY", "ENTERING_BATTLE", "IN_BATTLE", "BATTLE_RESULT", "SKILL_REWARD", "ADVANCING", "RUN_VICTORY", "RUN_DEFEAT", "ABANDONED", "ROUTE_SELECTION", "REST_NODE", "CARD_REWARD", "TRAIT_REWARD"]
	var original_values: Array[int] = []
	for name: String in original_names: original_values.append(Run.RunPhase[name])
	suite.check(Run.RunPhase.size() >= 14 and original_values == range(14), "RunState preserves all fourteen original phase ordinals while allowing appended phases")
	var empty := Run.new(42, "", preload("res://run/reward_offer_mode.gd").Mode.RANDOM_THREE, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	suite.check(empty.run_phase == Run.RunPhase.SETUP and empty.current_room_index == 0 and not empty.transition_to(Run.RunPhase.READY), "An incomplete Run remains SETUP and cannot become READY")
	var state := setup()
	suite.check(state.validate_setup().is_empty() and state.transition_to(Run.RunPhase.READY), "A legal two-member starting party transitions explicitly to READY")
	var path: Array[int] = [Run.RunPhase.ENTERING_BATTLE, Run.RunPhase.IN_BATTLE, Run.RunPhase.BATTLE_RESULT, Run.RunPhase.SKILL_REWARD, Run.RunPhase.ADVANCING, Run.RunPhase.ENTERING_BATTLE, Run.RunPhase.IN_BATTLE, Run.RunPhase.BATTLE_RESULT, Run.RunPhase.RUN_VICTORY]
	for next_phase: int in path:
		suite.check(state.can_transition_to(next_phase) and state.transition_to(next_phase) and state.run_phase == next_phase, "The declared Run lifecycle permits phase: " + str(next_phase))
	suite.check(not state.transition_to(Run.RunPhase.SETUP) and not state.can_transition_to(Run.RunPhase.SKILL_REWARD), "A completed Run cannot mutate back into Setup or Reward")
	state = setup()
	suite.check(not state.transition_to(Run.RunPhase.IN_BATTLE) and state.run_phase == Run.RunPhase.SETUP and not state.can_transition_to(-1) and not state.can_transition_to(99), "Illegal and unknown transitions leave the phase unchanged")
	state.party_members.resize(1)
	suite.check(not state.validate_setup().is_empty(), "A one-member starting party is rejected")
	state = setup()
	state.party_members.append(Member.create_for_setup("RUN_DOG_3", "DOG_A", ["bodyguard", "battering_ram"]))
	suite.check(not state.validate_setup().is_empty(), "The party array can grow, while Stage 12A Setup still rejects three initial members")
	state = setup()
	state.party_members[1].run_member_id = state.party_members[0].run_member_id
	suite.check(not state.validate_setup().is_empty(), "Equal template IDs never allow duplicate Run member IDs")
	state = setup()
	state.party_members[0].persistent_dog_id = "FICTIONAL_PERMANENT_DOG"
	suite.check(not state.validate_setup().is_empty(), "Stage 12A refuses a fabricated permanent dog ID")
	state = setup()
	state.party_members[0].character_kind = Character.CharacterKind.SPECIAL
	suite.check(not state.validate_setup().is_empty(), "Future SPECIAL capacity does not bypass the current NORMAL-only Setup boundary")
	for terminal: int in [Run.RunPhase.RUN_DEFEAT, Run.RunPhase.ABANDONED]:
		state = setup()
		state.transition_to(Run.RunPhase.READY)
		state.transition_to(Run.RunPhase.ENTERING_BATTLE)
		state.transition_to(Run.RunPhase.IN_BATTLE)
		state.transition_to(Run.RunPhase.BATTLE_RESULT)
		suite.check(state.transition_to(terminal) and not state.can_transition_to(Run.RunPhase.READY), "Defeat and Abandoned are terminal phases: " + str(terminal))


func seed_checks() -> void:
	suite.check(RunSeed.route_seed(42) == 1343563022 and RunSeed.battle_seed(42, 0) == 912583171 and RunSeed.reward_seed(42, 0, "RUN_DOG_1", 0) == 866064516 and RunSeed.route_seed(-1) == 1246443751, "Stable seed byte encoding retains recorded Route, Battle and Reward vectors, including negative input")
	for run_seed: int in 64:
		var route := Routes.select_route(run_seed)
		var battle_rng := RandomNumberGenerator.new()
		battle_rng.seed = RunSeed.battle_seed(run_seed, 1)
		var expected_dice: int = battle_rng.randi()
		var expected_next: int = battle_rng.randi()
		var replay_rng := RandomNumberGenerator.new()
		replay_rng.seed = RunSeed.battle_seed(run_seed, 1)
		var actual_dice: int = replay_rng.randi()
		for generation: int in 6:
			var reward_rng := RandomNumberGenerator.new()
			reward_rng.seed = RunSeed.reward_seed(run_seed, 0, "RUN_DOG_1", generation)
			for draw: int in 5:
				reward_rng.randi()
		var actual_next: int = replay_rng.randi()
		suite.check(Routes.select_route(run_seed) == route and actual_dice == expected_dice and actual_next == expected_next, "Reward queries leave route selection and the local Battle RNG stream unchanged: " + str(run_seed))
	var reward := RunSeed.reward_seed(42, 1, "RUN_DOG_1", 0)
	suite.check(reward == RunSeed.reward_seed(42, 1, "RUN_DOG_1", 0) and reward != RunSeed.reward_seed(43, 1, "RUN_DOG_1", 0) and reward != RunSeed.reward_seed(42, 2, "RUN_DOG_1", 0) and reward != RunSeed.reward_seed(42, 1, "RUN_DOG_2", 0) and reward != RunSeed.reward_seed(42, 1, "RUN_DOG_1", 1), "Reward derivation includes Run seed, room, member ID and generation count")
	suite.check(RunSeed.route_seed(42) != RunSeed.battle_seed(42, 0) and RunSeed.battle_seed(42, 0) != RunSeed.reward_seed(42, 0, "RUN_DOG_1", 0) and RunSeed.battle_seed(42, 0) != RunSeed.battle_seed(42, 1), "Route, Battle, Reward and room seeds occupy separate derivation domains")
	seed(91273)
	var expected_first: int = randi()
	var expected_second: int = randi()
	seed(91273)
	var actual_first: int = randi()
	Routes.select_route(-1)
	RunSeed.route_seed(42)
	RunSeed.battle_seed(42, 3)
	RunSeed.reward_seed(42, 0, "RUN_DOG_2", 2)
	var actual_second: int = randi()
	suite.check(actual_first == expected_first and actual_second == expected_second, "Run seed derivation and route selection never consume global randomness")


func plain_data_checks() -> void:
	var state := setup()
	state.completed_battles.append({"encounter_id": "first_contact", "result_type": "VICTORY", "round_count": 2, "nested": [1]})
	state.selected_rewards.append({"run_member_id": "RUN_DOG_1", "skill_id": "backstab", "slot": 2})
	state.run_diagnostics = {"battles_started": 1, "rooms_completed": 1, "damage": {"player": 3}}
	var snapshot := state.export_data()
	suite.check(is_plain_data(snapshot), "Run snapshots contain only values, arrays and dictionaries, without Node, Resource or Runtime references")
	snapshot.party_members[0].active_skill_ids[0] = "mark_prey"
	snapshot.completed_battles[0].nested[0] = 99
	snapshot.selected_rewards[0].skill_id = "hamstring"
	snapshot.run_diagnostics.damage.player = 99
	snapshot.route_definition.battle_nodes.clear()
	suite.check(state.party_members[0].active_skill_ids[0] == "bodyguard" and state.completed_battles[0].nested == [1] and state.selected_rewards[0].skill_id == "backstab" and state.run_diagnostics.damage.player == 3 and state.route_definition.battle_nodes.size() == 4, "Caller mutation of an exported snapshot cannot modify members, result history, rewards, diagnostics or the route")
	state.party_members[1].is_alive = false
	state.party_members[1].current_hp = 0
	suite.check(state.living_members().size() == 1 and state.living_members()[0].run_member_id == "RUN_DOG_1", "Living-member data queries retain independent stable IDs")
	state.party_members[1].is_alive = true
	suite.check(state.living_members().size() == 1, "An inconsistent alive flag cannot make a zero-HP member eligible")
	var fresh := setup()
	suite.check(fresh.current_room_index == 0 and fresh.party_members.all(func(member: Member) -> bool: return member.is_alive and member.current_stress == 0 and member.skills_acquired == 0) and fresh.completed_battles.is_empty() and fresh.selected_rewards.is_empty() and fresh.run_diagnostics.is_empty(), "Independent Run construction starts with fresh party data and empty histories")


func is_plain_data(value: Variant) -> bool:
	if value is Dictionary:
		for key: Variant in value:
			if not is_plain_data(key) or not is_plain_data(value[key]):
				return false
		return true
	if value is Array:
		return value.all(func(item: Variant) -> bool: return is_plain_data(item))
	return typeof(value) in [TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING]

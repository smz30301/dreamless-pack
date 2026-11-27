extends Resource

const Generator = preload("res://run/recruit_build_generator.gd")
const Candidate = preload("res://run/recruit_candidate_data.gd")
const Seeds = preload("res://run/run_seed.gd")
const State = preload("res://run/run_state.gd")
const Helpers = preload("res://tests/stage12a_result_checks.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Traits = preload("res://traits/trait_catalog.gd")
const Synergy = preload("res://run/run_offer_synergy.gd")


func run(suite: Variant) -> void:
	var state := State.new(42)
	state.route_profile = preload("res://run/run_route_profile.gd").ROUTE_PROFILE_RECRUITMENT_V2
	state.party_members = Helpers.new().members()
	var generator := Generator.new()
	var counts := {"actual_seeds": 0, "actual_candidates": 0, "internal_builds": 0, "team_builds": 0, "trait_related_builds": 0, "templates": {}, "skills": {}, "traits": {}, "packages": {}, "selected_roles": {}}
	for value: int in 1000:
		var recruit_seed := Seeds.recruit_offer_seed(value, "L1_N0", 0)
		var plan := generator.generate(state, recruit_seed, "L1_N0", 0)
		var templates: Array = []
		var builds: Array = []
		suite.check(plan.error.is_empty() and plan.candidates.size() == 3, "Three complete candidates generated seed " + str(value))
		for row: Dictionary in plan.candidates:
			suite.check(Candidate.validate_data(row).is_empty(), "Pure formal NORMAL candidate with two distinct skills and one legal Trait " + row.candidate_id)
			templates.append(row.template_id)
			builds.append(row.active_skill_ids)
			_increment(counts.templates, row.template_id)
			for id: String in row.active_skill_ids: _increment(counts.skills, id)
			_increment(counts.traits, row.trait_id)
			var details: Dictionary = row.build_diagnostics
			_increment(counts.selected_roles, details.selected_role)
			if not details.internal_pairs.is_empty(): counts.internal_builds += 1
			if not details.cross_member_pairs.is_empty(): counts.team_builds += 1
			if not details.trait_pairs.is_empty(): counts.trait_related_builds += 1
			for package: int in details.shared_packages: _increment(counts.packages, str(package))
			for pair: Dictionary in details.cross_member_pairs:
				suite.check(pair.setup_member_id != pair.payoff_member_id and pair.setup_member_id not in ["", "*"] and pair.payoff_member_id not in ["", "*"] and not pair.tags.is_empty(), "Team relation requires an actual transferable mechanism and different concrete owners")
			counts.actual_candidates += 1
		var unique: Dictionary = {}
		for id: String in templates: unique[id] = true
		suite.check(unique.size() == 3 and builds[0] != builds[1] and builds[0] != builds[2] and builds[1] != builds[2], "Three unique Templates and distinct skill pairs seed " + str(value))
		suite.check(plan.candidates[0].build_diagnostics.selected_role == "INTERNAL" and plan.candidates[1].build_diagnostics.selected_role == "TEAM", "Formal pools satisfy both internal and real team preferences seed " + str(value))
		if value % 100 == 0:
			var replay := generator.generate(state, recruit_seed, "L1_N0", 0)
			suite.check(replay == plan, "Recruit plan replays exactly seed " + str(value))
			await suite.process_frame
		counts.actual_seeds += 1
	var no_relation := Generator.new([Skills.get_skill("brace"), Skills.get_skill("mend")], [Traits.get_trait("thick_fur")])
	var fallback := no_relation.generate(null, 73, "FALLBACK", 0)
	suite.check(fallback.error.is_empty() and fallback.candidates.all(func(row: Dictionary) -> bool: return row.build_diagnostics.selected_role in ["PACKAGE", "LEGAL_RANDOM", "EXPLORE"] and Candidate.validate_data(row).is_empty()), "A small legal pool terminates with package or random fallback without inventing direct synergy")
	var empty := Generator.new([], [])
	suite.check(not empty.generate(state, 42, "EMPTY", 0).error.is_empty(), "Insufficient legal content returns an explicit finite failure")
	var bad: Dictionary = generator.generate(state, 42, "INVALID", 0).candidates[0]
	bad.trait_id = "blood_scent"
	suite.check(not Candidate.validate_data(bad).is_empty(), "SPECIAL_FIXED Blood Scent cannot enter a NORMAL candidate")
	bad.trait_id = "thick_fur"
	bad.active_skill_ids = ["ground_slam_test", "brace"]
	suite.check(not Candidate.validate_data(bad).is_empty(), "TEST_ONLY skills cannot enter a recruit")
	seed(17021)
	var expected := [randi(), randi()]
	seed(17021)
	var first := randi()
	generator.generate(state, 42, "RNG", 0)
	suite.check([first, randi()] == expected, "Recruit generator does not consume global RNG")
	counts["internal_ratio"] = float(counts.internal_builds) / counts.actual_candidates
	counts["team_ratio"] = float(counts.team_builds) / counts.actual_candidates
	counts["natural_play_samples"] = 0
	suite.ecosystem_observations["recruitment_generation"] = counts


func _increment(counts: Dictionary, id: String) -> void:
	counts[id] = int(counts.get(id, 0)) + 1

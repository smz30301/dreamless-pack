extends "res://tests/stage14b_save_contract_checks.gd"

const Opportunities = preload("res://run/recruitment_opportunity_model.gd")
const Candidate = preload("res://run/recruit_candidate_data.gd")


func _run() -> void:
	var seeds: Dictionary = {}
	for iteration: int in 100:
		var state: RefCounted = Fixture.make_state(iteration)
		state.survival_rules_version = 3
		Opportunities.decorate(state, "PRESSURE-CAMPAIGN-%d" % iteration)
		var same_seed: RefCounted = Fixture.make_state(iteration)
		same_seed.survival_rules_version = 3
		Opportunities.decorate(same_seed, "ANOTHER-UNIQUE-CAMPAIGN-%d" % iteration)
		check(state.route_graph.validate().is_empty(), "Decorated V4 source graph preserves all original edges and reachability")
		var tested: Dictionary = {}
		for source: Dictionary in state.recruit_opportunities.values():
			if tested.has(source.source_type): continue
			seed(42)
			var expected: int = randi()
			seed(42)
			var plan: Dictionary = Opportunities.ensure_candidates(state, source)
			var same_source: Dictionary
			for other: Dictionary in same_seed.recruit_opportunities.values():
				if other.node_id == source.node_id and other.source_type == source.source_type: same_source = other; break
			var same_plan: Dictionary = Opportunities.ensure_candidates(same_seed, same_source)
			check(source.candidate_seed == same_source.candidate_seed, "Same Seed and local source domain ignore unique permanent Campaign token")
			var builds: Array = []; var other_builds: Array = []
			for candidate: Dictionary in plan.candidates: builds.append([candidate.template_id, candidate.active_skill_ids, candidate.trait_id])
			for candidate: Dictionary in same_plan.candidates: other_builds.append([candidate.template_id, candidate.active_skill_ids, candidate.trait_id])
			check(builds == other_builds, "Same Seed and Build preserve source template and loadout sequence across independent Runs")
			check(randi() == expected, "Recruitment source generation never consumes global RNG")
			check(plan == Opportunities.ensure_candidates(state, source), "Repeated source view returns exact fixed candidate cache")
			check(plan.seed == source.candidate_seed and plan.candidates.size() == (1 if source.source_type == "RESCUE" else 3), "Every source has deterministic domain and proper offer count")
			for candidate: Dictionary in plan.candidates: check(Candidate.validate_data(candidate).is_empty(), "Original generator produces only legal normal templates, skills and Trait")
			plan.candidates.clear()
			check(not source.candidate_cache.candidates.is_empty(), "UI data cannot mutate authoritative candidate cache")
			check(not seeds.has(source.candidate_seed), "Audited source and Campaign seeds are isolated")
			seeds[source.candidate_seed] = true
			tested[source.source_type] = true
		check(tested.size() == 3, "Every Campaign exposes reachable rescue, event and shop opportunities")
	check(seeds.size() == 300, "One hundred deterministic generation samples per source complete")
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "generations_per_source": 100, "source_types": ["RESCUE", "EVENT", "SHOP"], "natural_play_samples": 0}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(result, "\t")); file.close()
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)

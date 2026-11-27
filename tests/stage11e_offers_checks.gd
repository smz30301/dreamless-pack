extends Resource

const Catalog = preload("res://skills/skill_catalog.gd")
const Skill = preload("res://skills/skill_data.gd")
const Planner = preload("res://skills/skill_offer_planner.gd")
const BUILDS: Dictionary = {
	"empty": [],
	"guard": ["bodyguard", "shield_bash", "brace"],
	"hunt": ["mark_prey", "backstab", "hamstring"],
	"forced": ["battering_ram", "gravity_grip", "follow_through"],
	"mobility": ["pounce", "ghost_retreat", "ambush"],
	"mental": ["calm_rally", "fortifying_hymn", "shared_burden"],
	"control": ["binding_curse", "disrupting_howl", "pin_down"],
	"arcane": ["arcane_bolt", "chain_spark", "arcane_barrier"],
	"tempo": ["heavy_blow"],
}
var suite: Variant
var observations: Dictionary = {}


func run(test_suite: Variant) -> void:
	suite = test_suite
	var before: Dictionary = suite.definitions_snapshot_11e()
	await sampling()
	boundaries()
	global_random_purity()
	suite.check_resource_purity_11e(before, "All 4500 offers and boundary/replay queries preserve shared character/skill/Trait/map resources")
	suite.ecosystem_observations["offer_planner"] = observations


func definitions(ids: Array) -> Array:
	var result: Array = []
	for id: Variant in ids:
		var data: Skill = Catalog.SKILLS.get(String(id))
		if data != null and not result.has(data): result.append(data)
	result.sort_custom(func(a: Skill, b: Skill): return a.id < b.id)
	return result


func intersects(first: Array[int], second: Array[int]) -> bool:
	return first.any(func(value): return second.has(value))


func complement(candidate: Skill, build: Array) -> bool:
	return build.any(func(configured): return candidate.id != configured.id and (intersects(candidate.setup_tags, configured.payoff_tags) or intersects(configured.setup_tags, candidate.payoff_tags)))


func shared_packages(candidate: Skill, build: Array) -> Array[int]:
	var values: Array[int] = []
	for configured: Skill in build:
		for value: int in candidate.package_tags:
			if configured.package_tags.has(value) and not values.has(value): values.append(value)
	values.sort()
	return values


func introduced_tags(candidate: Skill, build: Array) -> Array[int]:
	var known: Array[int] = []
	for configured: Skill in build:
		for tags: Array[int] in [configured.setup_tags, configured.payoff_tags]:
			for value: int in tags:
				if not known.has(value): known.append(value)
	var values: Array[int] = []
	for tags: Array[int] in [candidate.setup_tags, candidate.payoff_tags]:
		for value: int in tags:
			if not known.has(value) and not values.has(value): values.append(value)
	values.sort()
	return values


func bridge(candidate: Skill, build: Array) -> bool:
	return not shared_packages(candidate, build).is_empty() and not introduced_tags(candidate, build).is_empty()


func matching_pairs(candidate: Skill, build: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for configured: Skill in build:
		for reverse: bool in [false, true]:
			var setup: Skill = candidate if reverse else configured
			var payoff: Skill = configured if reverse else candidate
			var tags: Array[int] = []
			for value: int in setup.setup_tags:
				if payoff.payoff_tags.has(value) and not tags.has(value): tags.append(value)
			tags.sort()
			if not tags.is_empty(): result.append({"setup_skill_id": setup.id, "payoff_skill_id": payoff.id, "tags": tags})
	return result


func valid_ids(ids: Array, current: Array) -> bool:
	var used: Dictionary = {}
	for id: Variant in ids:
		if not id is String or used.has(id) or current.has(id): return false
		var definition: Skill = Catalog.SKILLS.get(id)
		if not Catalog.is_equippable(definition): return false
		used[id] = true
	return true


func sampling() -> void:
	var pool: Array = Catalog.SKILLS.values()
	var reversed_pool: Array = pool.duplicate()
	reversed_pool.reverse()
	var samples: int = 0
	for build_name: String in BUILDS:
		var current: Array = BUILDS[build_name]
		var build: Array = definitions(current)
		var eligible: Array = pool.filter(func(data): return not current.has(data.id))
		var has_complement: bool = eligible.any(func(data): return complement(data, build))
		var reversed_current: Array = current.duplicate()
		reversed_current.reverse()
		var family_counts: Dictionary = {}
		var highest_frequency: int = 0
		for data: Skill in build:
			family_counts[data.skill_family] = int(family_counts.get(data.skill_family, 0)) + 1
			highest_frequency = maxi(highest_frequency, int(family_counts[data.skill_family]))
		var unique_offers: Dictionary = {}
		var row: Dictionary = {"seeds": 500, "simulations": 500, "build_skill_ids": current.duplicate(), "complement_available": 0, "complement_offered": 0, "bridge_available_after_slot_a": 0, "bridge_offered": 0, "wildcard_offered": 0, "wildcard_family_distribution": {}, "slot_roles": {}, "duplicate_count": 0, "illegal_scope_count": 0, "determinism_failures": 0, "deterministic_replay_count": 0, "empty_three_family_offers": 0, "expected_weighted_absent_family": 0.0, "expected_uniform_absent_family": 0.0}
		for seed_value: int in 500:
			var plan: Dictionary = Planner.plan(pool, current, seed_value)
			var replay: Dictionary = Planner.plan(pool, current, seed_value)
			var reordered: Dictionary = Planner.plan(reversed_pool, reversed_current, seed_value)
			var offered: Array = Planner.offer(pool, current, seed_value)
			suite.check(plan.ids.size() == 3 and plan.skill_ids == plan.ids and plan.slots.size() == 3 and not plan.insufficient_candidates and int(plan.legal_candidate_count) == eligible.size(), "Full legal pool always produces three complete offer slots: %s/%d" % [build_name, seed_value])
			suite.check(valid_ids(plan.ids, current), "Offer excludes equipped, duplicate, unregistered and non-NORMAL skills: %s/%d" % [build_name, seed_value])
			var deterministic: bool = plan == replay and plan == reordered and offered == plan.ids
			suite.check(deterministic, "Same seed and reversed pool/build replay exactly, offer IDs derive from plan: %s/%d" % [build_name, seed_value])
			if not deterministic: row.determinism_failures += 1
			else: row.deterministic_replay_count += 1
			unique_offers[",".join(plan.ids)] = true
			var seen_ids: Dictionary = {}
			for id: String in plan.ids:
				if seen_ids.has(id): row.duplicate_count += 1
				seen_ids[id] = true
				if not Catalog.is_equippable(Catalog.get_skill(id)): row.illegal_scope_count += 1
			var legal_complements: Array = eligible.filter(func(data): return complement(data, build))
			var legal_bridges: Array = eligible.filter(func(data): return bridge(data, build))
			suite.check(int(plan.complement_available_count) == legal_complements.size() and int(plan.bridge_available_count) == legal_bridges.size(), "Planner availability reflects actual independent metadata intersections: %s/%d" % [build_name, seed_value])
			if current.is_empty():
				var families: Dictionary = {}
				for id: String in plan.ids: families[Catalog.get_skill(id).skill_family] = true
				suite.check(families.size() == 3 and plan.slots.all(func(slot): return slot.requested_role == "DIVERSITY" and slot.selected_role == "DIVERSITY"), "Empty build opens three distinct families with sufficient family coverage: %d" % seed_value)
				if families.size() == 3: row.empty_three_family_offers += 1
			else:
				if has_complement:
					row.complement_available += 1
					var offered_complement: bool = plan.slots[0].selected_role == "COMPLEMENT" and complement(Catalog.get_skill(plan.ids[0]), build)
					if offered_complement: row.complement_offered += 1
					suite.check(offered_complement, "Available Complement is offered in Slot A in every seed: %s/%d" % [build_name, seed_value])
				var remaining: Array = eligible.filter(func(data): return data.id != plan.ids[0])
				var b_has_bridge: bool = remaining.any(func(data): return bridge(data, build))
				if b_has_bridge: row.bridge_available_after_slot_a += 1
				suite.check(plan.slots[1].selected_role == ("BRIDGE" if b_has_bridge else "DIVERSITY") and plan.slots[2].selected_role == "WILDCARD", "Slot B prefers remaining actual Bridge; Slot C stays weighted Wildcard: %s/%d" % [build_name, seed_value])
				var wildcard_pool: Array = eligible.filter(func(data): return data.id not in [plan.ids[0], plan.ids[1]])
				var absent_weight: int = 0
				var total_weight: int = 0
				var absent_count: int = 0
				for candidate: Skill in wildcard_pool:
					var weight: int = highest_frequency - int(family_counts.get(candidate.skill_family, 0)) + 1
					total_weight += weight
					if not family_counts.has(candidate.skill_family):
						absent_weight += weight
						absent_count += 1
				row.expected_weighted_absent_family += float(absent_weight) / total_weight
				row.expected_uniform_absent_family += float(absent_count) / wildcard_pool.size()
			for index: int in plan.slots.size():
				var slot: Dictionary = plan.slots[index]
				var data: Skill = Catalog.get_skill(slot.skill_id)
				suite.check(slot.slot == index and slot.skill_id == plan.ids[index] and slot.display_name == data.display_name and slot.family == data.skill_family and not String(slot.reason).is_empty(), "Slot explanation and definition refer to its actual offered Skill: %s/%d/%d" % [build_name, seed_value, index])
				suite.check(slot.shared_packages == shared_packages(data, build) and slot.introduced_tags == introduced_tags(data, build), "Slot reports actual shared packages and new tags: %s/%d/%d" % [build_name, seed_value, index])
				var pairs: Array[Dictionary] = matching_pairs(data, build)
				var tags: Array[int] = []
				for pair: Dictionary in pairs:
					for value: int in pair.tags:
						if not tags.has(value): tags.append(value)
				tags.sort()
				suite.check(slot.matching_pairs == pairs and slot.matching_tags == tags, "Every explanation names the actual directional setup/payoff pair and matching tags: %s/%d/%d" % [build_name, seed_value, index])
				row.slot_roles[slot.selected_role] = int(row.slot_roles.get(slot.selected_role, 0)) + 1
				if slot.selected_role == "BRIDGE":
					row.bridge_offered += 1
					suite.check(bridge(data, build), "Every Bridge shares Package and adds a real new mechanic tag: %s/%d" % [build_name, seed_value])
				if slot.selected_role == "WILDCARD":
					row.wildcard_offered += 1
					var family_name: String = Skill.SkillFamily.keys()[data.skill_family]
					row.wildcard_family_distribution[family_name] = int(row.wildcard_family_distribution.get(family_name, 0)) + 1
			samples += 1
			if seed_value % 100 == 0: await suite.process_frame
		if not current.is_empty():
			var existing_families: Dictionary = {}
			for data: Skill in build: existing_families[Skill.SkillFamily.keys()[data.skill_family]] = true
			var common_offered: int = 0
			var rare_offered: int = 0
			for family: String in row.wildcard_family_distribution:
				if existing_families.has(family): common_offered += int(row.wildcard_family_distribution[family])
				else: rare_offered += int(row.wildcard_family_distribution[family])
			row["wildcard_existing_family_count"] = common_offered
			row["wildcard_absent_family_count"] = rare_offered
			suite.check(row.wildcard_offered == 500 and row.wildcard_family_distribution.size() >= 4 and common_offered > 0 and rare_offered > 0, "Weighted Wildcard explores several families without hard-excluding current families: " + build_name)
			suite.check(absf(rare_offered - row.expected_weighted_absent_family) < absf(rare_offered - row.expected_uniform_absent_family), "Observed absent-family Wildcards follow approved frequency weighting more closely than uniform choice: " + build_name)
		row["unique_offer_count"] = unique_offers.size()
		row["wildcard_family_counts"] = row.wildcard_family_distribution.duplicate()
		suite.check(unique_offers.size() > 20 and row.deterministic_replay_count == 500 and row.duplicate_count == 0 and row.illegal_scope_count == 0, "Seed variation, exact replay, duplicate and scope observations are measured for all 500 primary samples: " + build_name)
		observations[build_name] = row
	suite.check(samples == 4500, "Exactly 500 primary samples for each of nine builds are recorded; determinism replays are not extra samples")
	observations["primary_samples"] = samples
	observations["seeds_per_build"] = 500
	observations["build_count"] = BUILDS.size()


func boundaries() -> void:
	var source: Skill = Catalog.get_skill("bodyguard")
	var other: Skill = Catalog.get_skill("cleave")
	var third: Skill = Catalog.get_skill("arcane_bolt")
	for size: int in [0, 1, 2]:
		var pool: Array = [source, other].slice(0, size)
		var plan: Dictionary = Planner.plan(pool, [], 17)
		suite.check(plan.ids.size() == size and plan.legal_candidate_count == size and plan.insufficient_candidates and valid_ids(plan.ids, []), "Sparse pool returns each available unique candidate without inventing a missing choice: " + str(size))
	var same_family: Array = [Catalog.get_skill("bodyguard"), Catalog.get_skill("brace"), Catalog.get_skill("interpose")]
	var single: Dictionary = Planner.plan(same_family, [], -1)
	suite.check(single.ids.size() == 3 and single == Planner.plan(same_family, [], -1) and valid_ids(single.ids, []), "Three same-family candidates still fill all three slots and seed -1 remains deterministic")
	var two_families: Array = [source, Catalog.get_skill("brace"), other]
	var two: Dictionary = Planner.plan(two_families, [], 23)
	suite.check(two.ids.size() == 3 and valid_ids(two.ids, []) and two.slots.map(func(slot): return slot.family).has(Skill.SkillFamily.MARTIAL), "Two-family pool uses available diversity and never drops a legal third candidate")
	var all_ids: Array = Catalog.SKILLS.keys()
	var exhausted: Dictionary = Planner.plan(Catalog.SKILLS.values(), all_ids, 2)
	suite.check(exhausted.ids.is_empty() and exhausted.legal_candidate_count == 0 and exhausted.insufficient_candidates, "All-equipped pool is genuinely exhausted with no duplicate filler")
	var cloned: Skill = source.duplicate(true)
	cloned.setup_tags.clear()
	cloned.payoff_tags.clear()
	cloned.package_tags.clear()
	cloned.skill_family = Skill.SkillFamily.UNIVERSAL
	var unknown := Skill.new()
	unknown.id = "unknown_offer_fixture"
	var fake_special: Skill = source.duplicate(true)
	fake_special.availability_scope = Skill.AvailabilityScope.SPECIAL_FIXED
	var fake_test: Skill = other.duplicate(true)
	fake_test.availability_scope = Skill.AvailabilityScope.TEST_ONLY
	var fake_sandbox: Skill = third.duplicate(true)
	fake_sandbox.sandbox_only = true
	var special := Skill.new()
	special.id = "fixture_special_offer_only"
	special.availability_scope = Skill.AvailabilityScope.SPECIAL_FIXED
	var dirty: Array = [null, Resource.new(), unknown, "unknown_offer_fixture", fake_special, fake_test, fake_sandbox, special, Catalog.TEST_SKILLS.values()[0], source, source.id, StringName(source.id), cloned, other, third]
	var dirty_plan: Dictionary = Planner.plan(dirty, [], 31)
	var canonical: Dictionary = Planner.plan([source, other, third], [], 31)
	suite.check(dirty_plan.ids == canonical.ids and dirty_plan.slots == canonical.slots and dirty_plan.legal_candidate_count == 3 and valid_ids(dirty_plan.ids, []), "Dirty pool rejects invalid/special/test/sandbox entries, deduplicates IDs and canonicalizes fake known metadata")
	suite.check(Planner.plan([fake_special, fake_test, fake_sandbox, unknown, null], [], 31).ids.is_empty(), "Invalid-only candidate pool does not silently refill itself from the global catalog")
	suite.check(Planner.plan([source.id, other.id, third.id], [], 31).ids == canonical.ids, "Formal ID candidates and formal resource candidates normalize to the same deterministic result")
	var no_complement: Dictionary = Planner.plan([Catalog.get_skill("ghost_retreat"), other, third], ["arcane_barrier"], 12)
	suite.check(no_complement.complement_available_count == 0 and no_complement.slots[0].selected_role == "BRIDGE" and bridge(Catalog.get_skill(no_complement.ids[0]), definitions(["arcane_barrier"])), "Slot A explicitly falls back from absent Complement to a real Package bridge")
	var no_bridge: Dictionary = Planner.plan([Catalog.get_skill("heavy_blow"), other, third], ["bodyguard"], 12)
	suite.check(no_bridge.complement_available_count == 0 and no_bridge.bridge_available_count == 0 and no_bridge.slots[0].selected_role == "DIVERSITY" and no_bridge.ids.size() == 3, "Slot A falls back through absent Complement/Bridge into Diversity while still filling all slots")
	suite.check(Planner.plan(Catalog.SKILLS.values(), ["mark_prey", "mark_prey", "unknown", null], 5).ids == Planner.plan(Catalog.SKILLS.values(), ["mark_prey"], 5).ids, "Duplicate/unknown/null Build entries never alter selection or reserve false candidates")
	var isolated_ids: Array = []
	var isolated: Dictionary = Planner.plan(Catalog.SKILLS.values(), isolated_ids, 7)
	isolated.ids.clear()
	if not isolated.slots.is_empty(): isolated.slots[0].reason = "fixture changed only returned data"
	suite.check(Planner.plan(Catalog.SKILLS.values(), isolated_ids, 7).ids.size() == 3 and isolated_ids.is_empty(), "Caller mutation of returned plan cannot poison future plans or mutate its Build input")
	observations["boundaries"] = {"sparse_sizes": [0, 1, 2], "same_family_size": single.ids.size(), "two_family_size": two.ids.size(), "dirty_rejected_counts": dirty_plan.rejected_counts.duplicate(true), "seed_minus_one_deterministic": true, "input_order_deterministic": true}


func global_random_purity() -> void:
	for seed_value: int in [0, 42, -1]:
		seed(28731)
		var expected_first: int = randi()
		var expected_second: int = randi()
		seed(28731)
		var actual_first: int = randi()
		Planner.plan(Catalog.SKILLS.values(), BUILDS.guard, seed_value)
		Planner.offer(Catalog.SKILLS.values(), BUILDS.hunt, seed_value)
		var actual_second: int = randi()
		suite.check(actual_first == expected_first and actual_second == expected_second, "Planner uses local seeded randomness and leaves global RNG sequence untouched: " + str(seed_value))

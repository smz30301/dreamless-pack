extends "res://tests/stage14b_save_contract_checks.gd"

const DogRecord = preload("res://meta/persistent_dog_record.gd")
const Member = preload("res://run/run_party_member_state.gd")
const State = preload("res://run/run_state.gd")
const Preset = preload("res://meta/build_preset_data.gd")
const Content = preload("res://meta/meta_content_catalog.gd")
const Generator = preload("res://run/recruit_build_generator.gd")
const Candidate = preload("res://run/recruit_candidate_data.gd")
const Recruitment = preload("res://run/run_recruitment_model.gd")
const Opportunities = preload("res://run/recruitment_opportunity_model.gd")
const Migration = preload("res://run/run_save_migration.gd")


static func make_individual_state(seed_value: int = 4242) -> State:
	var state := State.new(seed_value, "INDIVIDUAL_FIXTURE", 0, 3)
	state.individual_run_token = "TEST-CAMPAIGN"
	var dogs: Dictionary = {}
	for index: int in 2:
		var id := "DOG_RUN_TEST_%d" % index
		dogs[id] = DogRecord.create("DOG_A", id, 500 + index)
	var access := {"skills": Content.ids("skills"), "traits": Content.ids("traits"), "cards": Content.ids("cards"), "characters": ["DOG_A"], "individual_dogs": dogs}
	access["build"] = Preset.defaults(access.characters, access.skills, dogs, true)
	state.party_members.assign(Preset.members(access.build, dogs))
	assert(state.set_content_snapshot(access))
	assert(state.initialize_route_graph().is_empty())
	assert(state.transition_to(State.RunPhase.READY) and state.transition_to(State.RunPhase.ROUTE_SELECTION))
	return state


func _run() -> void:
	var state := make_individual_state()
	check(state.party_members[0].template_id == state.party_members[1].template_id and state.party_members[0].persistent_dog_id != state.party_members[1].persistent_dog_id, "Same breed keeps distinct permanent and Run identities")
	check(state.validate_setup().is_empty(), "Kennel individual start validates")
	var snapshot := make_snapshot(state)
	var error := Validator.validate(snapshot)
	check(error.is_empty(), "Individual pure-value snapshot validates: " + error)
	var codec := Codec.new()
	var roundtrip: Dictionary = codec.decode(JSON.parse_string(JSON.stringify(codec.encode(snapshot))))
	check(codec.error_message.is_empty() and roundtrip == snapshot and Snapshot.capture_run(Snapshot.restore_run_unchecked(roundtrip.run)) == snapshot.run, "Identity, fixed stats and reveal state survive exact JSON restore")
	var bad := snapshot.duplicate(true)
	bad.run.members[1].persistent_dog_id = bad.run.members[0].persistent_dog_id
	bad.run.members[1].persistent_dog_snapshot = bad.run.members[0].persistent_dog_snapshot.duplicate(true)
	bad.run.members[1].stats_snapshot = bad.run.members[0].stats_snapshot.duplicate(true)
	bad.run.members[1].display_name = bad.run.members[0].display_name
	check(not Validator.validate(bad).is_empty(), "Duplicate permanent individual rejected even with distinct Run IDs")
	bad = snapshot.duplicate(true); bad.run.members[0].stats_snapshot.max_hp += 1
	check(not Validator.validate(bad).is_empty(), "Run cannot reroll or mutate a fixed permanent stat")
	bad = snapshot.duplicate(true); bad.run.members[0].persistent_dog_snapshot["unexpected"] = true
	check(not Validator.validate(bad).is_empty(), "Unknown permanent fields rejected")
	var generator := Generator.new(null, null, state.skill_pool_snapshot(), state.trait_pool_snapshot())
	var plan := generator.generate(state, 9182, "TEST-CAMPAIGN:NODE:EVENT", 0)
	check(plan == generator.generate(state, 9182, "TEST-CAMPAIGN:NODE:EVENT", 0) and plan.candidates.size() == 3, "Candidate identity, names, stats, Build, seeds and Trait freeze deterministically")
	var ids: Dictionary = {}
	for row: Dictionary in plan.candidates:
		check(Candidate.validate_data(row).is_empty() and not ids.has(row.persistent_dog.persistent_dog_id), "Generated candidate is a legal unique permanent individual")
		ids[row.persistent_dog.persistent_dog_id] = true
		var skills: Array[String] = []; skills.assign(row.active_skill_ids)
		var member := Member.create_from_persistent("RECRUIT_TEST", row.persistent_dog, skills, row.trait_id)
		check(member != null and member.stats_snapshot == row.stats_snapshot and member.persistent_dog_id == row.persistent_dog.persistent_dog_id, "Candidate acceptance preserves all fixed individual attributes")
	state.individual_run_token = "TEST-CAMPAIGN-SECOND"
	var second := generator.generate(state, 9182, "TEST-CAMPAIGN:NODE:EVENT", 0)
	check(second.candidates[0].persistent_dog.persistent_dog_id != plan.candidates[0].persistent_dog.persistent_dog_id, "Different Runs with same gameplay seed cannot collide permanent candidate identity")
	state.individual_run_token = "TEST-CAMPAIGN"
	seed(9812); var expected := randi(); seed(9812)
	generator.generate(state, 9182, "TEST-CAMPAIGN:NODE:EVENT", 0)
	check(randi() == expected, "Individual candidate generation leaves global RNG unchanged")
	var legacy := make_snapshot(Fixture.make_state(4242))
	legacy.run_save_version = 4
	legacy.run.state.erase("damage_profile")
	legacy.run.state.erase("individual_run_token")
	for member: Dictionary in legacy.run.members: member.erase("persistent_dog_snapshot")
	var original_stats: Dictionary = legacy.run.members[0].stats_snapshot.duplicate(true)
	var upgraded := Migration.upgrade(legacy)
	error = Validator.validate(upgraded)
	check(error.is_empty() and upgraded.run_save_version == Snapshot.RUN_SAVE_VERSION, "Old V4 Run upgrades to valid individual save: " + error)
	check(upgraded.run.members[0].stats_snapshot == original_stats and upgraded.run.members[0].persistent_dog_snapshot.generation_version == 0, "Legacy stats retained without new-budget reroll")
	check(upgraded == Migration.upgrade(legacy) and upgraded == Migration.upgrade(upgraded), "Legacy migration identity is deterministic and idempotent")
	var duplicate_breed := legacy.duplicate(true)
	duplicate_breed.run.members[1].template_id = duplicate_breed.run.members[0].template_id
	duplicate_breed.run.members[1].stats_snapshot = duplicate_breed.run.members[0].stats_snapshot.duplicate(true)
	duplicate_breed.run.members[1].display_name = duplicate_breed.run.members[0].display_name
	var migrated_duplicates := Migration.upgrade(duplicate_breed)
	check(migrated_duplicates.run.members[0].persistent_dog_id != migrated_duplicates.run.members[1].persistent_dog_id, "Old same-breed Run members migrate to separate permanent identities")
	_recruitment_checks()
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "scope": "NORMAL_INDIVIDUAL_RUN_AND_MIGRATION"}
	if not report_path.is_empty():
		var file := FileAccess.open(report_path, FileAccess.WRITE)
		if file != null: file.store_string(JSON.stringify(result, "\t")); file.close()
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)


func _recruitment_checks() -> void:
	var state := make_individual_state(4545)
	state.survival_rules_version = 3
	Opportunities.decorate(state, state.individual_run_token)
	state.supply.food = 10
	state.supply.currency = 20
	var model := _recruitment_source(state, "EVENT")
	check(model != null and model.begin_node(), "Event source creates the actual recruitment model")
	if model == null: return
	var original := model.get_offer()
	var dog: Dictionary = original.candidates[0].persistent_dog
	check(state.party_members.size() == 2 and not state.content_snapshot().individual_dogs.has(dog.persistent_dog_id), "Viewing candidate does not acquire ownership or mutate initial kennel snapshot")
	check(model.choose_candidate(original.candidates[0].candidate_id) and model.cancel() and state.supply.food == 10 and state.party_members.size() == 2 and original == model.get_offer(), "Candidate cancellation preserves money, identity and frozen cache")
	check(model.choose_candidate(original.candidates[0].candidate_id) and model.confirm(), "Event candidate commits into actual Run member")
	check(state.party_members.size() == 3 and state.supply.food == 8 and state.party_members.back().persistent_dog_id == dog.persistent_dog_id and state.party_members.back().stats_snapshot == dog.base_stats, "Successful recruitment charges once and retains original permanent identity/stats")
	check(not model.confirm() and state.party_members.size() == 3 and state.supply.food == 8, "Repeated confirm cannot duplicate permanent individual or charge again")
	var extra := DogRecord.create("DOG_B", "DOG_REPLACEMENT_EXISTING", 719)
	state.party_members.append(Member.create_from_persistent(state.allocate_member_id(), extra, ["mark_prey", "rescue_step"]))
	model = _recruitment_source(state, "SHOP")
	check(model != null and model.begin_node(), "Shop source opens existing full-party replacement flow")
	if model == null: return
	var candidate: Dictionary = model.get_offer().candidates[0]
	var dismissed: Member = state.party_members[0]
	check(model.choose_candidate(candidate.candidate_id) and model.choose_dismissed_member(dismissed.run_member_id), "Replacement selects specific Run member and permanent identity")
	check(dismissed.is_active and state.supply.currency == 20 and model.cancel() and dismissed.is_active and state.supply.currency == 20, "Cancelled replacement never dismisses old dog or spends money")
	check(model.choose_candidate(candidate.candidate_id) and model.choose_dismissed_member(dismissed.run_member_id) and model.confirm(), "Confirmed full-party replacement is a single model transaction")
	check(not dismissed.is_active and dismissed.departure_reason == "DISMISSED" and state.living_members().size() == 4 and state.supply.currency == 15, "Confirmed replacement preserves dismissed identity and exactly four active dogs")
	check(state.recruitment_history.back().dismissed_member.persistent_dog_id == dismissed.persistent_dog_id and state.party_members.back().persistent_dog_id == candidate.persistent_dog.persistent_dog_id, "Permanent missing conversion receives original dismissed ID while recruit retains candidate ID")
	check(not model.confirm() and state.supply.currency == 15, "Replacement replay cannot create duplicate dog, missing event or payment")


func _recruitment_source(state: State, kind: String) -> Recruitment:
	for source: Dictionary in state.recruit_opportunities.values():
		if source.source_type != kind: continue
		state.active_recruitment_source = source.source_id
		state.run_phase = State.RunPhase.RECRUITMENT
		state.route_graph.current_node_id = source.node_id
		return Recruitment.new(state)
	return null

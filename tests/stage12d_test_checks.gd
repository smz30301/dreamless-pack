extends "res://tests/stage12a_test_checks.gd"

const State12D = preload("res://run/run_state.gd")
const Member12D = preload("res://run/run_party_member_state.gd")
const Helpers12D = preload("res://tests/stage12a_result_checks.gd")
const Plain12D = preload("res://run/battle_result_data.gd")


func _run() -> void:
	requested_part = "members"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--part="): requested_part = argument.trim_prefix("--part=")
	check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir)) == OK, "Stage12D evidence directory available")
	root.size = Vector2i(1280, 800)
	var before := definitions_snapshot_12a()
	var parts: Array[String] = [requested_part]
	if requested_part == "all": parts.assign(["members", "route", "build", "recruit", "ui", "battle", "lifecycle"])
	for part: String in parts:
		if part == "members": member_checks_12d()
		else:
			var path := "res://tests/stage12d_%s_checks.gd" % part
			var helper_script: GDScript = load(path) if ResourceLoader.exists(path) else null
			if helper_script != null and helper_script.can_instantiate(): await helper_script.new().call("run", self)
			else: check(false, "Stage12D required part missing or invalid: " + part)
	check(definitions_snapshot_12a() == before, "Stage12D preserves every shared gameplay definition")
	if is_instance_valid(run_screen):
		run_screen.shutdown()
		run_screen.free()
	if is_instance_valid(sandbox): sandbox.free()
	elif is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	await process_frame
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Stage12D cleanup leaves zero orphan nodes")
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	write_json_11bc("checks-" + mode + ".json", {"part": requested_part, "completed_parts": parts, "checks": results.size(), "failures": failures, "passed": failures == 0, "results": results})
	write_json_11bc("observations-" + mode + ".json", ecosystem_observations)
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)


func member_checks_12d() -> void:
	var state := State12D.new(42)
	state.route_profile = preload("res://run/run_route_profile.gd").ROUTE_PROFILE_RECRUITMENT_V2
	state.party_members = Helpers12D.new().members("DOG_A", "DOG_A")
	check(state.validate_setup().is_empty() and state.party_members.size() == 2, "Initial party remains exactly two formal NORMAL members, same Template allowed")
	var original := state.party_members[0].export_data()
	for count: int in range(2, 4):
		var id := state.allocate_member_id()
		var member := Member12D.create_for_setup(id, "DOG_A", ["mark_prey", "backstab"], "opportunist")
		member.source = "RECRUIT"
		state.party_members.append(member)
		check(state.active_party_member_ids.size() == count + 1 and state.active_party_member_ids.count(id) == 1, "Unique member identity at living capacity " + str(count + 1))
	check(not state.has_recruit_capacity() and state.party_members[0].export_data() == original, "Four living members fill capacity without mutating the first member")
	state.party_members[1].current_hp = 0
	state.party_members[1].is_alive = false
	check(state.has_recruit_capacity() and state.living_members().size() == 3 and state.party_member_history.size() == 4, "Dead history stays while a living slot becomes available")
	var replacement := Member12D.create_for_setup(state.allocate_member_id(), "DOG_A", ["bodyguard", "rescue_step"], "thick_fur")
	state.party_members.append(replacement)
	check(state.party_members.size() == 5 and state.active_party_member_ids.size() == 4 and replacement.run_member_id == "RUN_DOG_5", "Replacement gets a new ID and four living members coexist with five historical members")
	var ids := state.active_party_member_ids
	ids.clear()
	var history := state.party_member_history
	history[0].active_skill_ids.clear()
	var exported := state.export_data()
	exported.party_members[0].stats_snapshot.max_hp = 999
	check(state.active_party_member_ids.size() == 4 and state.party_members[0].export_data() == original and Plain12D.is_plain(state.export_data()), "History, active IDs and pure export are detached from live member state")
	check(replacement.current_stress == 0 and replacement.current_hp == replacement.stats_snapshot.max_hp and replacement.active_skill_ids.size() == 3 and replacement.active_skill_ids[2].is_empty(), "New members start at full formal HP, zero stress and empty third slot")

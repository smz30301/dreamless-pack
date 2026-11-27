extends "res://tests/stage13b01_test_checks.gd"

const KennelState02 = preload("res://meta/kennel_state.gd")
const Ownership02 = preload("res://meta/character_ownership_manager.gd")
const History02 = preload("res://meta/kennel_history.gd")
const Scene02 = preload("res://scenes/kennel_run_test.tscn")
const Normal02 = preload("res://characters/normal_character_catalog.gd")
const Member02 = preload("res://run/run_party_member_state.gd")
var completed02: Array[String] = []
var observations02: Dictionary = {}


func _run() -> void:
	mode13b = "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir)) == OK, "Kennel evidence directory exists")
	sandbox_path = ProjectSettings.globalize_path(report_dir) + "isolated-" + mode13b + "-" + MetaService.new_run_token() + "/"
	check(DirAccess.make_dir_recursive_absolute(sandbox_path) == OK, "Kennel tests never touch the real user profile")
	root.size = Vector2i(1280, 800)
	var before: Dictionary = definitions_snapshot_12a()
	data02()
	completed02.append("data")
	ownership02()
	completed02.append("ownership")
	history02()
	completed02.append("history")
	await ui02()
	completed02.append("ui")
	await actual_run02()
	await terminal02("RETREATED")
	await terminal02("DEFEAT")
	await terminal02("ABANDONED")
	completed02.append("flow")
	check(definitions_snapshot_12a() == before, "Kennel does not mutate any formal character, combat, skill, card, trait or route resource")
	if is_instance_valid(run_screen):
		run_screen.shutdown()
		run_screen.free()
	await frames13b()
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Kennel cleanup has zero orphan nodes")
	write_json_11bc("checks-" + mode13b + ".json", {"passed": failures == 0, "part": "all", "checks": results.size(), "failures": failures, "completed_parts": completed02, "results": results})
	write_json_11bc("observations-" + mode13b + ".json", observations02)
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)


func data02() -> void:
	var state := MetaState.new()
	check(state.data.meta_version == 1 and state.data.kennel_data.kennel_version == 1 and not state.data.kennel_data.initialized, "Additive kennel schema keeps Meta version one and defers ownership until kennel initialization")
	check(state.import_data({"meta_version": 1, "kennel_data": {"members": []}, "currency": {"research_points": 17}}), "Original Stage13B01 placeholder save loads with new kennel defaults")
	check(state.data.currency.research_points == 17 and state.data.kennel_data.owned_characters.is_empty(), "Compatibility keeps balance and does not silently invent a Run member")
	var extension: Dictionary = state.export_data()
	extension.kennel_data["future_extension"] = {"note": "中文", "scale": 1.5}
	check(state.import_data(extension) and state.data.kennel_data.future_extension == extension.kennel_data.future_extension, "Unknown kennel JSON fields survive")
	for change: Dictionary in [{"owned_characters": "bad"}, {"owned_characters": ["DOG_A", "DOG_A"]}, {"owned_characters": ["DOG_A"]}, {"character_history": {"DOG_A": {"runs": -1}}}, {"character_history": {"DOG_A": {"damage_taken": 1.5}}}, {"processed_runs": {"x": {}}}, {"processed_recruitments": {"x": []}}, {"unlocked_characters": [2]}]:
		var invalid: Dictionary = MetaState.defaults()
		invalid.kennel_data.merge(change, true)
		check(not MetaState.new().import_data(invalid), "Malformed kennel field is rejected: " + str(change.keys()))
	var minimal: Dictionary = MetaState.defaults()
	minimal.kennel_data.character_history["DOG_A"] = {"runs": 2}
	check(state.import_data(minimal) and state.data.kennel_data.character_history.DOG_A.battles == 0, "Missing supported history counters receive zero defaults")
	var future: Dictionary = MetaState.defaults()
	future.kennel_data.kennel_version = 99
	var path: String = sandbox_path + "future-kennel.json"
	var bytes: String = JSON.stringify(future)
	write_text13b(path, bytes)
	var store := MetaStore.new(path)
	check(not store.load_state() and store.read_only and not store.save_data(MetaState.defaults()) and FileAccess.get_file_as_string(path) == bytes, "Unknown future kennel version is read-only and never overwritten")
	check(Normal02.CHARACTERS.size() == 16 and Normal02.validate_all().is_empty(), "Only the existing sixteen NORMAL templates are used")
	var object_data: Dictionary = KennelState02.defaults()
	object_data["invalid_extension"] = RefCounted.new()
	check(not KennelState02.new().import_data(object_data), "Standalone KennelState rejects object references even in unknown extension fields")
	observations02["meta_version"] = 1
	observations02["kennel_version"] = 1


func ownership02() -> void:
	var store := MetaStore.new(sandbox_path + "ownership.json")
	var manager := Ownership02.new(store)
	check(manager.open() and manager.available_characters() == ["DOG_A", "DOG_B"], "First kennel entry owns exactly the existing basic A/B templates")
	var initialized: Dictionary = store.state.export_data()
	check(manager.open() and store.state.export_data() == initialized, "Repeated entry does not reinitialize or write another revision")
	check(manager.add_character("HUSKY") and manager.owns("HUSKY") and manager.history("HUSKY") == KennelState02.empty_history(), "Adding an existing normal template creates ownership and empty history")
	var added: Dictionary = store.state.export_data()
	check(manager.add_character("HUSKY") and store.state.export_data() == added, "Repeated addition is idempotent")
	check(not manager.add_character("UNKNOWN") and not manager.add_character("SPECIAL_TEST"), "Unknown and special templates cannot enter the normal kennel")
	check(manager.remove_character("DOG_A") and not manager.owns("DOG_A") and manager.history("DOG_A") == KennelState02.empty_history(), "Removing ownership retains the character archive")
	var restarted := Ownership02.new(MetaStore.new(store.save_path))
	check(restarted.open() and not restarted.owns("DOG_A") and restarted.owns("HUSKY"), "Reopening keeps removals and does not re-add starter templates")
	var detached: Dictionary = manager.state_data()
	detached.owned_characters.clear()
	detached.character_history.DOG_B.runs = 999
	check(manager.owns("DOG_B") and manager.history("DOG_B").runs == 0, "Owned arrays and archive snapshots are detached")
	check(manager.remove_character("DOG_B") and manager.remove_character("HUSKY") and manager.available_characters().is_empty(), "Ownership API supports an empty kennel without manufacturing a fallback character")
	check(manager.add_character("DOG_A") and manager.add_character("DOG_B"), "Explicit additions can restore normal templates")
	check(store.state.data.currency.research_points == 0 and store.state.data.unlocked_content == initialized.unlocked_content and manager.state_data().unlocked_characters.is_empty(), "Ownership never spends Research Point or implements unlock gameplay")
	var legacy: Dictionary = MetaState.defaults()
	legacy.kennel_data = {"members": []}
	legacy.currency.research_points = 17
	legacy.settings["note"] = "旧档保留"
	write_text13b(sandbox_path + "legacy.json", JSON.stringify(legacy))
	var service := MetaService.new(sandbox_path + "legacy.json")
	check(service.open() and service.stage_reward("legacy-award", sample13b()), "Original reward service accepts a supported old save")
	var pending: Dictionary = service.reward("legacy-award")
	var compatible := Ownership02.new(service.store)
	check(compatible.open() and service.reward("legacy-award") == pending and service.research_points() == 17, "Kennel initialization preserves pending rewards, existing balance and settings")
	check(service.claim("legacy-award") and service.research_points() == 52 and compatible.owns("DOG_A") and service.state_data().settings.note == "旧档保留", "Original reward claim preserves kennel ownership in the same Meta Save")
	observations02["initial_owned"] = ["DOG_A", "DOG_B"]


func fixture02() -> Dictionary:
	return {"run_id": "RUN_42", "run_seed": 42, "run_outcome": "VICTORY", "debug_assisted": true,
		"party_members": [
			{"run_member_id": "one", "template_id": "DOG_A", "is_alive": true},
			{"run_member_id": "two", "template_id": "DOG_B", "is_alive": true, "departure_reason": "DISMISSED"},
			{"run_member_id": "three", "template_id": "DOG_A", "is_alive": false},
			{"run_member_id": "four", "template_id": "HUSKY", "is_alive": true}],
		"run_diagnostics": {"member_metrics": {
			"one": {"battles_participated": 3, "damage_dealt": 150, "damage_taken": 30, "healing_done": 10},
			"two": {"battles_participated": 1, "damage_dealt": 7, "damage_taken": 2, "healing_done": 3},
			"three": {"battles_participated": 2, "damage_dealt": 50, "damage_taken": 10, "healing_done": 0},
			"four": {}}},
		"completed_battles": [{"result_type": "VICTORY", "party_states": [{"run_member_id": "one"}, {"run_member_id": "two"}, {"run_member_id": "three"}]},
			{"result_type": "VICTORY", "party_states": [{"run_member_id": "one"}]}],
		"recruit_offer_history": [{"plan": {"candidates": [{"template_id": "HUSKY"}, {"template_id": "CORGI"}]}}],
		"recruitment_history": [{"type": "RECRUIT", "node_id": "node-recruit", "run_member_id": "four", "candidate": {"template_id": "HUSKY"}}]}


func history02() -> void:
	var snapshot: Dictionary = fixture02()
	var untouched: Dictionary = snapshot.duplicate(true)
	var increments: Dictionary = History02.calculate(snapshot)
	check(increments.DOG_A == {"runs": 1, "battles": 5, "damage_dealt": 200, "damage_taken": 40, "healing_done": 10, "victories": 3, "deaths": 1, "dismissed": 0}, "Same-template members sum actual participation and metrics but count a single Run")
	check(increments.DOG_B.dismissed == 1 and increments.DOG_B.victories == 1 and increments.HUSKY.runs == 1 and increments.HUSKY.battles == 0, "Dismissed and late-recruited members remain in the template archive")
	check(snapshot == untouched, "History calculation cannot mutate the Run snapshot")
	var unfinished: Dictionary = snapshot.duplicate(true)
	unfinished.run_outcome = "IN_PROGRESS"
	check(History02.calculate(unfinished).is_empty() and History02.calculate({"run_outcome": "VICTORY"}).is_empty(), "Ongoing and malformed Runs cannot update history")
	var manager := Ownership02.new(MetaStore.new(sandbox_path + "history.json"))
	manager.open()
	check(manager.sync_recruitments("fixture-run", snapshot) and manager.owns("HUSKY") and not manager.owns("CORGI") and manager.state_data().discovered_characters.has("CORGI"), "Only confirmed recruits gain ownership; unselected offered templates are discovered")
	check(manager.history("DOG_A").runs == 0, "In-progress recruit synchronization does not settle Run history")
	var before: Dictionary = manager.store.state.export_data()
	check(DirAccess.make_dir_absolute(manager.store.save_path + ".tmp") == OK, "Save-failure fixture blocks only this isolated temporary target")
	check(not manager.commit_run("fixture-run", snapshot) and manager.store.state.export_data() == before and not manager.error_message.is_empty(), "Failed save commits neither history increments nor processed receipt")
	check(DirAccess.remove_absolute(manager.store.save_path + ".tmp") == OK, "Only the empty temporary test directory is released")
	check(manager.commit_run("fixture-run", snapshot) and manager.history("DOG_A") == increments.DOG_A, "Retry atomically saves character history and its one-shot receipt")
	var saved: Dictionary = manager.store.state.export_data()
	for index: int in 100:
		check(manager.commit_run("fixture-run", snapshot) and manager.store.state.export_data() == saved, "Repeated Summary history submission stays unchanged %d" % index)
	check(manager.state_data().processed_runs["fixture-run"].debug_assisted, "History receipt records actual debug assistance")
	var restart := Ownership02.new(MetaStore.new(manager.store.save_path))
	check(restart.open() and restart.state_data() == manager.state_data(), "New store reloads ownership, discovery, history and deduplication exactly")
	var fixture_path: String = sandbox_path + "history-fixture.json"
	write_text13b(fixture_path, JSON.stringify(snapshot))
	probe02(manager.store.save_path, fixture_path, "fixture-run", 1, "duplicate", "duplicate-restart")
	probe02(manager.store.save_path, fixture_path, "same-seed-new-token", 2, "new", "new-run-restart")
	probe02(manager.store.save_path, fixture_path, "same-seed-new-token", 2, "duplicate", "second-restart")
	manager.open()
	check(manager.remove_character("HUSKY") and manager.sync_recruitments("fixture-run", snapshot) and not manager.owns("HUSKY"), "Replaying an already synced recruit cannot undo a later ownership removal")
	for index: int in 100:
		var candidate: Dictionary = manager.store.state.export_data()
		candidate.kennel_data.character_history.DOG_A.damage_dealt = index
		check(manager.store.save_data(candidate), "Kennel save stress writes snapshot %d" % index)
		var loaded := MetaStore.new(manager.store.save_path)
		check(loaded.load_state() and loaded.state.export_data() == candidate, "Kennel save stress reloads exactly %d" % index)
	observations02["controlled_history_fixture"] = increments
	observations02["duplicate_history_submissions"] = 100
	observations02["kennel_save_load_cycles"] = 100
	observations02["independent_restart_probes"] = 3
	completed02.append("restart")


func probe02(path: String, snapshot: String, token: String, expected: int, mode: String, name: String) -> void:
	var output_path: String = sandbox_path + name + ".json"
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", sandbox_path + name + ".log", "--script", "res://tests/stage13b02_restart_probe.gd", "--", "--save-path=" + path, "--snapshot=" + snapshot, "--token=" + token, "--expected-runs=" + str(expected), "--mode=" + mode, "--output=" + output_path])
	var output: Array = []
	var code: int = OS.execute(OS.get_executable_path(), args, output, true)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(output_path)) if FileAccess.file_exists(output_path) else null
	check(code == 0 and data is Dictionary and data.get("passed", false), "Independent Godot process verifies kennel persistence: " + name)


func create02(name: String, path: String = "") -> void:
	if is_instance_valid(run_screen):
		run_screen.shutdown()
		run_screen.free()
	run_screen = Scene02.instantiate()
	run_screen.meta_save_path = sandbox_path + name + ".json" if path.is_empty() else path
	root.add_child(run_screen)
	current_scene = run_screen
	await frames13b()


func ui02() -> void:
	await create02("ui")
	var screen: Variant = run_screen
	for viewport: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		root.size = viewport
		await frames13b()
		await click13b(screen.kennel_button)
		check(screen.kennel_ui.visible and screen.kennel_ui.character_list.item_count == 16, "Real kennel entry displays every existing normal template")
		var ui: Variant = screen.kennel_ui
		ui.character_list.grab_focus()
		await key02(KEY_HOME)
		check(ui.selected_id == "DOG_A", "Home navigation exposes the first owned template before the mouse interaction")
		var bounds: Rect2 = root.get_visible_rect()
		check(bounds.encloses(ui.character_list.get_global_rect()) and bounds.encloses(ui.details.get_global_rect()) and bounds.encloses(ui.back_button.get_global_rect()), "Kennel list, detail and Back fit supported viewport " + str(viewport))
		check(ui.details.text.contains("最大生命") and ui.details.text.contains("冷静值") and ui.details.text.contains("行动点") and ui.details.text.contains("累计 Run"), "All current base attributes and history are visible")
		check(not ui.details.text.contains("坦克") and not ui.details.text.contains("刺客") and not ui.details.text.contains("职业") and not ui.details.text.contains("技能槽"), "Kennel detail introduces no classes or skill management")
		await capture("13b02-kennel-owned-%dx%d" % [viewport.x, viewport.y])
		await click_at(ui.character_list.global_position + ui.character_list.get_item_rect(1).get_center())
		check(ui.selected_id == "DOG_B", "Actual list click selects another owned character")
		ui.character_list.grab_focus()
		await key02(KEY_END)
		await frames13b()
		check(ui.selected_id == "DOBERMAN" and ui.details.text.contains("未拥有") and ui.details.text.contains("未来研究解锁"), "Keyboard navigation reaches an unowned template and explains its locked status")
		await capture("13b02-kennel-locked-%dx%d" % [viewport.x, viewport.y])
		await key02(KEY_ESCAPE)
		check(not ui.visible and screen.setup_ui.visible, "Escape returns to the original setup without starting a Run")
		await click13b(screen.kennel_button)
		await click13b(ui.back_button)
		check(not ui.visible and screen.setup_ui.visible and screen.meta_run_token.is_empty(), "Real Back button preserves setup and Run identity")
		observations02["viewport-%dx%d" % [viewport.x, viewport.y]] = {"list": true, "all_attributes": true, "buttons": true, "no_overflow": true, "back": true}
	root.size = Vector2i(1280, 800)
	check(screen.setup_ui.template_selectors[0].item_count == 2 and screen.setup_ui.template_selectors[1].item_count == 2, "Initial Run candidates come from the owned kennel, not the full catalog")
	var unowned: Array = Members13B.new().members()
	unowned[0] = Member02.create_for_setup("RUN_DOG_1", "HUSKY", ["bodyguard", "battering_ram"])
	check(not screen.prepare_run(42, unowned), "Controller rejects a programmatic attempt to use an unowned template")
	screen.ownership.remove_character("DOG_A")
	screen.ownership.remove_character("DOG_B")
	screen._refresh_kennel()
	check(screen.setup_ui.start_button.disabled and screen.setup_ui.quick_start_button.disabled and screen.setup_ui.get_members().is_empty(), "Empty kennel disables starting and creates no invented members")
	screen.ownership.add_character("DOG_A")
	screen.ownership.add_character("DOG_B")
	screen._refresh_kennel()
	await frames13b()
	await capture("13b02-kennel-setup")


func actual_run02() -> void:
	await create02("actual-victory")
	var screen: Variant = run_screen
	check(screen.start_run(42, screen.setup_ui.get_members()), "Actual V3 Run begins with kennel-selected A/B members")
	var token: String = screen.meta_run_token
	var initial: Dictionary = screen.ownership.state_data()
	check(screen.run_state.party_members[0].run_member_id == "RUN_DOG_1" and screen.run_state.party_members[0].persistent_dog_id.is_empty(), "Original Run Member identity generation is preserved")
	for floor_index: int in 8:
		var id: String = "L%d_N%d" % [floor_index, 2 if floor_index == 6 else 1]
		check(screen.select_route_node(id), "Kennel Run enters original connected room " + id)
		if screen.ration_model.pending():
			var recipients: Array = screen.run_state.active_party_member_ids.slice(0, screen.run_state.supply.food)
			for member_id: String in recipients: check(screen.select_ration_member(member_id), "Original ration selection accepts a living member")
			check(screen.confirm_rations(), "Original ration confirmation opens the selected room")
		await wait13b(func() -> bool: return screen.route_ui.active_tween_count() == 0, "Actual route transition drains")
		if floor_index in [0, 2, 4, 7]:
			if floor_index == 0:
				screen.battle.enemy_turn_delay = 60.0
				await wait13b(func() -> bool: return not screen.battle.presentation_busy(), "Controlled damage waits for actual Battle presentation")
				screen.battle.player_units[0].take_damage(2)
			await clear_battle13b()
		elif floor_index in [1, 3, 5]:
			var plan: Dictionary = screen.recruitment_model.get_offer()
			var kennel_before: Dictionary = screen.ownership.state_data()
			check(screen.select_recruit_candidate(plan.candidates[1].candidate_id), "Original recruitment selects a cached candidate")
			if floor_index == 5: check(screen.select_dismissed_member("RUN_DOG_1"), "Original full-party replacement selects a dismissed member")
			check(screen.cancel_recruitment() and screen.ownership.state_data() == kennel_before and screen.recruitment_model.get_offer() == plan, "Recruit cancellation changes neither kennel ownership nor cached offer")
			check(screen.select_recruit_candidate(plan.candidates[1].candidate_id), "Confirmed selection reuses the original candidate")
			if floor_index == 5: check(screen.select_dismissed_member("RUN_DOG_1"), "Replacement preserves the same old-member choice")
			await wait13b(func() -> bool: return not screen.recruitment_ui.confirm_button.disabled, "Original recruit confirmation is ready")
			await click13b(screen.recruitment_ui.confirm_button)
			check(screen.recruitment_model.resolved and screen.ownership.owns(plan.candidates[1].template_id), "Real confirm synchronizes only the recruited template to kennel")
			check(screen.ownership.history("DOG_A").runs == 0, "Recruit synchronization does not prematurely settle Run history")
			await wait13b(func() -> bool: return not screen.recruitment_ui.next_button.disabled, "Original recruitment Next is ready")
			await click13b(screen.recruitment_ui.next_button)
		else:
			check(screen.skip_card_reward() and screen.finish_utility_node(), "Original card room skips without new behavior")
		if floor_index == 0: check(screen.ownership.state_data() == initial, "Battle participation does not mutate Meta before Run completion")
	var snapshot: Dictionary = screen.summary_data()
	var expected: Dictionary = History02.calculate(snapshot)
	check(snapshot.run_outcome == "VICTORY" and screen.result_ui.visible and screen.run_state.party_members.size() == 5, "Real four-Battle Run reaches Victory and retains the dismissed historical member")
	check(screen.ownership.state_data().character_history == expected, "Saved character histories exactly match actual Run diagnostic totals")
	check(screen.ownership.history("DOG_A").dismissed == 1 and screen.ownership.owns("DOG_A"), "Actual dismissal increments archive without removing permanent template ownership")
	check(screen.ownership.history("DOG_A").damage_taken >= 2, "Actual Battle damage reaches the permanent archive through existing diagnostics")
	var saved: Dictionary = screen.ownership.state_data()
	for index: int in 5: screen._show_summary()
	check(screen.ownership.state_data() == saved, "Repeated real Summary display never increments history again")
	await click13b(screen.kennel_summary_button)
	check(screen.kennel_ui.character_list.get_v_scroll_bar().value == 0, "Opening a previously hidden kennel keeps the selected first character visible after layout")
	await capture("13b02-victory-history")
	await click13b(screen.kennel_ui.back_button)
	var pending: Dictionary = screen.meta.reward(token)
	check(screen.meta.research_points() == 0 and not pending.is_empty(), "Run history commits at finish while original Research reward still awaits confirmation")
	check(screen.claim_meta_reward(token) and screen.meta.research_points() == pending.research_points and screen.ownership.state_data() == saved, "Original reward confirmation cannot duplicate or overwrite kennel history")
	screen.meta_panel.close()
	check(screen.restart_same_seed() and screen.run_state.supply.food == 12 and screen.run_state.completed_battles.is_empty(), "New Run resets transient state and starting provisions")
	check(screen.ownership.state_data() == saved and screen.setup_ui.template_selectors[0].item_count == saved.owned_characters.size(), "New setup keeps expanded permanent ownership and uses it as candidate source")
	var detached: Dictionary = screen.ownership.state_data()
	screen.run_state.party_members[0].current_hp = 1
	check(screen.ownership.state_data() == detached, "Mutating a Run member cannot mutate kennel data or base attributes")
	var path: String = screen.meta.store.save_path
	await create02("actual-restarted", path)
	check(run_screen.ownership.state_data() == saved, "Recreated real game scene reloads the persisted archive exactly")
	await click13b(run_screen.kennel_button)
	await capture("13b02-restarted-history")
	await click13b(run_screen.kennel_ui.back_button)
	write_json_11bc("actual-victory-" + mode13b + ".json", snapshot)
	observations02["actual_victory"] = {"history": expected, "recruits": 3, "dismissed": 1, "battles": 4, "debug_assisted": true}


func terminal02(outcome: String) -> void:
	await create02(outcome.to_lower())
	var screen: Variant = run_screen
	check(screen.start_run(42, screen.setup_ui.get_members()) and screen.select_route_node("L0_N0"), "Actual kennel Run enters first Battle for " + outcome)
	if outcome == "RETREATED":
		await clear_battle13b()
		await wait13b(func() -> bool: return not screen.retreat_button.disabled, "Original safe retreat becomes available")
		DirAccess.make_dir_absolute(screen.meta.store.save_path + ".tmp")
		check(screen.request_retreat() and screen.confirm_retreat(), "Original retreat reaches terminal Summary")
		check(screen.ownership.history("DOG_A").runs == 0 and not screen.restart_same_seed() and screen.result_ui.visible, "Save failure preserves uncommitted history and blocks destructive restart")
		screen.open_kennel()
		check(screen.kennel_ui.status_label.text.contains("尚未保存") and screen.kennel_ui.retry_button.visible, "Failed terminal history exposes a persistent explicit retry action")
		await capture("13b02-save-failure-retry")
		DirAccess.remove_absolute(screen.meta.store.save_path + ".tmp")
		await click13b(screen.kennel_ui.retry_button)
		check(screen.ownership.history("DOG_A").runs == 1 and not screen.kennel_ui.retry_button.visible, "Actual retry button commits terminal history after restoring write access")
		await click13b(screen.kennel_ui.back_button)
		screen._show_summary()
	elif outcome == "DEFEAT":
		screen.battle.enemy_turn_delay = 60.0
		await wait13b(func() -> bool: return not screen.battle.presentation_busy(), "Defeat fixture waits for the real Battle")
		for actor: Node2D in screen.battle.player_units.duplicate(): actor.take_damage(actor.hp)
		await wait13b(func() -> bool: return screen.battle == null, "Actual all-party death reaches Summary")
	else:
		await wait13b(func() -> bool: return not screen.battle.presentation_busy(), "Abandon fixture waits for the real Battle")
		check(screen.request_abandon() and screen.confirm_abandon(), "Original abandonment preserves its partial diagnostic snapshot")
	var expected: Dictionary = History02.calculate(screen.summary_data())
	check(screen.run_state.run_outcome == outcome and screen.ownership.state_data().character_history == expected, "Terminal archive exactly follows actual diagnostic snapshot: " + outcome)
	if outcome == "DEFEAT": check(screen.ownership.history("DOG_A").deaths == 1 and screen.ownership.history("DOG_B").deaths == 1 and screen.ownership.owns("DOG_A"), "Actual deaths are recorded once and keep permanent ownership")
	screen.open_kennel()
	await frames13b()
	await capture("13b02-" + outcome.to_lower() + "-history")
	await click13b(screen.kennel_ui.back_button)
	var saved: Dictionary = screen.ownership.state_data()
	screen._show_summary()
	check(screen.ownership.state_data() == saved, "Terminal Summary replay is idempotent: " + outcome)
	write_json_11bc("actual-" + outcome.to_lower() + "-" + mode13b + ".json", screen.summary_data())
	observations02[outcome] = {"history": expected, "actual_godot_flow": true}


func key02(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		root.push_input(event, true)
	await frames13b()

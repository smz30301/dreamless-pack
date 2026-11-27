extends "res://tests/stage12a_test_checks.gd"

const MetaState = preload("res://meta/meta_state.gd")
const MetaStore = preload("res://meta/meta_store.gd")
const MetaService = preload("res://meta/meta_service.gd")
const MetaCalculator = preload("res://meta/meta_reward_calculator.gd")
const MetaScene = preload("res://scenes/meta_run_test.tscn")
const Members13B = preload("res://tests/stage12a_result_checks.gd")
const Room13B = preload("res://run/run_route_node_data.gd")
var sandbox_path: String
var mode13b: String
var completed13b: Array[String] = []
var observations13b: Dictionary = {}


func _run() -> void:
	mode13b = "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	sandbox_path = ProjectSettings.globalize_path(report_dir) + "isolated-" + mode13b + "-" + MetaService.new_run_token() + "/"
	check(DirAccess.make_dir_recursive_absolute(sandbox_path) == OK, "All Meta tests use a new isolated report directory, never the live profile")
	root.size = Vector2i(1280, 800)
	var before := definitions_snapshot_12a()
	data_checks13b()
	completed13b.append("data")
	save_checks13b()
	completed13b.append("save")
	reward_checks13b()
	completed13b.append("reward")
	await flow_checks13b()
	completed13b.append("flow")
	check(definitions_snapshot_12a() == before, "Meta never mutates formal combat, character, skill, card or trait definitions")
	if is_instance_valid(run_screen):
		run_screen.shutdown()
		run_screen.free()
	await process_frame
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Meta scene cleanup leaves zero orphan nodes")
	write_json_11bc("checks-" + mode13b + ".json", {"passed": failures == 0, "checks": results.size(), "failures": failures, "part": "all", "completed_parts": completed13b, "results": results})
	write_json_11bc("observations-" + mode13b + ".json", observations13b)
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)


func data_checks13b() -> void:
	var state := MetaState.new()
	check(state.data.meta_version == 1 and state.data.currency.research_points == 0 and state.data.statistics.total_runs == 0, "Default Meta starts at version one with zero currency and zero statistics")
	check(state.data.unlocked_content == {"skills": [], "traits": [], "characters": []} and state.data.kennel_data.members.is_empty(), "Unlocks and kennel are empty placeholders, not implemented gameplay")
	var exported := state.export_data()
	exported.currency.research_points = 99
	check(state.data.currency.research_points == 0, "Export is a detached value snapshot")
	check(state.import_data({"meta_version": 1}), "New fields receive defaults in an existing supported version")
	var extension := state.export_data()
	extension["future_field"] = {"value": 1.5, "ids": ["future"]}
	check(state.import_data(extension) and state.data.future_field == extension.future_field, "Unknown JSON fields survive for future extension")
	for invalid: Variant in [[], null, {"meta_version": 99}, {"meta_version": 1, "currency": []}, {"meta_version": 1, "statistics": null}, {"meta_version": 1, "currency": {"research_points": -1}}, {"meta_version": 1, "currency": {"research_points": 1.5}}, {"meta_version": 1, "pending_rewards": {"bad": {}}}]:
		check(not MetaState.new().import_data(invalid), "Malformed or unsupported Meta data is rejected explicitly")
	check(not state.has_method("spend") and not state.data.has("run_state"), "Meta has no spending, upgrades or transient RunState storage")
	var record := MetaCalculator.calculate(sample13b())
	record["run_token"] = "schema-fixture"
	for key: String in ["base_points", "reward_percent", "rules_version", "run_id", "run_seed"]:
		var incomplete := MetaState.defaults()
		incomplete.pending_rewards["schema-fixture"] = record.duplicate(true)
		incomplete.pending_rewards["schema-fixture"].erase(key)
		check(not MetaState.new().import_data(incomplete), "Syntactically valid save rejects missing reward display field: " + key)
	var incomplete := MetaState.defaults()
	incomplete.pending_rewards["schema-fixture"] = record.duplicate(true)
	incomplete.pending_rewards["schema-fixture"].breakdown.erase("events")
	check(not MetaState.new().import_data(incomplete), "Incomplete reward source breakdown cannot crash the panel after loading")


func save_checks13b() -> void:
	var path := sandbox_path + "roundtrip.json"
	var store := MetaStore.new(path)
	check(store.load_state() and FileAccess.file_exists(path), "First startup creates missing JSON with defaults")
	var expected := store.state.export_data()
	expected.currency.research_points = 41
	expected.settings["future_setting"] = {"name": "中文配置", "scale": 1.5}
	check(store.save_data(expected), "A valid Meta snapshot saves successfully")
	var restarted := MetaStore.new(path)
	check(restarted.load_state() and restarted.state.export_data() == expected, "A new store reloads exactly the saved UTF-8 data")
	write_text13b(path + ".tmp", "{incomplete")
	check(restarted.load_state() and restarted.state.export_data() == expected, "Interrupted partial temporary file cannot replace the valid primary")
	var invalid := expected.duplicate(true)
	invalid.currency.research_points = -1
	check(not restarted.save_data(invalid) and MetaStore.new(path).load_state(), "Invalid candidate cannot overwrite a valid primary")
	var corrupt_path := sandbox_path + "corrupt.json"
	write_text13b(corrupt_path, "{broken JSON")
	var corrupt := MetaStore.new(corrupt_path)
	check(corrupt.load_state() and corrupt.state.data.currency.research_points == 0 and not corrupt.recovery_message.is_empty(), "Corrupt JSON creates defaults and reports recovery")
	var retained: bool = false
	for name: String in DirAccess.get_files_at(sandbox_path):
		if name.begins_with("corrupt.json.corrupt-"): retained = true
	check(retained, "Original corrupt bytes are preserved instead of destroyed")
	var backup_path := sandbox_path + "backup.json"
	var backup := MetaStore.new(backup_path)
	backup.load_state()
	var prior := backup.state.export_data()
	prior.currency.research_points = 12
	backup.save_data(prior)
	var later := prior.duplicate(true)
	later.currency.research_points = 15
	backup.save_data(later)
	write_text13b(backup_path, "damaged")
	check(backup.load_state() and backup.state.data.currency.research_points == 12, "Corrupt primary recovers the previous known valid backup")
	var future_path := sandbox_path + "future.json"
	var future_bytes := JSON.stringify({"meta_version": 99, "currency": {"research_points": 987}})
	write_text13b(future_path, future_bytes)
	var future := MetaStore.new(future_path)
	check(not future.load_state() and future.read_only and not future.save_data(MetaState.defaults()) and FileAccess.get_file_as_string(future_path) == future_bytes, "Unknown future version is protected from recovery overwrite")
	var stress := MetaStore.new(sandbox_path + "stress.json")
	stress.load_state()
	for index: int in 1000:
		var candidate := stress.state.export_data()
		candidate.currency.research_points = index * 3
		candidate.statistics.total_runs = index
		candidate.settings["iteration"] = index
		candidate.revision += 1
		check(stress.save_data(candidate), "Save/Load stress writes snapshot %d" % index)
		var loaded := MetaStore.new(stress.save_path)
		check(loaded.load_state() and loaded.state.export_data() == candidate, "Save/Load stress reads identical snapshot %d" % index)
	observations13b["save_load_cycles"] = 1000
	observations13b["isolated_save_directory"] = sandbox_path


func sample13b(outcome: String = "VICTORY") -> Dictionary:
	return {"run_id": "RUN_42", "run_seed": 42, "run_outcome": outcome, "debug_assisted": true,
		"completed_battles": [{"result_type": "VICTORY", "party_states": [{}, {}, {}, {}], "combat_diagnostics_snapshot": {"events": [
			{"kind": "DEATH", "unit": {"team": "enemy", "id": "A"}}, {"kind": "DEATH", "unit": {"team": "enemy", "id": "A"}},
			{"kind": "DEATH", "unit": {"team": "enemy", "id": "B"}}, {"kind": "DEATH", "unit": {"team": "player", "id": "D"}}]}},
			{"result_type": "VICTORY", "party_states": [{}, {}], "combat_diagnostics_snapshot": {"events": [{"kind": "DEATH", "unit": {"team": "enemy", "id": "A"}}]}}],
		"party_members": [{"departure_reason": "DISMISSED"}], "starting_party": [{}, {}],
		"recruitment_history": [{"type": "REPLACE", "living_count_after": 4}, {"type": "SKIP"}],
		"visited_node_ids": ["B", "E", "S", "E"], "node_history": [], "route_graph": {"nodes": {"B": {"node_type": 0, "layer_index": 0}, "E": {"node_type": 5, "layer_index": 1}, "S": {"node_type": 6, "layer_index": 3}}},
		"run_diagnostics": {"battles_started": 2}, "shop_purchase_history": [{}, {}],
		"supply_state": {"food_consumed_total": 7, "food_history": [{"food_before": 12, "food_after": 14}], "currency_gains": [{"currency_before": 0, "currency_after": 3}]}}


func reward_checks13b() -> void:
	var source := sample13b()
	var before := source.duplicate(true)
	var victory := MetaCalculator.calculate(source)
	check(victory.research_points == 35 and victory.breakdown == {"battles": 4, "enemies": 3, "events": 5, "recruitment": 3, "victory": 20}, "Victory independently totals 4+3+5+3+20 = 35 Research")
	check(MetaCalculator.calculate(sample13b("RETREATED")).research_points == 7, "Retreat grants floor(15 x 50%) = 7")
	check(MetaCalculator.calculate(sample13b("DEFEAT")).research_points == 3, "Defeat grants floor(15 x 25%) = 3")
	check(MetaCalculator.calculate({"run_outcome": "DEFEAT"}).research_points == 1, "Defeat with no accrued base still grants one exploration point")
	check(MetaCalculator.calculate(sample13b("ABANDONED")).research_points == 0, "Abandoned Runs grant zero points and keep separate statistics")
	check(MetaCalculator.calculate(sample13b("IN_PROGRESS")).is_empty() and MetaCalculator.calculate({"run_outcome": "VICTORY", "configuration_error": "invalid"}).is_empty(), "Ongoing or configuration-error Runs are ineligible")
	check(victory.statistics.enemies_defeated == 3 and victory.statistics.rooms_visited == 3 and victory.statistics.events_seen == 1 and victory.statistics.dogs_recruited == 1 and victory.statistics.dogs_dismissed == 1 and victory.statistics.max_party_size == 4 and victory.statistics.highest_floor == 4, "Statistics use actual committed recruits, unique rooms and per-battle enemy deaths")
	check(victory.statistics.food_gained == 2 and victory.statistics.food_consumed == 7 and victory.statistics.currency_gained == 3, "Resource statistics use actual receipts and exclude starting provisions")
	for index: int in 1000:
		check(MetaCalculator.calculate(source) == victory and source == before, "Reward stress is deterministic and leaves Run snapshot untouched %d" % index)
	observations13b["reward_calculations"] = 1000
	var service := MetaService.new(sandbox_path + "claims.json")
	check(service.open(), "Claim service loads a clean isolated profile")
	var token := MetaService.new_run_token()
	check(service.stage_reward(token, source) and service.research_points() == 0 and service.state_data().statistics.total_runs == 0, "Run completion only stages a pending reward; balance and stats wait for confirmation")
	check(service.stage_reward(token, sample13b("DEFEAT")) and service.reward(token).research_points == 35, "Repeated Summary cannot reroll or change its cached pending award")
	check(DirAccess.make_dir_absolute(service.store.save_path + ".tmp") == OK, "Save failure fixture blocks only the isolated temporary target")
	check(not service.claim(token) and not service.error_message.is_empty() and service.research_points() == 0 and not service.is_claimed(token), "Failed save leaves both currency and claim receipt uncommitted")
	check(DirAccess.remove_absolute(service.store.save_path + ".tmp") == OK, "Only the empty test fixture directory is released for retry")
	check(service.claim(token) and service.research_points() == 35 and service.state_data().statistics.total_runs == 1, "Retry commits reward and all statistics together exactly once")
	for index: int in 1000:
		check(not service.claim(token) and service.research_points() == 35 and service.state_data().statistics.total_runs == 1, "Duplicate claim leaves saved currency and statistics unchanged %d" % index)
	check(service.reward(token).debug_assisted, "Debug assistance remains permanently recorded on the claim receipt")
	probe13b(service.store.save_path, token, 35, "duplicate", "claimed-restart")
	var second := MetaService.new_run_token()
	check(second != token and service.stage_reward(second, source), "A new Run with the same seed receives a different persistent receipt identity")
	probe13b(service.store.save_path, second, 70, "claim", "pending-restart")
	probe13b(service.store.save_path, second, 70, "duplicate", "second-restart")
	service.open()
	check(service.state_data().statistics.total_runs == 2 and service.state_data().statistics.highest_floor == 4 and service.state_data().statistics.max_party_size == 4, "Restarted claims add counters while keeping maximum statistics as maxima")
	observations13b["reward_fixture"] = victory
	observations13b["duplicate_claim_attempts"] = 1000
	observations13b["separate_process_restart_probes"] = 3


func probe13b(path: String, token: String, expected: int, mode: String, name: String) -> void:
	var output_path := sandbox_path + name + ".json"
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", sandbox_path + name + ".log", "--script", "res://tests/stage13b01_restart_probe.gd", "--", "--save-path=" + path, "--token=" + token, "--expected=" + str(expected), "--mode=" + mode, "--output=" + output_path])
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var result: Variant = JSON.parse_string(FileAccess.get_file_as_string(output_path)) if FileAccess.file_exists(output_path) else null
	check(code == 0 and result is Dictionary and result.get("passed", false), "Independent Godot process reloads persistent receipts correctly: " + name)


func flow_checks13b() -> void:
	for outcome: String in ["RETREATED", "DEFEAT", "VICTORY"]:
		await create_meta_scene13b(outcome.to_lower())
		var screen: Variant = run_screen
		var meta_before: Dictionary = screen.meta.state_data()
		check(screen.start_run(42, Members13B.new().members()), "Meta entry starts the original V3 Run: " + outcome)
		var token: String = screen.meta_run_token
		check(screen.meta.state_data() == meta_before, "Starting a Run never changes permanent progress: " + outcome)
		if outcome == "VICTORY":
			for floor_index: int in 8:
				var id := "L%d_N0" % floor_index
				check(screen.select_route_node(id), "Meta wrapper enters an original legal room: " + id)
				await wait13b(func() -> bool: return screen.route_ui.active_tween_count() == 0, "Room route animation completes")
				var node: Variant = screen.run_state.route_graph.get_node(id)
				match node.node_type:
					Room13B.NodeType.BATTLE: await clear_battle13b()
					Room13B.NodeType.REST:
						check(screen.choose_rest_option("FORAGE") and screen.finish_utility_node(), "Original Camp completes in the Meta entry")
					Room13B.NodeType.SHOP:
						check(screen.finish_utility_node(), "Original Shop can close without a purchase")
					Room13B.NodeType.EVENT:
						check(screen.skip_event() and screen.finish_utility_node(), "Original Event safely closes in the Meta entry")
				if floor_index < 7: check(screen.meta.state_data() == meta_before, "Entire in-progress Run leaves Meta unchanged at floor " + str(floor_index))
		else:
			check(screen.select_route_node("L0_N0"), "Actual first Battle enters before terminal outcome")
			if outcome == "RETREATED":
				await clear_battle13b()
				await wait13b(func() -> bool: return not screen.retreat_button.disabled, "Safe retreat map is ready")
				DirAccess.make_dir_absolute(screen.meta.store.save_path + ".tmp")
				check(screen.request_retreat() and screen.confirm_retreat(), "Original retreat double-confirm ends the Run")
				check(screen.meta.reward(token).is_empty() and not screen.restart_same_seed() and screen.result_ui.visible and screen.meta_run_token == token, "An unsaved terminal award blocks restart instead of silently losing its receipt")
				DirAccess.remove_absolute(screen.meta.store.save_path + ".tmp")
				screen.open_meta_reward()
				check(not screen.meta.reward(token).is_empty(), "Summary retry stages the same award after restoring save access")
				screen.meta_panel.close()
			else:
				screen.battle.enemy_turn_delay = 60.0
				await wait13b(func() -> bool: return not screen.battle.presentation_busy(), "Defeat fixture Battle is ready")
				for actor: Node2D in screen.battle.player_units.duplicate(): actor.take_damage(actor.hp)
				await wait13b(func() -> bool: return screen.battle == null, "Actual all-party death produces defeat Summary")
		var snapshot: Dictionary = screen.summary_data()
		var reward: Dictionary = screen.meta.reward(token)
		if reward.is_empty():
			check(false, "Real Run must stage a valid Meta reward: " + screen.meta.error_message)
			continue
		check(snapshot.run_outcome == outcome and screen.result_ui.visible and not reward.is_empty() and screen.meta.research_points() == 0, "Summary is preserved and its award waits for explicit confirmation: " + outcome)
		check(screen.meta.state_data().statistics.total_runs == 0, "Statistics also wait for the same final transaction")
		await click13b(screen.meta_summary_button)
		check(screen.meta_panel.visible and screen.meta_panel.details.text.contains("战斗奖励") and screen.meta_panel.balance_label.text.contains("0"), "Compact reward panel displays sources and current permanent balance")
		await capture("13b-" + outcome.to_lower() + "-reward")
		await click13b(screen.meta_panel.close_button)
		check(screen.meta.research_points() == 0 and not screen.meta.is_claimed(token), "Closing the panel cannot claim the award")
		await click13b(screen.meta_summary_button)
		if outcome == "RETREATED":
			DirAccess.make_dir_absolute(screen.meta.store.save_path + ".tmp")
			await click13b(screen.meta_panel.confirm_button)
			check(screen.meta_panel.visible and not screen.meta_panel.confirm_button.disabled and not screen.meta.error_message.is_empty() and screen.meta.research_points() == 0, "Actual save failure keeps the panel open with an enabled retry")
			await capture("13b-save-failure-retry")
			DirAccess.remove_absolute(screen.meta.store.save_path + ".tmp")
		await click13b(screen.meta_panel.confirm_button)
		write_json_11bc("confirm-diagnostic-" + outcome.to_lower() + "-" + mode13b + ".json", {"balance": screen.meta.research_points(), "expected": reward.research_points, "claimed": screen.meta.is_claimed(token), "error": screen.meta.error_message, "panel_status": screen.meta_panel.status_label.text, "panel_visible": screen.meta_panel.visible, "button_disabled": screen.meta_panel.confirm_button.disabled, "button_rect": str(screen.meta_panel.confirm_button.get_global_rect()), "panel_rect": str(screen.meta_panel.panel.get_global_rect())})
		check(screen.meta.is_claimed(token) and screen.meta.research_points() == reward.research_points and screen.meta_panel.confirm_button.disabled, "Actual confirm button saves award once and then disables itself")
		await capture("13b-" + outcome.to_lower() + "-claimed")
		check(not screen.claim_meta_reward(token) and screen.meta.research_points() == reward.research_points and screen.summary_data() == snapshot, "Repeated confirmation changes neither saved points nor Run summary")
		var saved: Dictionary = screen.meta.state_data()
		await click13b(screen.meta_panel.close_button)
		check(screen.restart_same_seed() and screen.run_state.completed_battles.is_empty() and screen.run_state.supply.food == 12 and screen.run_state.party_members.size() == 2, "New setup has fresh transient state and original starting provisions")
		check(screen.meta.state_data() == saved, "Restart preserves only permanent progress")
		check(screen.start_run(42, Members13B.new().members()) and screen.meta_run_token != token, "The same seed starts a distinct new Run receipt")
		check(screen.run_state.event_history.is_empty() and screen.run_state.death_history.is_empty() and screen.meta.state_data() == saved, "New Run inherits no event, death or old battle history")
		observations13b[outcome] = {"reward": reward, "saved_balance": screen.meta.research_points(), "debug_assisted": snapshot.debug_assisted, "actual_godot_flow": true}
	await pending_ui_restart13b()


func pending_ui_restart13b() -> void:
	var path := sandbox_path + "pending-ui.json"
	var service := MetaService.new(path)
	service.open()
	var token := MetaService.new_run_token()
	service.stage_reward(token, sample13b("RETREATED"))
	await create_meta_scene13b("pending-ui", path)
	var screen: Variant = run_screen
	check(screen.meta_pending_button.visible and screen.meta.research_points() == 0, "Restarted setup exposes the persisted pending award")
	await click13b(screen.meta_pending_button)
	root.size = Vector2i(1152, 648)
	await frames13b()
	await capture("13b-pending-1152x648")
	check(screen.meta_panel.panel.get_global_rect().end.x <= 1152 and screen.meta_panel.panel.get_global_rect().end.y <= 648 and screen.meta_panel.confirm_button.get_global_rect().end.y <= 648, "Small viewport contains the full compact panel and its confirmation buttons")
	await click13b(screen.meta_panel.confirm_button)
	await click13b(screen.meta_panel.close_button)
	check(not screen.meta_pending_button.visible and screen.meta.research_points() == 7, "Claiming restored pending award refreshes setup balance and hides its pending entry")
	await capture("13b-restarted-meta-setup")
	root.size = Vector2i(1280, 800)


func create_meta_scene13b(name: String, path: String = "") -> void:
	if is_instance_valid(run_screen):
		run_screen.shutdown()
		run_screen.free()
	run_screen = MetaScene.instantiate()
	run_screen.meta_save_path = path if not path.is_empty() else sandbox_path + name + ".json"
	root.add_child(run_screen)
	current_scene = run_screen
	await frames13b()
	await capture("13b-" + name + "-setup")


func clear_battle13b() -> void:
	var screen: Variant = run_screen
	screen.battle.enemy_turn_delay = 60.0
	await wait13b(func() -> bool: return not screen.battle.presentation_busy(), "Battle initial presentation is ready")
	check(screen.battle.debug_clear_battle(), "Actual DebugClear completes a formal Battle with its diagnostic marker")
	await wait13b(func() -> bool: return screen.battle == null, "Original Battle runtime releases after the result")
	if screen.run_state.has_skill_reward():
		check(screen.skip_reward() and screen.advance_room(), "Original Skill Reward can skip and return to the map")
		await frames13b()


func wait13b(predicate: Callable, description: String) -> void:
	var start := Time.get_ticks_msec()
	while not predicate.call() and Time.get_ticks_msec() - start < 15000: await process_frame
	check(predicate.call(), description)


func click13b(button: Button) -> void:
	await frames13b()
	check(button.is_visible_in_tree() and not button.disabled, "Meta interaction targets a visible enabled Godot button")
	await click_at(button.get_global_rect().get_center())
	await frames13b()


func frames13b() -> void:
	await process_frame
	await process_frame
	await process_frame


func write_text13b(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

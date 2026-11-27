extends "res://tests/stage13b02_test_checks.gd"

const Research03 = preload("res://meta/skill_research_service.gd")
const Catalog03 = preload("res://meta/skill_research_catalog.gd")
const Access03 = preload("res://skills/skill_pool_access.gd")
const Skills03 = preload("res://skills/skill_catalog.gd")
const Scene03 = preload("res://scenes/research_run_test.tscn")
const State03 = preload("res://run/run_state.gd")
const Generator03 = preload("res://run/recruit_build_generator.gd")
const Recruitment03 = preload("res://run/run_recruitment_model.gd")
const Smart03 = preload("res://skills/skill_offer_planner.gd")
const Random03 = preload("res://run/random_three_offer_planner.gd")
var completed03: Array[String] = []
var observations03: Dictionary = {}


func click_at(position: Vector2) -> void:
	# Inject viewport events without moving the user's physical Windows pointer.
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	root.push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = pressed
		root.push_input(event, true)
	await frames13b()


func click13b(button: Button) -> void:
	await frames13b()
	if mode13b == "visual": await RenderingServer.frame_post_draw
	var before: Rect2 = button.get_global_rect()
	await frames13b()
	if not button.is_visible_in_tree() or button.disabled or before != button.get_global_rect():
		print("TARGET_DIAGNOSTIC: ", button.text, " visible=", button.is_visible_in_tree(), " disabled=", button.disabled, " old=", before, " new=", button.get_global_rect())
		if is_instance_valid(run_screen): print("LAB_DIAGNOSTIC: selected=", run_screen.skill_lab.selected_id, " pending=", run_screen.skill_lab.pending_id, " status=", run_screen.skill_lab.status_label.text)
	check(button.is_visible_in_tree() and not button.disabled and before == button.get_global_rect(), "Real UI click targets a visible enabled button after layout settles")
	await click_at(button.get_global_rect().get_center())


func _run() -> void:
	mode13b = "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	sandbox_path = ProjectSettings.globalize_path(report_dir) + "isolated-" + mode13b + "-" + MetaService.new_run_token() + "/"
	check(DirAccess.make_dir_recursive_absolute(sandbox_path) == OK, "Research tests use isolated saves and never the player profile")
	check(Input.get_connected_joypads().is_empty(), "Test process isolates external joypads while preserving keyboard and mouse")
	root.size = Vector2i(1280, 800)
	var before: Dictionary = definitions_snapshot_12a()
	data03()
	completed03.append("catalog-migration")
	transaction03()
	completed03.append("transactions")
	if not OS.get_cmdline_user_args().has("--data-only"):
		integration03()
		completed03.append("integration")
		await ui03()
		completed03.append("ui")
		await actual03()
		await terminal03("RETREATED")
		await terminal03("DEFEAT")
		completed03.append("actual-run")
		restart03()
		completed03.append("restart")
	check(definitions_snapshot_12a() == before, "Research leaves all formal resource definitions unchanged")
	if is_instance_valid(run_screen):
		run_screen.shutdown()
		run_screen.free()
	await process_frame
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Research data tests leave no orphan nodes")
	write_json_11bc("checks-" + mode13b + ".json", {"passed": failures == 0, "part": "all", "checks": results.size(), "failures": failures, "completed_parts": completed03, "results": results})
	write_json_11bc("observations-" + mode13b + ".json", observations03)
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)


func data03() -> void:
	check(Catalog03.validate().is_empty() and Catalog03.ids().size() == 36, "Runtime catalog contains exactly thirty-six canonical NORMAL skills")
	var sorted_ids: Array[String] = Catalog03.ids()
	sorted_ids.sort()
	check(sorted_ids == Catalog03.ids() and Access03.valid_ids(sorted_ids), "Catalog IDs are stable, sorted and unique")
	check(not Catalog03.validate({"mend": Skills03.SKILLS.mend, "duplicate": Skills03.SKILLS.mend}).is_empty(), "Catalog audit detects duplicate definitions without mutating the formal registry")
	for id: String in Catalog03.ids():
		var entry: Dictionary = Catalog03.entry(id)
		var skill: Resource = Skills03.SKILLS[id]
		check(entry.description == skill.description and entry.ap_cost == skill.ap_cost and entry.cooldown == skill.cooldown and entry.range == skill.range, "Catalog reads the real resource: " + id)
	check(Catalog03.entry("ground_slam_test").is_empty() and Catalog03.entry("missing").is_empty(), "Test-only and unknown skills cannot be researched")
	check(Access03.filter_pool(["ground_slam_test", "missing", "mend", "mend"], ["mend"]).size() == 1 and not Access03.valid_ids(["mend", "mend"]), "Shared access rejects illegal IDs and detects duplicates")
	var service := Research03.new(MetaStore.new(sandbox_path + "fresh.json"))
	check(service.open() and service.unlocked_ids() == Catalog03.initial_ids() and service.unlocked_ids().size() == 12 and service.points() == 0, "Fresh profile starts with twelve skills and zero points")
	var saved: Dictionary = service.store.state.export_data()
	check(service.open() and service.store.state.export_data() == saved, "Fresh initialization is idempotent")
	var old: Dictionary = MetaState.defaults()
	old.erase("skill_research")
	old.currency.research_points = 73
	old.kennel_data.initialized = true
	old.kennel_data.owned_characters = ["DOG_A"]
	old.kennel_data.discovered_characters = ["DOG_A"]
	old.kennel_data.character_history.DOG_A = KennelState02.empty_history()
	old.kennel_data.character_history.DOG_A.runs = 9
	old.settings["legacy"] = "保留"
	var reward: Dictionary = MetaCalculator.calculate(sample13b())
	reward["run_token"] = "old-claimed"
	old.claimed_runs["old-claimed"] = reward.duplicate(true)
	reward["run_token"] = "old-pending"
	old.pending_rewards["old-pending"] = reward.duplicate(true)
	write_text13b(sandbox_path + "legacy03.json", JSON.stringify(old))
	var migrated := Research03.new(MetaStore.new(sandbox_path + "legacy03.json"))
	check(migrated.open() and migrated.unlocked_ids() == Catalog03.ids(), "Old placeholder profile retains all thirty-six previous skill permissions")
	var after: Dictionary = migrated.store.state.export_data()
	check(after.currency == old.currency and after.kennel_data == old.kennel_data and after.claimed_runs == old.claimed_runs and after.pending_rewards == old.pending_rewards and after.settings == old.settings, "Migration preserves balance, kennel archive, settings and both reward ledgers")
	check(migrated.open() and migrated.store.state.export_data() == after, "Repeated legacy migration has no writes or balance changes")
	for field: String in ["skills", "unlocked_content"]:
		var missing: Dictionary = old.duplicate(true)
		if field == "skills": missing.unlocked_content.erase("skills")
		else: missing.erase("unlocked_content")
		var path: String = sandbox_path + "missing-" + field + ".json"
		write_text13b(path, JSON.stringify(missing))
		var missing_service := Research03.new(MetaStore.new(path))
		check(missing_service.open() and missing_service.unlocked_ids() == Catalog03.ids(), "Missing legacy field migrates without revoking permission: " + field)
	var future: Dictionary = saved.duplicate(true)
	future.skill_research.version = 99
	var bytes: String = JSON.stringify(future)
	var future_path: String = sandbox_path + "future03.json"
	write_text13b(future_path, bytes)
	var protected_service := Research03.new(MetaStore.new(future_path))
	check(not protected_service.open() and protected_service.store.read_only and not protected_service.research("execute") and FileAccess.get_file_as_string(future_path) == bytes, "Future research schema remains read-only with original bytes preserved")
	observations03["catalog"] = {"count": Catalog03.ids().size(), "ids": Catalog03.ids(), "initial_ids": Catalog03.initial_ids(), "price": Catalog03.RESEARCH_COST, "legacy_policy": "all_normal"}


func transaction03() -> void:
	var service := Research03.new(MetaStore.new(sandbox_path + "transaction.json"))
	service.open()
	check(not service.research("execute") and service.points() == 0, "Insufficient balance cannot purchase a locked skill")
	var funded: Dictionary = service.store.state.export_data()
	funded.currency.research_points = Catalog03.RESEARCH_COST
	check(service.store.save_data(funded), "Exact-price isolated fixture is saved")
	var before: Dictionary = service.store.state.export_data()
	check(not service.research("missing") and service.store.state.export_data() == before, "Illegal purchase cannot deduct points")
	check(DirAccess.make_dir_absolute(service.store.save_path + ".tmp") == OK, "Isolated write-failure fixture blocks only its temporary path")
	check(not service.research("execute") and service.store.state.export_data() == before, "Failed write commits neither deduction nor unlock")
	check(DirAccess.remove_absolute(service.store.save_path + ".tmp") == OK, "Release only the empty isolated blocker")
	check(service.research("execute") and service.points() == 0 and service.unlocked_ids().has("execute"), "Retry commits exact-price deduction and unlock together")
	var committed: Dictionary = service.store.state.export_data()
	for index: int in 100:
		check(not service.research("execute") and service.store.state.export_data() == committed, "Duplicate confirmation is rejected without another fee %d" % index)
	var reopened := Research03.new(MetaStore.new(service.store.save_path))
	check(reopened.open() and reopened.store.state.export_data() == committed, "Reopening preserves committed balance, skill and receipt")
	for index: int in 100:
		check(reopened.store.save_data(committed) and reopened.open() and reopened.store.state.export_data() == committed, "Save/load roundtrip preserves research transaction %d" % index)
	var unique_pools: Dictionary = {}
	for index: int in 1000:
		var id: String = Catalog03.ids()[index % 36]
		var info: Dictionary = service.preview(id)
		check(info.research_cost == 12 and info.balance == 0 and not info.can_research and MetaCalculator.calculate(sample13b()).research_points == 35, "Reward/cost calculation remains pure %d" % index)
		check(not service.research("missing" if index % 2 == 0 else "execute") and service.store.state.export_data() == committed, "Legal-owned/illegal request stress preserves transaction %d" % index)
		var ids: Array[String] = []
		for offset: int in 10:
			if ((index + 1) & (1 << offset)) != 0: ids.append(Catalog03.ids()[offset])
		var pool: Array = Access03.definitions(ids)
		unique_pools["|".join(ids)] = true
		check(pool.size() == ids.size() and pool.all(func(skill: Resource) -> bool: return ids.has(skill.id)), "Different Meta skill sets produce exactly legal pools %d" % index)
	check(unique_pools.size() == 1000, "Skill pool stress covers one thousand distinct permission sets")
	observations03["transactions"] = {"duplicate_confirmations": 100, "save_load": 100, "cost_calculations": 1000, "requests": 1000, "skill_pools": 1000, "unique_skill_pool_sets": unique_pools.size(), "receipt": committed.skill_research.purchases.execute}


func integration03() -> void:
	var ids: Array[String] = Catalog03.initial_ids()
	var state := State03.new(42)
	state.party_members.assign(Members13B.new().members())
	state.initialize_route_graph()
	var route_before: Dictionary = state.route_graph.export_data()
	var deck_before: Array = state.run_deck_state.card_definition_ids.duplicate()
	check(state.set_skill_pool_snapshot(ids) and not state.set_skill_pool_snapshot(Catalog03.ids()), "Run snapshot can be initialized once and cannot be changed in flight")
	var detached: Array = state.skill_pool_snapshot()
	detached.clear()
	check(state.skill_pool_snapshot() == ids, "Run snapshot getter returns a detached array")
	var generator := Generator03.new(null, null, state.skill_pool_snapshot())
	var default_model := Recruitment03.new(state)
	var default_plan: Dictionary = default_model.generator.generate(state, 42, "default-constructor", 0)
	check(default_plan.candidates.all(func(row: Dictionary) -> bool: return row.active_skill_ids.all(func(id: String) -> bool: return ids.has(id))), "Default recruitment model constructor also enforces the Run snapshot")
	for seed_value: int in 100:
		var random_plan: Dictionary = Random03.plan_skills(Skills03.SKILLS.values(), ["bodyguard", "battering_ram"], seed_value, ids)
		var smart_plan: Dictionary = Smart03.plan(Skills03.SKILLS.values(), ["bodyguard", "battering_ram"], seed_value, ids)
		check(random_plan.ids.size() == 3 and random_plan.ids.all(func(id: String) -> bool: return ids.has(id)) and random_plan == Random03.plan_skills(Access03.definitions(ids), ["bodyguard", "battering_ram"], seed_value), "RANDOM_THREE filters before sampling and is deterministic %d" % seed_value)
		check(smart_plan.ids.size() == 3 and smart_plan.ids.all(func(id: String) -> bool: return ids.has(id)), "SMART_SYNERGY respects the same legal pool %d" % seed_value)
		var plan: Dictionary = generator.generate(state, seed_value, "test-node", 0)
		check(plan.error.is_empty() and plan.candidates.size() == 3 and plan.candidates.all(func(row: Dictionary) -> bool: return row.active_skill_ids.all(func(id: String) -> bool: return ids.has(id))), "Restricted initial pool generates three legal recruits %d" % seed_value)
		check(plan == generator.generate(state, seed_value, "test-node", 0), "Recruit seed and permissions produce stable cached input %d" % seed_value)
	check(state.route_graph.export_data() == route_before and state.run_deck_state.card_definition_ids == deck_before and state.completed_battles.is_empty(), "Skill planning cannot mutate route, deck or Battle state")
	var tiny: Array[String] = ["mend"]
	check(Random03.plan_skills(Skills03.SKILLS.values(), [], 42, tiny).ids == tiny and Smart03.plan(Skills03.SKILLS.values(), [], 42, []).ids.is_empty(), "Insufficient pools use original boundary handling without illegal padding")
	var fixture := State03.new(42)
	check(fixture.skill_pool_source == State03.LEGACY_PROGRESSION_FIXTURE and fixture.skill_pool_snapshot() == null, "Historical scenes explicitly identify their full-pool Legacy Progression Fixture")
	var special := Skills03.SkillData.new()
	special.id = "RESEARCH_SPECIAL_FIXTURE"
	special.availability_scope = Skills03.SkillData.AvailabilityScope.SPECIAL_FIXED
	check(Skills03.register_special_skill(special).is_empty() and Catalog03.entry(special.id).is_empty() and Skills03.get_skill(special.id) == special, "SPECIAL fixed skills retain their original registry and stay outside research")
	Skills03.SPECIAL_SKILLS.erase(special.id)
	observations03["pool_checks"] = {"seeds": 100, "random_three": true, "smart_synergy": true, "recruit": true, "route_deck_battle_unchanged": true, "initial_skill_count": ids.size()}


func create03(name: String, path: String = "") -> void:
	if is_instance_valid(run_screen):
		run_screen.shutdown()
		run_screen.free()
	run_screen = Scene03.instantiate()
	run_screen.meta_save_path = sandbox_path + name + ".json" if path.is_empty() else path
	root.add_child(run_screen)
	current_scene = run_screen
	await frames13b()


func select03(ui: Variant, id: String) -> void:
	for index: int in ui.skill_list.item_count:
		if ui.skill_list.get_item_metadata(index) == id:
			ui.skill_list.select(index)
			ui._select(index)
			ui.skill_list.ensure_current_is_visible()
			break
	await frames13b()


func ui03() -> void:
	await create03("ui03")
	var screen: Variant = run_screen
	var ui: Variant = screen.skill_lab
	for viewport: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		root.size = viewport
		await frames13b()
		await click13b(screen.lab_button)
		check(ui.visible and ui.skill_list.item_count == 36 and ui.balance_label.text.contains("12 / 36"), "Real Lab lists owned and locked skills at " + str(viewport))
		await select03(ui, "execute")
		check(ui.research_button.disabled and ui.status_label.text.contains("还需 12") and ui.details.text.contains(Skills03.get_skill("execute").description), "Insufficient balance and canonical skill detail are visible")
		var bounds: Rect2 = root.get_visible_rect()
		check(bounds.encloses(ui.skill_list.get_global_rect()) and bounds.encloses(ui.details.get_global_rect()) and bounds.encloses(ui.back_button.get_global_rect()) and bounds.encloses(ui.research_button.get_global_rect()), "Lab list, detail and actions fit " + str(viewport))
		await capture("13b03-lab-insufficient-%dx%d" % [viewport.x, viewport.y])
		ui.skill_list.grab_focus()
		await key02(KEY_HOME)
		check(ui.selected_id == Catalog03.ids()[0], "Home selects first skill")
		await click_at(ui.skill_list.global_position + ui.skill_list.get_item_rect(1).get_center())
		check(ui.selected_id == Catalog03.ids()[1], "Real mouse selects a different skill")
		ui.skill_list.grab_focus()
		await key02(KEY_END)
		check(ui.selected_id == Catalog03.ids()[-1] and ui.skill_list.get_v_scroll_bar().value > 0, "End scrolls to the final skill")
		await key02(KEY_ESCAPE)
		check(not ui.visible and screen.setup_ui.visible, "Escape returns to setup without a transaction")
	root.size = Vector2i(1280, 800)
	var funded: Dictionary = screen.meta.store.state.export_data()
	funded.currency.research_points = 24
	screen.meta.store.save_data(funded)
	await click13b(screen.lab_button)
	await select03(ui, "execute")
	var before: Dictionary = screen.meta.store.state.export_data()
	await click13b(ui.research_button)
	check(ui.pending_id == "execute" and ui.cancel_button.visible and screen.research.points() == 24, "Research first click previews exact fee without spending")
	await capture("13b03-lab-confirm")
	await key02(KEY_ESCAPE)
	check(ui.visible and ui.pending_id.is_empty() and screen.meta.store.state.export_data() == before, "Escape cancels pending research without leaving or spending")
	check(ui.selected_id == "execute", "Escape cancellation preserves the selected skill")
	await click13b(ui.research_button)
	await click13b(ui.cancel_button)
	check(screen.meta.store.state.export_data() == before, "Actual cancel button keeps balance and unlocks unchanged")
	check(ui.selected_id == "execute", "Mouse cancellation preserves the selected skill")
	await click13b(ui.research_button)
	await click13b(ui.back_button)
	check(screen.meta.store.state.export_data() == before and not ui.visible, "Leaving unconfirmed research cancels it")
	check(ui.selected_id == "execute", "Leaving confirmation preserves the selected skill")
	await click13b(screen.lab_button)
	check(ui.selected_id == "execute", "Reopening restores the selected locked skill")
	await click13b(ui.research_button)
	DirAccess.make_dir_absolute(screen.meta.store.save_path + ".tmp")
	await click13b(ui.research_button)
	check(screen.research.points() == 24 and not screen.research.unlocked_ids().has("execute") and ui.status_label.text.contains("临时存档"), "Actual confirmation shows failed save and charges nothing")
	await capture("13b03-lab-save-failure")
	DirAccess.remove_absolute(screen.meta.store.save_path + ".tmp")
	await click13b(ui.research_button)
	await click13b(ui.research_button)
	check(screen.research.points() == 12 and screen.research.unlocked_ids().has("execute") and ui.research_button.disabled and ui.status_label.text.contains("研究成功"), "Real retry purchases once and refreshes success state")
	await capture("13b03-lab-success")
	await click13b(ui.back_button)
	var saved: Dictionary = screen.meta.store.state.export_data()
	seed(130303)
	var expected_random: int = randi()
	seed(130303)
	for index: int in 100:
		screen.open_skill_lab()
		await frames13b()
		ui.close()
		await frames13b()
		check(screen.meta.store.state.export_data() == saved and ui.closed.get_connections().size() == 1 and ui.researched.get_connections().size() == 1, "Lab repeated lifecycle keeps data and unique signals %d" % index)
	check(randi() == expected_random, "Opening, browsing and closing the Lab consumes no global RNG")
	var path: String = screen.meta.store.save_path
	await create03("ui-reopened", path)
	check(run_screen.research.points() == 12 and run_screen.research.unlocked_ids().has("execute"), "Recreated real game reloads skill and remaining balance")
	await click13b(run_screen.lab_button)
	await select03(run_screen.skill_lab, "execute")
	await capture("13b03-lab-restarted")
	await click13b(run_screen.skill_lab.back_button)
	observations03["ui"] = {"viewports": ["1152x648", "1280x800"], "open_close": 100, "mouse": true, "keyboard": true, "cancel": true, "failed_write_retry": true, "recreated_balance": 12}


func actual03() -> void:
	await create03("actual03")
	var screen: Variant = run_screen
	var unowned: Array = Members13B.new().members()
	unowned[0].active_skill_ids[0] = "execute"
	check(not screen.prepare_run(42, unowned), "Programmatic locked starting skill cannot bypass research")
	check(screen.start_run(42, screen.setup_ui.get_members()), "Fresh formal Run starts with researched initial skills")
	var fixed: Array = screen.run_state.skill_pool_snapshot()
	check(fixed == Catalog03.initial_ids() and screen.run_state.skill_pool_source == "META_RESEARCH", "Formal new Run receives its fixed Meta snapshot")
	for floor_index: int in 8:
		var id: String = "L%d_N%d" % [floor_index, 2 if floor_index == 6 else 1]
		check(screen.select_route_node(id), "Research Run visits original route room " + id)
		if screen.ration_model.pending():
			for member_id: String in screen.run_state.active_party_member_ids.slice(0, screen.run_state.supply.food): screen.select_ration_member(member_id)
			check(screen.confirm_rations(), "Original ration flow remains available")
		await wait13b(func() -> bool: return screen.route_ui.active_tween_count() == 0, "Route presentation drains")
		if floor_index in [0, 2, 4, 7]:
			screen.battle.enemy_turn_delay = 60.0
			await wait13b(func() -> bool: return not screen.battle.presentation_busy(), "Research Battle starts normally")
			check(screen.battle.debug_clear_battle(), "Controlled formal Battle completes with original debug marker")
			await wait13b(func() -> bool: return screen.battle == null, "Battle runtime releases before rewards")
			if screen.run_state.has_skill_reward():
				var recipient: String = screen.run_state.living_members()[0].run_member_id
				check(screen.select_reward_member(recipient), "Actual skill reward selects a living member")
				var plan: Dictionary = screen.reward_model.get_offer(recipient)
				check(plan.ids.size() == 3 and plan.ids.all(func(skill_id: String) -> bool: return fixed.has(skill_id)), "Actual reward offers only unlocked skills")
				var selected: int = screen.choose_reward_skill(plan.ids[0])
				if selected == screen.reward_model.SelectionResult.NEEDS_REPLACEMENT: check(screen.confirm_reward_replacement(2), "Existing replacement flow accepts legal researched skill")
				check(screen.reward_model.resolved and screen.advance_room(), "Actual researched reward completes and returns to route")
		elif floor_index in [1, 3, 5]:
			var plan: Dictionary = screen.recruitment_model.get_offer()
			check(plan.candidates.size() == 3 and plan.candidates.all(func(row: Dictionary) -> bool: return row.active_skill_ids.all(func(skill_id: String) -> bool: return fixed.has(skill_id))), "Actual recruit build cannot contain locked skills")
			check(screen.select_recruit_candidate(plan.candidates[1].candidate_id), "Select original generated recruit")
			if floor_index == 5: check(screen.select_dismissed_member("RUN_DOG_1"), "Original full-party replacement remains legal")
			await wait13b(func() -> bool: return not screen.recruitment_ui.confirm_button.disabled and not screen.recruitment_ui.presentation_busy(), "Original recruitment confirmation presentation is ready")
			await click13b(screen.recruitment_ui.confirm_button)
			await wait13b(func() -> bool: return not screen.recruitment_ui.next_button.disabled and not screen.recruitment_ui.presentation_busy(), "Original recruitment acquisition animation drains")
			await click13b(screen.recruitment_ui.next_button)
		else: check(screen.skip_card_reward() and screen.finish_utility_node(), "Card room remains unchanged")
	check(screen.run_state.run_outcome == "VICTORY" and screen.run_state.completed_battles.size() == 4, "Four controlled formal battles complete the real Run")
	var token: String = screen.meta_run_token
	var award: int = screen.meta.reward(token).research_points
	await click13b(screen.meta_summary_button)
	await click13b(screen.meta_panel.confirm_button)
	await click13b(screen.meta_panel.close_button)
	check(screen.research.points() == award and award > 12, "Actual Run reward finances permanent skill research")
	await click13b(screen.lab_summary_button)
	await select03(screen.skill_lab, "execute")
	await click13b(screen.skill_lab.research_button)
	await click13b(screen.skill_lab.research_button)
	check(screen.research.points() == award - 12 and screen.run_state.skill_pool_snapshot() == fixed, "Research after Run changes Meta while previous Run snapshot remains fixed")
	await capture("13b03-real-run-research")
	await click13b(screen.skill_lab.back_button)
	check(screen.restart_same_seed(), "Original restart returns to setup")
	check(screen.prepare_run(42, screen.setup_ui.get_members()) and screen.run_state.skill_pool_snapshot().has("execute"), "Same controller immediately prepares the next Run with its latest unlocks")
	var saved_path: String = screen.meta.store.save_path
	await create03("actual-restarted", saved_path)
	screen = run_screen
	await click13b(screen.lab_button)
	await select03(screen.skill_lab, "execute")
	check(screen.research.points() == award - 12 and screen.skill_lab.research_button.disabled, "Reopened real game retains purchased skill and exact remaining reward")
	await capture("13b03-real-game-restarted")
	await click13b(screen.skill_lab.back_button)
	check(screen.start_run(42, screen.setup_ui.get_members()) and screen.run_state.skill_pool_snapshot().has("execute"), "Next Run includes the newly researched skill")
	var next_ids: Array = screen.run_state.skill_pool_snapshot()
	var funded: Dictionary = screen.meta.store.state.export_data()
	funded.currency.research_points += 12
	screen.meta.store.save_data(funded)
	check(screen.research.research("pounce") and screen.run_state.skill_pool_snapshot() == next_ids, "External Meta update cannot mutate an active Run pool")
	screen.open_skill_lab()
	check(not screen.skill_lab.visible, "Active Run cannot open the laboratory")
	check(screen.select_route_node("L0_N0"), "Next Run reaches a real battle with expanded permissions")
	await wait13b(func() -> bool: return not screen.battle.presentation_busy(), "Expanded pool Battle initializes")
	check(screen.request_abandon() and screen.confirm_abandon() and screen.research.unlocked_ids().has("execute") and screen.research.unlocked_ids().has("pounce"), "Abandoning a Run never revokes researched skills")
	await click13b(screen.lab_summary_button)
	await select03(screen.skill_lab, "hold_the_line")
	await click13b(screen.skill_lab.research_button)
	await click13b(screen.skill_lab.research_button)
	check(screen.research.unlocked_ids().has("hold_the_line"), "A second real Lab purchase succeeds after the next Run")
	await click13b(screen.skill_lab.back_button)
	observations03["actual_run"] = {"battles": 4, "reward": award, "first_purchase": "execute", "next_run_pool": next_ids, "active_snapshot_immutable": true, "second_purchase": "hold_the_line", "controlled_debug_clear": true}


func restart03() -> void:
	var path: String = sandbox_path + "crash03.json"
	var service := Research03.new(MetaStore.new(path))
	service.open()
	var funded: Dictionary = service.store.state.export_data()
	funded.currency.research_points = 36
	service.store.save_data(funded)
	for mode: String in ["before", "after", "replay"]:
		var output_path: String = sandbox_path + mode + "-restart.json"
		var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", sandbox_path + mode + "-restart.log", "--script", "res://tests/stage13b03_restart_probe.gd", "--", "--save-path=" + path, "--mode=" + mode, "--output=" + output_path])
		var output: Array = []
		var code: int = OS.execute(OS.get_executable_path(), args, output, true)
		var result: Variant = JSON.parse_string(FileAccess.get_file_as_string(output_path)) if FileAccess.file_exists(output_path) else null
		var terminated: bool = result is Dictionary and not OS.is_process_running(int(result.get("pid", -1))) and not FileAccess.file_exists(output_path + ".normal-exit")
		check(result is Dictionary and result.get("passed", false) and terminated and (code == 0 if mode == "replay" else result.kill_requested), "Independent process validates research crash boundary " + mode)
		check(service.open() and service.points() == (36 if mode == "before" else 24) and service.unlocked_ids().has("execute") == (mode != "before"), "Reload after child interruption preserves atomic transaction " + mode)
	observations03["restart"] = {"independent_processes": 3, "before_commit": true, "after_commit": true, "duplicate_after_restart": true}


func terminal03(outcome: String) -> void:
	await create03("terminal-" + outcome)
	var screen: Variant = run_screen
	var funded: Dictionary = screen.meta.store.state.export_data()
	funded.currency.research_points = 24
	screen.meta.store.save_data(funded)
	check(screen.research.research("execute"), "Terminal fixture purchases a real skill before " + outcome)
	screen._refresh_research_setup()
	check(screen.start_run(42, screen.setup_ui.get_members()) and screen.select_route_node("L0_N0"), "Researched Run enters first Battle for " + outcome)
	if outcome == "RETREATED":
		await clear_battle13b()
		await wait13b(func() -> bool: return not screen.retreat_button.disabled, "Original safe retreat is ready")
		check(screen.request_retreat() and screen.confirm_retreat(), "Researched Run reaches actual retreat Summary")
	else:
		screen.battle.enemy_turn_delay = 60.0
		await wait13b(func() -> bool: return not screen.battle.presentation_busy(), "Defeat Battle is ready")
		for actor: Node2D in screen.battle.player_units.duplicate(): actor.take_damage(actor.hp)
		await wait13b(func() -> bool: return screen.battle == null, "All-party death reaches actual Summary")
	check(screen.run_state.run_outcome == outcome and screen.research.unlocked_ids().has("execute") and screen.research.points() == 12, "Research survives " + outcome + " and member departures without being charged again")
	await click13b(screen.lab_summary_button)
	await select03(screen.skill_lab, "execute")
	await capture("13b03-research-survives-" + outcome.to_lower())
	await click13b(screen.skill_lab.back_button)
	observations03[outcome] = {"skill_retained": true, "remaining_balance": 12, "actual_godot_flow": true}

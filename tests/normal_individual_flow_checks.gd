extends "res://tests/stage14b_campaign_restore_checks.gd"

const DogRecord = preload("res://meta/persistent_dog_record.gd")
const DogService = preload("res://meta/persistent_dog_service.gd")
const DogView = preload("res://meta/persistent_dog_view.gd")
var flow_observations: Dictionary = {}


func _run() -> void:
	root.size = Vector2i(1152, 648)
	sandbox = report_path.get_base_dir().path_join("isolated")
	DirAccess.make_dir_recursive_absolute(sandbox)
	screen = _fresh()
	await _settle()
	check(screen.meta.store.state.data.meta_version == 2, "Formal scene opens Meta2")
	var dogs: Dictionary = screen.ownership.state_data().persistent_dogs
	check(dogs.size() == 4 and DogService.eligible_ids(screen.ownership.state_data()).size() == 4, "Fresh game owns four ready permanent dogs")
	check(dogs.values().filter(func(dog: Dictionary) -> bool: return dog.breed_template_id == "DOG_A").size() == 2 and dogs.values().filter(func(dog: Dictionary) -> bool: return dog.breed_template_id == "DOG_B").size() == 2, "Starter roster has two independent A and two B")
	var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
	if preset.is_empty():
		print("FRESH_FAILURE: ", screen.meta.error_message, " / ", screen.ownership.error_message, " / ", screen.builds.error_message)
		screen.shutdown(); screen.free(); screen = null
		_finish(); return
	check(preset.schema_version == 2 and preset.selected_persistent_dog_ids.size() == 2, "Formal Build binds persistent IDs")
	check(screen.setup_ui.get_members().size() == 2 and not screen.setup_ui.get_members()[0].persistent_dog_id.is_empty(), "Setup emits persistent Run members")
	check(screen.setup_ui.seed_hint_label.text.contains("两只不同的永久小狗") and screen.setup_ui.seed_hint_label.text.contains("出生记录") and not screen.setup_ui.seed_hint_label.text.contains("正式模板值"), "Formal setup explains distinct permanent identities and immutable individual attributes")
	await _capture_ui("setup", [screen.setup_ui.start_button, screen.continue_button])
	screen.open_build_editor()
	await _capture_ui("build-editor", [screen.build_editor.save_button, screen.build_editor.cancel_button])
	screen.build_editor.close()
	screen.kennel_ui.selected_id = str(preset.selected_persistent_dog_ids[0])
	screen.open_kennel()
	await _capture_ui("kennel-initial", [screen.kennel_ui.back_button, screen.kennel_ui.build_button, screen.kennel_ui.dog_rename_button])
	check(screen.kennel_ui.details.text.contains("法术 ?") and screen.kennel_ui.details.text.contains("沉着 ?"), "Kennel conceals both unknown attributes")
	var selected: String = screen.kennel_ui.selected_id
	var before_dog: Dictionary = dogs[selected].duplicate(true)
	screen.kennel_ui.dog_name_input.text = "松饼"
	screen.kennel_ui._rename_individual()
	var renamed: Dictionary = screen.ownership.state_data().persistent_dogs[selected]
	check(renamed.display_name == "松饼" and renamed.base_stats == before_dog.base_stats and renamed.persistent_dog_id == selected and renamed.visual_seed == before_dog.visual_seed, "Rename preserves identity, attributes and appearance")
	screen.kennel_ui.close()
	screen._refresh_build_setup()
	check(screen.start_run(4242, screen.setup_ui.get_members()), "Individual Build starts actual Campaign: " + screen.validation_error)
	await _settle()
	check(screen.save_checkpoint(), "Initial map checkpoint commits Run then Meta: " + screen.save_error)
	check(screen.ownership.state_data().persistent_dogs[selected].active_run_token == screen.meta_run_token, "Deployment is recorded permanently")
	var saved: Dictionary = screen.run_store.inspect().snapshot
	await _reopen()
	check(screen.continue_saved_run(), "Fresh scene resumes actual individual Campaign: " + screen.save_status.text)
	await _settle()
	check(screen.run_state.party_members[0].stats_snapshot == saved.run.members[0].stats_snapshot, "Continue never rerolls birth attributes")
	check(screen.select_route_node(screen.run_state.route_graph.layers[0][0]), "Enter real first battle")
	await _stable(screen.battle)
	check(screen.save_checkpoint(), "Individual Battle checkpoint validates: " + screen.save_error)
	await _capture_ui("battle-unknown", [screen.save_button])
	var battle_saved: Dictionary = screen.run_store.inspect().snapshot
	await _reopen()
	check(screen.continue_saved_run(), "Reopen restores actual individual Battle: " + screen.save_status.text)
	await _settle()
	check(BattleSnapshot.capture(screen.battle) == battle_saved.battle, "Battle restore preserves business state and RNG")
	check(screen.request_abandon() and screen.confirm_abandon(), "Legal in-battle abandon archives participants")
	await _settle()
	check(screen.run_store.inspect().status == "CLOSED" and not screen._summary_pending, "Run closes only after individual and reward archives")
	await _capture_ui("run-summary", [screen.result_ui.restart_button, screen.result_ui.new_run_button])
	var after: Dictionary = screen.meta.state_data()
	screen._show_summary()
	check(after == screen.meta.state_data(), "Repeated Summary cannot repeat individual history or rest")
	check(screen.restart_same_seed(), "Return from Summary to setup")
	check(screen.builds.validate(screen.builds.selected_id()).is_empty(), "Abandon before any completed Battle leaves the original Build eligible")
	check(DogService.eligible_ids(screen.ownership.state_data()).size() == 4, "Zero-completed-Battle abandon leaves all four original dogs available")
	flow_observations = {"starter_count": dogs.size(), "persistent_ids": dogs.keys(), "legal_terminal": "ABANDONED", "valid_adventure": false,
		"scope": "ACTUAL_FORMAL_SCENE_AND_BATTLE_RESTART", "zero_battle_abandons": []}
	var roster_before: Dictionary = _roster_identity(screen.ownership.state_data())
	await _zero_battle_abandons("four-ready", roster_before, [], 4)
	await _verify_existing_rest(roster_before)
	screen.shutdown(); screen.free(); screen = null
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Individual flow releases every scene")
	var result: Dictionary = {"passed": failures.is_empty(), "checks": checks, "failures": failures, "observations": flow_observations}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(result, "\t")); file.close()
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)


func _default_build() -> bool:
	screen.open_build_editor()
	screen.build_editor.restore_default()
	var saved: bool = screen.build_editor.save_draft()
	check(saved, "Actual Build editor saves its default using current eligible permanent IDs")
	screen.build_editor.close()
	screen._refresh_build_setup()
	check(screen.builds.validate(screen.builds.selected_id()).is_empty(), "Actual default Build remains valid before the next real start")
	return saved and screen.builds.validate(screen.builds.selected_id()).is_empty()


func _roster_identity(kennel: Dictionary) -> Dictionary:
	var identities: Dictionary = {}
	for id: String in kennel.persistent_dogs:
		var dog: Dictionary = kennel.persistent_dogs[id]
		identities[id] = {"breed_template_id": dog.breed_template_id, "base_stats": dog.base_stats.duplicate(true),
			"generation_seed": dog.generation_seed, "generation_version": dog.generation_version,
			"generation_config_version": dog.generation_config_version, "visual_seed": dog.visual_seed}
	var shelter: Dictionary = {}
	for receipt: String in kennel.individual_receipts:
		if kennel.individual_receipts[receipt].get("kind") == "SHELTER": shelter[receipt] = kennel.individual_receipts[receipt].duplicate(true)
	return {"dogs": identities, "count": identities.size(), "individual_sequence": kennel.individual_sequence,
		"shelter_sequence": kennel.shelter_sequence, "shelter_receipts": shelter}


func _zero_battle_abandons(label: String, original: Dictionary, resting_ids: Array[String], expected_ready: int) -> void:
	for cycle: int in 4:
		if not _default_build(): return
		check(screen.start_run(6000 + cycle, screen.setup_ui.get_members()), "Real formal start enters a zero-Battle abandon cycle: " + label)
		await _settle()
		if screen.run_state == null: return
		var token: String = screen.meta_run_token
		var participants: Array[String] = []
		for member: RefCounted in screen.run_state.party_members: participants.append(member.persistent_dog_id)
		check(screen.run_state.completed_battles.is_empty() and not is_instance_valid(screen.battle), "Direct abandon cycle has neither a completed nor an active Battle")
		check(screen.request_abandon() and screen.confirm_abandon(), "Actual abandon command legally closes the zero-Battle Campaign")
		await _settle()
		var kennel: Dictionary = screen.ownership.state_data()
		check(screen.run_state.run_outcome == "ABANDONED" and not screen._summary_pending and screen.run_store.inspect().status == "CLOSED", "Zero-Battle abandon commits the terminal archive before Run closure")
		check(not kennel.individual_runs[token].valid_adventure and kennel.individual_runs[token].settled, "Zero-Battle abandon is settled without becoming an effective recovery adventure")
		check(_roster_identity(kennel) == original, "Repeated zero-Battle abandons never add dogs, IDs, stats, seeds or shelter receipts")
		for id: String in participants:
			check(kennel.persistent_dogs[id].life_status == "ALIVE" and kennel.persistent_dogs[id].active_run_token.is_empty() and kennel.persistent_dogs[id].rest_adventures_remaining == 0, "A returned zero-Battle abandon participant receives no new compulsory rest")
		for id: String in resting_ids:
			check(not participants.has(id) and kennel.persistent_dogs[id].rest_adventures_remaining == 1, "Zero-Battle abandon cannot advance an already resting nonparticipant")
		check(DogService.eligible_ids(kennel).size() == expected_ready, "Ready population stays unchanged after each direct abandon")
		flow_observations.zero_battle_abandons.append({"scenario": label, "cycle": cycle + 1, "run_token": token,
			"participants": participants, "resting_nonparticipants": resting_ids.duplicate(), "completed_battles": 0,
			"eligible_dogs": expected_ready, "roster": _roster_identity(kennel)})
		check(screen.restart_same_seed(), "Actual Summary restart returns to setup for the next direct abandon")
		await _settle()


func _verify_existing_rest(original: Dictionary) -> void:
	if not _default_build(): return
	var selected: Array[String] = []
	for member: RefCounted in screen.setup_ui.get_members(): selected.append(member.persistent_dog_id)
	check(screen.start_run(4242, screen.setup_ui.get_members()), "A real Campaign first establishes legitimate prior recovery")
	check(screen.select_route_node(screen.run_state.route_graph.layers[0][0]), "Prior-recovery fixture enters an actual Battle")
	await _stable(screen.battle)
	var engine: Node = screen.battle
	engine.debug_tools_enabled = true
	check(engine.debug_clear_battle(), "Explicit DEBUG_ASSISTED fixture submits an actual completed Battle receipt")
	for frame: int in 500:
		await process_frame
		if not is_instance_valid(screen.battle): break
	await _settle()
	check(screen.run_state.completed_battles.size() == 1 and screen.run_state.debug_assisted, "Prior recovery uses one actual explicitly assisted Battle receipt")
	if screen.run_state.run_phase == screen.run_state.RunPhase.SKILL_REWARD:
		check(screen.skip_reward() and screen.advance_room(), "Actual Battle reward returns through the standard route workflow")
	await _settle()
	check(screen.request_abandon() and screen.confirm_abandon(), "A Campaign with a completed Battle ends through legal abandon")
	await _settle()
	var kennel: Dictionary = screen.ownership.state_data()
	for id: String in selected:
		check(kennel.persistent_dogs[id].rest_adventures_remaining == 1, "Real valid adventure establishes one compulsory recovery for each survivor")
	check(DogService.eligible_ids(kennel).size() == 2 and _roster_identity(kennel) == original, "The actual prior adventure leaves the original reserve pair and creates no replacement dogs")
	flow_observations["existing_rest_fixture"] = {"resting_ids": selected.duplicate(), "completed_battles": 1,
		"outcome": screen.run_state.run_outcome, "sample_kind": "DEBUG_ASSISTED_ACTUAL_BATTLE_THEN_LEGAL_ABANDON"}
	check(screen.restart_same_seed(), "Prior valid adventure returns to setup before anti-rest-farming cycles")
	await _settle()
	await _zero_battle_abandons("existing-rest-pair", original, selected, 2)
	check(flow_observations.zero_battle_abandons.size() == 8, "Four direct abandons with four ready dogs and four with existing recovery complete through the real formal controller")


func _capture_ui(label: String, buttons: Array) -> void:
	for dimensions: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		root.size = dimensions
		await _settle()
		for button: Button in buttons:
			var bounds: Rect2 = button.get_global_rect()
			var available: Vector2 = button.get_viewport().get_visible_rect().size
			check(button.is_visible_in_tree() and bounds.position.x >= 0 and bounds.position.y >= 0 and bounds.end.x <= available.x and bounds.end.y <= available.y, "Individual UI visible: %s / %s" % [label, dimensions])
		if DisplayServer.get_name() != "headless":
			RenderingServer.force_draw()
			var captured: Image = root.get_texture().get_image()
			check(captured.save_png(report_path.get_base_dir().path_join("%s-%dx%d.png" % [label, dimensions.x, dimensions.y])) == OK, "Actual individual UI viewport screenshot")

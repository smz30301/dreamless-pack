extends "res://tests/stage14b_scenario_checks.gd"

var edge_case: String = ""
var edge_observations: Dictionary = {}


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--fixture="): sandbox = argument.trim_prefix("--fixture=")
		if argument.begins_with("--action="): action = argument.trim_prefix("--action=")
		if argument.begins_with("--case="): edge_case = argument.trim_prefix("--case=")
	if sandbox.is_empty() or action not in ["create", "resume"] or edge_case not in ["DEATH", "FLED", "PENDING_RECRUIT", "PENDING_REPLACE", "OLD1", "OLD2", "OLD3", "OLD4", "OLD4_BATTLE"]:
		check(false, "Explicit isolated individual edge arguments required"); _finish(); return
	DirAccess.make_dir_recursive_absolute(sandbox)
	if action == "create": await _create_edge()
	else: await _resume_edge()
	if is_instance_valid(screen): screen.shutdown(); screen.free(); screen = null
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Individual edge process releases all scene nodes")
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "case": edge_case, "action": action, "scope": "CONTROLLED_INDIVIDUAL_EDGE_INDEPENDENT_PROCESS", "natural_play_samples": 0, "observations": edge_observations}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(result, "\t")); file.close()
	print(JSON.stringify({"passed": failures.is_empty(), "checks": checks, "failures": failures, "case": edge_case, "action": action})); quit(0 if failures.is_empty() else 1)


func _begin_edge() -> bool:
	if edge_case.begins_with("OLD"):
		OS.set_environment("DOGDUNGEON_LEGACY_CHARACTER_FIXTURE", "1")
		OS.set_environment("DOGDUNGEON_LEGACY_MAP_FIXTURE", "1")
	screen = _fresh()
	var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
	preset.starting_skill_loadouts = [["heavy_blow", "arcane_bolt", ""], ["mend", "calm_rally", ""]]
	check(not screen.builds.save_preset(preset).is_empty(), "Individual edge uses existing researched legal Build")
	screen._refresh_build_setup()
	var started: bool = screen.start_run(42, screen.setup_ui.get_members())
	check(started, "Individual edge starts formal Campaign: " + screen.validation_error + " | " + screen.setup_ui.error_label.text)
	await _settle()
	return started


func _create_edge() -> void:
	if not await _begin_edge(): return
	if edge_case.begins_with("OLD"):
		if edge_case == "OLD4_BATTLE":
			await _first_battle()
			await _real_actions()
			var actor: Node = screen.battle.player_units[0]
			if actor.hp > 1: actor.take_damage(1)
			await _stable(screen.battle)
			check(actor.hp > 0 and actor.hp < actor.max_hp, "Historical Battle fixture retains controlled non-full live HP")
			check(screen.save_checkpoint(), "Historical stable Battle saves through its original template contract")
		_write_old_fixture(edge_case.trim_prefix("OLD").get_slice("_", 0).to_int())
		return
	match edge_case:
		"DEATH", "FLED":
			await _first_battle()
			var actor: Node = screen.battle.player_units[0]
			var id: String = screen.run_state.party_members[0].persistent_dog_id
			if edge_case == "DEATH":
				# Controlled damage uses the real death API, occupancy cleanup and permanent checkpoint pipeline.
				actor.take_damage(actor.hp)
				screen.battle._resolve_battlefield_change()
			else: actor.add_stress(20, "CONTROLLED_INDIVIDUAL_EDGE")
			await _stable(screen.battle)
			await _settle()
			check(screen.save_checkpoint(), "Death or flee commits through real safe checkpoint: " + screen.save_error)
			check(screen.ownership.get_individuals()[id].life_status == ("DEAD" if edge_case == "DEATH" else "MISSING"), "Safe checkpoint persists exact permanent death or missing life state")
		"PENDING_RECRUIT":
			await _walk_to_shop()
			check(screen.choose_shop_product("HIRE_COMPANION"), "Real shop opens pending candidate transaction")
			var plan: Dictionary = screen.recruitment_model.get_offer()
			check(screen.select_recruit_candidate(plan.candidates[0].candidate_id), "Real candidate is selected before independent restart")
		"PENDING_REPLACE":
			await _walk_to_rescue()
			await _managed_battle(CampaignFixture.new())
			await _accept_source()
			check(screen.finish_utility_node(), "Actual rescued permanent dog joins before full-party journey")
			await _chapter(false, "D")
			check(screen.run_state.living_members().size() == 4 and screen.continue_chapter(), "Actual rescue and shop recruitment fill four slots before Chapter2")
			var route: Array[String] = []
			var helper := CampaignFixture.new()
			for id: String in screen.run_state.route_graph.layers[0]:
				route = helper.path(screen.run_state.route_graph, id, true, false, 2)
				if not route.is_empty(): break
			check(not route.is_empty(), "Real connected Chapter2 route reaches replacement event")
			for id: String in route:
				await helper.visit(self, screen, id)
				var node: RefCounted = screen.run_state.route_graph.get_node(id)
				if is_instance_valid(screen.battle): await _managed_battle(helper)
				elif node.node_type == 5:
					check(screen.choose_event("INVITE_COMPANION"), "Actual event opens full-party replacement")
					var plan: Dictionary = screen.recruitment_model.get_offer()
					check(screen.select_recruit_candidate(plan.candidates[0].candidate_id) and screen.select_dismissed_member(screen.run_state.active_party_member_ids[-1]), "Pending replacement identifies exact candidate and dismissed dog")
					break
				else: await helper.utility(self, screen, node, true, false)
	await _settle()
	if edge_case in ["PENDING_RECRUIT", "PENDING_REPLACE"]:
		await _capture_ui("recruit-" + edge_case.to_lower(), [screen.recruitment_ui.confirm_button, screen.recruitment_ui.cancel_button])
	check(screen.save_checkpoint(), "Independent edge create commits full active state: " + screen.save_error)
	proof = {"snapshot": Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle) if is_instance_valid(screen.battle) else {}), "meta": screen.meta.state_data(), "token": screen.meta_run_token}
	_write_proof()


func _resume_edge() -> void:
	var file := FileAccess.open(sandbox.path_join("proof.json"), FileAccess.READ)
	if file == null: check(false, "Independent edge proof exists"); return
	proof = Codec.new().decode(JSON.parse_string(file.get_as_text())); file.close()
	screen = _fresh()
	var record: Dictionary = screen.run_store.inspect()
	check(record.get("status") == "ACTIVE", "Independent edge reads valid active storage: " + screen.run_store.error_message)
	if record.get("status") != "ACTIVE": return
	var saved: Dictionary = record.snapshot
	var continued: bool = screen.continue_saved_run()
	check(continued, "Independent edge continues through formal restore: " + screen.save_status.text)
	if not continued: return
	await _settle()
	var live: Dictionary = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle) if is_instance_valid(screen.battle) else {})
	check(live == saved, "Independent edge restores exact saved business state")
	check(Validator.validate(live).is_empty(), "Independent edge restores a fully valid pure-value Campaign snapshot")
	check(screen.meta.state_data().meta_version == 2 and screen.run_state.uses_individuals(), "Independent edge remains formal permanent individual mode")
	if edge_case.begins_with("OLD"):
		check(screen.meta.research_points() == int(proof.meta.currency.research_points), "Legacy migration preserves exact Research currency")
		for index: int in screen.run_state.party_members.size():
			var member: RefCounted = screen.run_state.party_members[index]
			check(member.stats_snapshot == proof.template_stats[index] and member.persistent_dog_snapshot.generation_version == 0, "Legacy active member keeps original fixed attributes without reroll")
		if edge_case == "OLD4_BATTLE": await _verify_old_battle(live)
	else:
		check(screen.meta.state_data() == proof.meta, "Ordinary edge restore duplicates no permanent transaction")
		if edge_case in ["DEATH", "FLED"]:
			var member: RefCounted = screen.run_state.party_members[0]
			var dog: Dictionary = screen.ownership.get_individuals()[member.persistent_dog_id]
			check(dog.life_status == ("DEAD" if edge_case == "DEATH" else "MISSING"), "Independent process preserves committed permanent life state")
			check(screen.battle.player_units.size() == 1, "Dead or fled dog stays outside active Battle roster")
			var turn: int = screen.battle.turn_serial
			screen.battle._on_end_turn_pressed(); await _stable(screen.battle)
			check(screen.battle.turn_serial > turn, "Remaining actual Battle continues after permanent loss")
		else:
			var before: Dictionary = screen.run_state.supply.export_data()
			var count: int = screen.run_state.party_members.size()
			var candidate: Dictionary = screen.recruitment_model._candidate(screen.recruitment_model.pending_candidate_id)
			var offered_ids: Array[String] = []
			for offered: Dictionary in screen.recruitment_model.get_offer().candidates:
				var offered_id: String = offered.persistent_dog.persistent_dog_id
				offered_ids.append(offered_id)
				check(not screen.ownership.get_individuals().has(offered_id), "A merely viewed or selected cached candidate is not a permanently owned dog")
			var dismissed_id: String = screen.recruitment_model.pending_dismissed_member_id
			var dismissed_dog: String = ""
			if not dismissed_id.is_empty(): dismissed_dog = screen.recruitment_model._active_member(dismissed_id).persistent_dog_id
			check(not candidate.is_empty() and screen.confirm_recruitment() and not screen.confirm_recruitment(), "Independent pending recruitment or replacement confirms exactly once")
			var member: RefCounted = screen.run_state.party_members.back()
			check(screen.run_state.party_members.size() == count + 1 and member.persistent_dog_id == candidate.persistent_dog.persistent_dog_id and member.stats_snapshot == candidate.stats_snapshot, "Independent confirmation preserves exact candidate identity and attributes")
			check(screen.ownership.get_individuals().has(member.persistent_dog_id), "Confirmed individual enters permanent kennel exactly once")
			for offered_id: String in offered_ids:
				check(screen.ownership.get_individuals().has(offered_id) == (offered_id == member.persistent_dog_id), "Only the one confirmed candidate becomes owned; declined alternatives remain outside the kennel")
			edge_observations["candidate_ownership"] = {"offered_ids": offered_ids, "confirmed_id": member.persistent_dog_id}
			if edge_case == "PENDING_REPLACE":
				check(screen.ownership.get_individuals()[dismissed_dog].life_status == "MISSING" and screen.run_state.living_members().size() == 4, "Full-party confirmation makes original dismissed dog missing and keeps four active")
				await _finish_replacement(dismissed_dog)
			else: check(screen.run_state.supply.currency == before.currency - 5, "Shop companion costs exactly original five currency")
	if not screen._is_finished(): check(screen.save_checkpoint(), "Independent edge continues with a valid new checkpoint: " + screen.save_error)


func _write_old_fixture(version: int) -> void:
	var snapshot: Dictionary = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle) if is_instance_valid(screen.battle) else {})
	if edge_case == "OLD4_BATTLE":
		check(not snapshot.battle.is_empty() and snapshot.battle.version == 1, "Historical schema fixture contains a genuine template-only Battle stable point")
	snapshot.run_save_version = version
	snapshot.run.state.erase("damage_profile")
	snapshot.run.state.erase("individual_run_token")
	snapshot.run.state.survival_rules_version = version - 1
	if version < 4:
		snapshot.run.state.recruit_opportunities = {}
		snapshot.run.state.active_recruitment_source = ""
	var template_stats: Array = []
	for member: Dictionary in snapshot.run.members:
		template_stats.append(member.stats_snapshot.duplicate(true))
		member.erase("persistent_dog_snapshot")
		if version == 1:
			for key: String in ["injuries", "injury_battle_ids", "injury_history"]: member.erase(key)
	DirAccess.make_dir_recursive_absolute(screen.run_store.directory)
	var current: Dictionary = screen.run_store.inspect()
	var sequence: int = int(current.sequence) + 1
	var record := {"status": "ACTIVE", "campaign_id": screen.meta_run_token, "snapshot": snapshot, "sequence": sequence, "saved_at_unix": int(Time.get_unix_time_from_system())}
	var payload: String = JSON.stringify(Codec.new().encode(record))
	var envelope := {"storage_version": 1, "payload": payload, "sha256": payload.sha256_text()}
	var file := FileAccess.open(screen.run_store.directory.path_join("%020d.json" % sequence), FileAccess.WRITE)
	check(file != null, "Create isolated historical schema fixture")
	if file != null: file.store_string(JSON.stringify(envelope)); file.close()
	proof = {"meta": screen.meta.state_data(), "token": screen.meta_run_token, "old_version": version, "template_stats": template_stats, "old_snapshot": snapshot.duplicate(true)}
	_write_proof()


func _verify_old_battle(live: Dictionary) -> void:
	var original: Dictionary = proof.old_snapshot.battle
	check(not original.is_empty() and original.version == 1 and live.battle.version == 2, "Independent formal migration upgrades the existing historical Battle identity contract")
	var before: Dictionary = _legacy_battle_values(original)
	var after: Dictionary = _legacy_battle_values(live.battle)
	check(before == after, "Historical Battle migration preserves every original HP/stat/AP/position/status/card/diagnostic value")
	check(live.battle.initiative_rng == original.initiative_rng and live.battle.deck.rng_state == original.deck.rng_state and live.battle.deck.rng_seed == original.deck.rng_seed, "Independent historical Battle migration preserves exact initiative and deck RNG")
	var identities: Array[String] = []
	for member: RefCounted in screen.run_state.party_members:
		var expected: String = "DOG_LEGACY_" + (proof.token + "|" + member.run_member_id).sha256_text().substr(0, 32)
		var dog: Dictionary = screen.ownership.get_individuals().get(expected, {})
		check(member.persistent_dog_id == expected and dog.get("persistent_dog_id") == expected and dog.get("base_stats") == member.stats_snapshot and not identities.has(expected), "Historical Run member receives the deterministic same-ID permanent archive exactly once")
		check(not dog.is_empty() and dog.generation_version == 0 and dog.reveal_mask == 0 and dog.reveal_progress == 0, "New historical identity keeps truthful legacy generation and unrevealed fixed potential")
		identities.append(expected)
	for initial: Dictionary in live.battle.state.run_initial_members:
		var expected: String = "DOG_LEGACY_" + (proof.token + "|" + initial.run_member_id).sha256_text().substr(0, 32)
		check(initial.persistent_dog_id == expected and initial.persistent_dog_snapshot.persistent_dog_id == expected, "Historical Battle initial-member references use the same deterministic permanent identity")
	var engine: Node = screen.battle
	var serial: int = engine.turn_serial
	engine.enemy_turn_delay = 0.001
	engine._on_end_turn_pressed()
	await _stable(engine)
	check(engine.turn_serial > serial and engine.deck.validate_deck_integrity(), "Migrated historical Battle advances a genuine legal turn in the independent formal process")
	check(screen.save_checkpoint() and screen.run_store.inspect().snapshot.run_save_version == Snapshot.RUN_SAVE_VERSION, "Continued historical Battle commits its latest individual schema through normal storage")
	check(screen.run_state.damage_profile == preload("res://data/balance/balance_data_service.gd").damage_profile(true), "Continued historical Battle retains its original damage semantics")
	edge_observations["legacy_battle"] = {"original": original, "migrated": live.battle, "permanent_ids": identities,
		"continued_turn_serial": engine.turn_serial, "run_token": proof.token}


func _legacy_battle_values(value: Dictionary) -> Dictionary:
	var result: Dictionary = value.duplicate(true)
	result.version = 1
	_strip_new_identity(result)
	return result


func _strip_new_identity(value: Variant) -> void:
	if value is Array:
		for item: Variant in value: _strip_new_identity(item)
	elif value is Dictionary:
		value.erase("persistent_dog_snapshot")
		value.erase("persistent_dog_id")
		for key: Variant in value: _strip_new_identity(value[key])


func _finish_replacement(dismissed_dog: String) -> void:
	var missing: Dictionary = screen.ownership.get_individuals()[dismissed_dog]
	var born: Dictionary = {}
	for member: RefCounted in screen.run_state.party_members: born[member.persistent_dog_id] = member.persistent_dog_snapshot.duplicate(true)
	check(screen.finish_utility_node(), "Confirmed replacement exits the actual Event room")
	await _settle()
	check(screen.run_state.run_phase == screen.run_state.RunPhase.ROUTE_SELECTION and screen.request_retreat() and screen.confirm_retreat(), "Replaced party ends the real effective Campaign through legal retreat")
	await _settle()
	check(screen.run_state.run_outcome == "RETREATED" and not screen._summary_pending and screen.run_store.inspect().status == "CLOSED", "Replacement Campaign finalizes both permanent ledgers before closure")
	var kennel: Dictionary = screen.ownership.state_data()
	check(kennel.persistent_dogs[dismissed_dog].life_status == "MISSING" and kennel.persistent_dogs[dismissed_dog].missing_record == missing.missing_record and kennel.persistent_dogs[dismissed_dog].history.dismissed == 1, "Original replaced individual stays missing after Run end with its exact once-only dismissal receipt")
	var participants: Array[Dictionary] = []
	var late_joiners: int = 0
	for member: RefCounted in screen.run_state.party_members:
		var dog: Dictionary = kennel.persistent_dogs[member.persistent_dog_id]
		var actual_battles: int = 0
		for battle: Dictionary in screen.run_state.completed_battles:
			if battle.get("party_states", []).any(func(row: Dictionary) -> bool: return row.get("run_member_id") == member.run_member_id): actual_battles += 1
		check(dog.history.runs == 1 and dog.history.battles == actual_battles, "Individual permanent history counts only Battles that this exact member actually participated in")
		check(dog.base_stats == born[member.persistent_dog_id].base_stats and dog.generation_seed == born[member.persistent_dog_id].generation_seed and dog.visual_seed == born[member.persistent_dog_id].visual_seed, "Recruitment, replacement and retreat never alter individual birth facts")
		if member.is_alive and member.departure_reason.is_empty():
			check(dog.life_status == "ALIVE" and dog.active_run_token.is_empty() and dog.rest_adventures_remaining == 1, "Every returned current or mid-Run recruited survivor receives compulsory recovery")
		if member.source != "INITIAL":
			late_joiners += 1
			check(actual_battles < screen.run_state.completed_battles.size(), "Mid-Run recruits receive no credit for earlier Battles before joining")
		participants.append({"dog_id": member.persistent_dog_id, "member_id": member.run_member_id, "source": member.source,
			"actual_battles": actual_battles, "permanent_battles": dog.history.battles, "life_status": dog.life_status,
			"rest_adventures_remaining": dog.rest_adventures_remaining, "history": dog.adventure_history.duplicate(true)})
	check(late_joiners == 3 and participants.size() == 5, "The real replacement journey includes rescue, paid shop and Event recruits plus two initial members")
	var permanent: Dictionary = screen.meta.state_data()
	screen._show_summary(); screen._show_summary()
	check(screen.meta.state_data() == permanent, "Repeated replacement Summary never returns missing dogs or repeats rest and history")
	edge_observations["replacement_terminal"] = {"outcome": screen.run_state.run_outcome, "run_token": screen.meta_run_token,
		"completed_battles": screen.run_state.completed_battles.size(), "dismissed_dog_id": dismissed_dog,
		"missing_record": missing.missing_record, "participants": participants, "flows": ["D", "E"]}

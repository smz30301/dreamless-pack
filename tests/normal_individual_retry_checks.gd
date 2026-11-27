extends "res://tests/normal_individual_survival_checks.gd"

const Ownership = preload("res://meta/character_ownership_manager.gd")
const SourceModel = preload("res://run/recruitment_opportunity_model.gd")
var retry_observations: Dictionary = {}

class CountingOwnership extends "res://meta/character_ownership_manager.gd":
	var open_calls: int = 0
	func open() -> bool:
		open_calls += 1
		return super.open()


func _run() -> void:
	root.size = Vector2i(1152, 648)
	await _battle_transactions()
	await _progression_guards()
	for fault: String in ["before_write", "after_commit", "meta"]: await _recruit_transaction(fault)
	await _shop_guard()
	if is_instance_valid(screen): screen.shutdown(); screen.free(); screen = null
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "All real retry scenes and Battles release their nodes")
	var result: Dictionary = {"passed": failures.is_empty(), "checks": checks, "failures": failures,
		"scope": "ACTUAL_CONTROLLER_BATTLE_AND_ISOLATED_FILESYSTEM_FAILURES", "observations": retry_observations}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(result, "\t", false)); file.close()
	print(JSON.stringify({"passed": failures.is_empty(), "checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)


func _block_meta() -> void:
	check(DirAccess.make_dir_absolute(screen.meta.store.save_path + ".tmp") == OK, "An isolated empty directory blocks the real Meta temporary-file write")


func _unblock_meta() -> void:
	check(DirAccess.remove_absolute(screen.meta.store.save_path + ".tmp") == OK, "Remove only the test-owned empty Meta failure directory")


func _battle_transactions() -> void:
	await _new_sandbox("battle-transactions")
	if not _select_available_build(): return
	check(screen.start_run(4242, screen.setup_ui.get_members()), "Transaction fixture starts the real individual Campaign")
	await _settle()
	check(screen.save_checkpoint(), "Persist the initial map before fault injection")
	var before: Dictionary = screen.run_store.inspect()
	var permanent: Dictionary = screen.meta.state_data()
	check(screen.run_state.supply.grant("RUN_FAILURE_FIXTURE", "CONTROLLED_FIXTURE", 1, 0), "A recorded supply grant makes the next Run checkpoint distinct")
	screen.run_store.fault_at = "before_write"
	var node: String = screen.run_state.route_graph.layers[0][0]
	check(not screen.select_route_node(node), "Failed Run-first persistence prevents entering the selected room")
	check(screen._individual_sync_pending and screen.run_state.run_phase == screen.run_state.RunPhase.ROUTE_SELECTION and not is_instance_valid(screen.battle), "Run failure retains the map and blocks individual progression")
	check(screen.run_store.inspect() == before and screen.meta.state_data() == permanent, "Run write failure changes neither committed Run generation nor Meta")
	screen.run_store.fault_at = ""
	check(screen.save_checkpoint() and not screen._individual_sync_pending, "Run retry clears the pending transaction only after durable persistence")
	check(screen.select_route_node(node), "Successful retry permits the original actual Battle")
	await _stable(screen.battle)
	var engine: Node = screen.battle
	TurnFixture.new().force_turn(engine, engine.player_units[0])
	await _stable(engine)
	check(screen.save_checkpoint(), "Persist an actual player-turn Battle baseline")
	var counter := CountingOwnership.new(screen.meta.store)
	screen.ownership = counter
	var meta_hash: String = FileAccess.get_sha256(screen.meta.store.save_path)
	var meta_revision: int = screen.meta.state_data().revision
	var modified_at: int = FileAccess.get_modified_time(screen.meta.store.save_path)
	var actor: Node = engine.player_units[0]
	actor.ap = maxi(0, actor.ap - 1)
	actor.take_damage(1)
	engine._resolve_battlefield_change()
	await _stable(engine)
	check(actor.hp > 0 and screen.save_checkpoint(), "AP use and positive-HP damage still persist the complete Battle Run snapshot")
	check(counter.open_calls == 0, "Battle checkpoints with no permanent facts avoid every Meta ownership reload")
	check(screen.meta.state_data().revision == meta_revision and FileAccess.get_sha256(screen.meta.store.save_path) == meta_hash and FileAccess.get_modified_time(screen.meta.store.save_path) == modified_at, "No-event Battle save preserves exact Meta bytes, revision and file timestamp")
	check(screen.save_checkpoint() and counter.open_calls == 0, "Identical timer checkpoints also bypass redundant individual synchronization")
	var victim: Node = engine.player_units[1]
	var dead_id: String = ""
	for member: RefCounted in screen.run_state.party_members:
		if member.run_member_id == String(victim.name): dead_id = member.persistent_dog_id
	permanent = screen.meta.state_data()
	var cached: Dictionary = screen._last_individual_facts.duplicate(true)
	_block_meta()
	victim.take_damage(victim.hp)
	engine._resolve_battlefield_change()
	TurnFixture.new().force_turn(engine, engine.player_units[0])
	await _stable(engine)
	check(not screen.save_checkpoint(), "A genuine HP-zero death cannot report saved while its real Meta write is blocked")
	check(counter.open_calls > 0 and screen._last_individual_facts == cached, "Death requires synchronization and a failed write never advances the permanent-fact cache")
	check(screen._individual_sync_pending and engine.get_meta("individual_commit_blocked", false) and not engine._can_player_act() and engine.end_turn_button.disabled, "Uncommitted permanent death blocks actual Battle input and End Turn")
	var serial: int = engine.turn_serial
	engine._on_end_turn_pressed()
	engine.debug_tools_enabled = true
	check(engine.turn_serial == serial and not engine.debug_clear_battle(), "Blocked Battle cannot advance a turn or clear enemies through debug input")
	check(screen.meta.state_data() == permanent and screen.run_store.inspect().snapshot.battle.units.any(func(unit: Dictionary) -> bool: return unit.kind == "PLAYER" and unit.state.hp == 0), "Run journal retains the real death while failed Meta keeps its prior complete snapshot")
	_unblock_meta()
	check(screen.save_checkpoint() and not screen._individual_sync_pending and engine._can_player_act(), "Successful death retry commits before restoring real Battle control")
	var dead: Dictionary = screen.ownership.state_data().persistent_dogs[dead_id]
	check(dead.life_status == "DEAD" and dead.history.deaths == 1 and not dead.death_record.is_empty(), "Death retry creates exactly one permanent death and one immutable receipt")
	permanent = screen.meta.state_data()
	check(screen.save_checkpoint() and screen.save_checkpoint() and screen.meta.state_data() == permanent, "Repeated death checkpoints cannot duplicate death history")
	await _reopen()
	check(screen.continue_saved_run(), "Fresh real scene restores the journal containing the committed permanent death")
	await _settle()
	check(screen.ownership.state_data().persistent_dogs[dead_id] == dead, "Fresh-scene retry preserves the complete death record and count")
	engine = screen.battle
	var runner: Node = engine.player_units[0]
	var missing_id: String = ""
	for member: RefCounted in screen.run_state.party_members:
		if member.run_member_id == String(runner.name): missing_id = member.persistent_dog_id
	_block_meta()
	TurnFixture.new().force_turn(engine, runner)
	for attempt: int in 4:
		if not is_instance_valid(runner) or runner.fled: break
		runner.add_stress(6, "CONTROLLED_BREAKDOWN_META_FAILURE")
		await _settle()
	for frame: int in 500:
		await process_frame
		if not is_instance_valid(screen.battle): break
	check(screen.run_state.run_outcome == "DEFEAT" and screen._summary_pending and screen._individual_sync_pending, "Actual final-member flee waits in terminal transaction failure")
	check(screen.run_store.inspect().status == "ACTIVE" and not screen.ownership.state_data().persistent_dogs[missing_id].life_status == "MISSING", "Failed terminal Meta never closes the recovery journal or half-commits missing status")
	check(not screen.restart_same_seed(), "Pending terminal write cannot escape to a new Campaign")
	_unblock_meta()
	var backup_block: String = screen.meta.store.save_path + ".bak.tmp"
	check(DirAccess.make_dir_absolute(backup_block) == OK, "Inject isolated recovery-backup copy failure before Run closure")
	screen._show_summary()
	check(screen._summary_pending and screen.run_store.inspect().status == "ACTIVE", "Recovery-backup failure retains the terminal active journal after permanent ledgers commit")
	var missing: Dictionary = screen.ownership.state_data().persistent_dogs[missing_id]
	check(missing.life_status == "MISSING" and missing.history.fled == 1 and not missing.missing_record.is_empty(), "Terminal retry creates exactly one actual flee record")
	permanent = screen.meta.state_data()
	screen._show_summary()
	check(screen.meta.state_data() == permanent and screen._summary_pending, "Repeated backup retry cannot duplicate death, missing, terminal history or reward identity")
	check(DirAccess.remove_absolute(backup_block) == OK, "Remove only the test-owned empty recovery-backup failure directory")
	screen._show_summary()
	check(not screen._summary_pending and not screen._individual_sync_pending and screen.run_store.inspect().status == "CLOSED", "Only a verified current Meta recovery copy permits terminal Run closure")
	var token: String = screen.meta_run_token
	permanent = screen.meta.state_data()
	var final_dead: Dictionary = screen.ownership.state_data().persistent_dogs[dead_id]
	check(final_dead.death_record == dead.death_record and final_dead.history.deaths == 1, "Terminal Battle observation preserves the immutable prior death receipt and count")
	check(not screen.meta.reward(token).is_empty() and permanent.kennel_data.individual_runs[token].settled and permanent.kennel_data.processed_runs.has(token), "Closed Run preserves its RP reward identity and both permanent history ledgers")
	check(FileAccess.get_sha256(screen.meta.store.save_path) == FileAccess.get_sha256(screen.meta.store.save_path + ".bak"), "CLOSED boundary recovery backup contains the exact final permanent snapshot")
	var damaged := FileAccess.open(screen.meta.store.save_path, FileAccess.WRITE)
	damaged.store_string("{controlled-corrupt-final-meta"); damaged.close()
	await _reopen()
	await _settle()
	check(screen.meta.state_data() == permanent, "Normal Meta .bak recovery after CLOSED preserves all terminal facts, balances and RP reward receipts")
	check(screen.ownership.state_data().persistent_dogs[dead_id] == final_dead and screen.ownership.state_data().persistent_dogs[missing_id] == missing, "Recovery never resurrects a permanent death or returns the missing dog")
	check(screen.run_store.inspect().status == "CLOSED" and not screen.continue_saved_run(), "Recovered closed Campaign cannot replay terminal transactions")
	retry_observations["battle_terminal"] = {"dead_id": dead_id, "missing_id": missing_id, "death": final_dead, "missing": missing,
		"run_token": token, "closed_meta": permanent, "meta_cache_skipped_reloads": true}


func _open_source(fault: String) -> bool:
	await _new_sandbox("recruit-" + fault)
	if not _select_available_build(): return false
	check(screen.start_run(42, screen.setup_ui.get_members()), "Recruit failure fixture starts a formal individual Campaign")
	var state: RefCounted = screen.run_state
	var route: Array[String] = _route_to_kind(5)
	check(not route.is_empty(), "Controlled source fixture follows existing Event route edges")
	if route.is_empty(): return false
	for id: String in route:
		check(state.select_route_node(id), "Controlled room-setup fixture follows a genuine route edge")
		if id != route.back(): state.route_graph.complete_current_node(); state.run_phase = state.RunPhase.ROUTE_SELECTION
	check(state.supply.grant("RETRY_SOURCE_FIXTURE", "CONTROLLED_ROOM_SETUP", 10, 10), "Controlled source setup funds the original unchanged invitation cost")
	check(screen._open_selected_room({}) and screen.choose_event("INVITE_COMPANION"), "Actual Event model opens its original invitation UI")
	await _settle()
	var offer: Dictionary = screen.recruitment_model.get_offer()
	check(not offer.candidates.is_empty() and screen.select_recruit_candidate(offer.candidates[0].candidate_id), "Actual source selects its stable cached individual candidate")
	await _settle()
	check(screen.save_checkpoint(), "Persist candidate selection before injecting the recruitment failure")
	return true


func _progression_guards() -> void:
	await _new_sandbox("reward-and-rations")
	if not _select_available_build(): return
	check(screen.start_run(4242, screen.setup_ui.get_members()) and screen.select_route_node(screen.run_state.route_graph.layers[0][0]), "Progression guard starts and enters an actual Battle")
	await _stable(screen.battle)
	var engine: Node = screen.battle
	engine.debug_tools_enabled = true
	check(engine.debug_clear_battle(), "Explicit assisted fixture completes a genuine Battle result")
	for frame: int in 500:
		await process_frame
		if not is_instance_valid(screen.battle): break
	await _settle()
	check(screen.run_state.run_phase == screen.run_state.RunPhase.SKILL_REWARD and screen.skip_reward(), "Actual Battle reward resolves through its original skip command")
	screen.run_store.fault_at = "before_write"
	check(not screen.advance_room() and screen._individual_sync_pending and screen.run_state.run_phase == screen.run_state.RunPhase.SKILL_REWARD, "Failed reward checkpoint cannot advance to the map")
	screen.run_store.fault_at = ""
	check(screen.save_checkpoint() and screen.advance_room(), "Reward checkpoint retry releases the original map transition")
	await _settle()
	check(screen.run_state.supply.spend("RATION_GUARD_FIXTURE", "CONTROLLED_FIXTURE", screen.run_state.supply.food - 1, 0), "Recorded controlled supply use creates a real one-ration shortage")
	check(not screen.run_state.completed_node_ids.is_empty(), "The real completed Battle supplies the next reachable ration edge")
	if screen.run_state.completed_node_ids.is_empty(): return
	var current: RefCounted = screen.run_state.route_graph.get_node(screen.run_state.completed_node_ids.back())
	var next: String = current.next_node_ids[0]
	check(screen.select_route_node(next) and screen.ration_model.pending(), "The next connected room opens actual ration allocation")
	check(screen.select_ration_member(screen.run_state.living_members()[0].run_member_id), "One available ration is allocated through the real model")
	await _settle()
	var supply: Dictionary = screen.run_state.supply.export_data()
	var phase: int = screen.run_state.run_phase
	screen.run_store.fault_at = "before_write"
	check(not screen.confirm_rations() and screen._individual_sync_pending, "Ration confirmation waits for its Run-first checkpoint")
	check(screen.run_state.supply.export_data() == supply and screen.run_state.run_phase == phase and screen.ration_model.pending(), "Failed ration checkpoint consumes nothing and retains the exact pending room")
	screen.run_store.fault_at = ""
	check(screen.save_checkpoint() and screen.confirm_rations() and not screen.ration_model.pending(), "Ration retry consumes and enters the same connected room once")
	check(not screen.confirm_rations(), "A completed ration transaction cannot be confirmed twice")
	retry_observations["progression_guards"] = {"reward_transition_blocked": true, "ration_transition_blocked": true, "ration_target": next}


func _shop_guard() -> void:
	await _new_sandbox("shop-guard")
	if not _select_available_build(): return
	check(screen.start_run(42, screen.setup_ui.get_members()), "Shop guard starts an actual individual Campaign")
	var state: RefCounted = screen.run_state
	var route: Array[String] = _route_to_kind(6)
	check(not route.is_empty(), "Controlled shop setup follows a connected real route")
	if route.is_empty(): return
	for id: String in route:
		check(state.select_route_node(id), "Controlled shop setup follows an existing route edge")
		if id != route.back(): state.route_graph.complete_current_node(); state.run_phase = state.RunPhase.ROUTE_SELECTION
	check(state.supply.grant("SHOP_GUARD_FIXTURE", "CONTROLLED_ROOM_SETUP", 0, 10), "Controlled shop fixture funds the unchanged real product price")
	check(screen._open_selected_room({}) and screen.choose_shop_product("FOOD_PACK"), "Actual shop opens its normal food-pack confirmation")
	await _settle()
	var supply: Dictionary = state.supply.export_data()
	var stock: Dictionary = state.shop_inventories.duplicate(true)
	var quote: Dictionary = screen.shop_model.pending.duplicate(true)
	screen.run_store.fault_at = "before_write"
	check(not screen.confirm_shop_purchase() and screen._individual_sync_pending, "Paid shop confirmation cannot bypass failed Run persistence")
	check(state.supply.export_data() == supply and state.shop_inventories == stock and state.shop_purchase_history.is_empty() and screen.shop_model.pending == quote, "Failed shop checkpoint retains resources, stock and exact pending quote")
	screen.run_store.fault_at = ""
	check(screen.save_checkpoint() and screen.confirm_shop_purchase() and not screen.confirm_shop_purchase(), "Shop retry makes the original purchase exactly once")
	check(state.supply.currency == supply.currency - int(quote.price) and state.supply.food == supply.food + 4 and state.shop_purchase_history.size() == 1, "Successful retry charges the original price and grants one pack")
	retry_observations["shop_guard"] = {"quote": quote, "supply_before": supply, "supply_after": state.supply.export_data()}


func _recruit_transaction(fault: String) -> void:
	if not await _open_source(fault): return
	var source: Dictionary = SourceModel.current(screen.run_state)
	var plan: Dictionary = screen.recruitment_model.get_offer()
	var candidate_id: String = plan.candidates[0].persistent_dog.persistent_dog_id
	var supply: Dictionary = screen.run_state.supply.export_data()
	var permanent: Dictionary = screen.meta.state_data()
	if fault == "meta": _block_meta()
	else: screen.run_store.fault_at = fault
	check(not screen.confirm_recruitment(), "Formal confirm reports incomplete persistence under injected " + fault)
	check(screen._individual_sync_pending and screen._recruit_sync_pending and not screen.finish_utility_node(), "Incomplete recruitment prevents room progression")
	check(screen.run_state.party_members.size() == 3 and screen.run_state.party_members[-1].persistent_dog_id == candidate_id, "Local transaction creates exactly the cached individual once")
	var charged: Dictionary = screen.run_state.supply.export_data()
	check(charged.food == supply.food - int(source.cost.food) and charged.currency == supply.currency - int(source.cost.currency), "Local transaction charges the unchanged source price once")
	check(not screen.confirm_recruitment() and screen.run_state.supply.export_data() == charged and screen.run_state.party_members.size() == 3, "Repeated confirmation while blocked cannot repeat costs or individual creation")
	check(screen.meta.state_data() == permanent and not screen.ownership.state_data().persistent_dogs.has(candidate_id), "Failed Run or Meta commit never half-adds the candidate to the permanent kennel")
	var disk_members: int = screen.run_store.inspect().snapshot.run.members.size()
	check(disk_members == (2 if fault == "before_write" else 3), "Disk journal accurately reflects the injected pre-write or post-commit boundary")
	if fault == "meta": _unblock_meta()
	else: screen.run_store.fault_at = ""
	check(screen.save_checkpoint() and not screen._individual_sync_pending and not screen._recruit_sync_pending, "Save retry completes the exact paid recruitment and releases progression")
	var token: String = screen.meta_run_token
	var kennel: Dictionary = screen.ownership.state_data()
	check(kennel.persistent_dogs.size() == 5 and kennel.persistent_dogs.has(candidate_id) and kennel.processed_recruitments[token].size() == 1, "Retry archives exactly one new permanent dog and recruitment receipt")
	check(screen.run_state.supply.export_data() == charged and screen.recruitment_model.get_offer() == plan, "Retry preserves charged resources and birth attributes without reroll")
	permanent = screen.meta.state_data()
	await _reopen()
	check(screen.continue_saved_run(), "Fresh scene restores the paid source transaction after retry")
	await _settle()
	check(screen.meta.state_data() == permanent and screen.run_state.supply.export_data() == charged and not screen.confirm_recruitment(), "Fresh replay cannot repeat permanent identity, costs or reward receipts")
	check(screen.finish_utility_node(), "Successful retry returns through the actual source exit")
	retry_observations["recruit_" + fault] = {"candidate_id": candidate_id, "supply_before": supply, "supply_after": charged,
		"source_cost": source.cost, "permanent_dog": kennel.persistent_dogs[candidate_id], "run_token": token,
		"path_kind": "CONTROLLED_ROOM_SETUP_ACTUAL_EVENT_AND_RECRUITMENT_TRANSACTION"}

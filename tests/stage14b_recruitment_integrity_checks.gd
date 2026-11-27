extends "res://tests/stage14b_dynamic_recruitment_checks.gd"

class FailingOwnership extends "res://meta/character_ownership_manager.gd":
	func _save(_candidate: Dictionary) -> bool:
		error_message = "受控测试：犬舍写入失败。"
		return false


func _run() -> void:
	for kind: int in [4, 5, 6]:
		await _open_room(kind, "-integrity")
		if kind == 4:
			await _settle()
			var fighting: Dictionary = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle))
			check(Validator.validate(fighting).is_empty(), "Actual rescue battle is a valid checkpoint")
			for mutation: Callable in [
				func(d: Dictionary) -> void: d.battle.state.rescue_context.template_id = "DOG_UNKNOWN",
				func(d: Dictionary) -> void: d.battle.state.rescue_context.target_hex = Vector2i(999, 999),
				func(d: Dictionary) -> void: d.battle.state.rescue_context.guard_ids = [],
				func(d: Dictionary) -> void: d.battle.state.rescue_context.guard_ids[0] = "NOT_A_GUARD",
				func(d: Dictionary) -> void: d.battle.state.rescue_context.succeeded = true,
				func(d: Dictionary) -> void: d.battle.state.rescue_context["unknown"] = true,
			]: _reject(fighting, mutation, "Invalid rescue context is rejected before scene creation")
			await _managed_battle(CampaignFixture.new())
		elif kind == 5: check(screen.choose_event("INVITE_COMPANION"), "Integrity fixture opens event invitation")
		else: check(screen.choose_shop_product("HIRE_COMPANION"), "Integrity fixture opens shop invitation")
		await _settle()
		var source: Dictionary = Opportunities.current(screen.run_state)
		var id: String = source.source_id
		var valid: Dictionary = Snapshot.capture_controller(screen)
		check(Validator.validate(valid).is_empty(), "Actual source confirmation is valid")
		for mutation: Callable in [
			func(d: Dictionary) -> void: d.run.state.recruit_opportunities[id].cost.food += 1,
			func(d: Dictionary) -> void: d.run.state.recruit_opportunities[id].candidate_seed += 1,
			func(d: Dictionary) -> void: d.run.state.recruit_opportunities[id].chapter_id = 4,
			func(d: Dictionary) -> void: d.run.state.recruit_opportunities[id].source_type = "UNKNOWN",
			func(d: Dictionary) -> void: d.run.state.recruit_opportunities[id].candidate_cache.candidates.clear(),
			func(d: Dictionary) -> void: d.run.state.recruit_opportunities[id].candidate_cache.candidates[0]["unknown"] = true,
			func(d: Dictionary) -> void: d.run.state.recruit_opportunities[id].candidate_cache.candidates[0].recruit_seed += 1,
			func(d: Dictionary) -> void: d.run.state.recruit_opportunities[id].completed = true,
			func(d: Dictionary) -> void: d.run.state.recruit_opportunities[id]["unknown"] = true,
			func(d: Dictionary) -> void: d.run.state.active_recruitment_source = "UNKNOWN",
			func(d: Dictionary) -> void: d.run.state.recruit_opportunities.erase(id),
			func(d: Dictionary) -> void: d.models.recruitment_model.resolved = true,
		]: _reject(valid, mutation, "Tampered source cannot be saved or restored")
		var candidate: String = screen.recruitment_model.get_offer().candidates[0].candidate_id
		check(screen.select_recruit_candidate(candidate), "Select actual cached candidate for integrity commit")
		await _settle()
		check(screen.confirm_recruitment(), "Integrity fixture commits real source")
		await _settle()
		valid = Snapshot.capture_controller(screen)
		check(Validator.validate(valid).is_empty(), "Paid source and membership archive validate together")
		for mutation: Callable in [
			func(d: Dictionary) -> void: d.run.supply.receipts.erase("COMPANION:" + id),
			func(d: Dictionary) -> void: d.run.state.recruitment_history.clear(),
			func(d: Dictionary) -> void: d.run.members[-1].source = "RECRUIT",
			func(d: Dictionary) -> void: d.run.state.recruit_opportunities[id].recruitment_result.run_member_id = "UNKNOWN",
			func(d: Dictionary) -> void: d.run.state.recruit_opportunities[id].recruitment_result.candidate = 7,
		]: _reject(valid, mutation, "Completed source requires consistent payment and Run member")
		if kind == 4:
			_reject(valid, func(d: Dictionary) -> void: d.run.state.completed_battles.clear(), "Rescue success requires original battle receipt")
		elif kind == 5:
			_reject(valid, func(d: Dictionary) -> void: d.run.supply.food_history.clear(), "Event recruitment requires food payment ledger")
		else:
			_reject(valid, func(d: Dictionary) -> void: d.run.supply.currency_expenses.clear(), "Shop recruitment requires currency payment ledger")
		_release()
		await process_frame
	await _open_room(5, "-abandon")
	check(screen.choose_event("INVITE_COMPANION"), "Abandon fixture enters uncommitted invitation")
	check(screen.request_abandon() and screen.confirm_abandon(), "Abandon can finish while source confirmation is open")
	check(not screen._summary_pending and screen.run_store.inspect().status == "CLOSED", "Terminal source context journals and archives without accepting candidate")
	_release()
	await process_frame
	await _journal_failure("before_write")
	await _journal_failure("after_commit")
	await _meta_failure()
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Integrity and interruption tests release all nodes")
	_finish()


func _reject(valid: Dictionary, mutation: Callable, label: String) -> void:
	var altered := valid.duplicate(true)
	mutation.call(altered)
	var error: String = Validator.validate(altered)
	check(not error.is_empty(), label)
	var sequence: int = screen.run_store.inspect().get("sequence", 0)
	check(not screen.run_store.save_snapshot(altered) and screen.run_store.inspect().get("sequence", 0) == sequence, "Rejected payload never replaces previous committed generation")


func _journal_failure(point: String) -> void:
	await _open_room(5, "-journal-" + point)
	check(screen.choose_event("INVITE_COMPANION"), "Journal fixture opens actual source")
	var candidate: String = screen.recruitment_model.get_offer().candidates[0].candidate_id
	check(screen.select_recruit_candidate(candidate), "Journal fixture selects cached candidate")
	await _settle()
	check(screen.save_checkpoint(), "Save complete uncommitted source before injected interruption")
	var permanent: Dictionary = screen.meta.state_data()
	var token: String = screen.meta_run_token
	screen.run_store.fault_at = point
	check(screen.confirm_recruitment(), "Local recruitment commits before journal retry")
	check(screen._recruit_sync_pending and screen.recruitment_ui.next_button.disabled and not screen.finish_utility_node(), "Failed journal blocks room continuation and preserves pending transaction")
	check(screen.meta.state_data() == permanent and not screen.ownership.state_data().processed_recruitments.has(token), "Failed journal cannot archive permanent ownership")
	if DisplayServer.get_name() != "headless": await _capture_ui("recruit-journal-error-" + point, [screen.recruitment_ui.next_button, screen.save_button])
	if point == "before_write":
		check(screen.run_store.inspect().snapshot.run.members.size() == 2, "Failure before write preserves previous uncommitted Run snapshot")
		screen.run_store.fault_at = ""
		check(screen.save_checkpoint() and not screen._recruit_sync_pending, "Retry persists transaction then archives ownership")
	else:
		check(screen.run_store.inspect().snapshot.run.members.size() == 3, "Post-commit interruption retains complete transaction on disk")
		await _reopen()
		check(screen.continue_saved_run() and not screen._recruit_sync_pending, "Fresh controller reconciles disk journal after process interruption")
	check(screen.ownership.state_data().processed_recruitments[token].size() == 1, "Exactly one permanent recruitment receipt is archived")
	permanent = screen.meta.state_data()
	check(screen.save_checkpoint() and screen.save_checkpoint() and screen.meta.state_data() == permanent, "Repeated saves do not repeat permanent archive")
	_release()
	await process_frame


func _meta_failure() -> void:
	await _open_room(6, "-meta-failure")
	check(screen.choose_shop_product("HIRE_COMPANION"), "Meta interruption fixture opens shop source")
	check(screen.select_recruit_candidate(screen.recruitment_model.get_offer().candidates[0].candidate_id), "Select source before Meta failure")
	await _settle()
	check(screen.save_checkpoint(), "Persist exact pre-recruit snapshot")
	var old: Dictionary = screen.run_store.inspect().snapshot.duplicate(true)
	var token: String = screen.meta_run_token
	var permanent: Dictionary = screen.meta.state_data()
	screen.ownership = FailingOwnership.new(screen.meta.store)
	check(screen.confirm_recruitment(), "Run transaction commits while permanent store is unavailable")
	check(screen._recruit_sync_pending and screen.meta.state_data() == permanent, "Meta failure preserves pending sync without crediting ownership")
	var journal: Dictionary = screen.run_store.inspect().snapshot
	check(journal.run.members.size() == 3 and journal.run.state.recruitment_history.size() == 1, "Run journal includes charged resources and exact companion before Meta sync")
	await _reopen()
	check(screen.continue_saved_run() and not screen._recruit_sync_pending, "Fresh controller completes interrupted permanent sync")
	check(screen.ownership.state_data().processed_recruitments[token].size() == 1, "Recovered archive contains one receipt")
	permanent = screen.meta.state_data()
	await _reopen()
	check(screen.continue_saved_run() and screen.meta.state_data() == permanent, "Second restore leaves permanent archive unchanged")
	var old_store: RefCounted = screen.RunStore.new(sandbox.path_join("old-run"))
	check(old_store.save_snapshot(old), "Retain older valid snapshot as explicit rollback fixture")
	await _reopen()
	screen.run_store = old_store
	check(not screen.continue_saved_run() and screen.setup_ui.visible and screen.meta.state_data() == permanent, "Older snapshot cannot replay already archived recruitment")
	_release()
	await process_frame


func _release() -> void:
	screen.shutdown(); screen.free(); screen = null

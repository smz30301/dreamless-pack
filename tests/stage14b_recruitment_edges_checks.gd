extends "res://tests/stage14b_dynamic_recruitment_checks.gd"


func _run() -> void:
	for kind: int in [4, 5, 6]:
		await _open_room(kind, "-replacement")
		if kind == 4: await _managed_battle(CampaignFixture.new())
		elif kind == 5: check(screen.choose_event("INVITE_COMPANION"), "Full-party event invitation starts")
		else: check(screen.choose_shop_product("HIRE_COMPANION"), "Full-party shop invitation starts")
		var state: RefCounted = screen.run_state
		for index: int in [3, 4]: state.party_members.append(Fixture.State.Member.create_for_setup("RUN_DOG_%d" % index, "DOG_A", ["mark_prey", "rescue_step"]))
		var old: RefCounted = state.party_members[0]
		old.current_hp = 1
		preload("res://run/run_injury_state.gd").settle(old, state.route_graph.layers[0][0], 1)
		var source: Dictionary = Opportunities.current(state)
		var plan: Dictionary = screen.recruitment_model.get_offer()
		var id: String = plan.candidates[0].candidate_id
		var currency: int = state.supply.currency
		var food: int = state.supply.food
		check(screen.select_recruit_candidate(id) and screen.select_dismissed_member(old.run_member_id), "Every full-party source selects replacement through common model")
		check(screen.cancel_recruitment() and state.living_members().size() == 4 and state.supply.currency == currency and state.supply.food == food, "Cancel replacement preserves old member and both resources")
		check(screen.recruitment_model.get_offer() == plan and screen.select_recruit_candidate(id) and screen.select_dismissed_member(old.run_member_id), "Replacement cancel never rerolls source candidates")
		if kind in [5, 6]:
			var cost: int = food if kind == 5 else currency
			check(state.supply.spend("INSUFFICIENT_FIXTURE", "CONTROLLED", cost if kind == 5 else 0, cost if kind == 6 else 0), "Controlled cost fixture drains real resource ledger")
			var before: Dictionary = state.export_data()
			check(not screen.confirm_recruitment() and state.export_data() == before, "Insufficient funds reject confirmation without membership or identity changes")
			state.supply.grant("RESTORE_FUNDS", "CONTROLLED", 2 if kind == 5 else 0, 5 if kind == 6 else 0)
		check(screen.confirm_recruitment() and not screen.confirm_recruitment(), "Full-party invitation commits once for every source")
		check(state.living_members().size() == 4 and state.party_members.size() == 5 and old.departure_reason == "DISMISSED" and old.is_alive and not old.is_active, "Replacement retains dismissed living archive and four active members")
		var joined: RefCounted = state.party_members[-1]
		check(joined.run_member_id == "RUN_DOG_5" and joined.current_hp == joined.stats_snapshot.max_hp and joined.injuries.is_empty() and not old.injuries.is_empty(), "New member identity and injury state cannot inherit dismissed member")
		check(source.completed and state.death_history.is_empty() and state.flee_history.is_empty(), "Replacement creates neither fake death nor flee")
		check(await _checkpoint(), "Completed source and replacement history survive disk restoration")
		screen.shutdown(); screen.free(); screen = null
		await process_frame
	await _open_room(4, "-failure")
	var source: Dictionary = Opportunities.current(screen.run_state)
	await CampaignFixture.new().lose(self, screen)
	check(screen.run_state.run_outcome == "DEFEAT" and source.completed and not source.eligibility and source.recruitment_result.type == "RESCUE_FAILED", "Actual guarding battle defeat marks rescue failure")
	check(screen.run_state.party_members.size() == 2 and screen.run_state.recruitment_history.is_empty() and screen.recruitment_model.get_offer().is_empty(), "Failed rescue cannot grant candidate or new member")
	screen.shutdown(); screen.free(); screen = null
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Replacement and failed rescue lifecycle has no orphan nodes")
	_finish()

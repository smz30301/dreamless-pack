extends "res://tests/stage14b_campaign_restore_checks.gd"

const Dogs = preload("res://meta/persistent_dog_service.gd")
const DogRecord = preload("res://meta/persistent_dog_record.gd")
const DogView = preload("res://meta/persistent_dog_view.gd")
const TurnFixture = preload("res://tests/stage12a_result_checks.gd")
var survival_observations: Dictionary = {"continuous_runs": [], "scope": "ACTUAL_FORMAL_CAMPAIGN_LIFECYCLES", "natural_play_samples": 0}


func _run() -> void:
	root.size = Vector2i(1152, 648)
	await _new_sandbox("rotation")
	await _rotation()
	await _new_sandbox("death-flee-find")
	await _death_flee_recovery()
	await _new_sandbox("camp-observation")
	await _camp()
	check(survival_observations.continuous_runs.size() == 10, "All ten actual effective Campaign rotations complete")
	check(survival_observations.has("death_flee_recovery"), "The complete real death, flee and same-ID recovery scenario records its evidence")
	check(survival_observations.has("camp"), "The complete mutually exclusive camp observation scenario records its evidence")
	if is_instance_valid(screen): screen.shutdown(); screen.free(); screen = null
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Survival lifecycle fixtures release every scene node")
	var result: Dictionary = {"passed": failures.is_empty(), "checks": checks, "failures": failures, "observations": survival_observations}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(result, "\t", false)); file.close()
	print(JSON.stringify({"passed": failures.is_empty(), "checks": checks, "failures": failures,
		"continuous_runs": survival_observations.continuous_runs.size()}))
	quit(0 if failures.is_empty() else 1)


func _new_sandbox(label: String) -> void:
	if is_instance_valid(screen): screen.shutdown(); screen.free(); screen = null
	await process_frame
	sandbox = report_path.get_base_dir().path_join(label)
	check(DirAccess.make_dir_recursive_absolute(sandbox) == OK, "Scenario uses an isolated profile: " + label)
	screen = _fresh()
	await _settle()
	check(screen.meta.state_data().meta_version == 2 and screen.ownership.state_data().persistent_dogs.size() == 4, "Fresh formal scene uses four real Meta2 permanent dogs")


func _select_available_build() -> bool:
	screen.open_build_editor()
	screen.build_editor.restore_default()
	var saved: bool = screen.build_editor.save_draft()
	check(saved, "Player explicitly saves a default Build using currently available individual IDs: " + screen.builds.error_message)
	screen.build_editor.close()
	screen._refresh_build_setup()
	check(screen.builds.validate(screen.builds.selected_id()).is_empty(), "Repaired default Build passes real persistent eligibility validation")
	return saved and screen.builds.validate(screen.builds.selected_id()).is_empty()


func _rotation() -> void:
	var births: Dictionary = screen.ownership.state_data().persistent_dogs
	var previous: Array = []
	for cycle: int in 10:
		if cycle > 0: check(screen.restart_same_seed(), "Completed Run returns to real setup before rotation")
		if not _select_available_build(): return
		var before: Dictionary = screen.ownership.state_data()
		var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
		var selected: Array = preset.selected_persistent_dog_ids.duplicate()
		check(selected.size() == 2 and selected[0] != selected[1] and not previous.has(selected[0]) and not previous.has(selected[1]), "Consecutive valid adventures use different permanent individuals")
		var resting_at_start: Array[String] = []
		for id: String in before.persistent_dogs:
			if before.persistent_dogs[id].rest_adventures_remaining > 0: resting_at_start.append(id)
		check(screen.start_run(4242 + cycle, screen.setup_ui.get_members()), "Actual Campaign starts rotation %d: %s" % [cycle + 1, screen.validation_error])
		if screen.run_state == null: return
		var token: String = screen.meta_run_token
		check(screen.select_route_node(screen.run_state.route_graph.layers[0][0]), "Rotation enters a real first Battle")
		await _stable(screen.battle)
		if cycle in [0, 4, 9]:
			check(screen.save_checkpoint(), "Rotation persists actual Battle stable point")
			var saved: Dictionary = screen.run_store.inspect().snapshot
			await _reopen()
			check(screen.continue_saved_run(), "Fresh scene continues a rotation Battle from actual disk")
			await _settle()
			check(BattleSnapshot.capture(screen.battle) == saved.battle, "Rotation reopen preserves all Battle state and RNG")
		if not await _debug_win(): return
		check(screen.request_retreat() and screen.confirm_retreat(), "One completed Battle followed by legal retreat is an effective adventure")
		await _settle()
		var after: Dictionary = screen.ownership.state_data()
		check(after.individual_runs[token].settled and after.individual_runs[token].valid_adventure and screen.run_state.debug_assisted, "Actual Battle receipt settles once with explicit DEBUG_ASSISTED label")
		for id: String in selected:
			var dog: Dictionary = after.persistent_dogs[id]
			check(dog.rest_adventures_remaining == 1 and dog.active_run_token.is_empty() and dog.life_status == "ALIVE", "Current participants return with one compulsory rest adventure")
			check(dog.history.runs == int(before.persistent_dogs[id].history.runs) + 1 and dog.history.battles == int(before.persistent_dogs[id].history.battles) + 1, "Actual participant Run and Battle history increments exactly once")
			check(dog.base_stats == births[id].base_stats and dog.generation_seed == births[id].generation_seed and dog.visual_seed == births[id].visual_seed, "Ten-Run rotation never changes birth attributes or seeds")
			check(dog.reveal_progress == mini(2, int(before.persistent_dogs[id].reveal_progress) + 1), "Participating in the actual completed Battle reveals one remaining potential")
		for id: String in resting_at_start:
			check(not selected.has(id) and after.persistent_dogs[id].rest_adventures_remaining == maxi(0, int(before.persistent_dogs[id].rest_adventures_remaining) - 1), "Only the frozen nonparticipant rest list advances once")
		var permanent: Dictionary = screen.meta.state_data()
		screen._show_summary(); screen._show_summary()
		check(screen.meta.state_data() == permanent, "Repeated real Summary cannot advance rest, revelation or history")
		check(Dogs.eligible_ids(after).size() == 2 and after.persistent_dogs.size() == 4, "Four starters sustain rotation without additional shelter dogs")
		survival_observations.continuous_runs.append({"cycle": cycle + 1, "run_token": token, "selected_ids": selected,
			"resting_at_start": resting_at_start, "outcome": screen.run_state.run_outcome,
			"completed_battles": screen.run_state.completed_battles.size(), "sample_kind": "DEBUG_ASSISTED",
			"persistent_dogs_after": after.persistent_dogs.duplicate(true)})
		previous = selected


func _debug_win() -> bool:
	if not is_instance_valid(screen.battle): check(false, "A real Battle must exist before assisted completion"); return false
	var engine: Node = screen.battle
	engine.debug_tools_enabled = true
	check(engine.debug_clear_battle(), "Explicit DEBUG_ASSISTED uses the real debug-clear command")
	for frame: int in 500:
		await process_frame
		if not is_instance_valid(screen.battle): break
	check(not is_instance_valid(screen.battle) and not screen.run_state.completed_battles.is_empty(), "Actual Battle result commits before map continuation")
	if is_instance_valid(screen.battle): return false
	check(screen.run_state.completed_battles.back().result_type == "VICTORY" and screen.run_state.debug_assisted, "Assisted completion retains an actual marked Battle result")
	if screen.run_state.run_phase == screen.run_state.RunPhase.SKILL_REWARD:
		check(screen.skip_reward() and screen.advance_room(), "Actual reward skip returns through the standard route transition")
	await _settle()
	return screen.validation_error.is_empty()


func _death_flee_recovery() -> void:
	if not _select_available_build(): return
	check(screen.start_run(4242, screen.setup_ui.get_members()), "Death and flee scenario starts a formal individual Campaign")
	check(screen.select_route_node(screen.run_state.route_graph.layers[0][0]), "Death scenario enters an actual Battle")
	await _stable(screen.battle)
	var engine: Node = screen.battle
	var victim: Node = engine.player_units[0]
	var dead_id: String = screen.run_state.party_members[0].persistent_dog_id
	victim.take_damage(victim.hp)
	engine._resolve_battlefield_change()
	if not engine.player_units.is_empty(): TurnFixture.new().force_turn(engine, engine.player_units[0])
	await _stable(engine)
	check(screen.save_checkpoint(), "Real legal HP-zero death reaches a persistent Battle stable point")
	var dead: Dictionary = screen.ownership.state_data().persistent_dogs[dead_id]
	check(dead.life_status == "DEAD" and not dead.death_record.is_empty() and dead.death_record.persistent_dog_id == dead_id and dead.history.deaths == 1, "Death checkpoint immediately creates one permanent death record for the original individual")
	await _reopen()
	check(screen.continue_saved_run(), "Fresh scene restores a Battle containing a permanently dead individual")
	await _settle()
	var restored: Dictionary = screen.ownership.state_data().persistent_dogs[dead_id]
	check(restored.death_record == dead.death_record and restored.history.deaths == 1 and not Dogs.deployment_error(restored).is_empty(), "Restart retains exact death receipt and prohibits deployment")
	engine = screen.battle
	var runner: Node = engine.player_units[0]
	var missing_id: String = ""
	for member: RefCounted in screen.run_state.party_members:
		if member.run_member_id == String(runner.name): missing_id = member.persistent_dog_id
	var original: Dictionary = screen.ownership.state_data().persistent_dogs[missing_id].duplicate(true)
	TurnFixture.new().force_turn(engine, runner)
	for attempt: int in 4:
		if not is_instance_valid(runner) or runner.fled: break
		runner.add_stress(6, "CONTROLLED_BREAKDOWN_FIXTURE")
		await _settle()
	for frame: int in 500:
		await process_frame
		if not is_instance_valid(screen.battle): break
	check(not is_instance_valid(screen.battle) and screen.run_state.run_outcome == "DEFEAT", "Remaining real actor breakdown resolves the Battle as defeat")
	await _settle()
	var departed: Dictionary = screen.ownership.state_data().persistent_dogs[missing_id]
	check(departed.life_status == "MISSING" and departed.missing_reason == "FLED" and departed.missing_record.persistent_dog_id == missing_id and departed.history.fled == 1, "Real breakdown creates a distinct permanent missing record for the original individual")
	check(departed.reveal_progress == mini(2, int(original.reveal_progress) + 1), "The actually completed defeat records the fled participant's one legal Battle observation")
	check(screen.ownership.state_data().persistent_dogs[dead_id].life_status == "DEAD", "Flee finalization never rewrites the earlier death")
	var before_summary: Dictionary = screen.meta.state_data()
	screen._show_summary()
	check(screen.meta.state_data() == before_summary, "Death/flee Summary cannot duplicate lifecycle receipts")
	check(screen.restart_same_seed(), "Ended death/flee Campaign returns to actual setup")
	if not _select_available_build(): return
	check(screen.start_run(4242, screen.setup_ui.get_members()), "Reserve individuals start a later real recovery Campaign")
	var route: Array[String] = _route_to_kind(5)
	check(not route.is_empty(), "A connected real Event route is available for missing recovery")
	if route.is_empty(): return
	if not await _walk(route, route.back()): return
	var plan: Dictionary = screen.event_model.get_offer()
	check(plan.get("missing_dog_id") == missing_id and plan.choices.any(func(choice: Dictionary) -> bool: return choice.id == "FIND_MISSING"), "Real Event offer identifies the same missing individual")
	check(screen.choose_event("FIND_MISSING") and not screen.choose_event("FIND_MISSING"), "Actual cached Event choice recovers once")
	check(screen.save_checkpoint(), "Recovery Event commits through the normal Run-first checkpoint")
	var recovered: Dictionary = screen.ownership.state_data().persistent_dogs[missing_id]
	check(recovered.life_status == "ALIVE" and recovered.missing_reason.is_empty() and recovered.rest_adventures_remaining == 1 and recovered.active_run_token.is_empty(), "Found partner returns to kennel with a real compulsory rest")
	for key: String in ["persistent_dog_id", "breed_template_id", "display_name", "base_stats", "generation_seed", "visual_seed"]:
		check(recovered[key] == original[key], "Actual recovery retains original individual value: " + key)
	for key: String in ["reveal_mask", "reveal_progress", "observation_receipts"]:
		check(recovered[key] == departed[key], "Actual recovery preserves all knowledge committed by the preceding real defeat: " + key)
	check(not screen.run_state.party_members.any(func(member: RefCounted) -> bool: return member.persistent_dog_id == missing_id), "Found dog never joins the current Run party")
	check(screen.finish_utility_node(), "Recovery Event returns through its original exit")
	check(screen.request_retreat() and screen.confirm_retreat(), "Recovery Campaign ends through legal retreat")
	check(screen.ownership.state_data().persistent_dogs[missing_id].rest_adventures_remaining == 1, "The recovery Run cannot immediately decrease the found dog's new rest")
	survival_observations["death_flee_recovery"] = {"dead_id": dead_id, "missing_id": missing_id,
		"death_record": dead.death_record, "missing_record": departed.missing_record,
		"recovered_record": screen.ownership.state_data().persistent_dogs[missing_id], "event_node": route.back(),
		"recovery_outcome": screen.run_state.run_outcome, "sample_kind": "CONTROLLED_BREAKDOWN_AND_DEBUG_ASSISTED_ROUTE"}


func _camp() -> void:
	if not _select_available_build(): return
	var initial: Dictionary = screen.ownership.state_data().persistent_dogs
	check(initial.values().all(func(dog: Dictionary) -> bool: return DogView.attributes(dog).contains("法术 ?") and DogView.attributes(dog).contains("沉着 ?")), "Actual player profile formatter respects initial unknown attributes")
	check(screen.start_run(4242, screen.setup_ui.get_members()), "Camp observation starts an actual Campaign")
	var route: Array[String] = _route_to_kind(1)
	check(not route.is_empty(), "Camp observation uses a connected real Rest node")
	if route.is_empty() or not await _walk(route, route.back()): return
	var member: RefCounted = screen.run_state.living_members()[0]
	var id: String = member.persistent_dog_id
	check(screen.select_rest_member(member.run_member_id), "Actual camp selects a participating persistent dog")
	var before: Dictionary = {"hp": member.current_hp, "stress": member.current_stress, "injuries": member.injuries.duplicate(true),
		"stats": member.stats_snapshot.duplicate(true), "supply": screen.run_state.supply.export_data(), "dog": member.persistent_dog_snapshot.duplicate(true),
		"research_points": screen.meta.state_data().currency.research_points}
	check(before.dog.reveal_progress == 1 and before.dog.reveal_mask in [1, 2], "One real completed Battle reveals exactly one unknown attribute before camp")
	var action_selected: bool = screen.choose_rest_option("OBSERVE_COMPANION")
	check(action_selected, "Actual camp action reveals one remaining fixed attribute: " + screen.save_error + " / " + screen.validation_error)
	check(not screen.choose_rest_option("FORAGE") and not screen.choose_rest_option("OBSERVE_COMPANION") and not screen.skip_rest_node(), "Observation consumes the camp's mutually exclusive main action")
	check(member.current_hp == before.hp and member.current_stress == before.stress and member.injuries == before.injuries and member.stats_snapshot == before.stats and screen.run_state.supply.export_data() == before.supply, "Camp observation neither heals, calms, treats, grants resources nor rerolls attributes")
	check(screen.meta.state_data().currency.research_points == before.research_points, "Actual camp observation never consumes Research Points")
	var observed: Dictionary = screen.ownership.state_data().persistent_dogs[id]
	check(observed.reveal_mask == 3 and observed.reveal_progress == 2 and not DogView.attributes(observed).contains("?"), "Actual camp observation permanently exposes both original values")
	check(screen.save_checkpoint(), "Resolved camp observation is saved")
	await _reopen()
	check(screen.continue_saved_run(), "Fresh scene restores the resolved camp without replaying it")
	await _settle()
	check(screen.ownership.state_data().persistent_dogs[id] == observed and not screen.choose_rest_option("OBSERVE_COMPANION"), "Camp restore preserves observation and rejects another free revelation")
	check(screen.finish_utility_node() and screen.request_retreat() and screen.confirm_retreat(), "Observed Campaign ends through ordinary room exit and retreat")
	survival_observations["camp"] = {"persistent_dog_id": id, "before": before, "observed": observed,
		"camp_node": route.back(), "sample_kind": "DEBUG_ASSISTED_REAL_BATTLE_THEN_REAL_CAMP_ACTION"}


func _route_to_kind(kind: int) -> Array[String]:
	var graph: RefCounted = screen.run_state.route_graph
	for target: String in graph.nodes:
		if graph.get_node(target).node_type != kind: continue
		for start: String in graph.layers[0]:
			var path: Array[String] = _path_to(graph, start, target)
			if not path.is_empty(): return path
	return []


func _path_to(graph: RefCounted, current: String, target: String) -> Array[String]:
	if current == target: return [current]
	if current == "END" or not graph.nodes.has(current): return []
	for next: String in graph.get_node(current).next_node_ids:
		var remaining: Array[String] = _path_to(graph, next, target)
		if not remaining.is_empty():
			var path: Array[String] = [current]
			path.append_array(remaining)
			return path
	return []


func _walk(route: Array[String], target: String) -> bool:
	for id: String in route:
		check(screen.select_route_node(id), "Controlled route follows a genuine map edge: " + id)
		await _settle()
		if is_instance_valid(screen.battle):
			await _stable(screen.battle)
			if not await _debug_win(): return false
		elif id != target:
			var node: RefCounted = screen.run_state.route_graph.get_node(id)
			match node.node_type:
				1: check(screen.skip_rest_node(), "Intermediate camp is skipped through the normal action")
				2: check(screen.skip_card_reward(), "Intermediate card reward is skipped")
				3: check(screen.skip_trait_reward(), "Intermediate Trait reward is skipped")
				4: check(screen.skip_recruitment(), "Intermediate invitation is declined")
				5: check(screen.skip_event(), "Intermediate Event is skipped")
				6: pass
				_: check(false, "Unexpected intermediate room")
			check(screen.finish_utility_node(), "Intermediate room returns to the real map")
		await _settle()
	return screen.run_state.current_node_id == target and screen.validation_error.is_empty()

extends Resource

const State = preload("res://run/run_state.gd")
const Helpers = preload("res://tests/stage12a_result_checks.gd")
const RuntimeChecks = preload("res://tests/stage12c_lifecycle_checks.gd")
const Generator = preload("res://run/recruit_build_generator.gd")
const Candidate = preload("res://run/recruit_candidate_data.gd")
const Seeds = preload("res://run/run_seed.gd")
const RunScene = preload("res://scenes/run_test.tscn")
var suite: Variant
var screen: Variant
var counts := {"battle_creations": 0, "battle_releases": 0, "debug_clears": 0, "restarts": 0, "camp_entries_exits": 0, "shop_entries_exits": 0, "released_weak_refs": 0, "recruit_seeds": 0}


func run(test_suite: Variant) -> void:
	suite = test_suite
	var state := State.new(42)
	state.party_members = Helpers.new().members()
	var generator := Generator.new()
	for value: int in 1000:
		var seed_value := Seeds.recruit_offer_seed(value, "L1_N1", 0)
		var plan := generator.generate(state, seed_value, "L1_N1", 0)
		suite.check(plan.error.is_empty() and plan.candidates.size() == 3 and plan.candidates.all(func(row: Dictionary) -> bool: return Candidate.validate_data(row).is_empty()), "V3 recruitment seed produces three complete formal candidates: " + str(value))
		if value % 100 == 0:
			suite.check(generator.generate(state, seed_value, "L1_N1", 0) == plan, "V3 recruit seed replays without consuming another domain")
			await suite.process_frame
		counts.recruit_seeds += 1
	if is_instance_valid(suite.run_screen):
		suite.run_screen.shutdown()
		suite.run_screen.free()
	screen = RunScene.instantiate()
	suite.run_screen = screen
	suite.root.add_child(screen)
	suite.current_scene = screen
	screen.animation_settings.skip_animations = true
	screen.animation_settings.headless_realtime = true
	await frames()
	var listener_count: int = screen.animation_settings.changed.get_connections().size()
	var stable_samples: Array[Dictionary] = []
	for cycle: int in 50:
		suite.check(screen.start_run(42, Helpers.new().members()), "V3 lifecycle starts a fresh independent Run: " + str(cycle + 1))
		var state_refs: Array[WeakRef] = capture_state_refs()
		if not await clear_battle("L0_N0"): return
		suite.check(screen.select_route_node("L1_N0") and screen.node_ui.visible and screen.choose_rest_option("FORAGE") and screen.finish_utility_node(), "Actual Camp enters, commits and exits once")
		counts.camp_entries_exits += 1
		if not await clear_battle("L2_N0"): return
		suite.check(screen.select_route_node("L3_N0") and screen.shop_ui.visible and screen.choose_shop_product("FOOD_PACK") and screen.cancel_shop_purchase() and screen.choose_shop_product("FOOD_PACK") and screen.confirm_shop_purchase() and screen.finish_utility_node(), "Actual Shop enters, cancels then commits a purchase and exits once")
		counts.shop_entries_exits += 1
		var old_generation: int = screen.generation
		suite.check(screen.request_retreat() and screen.confirm_retreat() and screen.run_state.run_outcome == "RETREATED", "Lifecycle ends safely through real retreat controller")
		suite.check(screen.restart_same_seed(), "Lifecycle restarts from the completed Run")
		counts.restarts += 1
		await frames()
		if cycle == 0: listener_count = screen.animation_settings.changed.get_connections().size()
		var before: Dictionary = screen.run_state.export_data()
		screen._release_finished_battle(-1, old_generation)
		suite.check(screen.run_state.export_data() == before and state_refs.all(func(ref: WeakRef) -> bool: return ref.get_ref() == null), "Restart releases old State, Supply, models and members; stale Battle callbacks cannot mutate new State")
		counts.released_weak_refs += state_refs.size()
		suite.check(screen.run_state.supply.food == 12 and screen.run_state.supply.currency == 0 and screen.run_state.run_outcome == "IN_PROGRESS" and screen.run_state.party_members.size() == 2 and screen.run_state.party_members.all(func(member: RefCounted) -> bool: return member.is_active and member.is_alive and member.hunger == 0 and member.current_stress == 0) and screen.run_state.shop_inventories.is_empty() and screen.run_state.shop_purchase_history.is_empty() and screen.run_state.event_offer_history.is_empty() and screen.run_state.rest_history.is_empty() and screen.run_state.recruitment_history.is_empty(), "Restart has fresh resources, healthy initial squad and empty transaction caches")
		suite.check(screen.animation_settings.changed.get_connections().size() == listener_count and screen.route_ui.node_selected.get_connections().size() == 1 and screen.retreat_confirmation.confirmed.get_connections().size() == 1 and screen.shop_ui.confirm_requested.get_connections().size() == 1 and screen.route_ui.active_tween_count() == 0 and screen.route_ui.active_proxy_count() == 0 and not screen.shop_ui.presentation_busy() and not screen.event_ui.presentation_busy() and not screen.ration_ui.presentation_busy() and suite.get_processed_tweens().is_empty() and int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Stable setup has one signal owner and zero orphan, Tween, proxy, presentation or input locks")
		if cycle in [9, 29, 49]: stable_samples.append({"cycle": cycle + 1, "owned_nodes": screen.find_children("*", "", true, false).size(), "listeners": listener_count})
		if (cycle + 1) % 10 == 0: print("LIFECYCLE_13A_PROGRESS: " + str(counts))
	suite.check(counts.battle_creations == 100 and counts.battle_releases == 100 and counts.debug_clears == 100 and counts.restarts == 50 and counts.camp_entries_exits == 50 and counts.shop_entries_exits == 50 and counts.recruit_seeds == 1000, "V3 successful lifecycle counters exceed all required stress minimums")
	suite.check(stable_samples[0].owned_nodes == stable_samples[1].owned_nodes and stable_samples[1].owned_nodes == stable_samples[2].owned_nodes, "Warmed setup owned node counts remain stable after 10, 30 and 50 restarts")
	suite.ecosystem_observations["v3_lifecycle"] = {"counts": counts, "stable_samples": stable_samples, "debug_assisted": true, "skip_used_for_stress_only": true, "natural_play_samples": 0}


func clear_battle(node_id: String) -> bool:
	suite.check(screen.select_route_node(node_id) and is_instance_valid(screen.battle), "V3 lifecycle enters its connected actual Battle")
	if not is_instance_valid(screen.battle): return false
	counts.battle_creations += 1
	screen.battle.enemy_turn_delay = 60.0
	await screen.battle.presentation.drain()
	var refs: Array[WeakRef] = RuntimeChecks.new().runtime_refs(screen.battle)
	suite.check(screen.battle.battle_finished.get_connections().size() == 1, "Each fresh Battle has exactly one Controller result listener")
	suite.check(screen.battle.debug_clear_battle(), "Actual lifecycle DebugClear succeeds once")
	counts.debug_clears += 1
	var started := Time.get_ticks_msec()
	while screen.battle != null and Time.get_ticks_msec() - started < 10000: await suite.process_frame
	await frames()
	var released: bool = screen.battle == null and refs.all(func(ref: WeakRef) -> bool: return ref.get_ref() == null)
	suite.check(released, "Battle, physical cards, RNG, status and action runtimes release completely")
	if not released: return false
	counts.battle_releases += 1
	counts.released_weak_refs += refs.size()
	suite.check(screen.skip_reward() and screen.begin_route_selection(), "Existing Skill Reward completes before returning to the persistent map")
	return true


func frames() -> void:
	await suite.process_frame
	await suite.process_frame
	await suite.process_frame


func capture_state_refs() -> Array[WeakRef]:
	var refs: Array[WeakRef] = []
	for item: RefCounted in [screen.run_state, screen.run_state.supply, screen.reward_model, screen.rest_model, screen.recruitment_model, screen.ration_model, screen.event_model, screen.shop_model]: refs.append(weakref(item))
	for member: RefCounted in screen.run_state.party_members: refs.append(weakref(member))
	return refs

extends Resource

const Helpers = preload("res://tests/stage12a_result_checks.gd")
const Integration = preload("res://tests/stage12c_integration_checks.gd")
const State = preload("res://run/run_state.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Player = preload("res://scripts/test_unit.gd")
const Enemy = preload("res://scripts/enemy_unit.gd")

var suite: Variant
var helpers: Resource
var integration: Resource
var counts: Dictionary = {"normal_moves_completed_and_freed": 0, "cancel_skip_completed_and_freed": 0, "cancels_completed_and_freed": 0, "skips_completed_and_freed": 0, "battle_creations": 0, "battle_releases": 0, "debug_clears": 0, "reward_entries": 0, "reward_exits": 0, "restarts": 0, "runtime_weakrefs_released": 0}
var samples: Array[Dictionary] = []
var baseline: Dictionary = {}


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	integration = Integration.new()
	integration.suite = suite
	var screen: Variant = await helpers.fresh()
	var controller_ref: WeakRef = weakref(screen)
	screen.animation_settings.headless_realtime = true
	screen.animation_settings.skip_animations = false
	screen.animation_settings.speed = 4.0
	for cycle: int in 30:
		suite.check(screen.start_run(42, helpers.members()), "Lifecycle starts an independent seeded Run: " + str(cycle + 1))
		if cycle < 13:
			for room: int in 4:
				await choose_route(screen, RouteNode.NodeType.BATTLE)
				await exercise_battle(screen)
				await clear_battle(screen)
				if room < 3:
					await skip_reward(screen, true)
					await choose_route(screen, RouteNode.NodeType.TRAIT_REWARD if room == 1 else RouteNode.NodeType.CARD_REWARD)
					await skip_reward(screen, false)
			suite.check(screen.run_state.run_phase == State.RunPhase.RUN_VICTORY and screen.run_state.completed_battles.size() == 4 and screen.run_state.debug_clear_count == 4, "Full lifecycle Run reaches four genuinely Debug Assisted results: " + str(cycle + 1))
		else:
			await choose_route(screen, RouteNode.NodeType.BATTLE)
			await exercise_battle(screen)
			await abandon_battle(screen)
		await restart(screen)
		if cycle == 0 or (cycle + 1) % 10 == 0: await sample_setup(screen, cycle + 1)
		if (cycle + 1) % 5 == 0: print("LIFECYCLE_PROGRESS: restart=%d normal=%d cancel_skip=%d releases=%d clear=%d reward_exit=%d" % [counts.restarts, counts.normal_moves_completed_and_freed, counts.cancel_skip_completed_and_freed, counts.battle_releases, counts.debug_clears, counts.reward_exits])
	suite.check(counts.normal_moves_completed_and_freed >= 100 and counts.cancel_skip_completed_and_freed >= 50 and counts.battle_releases >= 50 and counts.debug_clears >= 50 and counts.reward_entries >= 50 and counts.reward_exits >= 50 and counts.restarts >= 30, "Actual successful and released actions independently meet every lifecycle minimum")
	suite.check(counts.normal_moves_completed_and_freed == 138 and counts.cancel_skip_completed_and_freed == 50 and counts.cancels_completed_and_freed == 25 and counts.skips_completed_and_freed == 25 and counts.battle_creations == 69 and counts.battle_releases == 69 and counts.debug_clears == 52 and counts.reward_entries == 78 and counts.reward_exits == 78 and counts.restarts == 30, "Thirteen full Runs and seventeen abandoned first Battles produce the exact observed creation, release, Cancel and Skip totals")
	screen.shutdown()
	screen.free()
	screen = null
	suite.run_screen = null
	suite.battle = null
	await frames()
	suite.check(controller_ref.get_ref() == null and int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0 and suite.get_processed_tweens().is_empty(), "Final Controller destruction releases its complete owned runtime and leaves no orphan nodes or active Tweens")
	suite.ecosystem_observations["lifecycle_stress"] = {"controlled_fixture": "Debug Assisted Runs with a controlled legal player turn", "speed": 4, "counts": counts.duplicate(true), "same_setup_samples": samples.duplicate(true), "memory_interpretation": "Static memory includes accumulated assertion and pure evidence data; released runtime weak references, warmed node/resource counts and listeners are checked separately."}


func choose_route(screen: Variant, type: int) -> void:
	await frames()
	var chosen: String = ""
	for id: String in screen.run_state.route_graph.get_available_node_ids():
		if screen.run_state.route_graph.get_node(id).node_type == type:
			chosen = id
			break
	suite.check(not chosen.is_empty() and screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION, "Lifecycle chooses a published available route node of the required type")
	if chosen.is_empty(): return
	await click(screen.route_ui.node_buttons[chosen], "select published node " + chosen)
	await integration.wait_until(func() -> bool: return screen.route_ui.active_proxy_count() == 0 and screen.route_ui.active_tween_count() == 0, "Route selection releases its proxy before lifecycle interaction")


func exercise_battle(screen: Variant) -> void:
	var battle: Variant = await helpers.bind_battle(screen)
	var created: bool = battle != null and battle.animation_settings == screen.animation_settings and battle.battle_finished.get_connections().size() == 1
	suite.check(created, "Incoming lifecycle Battle has one Controller result listener and shared settings")
	if created: counts.battle_creations += 1
	if battle == null: return
	await battle.presentation.drain()
	await frames()
	var actor: Node2D = battle.current_acting_unit
	var origin: Vector2i = actor.hex_coordinate
	var target: Vector2i = origin
	for hex: Vector2i in battle.grid.get_hex_neighbors(origin):
		if battle.grid.cells.has(hex) and not battle.grid.is_blocked(hex) and not battle.grid.is_hazard(hex) and not battle.grid.is_occupied(hex):
			target = hex
			break
	suite.check(target != origin and actor.ap == 3, "Lifecycle movement uses a real unoccupied safe neighbor and three actual AP")
	if target == origin: return
	await move(screen, actor, target, false)
	await move(screen, actor, origin, false)
	if counts.cancel_skip_completed_and_freed < 50: await move(screen, actor, target, true)
	suite.check(not battle.presentation_busy() and battle.presentation.active_tween_count() == 0 and battle.unit_animator.active_proxy_count() == 0 and battle.card_animator.active_proxy_count() == 0 and battle.feedback_animator.active_feedback_count() == 0, "Every stressed Battle action leaves zero queue locks, adapter proxies and Tweens")


func move(screen: Variant, actor: Node2D, target: Vector2i, interrupt: bool) -> void:
	var battle: Variant = screen.battle
	var ap: int = actor.ap
	await helpers.click_hex(screen, actor.hex_coordinate)
	await helpers.click_hex(screen, target)
	var surface: Node2D = battle.unit_animator.surface_for(String(actor.name))
	var proxy_ref: WeakRef = weakref(surface)
	var committed: Dictionary = integration.battle_snapshot(battle)
	var created: bool = actor.hex_coordinate == target and actor.ap == ap - 1 and battle.presentation_busy() and battle.unit_animator.active_proxy_count() == 1 and surface != actor.visual_root
	suite.check(created, "Real legal movement commits one AP and creates an independent live animation surface")
	var cancelled: bool = interrupt and counts.cancel_skip_completed_and_freed % 2 == 0
	if interrupt:
		if cancelled: battle.presentation.cancel_all()
		else:
			screen.animation_settings.skip_animations = true
			screen.animation_settings.skip_animations = false
	else: await battle.presentation.drain()
	await frames()
	var released: bool = proxy_ref.get_ref() == null and not battle.presentation_busy() and battle.presentation.active_tween_count() == 0 and battle.unit_animator.active_proxy_count() == 0 and actor.visual_root.visible and actor.visual_root.position.is_equal_approx(Vector2.ZERO) and integration.battle_snapshot(battle) == committed
	suite.check(released, "Natural completion or independent cancellation releases the motion surface without replaying any business state")
	if created and released:
		if interrupt:
			counts.cancel_skip_completed_and_freed += 1
			if cancelled: counts.cancels_completed_and_freed += 1
			else: counts.skips_completed_and_freed += 1
		else: counts.normal_moves_completed_and_freed += 1


func runtime_refs(battle: Variant) -> Array[WeakRef]:
	var refs: Array[WeakRef] = []
	for node: Node in [battle, battle.deck, battle.presentation, battle.unit_animator, battle.card_animator, battle.feedback_animator]: refs.append(weakref(node))
	for card: RefCounted in battle.deck._all_cards: refs.append(weakref(card))
	refs.append(weakref(battle._initiative_rng))
	refs.append(weakref(battle.deck._rng))
	for actor: Node in battle.grid.get_children():
		if not actor is Player and not actor is Enemy: continue
		refs.append(weakref(actor))
		refs.append(weakref(actor.visual_root))
		refs.append(weakref(actor.action_memory))
		refs.append(weakref(actor.statuses))
		if actor is Player:
			refs.append(weakref(actor.trait_runtime))
			refs.append(weakref(actor.special_rule_runtime))
	return refs


func clear_battle(screen: Variant) -> void:
	var battle: Variant = screen.battle
	var refs: Array[WeakRef] = runtime_refs(battle)
	var result_count: int = screen.run_state.completed_battles.size()
	var source_id: int = battle.get_instance_id()
	var generation: int = screen.generation
	var receipt: Dictionary = {"count": 0}
	battle.battle_finished.connect(func(_result: RefCounted) -> void: receipt.count += 1)
	battle.presentation.record_event_history = true
	battle.presentation.event_history.clear()
	await click(screen.debug_clear_button, "perform one actual development clear")
	var cleared: bool = await integration.wait_until(func() -> bool: return refs[0].get_ref() == null and screen.battle == null, "Development clear releases the actual old Battle")
	suite.battle = null
	await frames()
	var all_freed: bool = refs.all(func(reference: WeakRef) -> bool: return reference.get_ref() == null)
	var accepted: bool = cleared and all_freed and receipt.count == 1 and screen.run_state.completed_battles.size() == result_count + 1 and screen.last_battle_result.debug_clear_used
	suite.check(accepted, "One actual Debug Clear records one result and releases every Battle, physical Card, RNG, status and rule runtime weak reference")
	if accepted:
		counts.debug_clears += 1
		counts.battle_releases += 1
		counts.runtime_weakrefs_released += refs.size()
	var before: Dictionary = integration.run_snapshot(screen)
	screen._release_finished_battle(source_id, generation)
	screen._on_battle_finished(null, null, generation)
	suite.check(integration.run_snapshot(screen) == before and int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Stale release and result callbacks cannot repeat lifecycle history or retain orphan nodes")


func skip_reward(screen: Variant, skill: bool) -> void:
	var ui: Variant = screen.reward_ui if skill else screen.node_ui
	var phase: int = screen.run_state.run_phase
	var valid: bool = ui.visible and phase in [State.RunPhase.SKILL_REWARD, State.RunPhase.CARD_REWARD, State.RunPhase.TRAIT_REWARD]
	suite.check(valid, "Lifecycle enters one real visible Skill or Utility reward page")
	if valid: counts.reward_entries += 1
	await click(ui.skip_button, "skip actual reward without compensation")
	await click(ui.next_button, "leave resolved reward to route")
	var exited: bool = screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and not ui.visible and not ui.presentation_busy() and ui.active_tween_count() == 0
	suite.check(exited, "Each real reward exits once with zero confirmation Tween or presentation lock")
	if valid and exited: counts.reward_exits += 1


func abandon_battle(screen: Variant) -> void:
	var refs: Array[WeakRef] = runtime_refs(screen.battle)
	await click(screen.abandon_button, "request actual Battle abandonment")
	var button: Button = screen.abandon_confirmation.get_ok_button()
	suite.check(screen.abandon_confirmation.visible and not button.disabled, "The actual abandonment confirmation is open")
	await suite.click_at(Vector2(screen.abandon_confirmation.position) + button.get_global_rect().get_center())
	await integration.wait_until(func() -> bool: return refs[0].get_ref() == null and screen.battle == null, "Confirmed abandonment releases its Battle")
	suite.battle = null
	await frames()
	var freed: bool = screen.run_state.run_phase == State.RunPhase.ABANDONED and refs.all(func(reference: WeakRef) -> bool: return reference.get_ref() == null)
	suite.check(freed, "Actual abandonment releases every owned Battle and physical-card runtime without a victory result")
	if freed:
		counts.battle_releases += 1
		counts.runtime_weakrefs_released += refs.size()


func restart(screen: Variant) -> void:
	var old: WeakRef = weakref(screen.run_state)
	var old_members: Array[WeakRef] = []
	for index: int in screen.run_state.party_members.size(): old_members.append(weakref(screen.run_state.party_members[index]))
	await click(screen.result_ui.restart_button, "restart the completed Run with the same seed")
	await frames()
	var valid: bool = screen.run_state.run_phase == State.RunPhase.SETUP and screen.run_state.run_seed == 42 and screen.run_state.completed_battles.is_empty() and screen.run_state.selected_rewards.is_empty() and screen.run_state.visited_node_ids.is_empty() and screen.reward_model.offers_cache.is_empty() and screen.card_reward_model.offers_cache.is_empty() and screen.trait_reward_model.offers_cache.is_empty() and old.get_ref() == null and old_members.all(func(reference: WeakRef) -> bool: return reference.get_ref() == null)
	suite.check(valid, "Actual same-seed restart releases old Run/member states and creates fresh empty histories and reward caches")
	if valid: counts.restarts += 1


func sample_setup(screen: Variant, cycle: int) -> void:
	await suite.hover_at(Vector2(8, 8))
	await integration.wait_until(func() -> bool: return not tooltip_visible(suite.root), "Native tooltip is hidden before stable lifecycle sampling")
	await frames()
	var row: Dictionary = {"cycle": cycle, "phase": screen.run_state.run_phase, "owned_nodes": screen.find_children("*", "", true, false).size(), "nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)), "resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)), "static_memory": int(Performance.get_monitor(Performance.MEMORY_STATIC)), "orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), "settings_listeners": screen.animation_settings.changed.get_connections().size(), "tree_tweens": suite.get_processed_tweens().size(), "skill_tweens": screen.reward_ui.active_tween_count(), "utility_tweens": screen.node_ui.active_tween_count(), "route_tweens": screen.route_ui.active_tween_count(), "skill_busy": screen.reward_ui.presentation_busy(), "utility_busy": screen.node_ui.presentation_busy(), "route_proxies": screen.route_ui.active_proxy_count()}
	if baseline.is_empty(): baseline = row.duplicate(true)
	suite.check(row.phase == State.RunPhase.SETUP and row.owned_nodes == baseline.owned_nodes and row.nodes == baseline.nodes and row.resources == baseline.resources and row.settings_listeners == baseline.settings_listeners, "Warmed identical SETUP retains stable owned/total node and resource counts and shared-setting listeners: " + str(cycle))
	suite.check(row.orphans == 0 and row.tree_tweens == 0 and row.skill_tweens == 0 and row.utility_tweens == 0 and row.route_tweens == 0 and row.route_proxies == 0 and not row.skill_busy and not row.utility_busy, "Every stable lifecycle sample has zero proxies, Tweens, orphan nodes or input locks")
	samples.append(row)


func tooltip_visible(node: Node) -> bool:
	if node is PopupPanel and node.visible: return true
	for child: Node in node.get_children(true):
		if tooltip_visible(child): return true
	return false


func click(button: Button, label: String) -> void:
	await frames()
	var valid: bool = is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled and suite.root.get_visible_rect().encloses(button.get_global_rect())
	suite.check(valid, "Lifecycle real input targets a visible enabled Button: " + label)
	if valid: await suite.click_at(button.get_global_rect().get_center())


func frames() -> void:
	await suite.process_frame
	await suite.process_frame

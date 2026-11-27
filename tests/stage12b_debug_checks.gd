extends Resource

const Helpers = preload("res://tests/stage12a_result_checks.gd")
const Battle = preload("res://scripts/battle_test.gd")
const BattleScene = preload("res://scenes/battle_test.tscn")
const Enemy = preload("res://scripts/enemy_unit.gd")
const Player = preload("res://scripts/test_unit.gd")
const Initiative = preload("res://scripts/initiative_entry.gd")
const Diagnostics = preload("res://sandbox/combat_diagnostics.gd")
const State = preload("res://run/run_state.gd")
const Result = preload("res://run/battle_result_data.gd")
const Company = preload("res://encounters/data/dark_company.tres")
var suite: Variant
var helpers: Resource
var observations: Dictionary = {"controlled_combat_fixture": true, "sample_type": "DEBUG_ASSISTED"}


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	var before: Dictionary = suite.definitions_snapshot_12a()
	await count_and_death_checks()
	await disabled_and_terminal_checks()
	await enemy_timer_checks()
	await run_result_checks()
	suite.check(suite.definitions_snapshot_12a() == before, "Debug clear fixtures preserve all shared Character, Skill, Trait, Card, Encounter and Battlefield definitions")
	suite.ecosystem_observations["debug_clear"] = observations.duplicate(true)


func release_fixture() -> void:
	if is_instance_valid(suite.run_screen):
		suite.run_screen.shutdown()
		suite.run_screen.free()
	suite.run_screen = null
	if is_instance_valid(suite.battle):
		suite.battle.shutdown()
		suite.battle.free()
	suite.battle = null


func standalone(count: int = 3, enabled: bool = true) -> Battle:
	release_fixture()
	suite.root.size = Vector2i(1280, 800)
	var battle: Battle = BattleScene.instantiate() as Battle
	# 独立测试配置只截取克隆遭遇的出生列表，不改正式定义或属性。
	var encounter: Resource = Company.duplicate(true)
	encounter.enemy_spawns.resize(count)
	battle.encounter_data = encounter
	battle.debug_tools_enabled = enabled
	battle.debug_events = false
	battle.debug_fixed_seed = 42
	battle.enemy_turn_delay = 60.0
	suite.battle = battle
	suite.root.add_child(battle)
	suite.current_scene = battle
	await suite.process_frame
	await suite.process_frame
	suite.dogs.assign(battle.player_units)
	suite.enemies.assign(battle.enemy_units)
	if not battle.player_units.is_empty(): helpers.force_turn(battle, battle.player_units[0])
	await suite.process_frame
	return battle


func player_facts(battle: Battle) -> Array:
	var facts: Array = []
	for actor: Player in battle.player_units:
		facts.append({"id": String(actor.name), "hp": actor.hp, "ap": actor.ap, "stress": actor.stress, "hex": actor.hex_coordinate,
			"statuses": actor.statuses.entries.duplicate(true), "trait_used": actor.trait_runtime.used,
			"trait_count": actor.trait_runtime.trigger_count, "memory": actor.action_memory.snapshot()})
	return facts


func terrain_facts(battle: Battle) -> Dictionary:
	var facts: Dictionary = {}
	for coordinate: Vector2i in battle.grid.cells:
		var cell: Node2D = battle.grid.cells[coordinate]
		facts[coordinate] = [cell.terrain.resource_path, cell.walkable]
	return facts


func object_facts(battle: Battle) -> Dictionary:
	var facts: Dictionary = {}
	for coordinate: Vector2i in battle.grid.objects:
		var object: Node2D = battle.grid.objects[coordinate]
		if object.get("owner_stable_id") == null:
			facts[coordinate] = [object.get_instance_id(), object.hp, object.object_type]
	return facts


func event_count(events: Array, kind: String) -> int:
	return events.filter(func(event: Dictionary) -> bool: return event.get("kind", "") == kind).size()


func no_damage_events(events: Array) -> bool:
	return events.all(func(event: Dictionary) -> bool:
		return event.get("kind", "") not in ["DAMAGE_TAKEN", "BASIC_ATTACK", "CARD", "SKILL", "TRAIT", "HAZARD"] and not (event.get("kind", "") == "EFFECT" and int(event.get("effect", -1)) == Battle.Effect.Type.DAMAGE))


func click_button(button: Button, label: String) -> void:
	suite.check(button != null and button.is_visible_in_tree() and not button.disabled and suite.root.get_visible_rect().encloses(button.get_global_rect()), "Debug verification clicks a visible enabled real UI button: " + label)
	if button == null or not button.is_visible_in_tree() or button.disabled: return
	await suite.click_at(button.get_global_rect().get_center())
	await suite.process_frame


func count_and_death_checks() -> void:
	var counts: Array[Dictionary] = []
	for count: int in [1, 3, 5]:
		var battle := await standalone(count)
		var events: Array[Dictionary] = []
		battle.combat_event.connect(func(event: Dictionary) -> void: events.append(event.duplicate(true)))
		var diagnostics := Diagnostics.new()
		battle.combat_event.connect(diagnostics.record)
		for index: int in battle.player_units.size():
			var actor: Player = battle.player_units[index]
			actor.statuses.apply("guard")
			actor.loadout.trait_id = "predator_instinct" if index == 0 else "thick_fur"
		var actors: Array[Enemy] = battle.enemy_units.duplicate()
		actors.sort_custom(func(a: Enemy, b: Enemy) -> bool: return a.stable_order < b.stable_order)
		var order: Array[String] = []
		for actor: Enemy in actors:
			actor.statuses.apply("guard")
			actor.died.connect(func() -> void: order.append(String(actor.name)))
		var expected_order: Array[String] = []
		for actor: Enemy in actors: expected_order.append(String(actor.name))
		var players_before := player_facts(battle)
		var terrain_before := terrain_facts(battle)
		var objects_before := object_facts(battle)
		var barrier: Node2D = null
		var barrier_destroyed: Array[int] = [0]
		if count == 3:
			for coordinate: Vector2i in battle.grid.cells:
				if not battle.grid.is_blocked(coordinate) and not battle.grid.is_hazard(coordinate):
					barrier = battle.grid.add_temporary_object(coordinate, String(battle.player_units[0].name), "arcane_barrier", 3, true, true, 0)
					if barrier != null: break
			if barrier != null: barrier.destroyed.connect(func() -> void: barrier_destroyed[0] += 1)
			suite.check(barrier != null and barrier.hp == 3, "Debug target filtering fixture contains a living player-owned Arcane Barrier")
		suite.check(actors.size() == count and battle.debug_tools_enabled and battle.can_debug_clear_battle(), "Debug clear fixture contains the requested living enemy count: " + str(count))
		if count == 3:
			await suite.capture("12b-01-debug-clear-button")
			await suite.capture("12b-02-debug-clear-before")
		await click_button(battle.debug_clear_button, "standalone " + str(count) + " enemies")
		suite.check(battle.battle_state == Battle.BattleState.BATTLE_WON and battle.enemy_units.is_empty() and battle.debug_clear_used and not battle.debug_clear_pending and battle.debug_enemies_cleared == count, "One real button click clears every living enemy and reaches Victory: " + str(count))
		suite.check(order == expected_order and event_count(events, "DEATH") == count and event_count(events, "DEBUG_CLEAR") == 1 and event_count(events, "BATTLE_END") == 1, "Debug batch processes stable enemy order and emits one clear and one final result: " + str(count))
		for actor: Enemy in actors:
			suite.check(actor.hp == 0 and not actor.is_alive() and not actor.visible and actor.death_reason == "DEBUG_CLEAR" and actor.intent == null and not battle.grid.is_occupied(actor.hex_coordinate), "Debug death clears HP, visual, Intent and occupancy through the shared death chain: " + String(actor.name))
			suite.check(battle.initiative_queue.all(func(entry: Initiative) -> bool: return entry.unit != actor or entry.completed), "Dead enemy Initiative entry cannot act: " + String(actor.name))
		suite.check(events.filter(func(event: Dictionary) -> bool: return event.get("kind", "") == "DEATH").all(func(event: Dictionary) -> bool: return event.get("reason", "") == "DEBUG_CLEAR"), "Every debug death event records DEBUG_CLEAR rather than a damage source")
		suite.check(player_facts(battle) == players_before and terrain_facts(battle) == terrain_before and object_facts(battle) == objects_before, "Debug clear preserves player HP/AP/Stress, Guard/Trait state, crates and terrain: " + str(count))
		if count == 3:
			suite.check(barrier_destroyed[0] == 0 and event_count(events, "CRATE_DESTROYED") == 0, "Arcane Barrier is excluded from debug defeat targets; normal Victory lifecycle may release it without damage or destruction")
		suite.check(no_damage_events(events) and diagnostics.damage_basic == 0 and diagnostics.damage_cards == 0 and diagnostics.damage_skills == 0 and diagnostics.status_triggers.guard == 0 and diagnostics.trait_triggers.is_empty(), "Debug enemy deaths produce zero damage, damage-triggered Trait calls or Guard consumption: " + str(count))
		var exported: Dictionary = diagnostics.export_data()
		suite.check(exported.get("debug_clear_used", false) and int(exported.get("debug_enemies_cleared", 0)) == count, "Combat diagnostics record debug assistance independently of damage: " + str(count))
		suite.check(not battle.debug_clear_battle() and not battle.can_debug_clear_battle() and battle.debug_clear_button.disabled and event_count(events, "DEBUG_CLEAR") == 1, "Victory disables the button and rejects repeated API requests: " + str(count))
		if count == 3: await suite.capture("12b-03-debug-clear-victory")
		counts.append({"enemy_count": count, "death_order": order.duplicate(), "clear_events": event_count(events, "DEBUG_CLEAR"), "damage_events": event_count(events, "DAMAGE_TAKEN")})
	observations["enemy_count_cases"] = counts


func disabled_and_terminal_checks() -> void:
	var battle := await standalone(3, false)
	var before := player_facts(battle)
	suite.check(not battle.debug_tools_enabled and not battle.debug_clear_button.is_visible_in_tree() and not battle.can_debug_clear_battle() and not battle.debug_clear_battle() and battle.enemy_units.size() == 3 and not battle.debug_clear_used and player_facts(battle) == before, "Disabled debug switch hides the UI and rejects API use without changing combat state")
	battle = await standalone()
	for actor: Player in battle.player_units.duplicate(): actor.take_damage(actor.hp)
	suite.check(battle.battle_state == Battle.BattleState.BATTLE_LOST and battle.debug_clear_button.disabled and not battle.debug_clear_battle() and not battle.debug_clear_used and battle.enemy_units.size() == 3, "Defeat rejects debug clearing and keeps debug assistance false")
	var unstarted: Battle = Battle.new()
	suite.check(not unstarted.debug_tools_enabled, "A newly constructed Battle defaults debug tools to false for production-safe configuration")
	unstarted.free()


func enemy_timer_checks() -> void:
	var battle := await standalone()
	var enemy: Enemy = battle.enemy_units[0]
	battle.turn_serial += 1
	for actor: Node2D in battle.player_units + battle.enemy_units: actor.set_acting(false)
	battle._clear_selection()
	battle.initiative_queue.clear()
	battle.initiative_queue.append(Initiative.new(enemy, 1))
	for actor: Node2D in battle.player_units + battle.enemy_units:
		if actor != enemy: battle.initiative_queue.append(Initiative.new(actor, 1))
	battle.current_turn_index = 0
	battle.battle_state = Battle.BattleState.TURN_TRANSITION
	battle.enemy_turn_delay = 0.8
	var events: Array[Dictionary] = []
	battle.combat_event.connect(func(event: Dictionary) -> void: events.append(event.duplicate(true)))
	battle.start_current_unit_turn()
	suite.check(battle.battle_state == Battle.BattleState.ENEMY_UNIT_TURN and battle.current_acting_unit == enemy and battle.current_enemy_action_snapshot != null, "Enemy timer fixture starts a real locked enemy turn")
	await click_button(battle.debug_clear_button, "enemy Timer pending request")
	suite.check(battle.debug_clear_pending and not battle.debug_clear_used and battle.enemy_units.size() == 3 and battle.debug_clear_button.disabled, "One click during enemy Timer queues a pending request without killing its live actor early")
	suite.check(not battle.debug_clear_battle(), "A second clear request while pending is rejected")
	await suite.click_at(battle.debug_clear_button.get_global_rect().get_center())
	var deadline: int = Time.get_ticks_msec() + 3000
	while battle.battle_state != Battle.BattleState.BATTLE_WON and Time.get_ticks_msec() < deadline:
		await suite.create_timer(0.01).timeout
	suite.check(battle.battle_state == Battle.BattleState.BATTLE_WON and battle.debug_clear_used and not battle.debug_clear_pending and battle.debug_enemies_cleared == 3 and event_count(events, "DEBUG_CLEAR") == 1 and event_count(events, "BATTLE_END") == 1, "The queued request executes once at the enemy action safe point and needs no second click")
	var clear_index := -1
	var action_index := -1
	for index: int in events.size():
		if events[index].get("kind", "") == "ENEMY_ACTION": action_index = index
		if events[index].get("kind", "") == "DEBUG_CLEAR": clear_index = index
	suite.check(clear_index >= 0 and action_index >= 0 and action_index < clear_index, "The current enemy action completes before the pending debug batch")
	var serial: int = battle.turn_serial
	await suite.create_timer(0.05).timeout
	battle._advance_after_turn(serial - 1)
	suite.check(battle.battle_state == Battle.BattleState.BATTLE_WON and event_count(events, "BATTLE_END") == 1 and battle.current_acting_unit == null, "Stale transition callbacks after debug Victory cannot advance or finish twice")
	observations["enemy_timer"] = {"action_event_index": action_index, "clear_event_index": clear_index, "clear_events": event_count(events, "DEBUG_CLEAR")}


func run_result_checks() -> void:
	var screen: Node = await helpers.fresh()
	suite.check(helpers.start_battle_fixture(screen, 42, helpers.members()), "Debug-assisted integration starts a manually selected first Battle node")
	var cleared_total := 0
	var results: Array[Dictionary] = []
	for room_index: int in 4:
		var battle: Battle = await helpers.bind_battle(screen)
		if battle == null:
			suite.check(false, "Debug-assisted Run has its expected battle: " + str(room_index))
			return
		var enemy_count: int = battle.enemy_units.size()
		var hp_before: Array = battle.player_units.map(func(actor: Player) -> int: return actor.hp)
		suite.check(battle.debug_tools_enabled and not battle.test_controls_enabled and screen.debug_clear_button.is_visible_in_tree() and not screen.debug_clear_button.disabled, "Run permits isolated debug clearing while keeping build/map/encounter testing tools disabled")
		if room_index == 0:
			for size: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
				suite.root.size = size
				await suite.process_frame
				await suite.process_frame
				suite.check(suite.root.get_visible_rect().encloses(screen.debug_clear_button.get_global_rect()) and not screen.debug_clear_button.get_global_rect().intersects(screen.abandon_button.get_global_rect()) and not screen.debug_clear_button.get_global_rect().intersects(screen.battle_container.get_global_rect()), "Run Header debug clear remains visible and does not cover abandonment or Battle controls: " + str(size))
				await suite.capture("12b-debug-header-" + str(size.x) + "x" + str(size.y))
		await click_button(screen.debug_clear_button, "Run Header clear room " + str(room_index + 1))
		await suite.process_frame
		await suite.process_frame
		suite.battle = null
		cleared_total += enemy_count
		var snapshot: Dictionary = screen.last_battle_result.duplicate(true)
		results.append(snapshot)
		suite.check(not is_instance_valid(battle) and screen.battle == null and screen.run_state.completed_battles.size() == room_index + 1 and snapshot.result_type == "VICTORY" and snapshot.get("debug_assisted", false) and snapshot.get("debug_clear_used", false) and int(snapshot.get("debug_enemies_cleared", 0)) == enemy_count and Result.is_plain(snapshot), "Run accepts one normal VICTORY result with explicit plain debug metadata and releases its old Battle: " + str(room_index + 1))
		suite.check(screen.run_state.debug_assisted and screen.run_state.debug_clear_count == room_index + 1 and screen.run_state.debug_enemies_cleared_total == cleared_total and screen.run_state.party_members.map(func(member) -> int: return member.current_hp) == hp_before, "Run accumulates debug counts once and preserves party HP through clear: " + str(room_index + 1))
		if room_index < 3:
			suite.check(screen.run_state.run_phase == State.RunPhase.SKILL_REWARD and screen.reward_ui.visible and not screen.reward_model.resolved, "Nonfinal debug Victory enters the existing unresolved SkillReward rather than skipping reward flow")
			await click_button(screen.reward_ui.skip_button, "debug integration manual Skill Skip")
			await click_button(screen.reward_ui.next_button, "debug integration explicit Next Battle")
			suite.check(helpers.finish_route_fixture(screen), "Debug-assisted integration explicitly skips a Utility and selects the next Battle node")
		else:
			suite.check(screen.run_state.run_phase == State.RunPhase.RUN_VICTORY and screen.result_ui.visible and not screen.reward_ui.visible and not screen.debug_clear_button.is_visible_in_tree(), "Final debug Victory opens final Run Summary without a fourth SkillReward")
	var summary: Dictionary = screen.summary_data()
	suite.check(summary.debug_assisted and summary.debug_clear_count == 4 and summary.debug_enemies_cleared_total == cleared_total and int(summary.run_diagnostics.get("total_damage", -1)) == 0 and int(summary.run_diagnostics.get("debug_clear_count", 0)) == 4 and int(summary.run_diagnostics.get("debug_enemies_cleared", 0)) == cleared_total, "Summary and diagnostics report DEBUG_ASSISTED counts separately from zero player damage")
	suite.check(screen.result_ui.summary_label.text.contains("DEBUG_ASSISTED") and screen.result_ui.summary_label.text.contains("调试辅助") and not screen.result_ui.summary_label.text.contains(String.chr(0xfffd)), "Final Chinese Summary clearly labels debug assistance without replacement glyphs")
	await suite.capture("12b-04-debug-assisted-summary")
	observations["run_integration"] = {"debug_assisted": true, "debug_clear_count": 4, "enemies_cleared": cleared_total, "battle_results": results, "natural_win_rate": "not_measured"}

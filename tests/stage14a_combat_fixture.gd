extends RefCounted

const Data = preload("res://tests/stage14a_campaign_data_checks.gd")
const Setup = preload("res://run/battle_setup_data.gd")
const Adapter = preload("res://run/run_battle_adapter.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Initiative = preload("res://scripts/initiative_entry.gd")
const Force = preload("res://tests/stage12a_result_checks.gd")


func create(suite: Variant, chapter: int, kind: int, speed: float = 4.0, skip: bool = true, count: int = 2) -> Dictionary:
	var state := Data.make_state(42)
	state.party_members[0] = Member.create_for_setup("RUN_DOG_1", "DOG_A", ["heavy_blow", "arcane_bolt"])
	for slot: int in range(2, count): state.party_members.append(Member.create_for_setup("RUN_DOG_%d" % (slot + 1), "DOG_A", ["heavy_blow", "arcane_bolt"]))
	state.campaign.current_chapter = chapter
	state.route_graph = state.campaign.generate_chapter(chapter).graph
	for id: String in state.route_graph.nodes:
		if state.route_graph.get_node(id).node_type == kind: state.route_graph.current_node_id = id; break
	state.run_phase = Data.State.RunPhase.IN_BATTLE
	var prepared := Adapter.prepare(Setup.from_state(state))
	suite.check(prepared.error.is_empty() and prepared.battle != null, "Controlled real combat fixture uses original BattleSetup/Adapter")
	var engine: Variant = prepared.battle
	engine.enemy_turn_delay = 60.0
	engine.animation_settings.speed = speed
	engine.animation_settings.skip_animations = skip
	engine.animation_settings.headless_realtime = not skip
	var receipts: Array[Dictionary] = []
	engine.battle_finished.connect(func(result: RefCounted) -> void: receipts.append(result.export_data()))
	suite.root.add_child(engine)
	await suite.frames13b()
	suite.check(engine._run_initialized_ready and engine.boss_runtime != null and engine.boss_runtime.error_message.is_empty(), "Real combat initializes mechanism carrier, occupancy, initiative and diagnostics")
	return {"state": state, "engine": engine, "receipts": receipts, "sample_kind": "CONTROLLED_COMBAT_FIXTURE"}


func act(suite: Variant, engine: Variant) -> Dictionary:
	var actor: Variant = engine.boss_runtime.carrier()
	await ready(suite, engine)
	for unit: Node2D in engine.player_units + engine.enemy_units: unit.set_acting(false)
	engine._clear_selection()
	engine.initiative_queue.clear()
	engine.initiative_queue.append(Initiative.new(actor, engine.round_number))
	for unit: Node2D in engine.player_units + engine.enemy_units:
		if unit != actor: engine.initiative_queue.append(Initiative.new(unit, engine.round_number))
	engine.current_turn_index = 0
	engine.battle_state = engine.BattleState.TURN_TRANSITION
	engine.start_current_unit_turn()
	var plan: Variant = engine.current_enemy_action_snapshot
	var shown: Dictionary = engine.boss_runtime.telegraph.duplicate(true)
	engine._action_in_progress = true
	engine._execute_enemy_intent(actor, plan)
	engine._action_in_progress = false
	var after: Dictionary = engine.boss_runtime.export_data()
	var metrics: Dictionary = engine._run_diagnostics.export_data()
	engine._execute_enemy_intent(actor, plan)
	suite.check(engine.boss_runtime.export_data() == after and engine._run_diagnostics.export_data() == metrics, "Repeated enemy action callback cannot execute the same mechanism twice")
	engine._resolve_battlefield_change()
	await ready(suite, engine)
	return {"telegraph": shown, "phase": after.current_phase, "actions": after.actions.size(), "effects": after.effects.size(), "ability_id": plan.ability.ability_id if plan.ability != null else "MOVE"}


func place_player(suite: Variant, engine: Variant, target: Node2D, distance: int = 1) -> bool:
	var actor: Variant = engine.player_units[0]
	var candidates: Array[Vector2i] = []
	for coordinate: Vector2i in engine.grid.cells:
		if engine.grid.is_blocked(coordinate) or engine.grid.is_hazard(coordinate): continue
		if engine.grid.hex_distance(coordinate, target.hex_coordinate) <= distance and engine.grid.has_los(coordinate, target.hex_coordinate): candidates.append(coordinate)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y if a.y != b.y else a.x < b.x)
	if engine.grid.hex_distance(actor.hex_coordinate, target.hex_coordinate) <= distance and engine.grid.has_los(actor.hex_coordinate, target.hex_coordinate): return true
	if candidates.is_empty(): return false
	engine._move_actor(actor, candidates[0])
	engine._resolve_battlefield_change()
	await ready(suite, engine)
	return true


func hit(suite: Variant, engine: Variant, target: Node2D) -> bool:
	await ready(suite, engine)
	var actor: Variant = engine.player_units[0]
	var force := Force.new()
	force.suite = suite
	force.force_turn(engine, actor)
	var adjacent: bool = await place_player(suite, engine, target, 1)
	if not adjacent and not await place_player(suite, engine, target, 3): return false
	var skill: Resource = Skills.get_skill("heavy_blow" if adjacent else "arcane_bolt")
	var ap: int = actor.ap
	var hp: int = target.hp
	engine.select_skill(skill)
	var success: bool = engine.play_selected_skill(target.hex_coordinate)
	suite.observations14["skill_commands"] = int(suite.observations14.get("skill_commands", 0)) + 2
	suite.check(success and actor.ap == ap - skill.ap_cost and target.hp < hp, "Original configured skill performs legal damage and consumes actual AP")
	await ready(suite, engine)
	return success


func place_for_ability(suite: Variant, engine: Variant, actor: Node2D, ability_id: String) -> bool:
	var target: Variant = engine.player_units[0]
	var origin: Vector2i = target.hex_coordinate
	var ability: Resource = engine.enemy_actions.find_ability(actor, ability_id)
	var candidates: Array[Dictionary] = []
	for coordinate: Vector2i in engine.grid.cells:
		if engine.grid.is_blocked(coordinate) or engine.grid.is_hazard(coordinate): continue
		target.hex_coordinate = coordinate
		var reason: String = engine.enemy_actions.invalid_reason(actor, ability, target)
		if reason.is_empty():
			var plan: Dictionary = engine.enemy_actions._force_plan(actor, target, 2, true)
			candidates.append({"coordinate": coordinate, "hazard": engine.grid.is_hazard(plan.destination) if plan.valid else false})
		target.hex_coordinate = origin
	if candidates.is_empty(): return false
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.hazard != b.hazard: return a.hazard
		return a.coordinate.y < b.coordinate.y if a.coordinate.y != b.coordinate.y else a.coordinate.x < b.coordinate.x)
	engine._move_actor(target, candidates[0].coordinate)
	engine._resolve_battlefield_change()
	await ready(suite, engine)
	return engine.enemy_actions.invalid_reason(actor, ability, target).is_empty()


func defeat_all(suite: Variant, engine: Variant) -> void:
	var carrier: Variant = engine.boss_runtime.carrier()
	var targets: Array = engine.enemy_units.filter(func(enemy: Node2D) -> bool: return enemy != carrier)
	targets.append(carrier)
	for target: Node2D in targets:
		var attempts := 0
		while target.is_alive() and not engine.player_units.is_empty() and attempts < 80:
			if not await hit(suite, engine, target): break
			attempts += 1
		suite.check(not target.is_alive(), "Controlled legal skill actions defeat existing enemy " + String(target.name))
	await ready(suite, engine)


func ready(suite: Variant, engine: Variant) -> void:
	var started := Time.get_ticks_usec()
	await suite.wait13b(func() -> bool: return not engine.presentation_busy(), "Combat presentation drains before the next controlled action")
	suite.observations14["animation_wait_usec"] = int(suite.observations14.get("animation_wait_usec", 0)) + Time.get_ticks_usec() - started


func release(suite: Variant, fixture: Dictionary) -> void:
	var engine: Variant = fixture.engine
	var reference: WeakRef = weakref(engine)
	var mechanism: WeakRef = weakref(engine.boss_runtime)
	engine.shutdown()
	engine.free()
	fixture.engine = null
	await suite.frames13b()
	suite.check(reference.get_ref() == null and mechanism.get_ref() == null, "Battle and mechanic adapter release without retained references")

extends Resource

const Effect = preload("res://combat/combat_effect_data.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Loadout = preload("res://characters/character_loadout.gd")
const Intent = preload("res://scripts/enemy_intent.gd")
const Heavy = preload("res://characters/special/data/heavy_mastiff.tres")
const Spikes = preload("res://terrain/data/spikes.tres")

var suite: Variant
var observations: Dictionary = {}
var active_movement: Dictionary = {}


func run(test_suite: Variant) -> void:
	suite = test_suite
	await normal_distances()
	await curved_path_checks()
	await forced_checks()
	await skill_moves()
	await enemy_moves()
	await swap_checks()
	await lethal_landing_checks()
	await cancellation_checks()
	await consecutive_moves()
	await enemy_exit_checks()
	suite.ecosystem_observations["movement_animation"] = observations.duplicate(true)
	await suite.process_frame
	cleanup()
	await suite.process_frame


func fresh(players: Array[Vector2i] = [Vector2i(2, 2), Vector2i(2, 3)], enemies: Array[Vector2i] = [Vector2i(3, 2), Vector2i(8, 0), Vector2i(8, 6)], order: Array[int] = [0, 1, 2, 3, 4]) -> void:
	await suite.process_frame
	cleanup()
	await suite.fixture(order, players, enemies)
	suite.battle.enemy_turn_delay = 60.0
	suite.battle.presentation.skip_all()
	suite.battle.animation_settings.headless_realtime = true
	suite.battle.animation_settings.skip_animations = false
	suite.battle.presentation.record_event_history = true
	suite.battle.presentation.event_history.clear()
	active_movement = {}
	suite.battle.presentation.event_started.connect(func(event: Dictionary) -> void:
		if event.kind in ["UNIT_MOVE", "UNIT_SWAP"]: active_movement = event)
	suite.check(suite.battle.unit_animator != null, "Battle installs the shared unit movement presentation adapter")


func normal_distances() -> void:
	var rows: Array[Dictionary] = []
	var expected: Array[float] = [0.22, 0.36, 0.50, 0.63, 0.75]
	for length: int in range(1, 6):
		var players: Array[Vector2i] = [Vector2i(1, 1), Vector2i(0, 6)]
		var enemies: Array[Vector2i] = [Vector2i(8, 0), Vector2i(8, 6), Vector2i(7, 6)]
		await fresh(players, enemies)
		var battle: Node = suite.battle
		var actor: Node2D = suite.dogs[0]
		actor.move_range_per_ap = 5
		var origin: Vector2i = actor.hex_coordinate
		var goal := Vector2i(1 + length, 1)
		var path: Array[Vector2i] = battle.grid.get_shortest_path(origin, goal, 5)
		var rng: Array = rng_state()
		var hp: int = actor.hp
		if length == 3: spike(Vector2i(2, 1))
		var clock := {"started": 0, "completed": 0}
		battle.presentation.event_started.connect(func(started: Dictionary) -> void:
			if started.kind == "UNIT_MOVE": clock.started = Time.get_ticks_usec())
		battle.presentation.event_completed.connect(func(completed: Dictionary) -> void:
			if completed.kind == "UNIT_MOVE": clock.completed = Time.get_ticks_usec())
		await click_hex(origin)
		await click_hex(goal)
		var event: Dictionary = last_event("UNIT_MOVE")
		suite.check(actor.hex_coordinate == goal and actor.ap == 2 and not battle.grid.is_occupied(origin) and battle.grid.is_occupied(goal), "Normal movement commits AP and occupancy before its visual completion: " + str(length))
		suite.check(not event.is_empty() and event.path == joined_path(origin, path) and event.points.size() == length + 1 and event.is_read_only() and event.path.is_read_only(), "Movement snapshot retains the exact pre-execution BFS path including origin: " + str(length))
		var base_duration: float = battle.unit_animator.move_duration(length)
		suite.check(is_equal_approx(base_duration, expected[length - 1]) and is_equal_approx(float(event.duration), expected[length - 1]), "Normal one-to-five-hex timing follows the approved duration table: " + str(length))
		var middle: Dictionary = await move_middle([String(actor.name)])
		suite.check(not middle.is_empty(), "Normal movement exposes a real intermediate visual position: " + str(length))
		await battle.presentation.drain()
		suite.check(surface_aligned(actor) and battle.unit_animator.active_proxy_count() == 0 and paths_clear() and rng_state() == rng, "Normal movement finishes at its authoritative center, clears paths and consumes no RNG: " + str(length))
		var elapsed: float = float(int(clock.completed) - int(clock.started)) / 1000000.0
		suite.check(int(clock.started) > 0 and int(clock.completed) > int(clock.started) and absf(elapsed - battle.animation_settings.duration(base_duration)) < 0.12, "Observed full movement duration includes its landing settle within a 0.12-second scheduling tolerance: " + str(length))
		if length == 3: suite.check(actor.hp == hp and suite.diagnostics.terrain_metrics.hazard_triggers == 0, "Visual traversal through a spike hex does not introduce an intermediate gameplay landing")
		rows.append({"hex_count": length, "base_duration": base_duration, "observed_duration": elapsed, "path": event.get("path", []), "intermediate": middle})
	observations["normal_distances"] = rows


func curved_path_checks() -> void:
	var players: Array[Vector2i] = [Vector2i(1, 2), Vector2i(0, 6)]
	var enemies: Array[Vector2i] = [Vector2i(8, 0), Vector2i(8, 6), Vector2i(7, 6)]
	await fresh(players, enemies)
	var battle: Node = suite.battle
	var actor: Node2D = suite.dogs[0]
	actor.move_range_per_ap = 6
	battle.grid.set_walkable(Vector2i(3, 2), false)
	var origin: Vector2i = actor.hex_coordinate
	var goal := Vector2i(5, 2)
	var path: Array[Vector2i] = battle.grid.get_shortest_path(origin, goal, 6)
	suite.check(path.size() >= 5 and not path.has(Vector2i(3, 2)), "Real BFS takes a multi-hex detour around the blocked center")
	var clock := {"started": 0}
	battle.presentation.event_started.connect(func(event: Dictionary) -> void:
		if event.kind == "UNIT_MOVE": clock.started = Time.get_ticks_usec(), CONNECT_ONE_SHOT)
	await click_hex(origin)
	await click_hex(goal)
	var event: Dictionary = last_event("UNIT_MOVE")
	var committed: Dictionary = runtime_state()
	var cells: Dictionary = cell_state()
	push_click(battle.grid.to_global(battle.grid.hex_to_pixel(goal)))
	battle._on_end_turn_pressed()
	if not battle.deck.hand.is_empty(): battle.select_card(battle.deck.hand[0])
	suite.check(runtime_state() == committed and battle.presentation.is_busy(), "Real repeated movement, card selection and End Turn reject an active movement lock")
	var samples: Array[Dictionary] = []
	var global_points: Array[Vector2] = []
	for point: Vector2 in event.points: global_points.append(battle.grid.to_global(point))
	var seconds: float = battle.animation_settings.duration(battle.unit_animator.move_duration(path.size()))
	var deadline: int = Time.get_ticks_msec() + 5000
	var captured := false
	while battle.presentation.is_busy() and Time.get_ticks_msec() < deadline:
		var surface: Node2D = battle.unit_animator.surface_for(String(actor.name))
		if int(clock.started) > 0 and is_instance_valid(surface):
			var elapsed: float = float(Time.get_ticks_usec() - int(clock.started)) / 1000000.0
			var progress: float = path_progress(surface.global_position, global_points)
			if samples.is_empty() or elapsed - float(samples.back().seconds) >= 0.004:
				samples.append({"seconds": elapsed, "progress": progress, "position": surface.global_position, "rotation": surface.rotation, "scale": surface.scale})
			if not captured and progress > 0.12 and progress < 0.75:
				suite.check(not battle.unit_animator.path_overlay.active_paths.is_empty() and cell_state() == cells, "Moving path overlay is visible without modifying terrain, occupancy or action range flags")
				await suite.capture("12c-10-player-detour-middle")
				await suite.capture("12c-11-transient-hex-path-highlight")
				captured = true
		await suite.process_frame
	suite.check(not battle.presentation.is_busy() and captured and samples.size() >= 8, "One complete detour movement yields real position samples and a middle-frame capture")
	var buckets: Array[float] = []
	for fraction: float in [0.1, 0.2, 0.4, 0.6, 0.8, 0.9]: buckets.append(sample_at(samples, seconds * fraction))
	var initial_speed: float = (buckets[1] - buckets[0]) / 0.1
	var middle_speed: float = (buckets[3] - buckets[2]) / 0.2
	var final_speed: float = (buckets[5] - buckets[4]) / 0.1
	suite.check(middle_speed > initial_speed * 1.3 and middle_speed > final_speed * 1.3, "Equal-time path-length samples prove overall Ease-In-Out: middle faster than start and finish")
	var monotonic := true
	for index: int in range(1, samples.size()): monotonic = monotonic and float(samples[index].progress) + 0.0001 >= float(samples[index - 1].progress)
	suite.check(monotonic and event.path == joined_path(origin, path) and surface_aligned(actor) and paths_clear(), "Detour visual follows the immutable BFS polyline continuously and ends at the logical center")
	var vertex_speeds: Array[float] = []
	var crosses_without_stop := true
	for vertex: int in range(1, global_points.size() - 1):
		var progress: float = path_progress(global_points[vertex], global_points)
		if progress < 0.15 or progress > 0.85: continue
		for index: int in range(1, samples.size()):
			if float(samples[index - 1].progress) <= progress and float(samples[index].progress) >= progress:
				var speed: float = (float(samples[index].progress) - float(samples[index - 1].progress)) / maxf(float(samples[index].seconds) - float(samples[index - 1].seconds), 0.0001)
				vertex_speeds.append(speed)
				crosses_without_stop = crosses_without_stop and speed > middle_speed / seconds * 0.25
				break
	suite.check(vertex_speeds.size() >= 2 and crosses_without_stop, "Internal hex-center crossings retain speed instead of restarting an ease tween at each hex")
	await suite.capture("12c-12-player-movement-final")
	observations["detour_ease"] = {"path": event.path, "samples": samples, "sample_fractions": [0.1, 0.2, 0.4, 0.6, 0.8, 0.9], "progress_buckets": buckets, "initial_speed": initial_speed, "middle_speed": middle_speed, "final_speed": final_speed, "vertex_speeds": vertex_speeds, "duration": seconds}


func forced_checks() -> void:
	var rows: Array[Dictionary] = []
	for pull: bool in [false, true]:
		var enemies: Array[Vector2i] = [Vector2i(5 if pull else 3, 2), Vector2i(8, 0), Vector2i(8, 6)]
		var players: Array[Vector2i] = [Vector2i(2, 2), Vector2i(2, 3)]
		await fresh(players, enemies)
		var source: Node2D = suite.dogs[0]
		var target: Node2D = suite.enemies[0]
		var origin: Vector2i = target.hex_coordinate
		resolve(source, target, movement_effect(Effect.Type.PULL if pull else Effect.Type.PUSH, 2))
		var event: Dictionary = last_event("UNIT_MOVE")
		var middle: Dictionary = await move_middle([String(target.name)])
		suite.check(target.hex_coordinate == Vector2i(3 if pull else 5, 2) and event.path.size() == 3 and not middle.is_empty(), "Real two-hex forced movement uses its actual path: " + ("PULL" if pull else "PUSH"))
		suite.check(suite.battle.unit_animator.move_duration(2, true) < suite.battle.unit_animator.move_duration(2), "Forced movement is faster than ordinary movement")
		await suite.capture("12c-15-pull-middle" if pull else "12c-14-push-middle")
		await suite.battle.presentation.drain()
		suite.check(surface_aligned(target) and paths_clear(), "Forced movement restores final center and clears highlights")
		rows.append({"kind": "PULL" if pull else "PUSH", "path": event.path, "intermediate": middle})
	for mode: String in ["wall", "occupied", "rooted", "braced_zero", "braced_one", "anchor_zero", "anchor_one", "massive"]:
		await fresh()
		var source: Node2D = suite.dogs[0]
		var target: Node2D = suite.enemies[0]
		var distance := 2
		var expected_distance := 0
		if mode == "wall": suite.battle.grid.set_walkable(Vector2i(4, 2), false)
		elif mode == "occupied": place(suite.dogs[1], Vector2i(4, 2))
		elif mode == "rooted": target.statuses.apply("rooted")
		elif mode.begins_with("braced"):
			target.statuses.apply("braced")
			distance = 1 if mode == "braced_zero" else 2
			expected_distance = 0 if mode == "braced_zero" else 1
		else:
			source = suite.enemies[0]
			target = suite.dogs[0]
			if mode == "massive":
				target.character_data = Heavy
				target.hp = target.max_hp
			else:
				equip("bodyguard", "anchor_stance")
				distance = 1 if mode == "anchor_zero" else 2
				expected_distance = 0 if mode == "anchor_zero" else 1
		var origin: Vector2i = target.hex_coordinate
		resolve(source, target, movement_effect(Effect.Type.PUSH, distance))
		var moved: int = suite.battle.grid.hex_distance(origin, target.hex_coordinate)
		suite.check(moved == expected_distance and move_events().size() == (0 if expected_distance == 0 else 1), "Blocked, immune and reduced forced movement animates exactly the actual distance: " + mode)
		if expected_distance == 0:
			suite.check(not suite.battle.presentation.is_busy() and suite.battle.unit_animator.active_proxy_count() == 0 and paths_clear(), "A zero-hex forced result never creates a fake successful move: " + mode)
		else:
			suite.check(last_event("UNIT_MOVE").path.size() == 2, "Reduced forced movement snapshot contains one real step: " + mode)
			await suite.battle.presentation.drain()
			suite.check(surface_aligned(target), "Reduced movement restores the final logical center: " + mode)
		if mode.begins_with("braced"): suite.check(not target.statuses.has("braced"), "Legal reduced push consumes Braced once: " + mode)
		if mode.begins_with("anchor"): suite.check(target.trait_runtime.used and target.trait_runtime.trigger_count == 1, "Legal reduced push consumes Anchor once: " + mode)
		rows.append({"mode": mode, "actual_distance": moved, "movement_events": move_events().size()})
	observations["forced"] = rows


func skill_moves() -> void:
	var rows: Array[Dictionary] = []
	for id: String in ["rescue_step", "protector_step", "pounce", "ghost_retreat", "overrun"]:
		var players: Array[Vector2i] = [Vector2i(2, 2), Vector2i(4, 2) if id == "protector_step" else Vector2i(2, 3)]
		var enemies: Array[Vector2i] = [Vector2i(4 if id == "pounce" else 3, 2), Vector2i(8, 0), Vector2i(8, 6)]
		if id in ["rescue_step", "protector_step", "ghost_retreat"]: enemies[0] = Vector2i(7, 0)
		await fresh(players, enemies)
		equip(id)
		var owner: Node2D = suite.dogs[0]
		var moved: Node2D = suite.dogs[1] if id == "rescue_step" else owner
		var goal: Vector2i = Vector2i(1, 3) if id == "rescue_step" else (Vector2i(0, 2) if id == "ghost_retreat" else Vector2i(3, 2))
		if id == "pounce":
			suite.enemies[0].max_hp = 100
			suite.enemies[0].hp = 100
		if id == "overrun": suite.enemies[0].hp = 1
		await select_skill()
		if id in ["rescue_step", "protector_step", "pounce"]:
			await click_hex(suite.enemies[0].hex_coordinate if id == "pounce" else suite.dogs[1].hex_coordinate)
			suite.check(owner.ap == 3 and suite.battle.selected_skill != null and move_events().is_empty(), "Two-stage skill target selection remains free of movement and AP payment: " + id)
		await click_hex(suite.enemies[0].hex_coordinate if id == "overrun" else goal)
		var middle: Dictionary = await move_middle([String(moved.name)])
		suite.check(moved.hex_coordinate == goal and owner.ap == 3 - Skills.get_skill(id).ap_cost and not middle.is_empty(), "Real skill input commits its approved cost and actual movement: " + id)
		if id == "protector_step": suite.check(suite.dogs[1].statuses.has("guard"), "Protector Step grants only its existing friendly Guard")
		if id == "pounce": suite.check(suite.enemies[0].hp < 100, "Pounce retains its actual one-attack result after its real move")
		if id == "ghost_retreat": suite.check(owner.statuses.has("guard"), "Ghost Retreat retains its existing no-adjacent-enemy Guard")
		if id == "overrun": suite.check(not suite.enemies[0].is_alive() and owner.statuses.has("guard"), "Overrun advances only after its real kill and grants existing Guard")
		var names := {"pounce": "12c-16-pounce-middle", "rescue_step": "12c-17-rescue-step-middle", "protector_step": "12c-17b-protector-step-middle", "ghost_retreat": "12c-16b-ghost-retreat-middle", "overrun": "12c-16c-overrun-middle"}
		await suite.capture(names[id])
		await suite.battle.presentation.drain()
		suite.check(surface_aligned(moved) and paths_clear(), "Skill movement finishes at its authoritative center: " + id)
		rows.append({"skill": id, "movement": last_event("UNIT_MOVE"), "intermediate": middle})
	observations["skill_moves"] = rows


func enemy_moves() -> void:
	var players: Array[Vector2i] = [Vector2i(2, 2), Vector2i(0, 6)]
	var enemies: Array[Vector2i] = [Vector2i(6, 2), Vector2i(8, 0), Vector2i(8, 6)]
	await fresh(players, enemies)
	var actor: Node2D = suite.enemies[0]
	actor.move_range = 2
	var plan := Intent.new()
	plan.type = Intent.Type.MOVE
	plan.target_hex = Vector2i(4, 2)
	var rng: Array = rng_state()
	suite.execute_plan(actor, plan)
	var ordinary: Dictionary = await move_middle([String(actor.name)])
	suite.check(actor.hex_coordinate == Vector2i(4, 2) and last_event("UNIT_MOVE").path.size() == 3 and not ordinary.is_empty(), "Locked ordinary enemy MOVE uses the same real path animation")
	await suite.capture("12c-13-enemy-movement-middle")
	await suite.battle.presentation.drain()
	suite.check(surface_aligned(actor) and rng_state() == rng, "Enemy presentation preserves its final center and existing RNG results")
	players.assign([Vector2i(7, 2), Vector2i(0, 6)])
	enemies.assign([Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2)])
	await fresh(players, enemies)
	actor = suite.configure_enemy(0, "assassin")
	suite.dogs[0].hp = 5
	for hex: Vector2i in suite.battle.grid.cells:
		if hex.y != 2 and hex != suite.dogs[1].hex_coordinate: suite.battle.grid.set_walkable(hex, false)
	suite.battle.refresh_enemy_intents()
	var locked: RefCounted = actor.intent.snapshot()
	suite.check(locked.ability != null and locked.ability.ability_id == "shadow_step" and locked.target_hex == Vector2i(4, 2), "Controlled assassin locks its existing occupied-intermediate Shadow Step")
	suite.execute_plan(actor, locked)
	var shadow_event: Dictionary = last_event("UNIT_MOVE")
	var shadow: Dictionary = await move_middle([String(actor.name)])
	suite.check(actor.hex_coordinate == Vector2i(4, 2) and shadow_event.path == [Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2)] and not shadow.is_empty(), "Shadow Step animates its approved path through occupied intermediate units")
	await suite.capture("12c-13b-shadow-step-middle")
	await suite.battle.presentation.drain()
	suite.check(surface_aligned(actor) and actor.ability_cooldowns.get("shadow_step", 0) == 2 and paths_clear(), "Shadow Step retains its real cooldown and clears movement presentation")
	observations["enemy_moves"] = {"ordinary": ordinary, "shadow": shadow, "shadow_path": shadow_event.get("path", [])}


func swap_checks() -> void:
	var rows: Array[Dictionary] = []
	for id: String in ["interpose", "phase_exchange"]:
		var players: Array[Vector2i] = [Vector2i(2, 2), Vector2i(5, 2) if id == "phase_exchange" else Vector2i(2, 3)]
		var enemies: Array[Vector2i] = [Vector2i(8, 0), Vector2i(8, 6), Vector2i(7, 6)]
		await fresh(players, enemies)
		equip(id)
		var first: Node2D = suite.dogs[0]
		var second: Node2D = suite.dogs[1]
		var first_origin: Vector2i = first.hex_coordinate
		var second_origin: Vector2i = second.hex_coordinate
		await select_skill()
		await click_hex(second_origin)
		var committed: Dictionary = runtime_state()
		push_click(suite.battle.grid.to_global(suite.battle.grid.hex_to_pixel(first_origin)))
		suite.check(runtime_state() == committed and first.hex_coordinate == second_origin and second.hex_coordinate == first_origin and suite.battle.grid.is_occupied(first_origin) and suite.battle.grid.is_occupied(second_origin), "Swap atomically commits both occupied cells and rejects a second submission: " + id)
		var event: Dictionary = last_event("UNIT_SWAP")
		var middle: Dictionary = await move_middle([String(first.name), String(second.name)])
		suite.check(event.units.size() == 2 and not middle.is_empty() and suite.battle.unit_animator.active_proxy_count() == 2, "Both swap units have simultaneous intermediate visual motion: " + id)
		await suite.capture("12c-18-interpose-simultaneous-swap" if id == "interpose" else "12c-18b-phase-exchange-simultaneous-swap")
		await suite.battle.presentation.drain()
		suite.check(surface_aligned(first) and surface_aligned(second) and paths_clear() and first.statuses.has("guard") == (id == "interpose"), "Swap final visuals and existing Guard agree with each unit's logical result: " + id)
		rows.append({"skill": id, "event": event, "intermediate": middle})
	observations["swaps"] = rows


func lethal_landing_checks() -> void:
	var players: Array[Vector2i] = [Vector2i(2, 2), Vector2i(2, 3)]
	var enemies: Array[Vector2i] = [Vector2i(4, 2), Vector2i(8, 0), Vector2i(8, 6)]
	await fresh(players, enemies)
	equip("pounce")
	suite.dogs[0].hp = 1
	spike(Vector2i(3, 2))
	var target: Node2D = suite.enemies[0]
	var hp: int = target.hp
	await select_skill()
	await click_hex(target.hex_coordinate)
	await click_hex(Vector2i(3, 2))
	suite.check(not suite.dogs[0].is_alive() and suite.dogs[0].hex_coordinate == Vector2i(3, 2) and not suite.battle.grid.is_occupied(Vector2i(3, 2)) and target.hp == hp, "Lethal Pounce landing commits death and releases occupancy without the interrupted follow-up attack")
	suite.battle.presentation.skip_all()
	suite.check(paths_clear() and suite.battle.unit_animator.active_proxy_count() == 0, "Lethal landing proxies can be completed without retaining the dead unit")
	for id: String in ["interpose", "phase_exchange"]:
		for death_side: String in ["source", "target", "both"]:
			await fresh()
			equip(id)
			var first: Node2D = suite.dogs[0]
			var second: Node2D = suite.dogs[1]
			var first_origin: Vector2i = first.hex_coordinate
			var second_origin: Vector2i = second.hex_coordinate
			if death_side in ["source", "both"]:
				first.hp = 1
				spike(second_origin)
			if death_side in ["target", "both"]:
				second.hp = 1
				spike(first_origin)
			await select_skill()
			await click_hex(second_origin)
			suite.check(first.hex_coordinate == second_origin and second.hex_coordinate == first_origin and first.is_alive() == (death_side == "target") and second.is_alive() == (death_side == "source"), "Swap preserves source-then-target real landing results even after death: " + id + "/" + death_side)
			suite.check(suite.battle.grid.is_occupied(second_origin) == first.is_alive() and suite.battle.grid.is_occupied(first_origin) == second.is_alive(), "Lethal swap releases precisely the dead units' new cells: " + id + "/" + death_side)
			suite.battle.presentation.skip_all()
			suite.check(paths_clear() and suite.battle.unit_animator.active_proxy_count() == 0 and not suite.battle.presentation.is_busy(), "Lethal swap Skip clears both proxies and the input lock: " + id + "/" + death_side)
	observations["lethal_landings"] = {"interrupted_pounce_attack_checked": true, "swap_death_cases": 6, "visual_damage_order_reserved_for_feedback_gate": true}


func cancellation_checks() -> void:
	var rows: Array[Dictionary] = []
	for mode: String in ["cancel", "skip", "debug_clear", "free"]:
		var players: Array[Vector2i] = [Vector2i(1, 2), Vector2i(0, 6)]
		var enemies: Array[Vector2i] = [Vector2i(8, 0), Vector2i(8, 6), Vector2i(7, 6)]
		await fresh(players, enemies)
		var battle: Node = suite.battle
		var actor: Node2D = suite.dogs[0]
		actor.move_range_per_ap = 5
		await click_hex(actor.hex_coordinate)
		await click_hex(Vector2i(5, 2))
		var middle: Dictionary = await move_middle([String(actor.name)])
		suite.check(not middle.is_empty(), "Lifecycle fixture cancels a genuinely moving visual: " + mode)
		var committed: Dictionary = runtime_state()
		if mode == "free":
			var weak: WeakRef = weakref(battle)
			await suite.process_frame
			cleanup()
			await suite.process_frame
			suite.check(weak.get_ref() == null, "Scene release disposes the moving Battle and all proxy callbacks")
			rows.append({"mode": mode, "old_battle_released": weak.get_ref() == null})
			continue
		if mode == "cancel": battle.presentation.cancel_all()
		elif mode == "skip": await suite.click_at(battle.animation_skip_control.get_global_rect().get_center())
		else: await suite.click_at(battle.debug_clear_button.get_global_rect().get_center())
		suite.check(not battle.presentation.is_busy() and battle.presentation.active_tween_count() == 0 and battle.unit_animator.active_proxy_count() == 0 and paths_clear() and surface_aligned(actor), "Movement cleanup restores authoritative centers, path overlays and Tweens: " + mode)
		if mode != "debug_clear": suite.check(runtime_state() == committed and battle._can_player_act(), "Cancel or Skip preserves the committed AP/occupancy result and unlocks input: " + mode)
		else:
			suite.check(battle.battle_state == suite.Battle.BattleState.BATTLE_WON, "Debug Clear during movement keeps its existing Victory contract")
			await suite.capture("12c-38-debug-clear-during-movement")
		rows.append({"mode": mode, "paths_clear": paths_clear(), "active_proxies": battle.unit_animator.active_proxy_count(), "busy": battle.presentation.is_busy()})
	observations["cancellation"] = rows


func consecutive_moves() -> void:
	var rows: Array[Dictionary] = []
	for mode: String in ["finish", "skip", "reset_then_cancel"]:
		var players: Array[Vector2i] = [Vector2i(1, 2), Vector2i(0, 6)]
		var enemies: Array[Vector2i] = [Vector2i(8, 0), Vector2i(8, 6), Vector2i(7, 6)]
		await fresh(players, enemies)
		var battle: Node = suite.battle
		var actor: Node2D = suite.dogs[0]
		var effect: Resource = movement_effect(Effect.Type.MOVE_SELF, 2)
		resolve(actor, actor, effect, Vector2i(3, 2))
		resolve(actor, actor, effect, Vector2i(5, 2))
		var events: Array = move_events()
		suite.check(events.size() == 2 and actor.hex_coordinate == Vector2i(5, 2) and battle.unit_animator.active_proxy_count() == 1 and not actor.visual_root.visible, "Two committed real moves share one persistent proxy instead of showing the final logical unit early: " + mode)
		var middle: Dictionary = await move_middle([String(actor.name)])
		suite.check(not middle.is_empty(), "Consecutive movement is sampled while the first real visual is moving: " + mode)
		var committed: Dictionary = runtime_state()
		var boundary := {"checked": false, "proxy_count": -1, "original_hidden": false, "position": Vector2.ZERO}
		if mode == "finish":
			battle.presentation.event_completed.connect(func(event: Dictionary) -> void:
				if int(event.get("event_id", -1)) == int(events[0].event_id):
					boundary.checked = true
					boundary.proxy_count = battle.unit_animator.active_proxy_count()
					boundary.original_hidden = not actor.visual_root.visible
					boundary.position = battle.unit_animator.surface_for(String(actor.name)).global_position)
			await battle.presentation.drain()
			suite.check(boundary.checked and boundary.proxy_count == 1 and boundary.original_hidden and Vector2(boundary.position).is_equal_approx(battle.grid.to_global(battle.grid.hex_to_pixel(Vector2i(3, 2)))), "The first completed event keeps its proxy at the intermediate cell until the second queued move")
		elif mode == "skip":
			await suite.click_at(battle.animation_skip_control.get_global_rect().get_center())
		else:
			battle.unit_animator.reset_visuals()
			battle.presentation.cancel_all()
		suite.check(runtime_state() == committed and not battle.presentation.is_busy() and battle.unit_animator.active_proxy_count() == 0 and paths_clear() and actor.visual_root.position == Vector2.ZERO and surface_aligned(actor), "Final completion and repeated cleanup restore the original actor-local zero pose and committed logical destination: " + mode)
		rows.append({"mode": mode, "boundary": boundary.duplicate(true), "movement_events": events.size(), "final_hex": actor.hex_coordinate})
	observations["consecutive_moves"] = rows


func enemy_exit_checks() -> void:
	var rows: Array[Dictionary] = []
	for mode: String in ["skip", "remove_child"]:
		var players: Array[Vector2i] = [Vector2i(1, 2), Vector2i(0, 6)]
		var enemies: Array[Vector2i] = [Vector2i(6, 2), Vector2i(8, 0), Vector2i(8, 6)]
		var order: Array[int] = [0, 2, 1, 3, 4]
		await fresh(players, enemies, order)
		var battle: Node = suite.battle
		var actor: Node2D = suite.enemies[0]
		actor.move_range = 2
		battle.enemy_turn_delay = 0.01
		battle.refresh_enemy_intents()
		await suite.click_at(battle.end_turn_button.get_global_rect().get_center())
		var deadline: int = Time.get_ticks_msec() + 5000
		while not battle.presentation.is_busy() and Time.get_ticks_msec() < deadline: await suite.process_frame
		var middle: Dictionary = await move_middle([String(actor.name)])
		suite.check(not middle.is_empty() and battle.current_acting_unit == actor and battle.battle_state == suite.Battle.BattleState.ENEMY_UNIT_TURN, "Actual enemy turn waits for its real movement drain: " + mode)
		var serial: int = battle.turn_serial
		var events: int = suite.diagnostics.events.size()
		var turn_ends: int = suite.diagnostics.events.filter(func(event: Dictionary) -> bool: return event.kind == "TURN_END").size()
		var triggers: Array = suite.dogs.map(func(dog: Node2D) -> int: return dog.trait_runtime.trigger_count)
		if mode == "skip":
			await suite.click_at(battle.animation_skip_control.get_global_rect().get_center())
			deadline = Time.get_ticks_msec() + 3000
			while battle.current_acting_unit != suite.dogs[1] and Time.get_ticks_msec() < deadline: await suite.process_frame
			suite.check(battle.current_acting_unit == suite.dogs[1] and battle._can_player_act() and battle.turn_serial == serial + 1 and suite.diagnostics.events.filter(func(event: Dictionary) -> bool: return event.kind == "TURN_END").size() == turn_ends + 1, "Normal Skip drains the enemy presentation and advances exactly once to the next real player turn")
			suite.check(actor.visual_root.position == Vector2.ZERO and surface_aligned(actor) and paths_clear(), "Normal enemy Skip releases the proxy and restores the actor-local pose")
			rows.append({"mode": mode, "advanced_once": battle.turn_serial == serial + 1})
		else:
			var weak: WeakRef = weakref(battle)
			suite.root.remove_child(battle)
			var exit_serial: int = battle.turn_serial
			await suite.process_frame
			await suite.process_frame
			suite.check(battle.turn_serial == exit_serial and exit_serial == serial + 1 and suite.diagnostics.events.size() == events and suite.diagnostics.events.filter(func(event: Dictionary) -> bool: return event.kind == "TURN_END").size() == turn_ends and suite.dogs.map(func(dog: Node2D) -> int: return dog.trait_runtime.trigger_count) == triggers, "Direct scene removal during enemy await drain adds no later turn-end, trait trigger or business event")
			suite.check(not battle.presentation.is_busy() and battle.presentation.active_tween_count() == 0 and battle.unit_animator.active_proxy_count() == 0 and paths_clear() and actor.visual_root.position == Vector2.ZERO and actor.visual_root.scale == Vector2.ONE and is_zero_approx(actor.visual_root.rotation), "Child exit order cannot move the restored actor-local visual to grid coordinates")
			battle.free()
			suite.battle = null
			await suite.process_frame
			suite.check(weak.get_ref() == null, "A directly removed moving Battle can then be freed without retaining its callbacks")
			rows.append({"mode": mode, "events_before": events, "turn_ends_before": turn_ends, "serial_increment": exit_serial - serial, "released": weak.get_ref() == null})
	observations["enemy_exit"] = rows


func equip(id: String, trait_id: String = "") -> void:
	var configuration := Loadout.new()
	configuration.active_skill_ids = [id, "", ""]
	configuration.trait_id = trait_id
	suite.check(suite.dogs[0].try_set_loadout(configuration), "Movement fixture equips a real NORMAL skill/Trait: " + id + "/" + trait_id)
	suite.battle._update_ui()


func resolve(source: Node2D, target: Node2D, effect: Resource, destination: Vector2i = Vector2i.ZERO) -> Dictionary:
	suite.battle._action_in_progress = true
	var result: Dictionary = suite.battle.effects.resolve(source, target, [effect], destination, "TEST")
	suite.battle._action_in_progress = false
	suite.battle._resolve_battlefield_change()
	return result


func movement_effect(kind: int, distance: int) -> Resource:
	var effect := Effect.make(kind)
	effect.distance = distance
	return effect


func move_middle(names: Array[String]) -> Dictionary:
	var battle: Node = suite.battle
	var previous: Dictionary = {}
	var deadline: int = Time.get_ticks_msec() + 4000
	while battle.presentation.is_busy() and Time.get_ticks_msec() < deadline:
		var sample: Dictionary = {}
		var all_moving := true
		for unit_id: String in names:
			var surface: Node2D = battle.unit_animator.surface_for(unit_id)
			if not is_instance_valid(surface) or not surface.is_visible_in_tree():
				all_moving = false
				continue
			var position: Vector2 = surface.global_position
			if not previous.has(unit_id) or position.is_equal_approx(previous[unit_id]): all_moving = false
			var progress := -1.0
			for index: int in active_movement.get("units", []).size():
				if String(active_movement.units[index].unit_id) != unit_id: continue
				var points: Array[Vector2] = []
				var local_points: Array = active_movement.point_paths[index] if active_movement.kind == "UNIT_SWAP" else active_movement.points
				for point: Vector2 in local_points: points.append(battle.grid.to_global(point))
				progress = path_progress(position, points)
			if progress < 0.15 or progress > 0.85: all_moving = false
			sample[unit_id] = {"position": position, "previous": previous.get(unit_id, position), "path_progress": progress, "rotation": surface.rotation, "scale": surface.scale}
			previous[unit_id] = position
		if all_moving and sample.size() == names.size(): return sample
		await suite.process_frame
	return {}


func last_event(kind: String) -> Dictionary:
	for index: int in range(suite.battle.presentation.event_history.size() - 1, -1, -1):
		var event: Dictionary = suite.battle.presentation.event_history[index]
		if event.kind == kind: return event
	return {}


func move_events() -> Array:
	return suite.battle.presentation.event_history.filter(func(event: Dictionary) -> bool: return event.kind in ["UNIT_MOVE", "UNIT_SWAP"])


func paths_clear() -> bool:
	if not is_instance_valid(suite.battle.unit_animator.path_overlay): return true
	var overlay: Node2D = suite.battle.unit_animator.path_overlay
	return overlay.active_paths.is_empty() and overlay.active_points.is_empty()


func surface_aligned(actor: Node2D) -> bool:
	var surface: Node2D = suite.battle.unit_animator.surface_for(String(actor.name))
	return is_instance_valid(surface) and surface.global_position.is_equal_approx(suite.battle.grid.to_global(suite.battle.grid.hex_to_pixel(actor.hex_coordinate))) and is_zero_approx(surface.rotation) and surface.scale.is_equal_approx(Vector2.ONE)


func rng_state() -> Array:
	return [suite.battle._initiative_rng.state, suite.battle.deck._rng.state]


func runtime_state() -> Dictionary:
	var units: Array = []
	for actor: Node2D in suite.battle.player_units + suite.battle.enemy_units:
		units.append({"name": String(actor.name), "hp": actor.hp, "ap": actor.get("ap"), "hex": actor.hex_coordinate, "statuses": actor.statuses.entries.duplicate(true)})
	return {"units": units, "turn_serial": suite.battle.turn_serial, "state": suite.battle.battle_state, "rng": rng_state()}


func cell_state() -> Dictionary:
	var cells: Dictionary = {}
	for coordinate: Vector2i in suite.battle.grid.cells:
		var cell: Node = suite.battle.grid.cells[coordinate]
		cells[coordinate] = [cell.terrain, cell.walkable, cell.reachable, cell.attackable, cell.occupied]
	return cells


func joined_path(origin: Vector2i, path: Array[Vector2i]) -> Array[Vector2i]:
	var result: Array[Vector2i] = [origin]
	result.append_array(path)
	return result


func path_progress(position: Vector2, points: Array[Vector2]) -> float:
	var total := 0.0
	for index: int in range(1, points.size()): total += points[index - 1].distance_to(points[index])
	var travelled := 0.0
	var best_distance := INF
	var best_travelled := 0.0
	for index: int in range(1, points.size()):
		var start: Vector2 = points[index - 1]
		var edge: Vector2 = points[index] - start
		var fraction: float = clampf((position - start).dot(edge) / maxf(edge.length_squared(), 0.0001), 0.0, 1.0)
		var distance: float = position.distance_to(start + edge * fraction)
		if distance < best_distance:
			best_distance = distance
			best_travelled = travelled + edge.length() * fraction
		travelled += edge.length()
	return best_travelled / maxf(total, 0.0001)


func sample_at(samples: Array[Dictionary], seconds: float) -> float:
	if samples.is_empty(): return 0.0
	for index: int in range(1, samples.size()):
		if float(samples[index].seconds) < seconds: continue
		var before: Dictionary = samples[index - 1]
		var after: Dictionary = samples[index]
		var ratio: float = clampf((seconds - float(before.seconds)) / maxf(float(after.seconds) - float(before.seconds), 0.0001), 0.0, 1.0)
		return lerpf(float(before.progress), float(after.progress), ratio)
	return float(samples.back().progress)


func place(actor: Node2D, coordinate: Vector2i) -> void:
	suite.battle.grid.set_occupied(actor.hex_coordinate, false)
	actor.hex_coordinate = coordinate
	actor.position = suite.battle.grid.hex_to_pixel(coordinate)
	suite.battle.grid.set_occupied(coordinate, true)


func spike(coordinate: Vector2i) -> void:
	suite.battle.grid.cells[coordinate].terrain = Spikes
	suite.battle.grid.cells[coordinate].queue_redraw()


func select_skill() -> void:
	await suite.process_frame
	await suite.click_at(suite.battle.skill_ui.buttons[0].get_global_rect().get_center())


func click_hex(coordinate: Vector2i) -> void:
	await suite.click_at(suite.battle.grid.to_global(suite.battle.grid.hex_to_pixel(coordinate)))


func push_click(position: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = pressed
		suite.root.push_input(event, true)


func cleanup() -> void:
	if is_instance_valid(suite.battle):
		suite.battle.shutdown()
		suite.battle.free()
	suite.battle = null

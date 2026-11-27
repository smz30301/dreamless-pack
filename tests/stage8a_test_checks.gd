extends "res://tests/stage7_test_checks.gd"

const Expanded = preload("res://battlefields/data/expanded_tactical_arena.tres")
const Crate = preload("res://battlefields/battlefield_object.gd")
const Spikes = preload("res://terrain/data/spikes.tres")
var terrain_totals: Dictionary = {}
var sampled_diagnostics: Diagnostics

func collect_metrics() -> void:
	if diagnostics == null or diagnostics == sampled_diagnostics: return
	for key: String in diagnostics.terrain_metrics:
		terrain_totals[key] = int(terrain_totals.get(key,0)) + int(diagnostics.terrain_metrics[key])
	sampled_diagnostics = diagnostics

func fixture(order: Array[int] = [0,1,2,3,4], player_hexes: Array[Vector2i] = [Vector2i(2,2),Vector2i(2,3)], enemy_hexes: Array[Vector2i] = [Vector2i(3,2),Vector2i(8,0),Vector2i(8,6)]) -> void:
	collect_metrics()
	await super.fixture(order, player_hexes, enemy_hexes)


func spike(hex: Vector2i) -> void:
	battle.grid.cells[hex].terrain = Spikes
	battle.grid.cells[hex].queue_redraw()

func crate(hex: Vector2i) -> Node2D:
	var object := Crate.new()
	object.hex_coordinate = hex
	object.position = battle.grid.hex_to_pixel(hex)
	object.z_index = 1
	battle.grid.objects[hex] = object
	object.destroyed.connect(battle.grid._remove_object.bind(hex))
	object.destroyed.connect(battle._on_object_destroyed.bind(object))
	battle.grid.add_child(object)
	return object

func expanded_fixture() -> void:
	if is_instance_valid(battle): battle.free()
	battle = BattleScene.instantiate()
	battle.encounter_map_override = Expanded.duplicate(true)
	battle.debug_events = false
	battle.debug_fixed_seed = 64
	battle.enemy_turn_delay = 0.4
	root.add_child(battle)
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)
	await process_frame
	await process_frame

func _run() -> void:
	if report_dir == "res://../reports/battle-stage5/battle/": report_dir = "res://../reports/battle-stage8a/stage8a/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir))
	root.size = Vector2i(1152, 648)
	await expanded_fixture()
	check(battle.grid.cells.size() == 117, "Legacy Expanded fixture has 117 cells")
	check(battle.grid.objects.size() == 4 and battle.initiative_queue.size() == 6, "Four crates are not initiative units")
	check(dogs[0].hex_coordinate == Vector2i(3,3) and dogs[1].hex_coordinate == Vector2i(3,5), "Normal map player spawns")
	check(enemies.map(func(e): return e.hex_coordinate) == [Vector2i(7,2),Vector2i(6,3),Vector2i(5,2),Vector2i(7,1)], "Normal map four-archetype enemy spawns")
	check(battle.grid.cells.values().filter(func(c): return not c.walkable).size() == 8, "Eight walls")
	check(battle.grid.cells.values().filter(func(c): return c.terrain.is_hazard).size() == 5, "Five spike cells")
	for hex in [Vector2i(0,0),Vector2i(12,0),Vector2i(0,8),Vector2i(12,8),Vector2i(6,4)]:
		var point: Vector2 = battle.grid.to_global(battle.grid.hex_to_pixel(hex))
		await click_at(point)
		check(battle.hover_active and battle.hovered_hex == hex and root.get_visible_rect().has_point(point), "Expanded transformed hover/click coordinate %s" % hex)
	for row in [0,4,8]:
		check(not battle.grid.get_shortest_path(Vector2i(0,row),Vector2i(12,row),100).is_empty(), "Upper/central/lower route remains connected %d" % row)
	check(not battle.deck.starting_deck.any(func(c): return c.id == "leash_test"), "Normal deck excludes debug Leash")
	for text in ["尖刺环境伤害木箱牵引扩展战场紧凑测试"]:
		check(text.to_utf32_buffer().size() > 0 and Array(text.split("")).all(func(c): return battle.heading.get_theme_font("font").has_char(c.unicode_at(0))), "New Chinese terrain labels have glyph coverage")
	check(battle.grid.TERRAINS.floor.walkable and not battle.grid.TERRAINS.wall.walkable and battle.grid.TERRAINS.spikes.walkable and battle.grid.TERRAINS.spikes.hazard_damage == 2, "Terrain definitions and hazard damage")
	await capture("01-expanded-normal")
	await hazard_tests()
	await blocking_ai_tests()
	await object_tests()
	await switching_tests()
	var metric_file := FileAccess.open(report_dir + "terrain-observations.json", FileAccess.WRITE)
	metric_file.store_string(JSON.stringify(terrain_totals, "\t"))
	metric_file.close()
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	var file := FileAccess.open(report_dir + "checks-" + mode + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks": results.size(), "failures": failures, "passed": failures == 0, "results": results}, "\t") + "\n")
	file.close()
	if is_instance_valid(sandbox): sandbox.free()
	elif is_instance_valid(battle): battle.free()
	await process_frame
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)

func hazard_tests() -> void:
	await fixture()
	spike(Vector2i(2,1))
	for id in ["guard","weak","vulnerable"]: dogs[0].statuses.apply(id)
	battle.handle_hex_click(dogs[0].hex_coordinate)
	battle.handle_hex_click(Vector2i(2,1))
	check(dogs[0].hp == 10 and dogs[0].ap == 2, "Basic movement lands once for fixed two environmental damage")
	check(dogs[0].statuses.has("guard"), "Environmental damage preserves Guard and ignores Weak/Vulnerable")
	check(diagnostics.terrain_metrics.hazard_triggers == 1 and diagnostics.damage_cards == 0, "Environment has separate diagnostics")
	await capture("02-spikes")
	for card_id in ["dash", "tactical_step"]:
		await fixture()
		spike(Vector2i(2,1))
		give_hand([card_id])
		battle.select_card(battle.deck.hand[0])
		check(battle.play_selected_card(Vector2i(2,1)) and dogs[0].hp == 10, card_id + " actual card landing triggers hazard")
	await fixture()
	spike(Vector2i(2,1))
	var move := Effect.make(Effect.Type.MOVE_SELF)
	move.distance = 2
	resolve(dogs[0], dogs[0], [move], Vector2i(2,0))
	check(dogs[0].hp == 12 and diagnostics.terrain_metrics.hazard_triggers == 0, "Crossing spikes without landing does not trigger")
	await fixture([1,0,2,3,4])
	spike(Vector2i(2,1))
	battle.select_skill(find_skill(dogs[1], "rescue_step"))
	battle.play_selected_skill(dogs[0].hex_coordinate)
	check(battle.play_selected_skill(Vector2i(2,1)) and dogs[0].hp == 10, "Actual two-stage Rescue landing triggers once")
	await fixture()
	spike(Vector2i(4,2))
	check(use_skill("battering_ram", enemies[0].hex_coordinate), "Ram executes")
	check(enemies[0].hp == 4 and enemies[0].statuses.has("vulnerable"), "Ram direct two then hazard two then Vulnerable")
	check(diagnostics.damage_skills == 2 and diagnostics.terrain_metrics.environment_damage_dealt == 2, "Ram direct/environment metrics separate")
	await fixture()
	spike(Vector2i(4,2))
	enemies[0].hp = 4
	use_skill("battering_ram", enemies[0].hex_coordinate)
	check(not enemies[0].is_alive() and not battle.grid.is_occupied(Vector2i(4,2)) and not enemies[0].statuses.has("vulnerable"), "Lethal Ram landing releases occupancy and stops remaining status effect")
	await fixture()
	spike(Vector2i(5,2))
	var push := Effect.make(Effect.Type.PUSH)
	push.distance = 2
	resolve(dogs[0],enemies[0],[push])
	check(enemies[0].hp == 6 and diagnostics.terrain_metrics.hazard_triggers == 1, "Two-hex push triggers only final landing once")
	await fixture([0,1,2,3,4],[Vector2i(2,2),Vector2i(2,3)],[Vector2i(4,2),Vector2i(8,0),Vector2i(8,6)])
	spike(Vector2i(3,2))
	var pull := Effect.make(Effect.Type.PULL)
	resolve(dogs[0],enemies[0],[pull])
	check(enemies[0].hp == 6 and diagnostics.terrain_metrics.pull_landing_hazard == 1, "Pull landing triggers hazard")
	await fixture()
	spike(Vector2i(4,2))
	var plan := Intent.new()
	plan.type = Intent.Type.MOVE
	plan.target_hex = Vector2i(4,2)
	battle._action_in_progress = true
	battle.battle_state = Battle.BattleState.ENEMY_UNIT_TURN
	battle.current_acting_unit = enemies[0]
	battle._execute_enemy_intent(enemies[0],plan)
	battle._action_in_progress = false
	battle._resolve_battlefield_change()
	check(enemies[0].hp == 6, "Enemy locked MOVE uses same landing resolver")

func object_tests() -> void:
	await fixture()
	var box := crate(Vector2i(2,1))
	check(battle.grid.is_blocked(Vector2i(2,1)) and not battle.grid.is_occupied(Vector2i(2,1)), "Object blocking distinct from unit occupancy")
	check(not battle.grid.get_reachable_costs(dogs[0].hex_coordinate,2).has(Vector2i(2,1)), "Crate excludes BFS endpoint")
	battle.handle_hex_click(dogs[0].hex_coordinate)
	check(battle.attack_targets.has(Vector2i(2,1)), "Crate is basic attack target")
	await capture("03-crate-before")
	battle.handle_hex_click(Vector2i(2,1))
	check(box.hp == 0 and dogs[0].ap == 2 and not battle.grid.is_blocked(Vector2i(2,1)), "A basic attack destroys four HP crate and frees cell")
	check(diagnostics.terrain_metrics.crates_destroyed == 1 and battle.grid.get_reachable_costs(dogs[0].hex_coordinate,2).has(Vector2i(2,1)), "Crate destruction refreshes diagnostics and BFS")
	await capture("04-crate-after")
	await fixture([1,0,2,3,4])
	box = crate(Vector2i(2,5))
	spike(Vector2i(2,5))
	battle.handle_hex_click(dogs[1].hex_coordinate)
	battle.handle_hex_click(Vector2i(2,5))
	check(box.hp == 2 and dogs[1].ap == 2, "B basic attack deals two to crate")
	battle.handle_hex_click(Vector2i(2,5))
	check(box.hp == 0 and battle.grid.is_hazard(Vector2i(2,5)), "Destroyed crate preserves underlying spikes")
	check(not battle.get_valid_skill_targets(find_skill(dogs[1],"mark_prey")).has(Vector2i(2,5)), "Unit-only skills cannot target object")

func switching_tests() -> void:
	collect_metrics()
	if is_instance_valid(battle): battle.free()
	sandbox = SandboxScene.instantiate()
	root.add_child(sandbox)
	await process_frame
	sandbox.select_scenario(7)
	await process_frame
	battle = sandbox.battle
	check(battle.grid.cells.size() == 117 and not sandbox.battlefield_selector.disabled, "Scenario 8 expanded map selector enabled")
	check(battle._hand_ids().has("leash_test"), "Scenario 8 opening hand contains Leash")
	await capture("05-expanded-sandbox")
	await capture("07-battlefield-selector")
	var leash: CardInstance = battle.deck.hand.filter(func(c): return c.data.id == "leash_test")[0]
	var enemy := battle.enemy_units[0]
	battle._move_actor(enemy,Vector2i(6,4))
	enemy.statuses.apply("rooted")
	battle.select_card(leash)
	check(not battle.play_selected_card(enemy.hex_coordinate) and battle.player_units[0].ap == 3 and battle.deck.hand.has(leash), "Rooted Leash fails without AP/discard")
	enemy.statuses.remove("rooted")
	battle.select_card(leash)
	check(battle.play_selected_card(enemy.hex_coordinate) and enemy.hex_coordinate == Vector2i(5,4) and enemy.hp == 6, "Actual Leash pulls onto spikes with no direct damage")
	check(sandbox.diagnostics.damage_cards == 0 and sandbox.diagnostics.terrain_metrics.pull_landing_hazard == 1, "Leash hazard damage excluded from card direct totals")
	diagnostics = sandbox.diagnostics
	collect_metrics()
	sandbox.select_battlefield(0)
	await process_frame
	battle = sandbox.battle
	check(battle.grid.cells.size() == 63 and battle.grid.objects.size() == 1, "Compact terrain debug profile separate from legacy maps")
	await capture("06-compact-sandbox")
	var initial_order: Array = battle.initiative_queue.map(func(e): return [String(e.unit.name),e.hidden_roll])
	var orphan_count := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for i in range(20):
		if i % 3 == 0:
			sandbox.battle.enemy_turn_delay = 0.08
			while sandbox.battle._can_player_act():
				sandbox.battle._on_end_turn_pressed()
				await process_frame
				await process_frame
		var old := sandbox.battle
		for box in old.grid.objects.values(): box.take_damage(1)
		old.deck.discard_card(old.deck.hand[0])
		old.selected_card = old.deck.hand[0]
		old.player_units[0].hp = 1
		old.player_units[0].statuses.apply("rooted")
		old.player_units[0].skill_cooldowns["battering_ram"] = 2
		old.selected_skill = find_skill(old.player_units[1],"rescue_step")
		old.skill_target_unit = old.player_units[0]
		sandbox.select_battlefield(1 - sandbox.battlefield_index)
		await process_frame
		battle = sandbox.battle
		check(not is_instance_valid(old) and battle.player_units[0].hp == 12 and battle.player_units[0].statuses.entries.is_empty() and battle.player_units[0].skill_cooldowns.is_empty(), "Switch %d destroys old HP/status/cooldown state" % (i+1))
		check(battle.selected_skill == null and battle.selected_card == null and battle.skill_target_unit == null and battle.movement_range.is_empty(), "Switch %d clears targeting and ranges" % (i+1))
		check(battle.grid.objects.values().all(func(b): return b.hp == 4) and battle.deck.hand.size() == 5 and battle.deck.discard_pile.is_empty() and battle.player_units.size() == 2 and battle.enemy_units.size() == 3, "Switch %d restores crate HP, deck and roster" % (i+1))
		check(battle.combat_event.get_connections().size() == 1 and sandbox.diagnostics.terrain_metrics.hazard_triggers == 0, "Switch %d resets events/diagnostics" % (i+1))
	await create_timer(0.12).timeout
	check(battle.player_units[0].hp == 12 and sandbox.diagnostics.enemy_turns == 0, "Pending old enemy timers cannot affect new battle")
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == orphan_count, "Twenty switches have no orphan growth")
	check(battle.initiative_queue.map(func(e): return [String(e.unit.name),e.hidden_roll]) == initial_order, "Switch-back reproduces fixed-seed initial initiative")
	terrain_totals["battlefield_switch_count"] = sandbox.battlefield_switch_count
	check(sandbox.battlefield_switch_count == 21, "Cross-battle switch count retained")
	for map_index in range(2):
		sandbox.select_battlefield(map_index)
		battle = sandbox.battle
		battle.enemy_turn_delay = 0.001
		var deadline := Time.get_ticks_msec() + 10000
		while battle.battle_state not in [Battle.BattleState.BATTLE_WON, Battle.BattleState.BATTLE_LOST] and Time.get_ticks_msec() < deadline:
			if battle._can_player_act(): battle._on_end_turn_pressed()
			await create_timer(0.005).timeout
		check(battle.battle_state in [Battle.BattleState.BATTLE_WON, Battle.BattleState.BATTLE_LOST], "Terrain scenario map %d completes through legal turns" % map_index)
	for i in range(7):
		sandbox.select_scenario(i)
		await process_frame
		battle = sandbox.battle
		check(not sandbox.battlefield_selector.disabled and battle.grid.cells.size() == 63 and battle.grid.objects.is_empty(), "Legacy scenario %d keeps original default map with global selector" % (i+1))


func blocking_ai_tests() -> void:
	await fixture()
	crate(Vector2i(4,2))
	check(not battle.effects.can_force(dogs[0],enemies[0],1), "Crate blocks forced movement")
	battle.grid.get_object_at(Vector2i(4,2)).take_damage(4)
	battle.grid.set_walkable(Vector2i(4,2),false)
	check(not battle.effects.can_force(dogs[0],enemies[0],1), "Wall blocks forced movement")
	battle.grid.set_walkable(Vector2i(4,2),true)
	battle._move_actor(dogs[1],Vector2i(4,2))
	check(not battle.effects.can_force(dogs[0],enemies[0],1), "Unit blocks forced movement")
	await fixture([0,1,2,3,4],[Vector2i(2,2),Vector2i(0,6)],[Vector2i(5,1),Vector2i(8,0),Vector2i(8,6)])
	battle.refresh_enemy_intents()
	var preferred: Vector2i = enemies[0].intent.target_hex
	spike(preferred)
	battle.refresh_enemy_intents()
	var costs: Dictionary = battle.grid.get_reachable_costs(enemies[0].hex_coordinate,2)
	var alternative: Vector2i = enemies[0].intent.target_hex
	check(costs.has(preferred), "Hazard remains a legal AI destination")
	check(alternative != preferred and costs[alternative] == costs[preferred] and battle.grid.hex_distance(alternative,dogs[0].hex_coordinate) == battle.grid.hex_distance(preferred,dogs[0].hex_coordinate), "AI prefers safe destination only when distance and BFS cost tie")
	battle.grid.cells[preferred].terrain = battle.grid.TERRAINS.floor
	var box := crate(preferred)
	battle.refresh_enemy_intents()
	var blocked_preview: Vector2i = enemies[0].intent.target_hex
	box.take_damage(4)
	await process_frame
	check(enemies[0].intent.target_hex != blocked_preview and diagnostics.terrain_metrics.terrain_intent_changes > 0, "Destroyed crate actually changes enemy preview and terrain intent metric")
	for enemy in battle.enemy_units:
		if enemy.intent.type == Intent.Type.MOVE:
			check(not battle.grid.is_blocked(enemy.intent.target_hex) or enemy.intent.target_hex == enemy.hex_coordinate, "AI reservation avoids wall/unit/crate")
	await fixture()
	spike(Vector2i(2,1))
	dogs[0].hp = 2
	battle.handle_hex_click(dogs[0].hex_coordinate)
	battle.handle_hex_click(Vector2i(2,1))
	await process_frame
	await process_frame
	check(not dogs[0].is_alive() and not battle.grid.is_occupied(Vector2i(2,1)) and battle.current_acting_unit != dogs[0], "Active player hazard death releases tile and advances queue")

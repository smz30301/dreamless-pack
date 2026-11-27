extends "res://tests/stage10bc_test_checks.gd"

const Layout = preload("res://battlefields/battlefield_data.gd")
const Resolver10D = preload("res://encounters/formation_spawn_resolver.gd")
const Formation10D = preload("res://encounters/formation_data.gd")
var formation_observations: Array = []

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir))
	root.size = Vector2i(1152,648)
	for map_index in [2,3]:
		var map: Resource = Manager.load_map(map_index)
		var valid: Dictionary = map.valid_cells()
		check(valid.size() == map.width * map.height, "Rect cell count %d" % valid.size())
		for hex: Vector2i in valid:
			var offset := Layout.axial_to_offset(hex.x, hex.y)
			check(Layout.offset_to_axial(offset.x, offset.y) == hex and offset.x >= 0 and offset.x < map.width, "Odd-r round trip %s" % hex)
		for row in map.height:
			check(valid.keys().filter(func(hex): return hex.y == row).size() == map.width, "Equal row width")
		for encounter: Resource in Encounters.ENCOUNTERS:
			var players := [map.default_spawns.DogA, map.default_spawns.DogB]
			var resolved := Resolver10D.resolve(map, encounter, players)
			check(Encounters.validate(encounter,map,players).is_empty(), "Valid %s / %s" % [map.battlefield_id, encounter.encounter_id])
			check(resolved == Resolver10D.resolve(map,encounter,players), "Deterministic formation " + encounter.formation_id)
			check(resolved.positions.size() == encounter.enemy_spawns.size() and resolved.positions.all(func(hex): return map.deployment_zone(hex) == 2), "All enemies in enemy zone")
			check(players.all(func(hex): return map.deployment_zone(hex) == 0), "Players in player zone")
			await open_encounter(encounter,map_index)
			battle.enemy_turn_delay = 60.0
			check(battle.enemy_units.map(func(e): return e.hex_coordinate) == resolved.positions, "Runtime uses resolver output")
			check(occupied_hexes().size() == players.size()+resolved.positions.size(), "Unique runtime occupancy")
			check(battle.grid.cells.size() == valid.size(), "Runtime grid matches valid axial set")
			for hex: Vector2i in valid:
				check(battle.grid.pixel_to_hex(battle.grid.hex_to_pixel(hex)) == hex, "Pixel round trip %s" % hex)
			var coords: Array = resolved.positions.map(func(hex): return Layout.axial_to_offset(hex.x,hex.y))
			var nearest := 999
			for hex: Vector2i in resolved.positions:
				for player: Vector2i in players: nearest = mini(nearest,battle.grid.hex_distance(hex,player))
			formation_observations.append({"map":map.battlefield_id,"encounter":encounter.encounter_id,"formation":encounter.formation_id,"enemy_types":encounter.enemy_spawns.map(func(s):return s.enemy_type),"roles":resolved.roles,"axial":resolved.positions,"offset":coords,"fallbacks":resolved.fallbacks,"hazard_spawn_avoided":resolved.hazard_spawn_avoided,"nearest_distance":nearest,"enemy_zone_count":resolved.positions.size(),"neutral_count":resolved.neutral_zone_enemy_spawns,"spread_width":coords.map(func(c):return c.x).max()-coords.map(func(c):return c.x).min(),"role_counts":resolved.enemy_spawn_role_count})
			if encounter.encounter_id == "kill_zone": check(coords[0].x < coords[1].x, "Guardian ahead of Marksman")
			if encounter.encounter_id == "assassin_hunt": check(coords[0].y < map.height/2 and coords[1].y > map.height/2, "Opposite assassin flanks")
			if encounter.encounter_id == "plague_line": check(battle.grid.hex_distance(resolved.positions[1],resolved.positions[2]) > 1, "Spitters separated")
			if encounter.encounter_id == "dark_company": check(resolved.roles.count(0)>=1 and resolved.roles.count(1)>=1 and resolved.roles.count(2)>=2, "Dark Company layers")
			if map_index == 3 and encounter.encounter_id in ["first_contact","iron_wall","assassin_hunt","dark_squad","plague_line","kill_zone","split_formation","dark_company","hook_and_fang","elite_patrol"]:
				await capture(encounter.encounter_id + "-" + encounter.formation_id)
		await capture("rect-" + str(map_index) + "-full-board")
		await geometry_tests()
	await rect_actions()
	await sandbox_rect_tests()
	await fallback_tests()
	await switch_tests()
	await open_encounter(Encounters.ENCOUNTERS[5],3)
	battle.enemy_turn_delay = 60.0
	battle.encounter_controls.zones_button.button_pressed = true
	await capture("deployment-zones-and-slots")
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(Vector2i(-4,8))))
	check(battle.hex_label.text.contains("列行：(0, 8)"),"Debug hover displays axial and offset")
	await capture("offset-rect-debug")
	check(root.get_visible_rect().encloses(Rect2(battle.grid.to_global(battle.grid.get_board_bounds().position),battle.grid.get_board_bounds().size * battle.grid.scale)), "1152x648 board fully visible")
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	var file := FileAccess.open(report_dir+"checks-"+mode+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":results.size(),"failures":failures,"results":results},"\t"))
	file.close()
	file = FileAccess.open(report_dir+"formation_observations-"+mode+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(formation_observations,"\t"))
	file.close()
	battle.shutdown()
	battle.free()
	await process_frame
	print("RESULT: %d checks, %d failures" % [results.size(),failures])
	quit(0 if failures==0 else 1)

func geometry_tests() -> void:
	var grid: Node2D = battle.grid
	var map: Resource = grid.battlefield_data
	for offset: Vector2i in [Vector2i(0,0),Vector2i(map.width-1,0),Vector2i(0,map.height-1),Vector2i(map.width-1,map.height-1),Vector2i(map.width/2,map.height/2)]:
		var hex := Layout.offset_to_axial(offset.x,offset.y)
		await hover_at(grid.to_global(grid.hex_to_pixel(hex)))
		check(battle.hover_active and battle.hovered_hex == hex, "Corner actual hover mapping expected=%s actual=%s active=%s" % [hex,battle.hovered_hex,battle.hover_active])
		var radius := preload("res://combat/target_pattern.gd").new()
		radius.kind = radius.Kind.RADIUS
		radius.radius = 2
		check(radius.get_cells(grid,hex,hex).all(func(h):return grid.cells.has(h) and grid.hex_distance(hex,h)<=2), "Boundary radius clips to valid set")
		var line := preload("res://combat/target_pattern.gd").new()
		line.kind = line.Kind.LINE
		line.length = 20
		check(line.get_cells(grid,hex,hex+Vector2i(1,0)).all(func(h):return grid.cells.has(h)), "Boundary line clips to valid set")
	await hover_at(grid.to_global(grid.hex_to_pixel(Vector2i(-1,0))))
	check(not battle.hover_active,"Outside valid set has no phantom hover")
	var a := Layout.offset_to_axial(0,0)
	var b := Layout.offset_to_axial(4,0)
	check(grid.has_los(a,b), "Rect clear LOS")
	grid.set_terrain(Layout.offset_to_axial(2,0),"wall")
	check(not grid.has_los(a,b), "Rect wall blocks LOS")
	grid.set_terrain(Layout.offset_to_axial(2,0),"floor")

func fallback_tests() -> void:
	await open_encounter(Encounters.ENCOUNTERS[11],3)
	var encounter: Resource = Encounters.ENCOUNTERS[11]
	for obstacle in ["wall","crate","spikes"]:
		var map: Resource = Manager.load_map(3)
		var players := [map.default_spawns.DogA,map.default_spawns.DogB]
		var original := Resolver10D.resolve(map,encounter,players)
		var hex: Vector2i = original.positions[0]
		if obstacle == "crate": map.object_placements.append(hex)
		else: map.terrain_placements[hex] = obstacle
		var result := Resolver10D.resolve(map,encounter,players)
		check(result.error.is_empty() and result.positions[0] != hex and result.spawn_fallback_count>0 and result.neutral_zone_enemy_spawns==0, "Safe fallback: " + obstacle)
		if obstacle == "spikes":
			check(result.hazard_spawn_avoided>0,"Hazard avoidance diagnostic")
			var allowed: Resource = encounter.duplicate(true)
			allowed.enemy_spawns[0].allow_hazard_spawn = true
			check(Resolver10D.resolve(map,allowed,players).positions[0]==hex,"Explicit hazard opt-in")
	var inherited: Resource = encounter.duplicate(true)
	inherited.enemy_spawns[1].spawn_role = -1
	var role_map: Resource = Manager.load_map(3)
	var role_players := [role_map.default_spawns.DogA,role_map.default_spawns.DogB]
	check(Resolver10D.resolve(role_map,inherited,role_players).roles[1]==2,"EnemyData supplies default BACK role")
	inherited.enemy_spawns[1].spawn_role = 0
	check(Resolver10D.resolve(role_map,inherited,role_players).roles[1]==0,"Encounter override takes priority over EnemyData")
	var impossible: Resource = encounter.duplicate(true)
	for i in 60: impossible.enemy_spawns.append(impossible.enemy_spawns[0].duplicate())
	var old_id := battle.get_instance_id()
	check(not battle.load_encounter(impossible) and battle.get_instance_id()==old_id and not battle._map_switch_pending,"Exhausted load preserves running battle")
	var exhausted: Resource = Manager.load_map(3)
	for hex: Vector2i in exhausted.valid_cells():
		if exhausted.deployment_zone(hex)==2: exhausted.terrain_placements[hex]="wall"
	check(not Encounters.validate(encounter,exhausted,[exhausted.default_spawns.DogA,exhausted.default_spawns.DogB]).is_empty(),"Exhaustion fails without center fallback")

func switch_tests() -> void:
	await open_encounter(Encounters.ENCOUNTERS[17],3)
	battle.enemy_turn_delay = 60.0
	var baseline := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for i in 30:
		var previous: Node = battle
		var previous_id := battle.get_instance_id()
		battle.select_battlefield(2+i%2)
		await process_frame
		await process_frame
		battle = current_scene
		battle.enemy_turn_delay = 60.0
		check(not is_instance_valid(previous) and battle.get_instance_id()!=previous_id,"Switch disposes old battle %d" % i)
		check(battle.enemy_units.size()==5 and occupied_hexes().size()==7,"Switch has no stale occupancy")
		check(battle.player_units.all(func(u):return u.stress==0 and u.statuses.entries.is_empty()) and battle.enemy_units.all(func(u):return not u.aim_active and u.ability_cooldowns.is_empty()),"Switch resets stress aim status cooldown")
		check(battle.end_turn_button.pressed.get_connections().size()==1,"No duplicate End Turn signal")
	await create_timer(0.5).timeout
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))==baseline,"Thirty switches have no orphan growth")
	check(battle.spawn_diagnostics.neutral_zone_enemy_spawns==0,"No neutral enemy after switches")

func rect_fixture() -> void:
	if is_instance_valid(battle): battle.free()
	battle = BattleScene.instantiate()
	use_legacy_enemy_fixture(battle)
	var map: Resource = Manager.load_map(3)
	map.terrain_placements.clear()
	map.object_placements.clear()
	battle.get_node("HexGrid").battlefield_data = map
	battle.use_map_spawns = false
	battle.debug_events = false
	battle.enemy_turn_delay = 60.0
	battle.debug_fixed_seed = 42
	var names := ["DogB","DogA","EnemyA","EnemyB","EnemyC"]
	var positions := [Vector2i(2,4),Vector2i(1,1),Vector2i(4,4),Vector2i(12,0),Vector2i(12,8)]
	for i in names.size():
		var actor: Node2D = battle.get_node("HexGrid/"+names[i])
		actor.hex_coordinate = Layout.offset_to_axial(positions[i].x,positions[i].y)
		actor.speed = 100-i*10
	root.add_child(battle)
	current_scene = battle
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)
	await process_frame

func rect_actions() -> void:
	await rect_fixture()
	var origin: Vector2i = dogs[1].hex_coordinate
	await click_at(battle.grid.to_global(battle.grid.hex_to_pixel(origin)))
	check(battle.selected_unit==dogs[1],"Rect real click selects Dog B")
	var costs: Dictionary = battle.grid.get_reachable_costs(origin,2)
	check(costs.values().all(func(c):return c<=2) and not costs.has(enemies[0].hex_coordinate),"Rect BFS respects range and occupancy")
	var destination := origin+Vector2i(-1,0)
	await click_at(battle.grid.to_global(battle.grid.hex_to_pixel(destination)))
	check(dogs[1].hex_coordinate==destination and dogs[1].ap==2 and not battle.grid.is_occupied(origin),"Rect click move spends one AP and releases old occupancy")
	battle._move_actor(dogs[1],origin)
	dogs[1].ap=3
	var block := origin+Vector2i(1,0)
	battle.grid.set_terrain(block,"wall")
	check(not battle.grid.get_reachable_costs(origin,2).has(block),"Rect BFS cannot enter wall")
	give_hand(["quick_shot"])
	await click_card(0)
	check(not battle.play_selected_card(enemies[0].hex_coordinate) and dogs[1].ap==3,"Rect Quick Shot wall rejection costs nothing")
	battle.cancel_card_targeting()
	battle.select_skill(find_skill(dogs[1],"mark_prey"))
	check(not battle.play_selected_skill(enemies[0].hex_coordinate),"Rect Mark Prey wall rejection")
	battle.grid.set_terrain(block,"floor")
	check(battle.play_selected_skill(enemies[0].hex_coordinate) and enemies[0].statuses.has("vulnerable"),"Rect Mark Prey succeeds after LOS restored")
	battle.select_card(battle.deck.hand[0])
	check(battle.play_selected_card(enemies[0].hex_coordinate),"Rect Quick Shot executes")
	await capture("rect-card-skill-los")
	await rect_fixture()
	battle._move_actor(dogs[1],Layout.offset_to_axial(0,8))
	battle._move_actor(enemies[0],Layout.offset_to_axial(1,8))
	check(not battle.effects.can_force(enemies[0],dogs[1],1),"Push off negative-q boundary rejected")
	check(not battle.effects.can_force(dogs[1],enemies[0],3,true),"Pull path through occupied actor/boundary rejected")
	await rect_fixture()
	battle._move_actor(dogs[0],Vector2i(2,4))
	battle._move_actor(dogs[1],Vector2i(-1,1))
	battle._move_actor(enemies[0],Vector2i(5,4))
	var actor := configure_enemy(0,"chain_warden")
	spike(Vector2i(4,4))
	battle.refresh_enemy_intents()
	var plan := ability_plan(actor,"hook",dogs[0])
	check(plan!=null and plan.forced_move_destination==Vector2i(4,4) and plan.hazard_preview==2,"Rect Hook exposes Pull2 spike landing")
	await capture("chain-warden-rect-hazard")
	if plan!=null:
		execute_plan(actor,plan.snapshot())
		check(dogs[0].hex_coordinate==Vector2i(4,4) and dogs[0].hp==10,"Rect Hook resolves hazard and occupancy")
	await rect_fixture()
	var marksman := configure_enemy(0,"marksman")
	var aim := ability_plan(marksman,"aim",dogs[1])
	check(aim!=null,"Rect Marksman clear LOS allows Aim")
	if aim!=null: execute_plan(marksman,aim.snapshot())
	battle.grid.set_terrain(dogs[1].hex_coordinate+Vector2i(1,0),"wall")
	battle.refresh_enemy_intents()
	check(marksman.intent.type==Intent.Type.SNIPE and marksman.intent.aim_state=="blocked","Rect locked Snipe reports LOS blocked")
	await capture("marksman-rect-los")

func sandbox_rect_tests() -> void:
	if is_instance_valid(battle): battle.free()
	sandbox = SandboxScene.instantiate()
	root.add_child(sandbox)
	for scenario_index in sandbox.SCENARIOS.size():
		sandbox.select_scenario(scenario_index)
		for index in [2,3]:
			sandbox.select_battlefield(index)
			check(sandbox.last_error.is_empty() and sandbox.battle.grid.battlefield_data.layout_mode==1,"Scenario %d loads rectangular map %d" % [scenario_index,index])
			if scenario_index != Sandbox.SPECIAL_SCENARIO_INDEX:
				check(sandbox.diagnostics.deployment.get("neutral_zone_enemy_spawns",-1)==0,"Scenario diagnostics receive deployment data")
			else:
				check((sandbox.battle.player_units + sandbox.battle.enemy_units).all(func(actor): return sandbox.battle.grid.cells.has(actor.hex_coordinate) and sandbox.battle.grid.is_occupied(actor.hex_coordinate)), "Special debug fixture keeps each unit legally placed and occupied")
	sandbox.select_scenario(0)
	var definition: Resource = sandbox.SCENARIOS[0]
	var original_setups: Dictionary = definition.battlefield_setups.duplicate(true)
	var map: Resource = Manager.load_map(3)
	var blocked: Vector2i = map.spawn_slots[0][0]
	for obstacle: String in ["wall","crate","spikes"]:
		definition.battlefield_setups[map.battlefield_id] = {"objects": [blocked]} if obstacle == "crate" else {"terrain": {blocked: obstacle}}
		sandbox.select_battlefield(3)
		sandbox.restart_scenario()
		check(sandbox.last_error.is_empty() and sandbox.battle.enemy_units[0].hex_coordinate != blocked, "Sandbox resolver sees final terrain/object override: " + obstacle)
		check(sandbox.battle.spawn_diagnostics.spawn_fallback_count > 0, "Sandbox override fallback diagnostic")
	definition.battlefield_setups = original_setups
	sandbox.free()
	await process_frame
	root.size = Vector2i(1152,648)

extends "res://tests/stage8a_test_checks.gd"
const TargetPattern = preload("res://combat/target_pattern.gd")
const Manager = preload("res://battlefields/battlefield_manager.gd")
const Slam = preload("res://skills/data/ground_slam_test.tres")
const LineAttack = preload("res://skills/data/line_attack_test.tres")
var geometry_observations: Dictionary = {}

func _run() -> void:
	if report_dir == "res://../reports/battle-stage5/battle/": report_dir = "res://../reports/battle-stage8b/stage8b/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir))
	root.size = Vector2i(1152,648)
	await geometry_tests()
	await los_tests()
	await cover_tests()
	await pattern_tests()
	await normal_switch_tests()
	await sandbox_geometry_tests()
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	var file := FileAccess.open(report_dir + "checks-" + mode + ".json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":results.size(),"failures":failures,"passed":failures==0,"results":results},"\t"))
	file.close()
	file = FileAccess.open(report_dir + "observations-" + mode + ".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(geometry_observations,"\t"))
	file.close()
	if is_instance_valid(sandbox): sandbox.free()
	elif is_instance_valid(battle): battle.free()
	await process_frame
	print("RESULT: %d checks, %d failures" % [results.size(),failures])
	quit(0 if failures==0 else 1)

func geometry_tests() -> void:
	await fixture()
	var pairs: Array = [[Vector2i(0,0),Vector2i(8,6)],[Vector2i(1,5),Vector2i(7,1)],[Vector2i(-3,1),Vector2i(4,-2)],[Vector2i(2,2),Vector2i(2,2)]]
	for pair in pairs:
		var line: Array[Vector2i] = battle.grid.get_hex_line(pair[0],pair[1])
		var reverse: Array[Vector2i] = battle.grid.get_hex_line(pair[1],pair[0])
		reverse.reverse()
		check(line == reverse and line.size() == battle.grid.hex_distance(pair[0],pair[1])+1 and line[0]==pair[0] and line[-1]==pair[1], "Cube line reversible and includes endpoints %s" % str(pair))
		var adjacent := true
		for i in range(1,line.size()): adjacent = adjacent and battle.grid.hex_distance(line[i-1],line[i])==1
		check(adjacent,"Cube samples are adjacent")
	var radius := TargetPattern.new()
	radius.kind = TargetPattern.Kind.RADIUS
	check(radius.get_cells(battle.grid,Vector2i(3,3),Vector2i(3,3)).size()==7,"Radius one equals center plus six neighbors")
	check(radius.get_cells(battle.grid,Vector2i.ZERO,Vector2i.ZERO).size()==3,"Radius clipped at board boundary")
	var line_pattern := TargetPattern.new()
	line_pattern.kind = TargetPattern.Kind.LINE
	for direction in battle.grid.DIRECTIONS:
		var cells: Array[Vector2i] = line_pattern.get_cells(battle.grid,Vector2i(4,3),Vector2i(4,3)+direction)
		check(cells.size()==3 and cells[0]==Vector2i(4,3)+direction and cells[-1]==Vector2i(4,3)+direction*3,"Length-three line direction %s" % direction)
	check(line_pattern.get_cells(battle.grid,Vector2i(2,2),Vector2i(3,3)).is_empty(),"Non-axial direction rejected")
	var single := TargetPattern.new()
	check(single.get_cells(battle.grid,Vector2i(2,2),Vector2i(4,2))==[Vector2i(4,2)],"Single pattern retained")
	check(line_pattern.get_cells(battle.grid,Vector2i(7,0),Vector2i(8,0))==[Vector2i(8,0)],"Line clipped at board boundary")
	check(line_pattern.get_cells(battle.grid,Vector2i.ZERO,Vector2i(-1,0)).is_empty(),"Line pointing off board is empty")
	var chinese := "战场掩体视线墙壁木箱地面猛击直线试攻行动点预计命中"
	check(Array(chinese.split("")).all(func(c): return battle.heading.get_theme_font("font").has_char(c.unicode_at(0))),"Stage 8B Chinese interface has glyph coverage")

func los_tests() -> void:
	await fixture([1,0,2,3,4],[Vector2i(2,2),Vector2i(2,3)],[Vector2i(2,5),Vector2i(8,0),Vector2i(8,6)])
	battle.handle_hex_click(dogs[1].hex_coordinate)
	check(battle.attack_targets.has(enemies[0].hex_coordinate),"Unobstructed ranged basic target valid")
	battle.grid.set_terrain(Vector2i(2,4),"wall")
	battle._resolve_battlefield_change()
	check(not battle.attack_targets.has(Vector2i(2,5)),"Wall removes ranged basic target")
	battle.handle_hex_click(Vector2i(2,5))
	check(dogs[1].ap==3 and enemies[0].hp==8,"Blocked basic attack costs no AP and deals no damage")
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(Vector2i(2,5))))
	check(battle.preview_label.text.contains("墙壁阻挡"),"Hover explains blocked LOS")
	await capture("01-wall-los")
	give_hand(["quick_shot","distracting_bark"])
	var shot := battle.deck.hand[0]
	battle.select_card(shot)
	check(not battle.play_selected_card(Vector2i(2,5)) and battle.deck.hand.has(shot) and dogs[1].ap==3,"Quick Shot wall failure preserves AP and card")
	check(battle.get_valid_card_targets(battle.deck.hand[1].data,dogs[1]).has(Vector2i(2,5)),"Bark explicitly ignores LOS")
	battle.cancel_card_targeting()
	battle.grid.set_terrain(Vector2i(2,4),"floor")
	var box := crate(Vector2i(2,4))
	battle._resolve_battlefield_change()
	check(not battle.grid.has_los(Vector2i(2,3),Vector2i(2,5)),"Crate blocks LOS independently of occupancy")
	await capture("02-crate-los")
	battle.handle_hex_click(dogs[1].hex_coordinate)
	battle.handle_hex_click(box.hex_coordinate)
	battle.handle_hex_click(box.hex_coordinate)
	check(box.hp==0 and battle.attack_targets.has(Vector2i(2,5)),"Destroy endpoint crate restores ranged attack target immediately")
	battle.handle_hex_click(Vector2i(2,5))
	check(enemies[0].hp==6 and dogs[1].ap==0,"Restored basic attack executes normally")
	await capture("03-los-restored")
	await fixture([1,0,2,3,4],[Vector2i(0,6),Vector2i(2,2)],[Vector2i(2,0),Vector2i(8,0),Vector2i(8,6)])
	battle.grid.set_terrain(Vector2i(2,1),"wall")
	battle.select_skill(find_skill(dogs[1],"mark_prey"))
	check(not battle.play_selected_skill(Vector2i(2,0)) and dogs[1].ap==3 and not enemies[0].statuses.has("vulnerable"),"Mark Prey uses LOS validation")
	battle.grid.set_terrain(Vector2i(2,1),"floor")
	check(battle.play_selected_skill(Vector2i(2,0)),"Mark Prey legal after LOS blocker removed")
	await fixture([1,0,2,3,4],[Vector2i(2,2),Vector2i(2,3)],[Vector2i(2,1),Vector2i(8,0),Vector2i(8,6)])
	check(battle.grid.has_los(Vector2i(2,3),Vector2i(2,1)),"Intermediate unit does not block LOS")
	battle.grid.set_terrain(Vector2i(3,3),"spikes")
	check(battle.grid.has_los(Vector2i(2,3),Vector2i(4,3)),"Spikes do not block LOS")
	await fixture([0,1,2,3,4],[Vector2i(2,2),Vector2i(0,6)],[Vector2i(4,2),Vector2i(8,0),Vector2i(8,6)])
	enemies[0].attack_range=2
	battle.refresh_enemy_intents()
	check(enemies[0].intent.type==Intent.Type.ATTACK,"Enemy ranged attack preview initially valid")
	var plan := enemies[0].intent.snapshot()
	battle.grid.set_terrain(Vector2i(3,2),"wall")
	battle.battle_state=Battle.BattleState.ENEMY_UNIT_TURN
	battle.current_acting_unit=enemies[0]
	battle._action_in_progress=true
	battle._execute_enemy_intent(enemies[0],plan)
	battle._action_in_progress=false
	check(dogs[0].hp==12,"Locked enemy attack revalidates LOS without replacing action")
	check(battle.last_action.contains("墙壁阻挡"),"Locked attack failure reports LOS blocker in Chinese")

func cover_tests() -> void:
	await fixture([1,0,2,3,4],[Vector2i(0,6),Vector2i(2,2)],[Vector2i(4,2),Vector2i(8,0),Vector2i(8,6)])
	battle.grid.set_terrain(Vector2i(4,2),"cover")
	check(battle.grid.is_cover(Vector2i(4,2)) and battle.grid.cells[Vector2i(4,2)].walkable,"Cover is walkable terrain")
	battle.handle_hex_click(dogs[1].hex_coordinate)
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(Vector2i(4,2))))
	check(battle.preview_label.text.contains("掩体减伤1") and Resolver.damage_preview(dogs[1],enemies[0],2).final==1,"Cover preview agrees with damage resolver")
	battle.handle_hex_click(Vector2i(4,2))
	check(enemies[0].hp==7 and diagnostics.cover_reductions==1,"Actual ranged DIRECT damage reduced by one")
	await capture("04-cover")
	battle._move_actor(dogs[1],Vector2i(3,2))
	check(Resolver.damage_preview(dogs[1],enemies[0],2).final==2,"Adjacent attack ignores cover even with ranged weapon")
	enemies[0].statuses.apply("guard")
	enemies[0].statuses.apply("vulnerable")
	dogs[1].statuses.apply("weak")
	battle._move_actor(dogs[1],Vector2i(2,2))
	var preview: Dictionary = Resolver.damage_preview(dogs[1],enemies[0],3)
	check(preview.final==0 and preview.cover==1 and preview.guard==2,"Weak/Vulnerable/Cover/Guard composition")
	resolve(dogs[1],enemies[0],[Effect.make(Effect.Type.DAMAGE,3)])
	check(not enemies[0].statuses.has("guard"),"Direct zero damage still consumes Guard")
	check(Resolver.damage_preview(dogs[1],enemies[0],2,Resolver.DamageKind.ENVIRONMENTAL).final==2,"Environmental damage ignores cover")
	await fixture([1,0,2,3,4],[Vector2i(0,6),Vector2i(2,2)],[Vector2i(4,2),Vector2i(8,0),Vector2i(8,6)])
	battle.grid.set_terrain(Vector2i(4,2),"cover")
	give_hand(["quick_shot"])
	battle.select_card(battle.deck.hand[0])
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(Vector2i(4,2))))
	check(battle.preview_label.text.contains("预计伤害 1"),"Ranged card preview includes cover reduction")
	check(battle.play_selected_card(Vector2i(4,2)) and enemies[0].hp==7 and dogs[1].ap==2,"Ranged card actual cover damage matches preview")

func pattern_tests() -> void:
	await fixture([0,1,2,3,4],[Vector2i(2,2),Vector2i(0,6)],[Vector2i(3,2),Vector2i(4,2),Vector2i(5,2)])
	battle.debug_skills.assign([LineAttack])
	battle.select_skill(LineAttack)
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(Vector2i(3,2))))
	check(battle.pattern_cells.size()==3,"Line UI preview has three explicit cells")
	check(battle.preview_label.text.contains("命中 3 个敌人") and battle.preview_label.text.contains("预计总伤害 6"),"Line preview totals common-resolver damage")
	await capture("05-line-pattern")
	check(battle.play_selected_skill(Vector2i(3,2)) and enemies.all(func(e): return e.hp==6) and dogs[0].ap==1,"Line action damages all three through common resolver for one AP payment")
	dogs[0].ap=0
	battle.select_skill(LineAttack)
	check(battle.selected_skill==null and battle.get_valid_skill_targets(LineAttack).is_empty() and not battle.play_selected_skill(Vector2i(3,2)) and enemies.all(func(e): return e.hp==6),"Zero AP cannot select or execute AoE and has no legal targets")
	await fixture([0,1,2,3,4],[Vector2i(2,2),Vector2i(0,6)],[Vector2i(3,2),Vector2i(7,5),Vector2i(5,2)])
	battle.debug_skills.assign([LineAttack])
	battle.grid.set_terrain(Vector2i(4,2),"wall")
	battle.select_skill(LineAttack)
	check(LineAttack.target_pattern.get_cells(battle.grid,dogs[0].hex_coordinate,Vector2i(3,2)).size()==1,"Wall truncates line before blocker")
	battle.play_selected_skill(Vector2i(3,2))
	check(enemies[0].hp==6 and enemies[2].hp==8,"Line cannot damage beyond wall")
	battle.grid.set_terrain(Vector2i(4,2),"floor")
	crate(Vector2i(4,2))
	check(LineAttack.target_pattern.get_cells(battle.grid,dogs[0].hex_coordinate,Vector2i(3,2)).size()==1,"Crate truncates line")
	check(not battle.get_actor_skills(dogs[1]).has(LineAttack),"Debug AoE unavailable to B")

func queue_signature() -> Array:
	var signature: Array = battle.initiative_queue.map(func(e): return [String(e.unit.name),e.hidden_roll])
	signature.append(battle.deck.hand.map(func(c): return c.data.id))
	return signature

func normal_switch_tests() -> void:
	await expanded_fixture()
	current_scene=battle
	check(battle.battlefield_selector != null and battle.battlefield_selector.visible,"Normal F6 entry exposes global selector")
	await capture("06-normal-selector")
	var signatures := {}
	var baseline: int = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	for i in range(30):
		var old := battle
		old.enemy_turn_delay=0.4
		if i%3==0:
			while old._can_player_act():
				old._on_end_turn_pressed()
				await process_frame
				await process_frame
		old.player_units[0].hp=1
		old.player_units[0].statuses.apply("rooted")
		old.player_units[0].skill_cooldowns["battering_ram"]=2
		old.deck.discard_card(old.deck.hand[0])
		var index: int = i%2
		var parent := old.get_parent()
		var node_name := old.name
		old.battlefield_selector.item_selected.emit(index)
		await process_frame
		await process_frame
		battle=parent.get_node(NodePath(node_name))
		check(not is_instance_valid(old) and current_scene==battle and battle.battlefield_switch_count==i+1,"Normal switch %d replaces scene and current_scene" % (i+1))
		check(battle.player_units[0].hp==12 and battle.player_units[0].ap==3 and battle.player_units[0].statuses.entries.is_empty() and battle.player_units[0].skill_cooldowns.is_empty() and battle.deck.hand.size()==5 and battle.deck.discard_pile.is_empty() and occupied_hexes().size()==6 and clear_ranges(),"Normal switch %d resets HP/AP/status/CD/deck/occupancy/ranges" % (i+1))
		check(battle.enemy_units.map(func(e): return e.enemy_data.enemy_id)==["guardian","assassin","hex_mage","war_caller"] and battle.enemy_units.all(func(e): return e.ability_cooldowns.is_empty() and e.statuses.entries.is_empty()),"Normal switch %d preserves four archetypes and clears enemy cooldown/status" % (i+1))
		var key: String = battle.grid.battlefield_data.battlefield_id
		if signatures.has(key): check(queue_signature()==signatures[key],"Normal fixed-seed restart stable for "+key)
		else: signatures[key]=queue_signature()
		if i<2:
			var map := battle.grid.battlefield_data
			for hex: Vector2i in [Vector2i.ZERO,Vector2i(map.width-1,0),Vector2i(0,map.height-1),Vector2i(map.width-1,map.height-1),Vector2i(floori(map.width*0.5),floori(map.height*0.5))]:
				var point: Vector2 = battle.grid.to_global(battle.grid.hex_to_pixel(hex))
				await hover_at(point)
				check(battle.hover_active and battle.hovered_hex==hex and root.get_visible_rect().has_point(point),"Global selector fits and maps input at %s / %s" % [key,hex])
	await create_timer(0.12).timeout
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))==baseline,"Thirty normal switches have zero orphan growth")
	geometry_observations["normal_switches"]={"count":30,"orphan_delta":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))-baseline}

func sandbox_geometry_tests() -> void:
	if is_instance_valid(battle): battle.free()
	sandbox=SandboxScene.instantiate()
	root.add_child(sandbox)
	await process_frame
	for scenario_index in range(9):
		sandbox.select_scenario(scenario_index)
		sandbox.select_battlefield(1)
		battle=sandbox.battle
		check(sandbox.last_error.is_empty() and battle.grid.cells.size()==117 and not sandbox.battlefield_selector.disabled,"Global selector expanded scenario %d" % (scenario_index+1))
		if scenario_index==8: await capture("11-expanded-geometry")
		sandbox.select_battlefield(0)
		battle=sandbox.battle
		check(sandbox.last_error.is_empty() and battle.grid.cells.size()==63,"Global selector compact scenario %d" % (scenario_index+1))
	var allowed: Array[String] = sandbox.SCENARIOS[8].supported_battlefields.duplicate()
	sandbox.SCENARIOS[8].supported_battlefields.assign(["compact_test_arena"])
	sandbox.select_scenario(8)
	check(sandbox.battlefield_selector.visible and not sandbox.battlefield_selector.is_item_disabled(2) and not sandbox.battlefield_selector.is_item_disabled(3),"Legacy restriction retains both rectangular deployment options")
	sandbox.SCENARIOS[8].supported_battlefields.assign(allowed)
	sandbox.select_scenario(8)
	battle=sandbox.battle
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)
	await process_frame
	check(battle.debug_skills.size()==2 and sandbox.debug_skill_buttons.all(func(b): return b.visible and not b.disabled),"Scenario 9 debug skill controls available to A")
	await click_at(sandbox.debug_skill_buttons[0].get_global_rect().get_center())
	check(battle.selected_skill==Slam and battle.pattern_cells.size()==7,"Actual toolbar click selects Ground Slam and previews center/neighbors")
	check(not battle.play_selected_skill(Vector2i(0,0)) and dogs[0].ap==3,"Ground Slam rejects invalid center without AP cost")
	await capture("07-ground-slam-preview")
	var point: Vector2 = sandbox.viewport.get_parent().global_position + battle.grid.to_global(battle.grid.hex_to_pixel(battle.player_units[0].hex_coordinate))
	await click_at(point)
	check(enemies.all(func(e): return e.hp==6) and dogs[0].ap==1 and sandbox.diagnostics.damage_skills==6 and sandbox.diagnostics.aoe_hits==3,"Actual Ground Slam click hits three, no friendly fire, one AP payment")
	await capture("08-ground-slam-result")
	check(sandbox.diagnostics.summary_text().contains("掩体减伤：0 · 范围技能命中：3"),"Chinese diagnostics expose cover and AoE counters")
	sandbox.show_summary()
	await process_frame
	await capture("12-geometry-diagnostics")
	sandbox.summary_dialog.hide()
	for lethal_count in [1,3]:
		sandbox.restart_scenario()
		battle=sandbox.battle
		enemies.assign(battle.enemy_units)
		for i in range(lethal_count): enemies[i].hp=2
		battle.select_skill(Slam)
		battle.play_selected_skill(battle.player_units[0].hex_coordinate)
		check(battle.enemy_units.size()==3-lethal_count and enemies.slice(0,lethal_count).all(func(e): return not battle.grid.is_occupied(e.hex_coordinate)),"AoE %d deaths release occupancy safely" % lethal_count)
		if lethal_count==3: check(battle.battle_state==Battle.BattleState.BATTLE_WON and battle.selected_skill==null,"Multi-target lethal AoE finalizes Victory after full action")
	var baseline: int = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var count_before: int = sandbox.battlefield_switch_count
	var signatures := {}
	for i in range(30):
		var old := sandbox.battle
		if i%3==0 and old.battle_state!=Battle.BattleState.BATTLE_WON:
			old.enemy_turn_delay=0.08
			while old._can_player_act():
				old._on_end_turn_pressed()
				await process_frame
				await process_frame
		if old.battle_state==Battle.BattleState.PLAYER_UNIT_TURN:
			old.select_skill(Slam)
		old.player_units[0].hp=1
		old.player_units[0].statuses.apply("guard")
		for box in old.grid.objects.values(): box.take_damage(1)
		sandbox.select_battlefield(1-sandbox.battlefield_index)
		battle=sandbox.battle
		await process_frame
		check(not is_instance_valid(old) and battle.grid.objects.values().all(func(b): return b.hp==4) and battle.player_units[0].hp==12 and battle.player_units[0].statuses.entries.is_empty() and battle.selected_skill==null and battle.pattern_cells.is_empty() and occupied_hexes().size()==5 and clear_ranges(),"Sandbox switch %d resets crates/units/AoE/occupancy/ranges" % (i+1))
		check(battle.combat_event.get_connections().size()==1 and sandbox.diagnostics.aoe_hits==0,"Sandbox switch %d has one signal and fresh diagnostics" % (i+1))
		var key: String = battle.grid.battlefield_data.battlefield_id
		if signatures.has(key): check(queue_signature()==signatures[key],"Sandbox fixed-seed restart stable for "+key)
		else: signatures[key]=queue_signature()
	await create_timer(0.12).timeout
	check(battle.player_units.all(func(p): return p.hp==p.max_hp),"Pending old sandbox timers cannot damage the restarted battle")
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))==baseline,"Thirty sandbox switches have zero orphan growth")
	geometry_observations["sandbox_switches"]={"count":sandbox.battlefield_switch_count-count_before,"orphan_delta":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))-baseline}
	await capture("09-sandbox-geometry")
	battle=sandbox.battle
	battle.refresh_enemy_intents()
	var attacker: Enemy = battle.enemy_units[0]
	var threat_count: int = battle.grid.cells.values().filter(func(c): return c.attack_threat).size()
	check(attacker.intent.type==Intent.Type.ATTACK and threat_count>1,"Current attack intent shows attack region rather than only target")
	await capture("10-threat-preview")
	geometry_observations["threat_cells"]=threat_count

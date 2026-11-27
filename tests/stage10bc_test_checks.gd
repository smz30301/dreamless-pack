extends "res://tests/stage10a_test_checks.gd"

var ecology_observations: Dictionary = {}
var metrics_total: Dictionary = {}
var sampled_metrics: Dictionary = {}

func capture(name: String) -> void:
	# 夹具直接设置状态后，截图也必须读取最新意图和生命。
	if is_instance_valid(battle):
		battle._update_threats()
		battle._update_ui()
	await super.capture(name)

func _run() -> void:
	if report_dir == "res://../reports/battle-stage5/battle/": report_dir = "res://../reports/battle-stage10bc/stage10bc/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir))
	root.size = Vector2i(1280, 800)
	await mental_tests()
	await whisperer_tests()
	await warden_tests()
	await plague_tests()
	await marksman_tests()
	await context_tests()
	await synergy_tests()
	await timer_switch_tests()
	await new_encounter_tests()
	await new_lab_tests()
	collect_ecology()
	ecology_observations["metrics"] = metrics_total
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	var file := FileAccess.open(report_dir + "checks-" + mode + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks": results.size(), "failures": failures, "passed": failures == 0, "results": results}, "\t"))
	file.close()
	file = FileAccess.open(report_dir + "observations-" + mode + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(ecology_observations, "\t"))
	file.close()
	if is_instance_valid(sandbox): sandbox.free()
	elif is_instance_valid(battle): battle.free()
	await process_frame
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)

func collect_ecology() -> void:
	if diagnostics == null: return
	var key := str(diagnostics.get_instance_id())
	var current: Dictionary = {}
	current.merge(diagnostics.mental_metrics)
	current.merge(diagnostics.ecology_metrics)
	for id: String in diagnostics.new_enemy_intent_changes:
		current["intent_changes_" + id] = diagnostics.new_enemy_intent_changes[id]
	var previous: Dictionary = sampled_metrics.get(key, {})
	for id: String in current:
		metrics_total[id] = int(metrics_total.get(id, 0)) + int(current[id]) - int(previous.get(id, 0))
	sampled_metrics[key] = current.duplicate()

func fresh(players: Array[Vector2i] = [Vector2i(2,2),Vector2i(2,3)], foes: Array[Vector2i] = [Vector2i(3,2),Vector2i(8,0),Vector2i(8,6)]) -> void:
	collect_ecology()
	await fixture([0,1,2,3,4], players, foes)

func ability_plan(actor: Enemy, id: String, target: Player) -> RefCounted:
	return battle.enemy_actions.choose_ability(actor, [target], [id])

func set_wall(hex: Vector2i, present: bool = true) -> void:
	battle.grid.cells[hex].terrain = battle.grid.TERRAINS.wall if present else battle.grid.TERRAINS.floor
	battle.grid.cells[hex].walkable = not present
	battle.grid.cells[hex].queue_redraw()

func mental_tests() -> void:
	await fresh([Vector2i(1,2),Vector2i(1,3)],[Vector2i(8,0),Vector2i(8,5),Vector2i(8,6)])
	var dog: Player = dogs[0]
	var hp := dog.hp
	check(dog.stress == 0 and dog.max_stress == 6 and enemies[0].get("stress") == null, "Combat-only stress belongs only to players")
	var stress := Effect.make(Effect.Type.ADD_STRESS, 2)
	resolve(enemies[0], dog, [stress])
	check(dog.stress == 2 and dog.hp == hp, "Stress 0 to 2 leaves HP unchanged")
	dog.stress = 3
	resolve(enemies[0], dog, [stress])
	check(dog.stress == 5, "Stress 3 to 5")
	var before := dog.preview_stress(2)
	check(before.panic and before.after == 3 and dog.stress == 5 and not dog.statuses.has("panicked"), "Panic preview is pure")
	resolve(enemies[0], dog, [stress])
	check(dog.stress == 3 and dog.statuses.has("panicked") and dog.hp == hp, "Threshold triggers one Panicked and resets stress to 3")
	resolve(enemies[0], dog, [Effect.make(Effect.Type.ADD_STRESS, 99)])
	check(dog.stress == 5 and diagnostics.mental_metrics.panic_trigger_count == 1, "Pending Panic caps stress at 5 without stacking")
	resolve(dog, dog, [Effect.make(Effect.Type.HEAL, 3)])
	check(dog.stress == 5, "Heal does not reduce stress")
	battle._on_end_turn_pressed()
	await process_frame
	await process_frame
	check(dog.statuses.has("panicked") and dogs[1].ap == dogs[1].max_ap, "Panic waits for owner turn and does not affect other dog")
	var deadline := Time.get_ticks_msec() + 5000
	while not (battle.current_acting_unit == dog and battle.round_number == 2) and Time.get_ticks_msec() < deadline:
		if battle._can_player_act(): battle._on_end_turn_pressed()
		await create_timer(0.01).timeout
	check(battle.current_acting_unit == dog and dog.ap == 2 and dog.max_ap == 3, "Next actual owner turn restores 2 AP without changing max_ap")
	check(diagnostics.mental_metrics.panic_ap_lost == 1, "Diagnostics records one lost AP")
	await capture("02-panic-ui")
	battle._on_end_turn_pressed()
	await process_frame
	await process_frame
	check(not dog.statuses.has("panicked"), "Consumed Panic removed at that owner turn end")
	deadline = Time.get_ticks_msec() + 5000
	while not (battle.current_acting_unit == dog and battle.round_number == 3) and Time.get_ticks_msec() < deadline:
		if battle._can_player_act(): battle._on_end_turn_pressed()
		await create_timer(0.01).timeout
	check(dog.ap == 3 and dog.max_ap == 3, "Following owner turn restores full AP")
	await fresh()
	dog = dogs[0]
	dog.statuses.apply("guard")
	dog.statuses.apply("vulnerable")
	enemies[0].statuses.apply("weak")
	battle.grid.cells[dog.hex_coordinate].terrain = battle.grid.TERRAINS.cover
	resolve(enemies[0], dog, [stress])
	check(dog.stress == 2 and dog.statuses.has("guard") and dog.hp == 12, "Guard Cover Weak Vulnerable do not modify stress or consume Guard")
	check(diagnostics.units.DogA.damage_taken == 0, "Stress is excluded from HP damage diagnostics")
	var isolated := Player.new()
	isolated.max_ap = 0
	isolated.statuses.apply("panicked")
	check(isolated.refresh_ap() == 0 and isolated.ap == 0, "Panic AP restoration is bounded at zero")
	isolated.free()
	var rejected := resolve(dogs[0], enemies[0], [stress])
	check(rejected.stress == 0 and not rejected.effects[0].success and diagnostics.event_log_text().contains("目标没有压力资源"), "Unsupported Stress target rejection is safe in diagnostics and event log")
	var conditional_stress := Effect.make(Effect.Type.ADD_STRESS, 2)
	conditional_stress.min_starting_stress = 3
	dogs[1].stress = 0
	resolve(enemies[0], dogs[1], [conditional_stress])
	check(dogs[1].stress == 0 and diagnostics.event_log_text().contains("跳过附加效果"), "Conditional Stress rejection is safe in event log")
	collect_ecology()
	battle.free()
	battle = BattleScene.instantiate()
	use_legacy_enemy_fixture(battle)
	battle.get_node("HexGrid/DogA").speed = 100
	battle.initial_unit_state = {"DogA": {"starting_stress": 6, "ap": 3}}
	battle.debug_events = false
	battle.debug_fixed_seed = 64
	diagnostics = Diagnostics.new()
	battle.combat_event.connect(diagnostics.record)
	root.add_child(battle)
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)
	await process_frame
	check(battle.current_acting_unit == dogs[0] and dogs[0].stress == 3 and dogs[0].statuses.has("panicked") and dogs[0].ap == 2 and dogs[0].max_ap == 3, "Initial Stress6 triggers Panic and subtracts AP even with initial AP override")
	check(not battle._actions_revealed and clear_ranges(), "Initial Panic preserves explicit click to reveal action ranges")

func whisperer_tests() -> void:
	await fresh([Vector2i(2,2),Vector2i(2,3)],[Vector2i(5,2),Vector2i(8,0),Vector2i(8,6)])
	var actor := configure_enemy(0, "dread_whisperer")
	check([actor.max_hp,actor.speed,actor.move_range,actor.attack_damage,actor.attack_range] == [9,5,2,1,2], "Whisperer test attributes")
	set_wall(Vector2i(4,2))
	var box := crate(Vector2i(3,2))
	var plan := ability_plan(actor, "whisper", dogs[0])
	check(plan != null and plan.stress_preview.after == 2, "Whisper ignores wall and crate LOS but respects hex range")
	await capture("01-whisper-stress-intent")
	execute_plan(actor, plan.snapshot())
	check(dogs[0].stress == 2 and dogs[0].hp == 12 and box.hp == box.max_hp, "Whisper applies only stress")
	dogs[0].stress = 2
	plan = ability_plan(actor, "nightmare", dogs[0])
	execute_plan(actor, plan)
	check(dogs[0].stress == 4 and not dogs[0].statuses.has("weak"), "Nightmare starting stress2 does not apply Weak after gaining stress")
	dogs[0].stress = 3
	plan = ability_plan(actor, "nightmare", dogs[0])
	execute_plan(actor, plan)
	check(dogs[0].stress == 5 and dogs[0].statuses.has("weak"), "Nightmare starting stress3 applies existing Weak")
	dogs[0].stress = 1
	dogs[1].stress = 4
	battle.refresh_enemy_intents()
	check(actor.intent.target_unit == dogs[1], "Whisperer prefers higher stress legal player")
	dogs[1].statuses.apply("panicked")
	battle.refresh_enemy_intents()
	check(actor.intent.target_unit == dogs[0], "Already Panicked target priority decreases")
	battle._move_actor(dogs[0], Vector2i(0,0))
	check(ability_plan(actor, "whisper", dogs[0]) == null, "Mental ability still rejects out of range target")

func warden_tests() -> void:
	await fresh([Vector2i(2,3),Vector2i(0,6)],[Vector2i(5,3),Vector2i(8,0),Vector2i(8,6)])
	var actor := configure_enemy(0, "chain_warden")
	check([actor.max_hp,actor.speed,actor.move_range,actor.attack_damage,actor.attack_range] == [14,3,2,2,1], "Warden test attributes")
	spike(Vector2i(4,3))
	battle.refresh_enemy_intents()
	var plan := ability_plan(actor, "hook", dogs[0])
	check(plan != null and plan.forced_move_destination == Vector2i(4,3) and plan.hazard_preview == 2, "Hook preview uses existing Pull2 destination and landing hazard")
	check(battle._describe_intent(actor,actor.intent).contains("尖刺2环境伤害"), "Hook public intent explicitly exposes hazardous landing")
	await capture("03-hook-preview")
	execute_plan(actor, plan.snapshot())
	check(dogs[0].hex_coordinate == Vector2i(4,3) and dogs[0].hp == 10, "Hook resolves Pull2 and environmental landing damage")
	check(not battle.grid.is_occupied(Vector2i(2,3)) and battle.grid.is_occupied(Vector2i(4,3)) and battle.get_player_at(Vector2i(4,3)) == dogs[0], "Hook releases old occupancy and claims destination")
	check(diagnostics.terrain_metrics.pull_landing_hazard == 1 and diagnostics.ecology_metrics.hook_hazard == 1, "Hook hazard fact counted once")
	await capture("04-hook-spikes-result")
	dogs[0].statuses.apply("rooted")
	check(ability_plan(actor, "hook", dogs[0]) == null, "Rooted player cannot be Hook target")
	dogs[0].statuses.remove("rooted")
	var shackles := ability_plan(actor, "shackles", dogs[0])
	execute_plan(actor, shackles)
	check(dogs[0].statuses.has("rooted") and actor.ability_cooldowns.shackles == 2, "Shackles applies existing Rooted with two owner-turn cooldown")
	dogs[0].statuses.begin_turn()
	dogs[0].statuses.end_turn()
	check(not dogs[0].statuses.has("rooted"), "Shackles Rooted expires at target own turn end")
	await fresh([Vector2i(2,3),Vector2i(0,6)],[Vector2i(5,3),Vector2i(8,0),Vector2i(8,6)])
	actor = configure_enemy(0, "chain_warden")
	set_wall(Vector2i(4,3))
	check(ability_plan(actor, "hook", dogs[0]) == null, "Hook cannot cross wall")
	set_wall(Vector2i(4,3), false)
	var box := crate(Vector2i(4,3))
	check(ability_plan(actor, "hook", dogs[0]) == null, "Hook cannot cross crate")
	box.take_damage(99)
	battle._move_actor(enemies[1],Vector2i(4,3))
	check(ability_plan(actor, "hook", dogs[0]) == null, "Hook cannot cross occupied cell")

func plague_tests() -> void:
	await fresh([Vector2i(2,2),Vector2i(2,3)],[Vector2i(5,2),Vector2i(3,1),Vector2i(8,6)])
	var actor := configure_enemy(0, "plague_spitter")
	check([actor.max_hp,actor.speed,actor.move_range,actor.attack_damage,actor.attack_range] == [8,4,2,1,3], "Spitter test attributes")
	var plan := actor.intent
	var expected: Array[Vector2i] = actor.enemy_data.abilities[0].target_pattern.get_cells(battle.grid,actor.hex_coordinate,plan.target_hex)
	check(plan.ability.ability_id == "plague_spit" and plan.affected_target_ids.size() == 2 and plan.aoe_cells == expected, "Spit selects radius center hitting both players with exact Pattern cells")
	check(battle._describe_intent(actor,plan).contains("预计总伤害2") and battle._describe_intent(actor,plan).contains("附加虚弱"), "Spit public intent distinguishes total damage and attached Weak")
	var box := crate(Vector2i(1,2))
	var enemy_hp := enemies[1].hp
	battle._update_threats()
	check(plan.aoe_cells.all(func(h): return battle.grid.cells[h].attack_threat), "AoE threat cells match radius preview")
	await capture("05-plague-aoe-preview")
	execute_plan(actor, plan.snapshot())
	check(dogs[0].hp == 11 and dogs[1].hp == 7 and dogs.all(func(d): return d.statuses.has("weak")), "Spit applies direct1 and Weak to both players")
	check(enemies[1].hp == enemy_hp and box.hp == box.max_hp, "Enemy AoE does not harm enemies or crates")
	check(diagnostics.ecology_metrics.plague_multi_hit_count == 1, "Multi-target Spit diagnostic")
	await capture("06-plague-result")
	battle._move_actor(dogs[1],Vector2i(0,6))
	battle.refresh_enemy_intents()
	check(actor.intent.affected_target_ids.size() == 1, "Separated players reduce Spit hits to one")
	set_wall(Vector2i(4,2))
	check(ability_plan(actor, "plague_spit", dogs[0]) == null, "Spit checks source-to-center LOS")
	set_wall(Vector2i(4,2),false)
	battle._move_actor(dogs[1],Vector2i(1,2))
	set_wall(Vector2i(2,3))
	plan = ability_plan(actor,"plague_spit",dogs[0])
	check(plan != null and plan.affected_target_ids.size() == 2, "Radius targets are not independently rechecked for LOS")

func marksman_tests() -> void:
	await fresh([Vector2i(2,2),Vector2i(2,3)],[Vector2i(6,2),Vector2i(8,0),Vector2i(8,6)])
	var actor := configure_enemy(0,"marksman")
	check([actor.max_hp,actor.speed,actor.move_range,actor.attack_damage,actor.attack_range] == [7,5,2,2,4], "Marksman test attributes")
	dogs[1].hp = 4
	battle.refresh_enemy_intents()
	check(actor.intent.type == Intent.Type.AIM and actor.intent.target_unit == dogs[1], "Aim chooses legal low HP player")
	await capture("07-marksman-aim")
	var hp := dogs[1].hp
	execute_plan(actor,actor.intent.snapshot())
	check(dogs[1].hp == hp and actor.aim_target_stable_id == String(dogs[1].name) and actor.intent.type == Intent.Type.SNIPE, "Aim records instance target without damage and exposes Snipe")
	dogs[1].hp = 8
	dogs[1].statuses.apply("guard")
	dogs[1].statuses.apply("vulnerable")
	actor.statuses.apply("weak")
	battle.grid.cells[dogs[1].hex_coordinate].terrain = battle.grid.TERRAINS.cover
	battle.refresh_enemy_intents()
	check(actor.intent.damage == 2 and actor.intent.aim_target_id == String(dogs[1].name), "Snipe preview reuses Weak Vulnerable Cover Guard pipeline")
	await capture("08-marksman-snipe")
	execute_plan(actor,actor.intent.snapshot())
	check(dogs[1].hp == 6 and not dogs[1].statuses.has("guard") and actor.aim_target_stable_id.is_empty(), "Snipe deals expected direct damage and clears Aim")
	for outcome in ["blocked","crate","out_of_range","target_lost"]:
		await fresh([Vector2i(2,2),Vector2i(2,3)],[Vector2i(6,2),Vector2i(8,0),Vector2i(8,6)])
		actor = configure_enemy(0,"marksman")
		execute_plan(actor, ability_plan(actor,"aim",dogs[0]))
		var box: Node2D
		match outcome:
			"blocked": set_wall(Vector2i(4,2))
			"crate": box = crate(Vector2i(4,2))
			"out_of_range": battle._move_actor(dogs[0],Vector2i(0,0))
			"target_lost": dogs[0].take_damage(99)
		battle.refresh_enemy_intents()
		var saved := actor.intent.snapshot()
		var expected_state: String = "blocked" if outcome == "crate" else outcome
		check(saved.type == Intent.Type.SNIPE and saved.aim_state == expected_state and not saved.failure_reason.is_empty(), "Saved Snipe remains announced on "+outcome)
		if outcome == "blocked": await capture("09-snipe-los-blocked")
		if outcome == "crate":
			box.take_damage(99)
			battle.refresh_enemy_intents()
			check(actor.intent.aim_state == "ready", "Destroying crate restores dynamic Snipe validity without retargeting")
			box = crate(Vector2i(4,2))
		var survivor: Player = battle.player_units[-1]
		var survivor_hp := survivor.hp
		execute_plan(actor,saved)
		check(actor.aim_target_stable_id.is_empty() and survivor.hp == survivor_hp, "Failed Snipe clears Aim without alternate attack: "+outcome)
		check(int(diagnostics.ecology_metrics.get("snipe_"+expected_state,0)) == 1, "Snipe failure fact recorded: "+outcome)
	await fresh([Vector2i(0,2),Vector2i(0,3)],[Vector2i(6,2),Vector2i(8,0),Vector2i(8,6)])
	actor = configure_enemy(0,"marksman")
	execute_plan(actor,ability_plan(actor,"aim",dogs[0]))
	for i in battle.initiative_queue.size():
		if battle.initiative_queue[i].unit == dogs[1]: battle.current_turn_index = i
	battle.start_current_unit_turn()
	battle.select_skill(find_skill(dogs[1],"rescue_step"))
	battle.play_selected_skill(dogs[0].hex_coordinate)
	check(battle.skill_target_unit == dogs[0] and battle.play_selected_skill(Vector2i(0,1)), "Actual Rescue Step moves aimed friend beyond Snipe range")
	check(actor.intent.type == Intent.Type.SNIPE and actor.intent.aim_state == "out_of_range" and actor.intent.aim_target_id == String(dogs[0].name), "Rescue updates Snipe failure preview without changing saved target")
	var rescue_hp := dogs[0].hp
	execute_plan(actor,actor.intent.snapshot())
	check(dogs[0].hp == rescue_hp and not actor.aim_active and diagnostics.ecology_metrics.snipe_out_of_range == 1, "Snipe attempt after Rescue fails and clears Aim without fallback")

func context_tests() -> void:
	await fresh([Vector2i(2,3),Vector2i(5,0)],[Vector2i(5,3),Vector2i(4,4),Vector2i(8,6)])
	var actor := configure_enemy(0,"chain_warden")
	spike(Vector2i(4,3))
	var priority := PrioritySystem.new(battle.grid)
	var context := {"battle": battle, "ability": battle.enemy_actions.find_ability(actor,"hook")}
	var target: Player = dogs[0]
	var snapshot := [target.hex_coordinate,target.hp,target.stress,target.statuses.entries.duplicate(true),occupied_hexes()]
	var hazard := priority.evaluate(actor,dogs,[rule(PriorityRule.PriorityType.HAZARD_PULL_VALUE,100)],context)
	check(hazard.target == target and hazard.candidate_scores[0].score > 0, "Hazard Pull feature evaluates valid landing")
	var melee := priority.evaluate(actor,dogs,[rule(PriorityRule.PriorityType.MELEE_ALLY_PROXIMITY_AFTER_MOVE,10)],context)
	check(melee.target == target and melee.candidate_scores[0].score > 0, "Melee proximity uses ally attack range rather than archetype identity")
	target.stress = 4
	check(priority.evaluate(actor,dogs,[rule(PriorityRule.PriorityType.HIGHEST_STRESS,100)],context).target == target, "Highest Stress is proportional feature")
	target.statuses.apply("panicked")
	check(priority.evaluate(actor,dogs,[rule(PriorityRule.PriorityType.NOT_PANICKED,100)],context).target == dogs[1], "Not Panicked feature")
	target.statuses.remove("panicked")
	target.stress = 0
	var exposure := priority.evaluate(actor,dogs,[rule(PriorityRule.PriorityType.LOS_EXPOSED,1)],context)
	check(exposure.candidate_scores.all(func(row): return row.breakdown[0].value == 1), "LOS exposure uses actual board visibility")
	check(snapshot == [target.hex_coordinate,target.hp,target.stress,target.statuses.entries,occupied_hexes()], "Context evaluation leaves runtime and occupancy untouched")
	var plan := ability_plan(actor,"hook",target)
	var locked: RefCounted = plan.snapshot()
	plan.candidate_scores.clear()
	plan.hazard_preview = 99
	check(not locked.candidate_scores.is_empty() and locked.hazard_preview == 2, "New intent context remains independent in snapshots")
	battle.refresh_enemy_intents()
	battle.show_target_debug()
	check(battle.target_debug_panel.body.text.contains("危险") and battle.target_debug_panel.body.text.contains("总分"), "Target debug displays new context features from saved intent")
	await capture("12-context-score-panel")
	battle.target_debug_panel.hide()

func synergy_tests() -> void:
	await fresh([Vector2i(2,3),Vector2i(0,6)],[Vector2i(5,3),Vector2i(4,4),Vector2i(8,6)])
	var warden := configure_enemy(0,"chain_warden")
	var assassin := configure_enemy(1,"assassin")
	var old_type: int = assassin.intent.type
	execute_plan(warden,ability_plan(warden,"hook",dogs[0]))
	check(assassin.intent.type == Intent.Type.ATTACK and assassin.intent.type != old_type and diagnostics.ecology_metrics.hook_other_intent_changes > 0, "Hook naturally refreshes Assassin into adjacent attack")
	await fresh([Vector2i(2,2),Vector2i(0,6)],[Vector2i(5,2),Vector2i(6,2),Vector2i(8,6)])
	var mage := configure_enemy(0,"hex_mage")
	var marksman := configure_enemy(1,"marksman")
	execute_plan(mage,ability_plan(mage,"root_curse",dogs[0]))
	execute_plan(marksman,ability_plan(marksman,"aim",dogs[0]))
	check(dogs[0].statuses.has("rooted") and marksman.intent.type == Intent.Type.SNIPE and marksman.intent.aim_target_id == String(dogs[0].name), "Mage Root and Marksman Aim coexist through shared status and LOS")
	check(diagnostics.ecology_metrics.rooted_target_aimed == 1, "Diagnostics records Rooted and Aim overlap as fact")
	await fresh([Vector2i(2,2),Vector2i(2,3)],[Vector2i(5,2),Vector2i(4,3),Vector2i(8,6)])
	var spitter := configure_enemy(0,"plague_spitter")
	assassin = configure_enemy(1,"assassin")
	execute_plan(spitter,ability_plan(spitter,"plague_spit",dogs[0]))
	var previous_scores: Array = assassin.intent.candidate_scores.duplicate(true)
	battle._move_actor(dogs[1],Vector2i(0,6))
	battle.refresh_enemy_intents()
	check(assassin.intent.candidate_scores != previous_scores and assassin.intent.candidate_scores.any(func(row): return row.id == "DogB" and row.hex == Vector2i(0,6)), "Spit and player separation refresh Assassin from real HP and distance")
	await fresh([Vector2i(0,0),Vector2i(0,6)],[Vector2i(4,3),Vector2i(5,3),Vector2i(6,3)])
	var caller := configure_enemy(0,"war_caller")
	marksman = configure_enemy(1,"marksman")
	configure_enemy(2,"guardian")
	battle.refresh_enemy_intents()
	check(caller.intent.target_unit == marksman and caller.intent.ability.ability_id == "rage_chant", "Caller selects Marksman through generic highest-damage ally scoring")
	execute_plan(caller,caller.intent.snapshot())
	check(marksman.statuses.has("enraged"), "Generic buff resolves on new ranged ally")
	await fresh([Vector2i(0,0),Vector2i(0,6)],[Vector2i(4,3),Vector2i(5,3),Vector2i(6,3)])
	var guardian := configure_enemy(0,"guardian")
	var whisperer := configure_enemy(1,"dread_whisperer")
	whisperer.hp = 1
	battle.refresh_enemy_intents()
	check(guardian.intent.target_unit == whisperer and guardian.intent.ability.ability_id == "guard_ally", "Guardian protects injured Whisperer through unchanged priority")
	execute_plan(guardian,guardian.intent.snapshot())
	check(whisperer.statuses.has("guard"), "Guardian protection resolves on new mental ally")
	ecology_observations["synergy_cases"] = 5

func timer_switch_tests() -> void:
	collect_ecology()
	await open_encounter(Encounters.ENCOUNTERS[17])
	var parent := battle.get_parent()
	var node_name := String(battle.name)
	var warden: Enemy
	var marksman: Enemy
	for actor in enemies:
		if actor.enemy_data.enemy_id == "chain_warden": warden = actor
		if actor.enemy_data.enemy_id == "marksman": marksman = actor
	dogs[0].add_stress(5)
	marksman.set_aim(dogs[0])
	battle.enemy_turn_delay = 0.4
	battle.current_enemy_action_snapshot = null
	for i in battle.initiative_queue.size():
		if battle.initiative_queue[i].unit == warden: battle.current_turn_index = i
	battle.start_current_unit_turn()
	check(battle.current_enemy_action_snapshot != null and battle.current_acting_unit == warden, "Warden owns a pending real enemy timer before switch")
	var previous := battle
	battle.enemy_turn_delay = 5.0
	battle.select_battlefield(0)
	await bind_restarted(parent,node_name)
	var serial := battle.turn_serial
	var initial: Array = battle.player_units.map(func(d): return [d.hp,d.stress])
	await create_timer(0.5).timeout
	check(not is_instance_valid(previous) and battle.turn_serial == serial and initial == battle.player_units.map(func(d): return [d.hp,d.stress]), "Old waiting Warden cannot mutate new battle while new timer waits")
	check(dogs.all(func(d): return d.stress == 0) and enemies.all(func(e): return not e.aim_active and e.aim_target_stable_id.is_empty()), "Switch jointly resets existing Stress and Aim")


func new_encounter_tests() -> void:
	var expected := [["chain_warden","assassin","grunt"],["dread_whisperer","assassin"],["guardian","plague_spitter","plague_spitter"],["guardian","marksman"],["hex_mage","marksman","grunt"],["chain_warden","guardian","grunt"],["dread_whisperer","hex_mage","grunt"],["war_caller","marksman","guardian"],["plague_spitter","assassin","assassin"],["guardian","chain_warden","hex_mage","war_caller","marksman"]]
	check(Catalog.TYPES.size() == 49 and Encounters.ENCOUNTERS.size() == 18, "Nine legacy plus forty new enemies; eighteen formal encounters preserved")
	collect_ecology()
	var completion: Dictionary = {}
	for i in expected.size():
		var data: Resource = Encounters.ENCOUNTERS[i+8]
		var signature_before := definition_signature(data)
		for map_index in [0,1]:
			await open_encounter(data,map_index)
			check(battle.enemy_units.map(func(e): return e.enemy_data.enemy_id) == expected[i], "New encounter %d map%d required composition" % [i+9,map_index])
			check(occupied_hexes().size() == expected[i].size()+2 and battle.initiative_queue.size() == expected[i].size()+2, "New encounter occupancy and initiative unique")
			check(battle.player_units.all(func(d): return d.stress == 0) and battle.enemy_units.all(func(e): return e.aim_target_stable_id.is_empty()), "New encounter mental and aim runtime initialized")
		check(definition_signature(data) == signature_before, "Encounter shared definition stays immutable")
		diagnostics = Diagnostics.new()
		battle.combat_event.connect(diagnostics.record)
		battle.enemy_turn_delay = 0.002
		await complete_encounter()
		completion[data.encounter_id] = {"result": diagnostics.result, "rounds": battle.round_number, "mental":diagnostics.mental_metrics.duplicate(), "ecology":diagnostics.ecology_metrics.duplicate(), "intent_changes":diagnostics.new_enemy_intent_changes.duplicate()}
		collect_ecology()
	check(completion.size() == 10, "All ten new encounters have completion records")
	ecology_observations["encounter_completion"] = completion
	await open_encounter(Encounters.ENCOUNTERS[17],1,true)
	check(battle.encounter_controls.selector.item_count == 18, "Ordinary and lab selector expose all eighteen encounters")
	await capture("10-mixed-new-encounter")
	await click_at(battle.encounter_controls.selector.get_global_rect().get_center())
	await capture("11-encounter-selector-18")
	battle.encounter_controls.selector.get_popup().hide()
	root.size = Vector2i(1152,648)
	await process_frame
	check(root.get_visible_rect().encloses(battle.end_turn_button.get_global_rect()) and root.get_visible_rect().encloses(battle.get_node("DebugUI/Panel/Margin/Info/Legend").get_global_rect()), "New ordinary sidebar fits End Turn and full legend at 1152x648")
	root.size = Vector2i(1280,800)
	await process_frame
	var font_ok := true
	for control in battle.find_children("*","Control",true,false):
		if control is Label or control is Button:
			for character in control.text:
				if character.unicode_at(0)>=0x4e00 and character.unicode_at(0)<=0x9fff: font_ok = font_ok and control.get_theme_font("font").has_char(character.unicode_at(0))
	check(font_ok, "All new enemy mental and preview Chinese glyphs resolve")
	var parent := battle.get_parent()
	var node_name := String(battle.name)
	var baseline := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for i in range(10):
		var old := battle
		dogs[0].stress = 5
		dogs[0].statuses.apply("panicked")
		for enemy: Enemy in enemies:
			if enemy.enemy_data.enemy_id == "marksman": enemy.set_aim(dogs[0])
		battle.restart_encounter()
		await bind_restarted(parent,node_name)
		check(not is_instance_valid(old) and dogs.all(func(d): return d.stress == 0 and not d.statuses.has("panicked")) and enemies.all(func(e): return e.aim_target_stable_id.is_empty()), "Restart%d clears Stress Panic Aim" % (i+1))
		check(clear_ranges() and occupied_hexes().size() == 7 and current_scene == battle, "Restart%d clears selections and preserves active occupancy" % (i+1))
	for map_index in [0,1,0,1]:
		var old := battle
		dogs[0].stress = 5
		battle.select_battlefield(map_index)
		await bind_restarted(parent,node_name)
		check(not is_instance_valid(old) and dogs[0].stress == 0 and enemies.all(func(e): return e.aim_target_stable_id.is_empty()), "Battlefield switch clears mental and aim states")
	await create_timer(0.5).timeout
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == baseline, "Repeated restarts and switches have zero orphan delta")
	ecology_observations["restart_count"] = 10
	ecology_observations["switch_count"] = 4
	ecology_observations["orphan_delta"] = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))-baseline

func complete_encounter() -> void:
	var deadline := Time.get_ticks_msec()+12000
	while battle.battle_state not in [Battle.BattleState.BATTLE_WON,Battle.BattleState.BATTLE_LOST] and Time.get_ticks_msec()<deadline and battle.round_number<35:
		if battle._can_player_act():
			var dog: Player = battle.current_acting_unit
			battle.handle_hex_click(dog.hex_coordinate)
			if not battle.attack_targets.is_empty(): battle.handle_hex_click(battle.attack_targets[0])
			elif not battle.movement_range.is_empty() and not battle.enemy_units.is_empty():
				var candidates: Array = battle.movement_range.duplicate()
				candidates.sort_custom(func(a,b):
					var da := 999
					var db := 999
					for e: Enemy in battle.enemy_units:
						da = mini(da,battle.grid.hex_distance(a,e.hex_coordinate))
						db = mini(db,battle.grid.hex_distance(b,e.hex_coordinate))
					if da != db: return da<db
					return a.x<b.x or (a.x==b.x and a.y<b.y))
				battle.handle_hex_click(candidates[0])
			else: battle._on_end_turn_pressed()
		await create_timer(0.002).timeout
	check(battle.battle_state in [Battle.BattleState.BATTLE_WON,Battle.BattleState.BATTLE_LOST], "Encounter reaches natural victory or defeat: "+battle.encounter_data.encounter_id)

func new_lab_tests() -> void:
	if is_instance_valid(battle): battle.free()
	sandbox = SandboxScene.instantiate()
	root.add_child(sandbox)
	for index in range(10,14):
		sandbox.select_scenario(index)
		battle = sandbox.battle
		dogs.assign(battle.player_units)
		enemies.assign(battle.enemy_units)
		diagnostics = sandbox.diagnostics
		await process_frame
		check(sandbox.last_error.is_empty() and dogs.size()==2 and not enemies.is_empty(), "New lab%d valid runtime" % index)
		if index == 10:
			for preset in [0,3,5]:
				await click_at(sandbox.mental_preset_buttons[[0,3,5].find(preset)].get_global_rect().get_center())
				battle = sandbox.battle
				check(battle.player_units.all(func(d): return d.stress==preset), "Actual stress preset button restarts both dogs at %d" % preset)
			var scenario: Resource = sandbox.configured_scenario()
			scenario.player_setup[0].starting_stress = 6
			var player_data: Resource = scenario.player_setup[0].character
			check(sandbox.validate_scenario(scenario).is_empty() and player_data.max_ap==3, "Starting pressure threshold accepted without resource AP mutation")
			await capture("13-mental-lab-presets")
		if index == 12:
			sandbox.set_formation(false)
			battle = sandbox.battle
			check(battle.enemy_units[0].intent.affected_target_ids.size()==1, "Split preset produces one-player AoE intent")
			sandbox.set_formation(true)
			battle = sandbox.battle
			check(battle.enemy_units[0].intent.affected_target_ids.size()==2, "Clustered preset produces two-player AoE intent")
		if index == 13: await capture("14-marksman-lab-cover")
		for map_index in [0,1]:
			sandbox.select_battlefield(map_index)
			battle = sandbox.battle
			check(sandbox.last_error.is_empty() and battle.player_units.all(func(d): return d.stress>=0 and d.stress<6), "New lab supports configured battlefield switch")
		collect_ecology()
		check(sandbox.viewport.get_visible_rect().encloses(battle.get_node("DebugUI/Panel/Margin/Info/Legend").get_global_rect()), "New lab sidebar full legend fits SubViewport")
	var original_scenarios := ["ap_decision", "action_vs_card", "intent_manipulation", "shared_hand", "initiative", "character_combo", "protection_reposition", "terrain_foundation", "tactical_geometry", "enemy_archetype_lab", "mental_combat_lab", "position_control_lab", "aoe_pressure_lab", "marksman_lab"]
	check(sandbox.SCENARIOS.size() >= 14 and sandbox.SCENARIOS.slice(0, 14).map(func(scenario): return scenario.resource_path.get_file().get_basename()) == original_scenarios, "Original fourteen scenarios retain exact resource identity and order")
	sandbox.free()
	sandbox = null
	battle = null

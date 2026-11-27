extends "res://tests/stage9_test_checks.gd"

const Encounters = preload("res://encounters/encounter_manager.gd")
const SpawnData = preload("res://encounters/enemy_spawn_data.gd")
const PrioritySystem = preload("res://enemy/target_priority_system.gd")
const PriorityRule = preload("res://enemy/target_priority_rule.gd")
const EncounterScene = preload("res://scenes/combat_encounter_sandbox.tscn")
var stage10_observations: Dictionary = {}

func _run() -> void:
	if report_dir == "res://../reports/battle-stage5/battle/": report_dir = "res://../reports/battle-stage10a/stage10a/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir))
	root.size = Vector2i(1280,800)
	await encounter_loading_tests()
	await priority_tests()
	await locked_reason_tests()
	await encounter_ui_tests()
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	var file := FileAccess.open(report_dir+"checks-"+mode+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":results.size(),"failures":failures,"passed":failures==0,"results":results},"\t"))
	file.close()
	file=FileAccess.open(report_dir+"observations-"+mode+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(stage10_observations,"\t"))
	file.close()
	if is_instance_valid(battle): battle.free()
	await process_frame
	print("RESULT: %d checks, %d failures" % [results.size(),failures])
	quit(0 if failures==0 else 1)

func open_encounter(data: Resource, map_index: int = 1, lab: bool = false) -> void:
	if is_instance_valid(battle): battle.free()
	battle = EncounterScene.instantiate() if lab else BattleScene.instantiate()
	battle.encounter_data = data
	battle.get_node("HexGrid").battlefield_data = Manager.load_map(map_index)
	battle.encounter_map_override = battle.get_node("HexGrid").battlefield_data
	battle.debug_fixed_seed = 64
	battle.debug_events = false
	battle.enemy_turn_delay = 0.4
	root.add_child(battle)
	current_scene = battle
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)
	await process_frame

func definition_signature(data: Resource) -> Array:
	return [data.encounter_id,data.display_name,data.battlefield_id,data.difficulty,data.enemy_spawns.map(func(s): return [s.enemy_type,s.spawn_coordinate,s.optional_level])]

func encounter_loading_tests() -> void:
	var expected := [["grunt","grunt"],["guardian","guardian","war_caller"],["assassin","assassin","hex_mage"],["hex_mage","war_caller","grunt","grunt"],["guardian","assassin","hex_mage"],["guardian","assassin","hex_mage","war_caller"],["guardian","war_caller","war_caller"],["assassin","hex_mage","war_caller","guardian"]]
	check(Encounters.ENCOUNTERS.size()>=8,"Original eight configured encounters retained")
	for i in expected.size():
		var data: Resource = Encounters.ENCOUNTERS[i]
		var before := definition_signature(data)
		check(data.enemy_spawns.map(func(s): return s.enemy_type)==expected[i],"Encounter %d has required composition" % (i+1))
		var properties: Array = data.get_property_list().map(func(p): return p.name)
		check(not ["hp","statuses","intent","ability_cooldowns"].any(func(p): return properties.has(p)),"Encounter resource stores definitions only")
		for map_index in [1,0]:
			await open_encounter(data,map_index)
			check(battle.enemy_units.map(func(e): return e.enemy_data.enemy_id)==expected[i],"Encounter %d map %d binds correct EnemyData" % [i+1,map_index])
			check(occupied_hexes().size()==2+expected[i].size() and battle.initiative_queue.size()==2+expected[i].size(),"Only active encounter enemies enter occupancy and initiative")
			check(battle.enemy_units.all(func(e): return e.is_alive() and e.visible and e.hp==e.max_hp and e.ability_cooldowns.is_empty() and e.statuses.entries.is_empty()),"Fresh encounter units have independent clean runtime state")
			var exact := true
			for index in battle.enemy_units.size(): exact=exact and battle.enemy_units[index].hex_coordinate==data.enemy_spawns[index].spawn_coordinate
			check(exact,"Spawn coordinates come from EncounterData")
			var unused: Array = battle.grid.get_children().filter(func(n): return n is Enemy and not battle.enemy_units.has(n))
			check(unused.size()==4-expected[i].size() and unused.all(func(e): return not e.visible and not e.is_alive() and not battle.initiative_queue.any(func(entry): return entry.unit==e)),"Unused scene enemy nodes remain but are inactive")
			check(battle.grid.get_node_or_null("EnemyD")!=null,"Original four Enemy scene nodes preserved")
			check(battle.enemy_units.all(func(e): return e.intent!=null and not e.intent.target_reason.is_empty() and not e.intent.candidate_scores.is_empty()),"Every active intent includes a reason and scored candidates")
		check(definition_signature(data)==before,"Encounter definition remains unchanged after both maps")
		if i==0: await capture("01-first-contact-two-enemies")
		if i==6:
			check(enemies[1].display_name!=enemies[2].display_name and enemies[1].marker!=enemies[2].marker,"Repeated classes have distinct visible names and markers")
			await capture("02-support-fortress")
	var map: Resource = Manager.load_map(1)
	var players := [map.default_spawns.DogA,map.default_spawns.DogB]
	for kind in ["unknown","outside","duplicate","wall","crate","player","level","empty"]:
		var invalid: Resource = Encounters.ENCOUNTERS[5].duplicate(true)
		invalid.battlefield_id = "expanded_tactical_arena"
		match kind:
			"unknown": invalid.enemy_spawns[0].enemy_type="missing"
			"outside": invalid.enemy_spawns[0].spawn_coordinate=Vector2i(-1,0)
			"duplicate": invalid.enemy_spawns[0].spawn_coordinate=invalid.enemy_spawns[1].spawn_coordinate
			"wall": invalid.enemy_spawns[0].spawn_coordinate=Vector2i(4,1)
			"crate": invalid.enemy_spawns[0].spawn_coordinate=Vector2i(5,3)
			"player": invalid.enemy_spawns[0].spawn_coordinate=players[0]
			"level": invalid.enemy_spawns[0].optional_level=0
			"empty": invalid.enemy_spawns.clear()
		check(not Encounters.validate(invalid,map,players).is_empty(),"Reject invalid encounter: "+kind)
		var old_id := battle.get_instance_id()
		check(not battle.load_encounter(invalid) and battle.get_instance_id()==old_id and not battle._map_switch_pending,"Invalid load preserves running battle: "+kind)
	var extended: Resource = Encounters.ENCOUNTERS[5].duplicate(true)
	extended.encounter_id="five_unit_test"
	var extra := SpawnData.new()
	extra.enemy_type="grunt"
	extra.spawn_coordinate=Vector2i(8,3)
	extended.enemy_spawns.append(extra)
	extended.enemy_spawns[0].optional_level=9
	extended.difficulty=9
	await open_encounter(extended)
	check(battle.enemy_units.size()==5 and battle.grid.get_node_or_null("EncounterEnemy5")!=null and occupied_hexes().size()==7,"Manager creates additional runtime nodes when placeholders are insufficient")
	check(battle.enemy_units[0].max_hp==18 and battle.enemy_units[0].attack_damage==3,"Optional level and difficulty do not silently scale stats")
	battle.free()
	battle=BattleScene.instantiate()
	var compact_definition: Resource = Encounters.ENCOUNTERS[0].duplicate(true)
	compact_definition.battlefield_id="compact_test_arena"
	battle.encounter_data=compact_definition
	battle.debug_events=false
	root.add_child(battle)
	check(battle.grid.cells.size()==63 and battle.grid.battlefield_data.battlefield_id==compact_definition.battlefield_id,"Initial scene selects battlefield from EncounterData before grid ready")
	stage10_observations["encounters"]={"count":8,"maps_per_encounter":2,"extra_node":true,"invalid_cases":8}

func rule(type: int, weight: float) -> Resource:
	var result := PriorityRule.new()
	result.priority_type=type
	result.weight=weight
	return result

func priority_tests() -> void:
	await fixture()
	var priority := PrioritySystem.new(battle.grid)
	var actor: Enemy = enemies[0]
	dogs[0].hp=6
	dogs[1].hp=2
	var evaluation := priority.evaluate(actor,dogs,[rule(PriorityRule.PriorityType.LOWEST_HP,100)])
	check(evaluation.target==dogs[1] and is_equal_approx(evaluation.candidate_scores[0].score,75.0),"LOWEST_HP scores missing HP ratio rather than raw HP")
	dogs[0].statuses.apply("guard")
	check(priority.evaluate(actor,dogs,[rule(PriorityRule.PriorityType.NO_GUARD,10)]).target==dogs[1],"NO_GUARD prefers unguarded candidate")
	check(priority.evaluate(actor,dogs,[rule(PriorityRule.PriorityType.BACKLINE,1)]).target==dogs[1],"BACKLINE recognizes ranged Dog B without node-name matching")
	dogs[0].ap=1
	dogs[1].ap=3
	check(priority.evaluate(actor,dogs,[rule(PriorityRule.PriorityType.HIGHEST_AP,100)]).target==dogs[1],"HIGHEST_AP uses current AP")
	check(priority.evaluate(actor,dogs,[rule(PriorityRule.PriorityType.HIGHEST_DAMAGE,1)]).target==dogs[0],"HIGHEST_DAMAGE uses basic player damage")
	var swapped: Array = [dogs[1],dogs[0]]
	check(priority.evaluate(actor,swapped,[rule(PriorityRule.PriorityType.NEAREST,1)]).target==dogs[0],"Equal distance ties use stable order regardless of candidate iteration order")
	var signature: Array = evaluation.candidate_scores.duplicate(true)
	check(priority.evaluate(actor,dogs,[rule(PriorityRule.PriorityType.LOWEST_HP,100)]).candidate_scores==signature,"Repeated evaluations have identical scores and breakdown")
	dogs[1].take_damage(99)
	check(priority.evaluate(actor,swapped,[rule(PriorityRule.PriorityType.LOWEST_HP,100)]).candidate_scores.size()==1,"Dead candidates are excluded")
	await fixture([0,1,2,3,4],[Vector2i(2,2),Vector2i(0,6)],[Vector2i(3,2),Vector2i(4,2),Vector2i(5,2)])
	actor=configure_enemy(0,"guardian")
	enemies[2].hp=1
	battle.refresh_enemy_intents()
	check(actor.intent.ability.ability_id=="guard_ally" and actor.intent.target_unit==enemies[2] and actor.intent.target_reason.contains("生命"),"Guardian protects lower-HP ally even when another ally is nearer")
	enemies[2].statuses.apply("guard")
	battle.refresh_enemy_intents()
	check(actor.intent.target_unit==enemies[1] and actor.intent.candidate_scores.size()==1,"Guarded ally filtered before scoring")
	await fixture()
	actor=configure_enemy(0,"assassin")
	check(actor.intent.target_unit==dogs[1] and actor.intent.target_reason.contains("后排"),"Assassin prefers ranged Dog B when HP, Guard and distance tie")
	dogs[1].statuses.apply("guard")
	battle.refresh_enemy_intents()
	check(actor.intent.target_unit==dogs[0],"Assassin score updates when Dog B gains Guard")
	dogs[0].hp=3
	battle._move_actor(dogs[0],Vector2i(0,0))
	battle.refresh_enemy_intents()
	check(actor.intent.ability.ability_id=="basic_strike" and actor.intent.target_unit==dogs[1] and actor.intent.candidate_scores.size()==1,"Assassin selects legal adjacent attack instead of out-of-range low-HP target")
	await fixture()
	actor=configure_enemy(0,"hex_mage")
	check(actor.intent.target_unit==dogs[0],"Mage resolves equal AP by higher base damage")
	dogs[1].ap=4
	battle.refresh_enemy_intents()
	check(actor.intent.target_unit==dogs[1] and actor.intent.target_reason.contains("行动点"),"Mage prioritizes higher AP dynamically")
	dogs[1].ap=3
	dogs[1].attack_damage=9
	battle.refresh_enemy_intents()
	check(actor.intent.target_unit==dogs[1],"Mage equal-AP score reflects changed damage")
	await fixture([0,1,2,3,4],[Vector2i(2,2),Vector2i(0,6)],[Vector2i(3,2),Vector2i(4,2),Vector2i(5,2)])
	actor=configure_enemy(0,"war_caller")
	configure_enemy(1,"guardian")
	configure_enemy(2,"assassin")
	battle.refresh_enemy_intents()
	check(actor.intent.target_unit==enemies[2] and actor.intent.target_reason.contains("伤害"),"Caller scores highest-damage ally using ability damage")
	enemies[2].statuses.apply("enraged","test",2)
	battle.refresh_enemy_intents()
	check(actor.intent.target_unit==enemies[1] and actor.intent.candidate_scores.size()==1,"Caller excludes already Enraged ally before scoring")
	await fixture([0,1,2,3,4],[Vector2i(3,2),Vector2i(5,5)],[Vector2i(5,2),Vector2i(8,0),Vector2i(8,6)])
	actor=enemies[0]
	actor.attack_range=3
	battle.grid.cells[Vector2i(4,2)].terrain=battle.grid.TERRAINS.wall
	battle.grid.cells[Vector2i(4,2)].walkable=false
	battle.refresh_enemy_intents()
	check(actor.intent.type==Intent.Type.ATTACK and actor.intent.target_unit==dogs[1] and actor.intent.candidate_scores.size()==1,"Grunt scores valid LOS attack candidates before pursuing blocked nearer target")
	stage10_observations["priority"]={"types":6,"hp_ratio_score":75,"stable_ties":true,"legal_candidates_first":true}

func locked_reason_tests() -> void:
	await fixture()
	var actor := configure_enemy(0,"hex_mage")
	dogs[0].ap=3
	dogs[1].ap=1
	battle.refresh_enemy_intents()
	var locked: RefCounted = actor.intent.snapshot()
	var original_scores: Array = locked.candidate_scores.duplicate(true)
	var original_reason: String = locked.target_reason
	dogs[1].ap=10
	battle.refresh_enemy_intents()
	check(actor.intent.target_unit==dogs[1] and locked.target_unit==dogs[0],"Dynamic preview can change while previous snapshot retains target")
	actor.intent.candidate_scores[0].score=9999
	check(locked.candidate_scores==original_scores and locked.target_reason==original_reason,"Snapshot deep-copies candidate scores and reason")
	execute_plan(actor,locked)
	check(dogs[0].statuses.has("rooted") and not dogs[1].statuses.has("rooted"),"Execution uses locked target despite higher-scoring alternative")
	check(battle._intent_data(locked).target_reason==original_reason,"Intent events carry the same saved reason")
	battle.current_acting_unit=actor
	battle.current_enemy_action_snapshot=locked
	battle.initiative_queue[battle.current_turn_index].completed=false
	battle.show_target_debug()
	check(battle.target_debug_panel.body.text.contains(original_reason) and battle.target_debug_panel.body.text.contains("已锁定") and not battle.target_debug_panel.body.text.contains("9999"),"Debug panel reads locked score snapshot without re-evaluating")
	await capture("03-locked-target-scores")
	battle.target_debug_panel.hide()
	stage10_observations["locked_reason"]={"copied":true,"execution_retargeted":false}

func bind_restarted(parent: Node, node_name: String) -> void:
	await process_frame
	await process_frame
	battle=parent.get_node(NodePath(node_name))
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)

func encounter_ui_tests() -> void:
	await open_encounter(Encounters.ENCOUNTERS[5],1,true)
	check(battle.encounter_sandbox and battle.encounter_controls.selector.item_count==Encounters.ENCOUNTERS.size(),"Encounter sandbox exposes eight definitions")
	check(battle.encounter_controls.preview.text.contains("遭遇实验室") and battle.encounter_controls.preview.text.contains("敌人列表"),"Encounter sandbox shows its lab label and enemy list")
	await capture("04-encounter-sandbox-expanded")
	await click_at(battle.encounter_controls.debug_button.get_global_rect().get_center())
	check(battle.target_debug_panel.visible and battle.target_debug_panel.body.text.contains("总分") and battle.target_debug_panel.body.text.contains("原因"),"Real target-score button opens candidate breakdown")
	await capture("05-encounter-debug-panel")
	battle.target_debug_panel.hide()
	var old := battle
	var parent := battle.get_parent()
	var node_name := String(battle.name)
	battle.encounter_controls.selector.select(0)
	battle.encounter_controls.selector.item_selected.emit(0)
	check(battle.encounter_data.encounter_id=="dark_squad" and battle.encounter_controls.preview.text.contains("步兵"),"Selecting an encounter previews composition until Load is pressed")
	await click_at(battle.encounter_controls.load_button.get_global_rect().get_center())
	await bind_restarted(parent,node_name)
	check(not is_instance_valid(old) and battle.encounter_data.encounter_id=="first_contact" and battle.enemy_units.size()==2 and current_scene==battle,"Real Load button replaces battle with selected encounter")
	old=battle
	enemies[0].take_damage(2)
	enemies[0].statuses.apply("weak")
	enemies[0].ability_cooldowns["test"]=2
	battle.encounter_controls.restart_button.pressed.emit()
	await bind_restarted(parent,node_name)
	check(not is_instance_valid(old) and enemies[0].hp==8 and enemies[0].statuses.entries.is_empty() and enemies[0].ability_cooldowns.is_empty(),"Restart restores HP and clears enemy status/cooldown")
	var baseline: int = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	for i in range(20):
		old=battle
		battle.battlefield_selector.item_selected.emit(i%2)
		await bind_restarted(parent,node_name)
		check(not is_instance_valid(old) and battle.encounter_data.encounter_id=="first_contact" and battle.enemy_units.size()==2 and occupied_hexes().size()==4 and current_scene==battle,"Encounter switch %d retains composition and replaces lifecycle" % (i+1))
		check(clear_ranges() and battle.selected_card==null and battle.selected_skill==null and battle.enemy_units.all(func(e): return e.statuses.entries.is_empty() and e.ability_cooldowns.is_empty()),"Encounter switch %d clears temporary state" % (i+1))
	await create_timer(0.45).timeout
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))==baseline,"Twenty encounter switches have no orphan growth")
	stage10_observations["switches"]={"count":20,"orphan_delta":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))-baseline}
	await open_encounter(Encounters.ENCOUNTERS[5],0)
	root.size=Vector2i(1152,648)
	await process_frame
	check(root.get_visible_rect().encloses(battle.encounter_controls.get_global_rect()) and root.get_visible_rect().encloses(battle.end_turn_button.get_global_rect()),"Normal F6 1152x648 keeps encounter toolbar and End Turn in bounds")
	check(battle.intent_label.get_parent() is ScrollContainer and battle.intent_label.text.contains("原因"),"Scrollable sidebar displays saved target reasons")
	var font_ok := true
	for control in battle.find_children("*","Control",true,false):
		if control is Label or control is Button:
			for character in control.text:
				if character.unicode_at(0)>=0x4e00 and character.unicode_at(0)<=0x9fff: font_ok=font_ok and control.get_theme_font("font").has_char(character.unicode_at(0))
	check(font_ok,"All encounter and reason Chinese labels resolve glyphs")
	await capture("06-normal-compact-1152")
	for enemy: Enemy in battle.enemy_units.duplicate(): enemy.take_damage(99)
	check(battle.battle_state==Battle.BattleState.BATTLE_WON and occupied_hexes().size()==2,"Encounter Victory ignores inactive placeholders and releases active enemies")
	await open_encounter(Encounters.ENCOUNTERS[0])
	for dog: Player in battle.player_units.duplicate(): dog.take_damage(99)
	check(battle.battle_state==Battle.BattleState.BATTLE_LOST and battle.end_turn_button.disabled and clear_ranges(),"Encounter Defeat disables player actions")

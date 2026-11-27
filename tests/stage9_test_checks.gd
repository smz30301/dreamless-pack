extends "res://tests/stage8b_test_checks.gd"
const Catalog = preload("res://enemy/enemy_catalog.gd")
const EnemyData = preload("res://enemy/enemy_data.gd")
var stage9_observations: Dictionary = {}

func _run() -> void:
	if report_dir == "res://../reports/battle-stage5/battle/": report_dir = "res://../reports/battle-stage9/stage9/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir))
	root.size=Vector2i(1280,800)
	await data_tests()
	await normal_archetype_entry_tests()
	await guardian_tests()
	await assassin_tests()
	await mage_tests()
	await caller_tests()
	await archetype_effect_tests()
	await lab_tests()
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	var file := FileAccess.open(report_dir+"checks-"+mode+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":results.size(),"failures":failures,"passed":failures==0,"results":results},"\t"))
	file.close()
	file=FileAccess.open(report_dir+"observations-"+mode+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(stage9_observations,"\t"))
	file.close()
	if is_instance_valid(sandbox): sandbox.free()
	elif is_instance_valid(battle): battle.free()
	await process_frame
	print("RESULT: %d checks, %d failures" % [results.size(),failures])
	quit(0 if failures==0 else 1)

func configure_enemy(index: int, id: String) -> Enemy:
	var actor: Enemy = enemies[index]
	actor.configure(Catalog.TYPES[id])
	battle._resolve_battlefield_change()
	return actor

func normal_archetype_entry_tests() -> void:
	var entry_observations := {}
	for map_index in [1,0]:
		if is_instance_valid(battle): battle.free()
		battle=BattleScene.instantiate()
		var map: Resource = Manager.load_map(map_index)
		battle.encounter_map_override=map
		battle.debug_events=false
		battle.debug_fixed_seed=64
		battle.enemy_turn_delay=0.4
		diagnostics=Diagnostics.new()
		battle.combat_event.connect(diagnostics.record)
		root.size=Vector2i(1152,648)
		root.add_child(battle)
		dogs.assign(battle.player_units)
		enemies.assign(battle.enemy_units)
		await process_frame
		var ids: Array = enemies.map(func(e): return e.enemy_data.enemy_id)
		check(ids==["guardian","assassin","hex_mage","war_caller"],"Normal map %d uses four distinct scene archetypes" % map_index)
		check(enemies.map(func(e): return e.max_hp)==[18,8,10,12] and enemies.map(func(e): return e.speed)==[2,8,5,4],"Normal entry retains resource HP and speed")
		check(battle.grid.cells.size()==map.width*map.height and battle.initiative_queue.size()==6 and occupied_hexes().size()==6,"Normal entry has six living actors and unique occupancy")
		check(Manager.validate_map(map,map.default_spawns.values()).is_empty(),"Normal map has valid six-unit spawns")
		for actor: Node2D in battle.player_units+battle.enemy_units:
			check(actor.hex_coordinate==(map.default_spawns[String(actor.name)] if actor is Player else battle.spawn_diagnostics.positions[enemies.find(actor)]) and not battle.grid.is_hazard(actor.hex_coordinate) and battle.grid.get_object_at(actor.hex_coordinate)==null,"Normal entry legal configured spawn "+String(actor.name))
		check(clear_ranges() and battle.selected_card==null and battle.selected_skill==null,"Normal entry begins without leftover action highlights")
		for enemy: Enemy in enemies:
			check(enemy.intent!=null and battle.intent_label.text.contains(enemy.display_name) and battle.intent_label.text.contains("%d/%d" % [enemy.hp,enemy.max_hp]),"Normal sidebar exposes role, HP and intent "+enemy.display_name)
		var font_ok := true
		for control in battle.find_children("*","Control",true,false):
			if control is Label or control is Button:
				for character in control.text:
					if character.unicode_at(0)>=0x4e00 and character.unicode_at(0)<=0x9fff: font_ok=font_ok and control.get_theme_font("font").has_char(character.unicode_at(0))
		check(font_ok,"Normal four-archetype Chinese UI glyph coverage")
		check(battle.intent_label.get_parent().get_global_rect().end.y<=battle.end_turn_button.get_global_rect().position.y and root.get_visible_rect().encloses(battle.end_turn_button.get_global_rect()) and root.get_visible_rect().encloses(battle.action_label.get_global_rect()),"Normal 1152x648 sidebar keeps intent, End Turn and action text visible")
		await capture("08-normal-%s-1152" % map.battlefield_id)
		root.size=Vector2i(1280,800)
		await process_frame
		check(root.get_visible_rect().encloses(battle.end_turn_button.get_global_rect()),"Normal 1280x800 sidebar remains visible")
		battle.enemy_turn_delay=0.01
		var deadline := Time.get_ticks_msec()+6000
		var clicked_turns := 0
		while battle.round_number<4 and battle.battle_state not in [Battle.BattleState.BATTLE_WON,Battle.BattleState.BATTLE_LOST] and Time.get_ticks_msec()<deadline:
			if battle._can_player_act():
				await click_at(battle.end_turn_button.get_global_rect().get_center())
				clicked_turns+=1
			else: await create_timer(0.01).timeout
		check(battle.round_number>=4 and clicked_turns>=6,"Normal entry real End Turn clicks advance three rounds")
		for ability_name in ["暗影步","护卫同伴","激怒战歌"]:
			check(int(diagnostics.enemy_abilities.get(ability_name,0))>0,"Normal entry actually executes "+ability_name)
		check(int(diagnostics.enemy_abilities.get("束缚咒",0))+int(diagnostics.enemy_abilities.get("虚弱咒",0))>0,"Normal entry Mage actually debuffs")
		entry_observations[map.battlefield_id]={"roles":ids,"end_turn_clicks":clicked_turns,"rounds":battle.round_number,"abilities":diagnostics.enemy_abilities.duplicate(true)}
		await capture("09-normal-%s-rounds" % map.battlefield_id)
		for enemy: Enemy in battle.enemy_units.duplicate(): enemy.take_damage(99)
		check(battle.battle_state==Battle.BattleState.BATTLE_WON and occupied_hexes().size()==battle.player_units.size() and battle.end_turn_button.disabled,"Normal four-archetype Victory releases enemy occupancy and disables input")
	stage9_observations["normal_entry"]=entry_observations
	root.size=Vector2i(1280,800)

func execute_plan(actor: Enemy, plan: RefCounted) -> void:
	battle.battle_state=Battle.BattleState.ENEMY_UNIT_TURN
	battle.current_acting_unit=actor
	for i in battle.initiative_queue.size():
		if battle.initiative_queue[i].unit==actor: battle.current_turn_index=i
	battle.current_enemy_action_snapshot=plan
	battle._action_in_progress=true
	battle._execute_enemy_intent(actor,plan)
	battle._action_in_progress=false
	battle.current_enemy_action_snapshot=null
	if not battle.player_units.is_empty():
		battle.current_acting_unit=battle.player_units[0]
		battle.battle_state=Battle.BattleState.PLAYER_UNIT_TURN
	battle._resolve_battlefield_change()

func data_tests() -> void:
	check(["grunt","guardian","assassin","hex_mage","war_caller"].all(func(id): return Catalog.TYPES.has(id)),"Five original definitions retain Grunt alongside four archetypes")
	var expected := {"guardian":[18,2,2],"assassin":[8,8,4],"hex_mage":[10,5,2],"war_caller":[12,4,3]}
	for id: String in expected:
		var data: Resource = Catalog.TYPES[id]
		check([data.max_hp,data.speed,data.move_range]==expected[id],"Archetype attributes "+id)
		check(data.abilities.size()>=2 and not data.intent_priority.is_empty(),"Data-defined abilities and priority "+id)
		for ability: Resource in data.abilities:
			check(ability.cost==1 and not ability.ability_name.is_empty() and not ability.effects.is_empty(),"Action cost, name and common effects "+ability.ability_id)
	await expanded_fixture()
	check(battle.enemy_units.map(func(e): return e.enemy_data.enemy_id)==["guardian","assassin","hex_mage","war_caller"],"Default normal F6 entry displays four archetypes")
	battle.free()
	battle=BattleScene.instantiate()
	var map: Resource = Expanded.duplicate(true)
	battle.encounter_data=null
	map.enemy_type={"EnemyA":"hex_mage","EnemyB":"war_caller","EnemyC":"guardian","EnemyD":"assassin"}
	battle.get_node("HexGrid").battlefield_data=map
	battle.debug_events=false
	battle.enemy_turn_delay=0.01
	battle.debug_fixed_seed=64
	root.add_child(battle)
	check(battle.enemy_units.map(func(e): return e.enemy_data.enemy_id)==["hex_mage","war_caller","guardian","assassin"],"Normal scene map enemy_type can override all four scene defaults")
	await fixture()
	var old_guard := Status.new()
	old_guard.apply("guard")
	for i in range(3): old_guard.begin_turn(); old_guard.end_turn()
	check(old_guard.has("guard"),"Legacy player Guard duration remains damage-consumed only")
	var text := "守护者坦克暗影刺客咒术法师战争号令者护卫同伴盾击背刺暗影步虚弱咒束缚咒激怒战歌援护治疗狂怒"
	check(Array(text.split("")).all(func(c): return battle.heading.get_theme_font("font").has_char(c.unicode_at(0))),"All Stage 9 Chinese labels have glyphs")

func guardian_tests() -> void:
	await fixture([0,1,2,3,4],[Vector2i(2,2),Vector2i(0,6)],[Vector2i(3,2),Vector2i(4,2),Vector2i(8,6)])
	var actor := configure_enemy(0,"guardian")
	check(actor.intent.type==Intent.Type.DEFEND and actor.intent.ability.ability_id=="guard_ally" and actor.intent.target_unit==enemies[1],"Guardian prioritizes nearby ally over adjacent dog")
	var locked: RefCounted = actor.intent.snapshot()
	check(locked.ability!=actor.intent.ability and locked.preview_effect==actor.intent.preview_effect,"Ability snapshot copies data and preview")
	execute_plan(actor,locked)
	check(enemies[1].statuses.has("guard") and actor.ability_cooldowns.guard_ally==2,"Guard executes once and starts cooldown")
	check(diagnostics.enemy_abilities.get("护卫同伴",0)==1,"Enemy ability diagnostics record actual execution")
	await capture("01-guardian-guard")
	enemies[1].statuses.begin_turn(); enemies[1].statuses.end_turn()
	check(not enemies[1].statuses.has("guard"),"Enemy Guard expires at protected ally next own end")
	battle.current_acting_unit=actor
	actor.begin_ability_turn()
	check(actor.ability_cooldowns.guard_ally==1 and not battle.enemy_actions.is_ready(actor,locked.ability),"Cooldown skips intervening own turn")
	actor.begin_ability_turn()
	check(actor.ability_cooldowns.guard_ally==0 and battle.enemy_actions.is_ready(actor,locked.ability),"Cooldown ready after second own start")
	await fixture([0,1,2,3,4],[Vector2i(2,2),Vector2i(0,6)],[Vector2i(3,2),Vector2i(8,0),Vector2i(8,6)])
	actor=configure_enemy(0,"guardian")
	check(actor.intent.ability.ability_id=="shield_bash" and actor.intent.damage==3,"Unprotected front line chooses Shield Bash")
	execute_plan(actor,actor.intent.snapshot())
	check(dogs[0].hp==9 and dogs[0].statuses.has("weak"),"Shield Bash uses damage then Weak effects")
	dogs[0].statuses.begin_turn(); dogs[0].statuses.end_turn()
	check(not dogs[0].statuses.has("weak"),"Bash Weak lasts one target own turn")
	dogs[0].hp=2
	battle.refresh_enemy_intents()
	execute_plan(actor,actor.intent.snapshot())
	check(not dogs[0].is_alive() and not dogs[0].statuses.has("weak") and not battle.grid.is_occupied(Vector2i(2,2)),"Lethal Bash releases occupancy and stops later status effect")
	await fixture([0,1,2,3,4],[Vector2i(0,0),Vector2i(0,6)],[Vector2i(3,2),Vector2i(4,2),Vector2i(8,6)])
	actor=configure_enemy(0,"guardian")
	locked=actor.intent.snapshot()
	enemies[1].take_damage(8)
	execute_plan(actor,locked)
	check(battle.last_action.contains("失败") and not actor.ability_cooldowns.has("guard_ally"),"Dead locked ally causes failure without retargeting or cooldown")
	stage9_observations.guardian={"guard":true,"bash_damage":3,"cooldown":2,"dead_target_fails":true}

func assassin_tests() -> void:
	await fixture([0,1,2,3,4],[Vector2i(2,2),Vector2i(2,3)],[Vector2i(3,2),Vector2i(8,0),Vector2i(8,6)])
	var actor := configure_enemy(0,"assassin")
	dogs[0].hp=6
	battle.refresh_enemy_intents()
	check(actor.intent.target_unit==dogs[0] and actor.intent.ability.ability_id=="basic_strike","Exactly 50 percent HP uses fallback attack")
	execute_plan(actor,actor.intent.snapshot())
	check(dogs[0].hp==4,"Fallback uses retained Grunt damage two")
	dogs[0].hp=5
	dogs[0].statuses.apply("guard")
	battle.refresh_enemy_intents()
	check(actor.intent.ability.ability_id=="backstab" and actor.intent.damage==4,"Backstab below half previews six minus Guard")
	var locked: RefCounted=actor.intent.snapshot()
	execute_plan(actor,locked)
	check(dogs[0].hp==1 and not dogs[0].statuses.has("guard"),"Backstab common damage resolver consumes Guard")
	await capture("02-assassin-backstab")
	dogs[0].hp=10
	execute_plan(actor,locked)
	check(dogs[0].hp==10 and battle.last_action.contains("未低于一半"),"Locked Backstab revalidates healing threshold without fallback")
	await fixture([0,1,2,3,4],[Vector2i(7,2),Vector2i(0,6)],[Vector2i(1,2),Vector2i(2,2),Vector2i(3,2)])
	actor=configure_enemy(0,"assassin")
	dogs[0].hp=5
	for hex: Vector2i in battle.grid.cells:
		if hex.y!=2 and hex!=dogs[1].hex_coordinate: battle.grid.set_walkable(hex,false)
	battle.refresh_enemy_intents()
	check(actor.intent.type==Intent.Type.CHASE and actor.intent.target_hex==Vector2i(4,2),"Shadow Step crosses two occupied intermediate cells")
	check(not battle.grid.get_reachable_costs(actor.hex_coordinate,3).has(Vector2i(4,2)),"Normal BFS still cannot cross units")
	check(not battle.grid.get_reachable_costs(actor.hex_coordinate,3,[],true).has(Vector2i(3,2)),"Shadow BFS never returns occupied endpoints")
	locked=actor.intent.snapshot()
	spike(Vector2i(4,2))
	execute_plan(actor,locked)
	check(actor.hex_coordinate==Vector2i(4,2) and actor.hp==6 and not battle.grid.is_occupied(Vector2i(1,2)),"Shadow Step updates occupancy and resolves spike landing")
	await capture("03-shadow-step")
	check(actor.ability_cooldowns.shadow_step==2,"Shadow Step cooldown recorded")
	battle._move_actor(actor,Vector2i(1,2))
	actor.ability_cooldowns.clear()
	battle._move_actor(dogs[0],Vector2i(4,2))
	execute_plan(actor,locked)
	check(actor.hex_coordinate==Vector2i(1,2) and battle.last_action.contains("失败"),"Occupied locked destination fails without redirect")
	battle._move_actor(dogs[0],Vector2i(7,2))
	battle._move_actor(enemies[1],Vector2i(0,2))
	battle.grid.set_walkable(Vector2i(2,2),false)
	check(not battle.grid.get_reachable_costs(actor.hex_coordinate,3,[],true).has(Vector2i(4,2)),"Shadow Step cannot cross Wall")
	battle.grid.set_walkable(Vector2i(2,2),true)
	var box := crate(Vector2i(2,2))
	check(not battle.grid.get_reachable_costs(actor.hex_coordinate,3,[],true).has(Vector2i(4,2)),"Shadow Step cannot cross Crate")
	box.take_damage(4)
	actor.statuses.apply("rooted")
	execute_plan(actor,locked)
	check(actor.hex_coordinate==Vector2i(1,2),"Rooted blocks Shadow Step")
	actor.statuses.remove("rooted")
	actor.hp=2
	execute_plan(actor,locked)
	check(not actor.is_alive() and not battle.grid.is_occupied(Vector2i(4,2)) and actor.ability_cooldowns.is_empty(),"Fatal Shadow landing releases occupancy and clears cooldown")
	stage9_observations.assassin={"backstab":6,"fallback":2,"shadow_steps":3,"units_passable":true,"walls_crates_block":true}

func mage_tests() -> void:
	await fixture([0,1,2,3,4],[Vector2i(2,2),Vector2i(2,3)],[Vector2i(5,2),Vector2i(8,0),Vector2i(8,6)])
	var actor := configure_enemy(0,"hex_mage")
	check(actor.intent.target_unit==dogs[0],"Equal AP Mage target uses stable player order")
	battle.handle_hex_click(dogs[0].hex_coordinate)
	battle.handle_hex_click(Vector2i(3,2))
	check(dogs[0].ap==2 and actor.intent.target_unit==dogs[1],"Actual player movement/AP spending immediately refreshes Mage priority")
	dogs[0].ap=1
	battle.refresh_enemy_intents()
	check(actor.intent.type==Intent.Type.DEBUFF and actor.intent.target_unit==dogs[1] and actor.intent.ability.ability_id=="root_curse","Mage targets highest AP with Root Curse")
	execute_plan(actor,actor.intent.snapshot())
	check(dogs[1].statuses.has("rooted") and dogs[1].hp==8,"Root applies without direct damage")
	check(not battle.effects.can_move(dogs[1],Vector2i(2,4),3) and not battle.effects.can_force(actor,dogs[1],1),"Enemy Root blocks movement and push/pull")
	battle.refresh_enemy_intents()
	check(actor.intent.target_unit==dogs[1] and actor.intent.ability.ability_id=="hex","Mage follows with Weak on same high AP target")
	execute_plan(actor,actor.intent.snapshot())
	check(dogs[1].statuses.has("weak") and dogs[1].statuses.description().contains("2 次"),"Hex applies two-target-turn Weak with correct description")
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(dogs[1].hex_coordinate)))
	check(battle.preview_label.text.contains("虚弱") and battle.preview_label.text.contains("定身"),"Hover shows both applied debuffs")
	await capture("04-mage-debuffs")
	dogs[1].statuses.begin_turn(); dogs[1].statuses.end_turn()
	check(dogs[1].statuses.has("weak") and not dogs[1].statuses.has("rooted"),"First own end expires Root but retains Hex")
	dogs[1].statuses.begin_turn(); dogs[1].statuses.end_turn()
	check(not dogs[1].statuses.has("weak"),"Second own end expires Hex")
	actor.ability_cooldowns.clear()
	battle.refresh_enemy_intents()
	var locked: RefCounted=actor.intent.snapshot()
	battle.grid.set_terrain(Vector2i(4,2),"wall")
	execute_plan(actor,locked)
	check(battle.last_action.contains("阻挡") and not dogs[1].statuses.has("rooted"),"Locked curse fails when LOS becomes blocked")
	battle.refresh_enemy_intents()
	check(actor.intent.is_movement(),"Blocked Mage has movement intent to adjust distance")
	await fixture([0,1,2,3,4],[Vector2i(2,2),Vector2i(0,6)],[Vector2i(3,2),Vector2i(8,0),Vector2i(8,6)])
	actor=configure_enemy(0,"hex_mage")
	for dog in dogs: dog.statuses.apply("weak"); dog.statuses.apply("rooted")
	battle.refresh_enemy_intents()
	check(actor.intent.is_movement() and battle.grid.hex_distance(actor.intent.target_hex,dogs[0].hex_coordinate)>1,"Mage moves away when close and no useful debuff")
	stage9_observations.hex_mage={"target_priority":"AP","weak_turns":2,"root_turns":1,"los":true}

func caller_tests() -> void:
	await fixture([0,1,2,3,4],[Vector2i(2,2),Vector2i(0,6)],[Vector2i(3,2),Vector2i(4,2),Vector2i(5,2)])
	var actor := configure_enemy(0,"war_caller")
	configure_enemy(1,"assassin")
	configure_enemy(2,"guardian")
	battle.refresh_enemy_intents()
	check(actor.intent.type==Intent.Type.BUFF and actor.intent.target_unit==enemies[1] and actor.intent.ability.ability_id=="rage_chant","Caller buffs highest-damage ally")
	execute_plan(actor,actor.intent.snapshot())
	check(enemies[1].statuses.has("enraged") and Resolver.damage_preview(enemies[1],dogs[0],2).final==3,"Enraged adds one to direct preview")
	check(Resolver.damage_preview(enemies[1],dogs[0],2,Resolver.DamageKind.ENVIRONMENTAL).final==2,"Enraged does not affect environmental damage")
	resolve(enemies[1],dogs[0],[Effect.make(Effect.Type.DAMAGE,2)])
	check(dogs[0].hp==9 and diagnostics.status_triggers.enraged==1,"Enraged actual damage matches preview and diagnostics")
	battle.grid.set_terrain(dogs[0].hex_coordinate,"cover")
	enemies[1].statuses.apply("weak")
	dogs[0].statuses.apply("guard")
	check(Resolver.damage_preview(enemies[1],dogs[0],2).final==0,"Enraged composes with Weak, ranged Cover and Guard")
	resolve(enemies[1],dogs[0],[Effect.make(Effect.Type.DAMAGE,2)])
	check(dogs[0].hp==9 and not dogs[0].statuses.has("guard"),"Combined zero direct damage still consumes Guard")
	enemies[1].statuses.begin_turn(); enemies[1].statuses.end_turn()
	check(enemies[1].statuses.has("enraged"),"Enraged remains after first recipient turn")
	enemies[1].statuses.begin_turn(); enemies[1].statuses.end_turn()
	check(not enemies[1].statuses.has("enraged"),"Enraged expires after second recipient turn")
	enemies[1].hp=3
	battle.refresh_enemy_intents()
	check(actor.intent.ability.ability_id=="reinforce" and actor.intent.preview_effect.healing==3,"Caller uses heal while chant on cooldown")
	execute_plan(actor,actor.intent.snapshot())
	check(enemies[1].hp==6,"Reinforce heals through common resolver")
	await capture("05-caller-heal")
	enemies[1].hp=7
	battle.refresh_enemy_intents()
	execute_plan(actor,actor.intent.snapshot())
	check(enemies[1].hp==8,"Reinforce clamps to max HP")
	dogs[0].statuses.apply("enraged","test",2)
	check(Resolver.damage_preview(dogs[0],enemies[1],4).final==5,"Enraged is generic and also works on a player recipient")
	enemies[1].statuses.apply("enraged","test",2)
	battle._move_actor(enemies[2],Vector2i(6,2))
	resolve(dogs[0],enemies[1],[Effect.make(Effect.Type.PUSH)])
	check(enemies[1].hex_coordinate==Vector2i(5,2) and enemies[1].statuses.has("enraged"),"Push moves archetype without stripping Enraged")
	resolve(dogs[0],enemies[1],[Effect.make(Effect.Type.PULL)])
	check(enemies[1].hex_coordinate==Vector2i(4,2),"Pull returns archetype using existing resolver")
	enemies[1].take_damage(8)
	check(enemies[1].statuses.entries.is_empty() and not battle.grid.is_occupied(Vector2i(4,2)),"Death clears Enraged and occupancy")
	stage9_observations.war_caller={"enraged_bonus":1,"duration":2,"heal":3,"generic_status":true}

func archetype_effect_tests() -> void:
	await fixture([0,1,2,3,4],[Vector2i(2,2),Vector2i(0,6)],[Vector2i(3,2),Vector2i(2,3),Vector2i(1,3)])
	configure_enemy(0,"guardian")
	configure_enemy(1,"assassin")
	configure_enemy(2,"hex_mage")
	battle.debug_skills.assign([Slam])
	battle.select_skill(Slam)
	check(battle.play_selected_skill(dogs[0].hex_coordinate) and enemies.map(func(e): return e.hp)==[16,6,8],"Existing AoE deals two damage to each different archetype")
	for enemy in enemies: enemy.hp=2
	dogs[0].ap=3
	battle.select_skill(Slam)
	battle.play_selected_skill(dogs[0].hex_coordinate)
	check(battle.battle_state==Battle.BattleState.BATTLE_WON and occupied_hexes().size()==2,"Lethal AoE handles mixed-archetype deaths and Victory")

func lab_tests() -> void:
	if is_instance_valid(battle): battle.free()
	sandbox=SandboxScene.instantiate()
	root.add_child(sandbox)
	sandbox.select_scenario(9)
	battle=sandbox.battle
	battle.enemy_turn_delay=0.02
	await process_frame
	check(sandbox.last_error.is_empty() and battle.enemy_units.size()==4 and battle.player_units.size()==2 and battle.grid.cells.size()==117,"Scenario 10 has four archetypes and two dogs on Expanded")
	check(sandbox.battlefield_selector.visible and sandbox.map_hint.visible and sandbox.battlefield_selector.is_item_disabled(0),"Lab offers rectangular deployment while retaining Legacy Compact restriction")
	check(battle.enemy_units.all(func(e): return e.is_archetype()),"All lab enemies use EnemyData")
	check(battle.intent_label.text.contains("坦克") and battle.intent_label.text.contains("刺客") and battle.intent_label.text.contains("减益法师") and battle.intent_label.text.contains("增益法师"),"UI identifies all four roles")
	await capture("06-archetype-lab")
	var baseline: int=Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	for i in range(10):
		var old := battle
		old.enemy_units[0].ability_cooldowns.guard_ally=2
		old.enemy_units[1].statuses.apply("enraged","test",2)
		sandbox.restart_scenario()
		battle=sandbox.battle
		battle.enemy_turn_delay=0.01
		await process_frame
		check(not is_instance_valid(old) and occupied_hexes().size()==6 and battle.enemy_units.all(func(e): return e.ability_cooldowns.is_empty() and e.statuses.entries.is_empty()),"Lab restart %d clears cooldown/status/occupancy" % (i+1))
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))==baseline,"Ten lab restarts have no orphan growth")
	var deadline := Time.get_ticks_msec()+10000
	while battle.round_number<5 and battle.battle_state not in [Battle.BattleState.BATTLE_WON,Battle.BattleState.BATTLE_LOST] and Time.get_ticks_msec()<deadline:
		if battle._can_player_act(): battle._on_end_turn_pressed()
		await create_timer(0.02).timeout
	check(battle.round_number>=5 or battle.battle_state==Battle.BattleState.BATTLE_LOST,"Live initiative loop advances without stalled enemy actions")
	var used: Dictionary=sandbox.diagnostics.enemy_abilities
	check(used.get("暗影步",0)>0 or used.get("普通攻击",0)>0,"Live loop Assassin acts")
	check(used.get("护卫同伴",0)>0,"Live loop Guardian protects")
	check(used.get("激怒战歌",0)>0,"Live loop Caller buffs")
	check(used.get("虚弱咒",0)>0 or used.get("束缚咒",0)>0,"Live loop Mage debuffs")
	check(sandbox.diagnostics.event_log_text().contains("激怒战歌 →") and sandbox.diagnostics.event_log_text().contains("护卫同伴 →"),"Intent event log uses actual ability names rather than attack zero")
	stage9_observations.lab={"restarts":10,"orphan_delta":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))-baseline,"abilities":used.duplicate(),"round":battle.round_number}
	sandbox.show_summary()
	await capture("07-lab-diagnostics")
	sandbox.summary_dialog.hide()
	sandbox.restart_scenario()
	battle=sandbox.battle
	battle._action_in_progress=true
	for actor in battle.enemy_units.duplicate(): actor.take_damage(actor.hp)
	battle._action_in_progress=false
	battle._resolve_battlefield_change()
	check(battle.battle_state==Battle.BattleState.BATTLE_WON and occupied_hexes().size()==2,"Four archetype deaths end in Victory and release all enemy occupancy")
	sandbox.restart_scenario()
	battle=sandbox.battle
	battle._action_in_progress=true
	for dog in battle.player_units.duplicate(): dog.take_damage(dog.hp)
	battle._action_in_progress=false
	battle._resolve_battlefield_change()
	check(battle.battle_state==Battle.BattleState.BATTLE_LOST and battle.end_turn_button.disabled,"Lab Defeat disables player input")

extends SceneTree
const Catalog=preload("res://battlefield_lab/catalog.gd")
const Screen=preload("res://scenes/battlefield_lab_v2.tscn")
const Factory=preload("res://battlefield_lab/battle_factory.gd")
const Cards=preload("res://cards/card_catalog.gd")
const Card=preload("res://cards/card_instance.gd")
const Skills=preload("res://skills/skill_catalog.gd")
var output:String=""
var rows:Array=[]
var failures:Array=[]
var captures:Array=[]
var timings:Array=[]
var memory:Array=[]
var screen:Control
func _initialize()->void:
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):output=arg.trim_prefix("--report=")
	if not output.replace("\\","/").contains("/reports/battlefield_lab_v2/"):quit(2);return
	Engine.max_fps=120
	_run.call_deferred()
func check(value:bool,label:String)->void:
	rows.append({"passed":value,"check":label})
	if not value:failures.append(label);print("FAILED: "+label)
func frames(count:int=3)->void:
	for i:int in count:await process_frame
func shot(id:String,kind:String)->void:
	if DisplayServer.get_name()=="headless":return
	await frames(3);await RenderingServer.frame_post_draw
	var name:String=id+"-"+kind+".png"
	check(root.get_texture().get_image().save_png(output.get_base_dir().path_join(name))==OK,id+" screenshot "+kind)
	captures.append({"id":id,"kind":kind,"file":name,"size":root.size})
func sample(id:String,scope:String)->void:
	memory.append({"id":id,"scope":scope,"nodes":Performance.get_monitor(Performance.OBJECT_NODE_COUNT),"objects":Performance.get_monitor(Performance.OBJECT_COUNT),"resources":Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),"orphans":Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),"static_memory":Performance.get_monitor(Performance.MEMORY_STATIC)})
func _run()->void:
	root.size=Vector2i(1280,800)
	load("res://data/balance/balance_data_service.gd").prepare_runtime()
	screen=Screen.instantiate();root.add_child(screen);await frames()
	check(screen.find_child("LabHeader",true,false).size.y<80,"Lab header remains a compact horizontal row")
	check(root.get_visible_rect().grow(1).encloses(screen.preview.get_global_rect()),"Full preview remains inside viewport")
	check(Catalog.MAPS.size()==20,"Exactly twenty independent Lab definitions")
	seed(117);var expected:int=randi();seed(117)
	for i:int in Catalog.MAPS.size():
		var definition:Resource=Catalog.MAPS[i];var id:String=definition.battlefield.battlefield_id
		check(definition.validate().is_empty(),id+" resource, coordinate and five preset contracts: "+definition.validate())
		var started:int=Time.get_ticks_usec();screen.select_map(i);await frames()
		timings.append({"id":id,"scope":"switch_with_frames","usec":Time.get_ticks_usec()-started})
		var controller:RefCounted=screen.controller
		controller.reset();await shot(id,"map")
		screen.step_round();check(controller.state.phase==controller.State.Phase.WARNING,id+" initial full-round warning")
		await shot(id,"warning")
		var first_warning:Array=controller.state.warning_cells.duplicate()
		check(controller.state.resolutions==0,id+" warning never deals hidden damage")
		screen.auto_running=false;await frames();check(controller.state.resolutions==0,id+" pause keeps phase unchanged")
		screen.step_round();check(controller.state.phase==controller.State.Phase.ACTIVE,id+" warning resolves on following round")
		await shot(id,"active")
		var resolved:int=controller.state.resolutions
		controller.advance(controller.state.round_number);check(controller.state.resolutions==resolved,id+" duplicate round cannot resolve twice")
		screen.step_round();check(controller.state.phase==(controller.State.Phase.ACTIVE if definition.mechanism.visual_kind in ["clock","lighthouse"] else controller.State.Phase.COOLDOWN),id+" cycle advances with continuous scan or cooldown")
		controller.reset()
		for round_value:int in range(1,definition.mechanism.phases.size()*30+3):
			started=Time.get_ticks_usec();controller.advance(round_value)
			timings.append({"id":id,"scope":"mechanism_round","usec":Time.get_ticks_usec()-started})
		check(controller.state.resolutions>=definition.mechanism.phases.size()*10,id+" ten complete mechanism sequences")
		check(controller.state.events.size()<=64,id+" event history bounded")
		for repeat:int in 3:
			controller.reset();controller.advance(1);check(controller.state.resolutions==0 and controller.state.cycle==0,id+" clean restart "+str(repeat))
		controller.set_enabled(false);controller.advance(100);check(controller.state.resolutions==0,id+" disabled mechanism inert")
		controller.set_enabled(true);controller.advance(1);check(controller.state.phase==controller.State.Phase.WARNING,id+" restored mechanism warns first")
		await effect_case(id)
		for name:String in definition.presets:check(Factory.validate_placement(definition,definition.presets[name]).is_empty(),id+" valid preset "+name)
		var before:int=screen.placements.size();var free:Vector2i=Vector2i(-999,-999)
		for hex:Vector2i in screen.preview.grid.cells:
			if screen.preview.grid.is_blocked(hex) or definition.battlefield.default_spawns.values().has(hex) or screen.placements.any(func(v:Dictionary)->bool:return v.hex==hex):continue
			free=hex;break
		screen.edit_mode=0;screen.edit_hex(free);check(screen.placements.size()==before+1,id+" manual add actual Enemy ID")
		screen.edit_hex(free);check(screen.placements.size()==before+1,id+" occupied placement rejected")
		screen.edit_mode=2;screen.edit_hex(free);check(screen.placements.size()==before,id+" manual delete")
		screen.apply_preset("默认")
		await battle_case(id)
		sample(id,"after_test")
	check(randi()==expected,"Lab does not consume global RNG")
	screen.shutdown();screen.free();await frames()
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))==0,"Lab exits without orphan nodes")
	var f:=FileAccess.open(output,FileAccess.WRITE)
	f.store_string(JSON.stringify({"passed":failures.is_empty(),"checks":rows.size(),"failures":failures,"results":rows,"captures":captures,"timings":timings,"memory":memory,"maps":20,"battle_count":20,"cycles_per_map":10,"restarts_per_map":3,"mode":DisplayServer.get_name()},"\t"));f.close()
	quit(0 if failures.is_empty() else 1)
func effect_case(id:String)->void:
	var runtime:RefCounted=screen.controller;runtime.reset();runtime.advance(1)
	if runtime.definition.effect_type=="tide":
		for n:int in range(2,5):runtime.advance(n)
	var affected:Array=runtime.state.warning_cells
	check(not affected.is_empty(),id+" effect has actual cells")
	if affected.is_empty():return
	var actor:Node=Factory.Player.new();actor.name="EffectDog";actor.build_slot_id="EffectDog";actor.character_data=Factory.Normal.get_character("DOG_A")
	actor.hex_coordinate=affected[0];screen.preview.grid.add_child(actor);actor.position=screen.preview.grid.hex_to_pixel(actor.hex_coordinate);screen.preview.grid.set_occupied(actor.hex_coordinate,true)
	var enemy:Node=Factory.Enemy.new();enemy.name="EffectEnemy";enemy.enemy_data=Factory.Enemies.TYPES.guardian
	enemy.hex_coordinate=affected[mini(1,affected.size()-1)]
	if enemy.hex_coordinate==actor.hex_coordinate:
		for hex:Vector2i in screen.preview.grid.cells:
			if hex!=actor.hex_coordinate and not screen.preview.grid.is_blocked(hex):enemy.hex_coordinate=hex;break
	screen.preview.grid.add_child(enemy);enemy.position=screen.preview.grid.hex_to_pixel(enemy.hex_coordinate);screen.preview.grid.set_occupied(enemy.hex_coordinate,true)
	var hp:int=actor.hp;var origin:Vector2i=actor.hex_coordinate
	runtime.trigger()
	match runtime.definition.effect_type:
		"damage","spikes","tide":check(actor.hp<hp,id+" actual environment damage affects player")
		"weak","disrupted":check(actor.statuses.has(runtime.definition.effect_type),id+" actual existing status applied")
		"close","obstacle":check(screen.preview.grid.cells[origin].walkable and runtime.state.pending_cells.has(origin),id+" occupied closing cell safely deferred")
		"push","gravity":check(actor.hex_coordinate!=origin or runtime.state.events.any(func(e:Dictionary)->bool:return e.kind=="MOVE_BLOCKED"),id+" safe forced movement or explicit collision")
	if affected.size()>1 and runtime.definition.effect_type in ["damage","spikes","tide","weak","disrupted"]:
		check(enemy.hp<enemy.max_hp or enemy.statuses.has(runtime.definition.effect_type),id+" same effect reaches enemy")
	check(actor.hex_coordinate!=enemy.hex_coordinate,id+" no overlap after environment action")
	screen.preview.grid.set_occupied(actor.hex_coordinate,false);screen.preview.grid.set_occupied(enemy.hex_coordinate,false);actor.free();enemy.free()
	runtime.reset();runtime.advance(1)
func battle_case(id:String)->void:
	var started:int=Time.get_ticks_usec();screen.start_test();await frames()
	var battle:Node=screen.battle
	check(is_instance_valid(battle),id+" actual Battle instantiated")
	if not is_instance_valid(battle):return
	battle.animations_enabled=false;battle.animation_settings.skip_animations=true;battle.enemy_turn_delay=.001
	for frame:int in 1000:
		await process_frame
		if battle.battle_state==battle.BattleState.PLAYER_UNIT_TURN and not battle.presentation_busy():break
	check(not battle.run_mode and battle.has_meta("battlefield_lab_v2"),id+" explicit isolated non-Run battle")
	check(battle.initiative_queue.size()==battle.player_units.size()+battle.enemy_units.size(),id+" real initiative queue")
	var runtime:RefCounted=battle.get_meta("lab_mechanism")
	check(runtime.state.round_number==battle.round_number and runtime.state.phase==runtime.State.Phase.WARNING,id+" mechanism follows real ROUND_START")
	await shot(id,"battle")
	var actor:Node=battle.current_acting_unit
	if actor!=null and battle.player_units.has(actor):
		battle.handle_hex_click(actor.hex_coordinate)
		var moves:Array=battle.grid.get_movement_range(actor.hex_coordinate,actor.effective_move_range())
		check(not moves.is_empty(),id+" actual BFS movement available")
		if not moves.is_empty():
			var ap:int=actor.ap;battle.handle_hex_click(moves[0]);check(actor.hex_coordinate==moves[0] and actor.ap==ap-1,id+" actual movement/AP")
		await frames(4)
		var adjacent:Array=battle.grid.get_hex_neighbors(actor.hex_coordinate).filter(func(h:Vector2i)->bool:return not battle.grid.is_blocked(h))
		if not adjacent.is_empty() and not battle.enemy_units.is_empty():
			var enemy:Node=battle.enemy_units[0];battle._move_actor(enemy,adjacent[0]);await frames()
			actor.ap=3;battle.handle_hex_click(actor.hex_coordinate);var hp:int=enemy.hp;battle.handle_hex_click(enemy.hex_coordinate)
			check(enemy.hp<hp,id+" real basic attack")
			await frames(4)
			if enemy.is_alive():
				actor.ap=3;var card:=Card.new(900000,Cards.get_card("strike"));battle.deck._all_cards.append(card);battle.deck.hand.append(card);battle.deck.total_cards+=1;battle.selected_card=card
				check(battle.play_selected_card(enemy.hex_coordinate),id+" real card command");await frames(4)
			if enemy.is_alive():
				actor.ap=3;battle.selected_skill=Skills.get_skill("heavy_blow")
				check(battle.play_selected_skill(enemy.hex_coordinate),id+" real active skill");await frames(4)
		var initial_round:int=battle.round_number
		for frame:int in 1500:
			await process_frame
			if battle.round_number>initial_round:break
			if battle.battle_state==battle.BattleState.PLAYER_UNIT_TURN and not battle.presentation_busy() and not battle._action_in_progress:battle._on_end_turn_pressed()
		check(runtime.state.round_number==battle.round_number and runtime.state.resolutions>=1,id+" actual following round resolves environment once")
		battle.debug_tools_enabled=true;battle.debug_clear_battle();await frames(8)
		check(battle.battle_state==battle.BattleState.BATTLE_WON,id+" real victory and cleanup")
	screen.stop_test();await frames()
	timings.append({"id":id,"scope":"battle_test_with_frames","usec":Time.get_ticks_usec()-started})

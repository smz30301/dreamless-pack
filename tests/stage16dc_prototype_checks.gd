extends SceneTree
const Scene=preload("res://scenes/prototype_battlefield_lab.tscn")
const Catalog=preload("res://battlefield_lab/prototypes/catalog.gd")
const Player=preload("res://scripts/test_unit.gd")
const Normal=preload("res://characters/normal_character_catalog.gd")
var output:String=""
var results:Array=[]
var failures:Array=[]
var captures:Array=[]
var timings:Array=[]
var memory:Array=[]
var screen:Control
func _initialize()->void:
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):output=arg.trim_prefix("--report=")
	if not output.replace("\\","/").contains("/reports/stage16d_c/"):quit(2);return
	Engine.max_fps=120;_run.call_deferred()
func check(value:bool,label:String)->void:
	results.append({"passed":value,"check":label})
	if not value:failures.append(label);print("FAILED: "+label)
func frames(count:int=3)->void:
	for i:int in count:await process_frame
func shot(id:String,kind:String)->void:
	if DisplayServer.get_name()=="headless":return
	await frames(5);await RenderingServer.frame_post_draw
	var file:String=id+"-"+kind+".png"
	check(root.get_texture().get_image().save_png(output.get_base_dir().path_join(file))==OK,id+" screenshot "+kind)
	captures.append({"id":id,"kind":kind,"file":file,"size":root.size})
func sample(id:String)->void:
	memory.append({"id":id,"nodes":Performance.get_monitor(Performance.OBJECT_NODE_COUNT),"objects":Performance.get_monitor(Performance.OBJECT_COUNT),"resources":Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),"orphans":Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),"static_memory":Performance.get_monitor(Performance.MEMORY_STATIC)})
func _run()->void:
	root.size=Vector2i(1440,900);screen=Scene.instantiate();root.add_child(screen);await frames()
	check(Catalog.MAPS.size()==3 and screen.map_definitions().size()==20,"Three original samples plus seventeen adopted expansion maps")
	seed(987);var expected:int=randi();seed(987)
	for i:int in 3:
		screen.select_map(i);await frames();var data:Resource=screen.definition;var id:String=data.battlefield.battlefield_id
		check(data.validate().is_empty(),id+" resource contract")
		await shot(id,"preview")
		var routes:Array=[]
		for index:int in data.networks.size():
			screen.preview.grid.set_network(data.networks[index])
			var costs:Dictionary=screen.preview.grid.navigation_costs(data.goal_cells[0])
			var distance:int=int(costs.get(data.battlefield.default_spawns.DogA,9999));routes.append(distance)
			check(distance<9999,id+" permanent fallback reaches goal in network "+str(index))
			await shot(id,"network-"+str(index))
		check(routes.max()!=routes.min(),id+" structural change alters actual shortest route "+str(routes))
		screen.preview.grid.set_network(data.networks[0]);screen.controller.reset();screen.controller.advance(1)
		for round_value:int in range(2,42):
			var started:int=Time.get_ticks_usec();screen.controller.advance(round_value);timings.append({"id":id,"scope":"mechanism_round","usec":Time.get_ticks_usec()-started})
		check(screen.controller.state.resolutions>=10,id+" ten or more actual connection commits")
		screen.controller.reset();screen.controller.advance(1);var round_before:int=screen.controller.state.round_number
		screen.auto_running=false;await frames();check(screen.controller.state.round_number==round_before,id+" demonstration pause")
		if data.objective_kind=="mine":await lift_case(data)
		screen.preview.grid.view_preset=2;screen.preview.grid.active_floor=-1;screen.preview.grid.update_projection();screen.preview.fit_board();await shot(id,"layers")
		screen.preview.grid.view_preset=1;screen.preview.grid.update_projection();screen.preview.fit_board()
		for preset:String in data.presets:
			screen.apply_preset(preset);check(screen.placements==data.presets[preset],id+" themed preset "+preset)
		screen.apply_preset("默认");await objective_case(id)
		for repeat:int in 3:
			screen.select_map(i);await frames();check(screen.controller.state.resolutions==0,id+" clean reentry "+str(repeat))
		sample(id)
	check(randi()==expected,"Prototype operations leave global RNG unchanged")
	screen.shutdown();screen.free();await frames()
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))==0,"Prototype exit leaves zero orphan nodes")
	var f:=FileAccess.open(output,FileAccess.WRITE)
	f.store_string(JSON.stringify({"passed":failures.is_empty(),"checks":results.size(),"results":results,"failures":failures,"captures":captures,"timings":timings,"memory":memory},"\t"));f.close();quit(0 if failures.is_empty() else 1)
func lift_case(data:Resource)->void:
	var grid:Node=screen.preview.grid;var controller:RefCounted=screen.controller;var pair:Dictionary=data.lift_pairs[0]
	grid.set_network(data.networks[0]);controller.network_index=0
	var actor:=Player.new();actor.name="LiftFixture";actor.build_slot_id="LiftFixture";actor.character_data=Normal.get_character("DOG_A");actor.hex_coordinate=pair.low
	grid.add_child(actor);actor.position=grid.hex_to_pixel(pair.low);grid.set_occupied(pair.low,true)
	actor.statuses.apply("rooted");check(not controller._apply_network(1),"Rooted passenger postpones lift")
	actor.statuses.remove("rooted");grid.cells[pair.high].occupied=true
	check(not controller._apply_network(1),"Occupied destination postpones entire transport")
	grid.cells[pair.high].occupied=false
	check(controller._apply_network(1) and actor.hex_coordinate==pair.high,"Lift carries actual actor to distinct high-floor identity")
	check(not grid.is_occupied(pair.low) and grid.is_occupied(pair.high),"Lift atomically updates both floor occupancies")
	check(controller._apply_network(0) and actor.hex_coordinate==pair.low,"Lift returns passenger without fall penalty")
	grid.set_occupied(pair.low,false);actor.free();controller.reset();controller.advance(1)
func stable(battle:Node)->void:
	for i:int in 1000:
		await process_frame
		if battle.battle_state==battle.BattleState.PLAYER_UNIT_TURN and not battle.presentation_busy() and not battle._action_in_progress:return
	check(false,"Stable actual player turn timeout")
func objective_case(id:String)->void:
	screen.apply_preset("默认");screen.start_test();var battle:Node=screen.battle
	check(is_instance_valid(battle),id+" enters real isolated Battle")
	if not is_instance_valid(battle):return
	battle.animations_enabled=false;battle.animation_settings.skip_animations=true;battle.enemy_turn_delay=.001;await stable(battle)
	check(not battle.run_mode and battle.grid.has_meta("prototype_layered"),id+" Lab-only vertical context")
	check(battle.initiative_queue.size()==battle.player_units.size()+battle.enemy_units.size(),id+" actual initiative queue")
	await shot(id,"battle")
	var runtime:RefCounted=battle.grid.runtime
	var actor:Node=battle.current_acting_unit
	var moves:Array=battle.grid.get_movement_range(actor.hex_coordinate,actor.effective_move_range())
	check(not moves.is_empty(),id+" ordinary no-special-skill movement exists")
	if not moves.is_empty():
		battle.handle_hex_click(actor.hex_coordinate);var ap:int=actor.ap;battle.handle_hex_click(moves[0]);check(actor.hex_coordinate==moves[0] and actor.ap==ap-1,id+" real movement commits correct cell and AP");await stable(battle)
	# Controlled goal fixture keeps enemies alive but away from control, no debug clear.
	var held:Array=[]
	for enemy:Node in battle.enemy_units:
		for key:Vector2i in battle.grid.cells:
			if battle.grid.is_blocked(key) or held.has(key) or battle.grid.layer_of(key)!=0:continue
			if battle.grid.planar_distance(key,screen.definition.controls.values()[0])<5:continue
			battle._move_actor(enemy,key);held.append(key);enemy.statuses.apply("rooted","fixture",10);break
	var control:Vector2i=screen.definition.controls.values()[0]
	if battle.grid.is_occupied(control):
		var occupying:Node=battle.get_player_at(control)
		if occupying!=actor:
			for key:Vector2i in battle.grid.cells:
				if not battle.grid.is_blocked(key):battle._move_actor(occupying,key);break
	battle._move_actor(actor,control);actor.ap=3;await frames()
	var previous:int=actor.ap
	check(runtime.operate(actor) and actor.ap==previous-1,id+" actual control interaction spends one AP")
	check(not runtime.operate(actor) and actor.ap==previous-1,id+" same actor cannot spam control in same round")
	if screen.definition.objective_kind=="clock":
		var second:Node=battle.player_units.filter(func(n:Node)->bool:return n!=actor)[0]
		for key:Vector2i in screen.definition.goal_cells:
			if not battle.grid.is_blocked(key):battle._move_actor(second,key);break
	var won_events:Array=[]
	battle.combat_event.connect(func(e:Dictionary)->void:
		if e.kind=="BATTLE_END":won_events.append(e))
	if screen.definition.objective_kind!="tidal":
		check(not runtime.completed,id+" control capture is not instant hold victory")
		for frame:int in 3000:
			await process_frame
			if runtime.completed:break
			if battle.battle_state==battle.BattleState.PLAYER_UNIT_TURN and not battle.presentation_busy() and not battle._action_in_progress:battle._on_end_turn_pressed()
	check(runtime.completed and battle.battle_state==battle.BattleState.BATTLE_WON,id+" non-annihilation objective actually wins")
	check(not battle.enemy_units.is_empty(),id+" objective wins while enemies still live")
	if screen.definition.objective_kind!="tidal":check(won_events.size()==1,id+" objective ends exactly once without recursion")
	await frames(8);await shot(id,"objective-win")
	screen.stop_test();await frames()

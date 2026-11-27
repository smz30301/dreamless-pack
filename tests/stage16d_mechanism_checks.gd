extends SceneTree

const Catalog=preload("res://battlefields/battlefield_layout_catalog.gd")
const Grid=preload("res://scripts/hex_grid.gd")
const Mechanisms=preload("res://battlefields/battlefield_mechanisms.gd")
const Legal=preload("res://battlefields/battlefield_layout_validator.gd")
const Layout=preload("res://battlefields/battlefield_layout_snapshot.gd")
const Individual=preload("res://tests/normal_individual_run_checks.gd")
const Setup=preload("res://run/battle_setup_data.gd")
const Adapter=preload("res://run/run_battle_adapter.gd")
const Snapshot=preload("res://run/battle_save_snapshot.gd")
const Validator=preload("res://run/battle_save_validator.gd")
const Restore=preload("res://run/battle_restore_adapter.gd")
const Generator=preload("res://battlefields/battlefield_layout_generator.gd")
var output:String=""
var results:Array=[]
var failures:Array=[]
var components:Dictionary={}
func _initialize()->void:
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):output=arg.trim_prefix("--report=")
	if not output.replace("\\","/").contains("/reports/stage16d/"):quit(2);return
	_run.call_deferred()
func check(value:bool,label:String)->void:
	results.append({"passed":value,"check":label})
	if not value:failures.append(label);print("FAILED: "+label)
func _stable(battle:Node)->void:
	for i:int in 1000:
		await process_frame
		if Snapshot.safe_error(battle).is_empty():return
	check(false,"stable checkpoint timeout")
func _run()->void:
	check(load("res://data/balance/balance_data_service.gd").prepare_runtime(),"balance prepared")
	var expansion_count:int=0
	for id:String in Catalog.ids():
		var map:Resource=Catalog.get_layout(id)
		if map.layout_version!=2:continue
		expansion_count+=1
		var grid:Node=Grid.new();grid.battlefield_data=map;root.add_child(grid)
		Mechanisms.begin_round(grid,1)
		var walking:Dictionary={}
		for hex:Vector2i in grid.cells:
			if grid.cells[hex].walkable:walking[hex]=true
		var unvisited:Dictionary=walking.duplicate();var count:int=0
		while not unvisited.is_empty():
			count+=1
			for hex:Vector2i in Legal.distances(unvisited,unvisited.keys()[0]):unvisited.erase(hex)
		components[id]=count
		check((count>1)==not grid.mechanism_links.is_empty(),id+" physical isolation matches portal requirement")
		for item:Dictionary in map.mechanisms:
			if item.kind=="portal":
				check(grid.hex_distance(item.a,item.b)>1,id+" portal crosses physical gap")
				check(grid.get_reachable_costs(item.a,1).get(item.b)==1,id+" portal costs exactly one movement step")
				check(grid.get_shortest_path(item.a,item.b,1)==[item.b],id+" portal BFS reconstructs exact path")
				check(not grid.get_hex_neighbors(item.a).has(item.b),id+" portal does not change attack/force adjacency")
				grid.set_occupied(item.b,true)
				check(not grid.get_reachable_costs(item.a,1).has(item.b),id+" occupied exit rejected")
				grid.set_occupied(item.b,false)
				var blocked:Array[Vector2i]=[item.b]
				check(not grid.get_reachable_costs(item.a,1,blocked).has(item.b),id+" reserved exit rejected")
				grid.set_terrain(item.b,"wall")
				check(not grid.get_reachable_costs(item.a,1).has(item.b),id+" blocked exit rejected")
				grid.set_terrain(item.b,"floor")
				var bad:Resource=map.duplicate(true);bad.mechanisms.append(item.duplicate(true))
				check(not Legal.validate(bad).is_empty(),id+" duplicate portal rejected")
			if item.kind=="gate":
				check(not grid.cells[item.targets[0]].walkable,id+" shortcut initially closed")
				Mechanisms.enter(grid,item.plate)
				check(item.targets.all(func(hex:Vector2i)->bool:return grid.cells[hex].walkable),id+" plate opens every bridge cell")
				var saved:Dictionary=grid.mechanism_state.duplicate(true);Mechanisms.enter(grid,item.plate)
				check(saved==grid.mechanism_state,id+" gate trigger is idempotent")
			if item.kind=="cycle":
				Mechanisms.begin_round(grid,1)
				var first:bool=grid.is_hazard(item.cells[0]);Mechanisms.begin_round(grid,2)
				check(grid.is_hazard(item.cells[0])!=first,id+" spikes change once per round")
				Mechanisms.begin_round(grid,3)
				check(grid.is_hazard(item.cells[0])==first,id+" spikes alternate deterministically")
				check(grid.cells[item.cells[0]].mechanism_hint.contains("下一轮"),id+" next phase is disclosed")
		grid.free();await process_frame
		await _battle(id)
	check(expansion_count==20,"Exactly twenty new layouts")
	await _legacy_v3()
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))==0,"zero orphan nodes")
	var file:=FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":failures.is_empty(),"checks":results.size(),"failures":failures,"results":results,"physical_components":components},"\t"));file.close()
	quit(0 if failures.is_empty() else 1)
func _battle(id:String)->void:
	var state:RefCounted=Individual.make_individual_state(4242)
	var node:RefCounted=state.route_graph.get_node(state.route_graph.layers[0][0])
	node.preview_data["battlefield_id"]=id
	check(state.select_route_node(node.node_id),id+" Campaign entry")
	var prepared:Dictionary=Adapter.prepare(Setup.from_state(state))
	check(prepared.battle!=null,id+" Battle prepare: "+prepared.error)
	if prepared.battle==null:return
	var battle:Node=prepared.battle;battle.animations_enabled=false;battle.enemy_turn_delay=0.001
	root.add_child(battle);state.transition_to(state.RunPhase.IN_BATTLE);await _stable(battle)
	var actor:Node=battle.current_acting_unit
	for item:Dictionary in battle.grid.battlefield_data.mechanisms:
		if item.kind=="portal":
			# Controlled placement sets up an actual legal click across the gap.
			if battle.grid.is_occupied(item.a) or battle.grid.is_occupied(item.b):continue
			battle._move_actor(actor,item.a);await _stable(battle)
			battle.handle_hex_click(item.a);var ap:int=actor.ap
			battle.handle_hex_click(item.b)
			check(actor.hex_coordinate==item.b and actor.ap==ap-1,id+" actual portal move spends AP once")
			await _stable(battle);break
		if item.kind=="gate":
			if not battle.grid.is_occupied(item.plate):
				battle._move_actor(actor,item.plate);await _stable(battle)
				check(battle.grid.mechanism_state.opened.has(item.id),id+" committed actor landing triggers gate")
	var data:Dictionary=Snapshot.capture(battle)
	check(data.get("version")==4,id+" Battle4 records mechanisms")
	check(Validator.validate(data,state).is_empty(),id+" changed mechanism checkpoint validates: "+Validator.validate(data,state))
	var bad:Dictionary=data.duplicate(true);bad.map_mechanisms.round+=1
	check(not Validator.validate(bad,state).is_empty(),id+" corrupt phase rejected")
	bad=data.duplicate(true);bad.map_mechanisms.opened.append("unknown_gate")
	check(not Validator.validate(bad,state).is_empty(),id+" unknown gate state rejected")
	var restored:Node=Restore.prepare_unchecked(data,state.damage_profile)
	restored.animations_enabled=false;root.add_child(restored);await process_frame
	check(Snapshot.capture(restored)==data,id+" exact state restore without retriggering gate or damage")
	restored.shutdown();restored.free();battle.shutdown();battle.free();await process_frame
func _legacy_v3()->void:
	var state:RefCounted=Individual.make_individual_state(101)
	var node:RefCounted=state.route_graph.get_node(state.route_graph.layers[0][0])
	node.preview_data["battlefield_id"]="open_courtyard"
	node.preview_data["battlefield_generator_version"]=1
	node.preview_data["battlefield_seed"]=Generator.map_seed(101,1,node.node_id,node.payload_id,1)
	check(Generator.validate_preview(node,101,1).is_empty(),"V1 node seed contract preserved")
	state.select_route_node(node.node_id)
	var battle:Node=Adapter.prepare(Setup.from_state(state)).battle
	battle.animations_enabled=false;battle.enemy_turn_delay=0.001;root.add_child(battle)
	state.transition_to(state.RunPhase.IN_BATTLE);await _stable(battle)
	var data:Dictionary=Snapshot.capture(battle)
	check(data.version==3 and not data.has("map_mechanisms"),"old map still captures exact Battle3 shape")
	check(Validator.validate(data,state).is_empty(),"Battle3 checkpoint remains accepted")
	var restored:Node=Restore.prepare_unchecked(data,state.damage_profile);restored.animations_enabled=false
	root.add_child(restored);await process_frame
	check(Snapshot.capture(restored)==data,"Battle3 restores without adding mechanism fields")
	restored.shutdown();restored.free();battle.shutdown();battle.free()

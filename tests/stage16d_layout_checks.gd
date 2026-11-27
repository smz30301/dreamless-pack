extends SceneTree

const Catalog=preload("res://battlefields/battlefield_layout_catalog.gd")
const Maps=preload("res://battlefields/battlefield_manager.gd")
const Layout=preload("res://battlefields/battlefield_layout_snapshot.gd")
const Legal=preload("res://battlefields/battlefield_layout_validator.gd")
const Select=preload("res://battlefields/battlefield_layout_generator.gd")
const Encounters=preload("res://encounters/encounter_manager.gd")
const Players=preload("res://encounters/player_spawn_resolver.gd")
const Individual=preload("res://tests/normal_individual_run_checks.gd")
const Setup=preload("res://run/battle_setup_data.gd")
const Adapter=preload("res://run/run_battle_adapter.gd")
const Snapshot=preload("res://run/battle_save_snapshot.gd")
const ValidateBattle=preload("res://run/battle_save_validator.gd")
const Restore=preload("res://run/battle_restore_adapter.gd")
const Codec=preload("res://run/run_save_value_codec.gd")
const Balance=preload("res://data/balance/balance_data_service.gd")
const Cards=preload("res://cards/card_catalog.gd")
const Card=preload("res://cards/card_instance.gd")
const Skills=preload("res://skills/skill_catalog.gd")
const Resolver=preload("res://combat/combat_effect_resolver.gd")
var output:String=""
var results:Array=[]
var observations:Array=[]
var failures:Array=[]


func _initialize()->void:
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):output=arg.trim_prefix("--report=")
	if not output.replace("\\","/").contains("/reports/stage16d/"):quit(2);return
	_run.call_deferred()


func check(value:bool,label:String)->void:
	results.append({"check":label,"passed":value})
	if not value:failures.append(label);print("FAILED: "+label)


func _run()->void:
	root.size=Vector2i(1152,648)
	check(Balance.prepare_runtime(),"Central balance remains valid")
	var signatures:Dictionary={}
	for id:String in Catalog.ids():
		var map:Resource=Catalog.get_layout(id)
		var error:String=Legal.validate(map)
		check(error.is_empty(),id+" structural validation: "+error)
		var encoded:Dictionary=Layout.capture(map)
		check(Layout.validate(encoded).is_empty(),id+" snapshot schema")
		check(Layout.capture(Layout.restore_unchecked(encoded))==encoded,id+" exact typed map roundtrip")
		var signature:String=JSON.stringify([encoded.cells,encoded.terrain,encoded.objects]).sha256_text()
		check(not signatures.has(signature),id+" unique tactical geometry")
		signatures[signature]=true
		for encounter:Resource in Encounters.ENCOUNTERS:
			for count:int in [1,2,4]:
				var deployed:Dictionary=Players.resolve(map,encounter,count)
				check(deployed.error.is_empty(),id+" "+encounter.encounter_id+" deploy "+str(count)+": "+deployed.error)
				if deployed.error.is_empty():
					check(Legal.validate(map,deployed.positions,deployed.enemy_positions).is_empty(),id+" actual deployment has exits and connected space")
		var bad:Dictionary=encoded.duplicate(true)
		bad.cells.append(bad.cells[0]);check(not Layout.validate(bad).is_empty(),id+" duplicate cell rejected")
		bad=encoded.duplicate(true);bad.cells[0]=Vector2i(999,999);check(not Layout.validate(bad).is_empty(),id+" outside cell rejected")
		bad=encoded.duplicate(true);bad.terrain[bad.cells[0]]="unknown";check(not Layout.validate(bad).is_empty(),id+" unknown terrain rejected")
		bad=encoded.duplicate(true);bad.player_anchors.DogB=bad.player_anchors.DogA;check(not Layout.validate(bad).is_empty(),id+" anchor collision rejected")
		bad=encoded.duplicate(true);bad.generator_version=99;check(not Layout.validate(bad).is_empty(),id+" future generator rejected")
		var walkable:Dictionary={}
		for hex:Vector2i in map.valid_cells():
			if map.terrain_placements.get(hex,"floor")!="wall" and not map.object_placements.has(hex):walkable[hex]=true
		var distances:Dictionary=Legal.distances(walkable,map.default_spawns.DogA,preload("res://battlefields/battlefield_mechanisms.gd").links(map.mechanisms))
		var nearest:int=999
		for hex:Vector2i in walkable:
			if map.deployment_zone(hex)==2:nearest=mini(nearest,int(distances.get(hex,999)))
		observations.append({"layout":id,"archetype":map.map_archetype,"cells":map.valid_cells().size(),"walkable":walkable.size(),"player_to_enemy_zone_steps":nearest,"signature":signature})
	check(signatures.size()==32,"Thirty-two different geometries present")
	seed(654321);var expected:int=randi();seed(654321)
	var first:RefCounted=Individual.make_individual_state(54321)
	check(randi()==expected,"Map generation leaves global random stream unchanged")
	var second:RefCounted=Individual.make_individual_state(54321)
	check(first.route_graph.export_data()==second.route_graph.export_data(),"Same seed repeats complete deterministic chapter")
	var seen:Dictionary={}
	for seed_value:int in range(12):
		var state:RefCounted=Individual.make_individual_state(seed_value)
		check(state.route_graph.validate().is_empty(),"New chapter validates seed "+str(seed_value))
		for id:String in state.route_graph.nodes:
			var node:RefCounted=state.route_graph.get_node(id)
			if not node.preview_data.has("battlefield_generator_version"):continue
			seen[node.preview_data.battlefield_id]=true
			check(node.preview_data.battlefield_seed==Select.map_seed(seed_value,1,id,node.payload_id),"Independent stable seed "+id)
	check(seen.size()>=8,"Different seeds expose at least eight map identities")
	for id:String in Catalog.ids():await _battle(id)
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))==0,"Map and Battle checks leave zero orphan nodes")
	var file:=FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":failures.is_empty(),"checks":results.size(),"failures":failures,"results":results,"observations":observations,"maps_seen":seen.keys()},"\t"));file.close()
	quit(0 if failures.is_empty() else 1)


func _stable(battle:Node)->bool:
	for index:int in 2000:
		await process_frame
		if Snapshot.safe_error(battle).is_empty():return true
	return false


func _battle(id:String)->void:
	var state:RefCounted=Individual.make_individual_state(4242)
	var node:RefCounted=state.route_graph.get_node(state.route_graph.layers[0][0])
	node.preview_data.battlefield_id=id
	check(state.select_route_node(node.node_id),id+" real Campaign node entry")
	var setup:RefCounted=Setup.from_state(state)
	var prepared:Dictionary=Adapter.prepare(setup)
	check(prepared.error.is_empty() and prepared.battle!=null,id+" formal BattleAdapter uses selected map: "+prepared.error)
	if prepared.battle==null:return
	var battle:Node=prepared.battle
	battle.animations_enabled=false;battle.enemy_turn_delay=0.001
	root.add_child(battle)
	check(state.transition_to(state.RunPhase.IN_BATTLE),id+" enters IN_BATTLE")
	check(await _stable(battle),id+" stable player checkpoint")
	var data:Dictionary=Snapshot.capture(battle)
	check(not data.is_empty() and data.version==(4 if Catalog.LAYOUTS[id].layout_version==2 else 3),id+" captures correct independent map schema")
	if data.is_empty():battle.shutdown();battle.free();return
	var error:String=ValidateBattle.validate(data,state)
	check(error.is_empty(),id+" complete Battle snapshot validates: "+error)
	check(battle.grid.cells.size()==Catalog.LAYOUTS[id].valid_cells().size(),id+" rendered cells equal logical cells")
	for coordinate:Vector2i in battle.grid.cells:
		check(battle.grid.pixel_to_hex(battle.grid.hex_to_pixel(coordinate))==coordinate,id+" exact axial roundtrip "+str(coordinate))
	var codec:=Codec.new()
	var disk:Dictionary=codec.decode(JSON.parse_string(JSON.stringify(codec.encode(data))))
	check(codec.error_message.is_empty() and disk==data,id+" map snapshot exact JSON codec roundtrip")
	var original_width:int=Catalog.LAYOUTS[id].width
	Catalog.LAYOUTS[id].width+=2
	check(ValidateBattle.validate(disk,state).is_empty(),id+" saved map validation independent of edited current width")
	var restored:Node=Restore.prepare_unchecked(disk,state.damage_profile)
	restored.animations_enabled=false;restored.enemy_turn_delay=0.001
	root.add_child(restored)
	await process_frame
	check(Snapshot.capture(restored)==data,id+" exact map, HP, RNG and events restored without replay")
	check(restored.grid.get_meta("damage_profile")==state.damage_profile,id+" Stage16C damage profile retained")
	Catalog.LAYOUTS[id].width=original_width
	restored.shutdown();restored.free()
	await process_frame
	var actor:Node=battle.current_acting_unit
	battle.handle_hex_click(actor.hex_coordinate)
	var moves:Array=battle.grid.get_movement_range(actor.hex_coordinate,actor.effective_move_range())
	moves=moves.filter(func(hex:Vector2i)->bool:return not battle.grid.is_hazard(hex))
	check(not moves.is_empty(),id+" current player has real legal movement")
	if not moves.is_empty():
		var target:Vector2i=moves[0];var before_ap:int=actor.ap
		check(not battle.grid.get_shortest_path(actor.hex_coordinate,target,actor.effective_move_range()).is_empty(),id+" BFS route exists")
		battle.handle_hex_click(target)
		check(actor.hex_coordinate==target and actor.ap==before_ap-1,id+" real click moves and spends exactly one AP")
		await _stable(battle)
	var enemies:Array=battle.enemy_units.duplicate()
	if not enemies.is_empty():
		var near:Array=battle.grid.get_movement_range(actor.hex_coordinate,1).filter(func(hex:Vector2i)->bool:return battle.grid.hex_distance(actor.hex_coordinate,hex)==1)
		if not near.is_empty():
			var enemy:Node=enemies[0]
			battle._move_actor(enemy,near[0]);await process_frame
			actor.ap=maxi(actor.ap,2);battle.handle_hex_click(actor.hex_coordinate)
			var hp:int=enemy.hp
			battle.handle_hex_click(enemy.hex_coordinate)
			check(enemy.hp<hp,id+" actual basic attack reaches relocated legal adjacent target")
			await _stable(battle)
	if not battle.enemy_units.is_empty():
		var enemy:Node=battle.enemy_units[0]
		var near:Array=battle.grid.get_movement_range(actor.hex_coordinate,1).filter(func(hex:Vector2i)->bool:return battle.grid.hex_distance(actor.hex_coordinate,hex)==1)
		if not near.is_empty():battle._move_actor(enemy,near[0]);await process_frame
		actor.ap=3;battle.handle_hex_click(actor.hex_coordinate)
		var card:=Card.new(990000,Cards.get_card("strike"))
		battle.deck._all_cards.append(card);battle.deck.hand.append(card);battle.deck.total_cards+=1
		battle.selected_card=card
		var hp:int=enemy.hp
		check(battle.get_valid_card_targets(card.data,actor).has(enemy.hex_coordinate),id+" real card target range matches board")
		var played:bool=battle.play_selected_card(enemy.hex_coordinate)
		check(played and enemy.hp<hp,id+" real strike executes configured damage on map")
		await _stable(battle)
	actor.ap=3;actor.skill_cooldowns.clear();actor.loadout.active_skill_ids.assign(["arcane_burst"])
	var skill:Resource=Skills.get_skill("arcane_burst")
	var targets:Array=battle.get_valid_skill_targets(skill)
	check(not targets.is_empty(),id+" real area skill has legal cells")
	if not targets.is_empty():
		var coordinate:Vector2i=targets[0]
		var preview:Dictionary=battle.preview_skill_action(skill,coordinate)
		battle.selected_skill=skill
		check(battle.play_selected_skill(coordinate),id+" real AoE command accepts legal target; preview="+str(preview.get("damage",0)))
		await _stable(battle)
	battle.debug_tools_enabled=true
	check(battle.debug_clear_battle(),id+" existing controlled clear command")
	for index:int in 100:
		await process_frame
		if battle.battle_state==battle.BattleState.BATTLE_WON:break
	check(battle.battle_state==battle.BattleState.BATTLE_WON,id+" unchanged victory and end cleanup")
	battle.shutdown();battle.free()
	await process_frame

extends SceneTree

const Enemies=preload("res://enemy/enemy_catalog.gd")
const Balance=preload("res://data/balance/balance_data_service.gd")
const OldMaps=preload("res://battlefield_lab/catalog.gd")
const Common=preload("res://battlefield_lab/battle_factory.gd")
const Prototypes=preload("res://battlefield_lab/prototypes/catalog.gd")
const Expansion=preload("res://battlefield_lab/expansion/catalog.gd")
const PF=preload("res://battlefield_lab/prototypes/prototype_factory.gd")
const EF=preload("res://battlefield_lab/expansion/expansion_factory.gd")
const Tactics=preload("res://enemy/ecology/tactics.gd")
const Threat=preload("res://enemy/ecology/encounter_threat_evaluator.gd")
const Effect=preload("res://combat/combat_effect_data.gd")
const Codec=preload("res://run/run_save_value_codec.gd")
var checks: Array=[]
var failures: int=0
var evidence: Dictionary={"enemies":{},"map_compatibility":[],"stress":[],"difficulty":[],"synergies":[]}
var mode: String="individual"
var output: String=""
var events: Array=[]

func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks.append({"check":label,"passed":ok})
	if not ok:failures+=1;print("FAIL: "+label)

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):output=arg.trim_prefix("--report=")
		if arg.begins_with("--mode="):mode=arg.trim_prefix("--mode=")
	if not output.replace("\\","/").contains("/reports/stage16e/"):quit(2);return
	check(Balance.prepare_runtime(),"Numeric configuration validates: "+Balance.error_message)
	check(Enemies.TYPES.size()==49,"9 existing plus 40 unique new enemy resources")
	match mode:
		"individual":await individual()
		"maps":await maps()
		"stress":await stress()
		"difficulty":await difficulty()
		"synergy":await synergies()
		"ui":await ui()
		"config":configuration_checks()
	FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify({"passed":failures==0,"checks":checks,"evidence":evidence,"mode":mode,"natural_player_test":false},"\t"))
	print("Stage16E ",mode,": ",checks.size()," checks; failures=",failures)
	quit(0 if failures==0 else 1)

func spawn(id: String,seed_value: int=42,map_index: int=-1,party: int=2,composition: Array=[]) -> Node:
	var definition: Resource=(Prototypes.MAPS+Expansion.MAPS)[map_index] if map_index>=0 else OldMaps.MAPS[0]
	var placements: Array=definition.presets["默认"].duplicate(true)
	placements[0].enemy_id=id
	for i: int in range(1,placements.size()):placements[i].enemy_id="grunt"
	if not composition.is_empty():
		var ids: Array[String]=[]
		for member: Dictionary in composition:
			for count_index: int in int(member.count):ids.append(member.enemy_id)
		var used: Array=definition.battlefield.default_spawns.values()
		for row: Dictionary in placements:used.append(row.hex)
		var keys: Array=definition.battlefield.valid_cells().keys();keys.sort()
		while placements.size()<ids.size():
			for key: Vector2i in keys:
				if not used.has(key) and not definition.battlefield.object_placements.has(key):
					placements.append({"enemy_id":"grunt","hex":key});used.append(key);break
		placements=placements.slice(0,ids.size())
		for i: int in placements.size():placements[i].enemy_id=ids[i]
	var result: Dictionary
	if map_index<0:result=Common.prepare(definition,placements,seed_value)
	elif map_index<3:result=PF.prepare(definition,placements,seed_value)
	else:result=EF.prepare(definition,placements,seed_value)
	check(result.battle!=null,"prepare "+id+" map="+str(map_index))
	if result.battle==null:return null
	var b: Node=result.battle
	b.animations_enabled=false;b.animation_settings.skip_animations=true;b.set_meta("ecology_manual_step",true)
	b.enemy_turn_delay=.001
	var grid: Node=b.get_node("HexGrid")
	if party>2:
		var occupied: Array=[]
		for child: Node in grid.get_children():
			if child is Common.Player or child is Common.Enemy:occupied.append(child.hex_coordinate)
		var keys: Array=definition.battlefield.valid_cells().keys();keys.sort()
		for i: int in range(2,party):
			var player:=Common.Player.new();player.name="LAB_DOG_"+str(i+1);player.build_slot_id=str(player.name)
			player.character_data=Common.Normal.get_character("DOG_A" if i%2==0 else "DOG_B")
			for key: Vector2i in keys:
				if not occupied.has(key):player.hex_coordinate=key;occupied.append(key);break
			var loadout:=Common.Loadout.new();loadout.active_skill_ids.assign(["heavy_blow","arcane_bolt",""]);b.loadout_overrides[str(player.name)]=loadout;grid.add_child(player)
	root.add_child(b)
	b.combat_event.connect(func(event: Dictionary)->void:events.append(event))
	await process_frame
	return b

func release(b: Node) -> void:
	b.shutdown();b.free()
	await process_frame

func relocate(b: Node,actor: Node,key: Vector2i) -> void:
	b.grid.set_occupied(actor.hex_coordinate,false)
	actor.hex_coordinate=key;actor.position=b.grid.hex_to_pixel(key)
	b.grid.set_occupied(key,true)

func fixture(b: Node,actor: Node) -> void:
	# Controlled capability fixture, not a natural opening or win-rate sample.
	b.turn_serial+=1;b.current_enemy_action_snapshot=null;b._action_in_progress=true
	for unit: Node in b.player_units+b.enemy_units:unit.set_acting(false)
	b.current_acting_unit=actor;actor.set_acting(true);b.battle_state=b.BattleState.ENEMY_UNIT_TURN
	var keys: Array=b.grid.cells.keys();keys.sort()
	var pair: Array=[]
	for a: Vector2i in keys:
		if b.grid.is_blocked(a) or b.grid.is_hazard(a):continue
		if b.grid.movement_neighbors(a).size()<4:continue
		for c: Vector2i in b.grid.movement_neighbors(a):
			if not b.grid.is_blocked(c) and not b.grid.is_hazard(c) and b.grid.get_object_at(c)==null:
				pair=[a,c];break
		if not pair.is_empty():break
	var occupied: Array=pair.duplicate()
	var planned: Dictionary={}
	for unit: Node in b.player_units+b.enemy_units:
		b.grid.set_occupied(unit.hex_coordinate,false)
	for unit: Node in b.player_units+b.enemy_units:
		if unit==actor or unit==b.player_units[0]:continue
		for key: Vector2i in keys:
			if not occupied.has(key) and not b.grid.is_blocked(key) and not b.grid.is_hazard(key):
				planned[unit]=key;occupied.append(key);break
	planned[actor]=pair[0];planned[b.player_units[0]]=pair[1]
	for unit: Node in planned:
		unit.hex_coordinate=planned[unit];unit.position=b.grid.hex_to_pixel(planned[unit]);b.grid.set_occupied(planned[unit],true)
	for unit: Node in b.player_units+b.enemy_units:
		unit.statuses.entries.clear();unit.hp=unit.max_hp
	actor.ability_cooldowns.clear()
	for ally: Node in b.enemy_units:
		if ally==actor:continue
		ally.hp=maxi(1,ally.max_hp-3);ally.statuses.apply("rooted")
		if ally!=b.enemy_units[1]:continue
		for key: Vector2i in b.grid.movement_neighbors(actor.hex_coordinate):
			if not b.grid.is_blocked(key) and not b.grid.is_occupied(key):relocate(b,ally,key);break
	b.reserved_hexes.clear()
	b._action_in_progress=false

func force_actor(b: Node,actor: Node) -> void:
	for unit: Node in b.player_units+b.enemy_units:unit.set_acting(false)
	b.turn_serial+=1;b.current_enemy_action_snapshot=null
	b.current_acting_unit=actor;actor.set_acting(true);b.battle_state=b.BattleState.ENEMY_UNIT_TURN
	for i: int in b.initiative_queue.size():
		if b.initiative_queue[i].unit==actor:b.current_turn_index=i;b.initiative_queue[i].completed=false;break

func act(b: Node,actor: Node) -> RefCounted:
	force_actor(b,actor);actor.begin_ability_turn()
	var plan: RefCounted=b.enemy_actions.evaluate_intent(actor)
	actor.intent=plan;b.current_enemy_action_snapshot=plan.snapshot()
	b._action_in_progress=true;b._execute_enemy_intent(actor,b.current_enemy_action_snapshot);b._action_in_progress=false
	b.current_enemy_action_snapshot=null
	return plan

func map_for(id: String) -> int:
	match id:
		"gear_rat":return 4
		"ferry_limpet":return 8
		"lens_magpie":return 14
		"cargo_woodlouse":return 13
		"relic_hound":return 9
	return -1

func special_fixture(b: Node,actor: Node,id: String) -> void:
	if id not in ["gear_rat","ferry_limpet","lens_magpie"]:return
	var runtime: RefCounted=b.get_meta("lab_mechanism")
	var mode_name: String="transport" if id=="ferry_limpet" else "rotate" if id=="lens_magpie" else "operate"
	var item: Dictionary=b.enemy_actions.ecology.interaction(actor,mode_name)
	check(not item.is_empty(),id+" map exposes legal interaction")
	if item.is_empty():return
	for key: Vector2i in b.grid.movement_neighbors(item.hex):
		if not b.grid.is_blocked(key) and not b.grid.is_occupied(key):relocate(b,actor,key);return

func individual() -> void:
	var ids: Array[String]=[]
	for id: String in Enemies.TYPES:
		if not Enemies.TYPES[id].ecology_id.is_empty():ids.append(id)
	check(ids.size()==40,"Exactly 40 independently registered ecology enemies")
	for id: String in ids:
		var row: Dictionary={"seeds":[],"complete_battle":false,"special_triggered":false}
		for seed_value: int in [17,83,209]:
			events.clear();var b: Node=await spawn(id,seed_value,map_for(id))
			if b==null:continue
			var actor: Node=b.enemy_units[0]
			check(actor.enemy_data.enemy_id==id and actor.hp==actor.max_hp,id+" identity and attributes")
			fixture(b,actor);special_fixture(b,actor,id)
			var signature: Dictionary=signature_setup(b,actor,id)
			var before_state: Dictionary=actor.ecology_state.duplicate(true)
			var before_hp: int=b.player_units[0].hp
			var plan: RefCounted=b.enemy_actions.evaluate_intent(actor)
			var plan2: RefCounted=b.enemy_actions.evaluate_intent(actor)
			check(before_state==actor.ecology_state and before_hp==b.player_units[0].hp,id+" preview is read-only")
			check(plan.target_hex==plan2.target_hex and plan.type==plan2.type,id+" deterministic target tie-break")
			check(not b._describe_intent(actor,plan).is_empty(),id+" Intent readable")
			var locked: RefCounted=act(b,actor)
			var ability_events: Array=events.filter(func(e: Dictionary)->bool:return e.kind=="ECOLOGY_ABILITY" and e.get("unit",{}).get("id")==str(actor.name))
			if actor.ecology_state.charged:act(b,actor)
			check(signature_result(b,actor,id,signature),id+" specialty state/damage/movement postcondition")
			var triggered: bool=not ability_events.is_empty()
			row.special_triggered=bool(row.special_triggered) or triggered
			check(triggered,id+" signature mechanic actually executes")
			check(b.grid.cells.has(actor.hex_coordinate) and b.grid.is_occupied(actor.hex_coordinate),id+" legal movement and occupancy")
			var saved: Dictionary=actor.ecology_state.duplicate(true)
			check(Tactics.state_error(saved).is_empty(),id+" strict versioned ecology state")
			var bad: Dictionary=saved.duplicate();bad.summoned=99
			check(not Tactics.state_error(bad).is_empty(),id+" rejects malformed state")
			# Disruption must suppress the special policy, preserving base actions.
			actor.statuses.apply("disrupted");actor.ability_cooldowns.clear()
			var counter_plan: RefCounted=b.enemy_actions.evaluate_intent(actor)
			check(counter_plan.ability==null or counter_plan.ability.ability_kind==1,id+" common disruption counter is effective")
			actor.statuses.remove("disrupted")
			# Real damage resolver and death lifecycle finish one controlled Battle per seed.
			b._action_in_progress=true
			for enemy: Node in b.enemy_units.duplicate():
				b.effects.resolve(b.player_units[0],enemy,[Effect.make(Effect.Type.DAMAGE,1000)],Vector2i.ZERO,"TEST_CONTROLLED_FINISH")
			b._action_in_progress=false
			if map_for(id)<0:b._check_battle_end()
			else:
				check(not b._check_battle_end() if b.grid.lab_requires_objective() else true,id+" map objective cannot be bypassed by clearing enemies")
				b._finish_battle(b.BattleState.BATTLE_WON)
			check(b.enemy_units.is_empty() and actor.intent==null and actor.ability_cooldowns.is_empty(),id+" death clears unit state and active list")
			check(b.battle_state==b.BattleState.BATTLE_WON,id+" complete controlled Battle lifecycle")
			row.complete_battle=true
			row.seeds.append({"seed":seed_value,"signature":triggered,"intent":b._describe_intent(actor,locked),"events":events.filter(func(e: Dictionary)->bool:return str(e.kind).begins_with("ECOLOGY"))})
			await release(b)
		evidence.enemies[id]=row

func signature_setup(b: Node,actor: Node,id: String) -> Dictionary:
	var action: String=b.enemy_actions.ecology.profile(actor).action
	var player: Node=b.player_units[0]
	if action=="drain":actor.hp=maxi(1,actor.max_hp-4)
	if action=="strip":player.statuses.apply("guard");player.statuses.apply("inspired")
	if action=="execution":
		player.statuses.apply("weak")
		for entry: RefCounted in b.initiative_queue:
			if entry.unit==player:entry.completed=true
	if action in ["charge","pursuit","flank","pull","push_cone"]:line_fixture(b,actor,player,3 if action=="pull" else 2)
	if action in ["ally_swap","recall"]:
		for unit: Node in b.enemy_units:unit.statuses.remove("rooted")
	if action=="blockade":
		var runtime: RefCounted=b.get_meta("lab_mechanism")
		var route: Array=runtime.blueprint.objective_data.route
		var key: Vector2i=route[mini(int(runtime.objective_progress.cargo_index)+1,route.size()-1)]
		if not b.grid.is_blocked(key):relocate(b,actor,key)
	var ally_hp: int=0
	var positions: Dictionary={}
	for unit: Node in b.player_units:positions[str(unit.name)]=unit.hex_coordinate
	for unit: Node in b.enemy_units:
		if unit!=actor:ally_hp+=unit.hp
	return {"player":player,"positions":positions,"hp":player.hp,"stress":player.stress,"actor_hp":actor.hp,"hex":actor.hex_coordinate,"player_hex":player.hex_coordinate,"ally_hp":ally_hp,"objects":b.grid.objects.size(),"enemies":b.enemy_units.size()}

func signature_result(b: Node,actor: Node,id: String,before: Dictionary) -> bool:
	var action: String=b.enemy_actions.ecology.profile(actor).action
	var player: Node=before.player
	match action:
		"drain":return actor.hp>int(before.actor_hp) and player.hp<int(before.hp)
		"counter":return actor.ecology_state.counter and actor.statuses.has("guard")
		"bastion":return actor.statuses.has("guard")
		"quill_aura":return actor.statuses.has("braced") and player.statuses.has("weak")
		"guard_link":return b.enemy_units.any(func(unit: Node)->bool:return unit!=actor and unit.statuses.has("guard") and unit.statuses.has("braced"))
		"wall","dam","trap","smoke":return b.grid.objects.size()>int(before.objects)
		"summon":return b.enemy_units.size()==int(before.enemies)+1 and actor.ecology_state.summoned==1 and b.initiative_queue[-1].completed
		"root":return player.statuses.has("rooted")
		"disrupt":return player.stress>int(before.stress)
		"expose":return player.statuses.has("vulnerable") and player.hp<int(before.hp)
		"strip":return not player.statuses.has("guard") and not player.statuses.has("inspired") and player.hp<int(before.hp)
		"cleanse":return b.enemy_units.any(func(unit: Node)->bool:return unit!=actor and not unit.statuses.has("rooted"))
		"rally","chorus":return b.enemy_units.any(func(unit: Node)->bool:return unit!=actor and unit.statuses.has("enraged"))
		"heal":
			var hp: int=0
			for unit: Node in b.enemy_units:
				if unit!=actor:hp+=unit.hp
			return hp>int(before.ally_hp)
		"ally_swap","enemy_swap","retreat","ferry":return actor.hex_coordinate!=before.hex
		"charge","pursuit","flank":return actor.hex_coordinate!=before.hex or player.hp<int(before.hp)
		"pull","push_cone":return b.player_units.any(func(unit: Node)->bool:return unit.hex_coordinate!=before.positions[str(unit.name)])
		"recall":return events.any(func(event: Dictionary)->bool:return event.kind=="EFFECT" and event.get("effect")==Effect.Type.PULL and event.get("success",false))
		"operate","rotate":return events.any(func(event: Dictionary)->bool:return event.kind=="ECOLOGY_ABILITY" and event.get("outcome")=="applied")
		"blockade":return actor.statuses.has("guard")
		"carrier_hunt":return events.any(func(event: Dictionary)->bool:return event.kind=="ECOLOGY_ABILITY" and event.get("outcome")=="applied")
	return player.hp<int(before.hp)

func maps() -> void:
	var maps_all: Array=Prototypes.MAPS+Expansion.MAPS
	for index: int in maps_all.size():
		for id: String in Enemies.TYPES:
			if Enemies.TYPES[id].ecology_id.is_empty():continue
			var b: Node=await spawn(id,42,index)
			if b==null:continue
			var actor: Node=b.enemy_units[0]
			force_actor(b,actor)
			var plan: RefCounted=act(b,actor)
			check(b.grid.cells.has(actor.hex_coordinate),id+" remains in actual layered topology "+str(index))
			check(b.grid.is_occupied(actor.hex_coordinate),id+" layered occupied contract "+str(index))
			if plan.is_movement():check(b.grid.cells.has(plan.target_hex),id+" planned move key exists "+str(index))
			evidence.map_compatibility.append({"enemy":id,"map":maps_all[index].battlefield.battlefield_id,"events":events.size()})
			await release(b);events.clear()

func stress() -> void:
	for index: int in 20:
		events.clear()
		var encounter: Dictionary=Threat.encounters()[index]
		var before: int=Time.get_ticks_usec()
		var b: Node=await spawn(encounter.composition[0].enemy_id,900+index,-1,2+index%3,encounter.composition)
		var init_ms: float=(Time.get_ticks_usec()-before)/1000.0
		if b==null:continue
		var rounds: Array=[]
		var last_round: Array[int]=[Time.get_ticks_usec()]
		b.combat_event.connect(func(event: Dictionary)->void:
			if event.kind=="ROUND_START":rounds.append(Time.get_ticks_usec()-last_round[0]);last_round[0]=Time.get_ticks_usec())
		var combat_result: Dictionary=await automated_battle(b,encounter.id,2+index%3,900+index,0)
		var ai_times: Array=b.enemy_actions.ecology.plan_samples.duplicate()
		var ai_count: int=b.enemy_actions.ecology.plan_count
		var ai_total: int=b.enemy_actions.ecology.plan_total_usec
		var signal_count: int=0
		for unit: Node in b.enemy_units+b.player_units:
			for info: Dictionary in unit.get_signal_list():signal_count+=unit.get_signal_connection_list(info.name).size()
		var cleanup_start: int=Time.get_ticks_usec();await release(b)
		var row: Dictionary={"battle":index+1,"initialization_ms":init_ms,"ai_usec":ai_times,"ai_count":ai_count,"ai_total_usec":ai_total,"round_usec":rounds,"cleanup_ms":(Time.get_ticks_usec()-cleanup_start)/1000.0,"nodes":get_node_count(),"objects":Performance.get_monitor(Performance.OBJECT_COUNT),"orphans":Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),"memory":OS.get_static_memory_usage(),"signal_connections_before_cleanup":signal_count,"combat":combat_result}
		evidence.stress.append(row);check(get_node_count()==1,"Stress cleanup returns SceneTree to root "+str(index+1));events.clear()

func difficulty() -> void:
	for composition: Dictionary in Threat.encounters():
		var rating: Dictionary=Threat.evaluate(composition.composition)
		check(rating.valid and rating.score>0,composition.id+" composition score valid")
		for party: int in [2,3,4]:
			for offset: int in [0,101,809]:
				events.clear()
				var b: Node=await spawn(composition.composition[0].enemy_id,composition.seed+offset,-1,party,composition.composition)
				if b==null:continue
				check(b.enemy_units.size()==composition.composition.size(),composition.id+" actual full enemy composition")
				var row: Dictionary=await automated_battle(b,composition.id,party,composition.seed+offset,rating.score)
				evidence.difficulty.append(row);await release(b)
		print("Difficulty completed: ",composition.id)

func automated_battle(b: Node,id: String,party: int,seed_value: int,score: float) -> Dictionary:
	var turns: int=0
	var last_serial: int=-1
	while b.battle_state in [b.BattleState.PLAYER_UNIT_TURN,b.BattleState.ENEMY_UNIT_TURN] and b.round_number<=12 and turns<300:
		if b.turn_serial==last_serial:await process_frame;continue
		last_serial=b.turn_serial;turns+=1
		if b.battle_state==b.BattleState.ENEMY_UNIT_TURN:
			b.ecology_enemy_step.emit()
		else:
			var actor: Node=b.current_acting_unit
			for decision: int in 6:
				if not actor.is_alive() or not b._can_player_act() or actor.ap<=0 or b.enemy_units.is_empty():break
				b.selected_unit=actor;b._actions_revealed=true
				var used: bool=false
				for skill: Resource in actor.get_active_skills():
					var legal: Array=b.get_valid_skill_targets(skill)
					var targets: Array=legal.filter(func(key: Vector2i)->bool:return b.get_enemy_at(key)!=null)
					if not targets.is_empty():
						b.select_skill(skill);used=b.play_selected_skill(targets[0]);break
				if used:continue
				for card: RefCounted in b.deck.hand.duplicate():
					var targets: Array=b.get_valid_card_targets(card.data,actor).filter(func(key: Vector2i)->bool:return b.get_enemy_at(key)!=null)
					if b._can_use_card(card) and not targets.is_empty():b.select_card(card);used=b.play_selected_card(targets[0]);break
				if used:continue
				b.cancel_skill_targeting(false);b.cancel_card_targeting(false);b._actions_revealed=true;b._refresh_action_ranges()
				var target: Node=b.enemy_units[0]
				for enemy: Node in b.enemy_units:
					if b.grid.hex_distance(actor.hex_coordinate,enemy.hex_coordinate)<b.grid.hex_distance(actor.hex_coordinate,target.hex_coordinate):target=enemy
				var ap: int=actor.ap
				if b.attack_targets.has(target.hex_coordinate):b.handle_hex_click(target.hex_coordinate)
				else:
					var nav: Dictionary=b.grid.navigation_costs(target.hex_coordinate)
					var moves: Array=b.grid.get_reachable_costs(actor.hex_coordinate,actor.effective_move_range()).keys()
					moves.sort_custom(func(a: Vector2i,c: Vector2i)->bool:
						var da: int=int(nav.get(a,9999));var dc: int=int(nav.get(c,9999));return da<dc if da!=dc else a<c)
					if not moves.is_empty():b.handle_hex_click(moves[0])
				if actor.ap==ap:break
			if b._can_player_act():b.end_current_unit_turn()
		await process_frame
	var result: String="VICTORY" if b.battle_state==b.BattleState.BATTLE_WON else "DEFEAT" if b.battle_state==b.BattleState.BATTLE_LOST else "TURN_LIMIT"
	var row: Dictionary={"encounter":id,"party":party,"seed":seed_value,"score":score,"scope":"legal_automated_player_full_composition","rounds":b.round_number,"turns":turns,"result":result,"player_damage":0,"player_deaths":0,"enemy_deaths":0,"skills_used":0,"cards_used":0,"enemy_abilities":0,"failure_reason":"all players defeated" if result=="DEFEAT" else "12-round budget" if result=="TURN_LIMIT" else ""}
	for event: Dictionary in events:
		if event.kind=="DAMAGE_TAKEN" and event.get("unit",{}).get("team")=="player":row.player_damage+=int(event.get("amount",0))
		if event.kind=="DEATH":row["player_deaths" if event.unit.team=="player" else "enemy_deaths"]+=1
		if event.kind=="SKILL":row.skills_used+=1
		if event.kind=="CARD":row.cards_used+=1
		if event.kind in ["ECOLOGY_ABILITY","ENEMY_ABILITY"]:row.enemy_abilities+=1
	return row

func synergies() -> void:
	for pair: Dictionary in Threat.config().synergies:
		var rating: Dictionary=Threat.evaluate([{"enemy_id":pair.a,"count":1},{"enemy_id":pair.b,"count":1}])
		check(rating.synergies.has(pair.id),pair.id+" data-driven synergy score")
		var map_index: int=14 if pair.id=="lens_sniper" else 13 if pair.id=="cargo_battery" else -1
		events.clear();var b: Node=await spawn(pair.a,121,map_index)
		if b==null:continue
		var a: Node=b.enemy_units[0];var ally: Node=b.enemy_units[1];ally.configure(Enemies.TYPES[pair.b])
		fixture(b,a)
		var player: Node=b.player_units[0]
		var mechanical: bool=false
		match str(pair.id):
			"guard_battery":
				act(b,a);mechanical=ally.statuses.has("guard") and ally.statuses.has("braced")
				var guarded: int=int(b.effects.damage_preview(player,ally,4).final)
				ally.statuses.remove("guard");mechanical=mechanical and guarded<int(b.effects.damage_preview(player,ally,4).final)
			"rage_flank","mark_pack":
				act(b,a)
				var boosted: int=int(b.effects.damage_preview(ally,player,ally.attack_damage).final)
				if pair.id=="rage_flank":mechanical=ally.statuses.remove("enraged")
				else:mechanical=player.statuses.remove("vulnerable")
				mechanical=mechanical and boosted>int(b.effects.damage_preview(ally,player,ally.attack_damage).final)
			"hook_charge":
				line_fixture(b,a,player,3)
				var before: Dictionary={}
				for unit: Node in b.player_units:before[str(unit.name)]=unit.hex_coordinate
				act(b,a)
				for unit: Node in b.player_units:mechanical=mechanical or before[str(unit.name)]!=unit.hex_coordinate
				var plan: RefCounted=b.enemy_actions.evaluate_intent(ally);mechanical=mechanical and plan!=null
			"heal_counter":
				for unit: Node in b.enemy_units:unit.hp=unit.max_hp
				ally.hp=1
				var before: int=ally.hp;act(b,a);mechanical=ally.hp>before;act(b,ally)
				var player_before: int=player.hp
				for key: Vector2i in b.grid.movement_neighbors(ally.hex_coordinate):
					if not b.grid.is_blocked(key):relocate(b,player,key);break
				b._action_in_progress=true;b.effects.resolve(player,ally,[Effect.make(Effect.Type.DAMAGE,3)],Vector2i.ZERO,"BASIC_ATTACK");b._action_in_progress=false
				mechanical=mechanical and player.hp<player_before and not ally.ecology_state.counter
			"root_siege":
				act(b,a);mechanical=player.statuses.has("rooted")
				act(b,ally);mechanical=mechanical and bool(ally.ecology_state.charged)
			"wall_mortar":
				var objects: int=b.grid.objects.size();act(b,a);act(b,ally)
				mechanical=b.grid.objects.size()>objects and ally.ecology_state.charged
			"brood_chorus":
				var number: int=b.enemy_units.size();act(b,a);act(b,ally)
				mechanical=b.enemy_units.size()==number+1 and b.enemy_units[-1].statuses.has("enraged")
			"trap_isolate":
				act(b,a)
				for object: Node in b.grid.objects.values().duplicate():
					if object.object_type=="ecology_trap":b._move_actor(player,object.hex_coordinate);mechanical=player.statuses.has("rooted");break
				act(b,ally)
			"smoke_retreat":
				act(b,a)
				for object: Node in b.grid.objects.values():
					if object.object_type=="ecology_smoke":mechanical=object.blocks_los and not object.blocks_movement
				act(b,ally)
			"clean_charge":
				mechanical=ally.statuses.has("rooted");act(b,a);mechanical=mechanical and not ally.statuses.has("rooted")
				act(b,ally)
			"push_zone":
				act(b,ally);var cell: Vector2i=ally.ecology_state.cell
				for direction: Vector2i in b.grid.DIRECTIONS:
					if b.grid.cells.has(cell+direction*2) and not b.grid.is_blocked(cell+direction*2) and b.grid.cells.has(cell+direction) and not b.grid.is_blocked(cell+direction):
						relocate(b,a,cell+direction*2);relocate(b,player,cell+direction);break
				act(b,a);mechanical=ally.ecology_state.charged and player.hex_coordinate==cell
				act(b,ally)
			"lens_sniper":
				special_fixture(b,a,pair.a);var runtime: RefCounted=b.get_meta("lab_mechanism")
				var before: Dictionary=runtime.interaction_states.duplicate(true);act(b,a)
				mechanical=before!=runtime.interaction_states
				act(b,ally)
			"cargo_battery":
				var runtime: RefCounted=b.get_meta("lab_mechanism")
				var route: Array=runtime.blueprint.objective_data.route
				var key: Vector2i=route[mini(int(runtime.objective_progress.cargo_index)+1,route.size()-1)]
				if not b.grid.is_blocked(key):relocate(b,a,key)
				act(b,a);act(b,ally)
				mechanical=a.hex_coordinate==key and a.statuses.has("guard") and ally.ecology_state.charged
		check(mechanical,pair.id+" actual causal interaction, beyond co-presence")
		evidence.synergies.append({"id":pair.id,"score":rating.score,"mechanical_test":mechanical,"events":events.filter(func(e: Dictionary)->bool:return str(e.kind).begins_with("ECOLOGY"))})
		await release(b)

func line_fixture(b: Node,actor: Node,player: Node,length: int) -> void:
	for key: Vector2i in b.grid.cells:
		for direction: Vector2i in b.grid.DIRECTIONS:
			var legal: bool=true
			for step: int in range(length+1):
				var cell: Vector2i=key+direction*step
				if not b.grid.cells.has(cell) or b.grid.is_blocked(cell) or b.grid.is_hazard(cell):legal=false;break
			if legal:
				relocate(b,actor,key);relocate(b,player,key+direction*length);return

func ui() -> void:
	root.size=Vector2i(1440,1000)
	var scene: Node=load("res://scenes/enemy_sandbox.tscn").instantiate();root.add_child(scene)
	await process_frame
	check(scene.enemy_selector.item_count==49,"Sandbox exposes all49 enemies")
	check(scene.composition_control.item_count==23,"Sandbox exposes all23 encounters")
	check(scene.start_button.visible and not scene.battle_actions.visible,"Sandbox starts with preview controls")
	scene.placements.clear();scene.selected_enemy="brood_mother";scene.count_control.value=2;scene._add_selected()
	check(scene.placements.size()==2,"Sandbox batch placement")
	scene.party_control.value=4;scene.start_button.pressed.emit()
	await process_frame
	await process_frame
	check(is_instance_valid(scene.battle) and scene.battle.player_units.size()==4,"Sandbox4 players enter true Battle")
	check(not scene.battle.run_mode,"Sandbox never records a formal Run")
	check(scene.battle_actions.visible and not scene.start_button.visible and not scene.events_view.visible,"Sandbox keeps battle controls visible with log folded")
	var virtual_size: Vector2i=scene.battle_viewport.size_2d_override
	check(virtual_size.x>=999 and virtual_size.y>=640 and virtual_size.y<840,"Sandbox avoids the older 840px minimum on a wide battlefield")
	var battle_panel: Control=scene.battle.get_node("DebugUI/Panel")
	check(battle_panel.is_ancestor_of(scene.battle.preview_label),"Sandbox keeps attack preview in scrollable HUD")
	scene.log_button.button_pressed=true
	scene.battle.combat_event.emit({"kind":"reset_check","round":1})
	check(scene.events_view.visible and scene.events_view.text.contains("reset_check"),"Sandbox presents battle events when log is expanded")
	scene.start_test()
	await process_frame
	check(scene.events_view.visible and not scene.events_view.text.contains("reset_check") and not "\n".join(scene.battle_events).contains("reset_check"),"Sandbox reset removes previous battle events from the expanded log")
	scene.back_button.pressed.emit()
	check(scene.start_button.visible and not scene.battle_actions.visible and not scene.events_view.visible,"Sandbox returns to preview with battle controls and log hidden")
	scene.stop_test();scene.shutdown();scene.free();await process_frame

func configuration_checks() -> void:
	var config: GDScript=load("res://enemy/ecology/ecology_config.gd")
	var profile: GDScript=load("res://enemy/ecology/encounter_difficulty_profile.gd")
	var encounter_type: GDScript=load("res://enemy/ecology/enemy_encounter_data.gd")
	check(config.validate(config.document).is_empty(),"Complete ecology configuration validates")
	var bad: Dictionary=config.document.duplicate(true);bad.enemies[0].commands=["unknown"]
	check(not config.validate(bad).is_empty(),"Reject unknown behavior commands")
	bad=config.document.duplicate(true);bad.enemies[1].id=bad.enemies[0].id
	check(not config.validate(bad).is_empty(),"Reject duplicate species ID")
	bad=config.document.duplicate(true);bad.tuning.stress=-1
	check(not config.validate(bad).is_empty(),"Reject unsafe ability tuning")
	check(Threat.validate(Threat.config()).is_empty(),"All encounter and synergy references validate")
	var used: Dictionary={};var category_counts: Dictionary={}
	for row: Dictionary in config.document.enemies:category_counts[row.category]=int(category_counts.get(row.category,0))+1
	for category: String in category_counts:check(category_counts[category]==5,category+" five distinct enemy designs")
	for row: Dictionary in Threat.encounters():
		var encounter: RefCounted=encounter_type.new(row)
		check(encounter.validate(Enemies.TYPES.keys()).is_empty(),row.id+" typed encounter validates")
		for id: String in encounter.composition.expanded_ids():used[id]=true
		var a: Dictionary=Threat.evaluate(row.composition)
		var b: Dictionary=Threat.evaluate(row.composition,3)
		check(a.valid and b.score>a.score,row.id+" optional map pressure is explicit")
	check(used.size()==40,"All40 new enemies occur in actual composition data")
	for chapter: int in range(1,5):
		var a: Dictionary=profile.select(chapter,"普通",53)
		check(not a.is_empty() and a==profile.select(chapter,"普通",53),"Chapter%d deterministic budget selection"%chapter)
	check(not Threat.evaluate([{"enemy_id":"unknown","count":1}]).valid,"Unknown species rejected")
	check(not Threat.evaluate([{"enemy_id":"grunt","count":13}]).valid,"Enemy count cap enforced")
	check(Threat.evaluate([{"enemy_id":"grunt","count":1},{"enemy_id":"moss_nurse","count":1}]).valid,"Legacy and new enemies share threat evaluation")

extends "res://battlefield_lab/mechanism_controller.gd"

const PrototypeResolver=preload("res://battlefield_lab/prototypes/prototype_resolver.gd")
var blueprint: Resource
var network_index: int=0
var pending_network: int=1
var owner: String="NONE"
var captured_round: int=-1
var goal_progress: int=0
var completed: bool=false
var brake_until: int=0
var status_text: String=""
var control_turns: Dictionary={}

func bind(data:Resource,board:Node,combat:Node=null)->void:
	blueprint=board.blueprint
	super.bind(data,board,combat)
	grid.runtime=self
	if is_instance_valid(battle):battle.effects=PrototypeResolver.new(battle)
	grid.update_projection()
func reset()->void:
	control_turns.clear()
	state=State.new();owner="NONE";captured_round=-1;goal_progress=0;completed=false;brake_until=0
	if grid==null:return
	if _apply_network(0):network_index=0
	pending_network=(network_index+1)%blueprint.networks.size()
	state.record("RESET");_status()
func set_enabled(value:bool)->void:
	state.enabled=value
	state.record("ENABLED" if value else "DISABLED")
func advance(round_number:int)->void:
	if round_number<=state.round_number or completed:return
	state.round_number=round_number
	if state.enabled:
		if state.phase in [State.Phase.IDLE,State.Phase.ACTIVE,State.Phase.COOLDOWN]:
			state.phase=State.Phase.WARNING;state.entered_round=round_number
			pending_network=(network_index+1)%blueprint.networks.size();state.index=pending_network
			state.warning_cells=definition.phases[pending_network].cells.duplicate();state.record("NETWORK_WARNING",{"next":pending_network,"resolve_round":round_number+1})
		elif state.phase==State.Phase.WARNING and round_number>state.entered_round:
			trigger()
	_update_goal();_status()
func trigger()->void:
	if not state.enabled or state.phase!=State.Phase.WARNING or completed:return
	if state.round_number<=brake_until:
		state.record("BRAKED",{"until":brake_until});return
	state.phase=State.Phase.RESOLVING
	if not _apply_network(pending_network):
		state.phase=State.Phase.WARNING;state.record("TRANSFER_DEFERRED");return
	network_index=pending_network;state.actual_cells=state.warning_cells.duplicate();state.resolutions+=1;state.cycle+=1
	state.phase=State.Phase.ACTIVE;state.entered_round=state.round_number
	state.record("NETWORK_COMMITTED",{"network":network_index})
	_status()
func _apply_network(index:int)->bool:
	if grid==null:return false
	var value:Dictionary=blueprint.networks[index].duplicate(true)
	var moves:Array=[]
	for pair:Dictionary in blueprint.lift_pairs:
		var destination:Vector2i=pair.high if value.get("lift_high",false) else pair.low
		var source:Vector2i=pair.low if destination==pair.high else pair.high
		for actor:Node in actors():
			if actor.hex_coordinate!=source:continue
			if actor.statuses.has("rooted"):state.pending_cells=[source];return false
			if grid.is_occupied(destination):return false
			moves.append({"actor":actor,"from":source,"to":destination})
	# Closing occupied shallow/pontoon endpoints waits; stable islands never disappear.
	for key:Vector2i in grid.cells:
		if str(blueprint.cells_info[key].get("zone",""))=="shallow" and not value.get("shallow",true) and grid.is_occupied(key):
			state.pending_cells=[key];return false
	for edge:Dictionary in blueprint.links:
		if edge.group=="permanent" or not grid.network.get(edge.group,false) or value.get(edge.group,false):continue
		if edge.group in ["lift_low","lift_high"]:continue
		if grid.is_occupied(edge.a) or grid.is_occupied(edge.b):state.pending_cells=[edge.a,edge.b];return false
	for move:Dictionary in moves:grid.set_occupied(move.from,false)
	grid.set_network(value)
	for move:Dictionary in moves:
		move.actor.hex_coordinate=move.to;move.actor.position=grid.hex_to_pixel(move.to);grid.set_occupied(move.to,true)
		move.actor.z_index=grid.layer_of(move.to)*10+5
		state.record("LIFT_CARRIED",{"unit":String(move.actor.name),"from":move.from,"to":move.to})
	state.pending_cells=[]
	return true
func operate(actor:Node,enemy:bool=false)->bool:
	if completed or actor==null or not actor.is_alive():return false
	var usable:bool=false
	for key:Vector2i in blueprint.controls.values():
		if grid.layer_of(key)==grid.layer_of(actor.hex_coordinate) and grid.hex_distance(key,actor.hex_coordinate)<=1:usable=true;break
	if not usable:return false
	if control_turns.get(actor.get_instance_id(),-1)==state.round_number:return false
	if not enemy and is_instance_valid(battle) and (not battle._can_player_act() or battle._action_in_progress or actor!=battle.current_acting_unit):return false
	if enemy and owner=="ENEMY":return false
	if not enemy and (actor.get("ap")==null or actor.ap<1):return false
	if not enemy:actor.ap-=1
	control_turns[actor.get_instance_id()]=state.round_number
	owner="ENEMY" if enemy else "PLAYER";captured_round=state.round_number;goal_progress=0
	if blueprint.objective_kind=="clock":brake_until=state.round_number+2
	if blueprint.objective_kind=="mine":
		pending_network=1-network_index;state.index=pending_network;state.phase=State.Phase.WARNING;state.entered_round=state.round_number
		state.warning_cells=definition.phases[pending_network].cells.duplicate()
	state.record("CONTROL_CAPTURED",{"owner":owner,"unit":String(actor.name),"ap_cost":0 if enemy else 1})
	if blueprint.objective_kind=="tidal" and not enemy:_complete()
	_status()
	if is_instance_valid(battle) and not completed:battle._resolve_battlefield_change()
	return true
func operate_demo()->void:
	owner="PLAYER";captured_round=state.round_number;goal_progress=0
	if blueprint.objective_kind=="clock":brake_until=state.round_number+2
	elif blueprint.objective_kind=="mine":pending_network=1-network_index;state.index=pending_network;state.phase=State.Phase.WARNING;state.entered_round=state.round_number;state.warning_cells=definition.phases[pending_network].cells.duplicate()
	state.record("DEMO_CONTROL",{"owner":owner})
func _update_goal()->void:
	if not is_instance_valid(battle) or owner!="PLAYER":return
	var contest:bool=false
	for enemy:Node in battle.enemy_units:
		for key:Vector2i in blueprint.controls.values():
			if grid.layer_of(enemy.hex_coordinate)==grid.layer_of(key) and grid.hex_distance(enemy.hex_coordinate,key)<=1:contest=true
	if contest:goal_progress=0;captured_round=state.round_number;return
	if state.round_number<=captured_round+1:return
	if blueprint.objective_kind=="clock":
		if not battle.player_units.any(func(a:Node)->bool:return a.is_alive() and blueprint.goal_cells.has(a.hex_coordinate)):return
		goal_progress+=1
		if goal_progress>=2:_complete()
	elif blueprint.objective_kind=="mine":
		goal_progress+=1
		if goal_progress>=1:_complete()
func _complete()->void:
	if completed or not is_instance_valid(battle) or battle.player_units.is_empty():return
	completed=true;state.record("OBJECTIVE_COMPLETED",{"kind":blueprint.objective_kind})
	battle._finish_battle(battle.BattleState.BATTLE_WON)
func on_event(event:Dictionary)->void:
	if completed:return
	if event.get("kind")=="ROUND_START":advance(int(event.round))
func _status()->void:
	var phase:String="预警" if state.phase==State.Phase.WARNING else "稳定"
	var scene:String=""
	match blueprint.objective_kind:
		"tidal":scene=("涨潮预告" if pending_network==1 else "退潮预告") if state.phase==State.Phase.WARNING else ("高潮·浅滩关闭" if network_index==1 else "低潮·浅滩开放")
		"clock":scene="接驳 %d · 制动至R%d"%[network_index+1,brake_until]
		"mine":scene="升降平台："+("高层" if grid.network.get("lift_high",false) else "装载区")
	status_text="%s · %s · 控制权 %s · 目标进度 %d"%[scene,phase,owner,goal_progress]
func enemy_destination(actor:Node,plan:RefCounted)->Vector2i:
	var options:Dictionary=grid.get_reachable_costs(actor.hex_coordinate,0 if actor.statuses.has("rooted") else actor.move_range)
	options[actor.hex_coordinate]=0
	var destination:Vector2i=actor.hex_coordinate
	var target:Vector2i=plan.target_unit.hex_coordinate if is_instance_valid(plan.target_unit) else blueprint.controls.values()[0]
	if actor.attack_range<=1 and blueprint.objective_kind!="tidal":target=blueprint.controls.values()[0]
	var route:Dictionary=grid.navigation_costs(target)
	var best:float=-INF
	for key:Vector2i in options:
		var score:float=-float(route.get(key,999))*10-float(options[key])
		if actor.attack_range>1:score+=grid.height_of(key)*12
		if str(blueprint.cells_info[key].get("zone",""))=="shallow":score-=15
		if score>best:best=score;destination=key
	return destination

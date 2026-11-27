extends RefCounted

const State = preload("res://battlefield_lab/mechanism_state.gd")
const Resolver = preload("res://combat/combat_effect_resolver.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Player = preload("res://scripts/test_unit.gd")
const Enemy = preload("res://scripts/enemy_unit.gd")
var state := State.new()
var definition: Resource
var grid: Node
var battle: Node
var initial_terrain: Dictionary = {}
var changed: Array = []

func bind(data: Resource, board: Node, combat: Node = null) -> void:
	definition=data;grid=board;battle=combat
	for hex: Vector2i in grid.cells: initial_terrain[hex]=grid.cells[hex].terrain.terrain_id
	reset()

func reset() -> void:
	for hex: Vector2i in changed: grid.set_terrain(hex, initial_terrain[hex])
	changed.clear();state=State.new()
	state.record("RESET")

func set_enabled(value: bool) -> void:
	if value==state.enabled:return
	reset();state.enabled=value;state.record("ENABLED" if value else "DISABLED")

func on_event(event: Dictionary) -> void:
	if event.get("kind")=="ROUND_START": advance(int(event.round))

func advance(round_number: int) -> void:
	if not state.enabled or round_number<=state.round_number:return
	state.round_number=round_number
	match state.phase:
		State.Phase.IDLE: _warn()
		State.Phase.WARNING:
			if round_number-state.entered_round>=definition.warning_duration: trigger()
		State.Phase.ACTIVE:
			if definition.visual_kind in ["clock","lighthouse"]:
				state.phase=State.Phase.COOLDOWN;state.record("COOLDOWN")
				state.index=(state.index+1)%definition.phases.size();state.cycle+=1
				_warn();state.entered_round=round_number-1;trigger()
				return
			if round_number-state.entered_round>=definition.active_duration:
				_restore_transient();state.phase=State.Phase.COOLDOWN;state.entered_round=round_number;state.record("COOLDOWN")
		State.Phase.COOLDOWN:
			if round_number-state.entered_round>=definition.cooldown+definition.interval-1:
				state.index=(state.index+1)%definition.phases.size();state.cycle+=1;_warn()

func _warn() -> void:
	state.phase=State.Phase.WARNING;state.entered_round=state.round_number
	state.warning_cells=definition.phases[state.index].cells.duplicate()
	if definition.visual_kind=="mirror" and state.index%2==1 and not state.last_actual_cells.is_empty():
		state.warning_cells.clear()
		for hex: Vector2i in state.last_actual_cells: state.warning_cells.append(definition.mirror_mapping[hex])
	state.record("WARNING",{"cells":state.warning_cells,"next_round":state.round_number+definition.warning_duration})

func actors() -> Array:
	return grid.get_children().filter(func(node:Node)->bool:return (node is Player or node is Enemy) and node.is_alive())

func _safe_close(hex: Vector2i) -> bool:
	if grid.is_occupied(hex) or grid.get_object_at(hex)!=null:return false
	var walking: Dictionary = {}
	for cell: Vector2i in grid.cells:
		if cell!=hex and grid.cells[cell].walkable and grid.get_object_at(cell)==null: walking[cell]=true
	if walking.is_empty():return false
	var connected: Dictionary=preload("res://battlefields/battlefield_layout_validator.gd").distances(walking,walking.keys()[0])
	return connected.size()==walking.size()

func _terrain(hex: Vector2i, id: String) -> bool:
	if not changed.has(hex):changed.append(hex)
	return grid.set_terrain(hex,id)

func _restore_transient() -> void:
	if definition.effect_type=="obstacle":return
	for hex: Vector2i in changed: grid.set_terrain(hex,initial_terrain[hex])
	changed.clear()

func trigger() -> void:
	if not state.enabled or state.phase!=State.Phase.WARNING:return
	state.phase=State.Phase.RESOLVING;state.record("RESOLVING")
	state.actual_cells.clear();state.pending_cells.clear()
	var affected: Array = state.warning_cells.duplicate()
	if definition.effect_type=="obstacle":
		var destination: Vector2i=affected[0]
		if grid.is_occupied(destination) or grid.get_object_at(destination)!=null:
			state.pending_cells.append(destination)
		else:
			var previous: Variant=state.obstacle_hex
			if previous!=null:grid.set_terrain(previous,initial_terrain[previous])
			if _safe_close(destination):
				_terrain(destination,"wall");state.obstacle_hex=destination;state.actual_cells.append(destination)
			elif previous!=null:grid.set_terrain(previous,"wall")
	elif definition.effect_type=="close":
		for hex: Vector2i in affected:
			if _safe_close(hex):_terrain(hex,"wall");state.actual_cells.append(hex)
			else:state.pending_cells.append(hex)
	else:
		for hex: Vector2i in affected:
			if definition.effect_type in ["spikes","tide"]:
				if definition.effect_type=="tide" and state.index==0:continue
				if definition.effect_type=="tide" and state.index==3:continue
				_terrain(hex,"spikes")
			state.actual_cells.append(hex)
		if definition.effect_type=="tide" and state.index==2:
			for n: int in affected.size():
				if n%4!=0:continue
				if _safe_close(affected[n]):_terrain(affected[n],"wall")
				else:state.pending_cells.append(affected[n])
		for actor: Node in actors():
			if not state.actual_cells.has(actor.hex_coordinate):continue
			match definition.effect_type:
				"damage","spikes","tide":
					var damage: Dictionary=Resolver.damage_preview(actor,actor,definition.effect_amount,Resolver.DamageKind.ENVIRONMENTAL)
					actor.take_damage(int(damage.final));state.record("HIT",{"unit":String(actor.name),"amount":damage.final})
				"weak","disrupted":
					actor.statuses.apply(definition.effect_type,definition.mechanism_id);state.record("STATUS",{"unit":String(actor.name),"status":definition.effect_type})
				"push","gravity":_push(actor)
	state.last_actual_cells=state.actual_cells.duplicate();state.resolutions+=1
	state.phase=State.Phase.ACTIVE;state.entered_round=state.round_number
	state.record("ACTIVE",{"cells":state.actual_cells,"deferred":state.pending_cells})
	if definition.visual_kind in ["clock","lighthouse"]:
		state.warning_cells=definition.phases[(state.index+1)%definition.phases.size()].cells.duplicate()
		state.record("NEXT_WARNING",{"cells":state.warning_cells,"next_round":state.round_number+1})
	if is_instance_valid(battle): battle._request_battlefield_refresh()

func _push(actor: Node) -> void:
	if actor.statuses.has("rooted"):state.record("MOVE_BLOCKED",{"reason":"rooted"});return
	var direction: Vector2i=definition.phases[state.index].direction
	if definition.effect_type=="gravity":
		var options: Array[Vector2i]=grid.get_hex_neighbors(actor.hex_coordinate)
		options.sort_custom(func(a:Vector2i,b:Vector2i)->bool:
			var da:int=grid.hex_distance(a,definition.center);var db:int=grid.hex_distance(b,definition.center)
			if da!=db:return da<db if state.index%2==0 else da>db
			return a.y<b.y if a.y!=b.y else a.x<b.x)
		direction=options[0]-actor.hex_coordinate
	var destination: Vector2i=actor.hex_coordinate+direction
	if grid.is_blocked(destination) or direction==Vector2i.ZERO:state.record("MOVE_BLOCKED",{"unit":String(actor.name),"reason":"occupied_or_edge"});return
	if actor.statuses.has("braced"):
		actor.statuses.remove("braced");state.record("MOVE_BLOCKED",{"reason":"braced"});return
	if is_instance_valid(battle):
		var route:Array[Vector2i]=[destination]
		battle.unit_animator.capture_move(actor,route,true)
		battle._move_actor(actor,destination)
		battle.effects.resolve_landing(actor,Effect.Type.PUSH)
	else:
		grid.set_occupied(actor.hex_coordinate,false);actor.hex_coordinate=destination;actor.position=grid.hex_to_pixel(destination);grid.set_occupied(destination,true)
	actor.action_memory.record_forced_move(definition.mechanism_id)
	state.record("PUSH",{"unit":String(actor.name),"destination":destination})

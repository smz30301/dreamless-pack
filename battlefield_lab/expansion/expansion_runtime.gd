extends "res://battlefield_lab/mechanism_controller.gd"

const MapResolver = preload("res://battlefield_lab/expansion/expansion_resolver.gd")
const Objectives = preload("res://battlefield_lab/expansion/expansion_objectives.gd")
const Optics = preload("res://battlefield_lab/expansion/expansion_optics.gd")
const SpecialRules = preload("res://characters/special/special_rule_resolver.gd")
const Traits = preload("res://traits/trait_resolver.gd")
var blueprint: Resource
var network_index: int = 0
var pending_network: int = 0
var selected_interaction: String = ""
var interaction_states: Dictionary = {}
var objective_progress: Dictionary = {}
var closed_cells: Array = []
var los_cells: Array = []
var beam_path: Array[Vector2i] = []
var beam_preview_path: Array[Vector2i] = []
var revealed_cells: Array = []
var completed: bool = false
var ended: bool = false
var status_text: String = ""
var last_environment_round: int = -1
var control_turns: Dictionary = {}
var initial_positions: Dictionary = {}
var echo_until: int = -1
var echo_hex: Vector2i = Vector2i.ZERO
var echo_applied_round: int = -1
var goal_evaluation_queued: bool = false

func bind(data: Resource, board: Node, combat: Node = null) -> void:
	blueprint = board.blueprint; grid = board; battle = combat; grid.runtime = self
	for actor: Node in actors(): initial_positions[actor.get_instance_id()] = {"actor":weakref(actor),"hex":actor.hex_coordinate}
	super.bind(data, board, combat)
	if is_instance_valid(battle): battle.effects = MapResolver.new(battle)
	grid.update_projection()

func reset() -> void:
	state = State.new(); completed = false; ended = false; last_environment_round = -1
	network_index = 0; pending_network = 0; control_turns.clear(); interaction_states.clear()
	closed_cells.clear(); los_cells.clear(); beam_path.clear(); beam_preview_path.clear(); revealed_cells.clear(); echo_until = -1; echo_applied_round = -1
	objective_progress = {"captured_round":-1,"hold":0,"rescued":0,"cargo_index":0,"picked_up":false,"completed":false}
	if grid == null: return
	for row: Dictionary in blueprint.interactions:
		var item: Dictionary = row.duplicate(true)
		item.merge({"owner":"NONE","value":0,"destroyed":false,"disabled":false,"used":false,"last_round":-1,"applied_owner":"NONE","applied_value":0,"applied_used":false,"applied_disabled":false,"applied_round":-1}, true)
		interaction_states[str(row.id)] = item
	grid.reset_objectives()
	for record: Dictionary in initial_positions.values():
		var actor: Node = record.actor.get_ref()
		if is_instance_valid(actor) and actor.is_alive(): grid.set_occupied(actor.hex_coordinate, false)
	for record: Dictionary in initial_positions.values():
		var actor: Node = record.actor.get_ref()
		if is_instance_valid(actor) and actor.is_alive():
			actor.hex_coordinate = record.hex; actor.position = grid.hex_to_pixel(record.hex); grid.set_occupied(record.hex, true)
	grid.closed_cells = []; grid.los_cells = []; grid.set_network(blueprint.networks[0])
	if blueprint.objective_data.has("route") and not blueprint.objective_data.route.is_empty(): objective_progress.escort_hex = blueprint.objective_data.route[0]
	update_beams()
	state.record("RESET"); _status()

func set_enabled(value: bool) -> void:
	state.enabled = value; state.record("ENABLED" if value else "DISABLED"); _status()

func on_event(event: Dictionary) -> void:
	if event.get("kind") == "BATTLE_END": ended = true; state.warning_cells.clear()
	for id: String in interaction_states:
		var item: Dictionary = interaction_states[id]
		if int(item.get("hp",0)) > 0 and not item.destroyed:
			var object: Node = grid.get_object_at(item.hex)
			if is_instance_valid(object): item.hp = object.hp
	if event.get("kind") == "ROUND_START": advance(int(event.round))
	else: Objectives.evaluate(self, false)

func on_actor_moved(_actor: Node) -> void:
	if goal_evaluation_queued: return
	goal_evaluation_queued = true; _after_movement.call_deferred()

func _after_movement() -> void:
	goal_evaluation_queued = false
	if is_instance_valid(grid): grid.update_projection()
	Objectives.evaluate(self, false)

func advance(round_number: int) -> void:
	if completed or ended or round_number <= state.round_number: return
	state.round_number = round_number
	if state.enabled:
		if state.phase == State.Phase.IDLE: _plan_phase(0)
		elif state.phase == State.Phase.WARNING: trigger()
		elif state.phase == State.Phase.ACTIVE: _plan_phase((state.index + 1) % blueprint.phase_effects.size())
	Objectives.evaluate(self, true); _status()

func _plan_phase(index: int) -> void:
	state.index = index; pending_network = index % blueprint.networks.size()
	state.phase = State.Phase.WARNING; state.entered_round = state.round_number
	_refresh_telegraph()
	state.record("WARNING", {"phase":index,"resolve_round":state.round_number + 1})

func planned_effects() -> Dictionary:
	var phase: Dictionary = blueprint.phase_effects[state.index].duplicate(true)
	var closing: Array = phase.get("close",[]).duplicate()
	var sight: Array = phase.get("los",[]).duplicate()
	for id: String in blueprint.map_rules.get("locks",{}):
		if not interaction_states.has(id): continue
		var item: Dictionary = interaction_states[id]
		for key: Vector2i in blueprint.map_rules.locks[id]:
			if item.destroyed or (item.get("open_only",false) and int(item.value)%2 == 1): closing.erase(key); sight.erase(key)
			elif int(item.value)%2 == 1:
				if closing.has(key): closing.erase(key); sight.erase(key)
				else: closing.append(key); sight.append(key)
	phase.close = closing; phase.los = sight
	for item: Dictionary in interaction_states.values():
		if not item.get("open_only",false) or int(item.value)%2 == 0: continue
		for target: String in item.get("targets",[]):
			for key: Vector2i in blueprint.map_rules.get("locks",{}).get(target,[]): closing.erase(key); sight.erase(key)
	var pushing: Dictionary = phase.get("push",{}).duplicate()
	for id: String in blueprint.map_rules.get("valve_routes",{}):
		if interaction_states.has(id) and int(interaction_states[id].value)%2 == 1:
			for key: Vector2i in blueprint.map_rules.valve_routes[id]:
				if pushing.has(key): pushing[key] = -pushing[key]
	phase.push = pushing
	if blueprint.mechanic_kind == "pulse":
		var disabled: int = 0
		for item: Dictionary in interaction_states.values():
			if item.kind == "disable" and item.disabled: disabled += 1
		for key: Vector2i in blueprint.map_rules.get("core_defense_cells",[]):
			if disabled >= 2: closing.erase(key); sight.erase(key)
			elif not closing.has(key): closing.append(key); sight.append(key)
		phase.rays = phase.get("rays",[]).filter(func(ray: Dictionary) -> bool: return not interaction_states.get(ray.get("relay_id",""),{}).get("disabled",false))
	if blueprint.mechanic_kind == "throne":
		var throne: Dictionary = interaction_states.get(blueprint.map_rules.get("throne_control","throne"),{})
		if not throne.is_empty() and throne.owner == "PLAYER" and team_near(throne.hex,false) and not team_near(throne.hex,true):
			phase.rays = phase.get("rays",[]).filter(func(ray: Dictionary) -> bool: return str(ray.get("turret_id","")) != str(blueprint.map_rules.get("suppressed_side","west")))
	if blueprint.mechanic_kind == "crane":
		var positions: Array = blueprint.map_rules.get("cargo_positions",[])
		var control: Dictionary = interaction_states.get(blueprint.map_rules.get("cargo_control","crane_control"),{})
		var position: int = int(control.value) if control.get("used",false) else state.index
		if not positions.is_empty():
			position = posmod(position,positions.size()); phase.cargo_index = position
			for key: Vector2i in positions[position]:
				if not closing.has(key): closing.append(key)
				if not sight.has(key): sight.append(key)
			phase.obstacles = positions[position].duplicate()
			var switching: Dictionary = phase.get("network",{}).duplicate()
			for link: Dictionary in blueprint.map_rules.get("cargo_links",[]): switching[link.group] = int(link.index) == position
			phase.network = switching
	return phase

func _refresh_telegraph() -> void:
	state.warning_cells = definition.phases[state.index].cells.duplicate()
	var phase: Dictionary = planned_effects()
	for key: Vector2i in phase.get("close",[]) + phase.get("los",[]) + phase.get("push",{}).keys():
		if not state.warning_cells.has(key): state.warning_cells.append(key)
	beam_preview_path = Optics.trace(self,true)

func trigger() -> void:
	if completed or ended or not state.enabled or state.phase != State.Phase.WARNING or last_environment_round == state.round_number: return
	if is_instance_valid(battle) and state.round_number <= state.entered_round: return
	var phase: Dictionary = planned_effects()
	if not _apply_structure(phase):
		state.record("STRUCTURE_DEFERRED", {"cells":state.pending_cells}); return
	last_environment_round = state.round_number; network_index = pending_network
	state.phase = State.Phase.RESOLVING; state.actual_cells = state.warning_cells.duplicate()
	for actor: Node in actors().duplicate():
		if completed or ended: break
		if not is_instance_valid(actor) or not actor.is_alive(): continue
		var direction: Vector2i = phase.get("push", {}).get(actor.hex_coordinate, Vector2i.ZERO)
		if direction != Vector2i.ZERO: environmental_push(actor, direction)
	for ray: Dictionary in phase.get("rays", []):
		if completed or ended: break
		for key: Vector2i in ray_cells(ray):
			if completed or ended: break
			for actor: Node in actors().duplicate():
				if completed or ended: break
				if is_instance_valid(actor) and actor.is_alive() and actor.hex_coordinate == key:
					var damage: int = int(Resolver.damage_preview(actor, actor, int(ray.get("damage",2)), Resolver.DamageKind.ENVIRONMENTAL).final)
					actor.take_damage(damage); state.record("RAY_HIT", {"unit":String(actor.name),"damage":damage})
	for id: String in phase.get("pulse",[]):
		if interaction_states.has(id) and not interaction_states[id].applied_disabled:
			state.record("NEURAL_PULSE", {"id":id,"route":blueprint.map_rules.get("pulse_routes",{}).get(id,[])})
	state.resolutions += 1; state.cycle += 1
	state.last_actual_cells = state.actual_cells.duplicate()
	state.record("ENVIRONMENT_RESOLVED", {"phase":state.index,"round_id":last_environment_round})
	update_beams()
	if not completed and not ended:
		if blueprint.mechanic_kind == "lockdown": state.phase = State.Phase.ACTIVE; state.entered_round = state.round_number
		else: _plan_phase((state.index + 1) % blueprint.phase_effects.size())
	_status()
	if is_instance_valid(battle): battle._request_battlefield_refresh()

func _apply_structure(phase: Dictionary) -> bool:
	var next_closed: Array = phase.get("close", []).duplicate()
	var next_los: Array = phase.get("los", []).duplicate()
	var next_network: Dictionary = blueprint.networks[pending_network].duplicate(true)
	next_network.merge(phase.get("network", {}), true)
	if blueprint.mechanic_kind == "dual_altars":
		var both: bool = true
		for id: String in blueprint.map_rules.get("gates", {}):
			var owned: bool = interaction_states[id].owner == "PLAYER"
			next_network[blueprint.map_rules.gates[id]] = owned; both = both and owned
		next_network["central"] = both
	if blueprint.mechanic_kind == "pulse":
		for id: String in blueprint.map_rules.get("gates",{}): next_network[blueprint.map_rules.gates[id]] = bool(interaction_states[id].disabled) or phase.get("pulse",[]).has(id)
	for key: Vector2i in next_closed:
		if grid.is_occupied(key): state.pending_cells = [key]; return false
	for edge: Dictionary in blueprint.links:
		if edge.group == "permanent" or not grid.network.get(edge.group,false) or next_network.get(edge.group,false): continue
		if grid.is_occupied(edge.a) or grid.is_occupied(edge.b): state.pending_cells = [edge.a,edge.b]; return false
	for id: String in blueprint.map_rules.get("auto_lenses",[]):
		if interaction_states.has(id) and interaction_states[id].owner == "NONE":
			var rotating: Dictionary = interaction_states[id]
			rotating.value = (int(rotating.value) + 1) % maxi(2,int(rotating.get("options",3)))
	for item: Dictionary in interaction_states.values():
		item.applied_owner = item.owner; item.applied_value = item.value
		item.applied_disabled = item.disabled
		item.applied_used = item.used; item.applied_round = item.last_round
		if item.kind == "echo" and item.used and int(item.last_round) > echo_applied_round:
			echo_applied_round = int(item.last_round); echo_hex = item.echo
			echo_until = state.round_number + maxi(1,int(blueprint.map_rules.get("echo_rounds",2))) - 1
			state.record("ECHO_APPLIED", {"hex":echo_hex,"until_round":echo_until})
	closed_cells = next_closed; los_cells = next_los; state.pending_cells.clear()
	grid.closed_cells = next_closed.duplicate(); grid.los_cells = next_los.duplicate(); grid.set_network(next_network)
	return true

func environmental_push(actor: Node, direction: Vector2i) -> bool:
	if actor.statuses.has("rooted") or blueprint.map_rules.get("anchors", []).has(actor.hex_coordinate): return false
	if SpecialRules.forced_move_immune(actor, Effect.Type.PUSH): return false
	if actor.statuses.has("braced"): actor.statuses.remove("braced"); return false
	if Traits.modifier(actor, "forced_distance_reduction", {}) > 0: return false
	var origin: Vector2i = actor.hex_coordinate
	var destination: Vector2i = origin + direction
	var explicit_fall: bool = false
	for edge: Dictionary in blueprint.fall_edges:
		if edge.from == origin and edge.direction == direction: destination = edge.to; explicit_fall = true; break
	if grid.is_blocked(destination): return false
	if not explicit_fall and (grid.layer_of(origin) != grid.layer_of(destination) or not grid.movement_neighbors(origin).has(destination)): return false
	if is_instance_valid(battle):
		battle._move_actor(actor, destination); battle.effects.resolve_landing(actor, Effect.Type.PUSH)
	else:
		grid.set_occupied(origin, false); actor.hex_coordinate = destination; actor.position = grid.hex_to_pixel(destination); grid.set_occupied(destination, true)
	state.record("ENVIRONMENT_MOVE", {"unit":String(actor.name),"from":origin,"to":destination})
	actor.action_memory.record_forced_move(definition.mechanism_id)
	return true

func ray_cells(ray: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var key: Vector2i = ray.from
	var direction: Vector2i = ray.direction
	for step: int in int(ray.get("length",16)):
		key += direction
		if not grid.cells.has(key) or grid.cells[key].terrain.blocks_los or los_cells.has(key): break
		var object: Node = grid.get_object_at(key)
		if object != null and object.blocks_los: break
		result.append(key)
	return result

func available_interactions(actor: Node) -> Array:
	var result: Array = []
	if not is_instance_valid(actor) or not actor.is_alive(): return result
	for row: Dictionary in interaction_states.values():
		if row.destroyed: continue
		if grid.layer_of(row.hex) == grid.layer_of(actor.hex_coordinate) and grid.hex_distance(row.hex, actor.hex_coordinate) <= 1: result.append(row)
	return result

func operate(actor: Node, enemy: bool = false) -> bool:
	var choices: Array = available_interactions(actor)
	if not selected_interaction.is_empty():
		choices = choices.filter(func(row: Dictionary) -> bool: return str(row.id) == selected_interaction)
	if choices.is_empty(): return false
	return interact(actor, str(choices[0].id), enemy)

func interact(actor: Node, id: String, enemy: bool = false) -> bool:
	if completed or ended or not interaction_states.has(id) or not is_instance_valid(actor) or not actor.is_alive(): return false
	var item: Dictionary = interaction_states[id]
	if item.kind in ["rescue","chain"] and (enemy or item.used): return false
	if item.kind == "pickup" and (enemy or bool(objective_progress.picked_up)): return false
	if item.kind == "transport" and (actor.statuses.has("rooted") or grid.is_blocked(item.destination) or item.destination == actor.hex_coordinate): return false
	if not available_interactions(actor).any(func(row: Dictionary) -> bool: return str(row.id) == id): return false
	if control_turns.get(str(actor.get_instance_id()) + ":" + id, -1) == state.round_number: return false
	if enemy:
		if not bool(item.get("enemy_usable",true)) or (item.owner == "ENEMY" and item.kind != "transport"): return false
	else:
		if actor.get("ap") == null or actor.ap < 1: return false
		if is_instance_valid(battle) and (not battle._can_player_act() or battle._action_in_progress or battle.current_acting_unit != actor): return false
	if not enemy: actor.ap -= 1
	item.owner = "ENEMY" if enemy else "PLAYER"; item.value = (int(item.value) + 1) % maxi(2, int(item.get("options",2)))
	if enemy and blueprint.mechanic_kind == "pressure": item.value = 0
	item.used = true; item.last_round = state.round_number
	control_turns[str(actor.get_instance_id()) + ":" + id] = state.round_number
	state.record("INTERACTION", {"id":id,"unit":String(actor.name),"owner":item.owner,"value":item.value})
	if item.kind == "pickup":
		objective_progress.picked_up = true; objective_progress.carrier_id = int(actor.get_instance_id())
	elif item.kind == "rescue": objective_progress.rescued = int(objective_progress.rescued) + 1
	elif item.kind == "disable": item.disabled = not enemy
	elif item.kind == "transport":
		if is_instance_valid(battle):
			battle._move_actor(actor, item.destination); battle.effects.resolve_landing(actor, Effect.Type.MOVE_SELF)
		else:
			grid.set_occupied(actor.hex_coordinate,false);actor.hex_coordinate=item.destination;actor.position=grid.hex_to_pixel(item.destination);grid.set_occupied(item.destination,true)
		state.record("TRANSPORT", {"id":id,"unit":String(actor.name),"destination":item.destination})
	_refresh_telegraph()
	if blueprint.mechanic_kind == "dual_altars":
		state.record("CONTROL_NETWORK_PENDING", {"resolve_round":state.round_number + 1})
	Objectives.evaluate(self, false); _status()
	if is_instance_valid(battle) and not completed: battle._resolve_battlefield_change()
	return true

func operate_demo() -> void:
	if ended or interaction_states.is_empty(): return
	var id: String = selected_interaction if interaction_states.has(selected_interaction) else str(interaction_states.keys()[0])
	var item: Dictionary = interaction_states[id]
	item.owner = "PLAYER"; item.value = (int(item.value) + 1) % maxi(2, int(item.get("options",2))); item.used = true
	if item.kind == "disable": item.disabled = not bool(item.disabled)
	item.last_round = state.round_number; _refresh_telegraph()
	if blueprint.mechanic_kind == "dual_altars": state.record("CONTROL_NETWORK_PENDING", {"resolve_round":state.round_number + 1})
	state.record("DEMO_INTERACTION", {"id":id,"value":item.value}); _status()

func on_target_destroyed(id: String) -> void:
	if not interaction_states.has(id): return
	interaction_states[id].destroyed = true; interaction_states[id].hp = 0
	_refresh_telegraph()
	state.record("TARGET_DESTROYED", {"id":id}); Objectives.evaluate(self, false); _status()

func team_near(key: Vector2i, enemy: bool) -> bool:
	if not is_instance_valid(battle): return false
	for actor: Node in battle.enemy_units if enemy else battle.player_units:
		if is_instance_valid(actor) and actor.is_alive() and grid.layer_of(actor.hex_coordinate) == grid.layer_of(key) and grid.hex_distance(actor.hex_coordinate, key) <= 1: return true
	return false

func objective_complete() -> bool: return completed

func update_beams() -> void:
	beam_path = Optics.trace(self,false); beam_preview_path = Optics.trace(self,true)
	for key: Vector2i in beam_path:
		if not revealed_cells.has(key): revealed_cells.append(key)
	if is_instance_valid(grid): grid.update_projection()

func is_revealed(key: Vector2i) -> bool:
	if not is_instance_valid(battle): return true
	if not blueprint.map_rules.get("fog_cells",[]).has(key) or revealed_cells.has(key): return true
	if is_instance_valid(battle):
		for actor: Node in battle.player_units:
			if actor.is_alive() and grid.layer_of(key) == grid.layer_of(actor.hex_coordinate) and grid.hex_distance(key,actor.hex_coordinate) <= 2: return true
	return false

func finish_objective() -> void:
	if completed or ended or not is_instance_valid(battle) or battle.player_units.is_empty(): return
	if not battle.player_units.any(func(actor: Node) -> bool: return is_instance_valid(actor) and actor.is_alive()): return
	completed = true; objective_progress.completed = true
	state.record("OBJECTIVE_COMPLETED", {"kind":blueprint.objective_data.get("kind", "")})
	battle._finish_battle(battle.BattleState.BATTLE_WON)

func enemy_action(actor: Node, plan: RefCounted) -> bool:
	var role: String = str(actor.get_meta("map_role", "fighter"))
	var destination: Vector2i = _enemy_target(actor, plan)
	var navigation: Dictionary = grid.navigation_costs(destination)
	for row: Dictionary in available_interactions(actor):
		if row.kind == "transport" and int(navigation.get(row.destination,9999)) < int(navigation.get(actor.hex_coordinate,9999)):
			if interact(actor,str(row.id),true): return true
	if role in ["operator", "guard", "worker"]:
		for row: Dictionary in available_interactions(actor):
			if row.kind == "transport": continue
			if interact(actor, str(row.id), true): return true
	if not plan.is_movement(): return false
	plan.target_hex = enemy_destination(actor, plan)
	return false

func _enemy_target(actor: Node, plan: RefCounted) -> Vector2i:
	var target: Vector2i = actor.hex_coordinate
	if is_instance_valid(plan.target_unit): target = plan.target_unit.hex_coordinate
	elif not blueprint.goal_cells.is_empty(): target = blueprint.goal_cells[0]
	var role: String = str(actor.get_meta("map_role", "fighter"))
	if role in ["operator", "guard"] and not interaction_states.is_empty():
		var ids: Array = interaction_states.keys(); ids.sort()
		var index: int = posmod(actor.stable_order, ids.size())
		target = interaction_states[ids[index]].hex
	if blueprint.mechanic_kind == "pheromone" and role in ["worker", "patrol", "scout"]:
		var routes: Dictionary = blueprint.map_rules.get("pheromone_routes", {})
		var active: String = str(routes.keys()[network_index % routes.size()]) if not routes.is_empty() else ""
		var latest: int = -1
		for id: String in routes:
			if interaction_states.has(id) and interaction_states[id].applied_used and not interaction_states[id].destroyed:
				if int(interaction_states[id].applied_round) >= latest: latest = int(interaction_states[id].applied_round); active = id
		if not active.is_empty() and not interaction_states[active].destroyed:
			var route: Array = routes[active]
			if not route.is_empty(): target = route[0] if int(interaction_states[active].applied_value) % 2 == 1 else route[-1]
	if blueprint.mechanic_kind == "echo" and role in ["patrol", "scout"] and state.round_number <= echo_until: target = echo_hex
	if str(blueprint.objective_data.get("kind","")) == "escort" and role in ["guard","scout"]:
		var route: Array = blueprint.objective_data.get("route",[])
		if not route.is_empty(): target = route[mini(int(objective_progress.cargo_index)+1,route.size()-1)]
	return target

func enemy_destination(actor: Node, plan: RefCounted) -> Vector2i:
	var target: Vector2i = _enemy_target(actor,plan)
	var navigation: Dictionary = grid.navigation_costs(target)
	var options: Dictionary = grid.get_reachable_costs(actor.hex_coordinate, 0 if actor.statuses.has("rooted") else actor.move_range)
	options[actor.hex_coordinate] = 0
	var best: Vector2i = actor.hex_coordinate; var score: float = -INF
	for key: Vector2i in options:
		var value: float = -float(navigation.get(key,9999)) * 10 - float(options[key])
		if state.warning_cells.has(key): value -= 12
		if actor.attack_range > 1: value += grid.height_of(key) * 5 + (2 if grid.is_cover(key) else 0)
		if value > score: score = value; best = key
	return best

func _status() -> void:
	var upcoming: String = str(blueprint.phase_effects[state.index].get("label","环境变化")) if blueprint != null else "环境变化"
	var schedule: String = "第%d轮结算" % (state.entered_round + 1) if state.enabled else "机关已关闭；恢复后继续预警"
	status_text = "第%d轮 · 已结算%d次\n下一步：%s（%s）\n目标：%s" % [state.round_number, state.resolutions, upcoming, schedule, objective_summary()]

func objective_summary() -> String:
	if blueprint.battle_mode == "annihilation": return "击败全部敌人"
	var config: Dictionary = blueprint.objective_data
	var targets: Array = config.get("targets",[])
	var count: int = 0
	for id: String in targets:
		if interaction_states.has(id) and interaction_states[id].destroyed: count += 1
	match str(config.get("kind","")):
		"dual_hold": return "同时控制双祭坛，并完整保持一轮（保持%d/%d）" % [int(objective_progress.hold),int(config.get("hold_rounds",1))]
		"destroy": return "关键节点破坏 %d/%d" % [count,int(config.get("required",targets.size()))]
		"extract": return "遗物已取得，携带者需抵达出口" if objective_progress.picked_up else "取得墓室遗物并携带撤离"
		"rescue_escape": return "救援 %d/%d；随后抵达撤离点" % [int(objective_progress.rescued),int(config.get("required",2))]
		"escort": return "物资护送 %d/%d；需友方伴随且前路无敌人阻拦" % [int(objective_progress.cargo_index),maxi(0,config.get("route",[]).size()-1)]
		"beacon": return "让灯塔光束实际照中两个信号镜"
		"pulse_reach": return "中继关闭 %d/%d；随后抵达脑核" % [int(objective_progress.get("disabled",0)),int(config.get("required",2))]
		"chains_escape": return "固定链解除 %d/%d；保持航道畅通并撤离" % [int(objective_progress.get("chains",0)),int(config.get("required",2))]
		"align_hold": return "将光束引至星井并完整保持一轮（%d/%d）" % [int(objective_progress.hold),int(config.get("hold_rounds",1))]
		_: return blueprint.objective_text

extends RefCounted

static func evaluate(runtime: RefCounted, round_tick: bool) -> void:
	if runtime.completed or runtime.ended or not is_instance_valid(runtime.battle) or runtime.blueprint.battle_mode != "objective": return
	if runtime.battle.player_units.is_empty(): return
	var config: Dictionary = runtime.blueprint.objective_data
	var kind: String = str(config.get("kind", ""))
	var targets: Array = config.get("targets", [])
	var progress: Dictionary = runtime.objective_progress
	match kind:
		"dual_hold":
			var ready: bool = not targets.is_empty()
			var contested: bool = false
			for id: String in targets:
				var item: Dictionary = runtime.interaction_states[id]
				ready = ready and item.owner == "PLAYER" and runtime.team_near(item.hex, false)
				contested = contested or runtime.team_near(item.hex, true)
			_hold(runtime, ready, contested, round_tick)
		"destroy":
			var count: int = 0
			for id: String in targets:
				if runtime.interaction_states[id].destroyed: count += 1
			progress.destroyed = count
			if count >= int(config.get("required", targets.size())): runtime.finish_objective()
		"extract":
			if not bool(progress.picked_up): return
			var carrier: Node = null
			for actor: Node in runtime.battle.player_units:
				if int(actor.get_instance_id()) == int(progress.get("carrier_id",-1)) and actor.is_alive(): carrier = actor; break
			if carrier == null:
				progress.picked_up = false; progress.carrier_id = -1
				for id: String in targets:
					if runtime.interaction_states.has(id): runtime.interaction_states[id].used = false
			elif config.get("exit_cells",[]).has(carrier.hex_coordinate): runtime.finish_objective()
		"rescue_escape":
			if int(progress.rescued) >= int(config.get("required",2)) and _player_in(runtime,config.get("exit_cells",[])): runtime.finish_objective()
		"escort":
			var route: Array = config.get("route",[])
			if route.is_empty(): return
			var index: int = int(progress.cargo_index)
			progress.escort_hex = route[index]
			if not round_tick or int(progress.get("escort_round",-1)) == runtime.state.round_number: return
			progress.escort_round = runtime.state.round_number
			if index + 1 >= route.size(): runtime.finish_objective(); return
			var next: Vector2i = route[index + 1]
			if not runtime.team_near(route[index],false) or runtime.team_near(next,true) or runtime.team_near(route[index],true): return
			if not runtime.grid.movement_neighbors(route[index]).has(next) or not runtime.grid.cells[next].walkable or runtime.grid.get_object_at(next) != null: return
			progress.cargo_index = index + 1; progress.escort_hex = next
			runtime.state.record("ESCORT_PROGRESS",{"index":index+1,"hex":next})
			if index + 2 >= route.size(): runtime.finish_objective()
		"beacon":
			var signals: Array = config.get("signal_cells",[])
			var hits: int = 0
			for key: Vector2i in signals:
				if runtime.beam_path.has(key): hits += 1
			progress.signals = hits
			if hits >= int(config.get("required",2)): runtime.finish_objective()
		"pulse_reach":
			var disabled: int = 0
			for id: String in targets:
				if runtime.interaction_states[id].applied_disabled: disabled += 1
			progress.disabled = disabled
			if disabled >= int(config.get("required",2)) and _player_in(runtime,config.get("exit_cells",[])): runtime.finish_objective()
		"chains_escape":
			var unchained: int = 0
			for id: String in targets:
				if runtime.interaction_states[id].used: unchained += 1
			progress.chains = unchained
			var clear: bool = true
			for key: Vector2i in config.get("channel_cells",[]):
				if runtime.closed_cells.has(key) or not runtime.grid.cells[key].walkable: clear = false
			if unchained >= int(config.get("required",2)) and clear and _player_in(runtime,config.get("exit_cells",[])): runtime.finish_objective()
		"align_hold":
			var aligned: bool = not targets.is_empty()
			var contested: bool = false
			for id: String in targets:
				var item: Dictionary = runtime.interaction_states[id]
				aligned = aligned and runtime.beam_path.has(item.hex) and item.applied_owner == "PLAYER"
				contested = contested or runtime.team_near(item.hex,true)
			for key: Vector2i in config.get("signal_cells",[]): aligned = aligned and runtime.beam_path.has(key)
			_hold(runtime,aligned,contested,round_tick)

static func _player_in(runtime: RefCounted, keys: Array) -> bool:
	for actor: Node in runtime.battle.player_units:
		if actor.is_alive() and keys.has(actor.hex_coordinate): return true
	return false

static func _hold(runtime: RefCounted, ready: bool, contested: bool, round_tick: bool) -> void:
	var progress: Dictionary = runtime.objective_progress
	if contested or not ready:
		progress.captured_round = -1 if not ready else runtime.state.round_number
		progress.hold = 0
		return
	if int(progress.captured_round) < 0:
		progress.captured_round = runtime.state.round_number
		return
	if not round_tick or runtime.state.round_number <= int(progress.captured_round) + 1: return
	progress.hold = int(progress.hold) + 1
	if int(progress.hold) >= int(runtime.blueprint.objective_data.get("hold_rounds", 1)): runtime.finish_objective()

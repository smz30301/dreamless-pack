extends RefCounted

const Fields = preload("res://run/run_save_fields.gd")
const PhaseState = preload("res://battlefield_lab/mechanism_state.gd")
const Expansion = preload("res://battlefield_lab/expansion/expansion_definition.gd")
const PrototypeResolver = preload("res://battlefield_lab/prototypes/prototype_resolver.gd")
const ExpansionResolver = preload("res://battlefield_lab/expansion/expansion_resolver.gd")
const Player = preload("res://scripts/test_unit.gd")
const Enemy = preload("res://scripts/enemy_unit.gd")
const COMMON := {"network_index": TYPE_INT, "pending_network": TYPE_INT, "completed": TYPE_BOOL}
const PROTOTYPE := {"owner": TYPE_STRING, "captured_round": TYPE_INT, "goal_progress": TYPE_INT, "brake_until": TYPE_INT}
const EXTENDED := {"selected_interaction": TYPE_STRING, "interaction_states": TYPE_DICTIONARY, "objective_progress": TYPE_DICTIONARY,
	"closed_cells": TYPE_ARRAY, "los_cells": TYPE_ARRAY, "beam_path": TYPE_ARRAY, "beam_preview_path": TYPE_ARRAY,
	"revealed_cells": TYPE_ARRAY, "last_environment_round": TYPE_INT, "echo_until": TYPE_INT, "echo_hex": TYPE_VECTOR2I,
	"echo_applied_round": TYPE_INT, "ended": TYPE_BOOL}
const PHASE := {"phase": TYPE_INT, "round_number": TYPE_INT, "entered_round": TYPE_INT, "cycle": TYPE_INT, "index": TYPE_INT,
	"warning_cells": TYPE_ARRAY, "actual_cells": TYPE_ARRAY, "last_actual_cells": TYPE_ARRAY, "pending_cells": TYPE_ARRAY,
	"obstacle_hex": TYPE_NIL, "events": TYPE_ARRAY, "resolutions": TYPE_INT, "enabled": TYPE_BOOL}
const INTERACTION_FIELDS := {"owner": TYPE_STRING, "value": TYPE_INT, "destroyed": TYPE_BOOL, "disabled": TYPE_BOOL,
	"used": TYPE_BOOL, "last_round": TYPE_INT, "applied_owner": TYPE_STRING, "applied_value": TYPE_INT,
	"applied_used": TYPE_BOOL, "applied_disabled": TYPE_BOOL, "applied_round": TYPE_INT}


static func safe_error(runtime: RefCounted) -> String:
	if runtime == null or runtime.grid == null or runtime.state.phase == PhaseState.Phase.RESOLVING:
		return "等待地图机关结算完成。"
	if runtime.get("goal_evaluation_queued") == true: return "等待本次地图目标更新。"
	return ""


static func capture(battle: Node) -> Dictionary:
	var runtime: RefCounted = battle.get_meta("lab_mechanism")
	var definition: Resource = battle.grid.blueprint
	var extended: bool = definition is Expansion
	var data := Fields.capture(runtime, _runtime_fields(extended))
	var controls: Array[Dictionary] = []
	var roles: Dictionary = {}
	var carrier := ""
	var unit_names: Dictionary = {}
	for actor: Node in battle.grid.get_children():
		if not (actor is Player or actor is Enemy): continue
		var actor_id: int = actor.get_instance_id()
		var actor_name := String(actor.name)
		unit_names[str(actor_id)] = actor_name
		if actor.has_meta("map_role"): roles[actor_name] = String(actor.get_meta("map_role"))
		if extended and int(runtime.objective_progress.get("carrier_id", -1)) == actor_id: carrier = actor_name
	for key: Variant in runtime.control_turns:
		var parts := str(key).split(":", false, 1)
		if not unit_names.has(parts[0]): continue
		controls.append({"unit": unit_names[parts[0]], "interaction": parts[1] if parts.size() == 2 else "", "round": runtime.control_turns[key]})
	if extended:
		var progress := {}
		# Dot assignments can introduce StringName keys. Checkpoints use stable string keys.
		for key: Variant in runtime.objective_progress:
			if String(key) != "carrier_id": progress[String(key)] = data.objective_progress[key]
		data["objective_progress"] = progress
		for item: Dictionary in data.interaction_states.values():
			if int(item.get("hp", 0)) > 0 and not item.destroyed:
				var object: Node = battle.grid.get_object_at(item.hex)
				if is_instance_valid(object): item.hp = object.hp
	return {"definition_sha256": _definition_hash(definition), "phase": Fields.capture(runtime.state, PHASE),
		"runtime": data, "network": battle.grid.network.duplicate(true), "controls": controls, "roles": roles, "carrier": carrier}


static func validate(definition: Resource, saved: Dictionary, battle: Dictionary) -> String:
	var error := Fields.shape(saved, {"definition_sha256": TYPE_STRING, "phase": TYPE_DICTIONARY, "runtime": TYPE_DICTIONARY,
		"network": TYPE_DICTIONARY, "controls": TYPE_ARRAY, "roles": TYPE_DICTIONARY, "carrier": TYPE_STRING}, "地图运行态")
	if not error.is_empty(): return error
	if saved.definition_sha256 != _definition_hash(definition): return "地图定义与检查点指纹不同。"
	var extended: bool = definition is Expansion
	error = Fields.shape(saved.runtime, _runtime_fields(extended), "机关")
	if not error.is_empty(): return error
	error = Fields.shape(saved.phase, PHASE, "机关阶段")
	if not error.is_empty(): return error
	var step: Dictionary = saved.phase
	var data: Dictionary = saved.runtime
	if step.phase not in [0, 1, 3, 4] or step.round_number != battle.state.round_number or step.entered_round > step.round_number or data.completed:
		return "机关检查点须位于未结束的稳定回合。"
	if step.events.size() > 64 or step.resolutions < 0 or step.index < 0 or step.index >= definition.mechanism.phases.size():
		return "机关事件或阶段编号无效。"
	if data.network_index < 0 or data.network_index >= definition.networks.size() or data.pending_network < 0 or data.pending_network >= definition.networks.size():
		return "机关网络编号无效。"
	var valid_cells: Dictionary = definition.cells_info
	if not _valid_cells([step.warning_cells, step.actual_cells, step.last_actual_cells, step.pending_cells], valid_cells):
		return "机关预警格或结算格无效。"
	var known_units: Dictionary = {}
	for unit: Dictionary in battle.units: known_units[unit.id] = unit.kind
	if not saved.carrier.is_empty() and (not extended or known_units.get(saved.carrier) != "PLAYER" or not battle.player_ids.has(saved.carrier)):
		return "撤离目标携带者无效。"
	for id: Variant in saved.roles:
		if known_units.get(id) != "ENEMY" or not saved.roles[id] is String: return "地图敌人职责无效。"
	if not extended and saved.network != definition.networks[data.network_index]: return "样板地图网络与阶段不一致。"
	if extended:
		if data.ended or bool(data.objective_progress.get("completed", true)) or not data.objective_progress.get("picked_up") is bool:
			return "特殊目标状态无效。"
		if data.objective_progress.picked_up != (not saved.carrier.is_empty()) or data.objective_progress.has("carrier_id"):
			return "特殊目标携带者与进度不一致。"
		if not _valid_cells([data.closed_cells, data.los_cells, data.beam_path, data.beam_preview_path, data.revealed_cells], valid_cells):
			return "地图投影、阻挡或光路格无效。"
		var route: Array = definition.objective_data.get("route", [])
		var index: Variant = data.objective_progress.get("cargo_index")
		if not index is int or index < 0 or (not route.is_empty() and index >= route.size()): return "运输目标进度无效。"
		if data.interaction_states.size() != definition.interactions.size(): return "地图交互数量无效。"
		for item: Dictionary in definition.interactions:
			error = _interaction_error(item, data.interaction_states.get(item.id), battle.grid.objects)
			if not error.is_empty(): return error
	for row: Variant in saved.controls:
		error = Fields.shape(row, {"unit": TYPE_STRING, "interaction": TYPE_STRING, "round": TYPE_INT}, "机关操作记录")
		if not error.is_empty(): return error
		if not known_units.has(row.unit) or row.round < 0 or row.round > step.round_number: return "机关操作记录与行动者不一致。"
		if (extended and not data.interaction_states.has(row.interaction)) or (not extended and not row.interaction.is_empty()):
			return "机关操作记录引用未知交互。"
	return ""


static func restore(runtime: RefCounted, definition: Resource, grid: Node, battle: Node, actors: Dictionary, saved: Dictionary) -> void:
	# Bind without reset: the persisted map may already have consumed an interaction or a target.
	var extended: bool = definition is Expansion
	runtime.definition = definition.mechanism
	runtime.blueprint = definition
	runtime.grid = grid
	runtime.battle = battle
	grid.runtime = runtime
	for hex: Vector2i in grid.cells: runtime.initial_terrain[hex] = definition.battlefield.terrain_placements.get(hex, "floor")
	Fields.apply(runtime.state, saved.phase)
	Fields.apply(runtime, saved.runtime)
	if extended:
		grid.closed_cells = runtime.closed_cells.duplicate()
		grid.los_cells = runtime.los_cells.duplicate()
		if not saved.carrier.is_empty(): runtime.objective_progress.carrier_id = actors[saved.carrier].get_instance_id()
	for row: Dictionary in saved.controls:
		var instance: int = actors[row.unit].get_instance_id()
		var key: Variant = str(instance) + ":" + row.interaction if extended else instance
		runtime.control_turns[key] = row.round
	for id: String in saved.roles: actors[id].set_meta("map_role", saved.roles[id])
	battle.effects = ExpansionResolver.new(battle) if extended else PrototypeResolver.new(battle)
	grid.set_network(saved.network)
	grid.update_projection()
	runtime._status()


static func _runtime_fields(extended: bool) -> Dictionary:
	var result := COMMON.duplicate()
	result.merge(EXTENDED if extended else PROTOTYPE)
	return result


static func _definition_hash(definition: Resource) -> String:
	return (FileAccess.get_sha256(definition.resource_path) + FileAccess.get_sha256(definition.battlefield.resource_path)).sha256_text()


static func _valid_cells(groups: Array, cells: Dictionary) -> bool:
	for group: Array in groups:
		for hex: Variant in group:
			if not hex is Vector2i or not cells.has(hex): return false
	return true


static func _interaction_error(original: Dictionary, current: Variant, objects: Array) -> String:
	var shape := INTERACTION_FIELDS.duplicate()
	for key: String in original: shape[key] = typeof(original[key])
	var error := Fields.shape(current, shape, "地图交互")
	if not error.is_empty(): return error
	for key: String in original:
		if key != "hp" and current[key] != original[key]: return "地图交互配置不能由存档改变。"
	if current.owner not in ["NONE", "PLAYER", "ENEMY"] or current.applied_owner not in ["NONE", "PLAYER", "ENEMY"]:
		return "地图交互控制权无效。"
	if int(original.get("hp", 0)) > 0:
		var hp := -1
		for object: Dictionary in objects:
			if object.id == "MapTarget_" + original.id: hp = object.hp; break
		if (current.destroyed and hp != -1) or (not current.destroyed and (hp < 1 or hp != current.hp)):
			return "地图目标物生命与交互状态不一致。"
	return ""

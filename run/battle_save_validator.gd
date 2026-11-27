extends RefCounted

const Fields = preload("res://run/run_save_fields.gd")
const BF = preload("res://run/battle_save_fields.gd")
const Maps = preload("res://battlefields/battlefield_manager.gd")
const Enemies = preload("res://enemy/enemy_catalog.gd")
const Cards = preload("res://cards/card_catalog.gd")
const Status = preload("res://combat/status_state.gd")
const Memory = preload("res://combat/combat_action_memory.gd")
const Diagnostics = preload("res://sandbox/combat_diagnostics.gd")
const Boss = preload("res://combat/boss_encounter_definition.gd")


static func validate(data: Dictionary, state: RefCounted, reworked: Resource = null) -> String:
	var shape := {"version": TYPE_INT, "encounter_id": TYPE_STRING, "battlefield_id": TYPE_STRING,
		"state": TYPE_DICTIONARY, "units": TYPE_ARRAY, "player_ids": TYPE_ARRAY, "enemy_ids": TYPE_ARRAY,
		"initiative": TYPE_ARRAY, "current_actor_id": TYPE_STRING, "reserved": TYPE_DICTIONARY,
		"initiative_rng": TYPE_DICTIONARY, "deck": TYPE_DICTIONARY, "grid": TYPE_DICTIONARY, "boss": TYPE_DICTIONARY, "diagnostics": TYPE_DICTIONARY}
	if data.has("ecology_version"): shape["ecology_version"] = TYPE_INT
	if data.get("ecology_version",1) != 1: return "生态快照版本无效。"
	if data.get("version") in [3, 4]: shape["map_layout"]=TYPE_DICTIONARY
	if data.get("version") == 4: shape["map_mechanisms"] = TYPE_DICTIONARY
	var error := Fields.shape(data, shape, "battle")
	if not error.is_empty(): return error
	if data.version not in [1, 2, 3, 4] or state.run_phase != 3: return "战斗快照版本或 RunPhase 无效。"
	if state.route_graph.get_node(state.current_node_id) == null: return "战斗缺少当前房间。"
	if data.encounter_id != state.current_encounter_id() or (reworked == null and data.version<3 and not Maps.LEGACY.has(data.battlefield_id)): return "战斗遭遇或地图身份不一致。"
	var expected_map: String = str(state.route_graph.get_node(state.current_node_id).preview_data.get("battlefield_id", ""))
	if data.battlefield_id != expected_map: return "战斗地图与当前节点不一致。"
	var map: Resource
	if reworked != null:
		if data.version != 2 or reworked.battlefield.battlefield_id != data.battlefield_id or not data.boss.is_empty(): return "整合战斗快照身份无效。"
		map = reworked.battlefield
	elif data.version>=3:
		error=Maps.LayoutSnapshot.validate(data.map_layout)
		if not error.is_empty(): return error
		if data.map_layout.layout_id != data.battlefield_id: return "战场与布局快照ID不一致。"
		var preview: Dictionary = state.route_graph.get_node(state.current_node_id).preview_data
		if preview.get("battlefield_generator_version") != data.map_layout.generator_version or preview.get("battlefield_seed") != data.map_layout.map_seed: return "战场快照与已保存地图Seed/版本不一致。"
		map=Maps.LayoutSnapshot.restore_unchecked(data.map_layout)
	else: map=Maps.legacy_map(data.battlefield_id)
	if reworked == null and (data.version == 4) != (map.layout_version == 2): return "机关布局与战斗存档版本不一致。"
	var valid_cells: Dictionary = map.valid_cells()
	shape = _types(BF.STATE, {"_actions_revealed": TYPE_BOOL, "last_action": TYPE_STRING, "debug_clear_used": TYPE_BOOL,
		"rescue_context": TYPE_DICTIONARY, "_run_initialized_ready": TYPE_BOOL, "_run_result_emitted": TYPE_BOOL, "spawn_diagnostics": TYPE_DICTIONARY, "run_initial_members": TYPE_ARRAY, "debug_tools_enabled": TYPE_BOOL})
	error = Fields.shape(data.state, shape, "battle.state")
	if not error.is_empty(): return error
	if data.state.battle_state != 2 or data.state.round_number < 1 or data.state.turn_serial < 1 or not data.state._run_initialized_ready or data.state._run_result_emitted: return "战斗不处于玩家稳定检查点。"
	error = Fields.shape(data.initiative_rng, {"seed": TYPE_INT, "state": TYPE_INT}, "initiative_rng")
	if not error.is_empty(): return error
	var units: Dictionary = {}
	var positions: Dictionary = {}
	var stable_orders: Dictionary = {}
	var members: Dictionary = {}
	for member: RefCounted in state.party_members: members[member.run_member_id] = member
	if data.units.is_empty() or data.units.size() > 64: return "战斗单位数量无效。"
	for row: Variant in data.units:
		if not row is Dictionary or row.get("kind") not in ["PLAYER", "ENEMY"]: return "战斗单位类型无效。"
		shape = {"id": TYPE_STRING, "kind": TYPE_STRING, "template_id": TYPE_STRING, "state": TYPE_DICTIONARY, "statuses": TYPE_DICTIONARY, "memory": TYPE_DICTIONARY}
		if row.kind == "PLAYER": shape.merge({"skill_ids": TYPE_ARRAY, "trait_id": TYPE_STRING, "skill_cooldowns": TYPE_DICTIONARY, "trait_runtime": TYPE_DICTIONARY})
		else:
			shape["intent"] = TYPE_DICTIONARY
			if row.has("ecology_state"): shape["ecology_state"] = TYPE_DICTIONARY
		if row.kind == "PLAYER" and (data.version==2 or (data.version>=3 and row.has("persistent_dog_snapshot"))): shape["persistent_dog_snapshot"] = TYPE_DICTIONARY
		error = Fields.shape(row, shape, "unit")
		if not error.is_empty(): return error
		if row.id.is_empty() or row.id.validate_node_name() != row.id or units.has(row.id): return "战斗单位名称为空、非法或重复。"
		var names: Array = BF.PLAYER if row.kind == "PLAYER" else BF.ENEMY
		shape = _types(names, {"build_slot_id": TYPE_STRING, "display_name": TYPE_STRING, "marker": TYPE_STRING, "attack_requires_los": TYPE_BOOL,
			"hex_coordinate": TYPE_VECTOR2I, "acting": TYPE_BOOL, "mental_rules_enabled": TYPE_BOOL, "fled": TYPE_BOOL, "death_reason": TYPE_STRING, "ability_cooldowns": TYPE_DICTIONARY, "aim_target_stable_id": TYPE_STRING, "aim_active": TYPE_BOOL})
		error = Fields.shape(row.state, shape, "unit.state")
		if not error.is_empty(): return error
		var unit: Dictionary = row.state
		if unit.max_hp < 1 or unit.hp < 0 or unit.hp > unit.max_hp or not valid_cells.has(unit.hex_coordinate): return "单位生命或格坐标无效。"
		if unit.stable_order < 0 or stable_orders.has(unit.stable_order): return "单位稳定顺序无效或重复。"
		stable_orders[unit.stable_order] = true
		if unit.hp > 0 and not unit.get("fled", false):
			if positions.has(unit.hex_coordinate): return "战斗单位重复占位。"
			positions[unit.hex_coordinate] = row.id
		if row.kind == "PLAYER":
			if not members.has(row.id) or row.template_id != members[row.id].template_id or unit.build_slot_id != row.id: return "战斗成员与 Run 身份不一致。"
			if data.version==2 or (data.version>=3 and row.has("persistent_dog_snapshot")):
				var dog_error := preload("res://meta/persistent_dog_record.gd").validate(row.persistent_dog_snapshot)
				if not dog_error.is_empty(): return dog_error
				if row.persistent_dog_snapshot.persistent_dog_id != members[row.id].persistent_dog_id or row.persistent_dog_snapshot.base_stats != members[row.id].stats_snapshot or row.persistent_dog_snapshot.breed_template_id != row.template_id: return "战斗永久个体与 Run 快照不一致。"
				for stat: String in ["max_hp", "attack_power", "agility", "spell_power", "composure"]:
					if unit[stat] != members[row.id].stats_snapshot[stat]: return "战斗基础属性与永久个体不一致。"
			elif not members[row.id].persistent_dog_id.is_empty(): return "个体战斗不能恢复为旧模板规则。"
			if row.skill_ids != members[row.id].active_skill_ids or row.trait_id != members[row.id].trait_id: return "战斗技能或 Trait 与 Run 不一致。"
			if unit.mental_rules_enabled != (state.survival_rules_version >= 2): return "战斗精神规则与 Run 版本不一致。"
			if unit.fled != (members[row.id].departure_reason == "FLED") or (unit.fled and (unit.hp == 0 or unit.stress != 6)): return "战斗逃跑与成员档案不一致。"
			if unit.max_ap < 1 or unit.ap < 0 or unit.ap > unit.max_ap or unit.max_stress != 6 or unit.stress < 0 or unit.stress > 6 or unit.move_range_per_ap < 0: return "玩家 AP、Stress 或移动边界无效。"
			error = Fields.shape(row.trait_runtime, {"used": TYPE_BOOL, "trigger_count": TYPE_INT}, "trait_runtime")
			if not error.is_empty(): return error
			for id: Variant in row.skill_cooldowns:
				if not id is String or not row.skill_ids.has(id) or not row.skill_cooldowns[id] is int or row.skill_cooldowns[id] < 0: return "技能冷却无效。"
		else:
			if not Enemies.TYPES.has(row.template_id): return "敌人模板无效。"
			if not Enemies.TYPES[row.template_id].ecology_id.is_empty():
				if not data.has("ecology_version") or not row.has("ecology_state"): return "生态敌人缺少版本化状态。"
				var ecology_error: String = preload("res://enemy/ecology/tactics.gd").state_error(row.ecology_state,row.template_id)
				if not ecology_error.is_empty(): return ecology_error
				if row.ecology_state.charged and not valid_cells.has(row.ecology_state.cell): return "生态预告格越界。"
			elif row.has("ecology_state"): return "旧敌人不能携带生态状态。"
			for id: Variant in unit.ability_cooldowns:
				if not id is String or not unit.ability_cooldowns[id] is int or unit.ability_cooldowns[id] < 0: return "敌人冷却无效。"
		error = _statuses(row.statuses)
		if not error.is_empty(): return error
		shape = {}
		var memory := Memory.new().snapshot()
		for key: String in memory: shape[key] = typeof(memory[key])
		error = Fields.shape(row.memory, shape, "action_memory")
		if not error.is_empty(): return error
		if not _array_type(row.memory.forced_move_source_ids_this_round, TYPE_STRING): return "ActionMemory 来源类型无效。"
		units[row.id] = row
	for pair: Array in [["player_ids", "PLAYER"], ["enemy_ids", "ENEMY"]]:
		var seen: Dictionary = {}
		if not _array_type(data[pair[0]], TYPE_STRING): return "活动战斗名单类型无效。"
		for id: String in data[pair[0]]:
			if not units.has(id) or units[id].kind != pair[1] or units[id].state.hp <= 0 or units[id].state.get("fled", false) or seen.has(id): return "活动战斗名单无效。"
			seen[id] = true
		for id: String in units:
			if units[id].kind == pair[1] and units[id].state.hp > 0 and not units[id].state.get("fled", false) and not seen.has(id): return "活动战斗名单缺失单位。"
	var objective_only: bool = reworked != null and reworked.get("battle_mode") == "objective"
	if data.player_ids.is_empty() or data.player_ids.size() > 4 or (data.enemy_ids.is_empty() and not objective_only): return "稳定战斗缺少合法敌我队伍。"
	var seen: Dictionary = {}
	for entry: Variant in data.initiative:
		error = Fields.shape(entry, {"unit_id": TYPE_STRING, "speed": TYPE_INT, "hidden_roll": TYPE_INT, "initiative_score": TYPE_INT, "stable_order": TYPE_INT, "completed": TYPE_BOOL}, "initiative")
		if not error.is_empty(): return error
		if not units.has(entry.unit_id) or seen.has(entry.unit_id) or entry.hidden_roll < 1 or entry.hidden_roll > 6 or entry.initiative_score != entry.speed + entry.hidden_roll or entry.stable_order != units[entry.unit_id].state.stable_order: return "先攻条目无效。"
		seen[entry.unit_id] = true
	for id: String in units:
		if units[id].state.hp > 0 and not units[id].state.get("fled", false) and not seen.has(id): return "先攻队列缺少存活单位。"
	var index: int = data.state.current_turn_index
	if index < 0 or index >= data.initiative.size() or data.initiative[index].completed or data.initiative[index].unit_id != data.current_actor_id or not data.player_ids.has(data.current_actor_id): return "当前行动者或先攻下标无效。"
	for id: String in units:
		if units[id].state.acting != (id == data.current_actor_id): return "单位行动标记不一致。"
		if units[id].kind == "ENEMY":
			if units[id].has("ecology_state") and units[id].ecology_state.charged:
				var target_id: String=units[id].ecology_state.target_id
				if not units.has(target_id) or units[target_id].kind!="PLAYER":return "生态蓄力目标引用无效。"
			error = _intent(units[id].intent, units, units[id], data.boss)
			if not error.is_empty(): return error
	for hex: Variant in data.reserved:
		if not hex is Vector2i or not valid_cells.has(hex) or not data.enemy_ids.has(data.reserved[hex]): return "敌人预留格无效。"
	var map_targets: Dictionary = {}
	if reworked != null and reworked.get("interactions") is Array:
		for item: Dictionary in reworked.interactions:
			if int(item.get("hp", 0)) > 0: map_targets["MapTarget_" + str(item.id)] = item
	error = _grid(data.grid, valid_cells, positions, units, map_targets)
	if not error.is_empty(): return error
	if data.version == 4:
		error = preload("res://battlefields/battlefield_mechanisms.gd").validate_state(data.map_mechanisms, map, data.state.round_number, data.grid.cells)
		if not error.is_empty(): return error
	error = _deck(data.deck, state.run_deck_state.card_definition_ids)
	if not error.is_empty(): return error
	if reworked == null:
		error = _boss(data.boss, state, units)
		if not error.is_empty(): return error
		error = preload("res://run/recruitment_save_validator.gd").battle_context(data, state, valid_cells)
		if not error.is_empty(): return error
	elif not data.state.rescue_context.is_empty(): return "整合战斗不使用正式救援数据。"
	var diagnostics := Diagnostics.new()
	shape = {}
	for key: String in BF.DIAGNOSTICS: shape[key] = typeof(diagnostics.get(key))
	return Fields.shape(data.diagnostics, shape, "battle.diagnostics")


static func _statuses(data: Dictionary) -> String:
	var error := Fields.shape(data, {"entries": TYPE_DICTIONARY, "own_turns_started": TYPE_INT}, "statuses")
	if not error.is_empty(): return error
	if data.own_turns_started < 0: return "状态自身回合数无效。"
	for id: Variant in data.entries:
		if not id is String or not Status.DEFINITIONS.has(id): return "未知战斗状态。"
		var shape := {"expires_after": TYPE_INT, "source_id": TYPE_STRING, "timed": TYPE_BOOL}
		if id == "panicked": shape["consumed"] = TYPE_BOOL
		error = Fields.shape(data.entries[id], shape, "status." + id)
		if not error.is_empty(): return error
		if data.entries[id].expires_after < 0: return "状态持续回合无效。"
	return ""


static func _intent(data: Dictionary, units: Dictionary, actor: Dictionary, boss: Dictionary) -> String:
	if data.is_empty(): return "" if actor.state.hp == 0 else "存活敌人缺少已生成意图。"
	var error := Fields.shape(data, {"state": TYPE_DICTIONARY, "target_id": TYPE_STRING, "ability_id": TYPE_STRING}, "intent")
	if not error.is_empty(): return error
	var shape := _types(BF.INTENT, {"target_hex": TYPE_VECTOR2I, "preview_effect": TYPE_DICTIONARY, "target_reason": TYPE_STRING, "candidate_scores": TYPE_ARRAY,
		"stress_preview": TYPE_DICTIONARY, "panic_preview": TYPE_BOOL, "forced_move_destination": TYPE_VECTOR2I, "aoe_cells": TYPE_ARRAY,
		"affected_target_ids": TYPE_ARRAY, "aim_target_id": TYPE_STRING, "aim_state": TYPE_STRING, "failure_reason": TYPE_STRING, "synergy_reason": TYPE_STRING})
	error = Fields.shape(data.state, shape, "intent.state")
	if not error.is_empty(): return error
	if data.state.type < 0 or data.state.type > 7 or (not data.target_id.is_empty() and not units.has(data.target_id)): return "意图目标或类型无效。"
	if not _array_type(data.state.aoe_cells, TYPE_VECTOR2I) or not _array_type(data.state.affected_target_ids, TYPE_STRING): return "意图区域类型无效。"
	if not data.ability_id.is_empty():
		var abilities: Array[String] = []
		for ability: Resource in Enemies.TYPES[actor.template_id].abilities: abilities.append(ability.ability_id)
		if boss.get("carrier_id") == actor.id:
			if not boss.get("state") is Dictionary or not boss.state.get("config") is Dictionary: return "Boss 能力配置无效。"
			var config_error := Boss.validate(boss.state.config)
			if not config_error.is_empty(): return config_error
			for phase: Array in boss.state.config.phase_abilities:
				for id: String in phase: abilities.append(id)
		if not abilities.has(data.ability_id): return "敌人意图包含非法能力。"
	return ""


static func _grid(data: Dictionary, valid_cells: Dictionary, positions: Dictionary, units: Dictionary, map_targets: Dictionary = {}) -> String:
	var error := Fields.shape(data, {"cells": TYPE_ARRAY, "objects": TYPE_ARRAY, "temporary_objects_created": TYPE_INT, "temporary_objects_expired": TYPE_INT}, "grid")
	if not error.is_empty(): return error
	if data.cells.size() != valid_cells.size(): return "战场格数量不一致。"
	var seen: Dictionary = {}
	for cell: Variant in data.cells:
		error = Fields.shape(cell, {"hex": TYPE_VECTOR2I, "terrain_id": TYPE_STRING, "walkable": TYPE_BOOL, "occupied": TYPE_BOOL}, "cell")
		if not error.is_empty(): return error
		if not valid_cells.has(cell.hex) or seen.has(cell.hex) or cell.terrain_id not in ["cover", "floor", "wall", "spikes"] or cell.occupied != positions.has(cell.hex): return "战场格或占位不一致。"
		if cell.occupied and not cell.walkable: return "单位位于不可行走格。"
		seen[cell.hex] = true
	seen = {}
	var object_ids: Dictionary = {}
	for object: Variant in data.objects:
		error = Fields.shape(object, {"id": TYPE_STRING, "hex": TYPE_VECTOR2I, "hp": TYPE_INT, "max_hp": TYPE_INT, "object_type": TYPE_STRING,
			"blocks_movement": TYPE_BOOL, "blocks_los": TYPE_BOOL, "owner_id": TYPE_STRING, "temporary": TYPE_BOOL, "expires_at": TYPE_INT}, "object")
		if not error.is_empty(): return error
		if object.id.is_empty() or object.id.validate_node_name() != object.id or object_ids.has(object.id) or units.has(object.id): return "战场物件身份无效或重复。"
		object_ids[object.id] = true
		if not valid_cells.has(object.hex) or seen.has(object.hex) or object.hp < 1 or object.hp > object.max_hp: return "战场物件坐标或生命无效。"
		if object.blocks_movement and positions.has(object.hex): return "战场物件与单位重叠。"
		if object.temporary:
			if object.object_type not in ["arcane_barrier","ecology_trap","ecology_smoke"] or not units.has(object.owner_id) or object.expires_at != 0: return "临时物件所有者或到期规则无效。"
			if not object.id.begins_with("Temporary_"+object.object_type+"_"): return "临时物件名称无效。"
			if object.object_type in ["ecology_trap","ecology_smoke"]:
				var owner: Dictionary=units[object.owner_id]
				if owner.kind!="ENEMY" or Enemies.TYPES[owner.template_id].ecology_id!=("spore_mine" if object.object_type=="ecology_trap" else "smoke_nautilus"):return "生态物件所有者无效。"
				if object.blocks_movement or object.blocks_los!=(object.object_type=="ecology_smoke"):return "生态物件通行或遮线规则无效。"
		elif map_targets.has(object.id):
			var target: Dictionary = map_targets[object.id]
			if target.hex != object.hex or target.id != object.object_type or target.hp != object.max_hp or not object.owner_id.is_empty() or not object.blocks_movement or object.blocks_los:
				return "重做地图目标物件定义无效。"
		elif object.object_type != "crate" or object.max_hp != 4 or not object.owner_id.is_empty(): return "永久物件定义无效。"
		elif object.id != "Crate_%d_%d" % [object.hex.x, object.hex.y]: return "木箱身份与格坐标不一致。"
		seen[object.hex] = true
	return ""


static func _deck(data: Dictionary, definitions: Array) -> String:
	var error := Fields.shape(data, {"cards": TYPE_ARRAY, "piles": TYPE_DICTIONARY, "total_cards": TYPE_INT, "rng_seed": TYPE_INT, "rng_state": TYPE_INT, "presentation_serial": TYPE_INT}, "battle.deck")
	if not error.is_empty(): return error
	if data.total_cards != definitions.size() or data.cards.size() != data.total_cards: return "实体卡总量不守恒。"
	error = Fields.shape(data.piles, {"hand": TYPE_ARRAY, "draw_pile": TYPE_ARRAY, "discard_pile": TYPE_ARRAY}, "piles")
	if not error.is_empty(): return error
	if data.piles.hand.size() > 5: return "手牌超过上限。"
	var cards: Dictionary = {}
	var actual: Array = []
	for card: Variant in data.cards:
		error = Fields.shape(card, {"instance_id": TYPE_INT, "definition_id": TYPE_STRING}, "card")
		if not error.is_empty(): return error
		if card.instance_id < 1 or cards.has(card.instance_id) or not Cards.is_playable(Cards.get_card(card.definition_id)): return "实体卡 ID 或定义无效。"
		cards[card.instance_id] = true
		actual.append(card.definition_id)
	var expected := definitions.duplicate(); expected.sort(); actual.sort()
	if actual != expected: return "实体卡与 Run 牌库不一致。"
	var seen: Dictionary = {}
	for pile: Array in data.piles.values():
		for id: Variant in pile:
			if not id is int or not cards.has(id) or seen.has(id): return "卡牌堆包含未知或重复实体卡。"
			seen[id] = true
	return "" if seen.size() == cards.size() else "牌堆丢失实体卡。"


static func _boss(data: Dictionary, state: RefCounted, units: Dictionary) -> String:
	var node: RefCounted = state.route_graph.get_node(state.current_node_id)
	var expected := Boss.for_room(state.campaign.current_chapter, node.node_type, int(node.preview_data.boss_seed), node.node_id)
	if expected.is_empty(): return "" if data.is_empty() else "普通战斗包含额外 Boss 状态。"
	var error := Fields.shape(data, {"state": TYPE_DICTIONARY, "phase": TYPE_DICTIONARY, "carrier_id": TYPE_STRING}, "boss")
	if not error.is_empty(): return error
	var shape := _types(BF.BOSS, {"config": TYPE_DICTIONARY, "pending_mechanic": TYPE_DICTIONARY, "telegraph": TYPE_DICTIONARY,
		"actions": TYPE_ARRAY, "phase_history": TYPE_ARRAY, "effect_history": TYPE_ARRAY, "attempts": TYPE_DICTIONARY, "_stopped": TYPE_BOOL})
	error = Fields.shape(data.state, shape, "boss.state")
	if not error.is_empty(): return error
	error = Fields.shape(data.phase, _types(BF.PHASE, {"phase_hp_ratio": TYPE_FLOAT, "trigger_state": TYPE_DICTIONARY, "defeated": TYPE_BOOL}), "boss.phase")
	if not error.is_empty(): return error
	if data.state.config != expected or not units.has(data.carrier_id) or units[data.carrier_id].template_id != expected.carrier_id: return "Boss 配置或载体不一致。"
	if data.phase.max_phase != expected.max_phase or data.phase.current_phase < 1 or data.phase.current_phase > expected.max_phase or data.phase.phase_hp_ratio != expected.phase_hp_ratio: return "Boss 阶段非法。"
	if data.phase.current_phase == 2 and not data.phase.trigger_state.has("HALF_HP"): return "Boss 第二阶段缺少触发凭证。"
	if data.phase.defeated != (units[data.carrier_id].state.hp == 0) or not data.state.pending_mechanic.is_empty() or data.state._stopped: return "Boss 检查点含未完成机制或不一致死亡状态。"
	for key: String in ["actions", "phase_history", "effect_history"]:
		if not _array_type(data.state[key], TYPE_DICTIONARY): return "Boss 历史类型无效。"
	return ""


static func _types(names: Array, overrides: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for name: String in names: result[name] = overrides.get(name, TYPE_INT)
	return result


static func _array_type(items: Array, type: int) -> bool:
	for item: Variant in items:
		if typeof(item) != type: return false
	return true

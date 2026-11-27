extends RefCounted

const Fields = preload("res://run/run_save_fields.gd")
const BattleFields = preload("res://run/battle_save_fields.gd")
const Player = preload("res://scripts/test_unit.gd")
const Enemy = preload("res://scripts/enemy_unit.gd")
const Temporary = preload("res://battlefields/temporary_battlefield_object.gd")
const LAYOUT_VERSION: int = 3


static func safe_error(battle: Node) -> String:
	if not battle.run_mode or not battle._run_initialized_ready: return "战斗尚未初始化。"
	if not battle._pending_flees.is_empty(): return "正在完成精神崩溃离场。"
	if battle._action_in_progress or battle._refresh_pending or battle._terrain_change_pending or battle.presentation_busy(): return "正在完成行动或动画，等待稳定检查点。"
	if battle.battle_state != battle.BattleState.PLAYER_UNIT_TURN: return "等待下一玩家稳定回合。"
	if battle.current_enemy_action_snapshot != null or battle.debug_clear_pending or battle._debug_clear_in_progress: return "存在未完成业务事务。"
	if battle.boss_runtime != null and not battle.boss_runtime.pending_mechanic.is_empty(): return "Boss 机制尚未提交。"
	if not battle.deck.validate_deck_integrity(): return "战斗牌库完整性错误。"
	return ""


static func capture(battle: Node) -> Dictionary:
	if not safe_error(battle).is_empty(): return {}
	var units: Array = []
	for actor: Node in battle.grid.get_children():
		if not (actor is Player or actor is Enemy) or actor.stable_order < 0: continue
		var row := {"id": String(actor.name), "kind": "PLAYER" if actor is Player else "ENEMY",
			"template_id": actor.character_id if actor is Player else actor.enemy_data.enemy_id,
			"state": Fields.capture(actor, BattleFields.PLAYER if actor is Player else BattleFields.ENEMY),
			"statuses": {"entries": actor.statuses.entries.duplicate(true), "own_turns_started": actor.statuses.own_turns_started},
			"memory": actor.action_memory.snapshot()}
		if actor is Player:
			if actor.has_meta("persistent_dog_snapshot"): row["persistent_dog_snapshot"] = actor.get_meta("persistent_dog_snapshot").duplicate(true)
			row["skill_ids"] = actor.loadout.active_skill_ids.duplicate()
			row["trait_id"] = actor.loadout.trait_id
			row["skill_cooldowns"] = actor.skill_cooldowns.duplicate(true)
			row["trait_runtime"] = {"used": actor.trait_runtime.used, "trigger_count": actor.trait_runtime.trigger_count}
		else:
			row["intent"] = capture_intent(actor.intent)
			if not actor.enemy_data.ecology_id.is_empty(): row["ecology_state"] = actor.ecology_state.duplicate(true)
		units.append(row)
	var initiative: Array = []
	for entry: RefCounted in battle.initiative_queue:
		initiative.append({"unit_id": String(entry.unit.name), "speed": entry.speed, "hidden_roll": entry.hidden_roll,
			"initiative_score": entry.initiative_score, "stable_order": entry.stable_order, "completed": entry.completed})
	var cells: Array = []
	for coordinate: Vector2i in battle.grid.cells:
		var cell: Node = battle.grid.cells[coordinate]
		cells.append({"hex": coordinate, "terrain_id": cell.terrain.terrain_id, "walkable": cell.walkable, "occupied": cell.occupied})
	var objects: Array = []
	for object: Node in battle.grid.objects.values():
		objects.append({"id": String(object.name), "hex": object.hex_coordinate, "hp": object.hp, "max_hp": object.max_hp,
			"object_type": object.object_type, "blocks_movement": object.blocks_movement, "blocks_los": object.blocks_los,
			"owner_id": object.owner_stable_id if object is Temporary else "", "temporary": object is Temporary,
			"expires_at": object.expires_at if object is Temporary else 0})
	var cards: Array = []
	for card: RefCounted in battle.deck._all_cards: cards.append({"instance_id": card.instance_id, "definition_id": card.data.id})
	var piles: Dictionary = {}
	for name: String in ["draw_pile", "hand", "discard_pile"]:
		var ids: Array = []
		for card: RefCounted in battle.deck.get(name): ids.append(card.instance_id)
		piles[name] = ids
	var boss: Dictionary = {}
	if battle.boss_runtime != null:
		boss = {"state": Fields.capture(battle.boss_runtime, BattleFields.BOSS),
			"phase": Fields.capture(battle.boss_runtime.phase, BattleFields.PHASE), "carrier_id": String(battle.boss_runtime.carrier().name)}
	var reserved: Dictionary = {}
	for coordinate: Vector2i in battle.reserved_hexes: reserved[coordinate] = String(battle.reserved_hexes[coordinate].name)
	var snapshot := {"version": 2 if units.any(func(row: Dictionary) -> bool: return row.has("persistent_dog_snapshot")) else 1, "encounter_id": battle.encounter_data.encounter_id, "battlefield_id": battle.grid.battlefield_data.battlefield_id,
		"state": Fields.capture(battle, BattleFields.STATE), "units": units, "player_ids": _ids(battle.player_units), "enemy_ids": _ids(battle.enemy_units),
		"initiative": initiative, "current_actor_id": String(battle.current_acting_unit.name), "reserved": reserved,
		"initiative_rng": {"seed": battle._initiative_rng.seed, "state": battle._initiative_rng.state},
		"deck": {"cards": cards, "piles": piles, "total_cards": battle.deck.total_cards, "rng_seed": battle.deck._rng.seed,
			"rng_state": battle.deck._rng.state, "presentation_serial": battle.deck._presentation_serial},
		"grid": {"cells": cells, "objects": objects, "temporary_objects_created": battle.grid.temporary_objects_created, "temporary_objects_expired": battle.grid.temporary_objects_expired},
		"boss": boss, "diagnostics": Fields.capture(battle._run_diagnostics, BattleFields.DIAGNOSTICS)}
	if not battle.encounter_predeployed and battle.grid.battlefield_data.layout_version>0:
		snapshot.version=LAYOUT_VERSION
		snapshot["map_layout"]=battle.grid.get_meta("map_layout").duplicate(true) if battle.grid.has_meta("map_layout") else preload("res://battlefields/battlefield_layout_snapshot.gd").capture(battle.grid.battlefield_data)
	if not battle.encounter_predeployed and battle.grid.battlefield_data.layout_version == 2:
		snapshot.version = 4
		snapshot["map_mechanisms"] = battle.grid.mechanism_state.duplicate(true)
	if units.any(func(row: Dictionary) -> bool: return row.has("ecology_state")): snapshot["ecology_version"] = 1
	return snapshot


static func capture_intent(intent: RefCounted) -> Dictionary:
	if intent == null: return {}
	return {"state": Fields.capture(intent, BattleFields.INTENT),
		"target_id": String(intent.target_unit.name) if is_instance_valid(intent.target_unit) else "",
		"ability_id": intent.ability.ability_id if intent.ability != null else ""}


static func _ids(actors: Array) -> Array[String]:
	var ids: Array[String] = []
	for actor: Node in actors: ids.append(String(actor.name))
	return ids

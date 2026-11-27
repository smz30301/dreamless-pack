extends RefCounted

const Effect = preload("res://combat/combat_effect_data.gd")
const Plain = preload("res://run/battle_result_data.gd")


static func from_intent(actor: Node2D, plan: RefCounted, battle: Node, phase: int, generation: int, locked: bool) -> Dictionary:
	if not is_instance_valid(actor) or not actor.is_alive() or plan == null: return {}
	var categories: Array[String] = []
	var cells: Array[Vector2i] = []
	var destinations: Array[Vector2i] = []
	if not plan.aoe_cells.is_empty(): cells.assign(plan.aoe_cells)
	elif battle.grid.cells.has(plan.target_hex): cells.append(plan.target_hex)
	if plan.is_movement():
		categories.append("移动")
		destinations.assign(cells)
		cells.clear()
	if plan.ability != null:
		for effect: Resource in plan.ability.effects:
			var category: String = {Effect.Type.DAMAGE: "伤害", Effect.Type.HEAL: "治疗", Effect.Type.APPLY_STATUS: "状态",
				Effect.Type.PUSH: "推开", Effect.Type.PULL: "拉拽", Effect.Type.ADD_STRESS: "压力"}.get(effect.effect_type, "效果")
			if not categories.has(category): categories.append(category)
			if effect.effect_type in [Effect.Type.PUSH, Effect.Type.PULL] and plan.forced_move_destination != plan.target_hex:
				if not destinations.has(plan.forced_move_destination): destinations.append(plan.forced_move_destination)
	if categories.is_empty(): categories.append("普通攻击" if not plan.is_movement() else "移动")
	var targets: Array[String] = []
	targets.assign(plan.affected_target_ids)
	if targets.is_empty() and is_instance_valid(plan.target_unit): targets.append(String(plan.target_unit.name))
	return Plain.copy_plain({"phase": phase, "generation": generation, "locked": locked,
		"timing": "本次自身回合（已锁定）" if locked else "下一次自身回合（行动前动态更新）", "action_cost": 1,
		"ability_id": plan.ability.ability_id if plan.ability != null else "", "categories": categories,
		"effect_cells": cells, "destination_cells": destinations, "target_ids": targets,
		"preview": plan.preview_effect.duplicate(true), "requires_los": plan.ability.requires_los if plan.ability != null else true,
		"failure_reason": plan.failure_reason, "hazard_damage": plan.hazard_preview})

extends RefCounted

const Battle = preload("res://run/core_battle.gd")
const Unit = preload("res://run/core_unit.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Resolver = preload("res://combat/combat_effect_resolver.gd")


static func turn(battle: Battle) -> void:
	if battle.waiting_for_order():
		battle.confirm_order(false)
		return
	var actor := battle.active()
	if actor == null:
		return
	for move in 8:
		if battle.active() != actor or actor.ap <= 0:
			break
		if _evade(battle, actor) or _heal(battle, actor):
			continue
		if _offense(battle, actor):
			continue
		if _advance(battle, actor):
			continue
		if battle.action_reason(Battle.Action.BRACE, actor.hex_coordinate).is_empty():
			battle.act(Battle.Action.BRACE, actor.hex_coordinate)
		break
	if battle.active() == actor:
		battle.end_turn()


static func _evade(battle: Battle, actor: Unit) -> bool:
	if battle.arena == null or battle.arena.fixed_mechanism == null:
		return false
	var warnings := battle.arena.warning_cells()
	if actor.hex_coordinate not in warnings:
		return false
	var next := Battle.INVALID_HEX
	var best := 999
	for at: Vector2i in battle.grid.get_movement_range(actor.hex_coordinate, actor.move_range_per_ap):
		if at in warnings or battle.grid.is_hazard(at):
			continue
		for enemy: Unit in battle.enemy_units:
			if not enemy.is_alive():
				continue
			var distance := battle.grid.hex_distance(at, enemy.hex_coordinate)
			if distance < best:
				best = distance
				next = at
	return next != Battle.INVALID_HEX and battle.act(Battle.Action.MOVE, next).is_empty()


static func _heal(battle: Battle, actor: Unit) -> bool:
	var wounded := battle.player_units.filter(func(unit: Unit) -> bool:
		return unit.is_alive() and (unit.hp <= unit.max_hp - 3 or unit.statuses.has("bleeding")))
	wounded.sort_custom(func(a: Unit, b: Unit) -> bool: return a.hp < b.hp)
	for ally: Unit in wounded:
		for slot in battle.backpack.size():
			var id: String = battle.backpack[slot].get("id", "")
			if (id == "bandage" and ally.statuses.has("bleeding")) or (id == "ration" and ally.hp * 2 <= ally.max_hp):
				if battle.use_item(slot, ally).is_empty():
					return true
		for slot in 3:
			var skill := battle.skill_for(slot)
			if skill.id == "mend" and battle.skill_reason(slot).is_empty() and ally in battle.skill_targets(slot, ally.hex_coordinate):
				if battle.cast(slot, ally.hex_coordinate).is_empty():
					return true
	return false


static func _offense(battle: Battle, actor: Unit) -> bool:
	var targets := battle.enemy_units.filter(func(unit: Unit) -> bool: return unit.is_alive())
	targets.sort_custom(func(a: Unit, b: Unit) -> bool:
		var a_priority := a.hp + (10 if a.template_id == "BROOD" else 0)
		var b_priority := b.hp + (10 if b.template_id == "BROOD" else 0)
		return a_priority < b_priority)
	for target: Unit in targets:
		var at := target.hex_coordinate
		for slot in 3:
			var skill := battle.skill_for(slot)
			if skill.ap_cost > actor.ap or int(actor.skill_cooldowns.get(skill.id, 0)) > 0 or not skill.effects.any(
					func(effect: Effect) -> bool: return effect.effect_type == Effect.Type.DAMAGE):
				continue
			if target not in battle.skill_targets(slot, at):
				continue
			var landing := Battle.INVALID_HEX
			if battle.needs_destination(slot):
				for candidate: Vector2i in battle.movement_choices(slot, at):
					if not battle.grid.is_hazard(candidate):
						landing = candidate
						break
				if landing == Battle.INVALID_HEX:
					continue
			if battle.cast(slot, at, landing).is_empty():
				return true
		if battle.action_reason(Battle.Action.ATTACK, at).is_empty():
			battle.act(Battle.Action.ATTACK, at)
			return true
	return false


static func _advance(battle: Battle, actor: Unit) -> bool:
	if actor.statuses.has("rooted"):
		return false
	for at: Vector2i in battle.grid.objects:
		if battle.action_reason(Battle.Action.ATTACK, at).is_empty():
			battle.act(Battle.Action.ATTACK, at)
			return true
	var warnings: Array[Vector2i] = battle.arena.warning_cells() if battle.arena != null else []
	var reachable := battle.grid.get_movement_range(actor.hex_coordinate, actor.move_range_per_ap)
	var best := actor.hex_coordinate
	var best_value := 999
	for target: Unit in battle.enemy_units:
		if not target.is_alive():
			continue
		var costs := battle.grid.navigation_costs(target.hex_coordinate)
		var distance := int(costs.get(actor.hex_coordinate, 999))
		var current := distance + (20 if actor.hex_coordinate in warnings else 0)
		for at: Vector2i in reachable:
			if battle.grid.is_hazard(at):
				continue
			var value := int(costs.get(at, 999)) + (20 if at in warnings else 0)
			if battle.grid.hex_distance(at, target.hex_coordinate) <= actor.attack_range and battle.grid.has_los(at, target.hex_coordinate):
				value -= 2
			if value < current and value < best_value:
				best = at
				best_value = value
	if best != actor.hex_coordinate:
		battle.act(Battle.Action.MOVE, best)
		return true
	return false

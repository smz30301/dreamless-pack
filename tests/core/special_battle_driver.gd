extends RefCounted

const Battle = preload("res://run/core_battle.gd")
const Unit = preload("res://run/core_unit.gd")
const Demo = preload("res://tests/core/demo_combat_driver.gd")
const PRIORITY := {
	"IRON_JAW": [2, 1, 0], "MIND_GAP": [1, 2, 0], "HALBERD": [1, 0], "SHADOW": [2, 0, 1],
	"ROCK_TAMER": [2, 0], "BONE_PRIEST": [1, 0, 2], "ASH_MEDIC": [1],
	"ASH_FIRE": [0, 2, 1], "DEMOLITION": [1, 0], "PENDULUM": [1, 0, 2], "THUNDER": [2, 1, 0],
}


static func turn(battle: Battle) -> void:
	var actor := battle.active()
	if actor == null:
		if battle.waiting_for_order():
			battle.confirm_order(false)
		return
	if actor.auxiliary.is_empty() and not actor.special_id in PRIORITY:
		Demo.turn(battle)
		return
	for move in 6:
		if battle.active() != actor or actor.ap <= 0:
			break
		if _heal(battle, actor) or _skill(battle, actor) or _attack(battle):
			continue
		if Demo._advance(battle, actor):
			continue
		if battle.action_reason(Battle.Action.BRACE, actor.hex_coordinate).is_empty():
			battle.act(Battle.Action.BRACE, actor.hex_coordinate)
		break
	if battle.active() == actor:
		battle.end_turn()


static func _heal(battle: Battle, actor: Unit) -> bool:
	for ally: Unit in battle.allies():
		if not ally.is_alive() or (ally.hp > ally.max_hp - 6 and not ally.statuses.has("bleeding")):
			continue
		if actor.special_id == "ASH_MEDIC":
			for slot in [0, 2]:
				if _cast(battle, slot, ally.hex_coordinate):
					return true
		if ally.auxiliary.is_empty() and (ally.hp < 8 or ally.statuses.has("bleeding")):
			for slot in battle.backpack.size():
				var item: String = battle.backpack[slot].get("id", "")
				if (item == "bandage" and ally.statuses.has("bleeding")) or item == "ration":
					if battle.use_item(slot, ally).is_empty():
						return true
	return false


static func _squared(battle: Battle, targets: Array, at: Vector2i) -> int:
	var best := 999
	for enemy: Unit in targets:
		best = mini(best, battle.grid.hex_distance(at, enemy.hex_coordinate))
	return best


static func _skill(battle: Battle, actor: Unit) -> bool:
	if not PRIORITY.has(actor.special_id):
		return false
	var targets := battle.enemy_units.filter(func(unit: Unit) -> bool: return unit.is_alive())
	targets.sort_custom(func(a: Unit, b: Unit) -> bool: return a.hp < b.hp)
	for slot: int in PRIORITY[actor.special_id]:
		var skill := battle.skill_for(slot)
		if skill.ap_cost > actor.ap or int(actor.skill_cooldowns.get(skill.id, 0)) > 0:
			continue
		match skill.id:
			"p3_water_ring", "p3_crescent":
				if _cast(battle, slot, actor.hex_coordinate):
					return true
				continue
			"p3_water_fan":
				for foe: Unit in targets:
					var line := battle.grid.get_hex_line(actor.hex_coordinate, foe.hex_coordinate)
					if line.size() in range(2, 5) and _cast(battle, slot, line[1]):
						return true
				continue
			"p3_echo", "p3_advance":
				var ally := battle.player_units[1 - actor.stable_order]
				if _squared(battle, targets, ally.hex_coordinate) <= 3 and _cast(battle, slot, ally.hex_coordinate):
					return true
				continue
			"p3_mine", "p3_summon":
				var best := Battle.INVALID_HEX
				var distance := 3
				for at: Vector2i in battle.grid.cells:
					if battle.grid.is_hazard(at) or battle.grid.hex_distance(at, actor.hex_coordinate) > skill.range:
						continue
					var value := _squared(battle, targets, at)
					if value < distance and not battle.skill_targets(slot, at).is_empty():
						best = at
						distance = value
				if best != Battle.INVALID_HEX and _cast(battle, slot, best):
					return true
				continue
			"p3_detonate":
				for at: Vector2i in battle.special.markers():
					if _squared(battle, targets, at) == 1 and _cast(battle, slot, at):
						return true
				continue
			"p3_sacrifice":
				for unit: Unit in battle.allies():
					if unit.auxiliary == "bone" and unit.is_alive() and _squared(battle, targets, unit.hex_coordinate) <= 1:
						if _cast(battle, slot, unit.hex_coordinate):
							return true
				continue
		for foe: Unit in targets:
			if _cast(battle, slot, foe.hex_coordinate):
				return true
	return false


static func _cast(battle: Battle, slot: int, at: Vector2i) -> bool:
	if battle.skill_targets(slot, at).is_empty():
		return false
	if not battle.needs_destination(slot):
		return battle.cast(slot, at).is_empty()
	for landing: Vector2i in battle.movement_choices(slot, at):
		if battle.grid.is_hazard(landing) or battle.grid.is_blocked(landing):
			continue
		if battle.cast(slot, at, landing).is_empty():
			return true
	return false


static func _attack(battle: Battle) -> bool:
	for enemy: Unit in battle.enemy_units:
		if enemy.is_alive() and battle.action_reason(Battle.Action.ATTACK, enemy.hex_coordinate).is_empty():
			return battle.act(Battle.Action.ATTACK, enemy.hex_coordinate).is_empty()
	return false

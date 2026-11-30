extends Node

signal committed
signal finished(result: Dictionary)
const Unit = preload("res://run/core_unit.gd")
const Roster = preload("res://run/core_roster.gd")
const State = preload("res://run/core_status.gd")
const Grid = preload("res://scripts/hex_grid.gd")
const Battlefield = preload("res://battlefields/battlefield_data.gd")
const Resolver = preload("res://combat/combat_effect_resolver.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Skill = preload("res://skills/skill_data.gd")
const Entry = preload("res://scripts/initiative_entry.gd")
const Formula = preload("res://combat/damage_formula.gd")
const Loot = preload("res://run/core_loot.gd")
const Result = preload("res://run/core_battle_result.gd")
const Catalog = preload("res://run/core_demo_catalog.gd")
const ArenaRules = preload("res://run/core_arena_rules.gd")
const Inventory = preload("res://run/core_inventory.gd")
const Special = preload("res://run/core_special_battle.gd")
const Specials = preload("res://run/core_special_catalog.gd")

enum Action { MOVE, ATTACK, BRACE }
const INVALID_HEX := Vector2i(999, 999)
const ITEM_LIMITS := Loot.CONSUMABLE_LIMITS
const ITEM_NAMES := Loot.CONSUMABLE_NAMES
const CLEANSE := ["vulnerable", "weak", "rooted", "disrupted"]

var grid: Grid
var roster: Roster
var player_units: Array[Unit] = []
var enemy_units: Array[Unit] = []
var actors: Array[Unit] = []
var order: Array[int] = []
var turn_index := 0
var round_number := 1
var seed_value := 0
var team: Array[String] = []
var departure: Array = []
var outcome := ""
var backpack: Array = []
var log_lines: Array[String] = []
var resolver := Resolver.new(self)
var context: Dictionary
var crate_hex := INVALID_HEX
var result_published := false
var arena: ArenaRules
var configured_skills := {}
var movement_origin := {}
var special: Special
var record_feedback := false
var feedback_events: Array[Dictionary] = []


func setup(board: Grid, data: Roster, ids: Array, battle_seed: int, saved: Dictionary = {}, members: Array = [],
		encounter: Dictionary = {}, carry: Dictionary = {}, demo_config: Dictionary = {}) -> String:
	if saved.has("departure") or not members.is_empty():
		var selected: Variant = saved.get("departure", members)
		var error := Roster.departure_error(ids, selected)
		if not error.is_empty():
			return error
		departure = Roster.normalize_numbers(selected)
	elif not Roster.valid_team(ids):
		return "核心战斗队伍无效。"
	grid = board
	roster = data
	team.assign(ids)
	seed_value = battle_seed
	context = Result.begin(Result.run_id(), 1, battle_seed) if encounter.is_empty() else encounter.duplicate(true)
	var map := {}
	if not demo_config.is_empty():
		map = Catalog.battle_map(demo_config.map, demo_config.get("p5", {}))
		arena = ArenaRules.new(self, demo_config, saved.get("arena", {}))
		if demo_config.has("p3"):
			special = Special.new(self, demo_config.p3, saved.get("arena", {}).get("p3", {}))
	var drop := Loot.crate_hex(grid.battlefield_data.battlefield_id)
	if grid.get_object_at(drop) != null and grid.get_object_at(drop).object_type == "crate":
		crate_hex = drop
	grid.set_meta("damage_profile", roster.damage_profile)
	backpack = Inventory.opening()
	var positions := _player_spawns(map)
	if positions.size() != team.size():
		return "战场没有足够的安全部署格。"
	for i in team.size():
		var unit := Unit.new()
		unit.name = "P%d" % i
		unit.marker = "ABCD"[i]
		unit.set_meta("demo_breed", team[i])
		if departure.is_empty():
			var dog := roster.dogs[team[i]]
			unit.display_name = dog.display_name
			for key: String in Roster.STAT_KEYS:
				unit.set(key, dog.stats.get(key))
			unit.move_range_per_ap = dog.move_range
			unit.attack_range = dog.attack_range
		else:
			var dog: Dictionary = departure[i]
			unit.display_name = dog.name
			unit.set_meta("persistent_dog_id", dog.id)
			for key: String in Roster.STAT_KEYS:
				unit.set(key, dog.stats[key])
			unit.move_range_per_ap = dog.move_range
			unit.attack_range = dog.attack_range
		_spawn(unit, positions[i])
		player_units.append(unit)
		if arena != null:
			arena.attach(unit, carry.get("arena", {}))
			_configure_skills(i)
		if special != null:
			special.attach(unit)
	var enemies: Array = ["EN01", "EN02"] if arena == null else demo_config.enemies.duplicate()
	if arena != null and ("EN05" in enemies or "EN13" in enemies):
		enemies.append("BROOD")
	if arena != null and arena.ecology != null:
		if "EC31" in enemies:
			enemies.append("EC_WISP")
		if "EC32" in enemies:
			enemies.append("EC_SHELL")
	for i in enemies.size():
		var unit := Unit.new()
		unit.name = "E%d" % i
		unit.enemy = true
		unit.template_id = enemies[i]
		var spec := Catalog.enemy_spec(unit.template_id)
		var ecology_spec := Catalog.Ecology.enemy(unit.template_id) if arena != null and arena.ecology != null else {}
		unit.display_name = spec[0]
		unit.marker = "XYZ"[i] if i < 3 else str(i + 1)
		unit.max_hp = int(spec[1])
		if special != null and ecology_spec.is_empty():
			unit.max_hp = int(special.rules.hp.get(unit.template_id, unit.max_hp))
		if unit.template_id not in Catalog.BOSS_IDS and unit.template_id != "BROOD":
			# Individual HP spread: same template spawns with roughly +/-5 HP.
			var elite := String(ecology_spec.get("role", "")) == "精英" or unit.template_id in ["EN08", "EN09", "EN16"]
			var roll := posmod(int(Catalog.seed_for(seed_value, "enemy-hp", "%s#%d" % [unit.template_id, i])), 11) - 5
			unit.max_hp = clampi(unit.max_hp + roll, 75 if elite else 25, 100 if elite else 85)
		if not ecology_spec.is_empty():
			unit.set_meta("enemy_size", int(ecology_spec.get("size", 1)))
			unit.set_meta("enemy_armor", int(ecology_spec.get("armor", 0)))
		elif arena != null and arena.spatial != null and special != null:
			unit.set_meta("enemy_size", special._size(unit))
		unit.attack_power = int(spec[2])
		unit.max_ap = 1
		unit.agility = int(spec[3])
		unit.attack_range = int(spec[5])
		var at := Battlefield.offset_to_axial(5 + i, 3 - i * 2)
		var reserved := unit.template_id in ["BROOD", "EC_WISP", "EC_SHELL"]
		if arena != null:
			unit.move_range_per_ap = int(spec[4])
			if reserved:
				at = Catalog.axial([0, 0]) if unit.template_id == "BROOD" and arena.spatial == null else Catalog.axial(map.enemies[0])
			else:
				at = Catalog.axial(map.enemies[i])
		_spawn(unit, at, not reserved)
		enemy_units.append(unit)
		if arena != null:
			arena.attach(unit)
	if special != null:
		special.spawn_helpers(not saved.is_empty())
	if not saved.is_empty():
		return _restore(saved)
	if carry.is_empty() and arena == null:
		for unit: Unit in player_units:
			unit.add_stress(5, "room")
	elif not carry.is_empty():
		backpack = carry.backpack.duplicate(true)
		for i in player_units.size():
			var unit := player_units[i]
			var row: Dictionary = carry.units[i]
			_restore_condition(unit, row)
			if arena != null:
				for id: String in row.cooldowns:
					if id in skill_ids(i):
						unit.skill_cooldowns[id] = int(row.cooldowns[id])
			if not unit.is_alive():
				grid.set_occupied(unit.hex_coordinate, false)
				unit.hide()
	for unit: Unit in actors:
		if unit.is_alive():
			context.entry_hp[String(unit.name)] = unit.hp
	# 跨战斗保留的压力若已经到 100，本场开场就补一次判定。
	if not carry.is_empty():
		for unit: Unit in player_units:
			if unit.is_alive() and not unit.resolve_triggered and unit.stress >= 100:
				unit.add_stress(0, "carry")
	_note("盐灯院  ·  清除场上的敌人。" if arena == null else map.description)
	if arena != null:
		arena.start()
		if not carry.is_empty() and carry.get("run", {}).has("demo"):
			var pending: Dictionary = carry.run.demo.get("pending_effects", {})
			for player: Unit in player_units:
				if not player.is_alive(): continue
				var effects: Dictionary = pending.get(str(player.get_meta("persistent_dog_id", "")), {})
				if effects.has("guard") and not player.statuses.reject_guard and not player.statuses.has("guard"):
					player.statuses.apply("guard", str(effects.guard.source), 1, true)
					player.statuses.guard_power = int(effects.guard.amount)
				if effects.has("braced") and not player.statuses.has("braced"):
					player.statuses.apply("braced", str(effects.braced.source), 1)
	_build_order()
	_seek_player()
	if not outcome.is_empty():
		_publish_progress()
	return ""


func _player_spawns(map: Dictionary) -> Array[Vector2i]:
	var positions: Array[Vector2i] = [
		Battlefield.offset_to_axial(1, 2), Battlefield.offset_to_axial(1, 4),
	]
	if not map.is_empty():
		positions = Catalog.points(map.players)
	if team.size() <= positions.size():
		positions.resize(team.size())
		return positions
	var reserved: Array[Vector2i] = [
		Battlefield.offset_to_axial(5, 3), Battlefield.offset_to_axial(6, 1),
	]
	if not map.is_empty():
		reserved = Catalog.points(map.enemies)
	var candidates: Array[Vector2i] = []
	for at: Vector2i in grid.cells:
		if at not in positions and at not in reserved and at not in grid.battlefield_data.objective_cells \
				and not grid.is_blocked(at) and not grid.is_hazard(at):
			candidates.append(at)
	var first := positions[0]
	var second := positions[1]
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var score_a := grid.hex_distance(a, first) + grid.hex_distance(a, second)
		var score_b := grid.hex_distance(b, first) + grid.hex_distance(b, second)
		if score_a != score_b:
			return score_a < score_b
		return a.y < b.y if a.y != b.y else a.x < b.x)
	positions.append_array(candidates.slice(0, team.size() - positions.size()))
	return positions


func _spawn(unit: Unit, at: Vector2i, deployed: bool = true) -> void:
	unit.hex_coordinate = at
	unit.position = grid.hex_to_pixel(at)
	unit.stable_order = actors.size()
	unit.encounter_seed = seed_value
	actors.append(unit)
	grid.add_child(unit)
	if deployed:
		grid.set_occupied(at, true)
	else:
		unit.hp = 0
		unit.hide()
	unit.died.connect(_on_died.bind(unit))
	if record_feedback:
		unit.damaged.connect(_record_health.bind(unit, "hit"))
		unit.healed.connect(_record_health.bind(unit, "heal"))
	if special != null:
		unit.damaged.connect(special.record_received.bind(unit))


func active() -> Unit:
	return actors[order[turn_index]] if outcome.is_empty() and turn_index < order.size() and not waiting_for_order() else null


func waiting_for_order() -> bool:
	return arena != null and arena.state.waiting_order and outcome.is_empty()


func confirm_order(swap: bool) -> void:
	if not waiting_for_order():
		return
	if swap:
		var allies_in_order := order.filter(func(index: int) -> bool: return index < player_units.size())
		if allies_in_order.size() >= 2:
			var first := order.find(allies_in_order[0])
			var second := order.find(allies_in_order[1])
			order[first] = allies_in_order[1]
			order[second] = allies_in_order[0]
	arena.state.waiting_order = false
	_seek_player()
	_publish_progress()


func unit_at(at: Vector2i) -> Unit:
	for unit: Unit in actors:
		if unit.is_alive() and unit.hex_coordinate == at:
			return unit
	return null


func allies() -> Array[Unit]:
	return player_units if special == null else actors.filter(func(unit: Unit) -> bool: return not unit.enemy)


func _build_order() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + round_number
	var entries: Array[Entry] = []
	var living := player_units.filter(func(dog: Unit) -> bool: return dog.is_alive()).size()
	for unit: Unit in actors:
		if unit.is_alive():
			unit.lone = unit.special_id == "LONER" and living == 1
			var entry := Entry.new(unit, rng.randi_range(1, 6))
			var speed_delta := int(unit.lone) - (2 if unit.special_id == "CONDUCTOR" else 0)
			entry.speed += speed_delta
			entry.initiative_score += speed_delta
			entries.append(entry)
	entries.sort_custom(Entry.acts_before)
	order.clear()
	for entry: Entry in entries:
		order.append(entry.stable_order)
	turn_index = 0
	if special != null:
		special.round_started()
	if arena != null:
		arena.prepare_round()


func _seek_player() -> void:
	while outcome.is_empty():
		_check_outcome()
		if not outcome.is_empty():
			break
		if turn_index >= order.size():
			round_number += 1
			_build_order()
			_check_outcome()
			if not outcome.is_empty():
				break
		if waiting_for_order():
			return
		var unit := actors[order[turn_index]]
		if unit.is_alive():
			if arena != null and arena.ecology != null:
				arena.ecology.begin(unit)
			unit.begin_core_turn()
			if unit.is_alive() and special != null and special.begin(unit):
				if unit.enemy and arena.ecology != null and arena.state.plans.get(String(unit.name), {}).get("kind") == "ecology":
					arena.state.plans.erase(String(unit.name))
					arena.ecology.counter(unit, "抓取或击倒")
				unit.end_core_turn()
				turn_index += 1
				continue
			if unit.is_alive() and not unit.enemy:
				if unit.auxiliary == "bone":
					special.automatic_bone(unit)
					unit.end_core_turn()
					turn_index += 1
					continue
				if arena != null and unit.auxiliary.is_empty():
					arena.begin_player(unit)
				if context.ap_penalty == unit.stable_order:
					unit.ap = maxi(0, unit.ap - 1)
					context.ap_penalty = -1
				unit.set_acting(true)
				return
			if unit.is_alive():
				_enemy_action(unit)
				unit.end_core_turn()
		turn_index += 1


func end_turn() -> void:
	var unit := active()
	if unit == null:
		return
	unit.set_acting(false)
	if arena != null and unit.auxiliary.is_empty():
		arena.end_player(unit)
	unit.end_core_turn()
	turn_index += 1
	_seek_player()
	_publish_progress()


func _attack_reason(source: Unit, at: Vector2i) -> String:
	var object := grid.get_object_at(at)
	var target := unit_at(at)
	if (target == null and object == null) or (target != null and target.enemy == source.enemy):
		return "请选择敌人或可破坏木箱。"
	if grid.hex_distance(source.hex_coordinate, at) > grid.spatial_range(source.attack_range, source.hex_coordinate, at):
		return "目标超出普攻射程。"
	if not grid.has_los(source.hex_coordinate, at):
		return "墙或物件挡住了视线。"
	return ""


func action_reason(action: Action, at: Vector2i) -> String:
	var unit := active()
	if unit == null:
		return "战斗已结束。"
	if unit.ap < 1:
		return "行动点不足。"
	match action:
		Action.MOVE:
			if unit.statuses.has("rooted"):
				return "定身期间不能移动。"
			if not resolver.can_move(unit, at, unit.move_range_per_ap):
				return "目标不可达或已被占用。"
		Action.ATTACK:
			return _attack_reason(unit, at)
		Action.BRACE:
			if unit.hex_coordinate != at:
				return "戒备只作用于当前行动者。"
			if unit.special_id == "MAGNET":
				return "磁石拒绝护盾。"
			if unit.statuses.has("guard") or unit.statuses.has("rooted"):
				return "已经护盾或定身，不能再次戒备。"
	return ""


func act(action: Action, at: Vector2i) -> String:
	var reason := action_reason(action, at)
	if not reason.is_empty():
		return reason
	var unit := active()
	unit.ap -= 1
	if special != null:
		special.action(unit, action)
	if arena != null:
		arena.acted(unit, "move" if action == Action.MOVE else "attack")
	match action:
		Action.MOVE:
			var path: Array[Vector2i] = []
			if record_feedback:
				path = grid.get_shortest_path(unit.hex_coordinate, at, unit.move_range_per_ap)
			unit.action_memory.record_active_move(grid.get_reachable_costs(unit.hex_coordinate, unit.move_range_per_ap)[at])
			consume_core_climb(unit, at, unit.move_range_per_ap)
			_move_actor(unit, at, path)
			_landing(unit)
			_note("%s移动。" % unit.display_name)
		Action.ATTACK:
			_attack(unit, at)
		Action.BRACE:
			record_cue(unit, at, "guard")
			var shield := Effect.make(Effect.Type.APPLY_STATUS)
			shield.status_id = "guard"
			var root := Effect.make(Effect.Type.APPLY_STATUS)
			root.status_id = "rooted"
			resolver.resolve(unit, unit, [shield, root], at, "BRACE")
			_note("%s戒备，获得护盾并定身至下次行动。" % unit.display_name)
	_finish()
	return ""


func _attack_amount(unit: Unit, target: Node2D) -> int:
	var formula := {"formula_type": "attribute_scaled", "base_damage": 0, "scaling": {"attack_power": 1.0}}
	var evaluated := Formula.evaluate(formula, {"attack_power": unit.attack_power})
	return int(evaluated.amount) + unit.resolve_attack_bonus() + resolve_damage_bonus(unit) + (1 if target is Unit and target.statuses.has("panicked") else 0)


func resolve_damage_bonus(source: Unit) -> int:
	if source.enemy:
		return 0
	for ally: Unit in player_units:
		if ally.is_alive() and ally.resolve_state == "virtue" and ally.resolve_id == "inspiring":
			return 1
	return 0


func _attack(source: Unit, at: Vector2i) -> void:
	record_cue(source, at, "attack")
	var target: Node2D = unit_at(at)
	if target == null:
		target = grid.get_object_at(at)
	var effect := Effect.make(Effect.Type.DAMAGE, _attack_amount(source, target))
	var result := resolver.resolve(source, target, [effect], at, "ATTACK")
	if record_feedback and not target is Unit and int(result.damage) > 0:
		feedback_events.append({"kind": "object_hit", "hex": at, "amount": int(result.damage)})
	_note("%s普攻，造成 %d 点伤害。" % [source.display_name, result.damage])


func preview(action: Action, at: Vector2i) -> String:
	var reason := action_reason(action, at)
	if not reason.is_empty():
		if action == Action.ATTACK and can_attack_after_move(at):
			return "先移动到射程内，再普攻 · 至少 2 AP"
		return reason
	var unit := active()
	match action:
		Action.MOVE:
			var path := grid.get_shortest_path(unit.hex_coordinate, at, unit.move_range_per_ap)
			return "移动 %d 格 · 1 AP%s" % [path.size(), " · 尖刺危险" if grid.is_hazard(at) else ""]
		Action.ATTACK:
			var target: Node2D = unit_at(at)
			if target == null:
				target = grid.get_object_at(at)
			var damage := Resolver.damage_preview(unit, target, _attack_amount(unit, target),
				Resolver.DamageKind.DIRECT, Resolver.action_context(unit, "ATTACK"))
			return "普攻 · 1 AP · 预计伤害 %d%s" % [damage.final, " · 消耗护盾" if damage.guard_consumed else ""]
		_:
			return "戒备 · 1 AP · 获得护盾，定身至下次自身回合"


func can_attack_after_move(at: Vector2i) -> bool:
	var unit := active()
	var target := unit_at(at)
	if unit == null or unit.ap < 2 or unit.statuses.has("rooted") or target == null or not target.enemy:
		return false
	return grid.get_movement_range(unit.hex_coordinate, unit.move_range_per_ap).any(func(step: Vector2i) -> bool:
		return grid.hex_distance(step, at) <= grid.spatial_range(unit.attack_range, step, at) and grid.has_los(step, at))


func skill_for(slot: int) -> Skill:
	var unit := active()
	if unit == null or unit.enemy or not unit.auxiliary.is_empty() or slot < 0 or slot > 2:
		return null
	return skill_at(unit.stable_order, slot)


func skill_at(index: int, slot: int) -> Skill:
	var key := "%d/%d" % [index, slot]
	if configured_skills.has(key):
		return configured_skills[key]
	var ids := skill_ids(index)
	if slot < 0 or slot >= ids.size() or String(ids[slot]).is_empty():
		return null
	return roster.skills.get(String(ids[slot])) as Skill


func _configure_skills(index: int) -> void:
	var member: Dictionary = departure[index]
	var upgrades: Dictionary = arena.config.upgrades.get(member.id, {})
	for kind: String in ["cooldown", "range"]:
		if not upgrades.has(kind):
			continue
		var row: Dictionary = upgrades[kind]
		var upgraded_slot := int(row.slot)
		if upgraded_slot < 0 or upgraded_slot >= member.skills.size():
			continue
		if member.skills[upgraded_slot] != row.skill:
			continue
		var slot := "%d/%d" % [index, upgraded_slot]
		var skill: Skill = configured_skills.get(slot)
		if skill == null:
			skill = roster.skills[row.skill].duplicate(true)
		if kind == "cooldown":
			skill.cooldown = maxi(1, skill.cooldown - 1)
		else:
			skill.range += 1
		configured_skills[slot] = skill


func skill_ids(index: int) -> Array:
	return Roster.TEAMS[team[index]] if departure.is_empty() else departure[index].skills


func skill_reason(slot: int) -> String:
	var unit := active()
	var skill := skill_for(slot)
	if skill == null:
		return "该槽未装备技能。"
	if unit.panic_slot == slot:
		return "恐慌封锁此槽。"
	if unit.statuses.has("disrupted"):
		return "扰乱期间无法施放技能。"
	if unit.ap < skill.ap_cost:
		return "行动点不足。"
	if int(unit.skill_cooldowns.get(skill.id, 0)) > 0:
		return "技能冷却中。"
	if not grid.cells.keys().any(func(at: Vector2i) -> bool: return not skill_targets(slot, at).is_empty()):
		return "当前没有合法技能目标。"
	return ""


func skill_targets(slot: int, at: Vector2i) -> Array[Unit]:
	var result: Array[Unit] = []
	var source := active()
	var skill := skill_for(slot)
	if skill == null or not grid.cells.has(at):
		return result
	if special != null and not Specials.skill_spec(skill.id).is_empty():
		result.assign(special.targets(source, skill, at))
		return result
	var target := unit_at(at)
	if skill.target_type == Skill.TargetType.EMPTY_HEX:
		var moving := skill.effects.any(func(effect: Effect) -> bool: return effect.effect_type == Effect.Type.MOVE_SELF)
		if moving and resolver.can_move(source, at, skill.range):
			return [source]
		return result
	if skill.target_type == Skill.TargetType.DIRECTION and grid.hex_distance(source.hex_coordinate, at) != 1:
		return result
	if skill.target_type == Skill.TargetType.SELF and at != source.hex_coordinate:
		return result
	if skill.target_type in [Skill.TargetType.ENEMY, Skill.TargetType.ENEMY_APPROACH] and (target == null or not target.enemy):
		return result
	if skill.target_type in [Skill.TargetType.FRIENDLY, Skill.TargetType.FRIENDLY_MOVE, Skill.TargetType.FRIENDLY_APPROACH] and (target == null or target.enemy or (target == source and not skill.allow_self)):
		return result
	if grid.hex_distance(source.hex_coordinate, at) > grid.spatial_range(skill.range, source.hex_coordinate, at, skill.id) or (
			skill.requires_los and not grid.has_los(source.hex_coordinate, at)):
		return result
	if needs_destination(slot) and movement_choices(slot, at).is_empty():
		return result
	if skill.target_pattern == null:
		if target != null:
			result.append(target)
	else:
		var target_team := allies() if skill.target_group == Skill.TargetGroup.FRIENDLIES else enemy_units
		var cells := skill.target_pattern.get_cells(grid, source.hex_coordinate, at)
		for unit: Unit in target_team:
			if unit.is_alive() and unit.hex_coordinate in cells:
				result.append(unit)
	if skill.id == "mend":
		return result.filter(func(unit: Unit) -> bool: return unit.hp < unit.core_healing_cap() and unit.core_accepts_support(source))
	var status: String = {"bodyguard": "guard", "binding_curse": "rooted", "inspire": "inspired", "brace": "braced"}.get(skill.id, "")
	if not status.is_empty():
		return result.filter(func(unit: Unit) -> bool: return not unit.statuses.has(status))
	return result


func needs_destination(slot: int) -> bool:
	var skill := skill_for(slot)
	return skill != null and (skill.id in ["p3_throw", "p3_psychic_throw", "p3_draw"]
		or skill.target_type in [Skill.TargetType.FRIENDLY_MOVE, Skill.TargetType.ENEMY_APPROACH, Skill.TargetType.FRIENDLY_APPROACH])


func movement_choices(slot: int, at: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var target := unit_at(at)
	var skill := skill_for(slot)
	if skill != null and special != null and skill.id in ["p3_throw", "p3_psychic_throw", "p3_draw"]:
		return special.destinations(active(), skill, at)
	if target == null or skill == null:
		return result
	if skill.target_type == Skill.TargetType.FRIENDLY_MOVE:
		if not target.statuses.has("rooted"):
			return grid.get_movement_range(at, 1)
		return result
	var unit := active()
	if unit.statuses.has("rooted"):
		return result
	for effect: Effect in skill.effects:
		if effect.effect_type == Effect.Type.MOVE_SELF:
			for hex: Vector2i in grid.get_movement_range(unit.hex_coordinate, effect.distance):
				if grid.hex_distance(hex, at) == 1:
					result.append(hex)
			break
	return result


func cast(slot: int, at: Vector2i, chosen: Vector2i = INVALID_HEX) -> String:
	var reason := skill_reason(slot)
	if not reason.is_empty():
		return reason
	var targets := skill_targets(slot, at)
	if targets.is_empty():
		return "目标无效，或技能对该处没有效果。"
	if needs_destination(slot) and chosen not in movement_choices(slot, at):
		return "请选择合法的移动落点。"
	var unit := active()
	var skill := skill_for(slot)
	unit.ap -= skill.ap_cost
	record_cue(unit, at, "skill")
	unit.skill_cooldowns[skill.id] = skill.cooldown
	if arena != null and arena.ecology != null:
		arena.ecology.skill_used(unit)
	if special != null and not Specials.skill_spec(skill.id).is_empty():
		arena.acted(unit, "skill")
		unit.action_memory.used_active_skill_this_turn = true
		special.cast(unit, skill, at, chosen)
		_note("%s施放%s。" % [unit.display_name, roster.title(skill.id)])
		_finish()
		return ""
	var context := Resolver.action_context(unit, "SKILL", skill)
	var resolve_bonus := unit.resolve_attack_bonus() + resolve_damage_bonus(unit)
	if resolve_bonus != 0:
		context.numeric_bonus += resolve_bonus
	if skill.id == "mend" and unit.stress <= 34:
		context.numeric_bonus += 1
	context.require_movement_success = skill.target_type in [Skill.TargetType.ENEMY_APPROACH, Skill.TargetType.FRIENDLY_APPROACH]
	if arena != null:
		arena.acted(unit, "skill")
		var shield: Dictionary = arena.config.upgrades.get(departure[unit.stable_order].id, {}).get("shield", {})
		if shield.get("skill") == skill.id and int(shield.get("slot", -1)) == slot:
			context.guard_bonus = 1
	for target: Unit in targets:
		resolver.resolve(unit, target, skill.effects, chosen if needs_destination(slot) else at, "SKILL", context)
	resolver.finish_action(unit, context)
	_note("%s施放%s。" % [unit.display_name, roster.title(skill.id)])
	_finish()
	return ""


func item_reason(index: int, target: Unit, cleanse_id: String = "") -> String:
	var unit := active()
	if unit == null or unit.ap < 1 or not unit.auxiliary.is_empty():
		return "需要 1 AP 使用道具。"
	if index < 0 or index >= backpack.size() or backpack[index].is_empty():
		return "这个格子为空。"
	if not ITEM_LIMITS.has(backpack[index].id):
		return "收藏品随背包携带，无法在战斗中使用。"
	if target == null or target.enemy or not target.is_alive():
		return "请选择存活队员。"
	match backpack[index].id:
		"ration":
			if target.hp >= target.core_healing_cap(): return "目标生命已满。"
			if not target.core_accepts_support(unit): return "该队员只接受自己的治疗。"
		"bandage":
			if target.hp >= target.core_healing_cap() and not target.statuses.has("bleeding"): return "没有流血或生命缺口。"
			if not target.core_accepts_support(unit): return "该队员只接受自己的治疗。"
		"cleanser":
			if cleanse_id not in CLEANSE or not target.statuses.has(cleanse_id): return "请选择可净化的负面状态。"
		"sedative":
			if target.stress == 0: return "目标没有压力。"
	return ""


func use_item(index: int, target: Unit, cleanse_id: String = "") -> String:
	var reason := item_reason(index, target, cleanse_id)
	if not reason.is_empty():
		return reason
	var item: Dictionary = backpack[index]
	var actor := active()
	record_cue(actor, target.hex_coordinate, "skill")
	actor.ap -= 1
	if arena != null:
		arena.acted(active(), "item")
	var healing := 0
	match item.id:
		"ration": healing = target.heal(maxi(int(special.rules.healing_floor) if special != null else 2, ceili(target.max_hp * 0.05)))
		"bandage":
			target.statuses.remove("bleeding")
			healing = target.heal(int(special.rules.healing_floor) if special != null else 2)
		"cleanser": target.statuses.remove(cleanse_id)
		"sedative": target.remove_stress(15)
	if special != null and healing > 0:
		special.record_healing(actor, healing)
	if arena != null and healing > 0 and item.id in ["ration", "bandage"]:
		arena.heal_item_used(actor, target, healing)
	_note("%s使用%s。" % [target.display_name, ITEM_NAMES[item.id]])
	context.used_items[item.id] = int(context.used_items.get(item.id, 0)) + 1
	item.count -= 1
	if item.count == 0:
		backpack[index] = {}
	_finish()
	return ""


func _move_actor(unit: Unit, at: Vector2i, path: Array[Vector2i] = [], forced: bool = false) -> void:
	record_move_feedback(unit, unit.hex_coordinate, at, path, forced)
	if arena != null:
		movement_origin[String(unit.name)] = unit.hex_coordinate
	grid.set_occupied(unit.hex_coordinate, false)
	unit.hex_coordinate = at
	unit.position = grid.hex_to_pixel(at)
	grid.set_occupied(at, true)
	if arena != null:
		arena.moved(unit)


func _landing(unit: Unit, protected_landing: bool = false, forced: bool = false) -> void:
	var spike := grid.is_hazard(unit.hex_coordinate)
	var fall := false
	var drop_damage := 0
	var distance := 0
	if arena != null:
		var before: Vector2i = movement_origin.get(String(unit.name), unit.hex_coordinate)
		distance = grid.hex_distance(before, unit.hex_coordinate)
		movement_origin.erase(String(unit.name))
		fall = forced and grid.elevation(before) > grid.elevation(unit.hex_coordinate)
		if fall and arena.spatial != null:
			drop_damage = grid.spatial_fall(before, unit.hex_coordinate)
	if (spike or (fall and drop_damage == 0)) and not protected_landing:
		var damage: int = Resolver.landing_preview(unit, unit.hex_coordinate).final if spike else 2
		if special != null:
			damage *= int(special.rules.hazard)
		unit.take_damage(damage * (2 if unit.special_id == "MAGNET" else 1))
		if unit.is_alive():
			unit.statuses.apply("bleeding", "spikes")
	if drop_damage > 0 and unit.is_alive() and not protected_landing:
		arena.spatial.count("falls")
		unit.take_damage(drop_damage)
		_note("%s坠落，损失 %d 点生命。" % [unit.display_name, drop_damage])
		if unit.is_alive():
			unit.statuses.apply("weak", "cliff")
	if arena != null and arena.spatial != null:
		arena.spatial.landed(unit, distance, forced)
	if special != null:
		special.landed(unit)
	if arena != null and arena.ecology != null:
		arena.ecology.landed(unit, distance)
	if arena != null and unit.is_alive() and unit.auxiliary.is_empty():
		arena.landed(unit)
		if forced and distance > 0 and not unit.enemy:
			arena.anchor_after_displacement(unit)


func resolve_core_landing(unit: Unit, movement_type: int, protected_landing: bool = false) -> void:
	_landing(unit, protected_landing, movement_type in [Effect.Type.PUSH, Effect.Type.PULL])


func consume_core_climb(unit: Unit, at: Vector2i, steps: int) -> void:
	if arena != null and unit.quick_climb and grid.uses_climb_perk(unit.hex_coordinate, at, steps):
		unit.quick_climb = false


func apply_forced_move(source: Unit, target: Unit, distance: int, pull: bool = false, origin: Vector2i = INVALID_HEX) -> bool:
	var force_context := {} if origin == INVALID_HEX else {"forced_origin": origin}
	if arena != null and not target.enemy:
		for ally: Unit in player_units:
			if ally == target or not ally.is_alive() or ally.special_id != "MAGNET" or grid.hex_distance(ally.hex_coordinate, target.hex_coordinate) > 2:
				continue
			if resolver.forced_move_plan(source, ally, distance, pull, force_context).valid:
				target = ally
				_note("磁石承接了相邻队友的位移。")
				break
	var plan := resolver.forced_move_plan(source, target, distance, pull, force_context)
	if not plan.valid:
		return false
	if plan.braced_consumed:
		target.statuses.remove("braced")
	if plan.will_move:
		if arena != null and arena.spatial != null:
			target.action_memory.record_forced_move(String(source.name))
		var path: Array[Vector2i] = []
		if record_feedback:
			path.assign(plan.get("path", []))
		_move_actor(target, plan.destination, path, true)
		_landing(target, plan.braced_consumed, true)
	return true


func enemy_plan(unit: Unit) -> Dictionary:
	var targets := allies().filter(func(dog: Unit) -> bool: return dog.is_alive())
	targets.sort_custom(func(a: Unit, b: Unit) -> bool:
		var a_distance := grid.hex_distance(unit.hex_coordinate, a.hex_coordinate)
		var b_distance := grid.hex_distance(unit.hex_coordinate, b.hex_coordinate)
		if arena != null and a_distance == b_distance and (a.special_id in ["DECOY", "MINDREADER"]) != (b.special_id in ["DECOY", "MINDREADER"]):
			return a.special_id in ["DECOY", "MINDREADER"]
		return a_distance < b_distance if a_distance != b_distance else a.stable_order < b.stable_order)
	for dog: Unit in targets:
		if _attack_reason(unit, dog.hex_coordinate).is_empty():
			return {"action": "attack", "hex": dog.hex_coordinate, "label": "普攻 → " + dog.display_name, "target": String(dog.name)}
	if targets.is_empty() or unit.statuses.has("rooted"):
		return {"action": "wait", "hex": unit.hex_coordinate, "label": "等待"}
	var closest: Unit = targets[0]
	var best := unit.hex_coordinate
	var costs := grid.navigation_costs(closest.hex_coordinate) if arena != null else {}
	var remaining := int(costs.get(best, 999)) if arena != null else grid.hex_distance(best, closest.hex_coordinate)
	var positioning := arena != null and arena.spatial != null
	var best_score: int = remaining * 5 - (arena.spatial.enemy_position_score(unit, best) if positioning else 0)
	for at: Vector2i in grid.get_movement_range(unit.hex_coordinate, unit.move_range_per_ap):
		var distance := int(costs.get(at, 999)) if arena != null else grid.hex_distance(at, closest.hex_coordinate)
		var score: int = distance * 5 - (arena.spatial.enemy_position_score(unit, at) if positioning else 0)
		if not grid.is_hazard(at) and score < best_score:
			best = at
			best_score = score
	var result := {"action": "move" if best != unit.hex_coordinate else "wait", "hex": best,
		"label": "接近 → " + closest.display_name if best != unit.hex_coordinate else "等待"}
	if result.action == "move":
		result.target = String(closest.name)
	return result


func _enemy_action(unit: Unit) -> void:
	if arena != null and (unit.ap == 0 or arena.execute(unit)):
		return
	var plan := enemy_plan(unit)
	match plan.action:
		"attack": _attack(unit, plan.hex)
		"move":
			var path: Array[Vector2i] = []
			if record_feedback:
				path = grid.get_shortest_path(unit.hex_coordinate, plan.hex, unit.move_range_per_ap)
			_move_actor(unit, plan.hex, path)
			_landing(unit)
			_note("%s逼近。" % unit.display_name)
			if arena != null and arena.ecology != null:
				arena.prepare_after_approach(unit)


func visible_intents() -> Dictionary:
	var intents: Dictionary = {}
	var obscured := posmod(seed_value, enemy_units.size())
	var high := player_units.any(func(unit: Unit) -> bool: return unit.is_alive() and unit.stress >= 50)
	for index in enemy_units.size():
		var unit := enemy_units[index]
		if unit.is_alive():
			var fallback := enemy_plan(unit)
			intents[String(unit.name)] = arena.label(unit, fallback, high and index == obscured) if arena != null else ("？（高压）" if high and index == obscured else fallback.label)
	return intents


func intent_view(unit: Unit, text: String = "") -> Dictionary:
	if text.is_empty():
		text = String(visible_intents().get(String(unit.name), "观察中"))
	var category := "other"
	if text.begins_with("？"):
		category = "hidden"
	elif arena != null:
		category = arena.intent_category(unit, enemy_plan(unit))
	else:
		category = String(enemy_plan(unit).action)
	if category == "attack" and text.begins_with("普攻") and not text.contains("伤害"):
		text += " · 基础伤害 %d" % unit.attack_power
	return {"category": category, "text": text}


func _on_died(unit: Unit) -> void:
	if record_feedback:
		feedback_events.append({"kind": "fall", "unit": unit})
	unit.panic_slot = -1
	grid.set_occupied(unit.hex_coordinate, false)
	_note(("%s精神崩溃而死。" % unit.display_name) if unit.mental_death else ("%s倒下。" % unit.display_name))
	if arena != null and arena.ecology != null and arena.state.plans.get(String(unit.name), {}).get("kind") == "ecology":
		arena.state.plans.erase(String(unit.name))
		arena.ecology.counter(unit, "蓄力时被击败")
	if not unit.enemy and unit.auxiliary.is_empty():
		for ally: Unit in player_units:
			if ally.is_alive():
				ally.add_stress(10 + 5 * int(unit.special_id == "CONDUCTOR"), "ally_death")
				ally.lone = ally.special_id == "LONER"
	if arena != null and unit.auxiliary.is_empty():
		arena.death(unit)


func _check_outcome() -> void:
	if not outcome.is_empty():
		return
	if not player_units.any(func(unit: Unit) -> bool: return unit.is_alive()):
		outcome = "defeat"
	elif (arena != null and (arena.state.rescued or (arena.spatial != null and arena.spatial.state.complete))) or not enemy_units.any(
			func(unit: Unit) -> bool: return unit.is_alive()):
		outcome = "victory"
	if not outcome.is_empty():
		for unit: Unit in actors:
			unit.set_acting(false)


func _finish() -> void:
	_check_outcome()
	if outcome.is_empty() and active() != null and not active().is_alive():
		end_turn()
	else:
		_publish_progress()


func _publish_progress() -> void:
	if outcome.is_empty():
		committed.emit()
	elif not result_published:
		result_published = true
		finished.emit(result_record())


func result_record(legacy_terminal: bool = false) -> Dictionary:
	var crate_broken := crate_hex != INVALID_HEX and grid.get_object_at(crate_hex) == null
	var record := Result.capture(context, grid.battlefield_data.battlefield_id, snapshot(), actors, crate_broken, legacy_terminal)
	if arena != null:
		record.encounter_id = arena.config.id
		record.sources = _demo_sources()
	return record


func _demo_sources() -> Array[Dictionary]:
	var sources := Catalog.crate_sources(arena.config.map, grid)
	if outcome == "victory":
		var category: String = arena.config.kind
		var source := {"id": "encounter_victory", "label": {"normal": "普通遭遇", "elite": "精英遭遇", "boss": "首领"}[category],
			"condition": "完成接应" if arena.state.rescued else "完成战斗目标", "item": "",
			"kind": "echoes", "amount": int(Catalog.content().rewards[category])}
		if category == "elite" and arena.ecology != null and String(arena.config.id).begins_with("ecology_"):
			source.amount = int(Catalog.Ecology.data().elite_reward)
		sources.push_front(source)
		var legacy_chapter := 1 if arena.config.map in ["M01", "M02", "M03", "M04"] else 2
		var chapter_index := int(arena.config.get("chapter", legacy_chapter)) - 1
		var chapter: Dictionary = Catalog.arenas().chapters[chapter_index]
		if category in ["elite", "boss"]:
			var relic_id: String = chapter[category + "_relic"]
			if category == "elite":
				relic_id = _elite_relic_id(chapter_index, relic_id)
			if relic_id.is_empty():
				sources.append({"id": "encounter_relic", "label": "遭遇遗物", "condition": "战斗胜利",
					"item": "", "kind": "echoes", "amount": 35})
			else:
				sources.append({"id": "encounter_relic", "label": "遭遇遗物", "condition": "战斗胜利",
					"item": relic_id, "kind": "relic", "amount": 1})
		if category == "boss":
			sources.append({"id": "boss_lesson", "label": "首领课程", "condition": "击败首领",
				"item": "boss_lesson", "kind": "lesson", "amount": 1})
	return sources


# 一章有两场精英时，第二场不再重复同一件遗物；优先给未持有的规则/触发遗物。
func _elite_relic_id(chapter_index: int, preferred: String) -> String:
	var pool: Array = ["R03", "R06", "R07", "R08", "R05"] if chapter_index == 0 else ["R05", "R06", "R07", "R08", "R03"]
	if preferred not in pool:
		pool.push_front(preferred)
	var owned := {}
	for row: Variant in arena.config.get("relics", []):
		if row is Dictionary:
			owned[str(row.get("id", ""))] = true
	for id: String in pool:
		if not owned.has(id):
			return id
	return preferred


func _note(message: String) -> void:
	log_lines.append(message)
	if log_lines.size() > 4:
		log_lines.pop_front()


func _unit_data(unit: Node2D) -> Dictionary:
	return {"id": String(unit.name)}


func record_cue(unit: Unit, at: Vector2i, kind: String) -> void:
	if record_feedback:
		feedback_events.append({"kind": kind, "unit": unit, "hex": at, "origin": unit.hex_coordinate})


func record_move_feedback(unit: Unit, from: Vector2i, to: Vector2i, path: Array[Vector2i], forced: bool) -> void:
	if record_feedback and from != to:
		feedback_events.append({"kind": "shove" if forced else "move", "unit": unit, "origin": from,
			"path": [to] if path.is_empty() else path})


func _record_health(amount: int, unit: Unit, kind: String) -> void:
	if record_feedback:
		feedback_events.append({"kind": kind, "unit": unit, "hp": unit.hp, "amount": amount})


func _emit_combat_event(kind: String, event: Dictionary) -> void:
	if record_feedback and kind == "EFFECT" and event.success:
		var target := grid.get_node_or_null(NodePath(String(event.target))) as Unit
		if target != null:
			if event.effect == Effect.Type.DAMAGE and event.get("guard_consumed", false):
				var index := feedback_events.size()
				if int(event.actual) > 0:
					while index > 0:
						index -= 1
						var impact := feedback_events[index]
						if impact.kind == "hit" and impact.unit == target:
							break
				feedback_events.insert(index, {"kind": "block", "unit": target})
			elif event.effect == Effect.Type.APPLY_STATUS and event.status == "guard" and event.source_type != "BRACE":
				record_cue(target, target.hex_coordinate, "guard")
			elif event.effect == Effect.Type.ADD_STRESS and int(event.get("stress_applied", 0)) > 0 and target.is_alive():
				feedback_events.append({"kind": "stress", "unit": target, "amount": int(event.stress_applied)})
	if arena != null:
		arena.combat_event(kind, event)
	if special != null:
		special.combat_event(kind, event)
	if arena != null and arena.ecology != null:
		arena.ecology.combat_event(kind, event)


func snapshot() -> Dictionary:
	var units: Array = []
	for unit: Unit in actors:
		units.append({"id": String(unit.name), "hex": [unit.hex_coordinate.x, unit.hex_coordinate.y],
			"hp": unit.hp, "ap": unit.ap, "stress": unit.stress, "turns": unit.statuses.own_turns_started,
			"statuses": unit.statuses.entries.duplicate(true), "panic_slot": unit.panic_slot,
			"resolve": {"state": unit.resolve_state, "id": unit.resolve_id, "triggered": unit.resolve_triggered},
			"cooldowns": unit.skill_cooldowns.duplicate(true), "memory": {
				"moved": unit.action_memory.active_move_hexes_this_turn,
				"skill": unit.action_memory.used_active_skill_this_turn,
				"family": unit.action_memory.last_active_skill_family}})
	var crates: Array = []
	for at: Vector2i in grid.objects:
		crates.append([at.x, at.y, grid.get_object_at(at).hp])
	var result := {"team": team.duplicate(), "seed": seed_value, "round": round_number, "order": order.duplicate(), "turn_index": turn_index,
		"outcome": outcome, "units": units, "backpack": backpack.duplicate(true), "intents": visible_intents(), "crates": crates, "log": log_lines.duplicate()}
	if not departure.is_empty():
		result.departure = departure.duplicate(true)
	if arena != null:
		result.arena = arena.snapshot()
	if special != null:
		result.arena["p3"] = special.snapshot()
	return result


func _restore(payload: Dictionary) -> String:
	if arena != null:
		round_number = int(payload.get("round", 1))
		if not arena.restore_ground():
			return "专属战场机关存档无效。"
	var validation := preload("res://run/core_save.gd").validate_battle(payload, self)
	if not validation.is_empty():
		return validation
	for unit: Unit in actors:
		grid.set_occupied(unit.hex_coordinate, false)
	var crate_positions: Array[Vector2i] = []
	crate_positions.assign(grid.objects.keys())
	for at: Vector2i in crate_positions:
		var object := grid.get_object_at(at)
		var remaining := 0
		for saved: Array in payload.crates:
			if at == Vector2i(int(saved[0]), int(saved[1])):
				remaining = int(saved[2])
		if remaining == 0:
			object.take_damage(object.hp)
		else:
			object.hp = remaining
	for i in actors.size():
		var unit := actors[i]
		var saved: Dictionary = payload.units[i]
		unit.hex_coordinate = Vector2i(int(saved.hex[0]), int(saved.hex[1]))
		unit.position = grid.hex_to_pixel(unit.hex_coordinate)
		_restore_condition(unit, saved)
		unit.ap = int(saved.ap)
		unit.skill_cooldowns = saved.cooldowns.duplicate(true)
		for id: String in unit.skill_cooldowns:
			unit.skill_cooldowns[id] = int(unit.skill_cooldowns[id])
		unit.action_memory.active_move_hexes_this_turn = int(saved.memory.moved)
		unit.action_memory.used_active_skill_this_turn = saved.memory.skill
		unit.action_memory.last_active_skill_family = int(saved.memory.family)
		if unit.is_alive():
			grid.set_occupied(unit.hex_coordinate, true)
		else:
			unit.hide()
	if arena != null:
		var living := player_units.filter(func(unit: Unit) -> bool: return unit.is_alive()).size()
		for unit: Unit in player_units:
			unit.lone = unit.special_id == "LONER" and living == 1
	round_number = int(payload.round)
	order.assign(payload.order.map(func(id: Variant) -> int: return int(id)))
	turn_index = int(payload.turn_index)
	outcome = payload.outcome
	backpack = payload.backpack.duplicate(true)
	for item: Dictionary in backpack:
		if not item.is_empty():
			item.count = int(item.count)
	log_lines.assign(payload.log)
	if not outcome.is_empty():
		return ""
	if arena != null and waiting_for_order():
		return "" if visible_intents() == payload.intents else "预警与存档不符。"
	if active() == null or active().enemy or not active().is_alive() or visible_intents() != payload.intents:
		return "行动队列或意图与存档不符。"
	active().set_acting(true)
	return ""


func _restore_condition(unit: Unit, row: Dictionary) -> void:
	unit.hp = int(row.hp)
	unit.stress = int(row.stress)
	unit.panic_slot = int(row.panic_slot)
	unit.statuses.own_turns_started = int(row.turns)
	unit.statuses.entries = row.statuses.duplicate(true)
	for status: String in unit.statuses.entries:
		unit.statuses.entries[status].expires_after = int(unit.statuses.entries[status].expires_after)
	var resolve: Dictionary = row.get("resolve", {})
	unit.resolve_state = String(resolve.get("state", ""))
	unit.resolve_id = String(resolve.get("id", ""))
	unit.resolve_triggered = bool(resolve.get("triggered", false))

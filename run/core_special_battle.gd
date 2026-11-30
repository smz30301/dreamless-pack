extends RefCounted

const Specials = preload("res://run/core_special_catalog.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Resolver = preload("res://combat/combat_effect_resolver.gd")
const Unit = preload("res://run/core_unit.gd")
const Catalog = preload("res://run/core_demo_catalog.gd")
const INVALID := Vector2i(999, 999)

var battle: Node
var grid: Node
var settings: Dictionary
var rules := Specials.balance()
var state: Dictionary


func _init(controller: Node, config: Dictionary, saved: Dictionary) -> void:
	battle = controller
	grid = controller.grid
	settings = config
	state = saved.duplicate(true) if not saved.is_empty() else {
		"flags": {}, "holds": {}, "mines": {}, "fire": {}, "echoes": [], "partners": {}, "metrics": {}, "links": {},
	}
	grid.set_meta("p3_runtime", self)


func spawn_helpers(restoring: bool) -> void:
	for owner: Unit in battle.player_units:
		var key := owner.special_id
		if key not in ["ROCK_TAMER", "BONE_PRIEST"]:
			continue
		var record: Dictionary = settings.partners.get(identity(owner), {})
		var tier := growth(owner)
		var rock := key == "ROCK_TAMER"
		for index in 1 if rock else 2:
			var proxy := Unit.new()
			proxy.name = "A%d_%d" % [owner.stable_order, index]
			proxy.marker = "R" if rock else str(index + 1)
			proxy.display_name = "岩伴" if rock else "骨犬 %d" % (index + 1)
			proxy.auxiliary = "rock" if rock else "bone"
			proxy.owner_slot = owner.stable_order
			proxy.template_id = proxy.auxiliary
			proxy.max_hp = int(rules.pet_hp[tier]) if rock else int(rules.bone_hp) + (4 if tier == 1 else 0)
			proxy.attack_power = int(rules.pet_atk[tier]) if rock else int(rules.bone_attack) + (2 if tier == 1 else 0)
			proxy.agility = 4 if rock else 3
			proxy.max_ap = 2 if rock else 1
			proxy.move_range_per_ap = int(rules.pet_move[tier]) if rock else 2
			proxy.attack_range = 1
			var open := _open_near(owner.hex_coordinate, 2)
			var deployed := not restoring and rock and owner.is_alive() and int(record.get("hp", proxy.max_hp)) > 0 and open != INVALID
			battle._spawn(proxy, open if open != INVALID else owner.hex_coordinate, deployed)
			if restoring:
				proxy.statuses.guard_power = _flag(proxy, "guard_saved", 2)
			if deployed and not record.is_empty():
				proxy.hp = mini(int(record.hp), proxy.max_hp)
				var condition: Dictionary = record.get("condition", {})
				proxy.statuses.entries = condition.get("statuses", {}).duplicate(true)
				proxy.statuses.own_turns_started = int(condition.get("turns", 0))
				proxy.statuses.guard_power = int(condition.get("guard", 2))


func snapshot() -> Dictionary:
	for unit: Unit in battle.actors:
		if not unit.auxiliary.is_empty():
			flags(unit).guard_saved = unit.statuses.guard_power
		if unit.auxiliary != "rock":
			continue
		var id := identity(battle.player_units[unit.owner_slot])
		var prior: Dictionary = settings.partners.get(id, {})
		state.partners[id] = {"hp": unit.hp, "revived": bool(prior.get("revived", false)),
			"condition": {"statuses": unit.statuses.entries.duplicate(true), "turns": unit.statuses.own_turns_started,
				"guard": unit.statuses.guard_power}}
	return state.duplicate(true)


func identity(unit: Unit) -> String:
	return String(unit.get_meta("persistent_dog_id", unit.name))


func growth(unit: Unit) -> int:
	return int(settings.growth.get(identity(unit), 0))


func attach(unit: Unit) -> void:
	var tier := growth(unit)
	if tier == 0 or not rules.growth_stats.has(unit.special_id):
		return
	var additions: Dictionary = rules.growth_stats[unit.special_id][tier - 1]
	for stat: String in additions:
		unit.set(stat, int(unit.get(stat)) + int(additions[stat]))


func flags(unit: Unit) -> Dictionary:
	var key := String(unit.name)
	if not state.flags.has(key):
		state.flags[key] = {}
	return state.flags[key]


func _flag(unit: Unit, key: String, fallback: int = 0) -> int:
	return int(state.flags.get(String(unit.name), {}).get(key, fallback))


func summary(unit: Unit) -> String:
	var parts := PackedStringArray()
	if unit.auxiliary == "rock":
		parts.append("伙伴")
	if unit.enemy and _size(unit) >= 3:
		parts.append("重型 · 抵抗抓投和击倒")
	for key: String in {"wet": "潮湿", "balance": "失衡", "down": "倒地", "marked": "雷标", "stance": "架戟", "blast_guard": "防爆"}:
		if _flag(unit, key) > 0:
			parts.append({"wet": "潮湿", "balance": "失衡", "down": "倒地", "marked": "雷标", "stance": "架戟", "blast_guard": "防爆"}[key])
	if _held(unit):
		parts.append("受抓取")
	match unit.special_id:
		"SHADOW": parts.append("连斩 %d/%d" % [_flag(unit, "combo"), rules.combo_cap])
		"BONE_PRIEST": parts.append("骨骸 %d/%d" % [_flag(unit, "bones", int(rules.bones_start)), rules.bones_cap])
		"ASH_MEDIC": parts.append("医材 %d/%d" % [_flag(unit, "medical", int(rules.medical)), rules.medical])
		"THUNDER": parts.append("雷能 %d/%d" % [_flag(unit, "charge", 1), rules.charge_cap])
	return " · ".join(parts)


func _size(unit: Unit) -> int:
	if unit.has_meta("enemy_size"):
		return int(unit.get_meta("enemy_size"))
	return 3 if unit.template_id in rules.heavy else (2 if unit.template_id in rules.medium else 1)


func _held(unit: Unit) -> bool:
	for hold: Dictionary in state.holds.values():
		if hold.get("unit", "") == String(unit.name):
			return true
	return false


func _control(unit: Unit, key: String, actor: Unit) -> void:
	if not unit.is_alive() or _size(unit) >= 3:
		return
	var f := flags(unit)
	if int(f.get("control_" + key, -1)) == battle.round_number:
		return
	f["control_" + key] = battle.round_number
	f[key] = 2 if key == "balance" else 1
	_metric(actor, "control", 1)


func _helpers(owner: Unit, include_dead: bool = false) -> Array:
	return battle.actors.filter(func(unit: Unit) -> bool:
		return unit.owner_slot == owner.stable_order and (include_dead or unit.is_alive()))


func _nearest(units: Array, at: Vector2i) -> Unit:
	if units.is_empty():
		return null
	var best: Unit = units[0]
	for unit: Unit in units:
		if grid.hex_distance(unit.hex_coordinate, at) < grid.hex_distance(best.hex_coordinate, at):
			best = unit
	return best


func _open_near(at: Vector2i, distance: int) -> Vector2i:
	for step in range(1, distance + 1):
		for tile: Vector2i in _range(at, step):
			if tile != at and not grid.is_blocked(tile) and not grid.is_hazard(tile):
				return tile
	return INVALID


func _range(at: Vector2i, radius: int) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for tile: Vector2i in grid.cells:
		if grid.hex_distance(tile, at) <= radius:
			tiles.append(tile)
	return tiles


func _dash(source: Unit, target: Vector2i, limit: int, mantle: bool = false) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if source.statuses.has("rooted"):
		return result
	var reachable: Array[Vector2i] = grid.short_mantle(source.hex_coordinate, limit) if mantle else grid.get_movement_range(source.hex_coordinate, limit)
	for at: Vector2i in reachable:
		if grid.hex_distance(at, target) == 1:
			result.append(at)
	return result


func _line(source: Unit, at: Vector2i) -> bool:
	var delta := at - source.hex_coordinate
	return delta.x == 0 or delta.y == 0 or delta.x == -delta.y


func _mine_key(at: Vector2i) -> String:
	return "%d,%d" % [at.x, at.y]


func _hex(row: Array) -> Vector2i:
	return Vector2i(int(row[0]), int(row[1]))


func _unit(id: String, include_dead: bool = false) -> Unit:
	for unit: Unit in battle.actors:
		if String(unit.name) == id and (include_dead or unit.is_alive()):
			return unit
	return null


func _hold_for(source: Unit, at: Vector2i, shared: bool) -> String:
	var id := String(source.name)
	if state.holds.has(id) and _hold_matches(state.holds[id], at):
		return id
	if shared:
		for ally: Unit in battle.player_units:
			var key := String(ally.name)
			if ally.special_id == "IRON_JAW" and ally.is_alive() and state.holds.has(key) and _hold_matches(state.holds[key], at):
				return key
	return ""


func _hold_matches(row: Dictionary, at: Vector2i) -> bool:
	if row.has("unit"):
		var unit := _unit(row.unit)
		return unit != null and unit.hex_coordinate == at
	return _hex(row.at) == at and grid.get_object_at(at) != null


func _can_hold(unit: Unit, max_size: int) -> bool:
	return unit != null and unit.enemy and _size(unit) <= max_size and not _held(unit) and not unit.statuses.has("braced") and _flag(unit, "hold_round", -1) < battle.round_number


func _available_ap(unit: Unit, resource: String, initial: int, required: int) -> bool:
	return _flag(unit, resource, initial) >= required


func targets(source: Unit, skill: Resource, at: Vector2i) -> Array:
	var empty: Array[Unit] = []
	var spec := Specials.skill_spec(skill.id)
	var kind: String = spec.target
	var range_value: int = skill.range
	var tier := growth(source)
	if source.special_id == "MIND_GAP" and tier == 2:
		range_value += 1
	range_value = grid.spatial_range(range_value, source.hex_coordinate, at, skill.id)
	var distance: int = grid.hex_distance(source.hex_coordinate, at)
	if distance > range_value or not grid.cells.has(at) or not grid.has_los(source.hex_coordinate, at):
		return empty
	var unit: Unit = battle.unit_at(at)
	var foe := unit != null and unit.enemy
	var ally := unit != null and not unit.enemy
	var helper := _nearest(_helpers(source), at) if source.special_id in ["ROCK_TAMER", "BONE_PRIEST"] else null
	match kind:
		"enemy":
			if skill.id == "p3_hook":
				return [unit] if _can_hold(unit, 2) and not state.holds.has(String(source.name)) else empty
			return [unit] if foe else empty
		"line_enemy": return [unit] if foe and _line(source, at) else empty
		"held_or_down": return [unit] if foe and (_held(unit) or _flag(unit, "down") > 0) else empty
		"lift":
			if state.holds.has(String(source.name)):
				return empty
			var object: Node2D = grid.get_object_at(at)
			if _can_hold(unit, 2 if tier == 1 else 1):
				return [unit]
			if object != null and int(rules.weights.get(object.object_type, 3)) <= (2 if tier == 1 else 1):
				return [source]
		"throw", "psychic_throw":
			return [unit if unit != null else source] if not _hold_for(source, at, kind == "psychic_throw").is_empty() and not destinations(source, skill, at).is_empty() else empty
		"self": return [source] if unit == source else empty
		"dash": return [unit] if foe and not destinations(source, skill, at).is_empty() else empty
		"combo": return [unit] if foe and _flag(source, "combo") > 0 else empty
		"near_self":
			if source != unit:
				return empty
			var radius: int = skill.range
			return _area_foes(at, radius, source)
		"direction": return [source] if distance == 1 else empty
		"pet_enemy":
			if not foe or helper == null or _flag(source, "command_round", -1) == battle.round_number:
				return empty
			var nearby: bool = grid.hex_distance(helper.hex_coordinate, at) == 1
			return [unit] if nearby or (skill.id == "p3_pet_raid" and not _dash(helper, at, helper.move_range_per_ap).is_empty()) else empty
		"pet_friend":
			if not ally or helper == null or helper == unit or _flag(source, "command_round", -1) == battle.round_number:
				return empty
			if grid.hex_distance(helper.hex_coordinate, at) == 1 or not _dash(helper, at, helper.move_range_per_ap).is_empty():
				return [unit]
		"summon":
			if not grid.is_blocked(at) and _available_ap(source, "bones", int(rules.bones_start), 1) and _helpers(source).size() < 2:
				return [source]
		"bone_order":
			if helper != null and ((foe and (grid.hex_distance(helper.hex_coordinate, at) == 1 or not _dash(helper, at, helper.move_range_per_ap).is_empty()))
				or (ally and unit.owner_slot == source.stable_order and unit.auxiliary == "bone")):
				return [unit]
		"own_bone": return [unit] if ally and unit.owner_slot == source.stable_order and unit.auxiliary == "bone" else empty
		"heal", "heal_or_guard":
			if ally and unit.core_accepts_support(source) and _available_ap(source, "medical", int(rules.medical), 1) and (
						unit.hp < unit.max_hp or (kind == "heal" and unit.statuses.has("bleeding")) or
						(kind == "heal_or_guard" and not unit.statuses.has("guard"))):
				return [unit]
		"mine":
			var count: int = state.mines.values().filter(func(row: Dictionary) -> bool: return row.owner == String(source.name)).size()
			if not grid.is_blocked(at) and not state.mines.has(_mine_key(at)) and count < int(rules.mines_cap):
				return [source]
		"ready_mine":
			var mine: Dictionary = state.mines.get(_mine_key(at), {})
			if mine.get("owner", "") == String(source.name) and int(mine.armed) <= battle.round_number:
				return [source]
		"future_enemy", "future_ally":
			if (kind == "future_enemy" and foe and _size(unit) < 3 and not unit.statuses.has("braced")) or (kind == "future_ally" and ally):
				var index: int = battle.order.find(unit.stable_order)
				var end: int = battle.order.size() - 1
				if index > battle.turn_index and (index < end if kind == "future_enemy" else index > battle.turn_index + 1) and _flag(unit, "time_round", -1) != battle.round_number:
					return [unit]
		"echo": return [unit] if ally and _flag(unit, "echo") == 0 else empty
		"mark": return [unit] if foe else empty
		"bolt", "chain":
			if foe and _available_ap(source, "charge", 1, 1 if kind == "bolt" else 2):
				return [unit]
	return empty


func destinations(source: Unit, skill: Resource, at: Vector2i) -> Array[Vector2i]:
	if skill.id == "p3_draw":
		return _dash(source, at, skill.range, true)
	var result: Array[Vector2i] = []
	var reach: int = skill.range + int(growth(source) == 2)
	for landing: Vector2i in _range(at, reach):
		if landing != at and landing != source.hex_coordinate:
			result.append(landing)
	return result


func _area_foes(at: Vector2i, radius: int, source: Unit) -> Array[Unit]:
	var result: Array[Unit] = []
	for unit: Unit in battle.enemy_units:
		if unit.is_alive() and grid.hex_distance(at, unit.hex_coordinate) <= radius and grid.has_los(source.hex_coordinate, unit.hex_coordinate):
			result.append(unit)
	return result


func _metric(actor: Unit, key: String, amount: int) -> void:
	var id := identity(actor)
	if actor.auxiliary != "":
		id = identity(battle.player_units[actor.owner_slot]) + "/" + actor.auxiliary
	if not state.metrics.has(id):
		state.metrics[id] = {}
	var row: Dictionary = state.metrics[id]
	row[key] = int(row.get(key, 0)) + amount


func record_received(amount: int, unit: Unit) -> void:
	_metric(unit, "received", amount)


func record_healing(unit: Unit, amount: int) -> void:
	_metric(unit, "healing", amount)


func _link(id: String) -> void:
	state.links[id] = int(state.links.get(id, 0)) + 1


func _resolve(source: Unit, target: Node2D, type: int, amount: int, label: String = "P3", blast: bool = false) -> void:
	if not is_instance_valid(target) or not target.is_alive() or not source.is_alive():
		return
	var effect := Effect.make(type, amount)
	var context := Resolver.action_context(source, label)
	context["p3_final"] = true
	context["p3_blast"] = blast
	battle.resolver.resolve(source, target, [effect], target.hex_coordinate, label, context)


func _hit(source: Unit, target: Node2D, amount: int) -> void:
	_resolve(source, target, Effect.Type.DAMAGE, amount)


func _guard(unit: Unit, source: Unit, bonus: int = 0) -> void:
	unit.statuses.apply("guard", String(source.name), 1, true)
	unit.statuses.guard_power += bonus
	if unit.auxiliary == "rock" and source.special_id == "ASH_MEDIC":
		_link("medic_rock")


func _throw(source: Unit, skill: Resource, at: Vector2i, chosen: Vector2i, force: int) -> void:
	var holder := _hold_for(source, at, skill.id == "p3_psychic_throw")
	var row: Dictionary = state.holds[holder]
	state.holds.erase(holder)
	var thrown: Unit = _unit(row.get("unit", ""))
	var object: Node2D = grid.get_object_at(at) if thrown == null else null
	var last := at
	for tile: Vector2i in grid.get_hex_line(at, chosen).slice(1):
		if not grid.cells.has(tile):
			break
		if not grid.forced_step(last, tile):
			break
		if grid.is_blocked(tile):
			var other: Node2D = battle.unit_at(tile)
			if other == null:
				other = grid.get_object_at(tile)
			if other == null or other is Unit and not other.enemy and thrown == null:
				break
			_hit(source, other, force)
			break
		last = tile
	if thrown != null:
		if last != at:
			_move(thrown, last, true)
		_hit(source, thrown, force)
		if holder != String(source.name):
			_link("grip_psychic")
	elif object != null:
		if battle.arena.spatial == null or last == at or not battle.arena.spatial.transport_crate(object, last):
			_hit(source, object, object.hp + force)


func _move(unit: Unit, at: Vector2i, forced: bool = false) -> void:
	var path: Array[Vector2i] = []
	battle._move_actor(unit, at, path, forced)
	battle._landing(unit, false, forced)


func _chase(helper: Unit, enemy: Unit, amount: int) -> bool:
	var at := enemy.hex_coordinate
	if grid.hex_distance(helper.hex_coordinate, at) != 1:
		var cells := _dash(helper, at, helper.move_range_per_ap)
		if cells.is_empty():
			return false
		_move(helper, cells[0])
	_hit(helper, enemy, amount)
	return true


func _add_combo(source: Unit, count: int) -> void:
	flags(source).combo = mini(int(rules.combo_cap), _flag(source, "combo") + count)
	flags(source).combo_round = battle.round_number


func _resource(source: Unit, key: String, change: int, default: int, cap: int) -> void:
	flags(source)[key] = clampi(_flag(source, key, default) + change, 0, cap)


func _push(source: Unit, target: Unit, force: int) -> void:
	var distance := force - int(_size(target) >= 3)
	if target.is_alive() and distance > 0:
		battle.apply_forced_move(source, target, distance)


func _water(source: Unit, cells: Array[Vector2i], damage: int, force: int) -> void:
	for tile: Vector2i in cells:
		state.fire.erase(_mine_key(tile))
		_water_switch(tile)
		var unit: Unit = battle.unit_at(tile)
		if unit == null or not unit.enemy:
			continue
		_hit(source, unit, damage)
		if unit.is_alive():
			flags(unit).wet = 3 if growth(source) == 2 else 2
			if force > 0:
				_push(source, unit, force)


func _water_switch(tile: Vector2i) -> void:
	var spatial: Variant = battle.arena.spatial
	if spatial != null and spatial.definition.has("bridge") and Catalog.axial(spatial.definition.fixture.at) == tile:
		spatial.tide_hold()
	for row: Dictionary in battle.arena.map.get("switches", []):
		if Catalog.axial(row.at) != tile:
			continue
		if row.id in ["west", "east", "reflector", "cycle_a"]:
			battle.arena.state.switches[row.id] = battle.round_number + 1
			if spatial != null:
				spatial.count("mechanism")
			battle.arena.restore_ground()


func _explode(key: String, source: Unit) -> void:
	var row: Dictionary = state.mines.get(key, {})
	if row.is_empty():
		return
	state.mines.erase(key)
	var radius := 2 if growth(source) == 1 else 1
	var damage := Specials.amount("p3_detonate", source)
	var at := _hex(row.at)
	var affected := {}
	for tile: Vector2i in _range(at, radius):
		var target: Node2D = battle.unit_at(tile)
		if target == null:
			target = grid.get_object_at(tile)
		if target != null and not affected.has(target) and grid.has_los(at, tile):
			affected[target] = true
			_resolve(source, target, Effect.Type.DAMAGE, damage, "P3", true)
			if battle.arena.spatial != null and target is Unit and target.is_alive() and _size(target) < 3:
				battle.apply_forced_move(source, target, 1, false, at)
	battle._note("地雷爆破，范围内敌我均会受损。")


func cast(source: Unit, skill: Resource, at: Vector2i, chosen: Vector2i) -> void:
	var target: Unit = battle.unit_at(at)
	var id: String = skill.id.trim_prefix("p3_")
	var damage := Specials.amount(skill.id, source)
	var tier := growth(source)
	var own := flags(source)
	match id:
		"hook", "lift":
			var hold := {"at": [at.x, at.y]}
			if target != null:
				hold["unit"] = String(target.name)
				flags(target).hold_round = battle.round_number
				_metric(source, "control", 1)
			state.holds[String(source.name)] = hold
		"throw", "psychic_throw": _throw(source, skill, at, chosen, damage + (3 if tier == 1 else 0))
		"crush": _hit(source, target, damage + (3 if tier == 1 else 0))
		"gravity", "thrust":
			_hit(source, target, damage + (3 if tier == 1 else 0))
			_control(target, "balance", source)
		"sweep":
			for enemy: Unit in _area_foes(at, 1, source):
				var staggered := _flag(enemy, "balance") > 0
				_hit(source, enemy, damage + (5 if staggered else 0))
				if staggered and enemy.is_alive():
					flags(enemy).balance = 0
					if battle.arena.spatial != null:
						var shove: Dictionary = battle.resolver.forced_move_plan(source, enemy, 1)
						if shove.will_move and grid.spatial_fall(enemy.hex_coordinate, shove.destination) > 0:
							battle.apply_forced_move(source, enemy, 1)
					_control(enemy, "down", source)
		"stance": own.stance = 6 if tier == 2 else 4
		"draw":
			_move(source, chosen)
			_hit(source, target, damage)
			if source.is_alive():
				_add_combo(source, 1)
		"crescent":
			for enemy: Unit in _area_foes(at, skill.range, source):
				var down := _flag(enemy, "down") > 0
				_hit(source, enemy, damage + (4 if down else 0))
				_add_combo(source, 2 if down else 1)
				if down:
					_link("halberd_shadow")
		"finisher":
			var combo := int(own.combo)
			own.combo = 0
			_hit(source, target, damage + combo * (4 if tier == 2 else 3))
		"pet_raid", "pet_guard", "pet_duet":
			var pet := _nearest(_helpers(source), at)
			own.command_round = battle.round_number
			if id == "pet_duet":
				_hit(source, target, damage)
			if id == "pet_guard":
				if grid.hex_distance(pet.hex_coordinate, at) > 1:
					_move(pet, _dash(pet, at, pet.move_range_per_ap)[0])
				if pet.is_alive():
					_guard(target, pet, 2 if tier == 1 else 0)
					_guard(pet, source, 2 if tier == 1 else 0)
			elif target.is_alive() and _chase(pet, target, pet.attack_power + (3 if id == "pet_duet" else 0)):
				for ally: Unit in battle.actors:
					if ally.is_alive() and ally.auxiliary == "bone" and grid.hex_distance(ally.hex_coordinate, target.hex_coordinate) == 1:
						_guard(ally, pet)
						_link("rock_bone")
						break
		"summon":
			for bone: Unit in _helpers(source, true):
				if not bone.is_alive():
					_resource(source, "bones", -1, int(rules.bones_start), int(rules.bones_cap))
					bone.hp = bone.max_hp
					bone.ap = 0
					bone.reset_core_status()
					bone.show()
					bone.hex_coordinate = at
					bone.position = grid.hex_to_pixel(at)
					grid.set_occupied(at, true)
					break
		"order_bone":
			var bone := _nearest(_helpers(source), at)
			if target.enemy:
				_chase(bone, target, damage + bone.attack_power)
			else:
				_guard(target, source)
		"sacrifice":
			target.take_damage(target.hp)
			for enemy: Unit in _area_foes(at, 2 if tier == 2 else 1, source):
				_hit(source, enemy, damage + (3 if tier == 2 else 0))
		"injection", "dressing":
			_resource(source, "medical", -1, int(rules.medical), int(rules.medical))
			_resolve(source, target, Effect.Type.HEAL, damage + (3 if tier == 1 else 0))
			if id == "injection":
				target.statuses.remove("bleeding")
				if tier == 1:
					target.statuses.remove("weak")
			else:
				_guard(target, source, 3 if tier == 2 else 0)
		"scissors":
			_hit(source, target, damage)
			if target.is_alive():
				target.statuses.apply("vulnerable", String(source.name))
		"water_cannon":
			_hit(source, target, damage + (2 if tier == 1 else 0))
			_push(source, target, 3 if tier == 1 else 2)
		"water_fan":
			state.fire.erase(_mine_key(source.hex_coordinate))
			var front := at - source.hex_coordinate
			var cells: Array[Vector2i] = []
			for tile: Vector2i in _range(source.hex_coordinate, 3):
				if tile != source.hex_coordinate and grid.hex_distance(tile, at) <= grid.hex_distance(tile, source.hex_coordinate) and (
					tile - source.hex_coordinate != -front) and grid.has_los(source.hex_coordinate, tile):
					cells.append(tile)
			_water(source, cells, damage, 0)
		"water_ring":
			_water(source, _range(source.hex_coordinate, 1), damage, 2 if tier == 1 else 1)
		"mine":
			state.mines[_mine_key(at)] = {"at": [at.x, at.y], "owner": String(source.name), "armed": battle.round_number + 1}
		"detonate": _explode(_mine_key(at), source)
		"blast_guard": own.blast_guard = 9 if tier == 2 else 6
		"delay", "advance":
			var index: int = battle.order.find(target.stable_order)
			var delta := 2 if tier == 1 else 1
			battle.order.remove_at(index)
			var destination: int = clampi(index + (delta if id == "delay" else -delta), battle.turn_index + 1, battle.order.size())
			battle.order.insert(destination, target.stable_order)
			flags(target).time_round = battle.round_number
			_metric(source, "control", 1)
			var trap: Dictionary = state.mines.get(_mine_key(at), {})
			if id == "delay" and not trap.is_empty() and int(trap.armed) > battle.round_number:
				trap.armed = battle.round_number
				_link("mine_time")
		"echo":
			flags(target).echo = 2 if tier == 2 else 1
		"mark":
			_resource(source, "charge", 2 if tier == 1 else 1, 1, int(rules.charge_cap))
			flags(target).marked = 2
			_hit(source, target, damage)
		"bolt", "chain":
			_resource(source, "charge", -1 if id == "bolt" else -2, 1, int(rules.charge_cap))
			var affected: Array[Unit] = []
			var next := target
			var count: int = 1 if id == "bolt" else (4 if tier == 2 else 3)
			for index in count:
				if next == null:
					break
				affected.append(next)
				var wet := _flag(next, "wet") > 0
				_hit(source, next, maxi(2, damage - index * 2) + (5 if wet else 0) + (4 if _flag(next, "marked") > 0 else 0))
				if wet:
					flags(next).wet = 0
					_link("water_thunder")
				flags(next).marked = 0
				var last := next.hex_coordinate
				next = _nearest(battle.enemy_units.filter(func(unit: Unit) -> bool:
					return (unit.is_alive() and unit not in affected and grid.hex_distance(last, unit.hex_coordinate) <= (3 if wet else 2)
						and grid.has_los(last, unit.hex_coordinate))), last)


func begin(unit: Unit) -> bool:
	var key := String(unit.name)
	state.holds.erase(key)
	var own := flags(unit)
	own.erase("stance")
	own.erase("blast_guard")
	var skip := int(own.get("down", 0)) > 0 or _held(unit)
	own.erase("down")
	for status: String in ["wet", "marked", "balance"]:
		if own.has(status):
			own[status] = maxi(0, int(own[status]) - 1)
	if unit.special_id == "SHADOW" and int(own.get("combo_round", -2)) < battle.round_number - (2 if growth(unit) == 1 else 1):
		own.combo = 0
	landed(unit)
	if unit.enemy and unit.template_id in ["EN06", "EN14", "EC27"]:
		for mine: String in state.mines.keys():
			if grid.hex_distance(unit.hex_coordinate, _hex(state.mines[mine].at)) <= 1:
				state.mines.erase(mine)
				battle._note("%s拆除了地雷。" % unit.display_name)
				break
	return skip


func action(unit: Unit, kind: int) -> void:
	if unit.special_id == "SHADOW" and kind != 0:
		flags(unit).combo = 0


func automatic_bone(unit: Unit) -> void:
	var enemy := _nearest(battle.enemy_units.filter(func(other: Unit) -> bool: return other.is_alive()), unit.hex_coordinate)
	if enemy == null or unit.ap == 0:
		return
	if grid.hex_distance(unit.hex_coordinate, enemy.hex_coordinate) == 1:
		_hit(unit, enemy, unit.attack_power)
	elif not unit.statuses.has("rooted"):
		var best := unit.hex_coordinate
		for at: Vector2i in grid.get_movement_range(best, unit.move_range_per_ap):
			if not grid.is_hazard(at) and grid.hex_distance(at, enemy.hex_coordinate) < grid.hex_distance(best, enemy.hex_coordinate):
				best = at
		if best != unit.hex_coordinate:
			_move(unit, best)
	unit.ap = 0


func landed(unit: Unit) -> void:
	if not unit.is_alive():
		return
	var key := _mine_key(unit.hex_coordinate)
	var spatial: Variant = battle.arena.spatial
	if spatial != null:
		if spatial.damp(unit.hex_coordinate):
			flags(unit).wet = maxi(2, _flag(unit, "wet"))
	elif battle.arena.config.map == "M07":
		for group: Array in battle.arena.map.get("cycles", []):
			if unit.hex_coordinate in Catalog.points(group):
				flags(unit).wet = maxi(2, _flag(unit, "wet"))
				break
	var mine: Dictionary = state.mines.get(key, {})
	if not mine.is_empty() and unit.enemy and int(mine.armed) <= battle.round_number:
		var owner := _unit(mine.owner)
		if owner != null:
			_explode(key, owner)
	if unit.is_alive() and int(state.fire.get(key, 0)) >= battle.round_number:
		var f := flags(unit)
		if int(f.get("fire_hit", 0)) != battle.round_number:
			f.fire_hit = battle.round_number
			unit.take_damage(int(rules.bleeding))


func round_started() -> void:
	for key: String in state.fire.keys():
		if int(state.fire[key]) < battle.round_number:
			state.fire.erase(key)
	for echo: Dictionary in state.echoes.duplicate():
		if int(echo.round) > battle.round_number:
			continue
		state.echoes.erase(echo)
		var source := _unit(echo.source)
		var target := _unit(echo.target)
		if source != null and target != null and grid.has_los(source.hex_coordinate, target.hex_coordinate):
			_resolve(source, target, Effect.Type.DAMAGE, int(echo.damage), "P3_REACTION")


func add_fire(cells: Array, allow_occupied: bool = false) -> void:
	for row: Array in cells:
		var tile := _hex(row)
		if grid.cells.has(tile) and grid.cells[tile].walkable and grid.get_object_at(tile) == null and (
				allow_occupied or not grid.is_blocked(tile)):
			state.fire[_mine_key(tile)] = battle.round_number + int(rules.fire_rounds)


func markers() -> Dictionary:
	var result := {}
	for entry: Dictionary in state.mines.values():
		result[_hex(entry.at)] = "雷" if int(entry.armed) <= battle.round_number else "引"
	for key: String in state.fire:
		var parts := key.split(",")
		result[Vector2i(int(parts[0]), int(parts[1]))] = "火"
	return result


func protect(target: Unit, blast: bool) -> int:
	var amount := int(target.get_meta("enemy_armor", rules.armor.get(target.template_id, 0))) + _flag(target, "stance")
	if target.auxiliary == "rock" and growth(battle.player_units[target.owner_slot]) == 1:
		amount += 2
	if blast:
		for ally: Unit in battle.player_units:
			if ally.is_alive() and ally.enemy == target.enemy and grid.hex_distance(ally.hex_coordinate, target.hex_coordinate) <= 2:
				amount = maxi(amount, _flag(ally, "blast_guard"))
	return amount


func combat_event(kind: String, event: Dictionary) -> void:
	if kind != "EFFECT" or not event.has("actual"):
		return
	var source := _unit(event.unit.id)
	var target := _unit(event.target, true)
	var actual: int = int(event.actual)
	if source == null or actual <= 0:
		return
	if int(event.effect) == Effect.Type.HEAL:
		_metric(source, "healing", actual)
		return
	if int(event.effect) != Effect.Type.DAMAGE or target == null:
		return
	_metric(source, "damage", actual)
	if event.get("killed", false) and target.enemy:
		for owner: Unit in battle.player_units:
			if not owner.is_alive() or source.enemy:
				continue
			if owner.special_id == "BONE_PRIEST":
				_resource(owner, "bones", 1, int(rules.bones_start), int(rules.bones_cap))
			elif owner.special_id == "THUNDER" and source == owner:
				_resource(owner, "charge", 1, 1, int(rules.charge_cap))
	if event.source_type == "P3_REACTION" or not target.is_alive():
		return
	var stored := _flag(source, "echo")
	if stored > 0:
		flags(source).echo = 0
		state.echoes.append({"source": String(source.name), "target": String(target.name), "round": battle.round_number + 1,
			"damage": maxi(1, ceili(actual * (0.65 if stored == 2 else 0.45)))})
	if target.enemy == source.enemy or grid.hex_distance(source.hex_coordinate, target.hex_coordinate) > 1:
		return
	if _flag(target, "stance") > 0 and _flag(target, "counter_round", -1) != battle.round_number:
		flags(target).counter_round = battle.round_number
		_resolve(target, source, Effect.Type.DAMAGE, Specials.amount("p3_stance", target) + (3 if growth(target) == 2 else 0), "P3_REACTION")

extends Resource

const Condition = preload("res://combat/combat_condition_data.gd")
const Conditions = preload("res://combat/combat_condition_resolver.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Effects = preload("res://combat/combat_effect_resolver.gd")
const Skill = preload("res://skills/skill_data.gd")
const Pattern = preload("res://combat/target_pattern.gd")
const Trait = preload("res://traits/trait_data.gd")
const Ability = preload("res://enemy/enemy_ability_data.gd")
const Intent = preload("res://scripts/enemy_intent.gd")
var suite: Variant

class AnchorPlayer:
	extends "res://scripts/test_unit.gd"
	var fixture_trait: Resource
	func get_trait() -> Resource:
		return fixture_trait


func run(test_suite: Variant) -> void:
	suite = test_suite
	await condition_checks()
	await memory_checks()
	await swap_and_advance_checks()
	await braced_checks()
	await inspired_checks()
	await disrupted_checks()
	await object_checks()


func fresh(definition: Resource = null) -> Variant:
	var owner: Variant = await suite.prototype_fixture_11d(definition if definition != null else suite.CharacterA)
	place(suite.enemies[0], Vector2i(3, 2))
	suite.battle.refresh_enemy_intents()
	return owner


func place(unit: Variant, coordinate: Vector2i) -> void:
	suite.battle.grid.set_occupied(unit.hex_coordinate, false)
	unit.hex_coordinate = coordinate
	unit.position = suite.battle.grid.hex_to_pixel(coordinate)
	suite.battle.grid.set_occupied(coordinate, true)


func force_turn(owner: Variant) -> void:
	for unit: Variant in suite.battle.player_units + suite.battle.enemy_units:
		unit.set_acting(false)
	suite.battle._clear_selection()
	suite.battle.initiative_queue.clear()
	suite.battle.initiative_queue.append(suite.Initiative11D.new(owner, 1))
	for unit: Variant in suite.battle.player_units + suite.battle.enemy_units:
		if unit != owner: suite.battle.initiative_queue.append(suite.Initiative11D.new(unit, 1))
	suite.battle.current_turn_index = 0
	suite.battle.battle_state = suite.Battle.BattleState.TURN_TRANSITION
	suite.battle.start_current_unit_turn()


func end_turn() -> void:
	suite.battle.end_current_unit_turn(suite.battle.turn_serial, "foundation")


func strings(values: Array) -> Array[String]:
	var typed: Array[String] = []
	typed.assign(values)
	return typed


func condition(kind: int, threshold: float = 0.0, status: String = "", timing: int = 0) -> Resource:
	var data := Condition.new()
	data.condition_type = kind
	data.threshold = threshold
	data.status_id = status
	data.read_timing = timing
	return data


func effect(kind: int, amount: int = 0, distance: int = 0, status: String = "") -> Resource:
	var data := Effect.make(kind, amount)
	data.distance = distance
	data.status_id = status
	return data


func skill(effects: Array, target_type: int = 0) -> Resource:
	var data := Skill.new()
	data.id = "foundation_fixture_%d" % suite.battle.debug_skills.size()
	data.display_name = "基础架构专项"
	data.range = 6
	data.ap_cost = 1
	data.cooldown = 0
	data.requires_los = false
	data.target_type = target_type
	data.effects.assign(effects)
	data.availability_scope = Skill.AvailabilityScope.TEST_ONLY
	data.sandbox_only = true
	data.allowed_character_id = suite.battle.current_acting_unit.character_id
	suite.battle.debug_skills.append(data)
	return data


func act(data: Resource, coordinate: Vector2i) -> bool:
	suite.battle.select_skill(data)
	return suite.battle.play_selected_skill(coordinate)


func runtime() -> Dictionary:
	var units: Dictionary = {}
	for unit: Variant in suite.battle.player_units + suite.battle.enemy_units:
		var cooldowns: Variant = unit.get("skill_cooldowns")
		var ability_cooldowns: Variant = unit.get("ability_cooldowns")
		var trait_state: Variant = unit.get("trait_runtime")
		units[String(unit.name)] = {"state": Conditions.snapshot(unit), "ap": unit.get("ap"), "cooldowns": cooldowns.duplicate(true) if cooldowns is Dictionary else null, "ability_cooldowns": ability_cooldowns.duplicate(true) if ability_cooldowns is Dictionary else null, "trait": [trait_state.used, trait_state.trigger_count] if trait_state != null else []}
	var objects: Dictionary = {}
	for coordinate: Vector2i in suite.battle.grid.objects:
		var object: Variant = suite.battle.grid.objects[coordinate]
		objects[coordinate] = {"instance": object.get_instance_id(), "hp": object.hp, "definition": suite.resource_snapshot_11e(object.get("definition"))}
	return {"units": units, "objects": objects, "occupied": suite.occupied_hexes().duplicate(), "diagnostics": suite.diagnostics.export_data(), "created": suite.battle.grid.temporary_objects_created, "expired": suite.battle.grid.temporary_objects_expired}


func preview_pure(source: Variant, targets: Array, arrays: Array, destination: Vector2i, context: Dictionary, description: String) -> Dictionary:
	var before := runtime()
	var resources: Dictionary = suite.definitions_snapshot_11e()
	var first: Dictionary = suite.battle.effects.preview_action(source, targets, arrays, destination, context)
	var second: Dictionary = suite.battle.effects.preview_action(source, targets, arrays, destination, context)
	suite.check(first == second and runtime() == before, description + " preserves HP/AP/CD/status/Memory/objects/logs on repeated preview")
	suite.check_resource_purity_11e(resources, description + " preserves shared definitions")
	return first


func condition_checks() -> void:
	var owner: Variant = await fresh()
	var target: Variant = suite.enemies[0]
	var ally: Variant = suite.dogs[1]
	owner.statuses.apply("guard")
	target.statuses.apply("weak")
	owner.hp = owner.max_hp / 2
	target.hp = target.max_hp / 2
	owner.stress = 4
	ally.stress = 5
	owner.action_memory.record_active_move(2)
	owner.action_memory.record_card()
	target.action_memory.record_forced_move(String(owner.name))
	var context := {"battle": suite.battle, "action_results": {String(target.name): {"died": true}, String(owner.name): {"moved": true}}}
	var rows: Array = [
		[0, 0, "guard", owner, target, true], [0, 0, "rooted", owner, target, false],
		[1, 0, "weak", owner, target, true], [1, 0, "guard", owner, target, false],
		[2, 0, "rooted", owner, target, true], [2, 0, "guard", owner, target, false],
		[3, 0, "guard", owner, target, true], [3, 0, "weak", owner, target, false],
		[4, 2, "", owner, target, true], [4, 3, "", owner, target, false],
		[5, 0, "", owner, target, true], [5, 0, "", owner, ally, false],
		[6, 0.5, "", owner, target, true], [6, 0.49, "", owner, target, false],
		[7, 0.5, "", owner, target, true], [7, 0.49, "", owner, target, false],
		[8, 4, "", owner, target, true], [8, 5, "", owner, target, false],
		[9, 5, "", owner, ally, true], [9, 6, "", owner, ally, false],
		[10, 1, "", owner, target, true], [10, 2, "", owner, target, false],
		[11, 1, "", owner, target, true], [11, 0, "", owner, target, false],
		[12, 1, "", owner, target, true], [12, 2, "", owner, target, false],
		[13, 1, "", owner, target, true], [13, 2, "", owner, target, false],
		[14, 0, "", owner, target, true], [14, 0, "", ally, target, false],
		[15, 0, "", owner, target, true], [15, 0, "", owner, ally, false],
		[16, 0, "", owner, target, true], [16, 0, "", ally, target, false],
		[17, 1, "", owner, target, true], [17, 2, "", owner, target, false],
		[18, 2, "", owner, target, true], [18, 1, "", owner, target, false],
		[19, 0, "", owner, ally, true], [19, 0, "", owner, owner, false], [19, 0, "", owner, target, false],
	]
	for index: int in rows.size():
		var row: Array = rows[index]
		suite.check(Conditions.evaluate(condition(row[0], row[1], row[2]), row[3], row[4], context) == row[5], "Condition %d case %d evaluates from actual runtime" % [row[0], index])
	var inverted := condition(13, 1)
	inverted.negate = true
	suite.check(not Conditions.evaluate(inverted, owner, target, context), "Negated adjacency rejects an adjacent enemy")
	place(target, Vector2i(7, 2))
	suite.check(Conditions.evaluate(inverted, owner, target, context), "Negated adjacency accepts no adjacent enemy")
	place(target, Vector2i(3, 2))
	suite.check(Conditions.all_met([condition(0, 0, "guard"), condition(4, 2)], owner, target, context) and not Conditions.all_met([condition(0, 0, "guard"), condition(4, 3)], owner, target, context), "Condition arrays require every predicate")
	suite.check(not Conditions.evaluate(null, owner, target, context), "Missing condition fails explicitly")
	var saved := Effects.action_context(owner, "SKILL")
	owner.statuses.remove("guard")
	owner.action_memory.reset_own_turn()
	target.hp = target.max_hp
	suite.check(Conditions.evaluate(condition(0, 0, "guard", 1), owner, target, saved) and not Conditions.evaluate(condition(0, 0, "guard"), owner, target, saved), "ACTION_START status remains stable after actual removal")
	suite.check(Conditions.evaluate(condition(4, 2, "", 1), owner, target, saved) and not Conditions.evaluate(condition(4, 2), owner, target, saved), "ACTION_START Memory is isolated from own-turn reset")
	suite.check(Conditions.evaluate(condition(6, 0.5, "", 1), owner, target, saved) and not Conditions.evaluate(condition(6, 0.5), owner, target, saved), "ACTION_START HP uses damage-before snapshot")
	var shadow := {"preview_state": {"units": {String(owner.name): {"memory": {"used_card_this_turn": true}, "statuses": ["rooted"]}}}}
	suite.check(Conditions.evaluate(condition(14), owner, target, shadow) and Conditions.evaluate(condition(0, 0, "rooted"), owner, target, shadow) and not owner.statuses.has("rooted"), "CURRENT conditions can read isolated preview Memory/status overrides")
	for timing: int in [0, 1]:
		owner.statuses.apply("guard")
		target.hp = target.max_hp
		var remove := effect(Effect.Type.REMOVE_STATUS, 0, 0, "guard")
		remove.recipient = Effect.Recipient.SOURCE
		var damage := effect(Effect.Type.DAMAGE, 2)
		damage.bonus_amount = 4
		damage.bonus_conditions.assign([condition(0, 0, "guard", timing)])
		var action := Effects.action_context(owner, "SKILL")
		var preview := preview_pure(owner, [target], [[remove, damage]], target.hex_coordinate, action, "Ordered condition snapshot %d" % timing)
		var before_hp: int = target.hp
		var resolved: Dictionary = suite.battle.effects.resolve(owner, target, [remove, damage], target.hex_coordinate, "SKILL", action)
		suite.battle.effects.finish_action(owner, action)
		var expected: int = 2 if timing == 0 else 6
		suite.check(resolved.damage == expected and before_hp - target.hp == expected and preview.damage == expected, "Ordered REMOVE_STATUS reads CURRENT/ACTION_START correctly: %d" % timing)
	await suite.capture("11e-foundation-01-condition-snapshots")


func memory_checks() -> void:
	await fresh()
	var owner: Variant = suite.dogs[1]
	place(suite.dogs[0], Vector2i(0, 0))
	place(owner, Vector2i(2, 2))
	place(suite.enemies[0], Vector2i(7, 0))
	suite.force_actor_turn_11d(owner)
	suite.set_wall(Vector2i(3, 2))
	var costs: Dictionary = suite.battle.grid.get_reachable_costs(owner.hex_coordinate, owner.move_range_per_ap)
	suite.check(costs.get(Vector2i(4, 2), -1) == 3 and suite.battle.grid.hex_distance(owner.hex_coordinate, Vector2i(4, 2)) == 2, "BFS detour requires three actual hexes despite axial distance two")
	await suite.click_hex(owner.hex_coordinate)
	await suite.click_hex(Vector2i(4, 2))
	suite.check(owner.hex_coordinate == Vector2i(4, 2) and owner.ap == 2 and owner.action_memory.active_move_hexes_this_turn == 3, "Real basic movement records BFS path length and pays one AP")
	suite.check(not owner.action_memory.used_active_skill_this_turn and not owner.action_memory.used_card_this_turn, "Basic movement records neither active skill nor card")
	suite.set_wall(Vector2i(3, 2), false)
	owner.try_set_loadout(suite.make_loadout(strings(["pounce", "rescue_step", ""])))
	place(suite.enemies[0], Vector2i(6, 2))
	var pounce: Resource = suite.SkillsV2.get_skill("pounce")
	suite.battle.select_skill(pounce)
	suite.check(not suite.battle.play_selected_skill(Vector2i(6, 2)) and owner.ap == 2 and owner.action_memory.active_move_hexes_this_turn == 3, "Two-stage approach target selection has no AP or Memory effect")
	suite.check(suite.battle.play_selected_skill(Vector2i(5, 2)) and owner.action_memory.active_move_hexes_this_turn == 4 and owner.action_memory.used_active_skill_this_turn and owner.action_memory.last_active_skill_family == Skill.SkillFamily.ASSASSINATION, "Actual Pounce movement appends path length and active-skill family")
	await suite.capture("11e-foundation-02-active-bfs-memory")
	owner = await fresh()
	var target: Variant = suite.enemies[0]
	var push := effect(Effect.Type.PUSH, 0, 1)
	var pull := effect(Effect.Type.PULL, 0, 1)
	suite.battle.effects.resolve(owner, target, [push], Vector2i.ZERO, "SKILL")
	suite.battle.effects.resolve(owner, target, [pull], Vector2i.ZERO, "SKILL")
	suite.check(target.hex_coordinate == Vector2i(3, 2) and target.action_memory.forced_move_events_this_round == 2 and target.action_memory.forced_move_source_ids_this_round == [String(owner.name), String(owner.name)] and target.action_memory.active_move_hexes_this_turn == 0, "Actual PUSH/PULL record event count and source without active movement")
	var ally: Variant = suite.dogs[1]
	owner.try_set_loadout(suite.make_loadout(strings(["rescue_step", "", ""])))
	suite.battle.select_skill(suite.SkillsV2.get_skill("rescue_step"))
	suite.battle.play_selected_skill(ally.hex_coordinate)
	suite.check(suite.battle.play_selected_skill(Vector2i(1, 3)) and ally.hex_coordinate == Vector2i(1, 3) and ally.action_memory.active_move_hexes_this_turn == 0 and ally.action_memory.forced_move_events_this_round == 0, "Actual Rescue MOVE_TARGET is neither active nor forced movement")
	suite.battle.effects.resolve(target, owner, [push], Vector2i.ZERO, "ENEMY")
	owner.action_memory.record_card()
	suite.force_actor_turn_11d(owner)
	suite.check(owner.action_memory.active_move_hexes_this_turn == 0 and not owner.action_memory.used_card_this_turn and not owner.action_memory.used_active_skill_this_turn and owner.action_memory.last_active_skill_family == -1 and owner.action_memory.forced_move_events_this_round == 1, "Own-turn hook clears active/card/skill Memory while preserving forced-round events")
	suite.battle.start_new_round()
	suite.check(suite.battle.player_units.all(func(unit): return unit.action_memory.forced_move_events_this_round == 0 and unit.action_memory.forced_move_source_ids_this_round.is_empty()) and suite.battle.enemy_units.all(func(unit): return unit.action_memory.forced_move_events_this_round == 0), "Actual round boundary clears forced-movement Memory for both teams")
	owner = await fresh()
	var cards: Array = suite.give_hand(strings(["strike", "tactical_step", "dash", "shove"]))
	suite.battle.select_card(cards[0])
	suite.battle.cancel_card_targeting()
	suite.check(not owner.action_memory.used_card_this_turn and owner.ap == 3 and suite.battle.deck.hand.has(cards[0]), "Card cancellation does not change Memory/AP/piles")
	suite.battle.select_card(cards[0])
	suite.check(not suite.battle.play_selected_card(suite.dogs[1].hex_coordinate) and not owner.action_memory.used_card_this_turn and owner.ap == 3, "Illegal card target does not record card use")
	owner.ap = 0
	suite.check(not suite.battle.play_selected_card(suite.enemies[0].hex_coordinate) and not owner.action_memory.used_card_this_turn, "Unaffordable card does not record use")
	owner.ap = 3
	suite.battle.select_card(cards[0])
	suite.check(suite.battle.play_selected_card(suite.enemies[0].hex_coordinate) and owner.action_memory.used_card_this_turn and owner.action_memory.active_move_hexes_this_turn == 0 and not owner.action_memory.used_active_skill_this_turn and suite.battle.deck.discard_pile.has(cards[0]), "Successful real Strike card records only card use and discards")
	suite.battle.select_card(cards[1])
	suite.check(suite.battle.play_selected_card(Vector2i(1, 2)) and owner.hex_coordinate == Vector2i(1, 2) and owner.action_memory.active_move_hexes_this_turn == 0, "Card MOVE_SELF does not count as active movement")
	var source_hex: Vector2i = owner.hex_coordinate
	var enemy_hex: Vector2i = suite.enemies[0].hex_coordinate
	var crate: Variant = suite.crate(Vector2i(2, 2))
	var blocked: Array[Vector2i] = []
	var shadow: Dictionary = suite.battle.grid.get_reachable_costs(source_hex, 3, blocked, false, {enemy_hex: false}, {crate.hex_coordinate: false})
	suite.check(shadow.has(enemy_hex) and shadow.has(crate.hex_coordinate) and suite.battle.grid.is_occupied(enemy_hex) and crate.hp == crate.max_hp and suite.battle.grid.objects.has(crate.hex_coordinate), "BFS preview can shadow a death/destroyed crate without changing actual occupancy or HP")
	var ignored: Dictionary = suite.battle.grid.get_reachable_costs(source_hex, 3, blocked, true)
	suite.check(not ignored.has(enemy_hex), "ignore_units allows traversal but excludes occupied endpoints")
	owner = await fresh()
	target = suite.enemies[0]
	target.statuses.apply("braced")
	cards = suite.give_hand(strings(["shove"]))
	suite.battle.select_card(cards[0])
	suite.check(suite.battle.play_selected_card(target.hex_coordinate) and not target.statuses.has("braced") and target.hex_coordinate == Vector2i(3, 2) and target.action_memory.forced_move_events_this_round == 0 and owner.action_memory.used_card_this_turn, "Real Shove card executes legal Braced zero-distance attempt and records only card use")
	owner = await fresh()
	var moving := effect(Effect.Type.MOVE_SELF, 0, 2)
	var move_skill := skill([moving], Skill.TargetType.EMPTY_HEX)
	suite.battle.select_skill(move_skill)
	var before_ap: int = owner.ap
	suite.check(not suite.battle.play_selected_skill(suite.dogs[1].hex_coordinate) and owner.ap == before_ap and not owner.action_memory.used_active_skill_this_turn and owner.action_memory.active_move_hexes_this_turn == 0, "Failed movement skill preserves AP, active flag, family and path Memory")
	suite.battle.cancel_skill_targeting()
	var heal := effect(Effect.Type.HEAL, 1)
	heal.conditions.assign([condition(16)])
	owner.hp = owner.max_hp - 2
	var context := Effects.action_context(owner, "SKILL", move_skill)
	preview_pure(owner, [owner], [[moving, heal]], Vector2i(1, 2), context, "Move then CURRENT action-result condition")
	suite.battle.effects.resolve(owner, owner, [moving, heal], Vector2i(1, 2), "SKILL", context)
	suite.battle.effects.finish_action(owner, context)
	suite.check(owner.hex_coordinate == Vector2i(1, 2) and owner.hp == owner.max_hp - 1 and owner.action_memory.active_move_hexes_this_turn == 1, "CURRENT SOURCE_MOVED_THIS_ACTION reads actual preceding move in the same action")


func swap_and_advance_checks() -> void:
	var owner: Variant = await fresh()
	var ally: Variant = suite.dogs[1]
	var swapping := skill([effect(Effect.Type.SWAP)], Skill.TargetType.FRIENDLY)
	swapping.allow_self = false
	var context := Effects.action_context(owner, "SKILL", swapping)
	var before := runtime()
	preview_pure(owner, [ally], [swapping.effects], ally.hex_coordinate, context, "Atomic ally swap")
	suite.check(runtime() == before and act(swapping, ally.hex_coordinate) and owner.hex_coordinate == Vector2i(2, 3) and ally.hex_coordinate == Vector2i(2, 2) and suite.battle.grid.is_occupied(Vector2i(2, 2)) and suite.battle.grid.is_occupied(Vector2i(2, 3)), "Actual SWAP exchanges both coordinates while preserving both occupied cells")
	suite.check(owner.action_memory.active_move_hexes_this_turn == 0 and ally.action_memory.active_move_hexes_this_turn == 0 and owner.action_memory.forced_move_events_this_round == 0 and ally.action_memory.forced_move_events_this_round == 0, "SWAP records no active or forced movement")
	ally.statuses.apply("rooted")
	before = runtime()
	suite.check(not act(swapping, ally.hex_coordinate) and runtime() == before, "Rooted swap is rejected without AP, Memory or occupancy changes")
	owner = await fresh()
	ally = suite.dogs[1]
	suite.spike(ally.hex_coordinate)
	var hp: int = owner.hp
	context = Effects.action_context(owner, "SKILL")
	var preview := preview_pure(owner, [ally], [[effect(Effect.Type.SWAP)]], ally.hex_coordinate, context, "Swap hazard landing")
	suite.battle.effects.resolve(owner, ally, [effect(Effect.Type.SWAP)], ally.hex_coordinate, "SKILL", context)
	suite.check(owner.hp < hp and preview.units[String(owner.name)].hp == owner.hp and ally.hp == ally.max_hp, "Actual SWAP resolves hazard landing for each exchanged actor and matches preview")
	for rooted: bool in [false, true]:
		owner = await fresh()
		var target: Variant = suite.enemies[0]
		if rooted: owner.statuses.apply("rooted")
		var advance := effect(Effect.Type.MOVE_INTO_DEFEATED_TARGET)
		advance.conditions.assign([condition(15)])
		var attack := skill([effect(Effect.Type.DAMAGE, 99), advance])
		context = Effects.action_context(owner, "SKILL", attack)
		preview = preview_pure(owner, [target], [attack.effects], target.hex_coordinate, context, "Kill then conditional advance %s" % rooted)
		suite.check(act(attack, target.hex_coordinate) and not target.is_alive() and not suite.battle.enemy_units.has(target), "Kill-advance active skill kills and removes target from active enemy list")
		var destination: Vector2i = Vector2i(2, 2) if rooted else Vector2i(3, 2)
		suite.check(owner.hex_coordinate == destination and owner.action_memory.active_move_hexes_this_turn == (0 if rooted else 1) and preview.units[String(owner.name)].hex == destination, "Defeated-target advance uses freed occupancy, respects Rooted and matches preview")
		var occupy: bool = suite.battle.grid.is_occupied(Vector2i(3, 2))
		suite.check(occupy == not rooted and not suite.battle.initiative_queue.any(func(entry): return entry.unit == target and not entry.completed), "Defeated target cannot retain occupancy or a future uncompleted queue entry")
	await suite.capture("11e-foundation-08-swap-kill-advance")


func braced_checks() -> void:
	var owner: Variant = await fresh()
	var target: Variant = suite.enemies[0]
	target.statuses.apply("braced")
	var entries: Dictionary = target.statuses.entries.duplicate(true)
	suite.check(target.statuses.apply("braced") == "blocked" and target.statuses.entries == entries, "Braced is nonstacking and reapplication cannot extend expiry")
	var before := runtime()
	var plan: Dictionary = suite.battle.effects.forced_move_plan(owner, target, 1)
	suite.check(plan.valid and not plan.will_move and plan.braced_consumed and plan.distance == 0 and runtime() == before, "Braced preview reduces PUSH 1 to a legal zero-distance attempt without consumption")
	var resolved: Dictionary = suite.battle.effects.resolve(owner, target, [effect(Effect.Type.PUSH, 0, 1)], Vector2i.ZERO, "SKILL")
	suite.check(not target.statuses.has("braced") and target.hex_coordinate == Vector2i(3, 2) and target.action_memory.forced_move_events_this_round == 0 and resolved.effects[0].success, "Legal zero-distance forced attempt consumes Braced without moving or recording a forced event")
	target.statuses.apply("braced")
	suite.battle.effects.resolve(owner, target, [effect(Effect.Type.PUSH, 0, 2)], Vector2i.ZERO, "SKILL")
	suite.check(target.hex_coordinate == Vector2i(4, 2) and not target.statuses.has("braced") and target.action_memory.forced_move_events_this_round == 1, "PUSH 2 minus Braced moves exactly one hex and records one event")
	for illegal: String in ["rooted", "wall", "occupied", "nonline", "outside"]:
		owner = await fresh()
		target = suite.enemies[0]
		target.statuses.apply("braced")
		match illegal:
			"rooted": target.statuses.apply("rooted")
			"wall": suite.set_wall(Vector2i(4, 2))
			"occupied": place(suite.dogs[1], Vector2i(4, 2))
			"nonline": place(target, Vector2i(4, 1))
			"outside": place(owner, Vector2i(7, 0)); place(target, Vector2i(8, 0))
		var origin: Vector2i = target.hex_coordinate
		suite.battle.effects.resolve(owner, target, [effect(Effect.Type.PUSH, 0, 2)], Vector2i.ZERO, "SKILL")
		suite.check(target.statuses.has("braced") and target.hex_coordinate == origin and target.action_memory.forced_move_events_this_round == 0, "Illegal %s forced path preserves Braced and Memory" % illegal)
	owner = await fresh(suite.Characters11D.get_character("HEAVY_MASTIFF"))
	owner.statuses.apply("braced")
	suite.battle.effects.resolve(suite.enemies[0], owner, [effect(Effect.Type.PUSH, 0, 2)], Vector2i.ZERO, "ENEMY")
	suite.check(owner.statuses.has("braced") and owner.hex_coordinate == Vector2i(2, 2) and owner.action_memory.forced_move_events_this_round == 0, "Massive Frame rejects forced movement before Braced consumption")
	owner = await fresh()
	var anchor := Trait.new()
	anchor.trait_id = "foundation_anchor_fixture"
	anchor.display_name = "测试锚定"
	anchor.trigger_type = Trait.TriggerType.BEFORE_FORCED_MOVE
	anchor.once_scope = Trait.OnceScope.PER_ROUND
	anchor.modifier_data = {"forced_distance_reduction": 1}
	var mounted := AnchorPlayer.new()
	mounted.character_data = owner.character_data
	mounted.hex_coordinate = owner.hex_coordinate
	mounted.fixture_trait = anchor
	suite.battle._clear_selection()
	suite.battle.current_acting_unit = mounted
	suite.battle.player_units.erase(owner)
	owner.free()
	mounted.name = "DogA"
	suite.battle.grid.add_child(mounted)
	suite.battle.player_units.append(mounted)
	suite.dogs.assign(suite.battle.player_units)
	owner = mounted
	force_turn(owner)
	owner.statuses.apply("braced")
	before = runtime()
	plan = suite.battle.effects.forced_move_plan(suite.enemies[0], owner, 2)
	suite.check(plan.valid and plan.distance == 0 and plan.braced_consumed and plan.trait_reduction == 1 and runtime() == before, "Braced and Anchor preview combine once without consuming either")
	suite.battle.effects.resolve(suite.enemies[0], owner, [effect(Effect.Type.PUSH, 0, 2)], Vector2i.ZERO, "ENEMY")
	suite.check(not owner.statuses.has("braced") and owner.trait_runtime.used and owner.trait_runtime.trigger_count == 1 and owner.action_memory.forced_move_events_this_round == 0, "Actual reduced-to-zero attempt consumes Braced and Anchor exactly once")
	suite.check(not suite.TraitCatalog11BC.TRAITS.has(anchor.trait_id) and not suite.TraitCatalog11BC.SPECIAL_TRAITS.has(anchor.trait_id), "Synthetic Anchor stays outside both formal catalogs")
	owner = await fresh()
	owner.statuses.apply("braced")
	end_turn()
	suite.check(owner.statuses.has("braced"), "Unconsumed Braced survives the applying own-turn end")
	suite.force_actor_turn_11d(owner)
	end_turn()
	suite.check(not owner.statuses.has("braced"), "Unconsumed Braced expires at the next own-turn end")
	await suite.capture("11e-foundation-03-braced-immunity-expiry")


func inspired_checks() -> void:
	var owner: Variant = await fresh()
	var target: Variant = suite.enemies[0]
	owner.statuses.apply("inspired")
	var original: int = target.hp
	await suite.click_hex(owner.hex_coordinate)
	await suite.click_hex(target.hex_coordinate)
	suite.check(original - target.hp == owner.attack_damage and owner.statuses.has("inspired"), "Actual basic attack receives no Inspired bonus and does not consume it")
	var cards: Array = suite.give_hand(strings(["strike"]))
	target.hp = target.max_hp
	suite.battle.select_card(cards[0])
	var expected: int = cards[0].data.effects[0].amount
	suite.check(suite.battle.play_selected_card(target.hex_coordinate) and target.max_hp - target.hp == expected and owner.statuses.has("inspired"), "Actual card damage receives no Inspired bonus and does not consume it")
	owner.ap = 3
	var status_skill := skill([effect(Effect.Type.APPLY_STATUS, 0, 0, "guard")], Skill.TargetType.SELF)
	suite.check(act(status_skill, owner.hex_coordinate) and owner.statuses.has("inspired"), "Successful active skill without numeric effects preserves Inspired")
	owner = await fresh()
	var ally: Variant = suite.dogs[1]
	owner.statuses.apply("inspired")
	owner.hp = owner.max_hp - 4
	ally.hp = ally.max_hp - 4
	owner.stress = 4
	ally.stress = 4
	var heal_skill := skill([effect(Effect.Type.HEAL, 2), effect(Effect.Type.REMOVE_STRESS, 1)], Skill.TargetType.SELF)
	heal_skill.skill_family = Skill.SkillFamily.SUPPORT
	heal_skill.target_group = Skill.TargetGroup.FRIENDLIES
	heal_skill.target_pattern = Pattern.new()
	heal_skill.target_pattern.kind = Pattern.Kind.RADIUS
	heal_skill.target_pattern.radius = 1
	var action := Effects.action_context(owner, "SKILL", heal_skill)
	var preview := preview_pure(owner, [owner, ally], [heal_skill.effects, heal_skill.effects], owner.hex_coordinate, action, "Inspired multi-target action")
	suite.check(preview.healing == 6 and preview.stress_removed == 4, "Inspired preview adds one to each actual heal and stress-removal effect")
	suite.check(act(heal_skill, owner.hex_coordinate) and owner.hp == owner.max_hp - 1 and ally.hp == ally.max_hp - 1 and owner.stress == 2 and ally.stress == 2 and not owner.statuses.has("inspired"), "One actual multi-target action grants all numeric bonuses then consumes Inspired once")
	suite.check(owner.action_memory.used_active_skill_this_turn and owner.action_memory.last_active_skill_family == Skill.SkillFamily.SUPPORT, "Pattern action records its real active family")
	var consumed: Array = suite.diagnostics.events.filter(func(event): return event.kind == "SYNERGY" and event.get("metric", "") == "inspired_consumed_count")
	suite.check(consumed.size() == 1, "Multiple targets and numeric effects emit exactly one Inspired consumption event")
	await suite.capture("11e-foundation-04-inspired-multiple-targets")
	owner = await fresh()
	target = suite.enemies[0]
	owner.statuses.apply("inspired")
	target.statuses.apply("guard")
	var damage_skill := skill([effect(Effect.Type.DAMAGE, 0)])
	var hp: int = target.hp
	suite.check(act(damage_skill, target.hex_coordinate) and target.hp == hp and not owner.statuses.has("inspired"), "Legal active numeric effect reduced to zero by Guard still consumes Inspired once")
	owner.statuses.apply("inspired")
	damage_skill = skill([effect(Effect.Type.DAMAGE, 1)])
	suite.battle.select_skill(damage_skill)
	suite.battle.cancel_skill_targeting()
	suite.check(owner.statuses.has("inspired"), "Cancelled active targeting preserves Inspired")
	suite.battle.select_skill(damage_skill)
	suite.check(not suite.battle.play_selected_skill(suite.dogs[1].hex_coordinate) and owner.statuses.has("inspired"), "Illegal active target preserves Inspired")
	suite.battle.cancel_skill_targeting()
	owner.hp = owner.max_hp - 2
	var context := Effects.action_context(owner, "TRAIT")
	var before_hp: int = owner.hp
	suite.battle.effects.resolve(owner, owner, [effect(Effect.Type.HEAL, 1)], Vector2i.ZERO, "TRAIT", context)
	suite.battle.effects.finish_action(owner, context)
	suite.check(owner.hp == before_hp + 1 and owner.statuses.has("inspired"), "Trait-generated numeric effect receives no Inspired bonus or consumption")
	end_turn()
	suite.force_actor_turn_11d(owner)
	end_turn()
	suite.check(not owner.statuses.has("inspired"), "Unconsumed Inspired expires at next own-turn end")


func disrupted_checks() -> void:
	for id: String in suite.Catalog.TYPES:
		var owner: Variant = await fresh()
		var target: Variant = suite.configure_enemy(0, id)
		place(target, Vector2i(3, 2))
		var apply := skill([effect(Effect.Type.APPLY_STATUS, 0, 0, "disrupted")])
		suite.check(act(apply, target.hex_coordinate) and target.statuses.has("disrupted"), "Actual skill applies Disrupted to enemy class " + id)
		var plan: Variant = target.intent
		suite.check(plan != null and (plan.ability == null or plan.ability.ability_kind == Ability.AbilityKind.BASIC_ATTACK), "Unlocked Disrupted intent falls back to ordinary attack/move: " + id)
		for data: Resource in target.enemy_data.abilities:
			if data.ability_kind != Ability.AbilityKind.BASIC_ATTACK:
				suite.check(not suite.battle.enemy_actions.is_ready(target, data), "Disrupted blocks special ability readiness: " + id + "/" + data.ability_id)
		place(target, Vector2i(7, 2))
		suite.battle.refresh_enemy_intents()
		plan = target.intent
		suite.check(plan != null and (plan.ability == null or plan.ability.ability_kind == Ability.AbilityKind.BASIC_ATTACK), "Distant Disrupted enemy retains only basic action/movement: " + id)
	var owner: Variant = await fresh()
	var marksman: Variant = suite.configure_enemy(0, "marksman")
	place(marksman, Vector2i(5, 2))
	suite.battle.refresh_enemy_intents()
	force_turn(marksman)
	var locked: Variant = suite.battle.current_enemy_action_snapshot
	var signature: Dictionary = suite.battle._intent_data(locked).duplicate(true)
	var hp: int = owner.hp
	suite.battle.effects.resolve(owner, marksman, [effect(Effect.Type.APPLY_STATUS, 0, 0, "disrupted")], Vector2i.ZERO, "SKILL")
	suite.battle.refresh_enemy_intents()
	suite.check(suite.battle.current_enemy_action_snapshot == locked and suite.battle._intent_data(locked) == signature, "Disrupted never rewrites a locked enemy action snapshot")
	if locked != null and locked.ability != null and locked.ability.ability_kind != Ability.AbilityKind.BASIC_ATTACK:
		suite.battle.enemy_actions.execute(marksman, locked)
		suite.check(owner.hp == hp and marksman.ability_cooldowns.is_empty(), "Locked special ability becomes unavailable without damage or cooldown payment")
	else:
		suite.check(false, "Marksman fixture provides an actual locked special ability")
	end_turn()
	suite.check(marksman.statuses.has("disrupted"), "Disrupted survives the current enemy-turn end")
	force_turn(marksman)
	end_turn()
	suite.check(not marksman.statuses.has("disrupted"), "Disrupted expires at the next own-turn end")
	await suite.capture("11e-foundation-05-disrupted-intent-lock")


func barrier(owner: Variant, coordinate: Vector2i) -> Variant:
	return suite.battle.grid.add_temporary_object(coordinate, String(owner.name), "arcane_barrier", 3, true, true, 0)


func object_checks() -> void:
	var resources: Dictionary = suite.definitions_snapshot_11e()
	var owner: Variant = await fresh()
	place(suite.enemies[0], Vector2i(4, 2))
	var grid: Variant = suite.battle.grid
	suite.check(grid.add_temporary_object(Vector2i(3, 2), "", "arcane_barrier", 3, true, true, 0) == null and barrier(owner, owner.hex_coordinate) == null and barrier(owner, Vector2i(99, 99)) == null, "Temporary objects reject missing owner, occupied and outside-board cells")
	suite.set_wall(Vector2i(3, 2))
	suite.check(barrier(owner, Vector2i(3, 2)) == null, "Temporary object cannot replace a wall")
	suite.set_wall(Vector2i(3, 2), false)
	suite.spike(Vector2i(3, 3))
	suite.check(barrier(owner, Vector2i(3, 3)) == null, "Temporary barrier rejects hazard cells")
	var persistent: Variant = suite.crate(Vector2i(4, 3))
	suite.check(barrier(owner, persistent.hex_coordinate) == null and persistent.hp == persistent.max_hp, "Temporary barrier cannot replace a persistent crate")
	var create := effect(Effect.Type.CREATE_OBJECT)
	var create_skill := skill([create], Skill.TargetType.EMPTY_HEX)
	var action := Effects.action_context(owner, "SKILL", create_skill)
	preview_pure(owner, [owner], [[create]], Vector2i(3, 2), action, "Temporary barrier creation")
	suite.check(act(create_skill, Vector2i(3, 2)) and owner.ap == 2 and owner.action_memory.used_active_skill_this_turn, "Real EMPTY_HEX active skill creates barrier and records AP/active-skill use")
	var obstacle: Variant = grid.objects.get(Vector2i(3, 2))
	suite.check(obstacle != null and obstacle.owner_stable_id == String(owner.name) and obstacle.hp == 3 and obstacle.object_type == "arcane_barrier" and obstacle.blocks_movement and obstacle.blocks_los, "Actual CREATE_OBJECT binds a three-HP runtime barrier to stable owner ID")
	suite.check(not grid.get_reachable_costs(owner.hex_coordinate, 1).has(Vector2i(3, 2)) and not grid.los_result(owner.hex_coordinate, suite.enemies[0].hex_coordinate).clear, "Actual barrier blocks BFS destinations and line of sight")
	suite.check(barrier(owner, Vector2i(3, 2)) == null, "A temporary object cannot stack over an existing object")
	preview_pure(owner, [obstacle], [[effect(Effect.Type.DAMAGE, 3)]], obstacle.hex_coordinate, Effects.action_context(owner, "SKILL"), "Destructible barrier")
	await suite.click_hex(owner.hex_coordinate)
	await suite.click_hex(obstacle.hex_coordinate)
	suite.check(not grid.objects.has(Vector2i(3, 2)) and grid.get_reachable_costs(owner.hex_coordinate, 1).has(Vector2i(3, 2)) and grid.los_result(owner.hex_coordinate, suite.enemies[0].hex_coordinate).clear, "Actual damage destroys barrier and immediately restores BFS/LOS")
	await suite.process_frame
	suite.check(not is_instance_valid(obstacle), "Destroyed barrier node is released without orphaning")
	var owned: Variant = barrier(owner, Vector2i(3, 2))
	var other: Variant = barrier(suite.dogs[1], Vector2i(3, 3))
	suite.force_actor_turn_11d(suite.dogs[1])
	suite.check(grid.objects.has(Vector2i(3, 2)) and not grid.objects.has(Vector2i(3, 3)), "Own-turn start expires only barriers belonging to that actor")
	suite.force_actor_turn_11d(owner)
	suite.check(not grid.objects.has(Vector2i(3, 2)), "Owner's next real own-turn start expires its barrier")
	await suite.process_frame
	suite.check(not is_instance_valid(owned) and not is_instance_valid(other), "Expired owner barriers release both runtime nodes")
	await suite.capture("11e-foundation-06-temporary-barrier-owner-expiry")
	owner = await fresh()
	owned = barrier(owner, Vector2i(3, 3))
	owner.take_damage(999)
	suite.check(not suite.battle.grid.objects.has(Vector2i(3, 3)), "Owner death clears owned barrier through the actual death hook")
	await suite.process_frame
	suite.check(not is_instance_valid(owned), "Owner-death cleanup frees temporary node")
	for outcome: String in ["victory", "defeat", "shutdown"]:
		owner = await fresh()
		owned = barrier(owner, Vector2i(3, 3))
		match outcome:
			"victory":
				for enemy: Variant in suite.battle.enemy_units.duplicate(): enemy.take_damage(999)
			"defeat":
				for dog: Variant in suite.battle.player_units.duplicate(): dog.take_damage(999)
			"shutdown": suite.battle.shutdown()
		suite.check(suite.battle.grid.objects.is_empty(), "Actual %s clears all temporary objects" % outcome)
		await suite.process_frame
		suite.check(not is_instance_valid(owned), "Actual %s frees temporary nodes" % outcome)
	await suite.open_encounter(suite.Encounters.ENCOUNTERS[0], 2)
	suite.battle.enemy_turn_delay = 60.0
	owner = suite.dogs[0]
	var empty: Vector2i = first_empty()
	owned = barrier(owner, empty)
	var previous: Variant = suite.battle
	suite.battle.restart_encounter()
	await suite.await_rebuilt_battle(previous)
	suite.check(not is_instance_valid(owned) and suite.battle.grid.temporary_objects_created == 0 and suite.battle.grid.objects.values().all(func(node): return node.get("owner_stable_id") == null), "Actual encounter restart clears barriers and creation counters")
	owner = suite.dogs[0]
	owned = barrier(owner, first_empty())
	previous = suite.battle
	suite.battle.select_battlefield(3)
	await suite.await_rebuilt_battle(previous)
	suite.check(not is_instance_valid(owned) and suite.battle.grid.temporary_objects_created == 0, "Actual map switch clears temporary runtime objects")
	suite.check_resource_purity_11e(resources, "Foundation actions, objects, restart and map switch preserve all shared resources")
	suite.ecosystem_observations["foundation"] = {"condition_types": Condition.ConditionType.size(), "memory_fields": 6, "temporary_owner_expiry": "OWNER_NEXT_TURN_START", "diagnostics": suite.diagnostics.export_data()}
	await suite.capture("11e-foundation-07-map-switch-clean-runtime")


func first_empty() -> Vector2i:
	for coordinate: Vector2i in suite.battle.grid.cells:
		if not suite.battle.grid.is_blocked(coordinate) and not suite.battle.grid.is_hazard(coordinate):
			return coordinate
	return Vector2i(99, 99)

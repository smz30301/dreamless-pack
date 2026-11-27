extends "res://tests/stage11e_foundation_checks.gd"

const NEW_IDS: Array[String] = ["shield_bash", "brace", "interpose", "guard_breaker", "follow_through", "overrun", "ambush", "hamstring", "ghost_retreat", "chain_spark", "arcane_barrier", "phase_exchange", "fortifying_hymn", "inspire", "shared_burden", "repulsion_pulse", "pin_down", "disrupt"]
const ActionMemory11E = preload("res://combat/combat_action_memory.gd")
const CONTRACT: Dictionary = {
	"shield_bash": [1, 2, 1, 0], "brace": [1, 2, 1, 0], "interpose": [1, 2, 1, 0],
	"guard_breaker": [1, 2, 1, 1], "follow_through": [1, 1, 1, 1], "overrun": [2, 3, 1, 1],
	"ambush": [1, 2, 1, 2], "hamstring": [1, 2, 1, 2], "ghost_retreat": [1, 2, 2, 2],
	"chain_spark": [1, 2, 3, 3], "arcane_barrier": [1, 3, 3, 3], "phase_exchange": [1, 2, 3, 3],
	"fortifying_hymn": [2, 3, 1, 4], "inspire": [1, 2, 2, 4], "shared_burden": [1, 2, 2, 4],
	"repulsion_pulse": [1, 2, 1, 5], "pin_down": [1, 2, 3, 5], "disrupt": [1, 3, 3, 5],
}
const BUILDS: Dictionary = {
	"guard": ["bodyguard", "shield_bash", "brace"],
	"hunt": ["mark_prey", "backstab", "hamstring"],
	"forced": ["battering_ram", "gravity_grip", "follow_through"],
	"mobility": ["pounce", "ghost_retreat", "ambush"],
	"mental": ["calm_rally", "fortifying_hymn", "shared_burden"],
	"control": ["binding_curse", "disrupting_howl", "pin_down"],
	"arcane": ["arcane_bolt", "chain_spark", "arcane_barrier"],
}
var observations: Array[Dictionary] = []
var executed: Dictionary = {}


func run(test_suite: Variant) -> void:
	suite = test_suite
	for id: String in NEW_IDS:
		if suite.SkillsV2.get_skill(id) == null:
			suite.check(false, "Part4 requires the actual new skill resource: " + id)
			return
	var resources: Dictionary = suite.definitions_snapshot_11e()
	await catalog_checks()
	await defense_checks()
	await martial_checks()
	await assassination_checks()
	await arcane_checks()
	await support_checks()
	await control_checks()
	await action_boundary_checks()
	await metric_condition_checks()
	await preview_layout_checks()
	await build_checks()
	suite.check(NEW_IDS.all(func(id): return int(executed.get(id, 0)) > 0), "Every new formal active skill executes through actual controller input")
	suite.check_resource_purity_11e(resources, "Part4 skill actions and all seven builds preserve shared definition resources")
	suite.ecosystem_observations["new_skill_actions"] = observations
	suite.ecosystem_observations["new_skill_execution_counts"] = executed
	suite.ecosystem_observations["part4_builds"] = BUILDS.duplicate(true)


func equipped(ids: Array, definition: Resource = null) -> Variant:
	var owner: Variant = await fresh(definition)
	var configuration: Resource = suite.make_loadout(strings(ids))
	suite.check(owner.try_set_loadout(configuration), "NORMAL runtime accepts free skill configuration: " + ", ".join(strings(ids)))
	suite.battle._update_ui()
	await suite.process_frame
	return owner


func equip_one(id: String, definition: Resource = null) -> Variant:
	return await equipped([id, "", ""], definition)


func select_real(id: String) -> void:
	var owner: Variant = suite.battle.current_acting_unit
	var slot: int = owner.loadout.active_skill_ids.find(id)
	suite.battle._update_ui()
	await suite.process_frame
	await suite.press_skill_v2(slot, id)


func execute_real(id: String, coordinate: Vector2i, capture_name: String = "") -> Dictionary:
	var owner: Variant = suite.battle.current_acting_unit
	var data: Resource = suite.SkillsV2.get_skill(id)
	await select_real(id)
	await suite.hover_at(suite.battle.grid.to_global(suite.battle.grid.hex_to_pixel(coordinate)))
	var targets: Array = []
	var arrays: Array = []
	if data.target_pattern != null and data.target_pattern.kind != Pattern.Kind.SINGLE:
		targets.assign(suite.battle.get_skill_pattern_targets(data, owner, coordinate))
		for index: int in targets.size():
			arrays.append(data.target_pattern.secondary_effects if data.target_pattern.kind == Pattern.Kind.CHAIN and index > 0 else data.effects)
	else:
		var target: Variant = owner if data.target_type in [Skill.TargetType.SELF, Skill.TargetType.EMPTY_HEX] else (suite.battle.get_enemy_at(coordinate) if data.target_type == Skill.TargetType.ENEMY else suite.battle.get_player_at(coordinate))
		targets.append(target)
		arrays.append(data.effects)
	var action := Effects.action_context(owner, "SKILL", data)
	var preview := preview_pure(owner, targets, arrays, coordinate, action, "Formal skill " + id)
	if data.effects.any(func(value): return value.effect_type == Effect.Type.SWAP):
		var swap_events: Array = preview.events.filter(func(value): return value.get("effect", -1) == Effect.Type.SWAP and value.get("success", false))
		suite.check(swap_events.size() == 2 and swap_events.all(func(value): return preview.units.get(value.unit, {}).get("hex", Vector2i(99, 99)) == value.destination), "Swap preview publishes each unit's own final destination: " + id)
	var before_ap: int = owner.ap
	var before: Dictionary = runtime()
	if not capture_name.is_empty() and capture_name != "11e-32-disrupted-intent": await suite.capture(capture_name)
	await suite.click_hex(coordinate)
	var alive: bool = owner.is_alive()
	var acted: bool = owner.ap == before_ap - data.ap_cost and (owner.skill_cooldowns.get(id, 0) == data.cooldown if alive else owner.skill_cooldowns.is_empty())
	var recorded: bool = owner.action_memory.used_active_skill_this_turn and owner.action_memory.last_active_skill_family == data.skill_family if alive else owner.action_memory.snapshot() == ActionMemory11E.new().snapshot()
	suite.check(acted and recorded, "Actual " + id + " pays approved AP/CD and records active family (death clears its runtime)")
	if acted:
		executed[id] = int(executed.get(id, 0)) + 1
	if capture_name == "11e-32-disrupted-intent": await suite.capture(capture_name)
	for unit: Variant in suite.battle.player_units + suite.battle.enemy_units:
		var predicted: Dictionary = preview.units.get(String(unit.name), {})
		if not predicted.is_empty():
			var actual: Dictionary = Conditions.snapshot(unit)
			suite.check(actual.hp == predicted.hp and actual.stress == predicted.stress and actual.hex == predicted.hex, "Preview/actual HP, stress and final hex match for " + id + "/" + String(unit.name))
			var actual_statuses: Array = actual.statuses.duplicate()
			var expected_statuses: Array = predicted.statuses.duplicate()
			actual_statuses.sort()
			expected_statuses.sort()
			suite.check(actual_statuses == expected_statuses and actual.memory == predicted.memory, "Preview/actual statuses and Memory match for " + id + "/" + String(unit.name))
	observations.append({"skill": id, "before": before.units, "preview_damage": preview.damage, "preview_healing": preview.healing, "preview_stress_removed": preview.stress_removed, "after": runtime().units, "ap_cost": before_ap - owner.ap, "cooldown": owner.skill_cooldowns.get(id, 0)})
	return preview


func reject(id: String, coordinate: Vector2i, reason: String) -> void:
	var data: Resource = suite.SkillsV2.get_skill(id)
	var before := runtime()
	suite.battle.select_skill(data)
	var played: bool = suite.battle.play_selected_skill(coordinate)
	suite.battle.cancel_skill_targeting()
	suite.check(not played and runtime() == before, id + " rejects " + reason + " without HP/AP/CD/Memory/log changes")


func refresh_turn(owner: Variant) -> void:
	force_turn(owner)
	owner.skill_cooldowns.clear()
	suite.battle._update_ui()


func catalog_checks() -> void:
	var original_traits: Array[String] = ["thick_fur", "steady_nerves", "predator_instinct", "field_medic", "arcane_conduit", "tenacious", "quick_footwork", "guardian_instinct"]
	suite.check(suite.SkillsV2.SKILLS.size() == 36 and suite.TraitCatalog11BC.TRAITS.size() == 16 and original_traits.all(func(id): return suite.TraitCatalog11BC.TRAITS.has(id)), "Current formal libraries contain exactly 36 skills and 16 NORMAL Traits while retaining the original eight Trait IDs")
	for id: String in NEW_IDS:
		var data: Resource = suite.SkillsV2.get_skill(id)
		suite.check([data.ap_cost, data.cooldown, data.range, data.skill_family] == CONTRACT[id], "New skill retains approved AP/CD/range/family: " + id)
		suite.check(suite.SkillsV2.is_equippable(data) and data.allowed_character_id.is_empty() and not data.sandbox_only and data.availability_scope == Skill.AvailabilityScope.NORMAL_LIBRARY, "New formal skill has no breed, class or stat restriction: " + id)
		for definition: Resource in suite.NormalCatalog11E.get_characters():
			var loadout: Resource = suite.make_loadout(strings([id, "", ""]))
			suite.check(loadout.validate(definition.character_kind).is_empty(), "All NORMAL templates may equip " + id + "/" + definition.character_id)


func defense_checks() -> void:
	for guard: bool in [false, true]:
		var owner: Variant = await equip_one("shield_bash")
		var target: Variant = suite.enemies[0]
		if guard: owner.statuses.apply("guard")
		var hp: int = target.hp
		await execute_real("shield_bash", target.hex_coordinate, "11e-16-shield-bash" if guard else "")
		suite.check(hp - target.hp == (5 if guard else 3) and target.statuses.has("weak") == guard and not owner.statuses.has("guard"), "Shield Bash ActionStart Guard grants +2/Weak and consumes source Guard only on legal success")
		await reject("shield_bash", target.hex_coordinate, "cooldown")
	var owner: Variant = await equip_one("brace")
	await execute_real("brace", owner.hex_coordinate)
	suite.check(suite.dogs.all(func(unit): return unit.statuses.has("braced")), "Brace applies nonstacking Braced to source and adjacent ally")
	refresh_turn(owner)
	await reject("brace", owner.hex_coordinate, "no unbraced target")
	var before_hex: Vector2i = owner.hex_coordinate
	var warden: Variant = suite.configure_enemy(0, "chain_warden")
	place(warden, Vector2i(5, 2))
	suite.battle.refresh_enemy_intents()
	suite.check(warden.intent.ability != null and warden.intent.ability.ability_id == "hook" and int(warden.intent.preview_effect.get("forced_move_distance", -1)) == 1, "Real Braced updates Chain Warden Hook's public pull preview from two hexes to one")
	suite.battle._update_ui()
	await suite.capture("11e-17-brace-vs-push")
	suite.battle.enemy_actions.execute(warden, warden.intent)
	suite.battle._update_ui()
	suite.check(owner.hex_coordinate == before_hex + Vector2i(1, 0) and not owner.statuses.has("braced"), "Real Brace consumes on Chain Warden's approved Hook reduced from two hexes to one")
	for id: String in ["interpose", "phase_exchange"]:
		owner = await equip_one(id)
		var ally: Variant = suite.dogs[1]
		if id == "phase_exchange": place(ally, Vector2i(5, 2))
		var origin: Vector2i = owner.hex_coordinate
		var goal: Vector2i = ally.hex_coordinate
		await execute_real(id, goal, "11e-18-interpose-swap" if id == "interpose" else "11e-26-phase-exchange")
		suite.check(owner.hex_coordinate == goal and ally.hex_coordinate == origin and suite.battle.grid.is_occupied(origin) and suite.battle.grid.is_occupied(goal) and owner.statuses.has("guard") == (id == "interpose"), "Formal " + id + " swaps occupancy atomically with correct source Guard")
		for side: int in [0, 1]:
			owner = await equip_one(id)
			ally = suite.dogs[1]
			(owner if side == 0 else ally).statuses.apply("rooted")
			await reject(id, ally.hex_coordinate, "Rooted actor/target")


func martial_checks() -> void:
	for guard: bool in [false, true]:
		var owner: Variant = await equip_one("guard_breaker")
		var target: Variant = suite.enemies[0]
		if guard: target.statuses.apply("guard")
		var hp: int = target.hp
		await execute_real("guard_breaker", target.hex_coordinate)
		suite.check(hp - target.hp == (2 if guard else 4) and not target.statuses.has("guard") and target.statuses.has("vulnerable") == guard, "Guard Breaker applies Vulnerable from ActionStart Guard after the normal damage pipeline")
	for forced: bool in [false, true]:
		var owner: Variant = await equip_one("follow_through")
		var target: Variant = suite.enemies[0]
		if forced:
			suite.battle.effects.resolve(owner, target, [effect(Effect.Type.PUSH, 0, 1)], Vector2i.ZERO, "SKILL")
			place(owner, Vector2i(3, 2))
		var hp: int = target.hp
		await execute_real("follow_through", target.hex_coordinate, "11e-19-follow-through" if forced else "")
		suite.check(hp - target.hp == (6 if forced else 4), "Follow Through gains exactly +2 only after actual round forced movement")
	for mode: String in ["alive", "kill", "rooted", "hazard", "dead_target"]:
		var owner: Variant = await equip_one("overrun")
		var target: Variant = suite.enemies[0]
		var origin: Vector2i = target.hex_coordinate
		if mode != "alive": target.hp = 4
		if mode == "rooted": owner.statuses.apply("rooted")
		if mode == "hazard": suite.spike(origin)
		if mode == "dead_target":
			target.take_damage(999)
			await reject("overrun", origin, "already dead enemy")
			continue
		var owner_hp: int = owner.hp
		await execute_real("overrun", origin, "11e-20-overrun-kill-move" if mode == "kill" else "")
		var moved: bool = mode in ["kill", "hazard"]
		suite.check(owner.hex_coordinate == (origin if moved else Vector2i(2, 2)) and owner.statuses.has("guard") == moved and owner.action_memory.active_move_hexes_this_turn == (1 if moved else 0), "Overrun %s advances and grants Guard only after a legal successful kill move" % mode)
		if mode == "hazard": suite.check(owner.hp < owner_hp, "Overrun landing resolves real terrain damage before granting Guard")


func assassination_checks() -> void:
	for mode: String in ["still", "active", "forced", "rescue"]:
		var owner: Variant = await equip_one("ambush")
		var target: Variant = suite.enemies[0]
		if mode == "active":
			place(target, Vector2i(5, 2))
			await suite.click_hex(owner.hex_coordinate)
			await suite.click_hex(Vector2i(4, 2))
		elif mode == "forced":
			suite.battle.effects.resolve(target, owner, [effect(Effect.Type.PUSH, 0, 1)], Vector2i.ZERO, "ENEMY")
			place(target, Vector2i(2, 2))
		elif mode == "rescue":
			suite.battle.effects.resolve(suite.dogs[1], owner, [effect(Effect.Type.MOVE_TARGET, 0, 2)], Vector2i(1, 2), "SKILL")
			place(target, Vector2i(2, 2))
		var hp: int = target.hp
		await execute_real("ambush", target.hex_coordinate, "11e-21-ambush" if mode == "active" else "")
		suite.check(hp - target.hp == (6 if mode == "active" else 4) and target.statuses.has("vulnerable") == (mode == "active"), "Ambush " + mode + " uses actual active movement only for +2/Vulnerable")
	for vulnerable: bool in [false, true]:
		var owner: Variant = await equip_one("hamstring")
		var target: Variant = suite.enemies[0]
		if vulnerable: target.statuses.apply("vulnerable")
		var hp: int = target.hp
		await execute_real("hamstring", target.hex_coordinate, "11e-22-hamstring" if vulnerable else "")
		suite.check(hp - target.hp == (4 if vulnerable else 3) and target.statuses.has("rooted") == vulnerable and target.statuses.has("vulnerable") == vulnerable, "Hamstring uses ActionStart Vulnerable without consuming it")
	for adjacent: bool in [false, true]:
		var owner: Variant = await equip_one("ghost_retreat")
		var destination := Vector2i(1, 2)
		place(suite.enemies[0], Vector2i(0, 2) if adjacent else Vector2i(5, 2))
		await execute_real("ghost_retreat", destination, "11e-23-ghost-retreat" if not adjacent else "")
		suite.check(owner.hex_coordinate == destination and owner.statuses.has("guard") == not adjacent and owner.action_memory.active_move_hexes_this_turn == 1, "Ghost Retreat checks living adjacent enemies at actual landing")
	var owner: Variant = await equip_one("ghost_retreat")
	owner.statuses.apply("rooted")
	await reject("ghost_retreat", Vector2i(1, 2), "Rooted movement")
	owner.statuses.remove("rooted")
	await reject("ghost_retreat", suite.dogs[1].hex_coordinate, "occupied destination")
	suite.set_wall(Vector2i(1, 2))
	await reject("ghost_retreat", Vector2i(1, 2), "wall destination")
	await reject("ghost_retreat", Vector2i(99, 99), "outside board")


func arcane_checks() -> void:
	var owner: Variant = await equip_one("chain_spark", suite.NormalCatalog11E.get_character("POODLE"))
	var primary: Variant = suite.enemies[0]
	place(primary, Vector2i(4, 2))
	place(suite.enemies[1], Vector2i(4, 3))
	place(suite.enemies[2], Vector2i(5, 2))
	suite.enemies[1].hp = 4
	suite.enemies[2].hp = 3
	var before_hp: Array = suite.enemies.map(func(unit): return unit.hp)
	await execute_real("chain_spark", primary.hex_coordinate, "11e-24-chain-spark")
	suite.check(before_hp[0] - primary.hp == 6 and before_hp[1] == suite.enemies[1].hp and before_hp[2] - suite.enemies[2].hp == 3, "Chain Spark applies Spell scaling to primary and only the lowest-ratio secondary")
	for ordering: String in ["ratio", "absolute", "stable", "none"]:
		owner = await equip_one("chain_spark")
		primary = suite.enemies[0]
		place(primary, Vector2i(4, 2))
		var first: Variant = suite.configure_enemy(1, "guardian")
		var second: Variant = suite.configure_enemy(2, "grunt")
		place(first, Vector2i(4, 3))
		place(second, Vector2i(5, 2))
		if ordering == "ratio": first.hp = 5; second.hp = 4
		elif ordering == "absolute": first.hp = first.max_hp / 2; second.hp = second.max_hp / 2
		elif ordering == "stable":
			first = suite.configure_enemy(1, "grunt")
			first.hp = 4; second.hp = 4
		else:
			place(first, Vector2i(8, 0)); place(second, Vector2i(8, 6))
		var data: Resource = suite.SkillsV2.get_skill("chain_spark")
		var targets: Array = suite.battle.get_skill_pattern_targets(data, owner, primary.hex_coordinate)
		var expected: Variant = first if ordering in ["ratio", "stable"] else second
		suite.check(targets.size() == (1 if ordering == "none" else 2) and targets[0] == primary and (ordering == "none" or targets[1] == expected), "CHAIN selects primary then at most one secondary by " + ordering)
		suite.battle.enemy_units.reverse()
		var reversed: Array = suite.battle.get_skill_pattern_targets(data, owner, primary.hex_coordinate)
		suite.check(reversed == targets, "CHAIN selection is independent of enemy array order: " + ordering)
		await execute_real("chain_spark", primary.hex_coordinate)
	owner = await equip_one("arcane_barrier")
	place(suite.enemies[0], Vector2i(4, 2))
	await execute_real("arcane_barrier", Vector2i(3, 2))
	suite.check(suite.battle.grid.objects.has(Vector2i(3, 2)) and not suite.battle.grid.has_los(owner.hex_coordinate, suite.enemies[0].hex_coordinate) and not suite.battle.grid.get_reachable_costs(owner.hex_coordinate, 1).has(Vector2i(3, 2)), "Formal Arcane Barrier immediately blocks LOS and BFS")
	suite.battle._update_ui()
	await suite.hover_at(suite.battle.grid.to_global(suite.battle.grid.hex_to_pixel(Vector2i(3, 2))))
	await suite.capture("11e-25-arcane-barrier-los")
	refresh_turn(owner)
	suite.check(not suite.battle.grid.objects.has(Vector2i(3, 2)), "Formal barrier expires at owner's real next turn start")
	for reason: String in ["occupied", "wall", "crate", "hazard", "los", "range"]:
		owner = await equip_one("arcane_barrier")
		var goal := Vector2i(3, 2)
		match reason:
			"occupied": goal = suite.dogs[1].hex_coordinate
			"wall": suite.set_wall(goal)
			"crate": suite.crate(goal)
			"hazard": suite.spike(goal)
			"los": suite.set_wall(goal); goal = Vector2i(4, 2)
			"range": goal = Vector2i(8, 2)
		await reject("arcane_barrier", goal, reason)
	owner = await equip_one("phase_exchange")
	var ally: Variant = suite.dogs[1]
	suite.spike(ally.hex_coordinate)
	var hp: int = owner.hp
	await execute_real("phase_exchange", ally.hex_coordinate)
	suite.check(owner.hp < hp and not owner.statuses.has("guard") and owner.action_memory.active_move_hexes_this_turn == 0, "Phase Exchange resolves landing terrain without giving Guard or active movement")


func support_checks() -> void:
	for mode: String in ["hp", "stress", "both", "none"]:
		var owner: Variant = await equip_one("fortifying_hymn", suite.NormalCatalog11E.get_character("POODLE"))
		var ally: Variant = suite.dogs[1]
		if mode in ["hp", "both"]: owner.hp -= 4; ally.hp -= 4
		if mode in ["stress", "both"]: owner.stress = 3; ally.stress = 3
		if mode == "none":
			await reject("fortifying_hymn", owner.hex_coordinate, "all full HP and stress zero")
			continue
		var hp: Array = [owner.hp, ally.hp]
		await execute_real("fortifying_hymn", owner.hex_coordinate, "11e-27-fortifying-hymn" if mode == "both" else "")
		suite.check(owner.hp - hp[0] == (3 if mode in ["hp", "both"] else 0) and ally.hp - hp[1] == (3 if mode in ["hp", "both"] else 0) and owner.stress == (2 if mode in ["stress", "both"] else 0) and ally.stress == (2 if mode in ["stress", "both"] else 0), "Fortifying Hymn independently heals and removes stress: " + mode)
	var owner: Variant = await equipped(["inspire", "fortifying_hymn", ""], suite.NormalCatalog11E.get_character("POODLE"))
	await execute_real("inspire", owner.hex_coordinate)
	suite.check(owner.statuses.has("inspired"), "Formal Inspire gives runtime Inspired")
	refresh_turn(owner)
	await reject("inspire", owner.hex_coordinate, "already Inspired")
	owner.hp -= 5
	suite.dogs[1].hp -= 5
	owner.stress = 3
	suite.dogs[1].stress = 3
	await execute_real("fortifying_hymn", owner.hex_coordinate, "11e-28-inspired")
	suite.check(owner.hp == owner.max_hp - 1 and suite.dogs[1].hp == suite.dogs[1].max_hp - 1 and owner.stress == 1 and suite.dogs[1].stress == 1 and not owner.statuses.has("inspired"), "Inspire→Hymn grants +1 to every heal/stress removal and consumes once after action")
	for definition_id: String in ["TIANYUAN_HOUND", "HUSKY", "GOLDEN_RETRIEVER"]:
		owner = await equip_one("shared_burden", suite.NormalCatalog11E.get_character(definition_id))
		var ally: Variant = suite.dogs[1]
		ally.stress = 5
		ally.statuses.apply("panicked")
		owner.stress = 5 if definition_id == "HUSKY" else 0
		var before: int = owner.stress
		await execute_real("shared_burden", ally.hex_coordinate, "11e-29-shared-burden" if definition_id == "HUSKY" else "")
		var expected_stress: int = 3 if definition_id == "HUSKY" else before + (1 if definition_id != "GOLDEN_RETRIEVER" else 0)
		suite.check(ally.stress == 3 and ally.statuses.has("panicked") and owner.stress == expected_stress, "Shared Burden preserves target panic and source Composure pipeline: " + definition_id)
		if definition_id == "HUSKY": suite.check(owner.statuses.has("panicked"), "Shared Burden source stress can trigger real Panic")
	owner = await equip_one("shared_burden")
	await reject("shared_burden", owner.hex_coordinate, "self")
	await reject("shared_burden", suite.dogs[1].hex_coordinate, "zero-stress ally")
	suite.dogs[1].stress = 3
	place(suite.dogs[1], Vector2i(4, 2))
	suite.set_wall(Vector2i(3, 2))
	await execute_real("shared_burden", suite.dogs[1].hex_coordinate)
	suite.check(suite.dogs[1].stress == 1, "Shared Burden intentionally ignores LOS while retaining range")


func control_checks() -> void:
	var owner: Variant = await equip_one("repulsion_pulse")
	place(suite.enemies[1], Vector2i(2, 1))
	place(suite.enemies[2], Vector2i(1, 3))
	suite.spike(Vector2i(4, 2))
	suite.battle.enemy_units.reverse()
	await execute_real("repulsion_pulse", owner.hex_coordinate, "11e-30-repulsion-pulse")
	suite.check(suite.enemies[0].hex_coordinate == Vector2i(4, 2) and suite.enemies[1].hex_coordinate == Vector2i(2, 0) and suite.enemies[2].hex_coordinate == Vector2i(0, 4) and suite.enemies[0].hp < suite.enemies[0].max_hp, "Repulsion Pulse updates each occupancy and resolves hazard landing")
	var moves: Array = suite.diagnostics.events.filter(func(event): return event.kind == "EFFECT" and event.get("effect", -1) == Effect.Type.PUSH and event.get("success", false))
	suite.check(moves.map(func(event): return event.target) == ["EnemyA", "EnemyB", "EnemyC"], "Repulsion Pulse executes successful enemies in stable ID order")
	for reason: String in ["rooted", "braced", "wall"]:
		owner = await equip_one("repulsion_pulse")
		var target: Variant = suite.enemies[0]
		if reason == "wall": suite.set_wall(Vector2i(4, 2))
		else: target.statuses.apply(reason)
		await reject("repulsion_pulse", owner.hex_coordinate, "no actual movable target: " + reason)
	owner = await equip_one("repulsion_pulse")
	place(suite.enemies[1], Vector2i(2, 1))
	suite.enemies[0].statuses.apply("braced")
	await execute_real("repulsion_pulse", owner.hex_coordinate)
	suite.check(suite.enemies[0].hex_coordinate == Vector2i(3, 2) and not suite.enemies[0].statuses.has("braced") and suite.enemies[0].action_memory.forced_move_events_this_round == 0 and suite.enemies[1].hex_coordinate == Vector2i(2, 0), "Mixed Repulsion consumes legal Braced reduction-to-zero while another enemy actually moves")
	owner = await equip_one("repulsion_pulse")
	place(suite.enemies[1], Vector2i(2, 1))
	for target: Variant in suite.enemies.slice(0, 2): target.statuses.apply("braced")
	await reject("repulsion_pulse", owner.hex_coordinate, "all adjacent targets Braced and no actual movement")
	for vulnerable: bool in [false, true]:
		owner = await equip_one("pin_down")
		var target: Variant = suite.enemies[0]
		if vulnerable: target.statuses.apply("vulnerable")
		var hp: int = target.hp
		await execute_real("pin_down", target.hex_coordinate, "11e-31-pin-down" if vulnerable else "")
		suite.check(target.hp == hp and target.statuses.has("rooted") == vulnerable and target.statuses.has("weak") == not vulnerable, "Pin Down reads ActionStart Vulnerable for mutually exclusive status without damage")
	owner = await equip_one("disrupt")
	await reject("disrupt", suite.enemies[0].hex_coordinate, "enemy with no special ability")
	var target: Variant = suite.configure_enemy(0, "hex_mage")
	place(target, Vector2i(4, 2))
	suite.battle.refresh_enemy_intents()
	await execute_real("disrupt", target.hex_coordinate, "11e-32-disrupted-intent")
	suite.check(target.statuses.has("disrupted") and (target.intent.ability == null or target.intent.ability.ability_kind == Ability.AbilityKind.BASIC_ATTACK), "Formal Disrupt refreshes unlocked intent to allowed basic attack/move")
	refresh_turn(owner)
	await reject("disrupt", target.hex_coordinate, "already Disrupted")
	for reason: String in ["los", "range", "ap"]:
		owner = await equip_one("pin_down")
		place(suite.enemies[0], Vector2i(4, 2) if reason != "range" else Vector2i(8, 2))
		if reason == "los": suite.set_wall(Vector2i(3, 2))
		if reason == "ap": owner.ap = 0
		await reject("pin_down", suite.enemies[0].hex_coordinate, reason)


func action_boundary_checks() -> void:
	for id: String in NEW_IDS:
		var owner: Variant = await equip_one(id)
		owner.ap = 0
		var data: Resource = suite.SkillsV2.get_skill(id)
		suite.check(suite.battle.skill_unavailable_reason(data) == "行动点不足" and suite.battle.get_valid_skill_targets(data).is_empty(), "AP zero hides all actually unavailable target cells: " + id)
		await reject(id, suite.enemies[0].hex_coordinate, "AP zero")
	var owner: Variant = await equip_one("shield_bash")
	owner.statuses.apply("guard")
	var target: Variant = suite.enemies[0]
	target.hp = 1
	var origin: Vector2i = target.hex_coordinate
	await execute_real("shield_bash", origin)
	suite.check(not target.is_alive() and not target.statuses.has("weak") and not owner.statuses.has("guard") and not suite.battle.grid.is_occupied(origin), "Lethal Shield Bash still consumes source Guard but skips dead-target Weak and releases occupancy")
	for id: String in ["guard_breaker", "ambush", "hamstring"]:
		owner = await equip_one(id)
		target = suite.enemies[0]
		target.hp = 1
		if id == "guard_breaker": target.statuses.apply("guard")
		if id == "ambush": owner.action_memory.record_active_move(2)
		if id == "hamstring": target.statuses.apply("vulnerable")
		origin = target.hex_coordinate
		await execute_real(id, origin)
		suite.check(not target.is_alive() and target.statuses.entries.is_empty() and not suite.battle.grid.is_occupied(origin), "Lethal " + id + " never reapplies its payoff status to a dead target")
	for id: String in ["interpose", "phase_exchange"]:
		for death_side: String in ["source", "target", "both"]:
			owner = await equip_one(id)
			var ally: Variant = suite.dogs[1]
			var source_origin: Vector2i = owner.hex_coordinate
			var target_origin: Vector2i = ally.hex_coordinate
			if death_side in ["source", "both"]:
				suite.spike(target_origin)
				owner.hp = 1
			if death_side in ["target", "both"]:
				suite.spike(source_origin)
				ally.hp = 1
			await execute_real(id, target_origin)
			suite.check(owner.hex_coordinate == target_origin and ally.hex_coordinate == source_origin and owner.is_alive() == (death_side == "target") and ally.is_alive() == (death_side == "source"), "Swap resolves source then target landing, even if source dies: " + id + "/" + death_side)
			suite.check(suite.battle.grid.is_occupied(target_origin) == owner.is_alive() and suite.battle.grid.is_occupied(source_origin) == ally.is_alive(), "Lethal swap releases precisely the dead units' new occupied cells: " + id + "/" + death_side)
			suite.check(not owner.statuses.has("guard") if not owner.is_alive() else owner.statuses.has("guard") == (id == "interpose"), "Post-swap Guard applies only to surviving Interpose source: " + death_side)
			if death_side == "both": suite.check(suite.battle.battle_state == suite.Battle.BattleState.BATTLE_LOST, "Both-player lethal swap ends battle in Defeat")
	owner = await equip_one("overrun")
	target = suite.enemies[0]
	target.hp = 1
	suite.spike(target.hex_coordinate)
	owner.hp = 1
	await execute_real("overrun", target.hex_coordinate)
	suite.check(not owner.is_alive() and not target.is_alive() and not owner.statuses.has("guard") and not suite.battle.grid.is_occupied(target.hex_coordinate), "Lethal Overrun landing clears source Memory and never grants dead-source Guard")
	owner = await equip_one("chain_spark", suite.NormalCatalog11E.get_character("POODLE"))
	target = suite.enemies[0]
	place(target, Vector2i(4, 2))
	place(suite.enemies[1], Vector2i(4, 3))
	target.hp = 1
	suite.enemies[1].hp = 3
	await execute_real("chain_spark", target.hex_coordinate)
	suite.check(not target.is_alive() and not suite.enemies[1].is_alive() and not suite.battle.grid.is_occupied(target.hex_coordinate) and not suite.battle.grid.is_occupied(suite.enemies[1].hex_coordinate), "CHAIN retains its planned secondary after primary death and releases both occupancies")
	for enemy_id: String in ["hex_mage", "war_caller", "marksman", "dread_whisperer", "chain_warden"]:
		owner = await equip_one("disrupt")
		target = suite.configure_enemy(0, enemy_id)
		place(target, Vector2i(4, 2))
		suite.battle.refresh_enemy_intents()
		await execute_real("disrupt", target.hex_coordinate)
		suite.check(target.statuses.has("disrupted") and (target.intent.ability == null or target.intent.ability.ability_kind == Ability.AbilityKind.BASIC_ATTACK), "Formal Disrupt permits only ordinary fallback for each special enemy: " + enemy_id)
	owner = await equip_one("arcane_barrier")
	var marksman: Variant = suite.configure_enemy(0, "marksman")
	place(marksman, Vector2i(5, 2))
	place(suite.dogs[1], Vector2i(8, 6))
	suite.battle.refresh_enemy_intents()
	var old_intent: Variant = marksman.intent
	var signature: Dictionary = suite.battle._intent_data(old_intent).duplicate(true)
	await execute_real("arcane_barrier", Vector2i(3, 2))
	suite.check(marksman.intent != old_intent and suite.battle._intent_data(marksman.intent) != signature, "Actual barrier creation refreshes unlocked Marksman intent after LOS closes")
	refresh_turn(owner)
	suite.check(suite.battle.grid.has_los(owner.hex_coordinate, marksman.hex_coordinate), "Actual barrier expiry refreshes the current board LOS")
	suite.check(not suite.battle._actions_revealed and suite.clear_ranges() and suite.battle.skill_targets.is_empty(), "Barrier expiry and AP refresh do not automatically reveal player action ranges")
	await execute_real("arcane_barrier", Vector2i(3, 2))
	var obstacle: Variant = suite.battle.grid.get_object_at(Vector2i(3, 2))
	force_turn(marksman)
	var locked: Variant = suite.battle.current_enemy_action_snapshot
	var locked_signature: Dictionary = suite.battle._intent_data(locked).duplicate(true)
	obstacle.take_damage(3)
	await suite.process_frame
	await suite.process_frame
	suite.check(suite.battle.current_enemy_action_snapshot == locked and suite.battle._intent_data(locked) == locked_signature, "Destruction of a real formal barrier never rewrites a locked enemy action snapshot")
	suite.check(not is_instance_valid(obstacle) and suite.battle.grid.has_los(owner.hex_coordinate, marksman.hex_coordinate), "Destroyed formal barrier frees its node and restores LOS during the locked turn")
	owner = await equip_one("pin_down")
	force_turn(suite.enemies[0])
	await reject("pin_down", suite.enemies[0].hex_coordinate, "enemy turn input lock")
	suite.check(suite.battle.get_valid_skill_targets(suite.SkillsV2.get_skill("pin_down")).is_empty(), "Enemy turn never reveals player skill target cells")


func metric_condition_checks() -> void:
	var rows: Array = [
		["follow_through", "forced_move_payoff_count", false], ["follow_through", "forced_move_payoff_count", true],
		["ambush", "move_payoff_count", false], ["ambush", "move_payoff_count", true],
		["shield_bash", "guard_conversion_count", false], ["shield_bash", "guard_conversion_count", true],
	]
	for row: Array in rows:
		var owner: Variant = await equip_one(row[0])
		var target: Variant = suite.configure_enemy(0, "guardian")
		place(target, Vector2i(3, 2))
		target.statuses.apply("vulnerable")
		if row[0] == "ambush": owner.statuses.apply("inspired")
		if row[2]:
			if row[0] == "follow_through":
				suite.battle.effects.resolve(owner, target, [effect(Effect.Type.PUSH, 0, 1)], Vector2i.ZERO, "SKILL")
				place(owner, Vector2i(3, 2))
			elif row[0] == "ambush": owner.action_memory.record_active_move(2)
			else: owner.statuses.apply("guard")
		var before: int = int(suite.diagnostics.synergy_metrics[row[1]])
		await execute_real(row[0], target.hex_coordinate)
		suite.check(int(suite.diagnostics.synergy_metrics[row[1]]) - before == (1 if row[2] else 0), "Specific synergy metric counts its real condition, not unrelated Vulnerable/Inspired: " + row[0] + "/" + str(row[2]))


func preview_layout_checks() -> void:
	suite.root.size = Vector2i(1152, 648)
	for id: String in ["fortifying_hymn", "repulsion_pulse", "phase_exchange"]:
		var owner: Variant = await equip_one(id)
		var goal: Vector2i = owner.hex_coordinate
		if id == "fortifying_hymn":
			owner.hp -= 4; suite.dogs[1].hp -= 4
			owner.stress = 4; suite.dogs[1].stress = 4
			owner.statuses.apply("inspired")
		elif id == "repulsion_pulse":
			place(suite.enemies[1], Vector2i(2, 1))
			place(suite.enemies[2], Vector2i(1, 3))
		else:
			goal = suite.dogs[1].hex_coordinate
			suite.spike(owner.hex_coordinate)
			suite.spike(goal)
			owner.hp = 1; suite.dogs[1].hp = 1
		await select_real(id)
		await suite.hover_at(suite.battle.grid.to_global(suite.battle.grid.hex_to_pixel(goal)))
		suite.battle._update_ui()
		await suite.process_frame
		var preview_bottom: float = suite.battle.preview_label.global_position.y + suite.battle.preview_label.get_minimum_size().y
		var skill_top: float = suite.battle.skill_ui.global_position.y
		observations.append({"preview_layout": id, "viewport": "1152x648", "preview_bottom": preview_bottom, "skill_top": skill_top, "text": suite.battle.preview_label.text})
		suite.check(preview_bottom <= skill_top, "Actual multi-target/lethal preview remains above skill buttons at 1152x648: " + id)
		if preview_bottom > skill_top: await suite.capture("11e-failed-preview-minimum-size-" + id)
	var ring_owner: Variant = await equip_one("repulsion_pulse")
	place(suite.dogs[1], Vector2i(8, 6))
	for index in suite.enemies.size(): place(suite.enemies[index], Vector2i(7 - index, 6))
	var neighbors: Array[Vector2i] = suite.battle.grid.get_hex_neighbors(ring_owner.hex_coordinate)
	for index in neighbors.size():
		var enemy: Variant
		if index < suite.enemies.size():
			enemy = suite.enemies[index]
		else:
			enemy = load("res://scripts/enemy_unit.gd").new()
			enemy.name = "RingEnemy%d" % index
			enemy.configure(suite.Catalog.TYPES.chain_warden)
			enemy.hex_coordinate = neighbors[index]
			suite.battle.grid.add_child(enemy)
			suite.battle.enemy_units.append(enemy)
		place(enemy, neighbors[index])
	await select_real("repulsion_pulse")
	await suite.hover_at(suite.battle.grid.to_global(suite.battle.grid.hex_to_pixel(ring_owner.hex_coordinate)))
	suite.battle._update_ui()
	await suite.process_frame
	suite.check(suite.battle.get_skill_pattern_targets(suite.SkillsV2.get_skill("repulsion_pulse"), ring_owner, ring_owner.hex_coordinate).size() == 6, "Maximum adjacent-enemy preview includes all six legal push targets")
	var ring_bottom: float = suite.battle.preview_label.global_position.y + suite.battle.preview_label.get_minimum_size().y
	var ring_skill_top: float = suite.battle.skill_ui.global_position.y
	suite.check(ring_bottom <= ring_skill_top, "Six-enemy preview stays above skill buttons at 1152x648")
	if ring_bottom > ring_skill_top: await suite.capture("11e-failed-preview-six-enemies")
	suite.root.size = Vector2i(1280, 800)
	await suite.process_frame


func build_checks() -> void:
	for name: String in BUILDS:
		var owner: Variant = await equipped(BUILDS[name], suite.NormalCatalog11E.get_character("TIANYUAN_HOUND"))
		var target: Variant = suite.configure_enemy(0, "guardian")
		place(target, Vector2i(3, 2))
		match name:
			"guard":
				await execute_real("bodyguard", owner.hex_coordinate)
				await execute_real("shield_bash", target.hex_coordinate)
				await execute_real("brace", owner.hex_coordinate, "11e-09-guard-engine")
				suite.check(target.statuses.has("weak") and owner.statuses.has("braced") and not owner.statuses.has("guard"), "Guard Engine uses source Guard conversion into Weak, then Brace")
			"hunt":
				await execute_real("mark_prey", target.hex_coordinate)
				await execute_real("backstab", target.hex_coordinate)
				await execute_real("hamstring", target.hex_coordinate, "11e-10-vulnerable-hunt")
				suite.check(target.statuses.has("vulnerable") and target.statuses.has("rooted"), "Vulnerable Hunt uses cross-family Mark→Backstab→Hamstring")
			"forced":
				await execute_real("battering_ram", target.hex_coordinate)
				refresh_turn(owner)
				await execute_real("gravity_grip", target.hex_coordinate)
				suite.check(target.action_memory.forced_move_events_this_round >= 2, "Forced Move build combines Martial push and Arcane pull before the Memory payoff")
				await execute_real("follow_through", target.hex_coordinate, "11e-11-forced-move-build")
			"mobility":
				place(target, Vector2i(4, 2))
				await select_real("pounce")
				await suite.click_hex(target.hex_coordinate)
				await suite.click_hex(Vector2i(3, 2))
				suite.check(owner.hex_coordinate == Vector2i(3, 2), "Mobility build begins with real two-stage Pounce")
				await execute_real("ghost_retreat", Vector2i(3, 3))
				await execute_real("ambush", target.hex_coordinate, "11e-12-mobility-build")
			"mental":
				owner.hp -= 4; suite.dogs[1].hp -= 4
				owner.stress = 5; suite.dogs[1].stress = 5
				await execute_real("calm_rally", owner.hex_coordinate)
				await execute_real("fortifying_hymn", owner.hex_coordinate)
				refresh_turn(owner)
				await execute_real("shared_burden", suite.dogs[1].hex_coordinate, "11e-13-mental-support")
			"control":
				await execute_real("binding_curse", target.hex_coordinate)
				await execute_real("disrupting_howl", owner.hex_coordinate)
				refresh_turn(owner)
				await execute_real("pin_down", target.hex_coordinate, "11e-14-control-build")
			"arcane":
				place(target, Vector2i(4, 2))
				await execute_real("arcane_bolt", target.hex_coordinate)
				await execute_real("chain_spark", target.hex_coordinate)
				await execute_real("arcane_barrier", Vector2i(3, 2), "11e-15-arcane-build")
		observations.append({"build": name, "skills": BUILDS[name], "diagnostics": suite.diagnostics.export_data()})

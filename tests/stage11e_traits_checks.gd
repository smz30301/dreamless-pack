extends "res://tests/stage11e_foundation_checks.gd"

const Traits11E = preload("res://traits/trait_resolver.gd")
const Memory11E = preload("res://combat/combat_action_memory.gd")
const NEW_TRAITS11E: Array[String] = ["pack_hunter", "momentum", "opportunist", "tactical_relay", "empathic_heart", "anchor_stance", "second_wind", "steady_aim"]
const OLD_TRAITS11E: Array[String] = ["thick_fur", "steady_nerves", "predator_instinct", "field_medic", "arcane_conduit", "tenacious", "quick_footwork", "guardian_instinct"]
var trait_observations: Array[Dictionary] = []


func run(test_suite: Variant) -> void:
	suite = test_suite
	var resources: Dictionary = suite.definitions_snapshot_11e()
	await catalog_traits()
	await damage_traits()
	await movement_damage_conditions()
	await tactical_relay()
	await empathic_heart()
	await anchor_stance()
	await second_wind()
	await restart_runtime()
	suite.check_resource_purity_11e(resources, "All eight new formal Traits preserve shared character/skill/Trait/map definitions")
	suite.ecosystem_observations["trait_actions"] = trait_observations


func equipped_trait(id: String, ids: Array = ["shield_bash", "arcane_bolt", "fortifying_hymn"], definition: Resource = null) -> Variant:
	var owner: Variant = await fresh(definition)
	var configuration: Resource = suite.trait_loadout_11bc(id, strings(ids))
	suite.check(owner.try_set_loadout(configuration) and owner.get_trait() == suite.TraitCatalog11BC.get_trait(id), "Runtime equips the actual formal Trait: " + id)
	suite.battle._update_ui()
	await suite.process_frame
	return owner


func execute_skill(id: String, coordinate: Vector2i, capture_name: String = "") -> Dictionary:
	var owner: Variant = suite.battle.current_acting_unit
	var data: Resource = suite.SkillsV2.get_skill(id)
	suite.battle._update_ui()
	await suite.process_frame
	await suite.press_skill_v2(owner.loadout.active_skill_ids.find(id), id)
	await suite.hover_at(suite.battle.grid.to_global(suite.battle.grid.hex_to_pixel(coordinate)))
	var before: Dictionary = runtime()
	var definitions: Dictionary = suite.definitions_snapshot_11e()
	var first: Dictionary = suite.battle.preview_skill_action(data, coordinate)
	var second: Dictionary = suite.battle.preview_skill_action(data, coordinate)
	suite.check(first == second and runtime() == before, "Formal Trait skill preview is repeated, pure and deterministic: " + id)
	suite.check_resource_purity_11e(definitions, "Formal Trait preview never changes shared definitions: " + id)
	var ap: int = owner.ap
	var events: int = suite.diagnostics.events.size()
	if not capture_name.is_empty(): await suite.capture(capture_name)
	await suite.click_hex(coordinate)
	suite.check(owner.ap == ap - data.ap_cost and owner.skill_cooldowns.get(id, 0) == data.cooldown, "Trait skill executes through real input and pays exactly its AP/CD: " + id)
	for unit: Variant in suite.battle.player_units + suite.battle.enemy_units:
		var predicted: Dictionary = first.units.get(String(unit.name), {})
		if predicted.is_empty(): continue
		var actual: Dictionary = Conditions.snapshot(unit)
		var actual_statuses: Array = actual.statuses.duplicate()
		var predicted_statuses: Array = predicted.statuses.duplicate()
		actual_statuses.sort()
		predicted_statuses.sort()
		suite.check(actual.hp == predicted.hp and actual.stress == predicted.stress and actual.hex == predicted.hex and actual.memory == predicted.memory and actual_statuses == predicted_statuses, "Trait preview matches actual HP/stress/hex/status/Memory: " + id + "/" + String(unit.name))
	trait_observations.append({"trait": owner.get_trait().trait_id, "skill": id, "preview_damage": first.damage, "preview_healing": first.healing, "preview_stress_removed": first.stress_removed, "runtime": [owner.trait_runtime.used, owner.trait_runtime.trigger_count], "events": suite.diagnostics.events.slice(events)})
	return first


func play_card(id: String, coordinate: Vector2i) -> void:
	var owner: Variant = suite.battle.current_acting_unit
	var cards: Array = suite.give_hand(strings([id]))
	suite.check(cards.size() == 1 and cards[0].data.id == id, "Shared card fixture reorders a real existing instance: " + id)
	await suite.click_card(0)
	await suite.click_hex(coordinate)
	suite.check(owner.action_memory.used_card_this_turn and not suite.battle.deck.hand.has(cards[0]), "Actual shared card success arms Memory only after leaving hand: " + id)


func ready_next_skill(owner: Variant) -> void:
	owner.ap = owner.max_ap
	owner.skill_cooldowns.clear()
	suite.battle._update_ui()


func catalog_traits() -> void:
	var expected: Array[String] = OLD_TRAITS11E + NEW_TRAITS11E
	var actual: Array = suite.TraitCatalog11BC.TRAITS.keys()
	expected.sort()
	actual.sort()
	suite.check(actual == expected and actual.size() == 16, "Formal NORMAL Trait pool is exactly the original eight plus the approved eight new IDs")
	suite.check(suite.TraitCatalog11BC.SPECIAL_TRAITS.keys() == ["blood_scent"] and suite.TraitCatalog11BC.get_trait("blood_scent").availability_scope == Trait.AvailabilityScope.SPECIAL_FIXED and not suite.TraitCatalog11BC.is_equippable(suite.TraitCatalog11BC.get_trait("blood_scent")), "Blood Scent remains exclusively SPECIAL_FIXED outside NORMAL pool")
	for id: String in NEW_TRAITS11E:
		var definition: Resource = suite.TraitCatalog11BC.get_trait(id)
		suite.check(definition != null and definition.availability_scope == Trait.AvailabilityScope.NORMAL_LIBRARY and suite.TraitCatalog11BC.is_equippable(definition), "New Trait is a formal unrestricted NORMAL resource: " + id)
		var scope: int = Trait.OnceScope.PER_ROUND if id == "anchor_stance" else (Trait.OnceScope.PER_BATTLE if id == "second_wind" else Trait.OnceScope.PER_OWN_TURN)
		suite.check(definition.once_scope == scope, "Trait uses its approved lifetime scope: " + id)
		for template: Resource in suite.NormalCatalog11E.get_characters():
			var configuration: Resource = suite.trait_loadout_11bc(id, strings(["", "", ""]))
			suite.check(configuration.validate(template.character_kind).is_empty(), "Every NORMAL breed freely accepts Trait " + id + "/" + template.character_id)
		for special: Resource in suite.Characters11D.CHARACTERS.values():
			var configuration: Resource = special.default_loadout.duplicate(true)
			configuration.trait_id = id
			suite.check(not configuration.validate(special.character_kind, special.special_profile).is_empty(), "SPECIAL fixed kit rejects a NORMAL Trait replacement: " + special.character_id + "/" + id)
	var invalid: Resource = suite.trait_loadout_11bc("blood_scent", strings(["", "", ""]))
	suite.check(not invalid.validate(0).is_empty(), "NORMAL loadout rejects Blood Scent even when selected by ID")


func damage_traits() -> void:
	for id: String in ["pack_hunter", "momentum", "opportunist", "steady_aim"]:
		var owner: Variant = await equipped_trait(id)
		var target: Variant = suite.configure_enemy(0, "guardian")
		place(target, Vector2i(4, 2) if id == "steady_aim" else Vector2i(3, 2))
		if id == "momentum": owner.action_memory.record_active_move(2)
		if id == "opportunist": target.statuses.apply("weak")
		if id == "steady_aim": owner.statuses.apply("weak")
		owner.attack_power = 0
		target.statuses.apply("guard")
		var skill_id: String = "arcane_bolt" if id == "steady_aim" else "shield_bash"
		var hp: int = target.hp
		await execute_skill(skill_id, target.hex_coordinate)
		suite.check(target.hp == hp and not owner.trait_runtime.used and owner.trait_runtime.trigger_count == 0, "Guard-reduced zero HP damage does not consume " + id)
		owner.statuses.remove("weak")
		ready_next_skill(owner)
		await execute_skill(skill_id, target.hex_coordinate)
		suite.check(hp - target.hp == (3 if id == "steady_aim" else 2) and owner.trait_runtime.used and owner.trait_runtime.trigger_count == 1, "First actual positive HP damage adds and consumes exactly one point: " + id)
		ready_next_skill(owner)
		hp = target.hp
		await execute_skill(skill_id, target.hex_coordinate)
		suite.check(hp - target.hp == (2 if id == "steady_aim" else 1) and owner.trait_runtime.trigger_count == 1, "Second same-own-turn hit cannot repeat " + id)
		force_turn(suite.dogs[1])
		suite.check(owner.trait_runtime.used, "Another Friendly's own turn cannot refresh " + id)
		force_turn(owner)
		suite.check(not owner.trait_runtime.used and owner.trait_runtime.trigger_count == 1, "New own turn restores availability and preserves diagnostic trigger history: " + id)
		owner = await equipped_trait(id)
		target = suite.enemies[0]
		if id == "momentum": owner.action_memory.record_active_move(2)
		if id == "opportunist": target.statuses.apply("rooted")
		if id == "steady_aim": place(target, Vector2i(4, 2))
		var direct := effect(Effect.Type.DAMAGE, 2)
		var context := Effects.action_context(owner, "TRAIT")
		var before_hp: int = target.hp
		suite.battle.effects.resolve(owner, target, [direct], Vector2i.ZERO, "TRAIT", context)
		suite.check(before_hp - target.hp == 2 and not owner.trait_runtime.used, "Trait-generated damage cannot recursively trigger its owner: " + id)
		var environment: Dictionary = Effects.damage_preview(owner, target, 2, Effects.DamageKind.ENVIRONMENTAL)
		suite.check(environment.final == 2 and not owner.trait_runtime.used, "Environmental damage bypasses direct-damage Trait: " + id)
	var owner: Variant = await equipped_trait("pack_hunter")
	var target: Variant = suite.enemies[0]
	for mode: String in ["far", "dead"]:
		if mode == "far": place(suite.dogs[1], Vector2i(7, 3))
		else: suite.dogs[1].take_damage(999)
		var hp: int = target.hp
		await execute_skill("shield_bash", target.hex_coordinate)
		suite.check(hp - target.hp == 3 and not owner.trait_runtime.used, "Pack Hunter excludes absent/dead other Friendly: " + mode)
		ready_next_skill(owner)
	owner = await equipped_trait("pack_hunter")
	var ally: Variant = suite.dogs[1]
	var hp: int = ally.hp
	suite.battle.effects.resolve(owner, ally, [effect(Effect.Type.DAMAGE, 1)], Vector2i.ZERO, "ATTACK")
	suite.check(hp - ally.hp == 1 and not owner.trait_runtime.used, "Pack Hunter excludes friendly damage")
	var object: Variant = suite.crate(Vector2i(3, 1))
	hp = object.hp
	suite.battle.effects.resolve(owner, object, [effect(Effect.Type.DAMAGE, 1)], Vector2i.ZERO, "ATTACK")
	suite.check(hp - object.hp == 1 and not owner.trait_runtime.used, "Pack Hunter excludes destructible objects")
	for status: String in ["weak", "rooted", "vulnerable", ""]:
		owner = await equipped_trait("opportunist")
		target = suite.enemies[0]
		if not status.is_empty(): target.statuses.apply(status)
		hp = target.hp
		await execute_skill("shield_bash", target.hex_coordinate)
		var eligible: bool = status in ["weak", "rooted"]
		suite.check(hp - target.hp == (4 if eligible or status == "vulnerable" else 3) and owner.trait_runtime.used == eligible, "Opportunist requires Weak OR Rooted, not unrelated Vulnerable: " + status)
	owner = await equipped_trait("opportunist")
	ally = suite.dogs[1]
	ally.statuses.apply("weak")
	hp = ally.hp
	suite.battle.effects.resolve(owner, ally, [effect(Effect.Type.DAMAGE, 1)], Vector2i.ZERO, "ATTACK")
	object = suite.crate(Vector2i(3, 1))
	var object_hp: int = object.hp
	suite.battle.effects.resolve(owner, object, [effect(Effect.Type.DAMAGE, 1)], Vector2i.ZERO, "ATTACK")
	suite.check(hp - ally.hp == 1 and object_hp - object.hp == 1 and not owner.trait_runtime.used, "Opportunist's explicit enemy-only restriction excludes Friendly and objects")
	for id: String in ["momentum", "steady_aim"]:
		owner = await equipped_trait(id)
		if id == "momentum": owner.action_memory.record_active_move(2)
		object = suite.crate(Vector2i(4, 2))
		var direct := effect(Effect.Type.DAMAGE, 1)
		var context := Effects.action_context(owner, "SKILL" if id == "momentum" else "ATTACK")
		var preview := preview_pure(owner, [object], [[direct]], object.hex_coordinate, context, "Object DIRECT target for " + id)
		hp = object.hp
		suite.battle.effects.resolve(owner, object, [direct], object.hex_coordinate, String(context.source_type), context)
		suite.check(hp - object.hp == 2 and preview.damage == 2 and owner.trait_runtime.used, "Momentum/Steady Aim have no invented enemy-only restriction: " + id)


func movement_damage_conditions() -> void:
	var owner: Variant = await equipped_trait("momentum")
	var target: Variant = suite.configure_enemy(0, "guardian")
	place(target, Vector2i(5, 2))
	await suite.click_hex(owner.hex_coordinate)
	await suite.click_hex(Vector2i(4, 2))
	suite.check(owner.hex_coordinate == Vector2i(4, 2) and owner.action_memory.active_move_hexes_this_turn == 2 and owner.ap == 2, "Actual two-hex basic movement records Momentum's active movement")
	var hp: int = target.hp
	await play_card("strike", target.hex_coordinate)
	suite.check(hp - target.hp == 4 and not owner.trait_runtime.used, "Momentum does not enhance a shared card after moving two hexes")
	hp = target.hp
	await execute_skill("shield_bash", target.hex_coordinate)
	suite.check(hp - target.hp == 4 and owner.trait_runtime.trigger_count == 1, "Momentum enhances the first SKILL after actual two-hex movement")
	for mode: String in ["still", "forced", "one_hex", "rescue"]:
		owner = await equipped_trait("momentum")
		target = suite.enemies[0]
		if mode == "forced":
			suite.battle.effects.resolve(target, owner, [effect(Effect.Type.PUSH, 0, 1)], Vector2i.ZERO, "ENEMY")
			place(target, Vector2i(2, 2))
		elif mode == "one_hex":
			place(target, Vector2i(4, 2))
			await suite.click_hex(owner.hex_coordinate)
			await suite.click_hex(Vector2i(3, 2))
		elif mode == "rescue":
			suite.battle.effects.resolve(suite.dogs[1], owner, [effect(Effect.Type.MOVE_TARGET, 0, 2)], Vector2i(1, 2), "SKILL")
			place(target, Vector2i(2, 2))
		hp = target.hp
		await execute_skill("shield_bash", target.hex_coordinate)
		suite.check(hp - target.hp == 3 and not owner.trait_runtime.used and owner.action_memory.active_move_hexes_this_turn < 2, "Momentum excludes non-qualifying movement: " + mode)
	for mode: String in ["far", "near", "active", "forced"]:
		owner = await equipped_trait("steady_aim")
		target = suite.enemies[0]
		place(target, Vector2i(4, 2) if mode != "near" else Vector2i(3, 2))
		if mode == "active": owner.action_memory.record_active_move(1)
		if mode == "forced":
			place(target, Vector2i(3, 2))
			suite.battle.effects.resolve(target, owner, [effect(Effect.Type.PUSH, 0, 1)], Vector2i.ZERO, "ENEMY")
		hp = target.hp
		await execute_skill("arcane_bolt", target.hex_coordinate)
		var eligible: bool = mode in ["far", "forced"]
		suite.check(hp - target.hp == (3 if eligible else 2) and owner.trait_runtime.used == eligible, "Steady Aim checks distance and active rather than forced movement: " + mode)


func tactical_relay() -> void:
	var owner: Variant = await equipped_trait("tactical_relay", ["fortifying_hymn", "inspire", "shield_bash"], suite.NormalCatalog11E.get_character("POODLE"))
	var target: Variant = suite.configure_enemy(0, "guardian")
	await play_card("strike", target.hex_coordinate)
	suite.check(not owner.trait_runtime.used, "Actual successful Card arms Relay but does not consume its SKILL-only bonus")
	var ally: Variant = suite.dogs[1]
	owner.hp -= 5
	ally.hp -= 5
	owner.stress = 4
	ally.stress = 4
	await execute_skill("fortifying_hymn", owner.hex_coordinate, "11e-33-tactical-relay")
	suite.check(owner.hp == owner.max_hp - 1 and ally.hp == ally.max_hp - 1 and owner.stress == 2 and ally.stress == 2 and owner.trait_runtime.trigger_count == 1, "Relay adds one to every Heal/RemoveStress of the same multi-target Action and consumes once")
	ready_next_skill(owner)
	owner.hp -= 2
	ally.hp -= 2
	await execute_skill("fortifying_hymn", owner.hex_coordinate)
	suite.check(owner.hp == owner.max_hp and ally.hp == ally.max_hp and owner.stress == 1 and ally.stress == 1 and owner.trait_runtime.trigger_count == 1, "A second same-own-turn Skill receives no repeated Relay bonus")
	force_turn(owner)
	suite.check(not owner.trait_runtime.used and not owner.action_memory.used_card_this_turn, "Own-turn refresh separately resets Relay readiness and successful Card Memory")
	owner = await equipped_trait("tactical_relay", ["inspire", "shield_bash", "calm_rally"])
	target = suite.configure_enemy(0, "guardian")
	owner.hp -= 1
	await play_card("first_aid", owner.hex_coordinate)
	await execute_skill("inspire", owner.hex_coordinate)
	suite.check(owner.statuses.has("inspired") and not owner.trait_runtime.used, "A pure status Skill preserves an armed Relay")
	ready_next_skill(owner)
	var hp: int = target.hp
	await execute_skill("shield_bash", target.hex_coordinate)
	suite.check(hp - target.hp == 5 and owner.trait_runtime.used and owner.trait_runtime.trigger_count == 1 and not owner.statuses.has("inspired"), "Inspired and Relay each contribute once to the same numeric Skill")
	owner = await equipped_trait("tactical_relay")
	target = suite.enemies[0]
	owner.hp -= 1
	await play_card("first_aid", owner.hex_coordinate)
	owner.attack_power = 0
	target.statuses.apply("guard")
	hp = target.hp
	await execute_skill("shield_bash", target.hex_coordinate)
	suite.check(target.hp == hp and owner.trait_runtime.used and owner.trait_runtime.trigger_count == 1, "Relay consumes on a legal numeric Action even if Guard reduces actual HP damage to zero")
	owner = await equipped_trait("tactical_relay")
	owner.hp -= 1
	await play_card("first_aid", owner.hex_coordinate)
	owner.statuses.apply("inspired")
	suite.battle._update_ui()
	await suite.process_frame
	await suite.press_skill_v2(owner.loadout.active_skill_ids.find("shield_bash"), "shield_bash")
	var failed_before: Dictionary = runtime()
	await suite.click_hex(suite.enemies[1].hex_coordinate)
	suite.check(runtime() == failed_before and owner.statuses.has("inspired") and not owner.trait_runtime.used, "Out-of-range actual Skill input preserves AP/CD, Inspired and armed Relay")
	suite.battle.cancel_skill_targeting()
	target = suite.dogs[1]
	target.stress = 0
	var gated := effect(Effect.Type.REMOVE_STRESS, 1)
	gated.min_starting_stress = 5
	var data := skill([gated], Skill.TargetType.FRIENDLY)
	var context := Effects.action_context(owner, "SKILL", data)
	var predicted := preview_pure(owner, [target], [[gated]], target.hex_coordinate, context, "Rejected starting-stress gate preserves armed Inspired/Relay")
	var result: Dictionary = suite.battle.effects.resolve(owner, target, [gated], target.hex_coordinate, "SKILL", context)
	suite.battle.effects.finish_action(owner, context)
	suite.check(predicted.stress_removed == 0 and result.stress_removed == 0 and owner.statuses.has("inspired") and not owner.trait_runtime.used and owner.trait_runtime.trigger_count == 0, "All numeric effects rejected by starting-stress gate consume neither Inspired nor Relay")
	for mode: String in ["cancel", "illegal", "ap_zero"]:
		owner = await equipped_trait("tactical_relay")
		suite.give_hand(strings(["strike"]))
		if mode == "ap_zero": owner.ap = 0
		await suite.click_card(0)
		if mode == "cancel": suite.battle.cancel_card_targeting()
		else: await suite.click_hex(suite.dogs[1].hex_coordinate)
		suite.check(not owner.action_memory.used_card_this_turn and not owner.trait_runtime.used and owner.trait_runtime.trigger_count == 0, "Cancelled/illegal/AP-zero Cards never arm or consume Relay: " + mode)


func empathic_heart() -> void:
	for mode: String in ["other", "owner_zero", "self", "none"]:
		var owner: Variant = await equipped_trait("empathic_heart", ["calm_rally", "fortifying_hymn", "shared_burden"])
		var ally: Variant = suite.dogs[1]
		owner.stress = 0 if mode == "owner_zero" else 4
		ally.stress = 0 if mode == "none" else 4
		if mode == "none":
			suite.check(not suite.battle.get_valid_skill_targets(suite.SkillsV2.get_skill("calm_rally")).has(ally.hex_coordinate), "Zero-stress Friendly is not a legal Calm Rally target")
			suite.battle.effects.resolve(owner, ally, [effect(Effect.Type.REMOVE_STRESS, 1)], ally.hex_coordinate, "SKILL")
			suite.check(owner.stress == 4 and not owner.trait_runtime.used, "No actual stress removal does not trigger Empathic Heart")
			continue
		await execute_skill("calm_rally", owner.hex_coordinate if mode == "self" else ally.hex_coordinate)
		var eligible: bool = mode != "self"
		suite.check(owner.stress == (0 if mode == "owner_zero" else 3) and owner.trait_runtime.used == eligible and owner.trait_runtime.trigger_count == (1 if eligible else 0), "Empathic Heart distinguishes another Friendly from self and consumes first success even at zero own stress: " + mode)
		if eligible:
			ready_next_skill(owner)
			ally.stress = 4
			var stress: int = owner.stress
			await execute_skill("calm_rally", ally.hex_coordinate)
			suite.check(owner.stress == stress and owner.trait_runtime.trigger_count == 1, "Repeated same-turn Friendly relief cannot repeat Empathic Heart")
	var owner: Variant = await equipped_trait("empathic_heart", ["fortifying_hymn", "calm_rally", "shared_burden"])
	var ally: Variant = suite.dogs[1]
	owner.stress = 4
	ally.stress = 4
	await execute_skill("fortifying_hymn", owner.hex_coordinate)
	suite.check(owner.stress == 2 and ally.stress == 3 and owner.trait_runtime.trigger_count == 1, "Multi-target Hymn self relief does not consume Trait before another Friendly's actual relief")
	force_turn(owner)
	suite.check(not owner.trait_runtime.used and owner.trait_runtime.trigger_count == 1, "Empathic Heart refreshes on owner's next turn")
	owner.stress = 4
	ally.stress = 4
	var generated := Effects.action_context(owner, "TRAIT")
	suite.battle.effects.resolve(owner, ally, [effect(Effect.Type.REMOVE_STRESS, 1)], ally.hex_coordinate, "TRAIT", generated)
	suite.check(owner.stress == 4 and ally.stress == 3 and not owner.trait_runtime.used, "Trait-generated stress relief cannot recursively trigger Empathic Heart")


func anchor_stance() -> void:
	for distance: int in [1, 2]:
		var owner: Variant = await equipped_trait("anchor_stance")
		var enemy: Variant = suite.enemies[0]
		var plan: Dictionary = suite.battle.effects.forced_move_plan(enemy, owner, distance)
		var before := runtime()
		suite.check(plan.valid and plan.distance == distance - 1 and plan.trait_reduction == 1 and runtime() == before, "Formal Anchor preview reduces a legal PUSH by one without consuming")
		var push := effect(Effect.Type.PUSH, 0, distance)
		var context := Effects.action_context(enemy, "ENEMY")
		var predicted := preview_pure(enemy, [owner], [[push]], Vector2i.ZERO, context, "Formal Anchor forced move")
		suite.battle.effects.resolve(enemy, owner, [push], Vector2i.ZERO, "ENEMY", context)
		var expected: Vector2i = Vector2i(2, 2) if distance == 1 else Vector2i(1, 2)
		suite.check(owner.hex_coordinate == expected and predicted.units[String(owner.name)].hex == expected and owner.trait_runtime.used and owner.trait_runtime.trigger_count == 1, "Actual Anchor consumes once even for reduced zero-distance legal PUSH")
		suite.check(owner.action_memory.forced_move_events_this_round == (0 if distance == 1 else 1), "Zero-distance Anchor attempt does not falsely record forced movement")
		force_turn(owner)
		suite.check(owner.trait_runtime.used, "An extra own turn within the same round cannot reset Anchor")
		place(owner, Vector2i(2, 2))
		suite.battle.effects.resolve(enemy, owner, [effect(Effect.Type.PUSH, 0, 1)], Vector2i.ZERO, "ENEMY")
		suite.check(owner.hex_coordinate == Vector2i(1, 2) and owner.trait_runtime.trigger_count == 1, "Anchor does not reduce a second same-round forced movement")
		suite.battle.start_new_round()
		suite.check(not owner.trait_runtime.used and owner.action_memory.forced_move_events_this_round == 0, "Actual round start refreshes Anchor and round-scoped forced Memory")
	for mode: String in ["rooted", "wall", "occupied"]:
		var owner: Variant = await equipped_trait("anchor_stance")
		var enemy: Variant = suite.enemies[0]
		if mode == "rooted": owner.statuses.apply("rooted")
		elif mode == "wall": suite.set_wall(Vector2i(1, 2))
		else: place(suite.dogs[1], Vector2i(1, 2))
		suite.battle.effects.resolve(enemy, owner, [effect(Effect.Type.PUSH, 0, 2)], Vector2i.ZERO, "ENEMY")
		suite.check(owner.hex_coordinate == Vector2i(2, 2) and not owner.trait_runtime.used and owner.trait_runtime.trigger_count == 0, "Illegal forced attempt preserves Anchor: " + mode)
	for distance: int in [1, 2]:
		var owner: Variant = await equipped_trait("anchor_stance")
		owner.statuses.apply("braced")
		var enemy: Variant = suite.enemies[0]
		var push := effect(Effect.Type.PUSH, 0, distance)
		var predicted := preview_pure(enemy, [owner], [[push]], Vector2i.ZERO, Effects.action_context(enemy, "ENEMY"), "Braced then formal Anchor priority")
		suite.battle.effects.resolve(enemy, owner, [push], Vector2i.ZERO, "ENEMY")
		suite.check(owner.hex_coordinate == Vector2i(2, 2) and not owner.statuses.has("braced") and owner.trait_runtime.used == (distance == 2) and predicted.units[String(owner.name)].hex == owner.hex_coordinate, "Braced takes priority; Anchor consumes only if remaining distance can be reduced")
	var owner: Variant = await equipped_trait("anchor_stance")
	var enemy: Variant = suite.configure_enemy(0, "chain_warden")
	place(enemy, Vector2i(5, 2))
	suite.battle.refresh_enemy_intents()
	var locked: RefCounted = enemy.intent.snapshot()
	suite.check(locked.ability != null and locked.ability.ability_id == "hook" and int(locked.preview_effect.get("forced_move_distance", -1)) == 1, "Actual Chain Warden locks its Hook with public formal Anchor reduction")
	var preview: Dictionary = suite.battle.effects.forced_move_plan(enemy, owner, 2, true)
	suite.check(preview.valid and preview.destination == Vector2i(3, 2), "Anchor's public Hook preview predicts one-hex pull")
	suite.battle.enemy_actions.execute(enemy, locked)
	suite.check(owner.hex_coordinate == Vector2i(3, 2) and owner.trait_runtime.used and owner.trait_runtime.trigger_count == 1, "Actual locked enemy Hook uses and consumes the formal Anchor reduction")


func second_wind() -> void:
	var owner: Variant = await equipped_trait("second_wind")
	suite.check(owner.max_hp == 12, "Second Wind boundary fixture uses actual NORMAL dog HP12")
	owner.hp = 4
	force_turn(owner)
	suite.check(owner.hp == 4 and not owner.trait_runtime.used, "Second Wind rejects HP above 25 percent")
	owner.hp = 3
	force_turn(owner)
	suite.check(owner.hp == 6 and owner.trait_runtime.used and owner.trait_runtime.trigger_count == 1, "Own-turn start at exactly 25 percent restores three HP once")
	owner.hp = 2
	force_turn(owner)
	suite.check(owner.hp == 2 and owner.trait_runtime.trigger_count == 1, "Later own-turn start cannot repeat a PER_BATTLE Trait")
	suite.battle.start_new_round()
	suite.check(owner.trait_runtime.used and owner.trait_runtime.trigger_count == 1, "Round refresh preserves Second Wind's battle-scoped consumption")
	force_turn(owner)
	suite.check(owner.hp == 2, "New round does not allow another Second Wind heal")
	var coordinate: Vector2i = owner.hex_coordinate
	owner.take_damage(999)
	suite.check(not owner.is_alive() and owner.hp == 0 and not suite.battle.grid.is_occupied(coordinate) and not Traits11E.ready(owner), "Death releases occupancy and disables healing Trait readiness")
	force_turn(owner)
	suite.check(owner.hp == 0 and owner.trait_runtime.trigger_count == 1 and suite.battle.current_acting_unit != owner, "Dead owner cannot re-enter initiative or trigger Second Wind")


func restart_runtime() -> void:
	await suite.open_encounter(suite.Encounters.ENCOUNTERS[0], 2)
	suite.battle.enemy_turn_delay = 60.0
	var owner: Variant = suite.dogs[0]
	var configuration: Resource = suite.trait_loadout_11bc("second_wind", strings(["shield_bash", "arcane_bolt", "fortifying_hymn"]))
	suite.check(owner.try_set_loadout(configuration), "Encounter fixture equips formal Second Wind")
	owner.hp = 1
	force_turn(owner)
	suite.check(owner.hp == 4 and owner.trait_runtime.used, "Encounter fixture consumes battle Trait before restart")
	var previous: Variant = suite.battle
	suite.check(previous.apply_builds({"DOG_A": configuration}, {}), "Actual Build apply requests a battle restart with Trait data")
	await suite.await_rebuilt_battle(previous)
	suite.battle.enemy_turn_delay = 60.0
	owner = suite.dogs[0]
	suite.check(owner.get_trait().trait_id == "second_wind" and not owner.trait_runtime.used and owner.trait_runtime.trigger_count == 0 and not owner.action_memory.used_card_this_turn and not owner.action_memory.used_active_skill_this_turn and owner.action_memory.forced_move_events_this_round == 0, "Battle rebuild creates fresh Trait Runtime and Action Memory rather than leaking previous consumption")
	owner.hp = 1
	force_turn(owner)
	suite.check(owner.hp == 4 and owner.trait_runtime.trigger_count == 1, "Restarted battle can legitimately trigger its fresh PER_BATTLE Trait once")

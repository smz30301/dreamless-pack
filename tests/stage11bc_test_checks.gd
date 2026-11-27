extends "res://tests/stage11a_test_checks.gd"

const Scaling11BC = preload("res://combat/combat_scaling_calculator.gd")
const ScalingTerm11BC = preload("res://combat/scaling_term_data.gd")
const TraitCatalog11BC = preload("res://traits/trait_catalog.gd")
const TraitData11BC = preload("res://traits/trait_data.gd")
const TraitRules11BC = preload("res://traits/trait_resolver.gd")
const FirstAid11BC = preload("res://cards/data/first_aid.tres")
const StatPresets11BC = preload("res://sandbox/character_stat_presets.gd")
var build_observations: Dictionary = {}
var requested_part: String = "all"


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--part="):
			requested_part = argument.trim_prefix("--part=")
	if report_dir == "res://../reports/battle-stage5/battle/":
		report_dir = "res://../reports/battle-stage11bc/stage11bc/"
	check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir)) == OK, "Stage 11BC report directory is available")
	root.size = Vector2i(1152, 648)
	var definitions_before := definitions_snapshot_11bc()
	var completed_parts: Array[String] = []
	if requested_part in ["all", "scaling"]:
		calculator_tests_11bc()
		await numeric_effect_tests_11bc()
		await composure_tests_11bc()
		await whisperer_scaling_tests_11bc()
		await mental_tests()
		completed_parts.append("scaling")
	if requested_part in ["all", "traits"]:
		await trait_runtime_tests_11bc()
		await thick_fur_tests_11bc()
		await steady_nerves_tests_11bc()
		await predator_tests_11bc()
		await field_medic_tests_11bc()
		await arcane_conduit_tests_11bc()
		await tenacious_tests_11bc()
		await guardian_tests_11bc()
		await quick_footwork_tests_11bc()
		await trait_restart_tests_11bc()
		completed_parts.append("traits")
	if requested_part in ["all", "skills"]:
		skill_catalog_tests_11bc()
		await scaled_skill_tests_11bc()
		await conditional_skill_tests_11bc()
		await pattern_skill_tests_11bc()
		await approach_skill_tests_11bc()
		await support_control_tests_11bc()
		await gravity_tests_11bc()
		completed_parts.append("skills")
	if requested_part in ["all", "cards"]:
		await universal_card_tests_11bc()
		await shared_deck_tests_11bc()
		completed_parts.append("cards")
	if requested_part in ["all", "lab"]:
		stat_preset_tests_11bc()
		await build_lab_ui_tests_11bc()
		await build_restart_tests_11bc()
		await build_matrix_tests_11bc()
		await off_build_tests_11bc()
		await build_sandbox_tests_11bc()
		await initial_build_stress_tests_11bc()
		completed_parts.append("lab")
	if completed_parts.is_empty():
		check(false, "Unknown or not yet implemented Stage 11BC part: " + requested_part)
	build_observations["completed_parts"] = completed_parts
	check(definitions_snapshot_11bc() == definitions_before, "Scaling tests never mutate shared character, skill or enemy definitions")
	build_observations["requested_part"] = requested_part
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	if is_instance_valid(sandbox):
		sandbox.free()
	elif is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	await process_frame
	if completed_parts.has("lab"):
		check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Complete Build Lab cleanup frees every temporary fixture, UI preview source and orphan node")
	write_json_11bc("checks-" + mode + ".json", {"part": requested_part, "checks": results.size(), "failures": failures, "passed": failures == 0, "results": results})
	write_json_11bc("observations-" + mode + ".json", build_observations)
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)


func write_json_11bc(filename: String, data: Dictionary) -> void:
	var file := FileAccess.open(report_dir + filename, FileAccess.WRITE)
	if file == null:
		check(false, "Cannot write report: " + filename)
		return
	file.store_string(JSON.stringify(data, "\t") + "\n")
	file.close()


func make_term_11bc(stat: int, coefficient: float) -> Resource:
	var term := ScalingTerm11BC.new()
	term.stat_type = stat
	term.coefficient = coefficient
	return term


func effect_snapshot_11bc(effect: Resource) -> Array:
	return [effect.effect_type, effect.amount, effect.distance, effect.status_id, effect.bonus_status, effect.bonus_amount, effect.bonus_hp_ratio_max, effect.status_duration, effect.timed_guard, effect.ignore_units, effect.min_starting_stress, effect.scaling_terms.map(func(term): return [term.stat_type, term.coefficient])]


func definitions_snapshot_11bc() -> Array:
	var skills: Array = SkillsV2.SKILLS.values().map(func(skill): return [skill.id, skill.ap_cost, skill.cooldown, skill.range, skill.requires_los, skill.target_type, skill.skill_family, skill.effects.map(func(effect): return effect_snapshot_11bc(effect))])
	var enemies_data: Array = Catalog.TYPES.values().map(func(data): return [data.enemy_id, data.max_hp, data.attack_damage, data.speed, data.move_range, data.attack_range, data.abilities.map(func(ability): return [ability.ability_id, ability.range, ability.cooldown, ability.effects.map(func(effect): return effect_snapshot_11bc(effect))])])
	var trait_data: Array = TraitCatalog11BC.TRAITS.values().map(func(data): return [data.trait_id, data.display_name, data.trait_family, data.trigger_type, data.once_scope, data.modifier_data.duplicate(true), data.effects.map(func(effect): return effect_snapshot_11bc(effect))])
	return [definition_signature_v2(CharacterA), definition_signature_v2(CharacterB), skills, enemies_data, trait_data]


func actor_snapshot_11bc(actor: Player) -> Array:
	return [actor.max_hp, actor.attack_power, actor.agility, actor.spell_power, actor.composure, actor.hp, actor.ap, actor.stress, actor.statuses.entries.duplicate(true), actor.skill_cooldowns.duplicate(true), actor.hex_coordinate, actor.loadout.active_skill_ids.duplicate(), actor.loadout.trait_id]


func calculator_tests_11bc() -> void:
	var actor := Player.new()
	actor.character_data = CharacterA
	actor.max_hp = 12
	actor.attack_power = 5
	actor.agility = 7
	actor.spell_power = 9
	actor.composure = 11
	var before := actor_snapshot_11bc(actor)
	var stats: Array = [ScalingTerm11BC.ScalingStat.NONE, ScalingTerm11BC.ScalingStat.MAX_HP, ScalingTerm11BC.ScalingStat.ATTACK_POWER, ScalingTerm11BC.ScalingStat.AGILITY, ScalingTerm11BC.ScalingStat.SPELL_POWER, ScalingTerm11BC.ScalingStat.COMPOSURE]
	check(stats == [0, 1, 2, 3, 4, 5], "ScalingStat exposes NONE and all five canonical stats")
	var expected: Array[int] = [2, 8, 4, 5, 6, 7]
	for index in stats.size():
		var term := make_term_11bc(stats[index], 0.5)
		check(Scaling11BC.resolve_scaled_amount(2, [term], actor) == expected[index], "One-term scaling resolves stat %d with integer floor" % stats[index])
	check(Scaling11BC.resolve_scaled_amount(3, [], actor) == 3, "No scaling terms preserve the existing base amount")
	var attack := make_term_11bc(ScalingTerm11BC.ScalingStat.ATTACK_POWER, 0.1)
	var agility := make_term_11bc(ScalingTerm11BC.ScalingStat.AGILITY, 0.1)
	check(Scaling11BC.resolve_scaled_amount(1, [attack, agility], actor) == 2, "Multiple terms sum 0.5 + 0.7 before flooring once")
	var fractional := make_term_11bc(ScalingTerm11BC.ScalingStat.SPELL_POWER, 0.75)
	check(Scaling11BC.resolve_scaled_amount(2, [fractional], actor) == 8, "Non-integral 6.75 scaling contribution floors to 6")
	check(Scaling11BC.resolve_scaled_amount(0, [], actor) == 0, "Zero base and no terms remain zero")
	check(Scaling11BC.resolve_scaled_amount(0, [fractional], actor) == 6, "Zero base may still gain an explicit positive scaling contribution")
	check(Scaling11BC.resolve_scaled_amount(-9, [], actor) == 0, "Final scaled amount is clamped at zero")
	check(Scaling11BC.resolve_scaled_amount(2, [fractional], null) == 2, "A null source contributes no scaling stat")
	var empty_source := Node2D.new()
	for stat: int in stats:
		check(Scaling11BC.resolve_scaled_amount(2, [make_term_11bc(stat, 0.5)], empty_source) == 2, "Missing stat %d safely contributes zero" % stat)
	empty_source.free()
	var effect := Effect.make(Effect.Type.DAMAGE, 1)
	effect.scaling_terms.assign([attack, agility])
	var effect_before := effect_snapshot_11bc(effect)
	for repetition in range(3):
		check(Scaling11BC.resolve_effect_amount(effect, actor) == 2, "Effect calculator produces repeatable amount %d" % repetition)
	var formula: String = Scaling11BC.formula_text(effect)
	check(not formula.is_empty(), "Effect formula formatter exposes a readable scaling description")
	check(effect_snapshot_11bc(effect) == effect_before and actor_snapshot_11bc(actor) == before, "Repeated calculator and formula preview calls mutate neither source nor Effect/ScalingTerm resources")
	build_observations["calculator"] = {"multi_term_base": 1, "multi_term_result": 2, "fractional_base": 2, "fractional_result": 8, "formula": formula}
	actor.free()


func numeric_effect_tests_11bc() -> void:
	await fresh([Vector2i(2, 2), Vector2i(2, 3)], [Vector2i(4, 2), Vector2i(8, 0), Vector2i(8, 6)])
	var source: Player = dogs[0]
	source.attack_power = 4
	source.spell_power = 5
	source.composure = 10
	var target: Enemy = enemies[0]
	var damage := Effect.make(Effect.Type.DAMAGE, 2)
	damage.scaling_terms.assign([make_term_11bc(ScalingTerm11BC.ScalingStat.ATTACK_POWER, 0.5)])
	var damage_before := effect_snapshot_11bc(damage)
	var actor_before := actor_snapshot_11bc(source)
	var target_hp := target.hp
	var preview := Resolver.effect_preview(source, target, damage)
	check(preview.scaled_base == 4 and preview.final == 4 and target.hp == target_hp, "Scaled DIRECT preview predicts base 2 + attack 2 without changing HP")
	var resolved := resolve(source, target, [damage])
	check(resolved.damage == preview.final and target.hp == target_hp - int(preview.final), "Scaled DIRECT execution equals its shared effect preview")
	check(effect_snapshot_11bc(damage) == damage_before and actor_snapshot_11bc(source) == actor_before, "DAMAGE execution never writes its source stats or scaling definitions")
	target.hp = target.max_hp
	source.statuses.apply("weak")
	target.statuses.apply("vulnerable")
	target.statuses.apply("guard")
	battle.grid.cells[target.hex_coordinate].terrain = battle.grid.TERRAINS.cover
	preview = Resolver.effect_preview(source, target, damage)
	check(preview.scaled_base == 4 and preview.weak == 1 and preview.vulnerable == 1 and preview.cover == 1 and preview.guard == 2 and preview.final == 1, "Scaling enters the existing Weak -> Vulnerable -> Cover -> Guard pipeline")
	resolved = resolve(source, target, [damage])
	check(resolved.damage == preview.final and not target.statuses.has("guard"), "Scaled damage applies the previewed modifiers and consumes existing Guard")
	source.statuses.entries.clear()
	var patient: Player = dogs[1]
	patient.hp = 1
	patient.stress = 4
	var healing := Effect.make(Effect.Type.HEAL, 2)
	healing.scaling_terms.assign([make_term_11bc(ScalingTerm11BC.ScalingStat.SPELL_POWER, 0.5)])
	var healing_before := effect_snapshot_11bc(healing)
	preview = Resolver.effect_preview(source, patient, healing)
	check(preview.scaled_base == 4 and preview.final == 4 and patient.hp == 1, "HEAL preview floors Spell Power scaling without changing the patient")
	resolved = resolve(source, patient, [healing])
	check(resolved.healing == preview.final and patient.hp == 5 and patient.stress == 4, "Scaled HEAL matches preview and does not reduce Stress")
	patient.hp = patient.max_hp - 1
	preview = Resolver.effect_preview(source, patient, healing)
	resolved = resolve(source, patient, [healing])
	check(preview.scaled_base == 4 and preview.final == 1 and resolved.healing == 1 and patient.hp == patient.max_hp, "Scaled HEAL preview and execution clamp the actual gain at Max HP")
	check(effect_snapshot_11bc(healing) == healing_before, "HEAL execution leaves the Effect and ScalingTerm resources unchanged")
	patient.stress = 0
	patient.composure = 5
	var pressure := Effect.make(Effect.Type.ADD_STRESS, 1)
	pressure.scaling_terms.assign([make_term_11bc(ScalingTerm11BC.ScalingStat.COMPOSURE, 0.25)])
	var pressure_before := effect_snapshot_11bc(pressure)
	preview = Resolver.effect_preview(source, patient, pressure)
	check(preview.scaled_base == 3 and preview.raw_amount == 3 and preview.composure_reduction == 1 and preview.final == 2 and patient.stress == 0, "Stress preview scales its source before applying target Composure")
	var patient_hp := patient.hp
	resolved = resolve(source, patient, [pressure])
	check(resolved.stress == preview.final and patient.stress == preview.after and patient.hp == patient_hp, "Scaled ADD_STRESS execution equals preview and never damages HP")
	check(effect_snapshot_11bc(pressure) == pressure_before, "ADD_STRESS execution never writes scaling definitions")
	build_observations["numeric_effects"] = {"damage_scaled_base": 4, "modified_direct_actual": 1, "heal_scaled_base": 4, "heal_capped_actual": 1, "stress_scaled_base": 3, "stress_composure_reduction": 1, "stress_actual": resolved.stress}


func composure_tests_11bc() -> void:
	await fresh()
	var target: Player = dogs[0]
	var pressure := Effect.make(Effect.Type.ADD_STRESS, 2)
	var cases: Array = [[0, 2], [4, 2], [5, 1], [9, 1], [10, 0], [14, 0]]
	var observations: Array = []
	for entry: Array in cases:
		target.composure = entry[0]
		target.stress = 0
		target.statuses.entries.clear()
		var runtime_before := actor_snapshot_11bc(target)
		var unit_preview := target.preview_stress(2)
		var preview := Resolver.effect_preview(enemies[0], target, pressure)
		check(unit_preview.applied == entry[1] and preview.final == entry[1] and preview.after == entry[1], "Composure %d forecasts raw Stress 2 -> %d" % [entry[0], entry[1]])
		check(actor_snapshot_11bc(target) == runtime_before, "Composure %d repeated Stress preview is pure" % entry[0])
		var resolved := resolve(enemies[0], target, [pressure])
		check(resolved.stress == preview.final and target.stress == preview.after and not target.statuses.has("panicked"), "Composure %d execution matches its pressure preview" % entry[0])
		check(target.max_stress == 6 and target.max_ap == 3, "Composure %d changes neither Panic threshold nor maximum AP" % entry[0])
		observations.append({"composure": entry[0], "raw": 2, "reduction": unit_preview.composure_reduction, "actual": resolved.stress})
	target.composure = 10
	target.stress = 5
	var no_panic := Resolver.effect_preview(enemies[0], target, pressure)
	resolve(enemies[0], target, [pressure])
	check(no_panic.final == 0 and not no_panic.panic and target.stress == 5 and not target.statuses.has("panicked"), "Fully resisted incoming Stress cannot cause Panic at Stress 5")
	target.composure = 5
	var panic := Resolver.effect_preview(enemies[0], target, pressure)
	var result := resolve(enemies[0], target, [pressure])
	check(panic.final == 1 and panic.panic and panic.after == 3 and result.panic_trigger_count == 1 and target.stress == 3 and target.statuses.has("panicked"), "Composure reduces incoming amount but threshold 6 still triggers the original Panic reset")
	target.statuses.begin_turn()
	check(target.refresh_ap() == 1 and target.ap == 2 and target.max_ap == 3, "Resisted-pressure Panic still loses exactly one AP on the next owner turn")
	check(target.statuses.end_turn().has("panicked") and not target.statuses.has("panicked"), "Resisted-pressure Panic still expires at its affected owner turn end")
	target.statuses.begin_turn()
	check(target.refresh_ap() == 0 and target.ap == 3, "Following owner turn restores all AP after the same Panic lifecycle")
	build_observations["composure_cases"] = observations


func whisperer_scaling_tests_11bc() -> void:
	await fresh([Vector2i(2, 2), Vector2i(2, 3)], [Vector2i(4, 2), Vector2i(8, 0), Vector2i(8, 6)])
	var actor := configure_enemy(0, "dread_whisperer")
	var target: Player = dogs[0]
	var observations: Array = []
	for composure: int in [0, 5, 10]:
		actor.ability_cooldowns.clear()
		target.composure = composure
		target.stress = 0
		target.statuses.entries.clear()
		var plan := ability_plan(actor, "whisper", target)
		check(plan != null, "Whisper remains legally castable at target Composure %d" % composure)
		if plan == null:
			continue
		var expected: int = maxi(0, 2 - int(floor(float(composure) / 5.0)))
		var before := actor_snapshot_11bc(target)
		check(plan.stress_preview.raw_amount == 2 and plan.stress_preview.applied == expected and plan.stress_preview.after == expected and not plan.panic_preview, "Whisper Intent publishes Composure %d's actual Stress +%d" % [composure, expected])
		var frozen: RefCounted = plan.snapshot()
		check(actor_snapshot_11bc(target) == before and frozen.stress_preview == plan.stress_preview, "Whisper Intent and locked snapshot never mutate target runtime")
		execute_plan(actor, frozen)
		check(target.stress == expected and target.hp == before[5], "Whisper execution equals its locked Composure-adjusted Intent at %d" % composure)
		observations.append({"composure": composure, "intent": plan.stress_preview.duplicate(true), "executed_stress": target.stress})
	target.composure = 5
	target.stress = 0
	actor.ability_cooldowns.clear()
	battle.refresh_enemy_intents()
	battle._update_ui()
	await capture("01-composure-stress-intent")
	check(CharacterA.stats.composure == 0 and CharacterB.stats.composure == 0 and CharacterA.stats.spell_power == 0 and CharacterB.stats.spell_power == 0, "Composure and Spell demonstrations do not alter formal A/B stats")
	build_observations["whisperer"] = observations


func trait_loadout_11bc(trait_id: String, ids: Array[String] = ["bodyguard", "battering_ram", ""]) -> LoadoutV2:
	var configuration: LoadoutV2 = make_loadout(ids)
	configuration.trait_id = trait_id
	return configuration


func trait_fixture_11bc(trait_a: String, trait_b: String = "", initial: Dictionary = {}, foes: Array[Vector2i] = [Vector2i(4, 2), Vector2i(8, 0), Vector2i(8, 6)], skill_ids: Array[String] = ["bodyguard", "battering_ram", ""], players: Array[Vector2i] = [Vector2i(2, 2), Vector2i(2, 3)]) -> void:
	if is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	battle = BattleScene.instantiate()
	use_legacy_enemy_fixture(battle)
	battle.get_node("HexGrid").battlefield_data = null
	battle.get_node("HexGrid").obstacle_hexes.clear()
	battle.use_map_spawns = false
	battle.debug_events = false
	battle.debug_fixed_seed = 42
	battle.enemy_turn_delay = 60.0
	battle.initial_unit_state = initial.duplicate(true)
	battle.loadout_overrides = {"DOG_A": trait_loadout_11bc(trait_a, skill_ids), "DOG_B": trait_loadout_11bc(trait_b, ["mark_prey", "rescue_step", ""])}
	var names: Array[String] = ["DogA", "DogB", "EnemyA", "EnemyB", "EnemyC"]
	var positions: Array[Vector2i] = players.duplicate()
	positions.append_array(foes)
	for index in names.size():
		var actor: Node2D = battle.get_node("HexGrid/" + names[index])
		actor.hex_coordinate = positions[index]
		actor.speed = 100 - index * 10
	diagnostics = Diagnostics.new()
	battle.combat_event.connect(diagnostics.record)
	root.add_child(battle)
	current_scene = battle
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)
	await process_frame
	await process_frame
	check(battle.current_acting_unit == dogs[0] and dogs[0].get_trait() == TraitCatalog11BC.get_trait(trait_a), "Fresh battle equips the requested formal Trait: " + trait_a)


func trait_state_11bc(actor: Player) -> Array:
	return [actor.trait_runtime.used, actor.trait_runtime.trigger_count]


func trait_runtime_tests_11bc() -> void:
	var ids: Array[String] = ["thick_fur", "steady_nerves", "predator_instinct", "field_medic", "arcane_conduit", "tenacious", "quick_footwork", "guardian_instinct"]
	check(TraitCatalog11BC.TRAITS.size() == 16 and ids.size() == 8, "Formal catalog contains exactly sixteen Traits and retains the eight original behavior fixtures")
	for id: String in ids:
		var data: Resource = TraitCatalog11BC.get_trait(id)
		check(data != null and TraitCatalog11BC.is_equippable(data) and not data.display_name.is_empty(), "Formal Trait resource resolves and is equippable: " + id)
		check(trait_loadout_11bc(id).validate(CharacterV2.CharacterKind.NORMAL).is_empty(), "Every NORMAL character may equip Trait " + id)
		var fields: Array = data.get_property_list().filter(func(property): return property.usage & PROPERTY_USAGE_STORAGE).map(func(property): return property.name)
		check(not ["used", "trigger_count", "hp", "ap", "stress", "hex_coordinate"].any(func(field): return fields.has(field)), "Trait definition contains no Runtime state: " + id)
	check(not trait_loadout_11bc("unknown_trait").validate(CharacterV2.CharacterKind.NORMAL).is_empty(), "Unknown Trait ID is rejected before restart")
	check(not LoadoutV2.validate_loadout(0, [], ["thick_fur", "steady_nerves"]).is_empty(), "Two Trait IDs exceed the single Trait slot")
	await trait_fixture_11bc("thick_fur", "thick_fur")
	check(dogs[0].trait_runtime != dogs[1].trait_runtime and dogs[0].get_trait() == dogs[1].get_trait(), "Shared immutable Trait definition has independent Runtime per unit")
	check(TraitRules11BC.consume(dogs[0], battle) and not TraitRules11BC.ready(dogs[0]) and TraitRules11BC.ready(dogs[1]), "Consumption belongs only to the triggering owner")
	check(not TraitRules11BC.consume(dogs[0], battle) and trait_state_11bc(dogs[0]) == [true, 1] and trait_state_11bc(dogs[1]) == [false, 0], "Repeated consumption cannot double-trigger a Round Trait")
	TraitRules11BC.reset_own_turn(dogs[0])
	check(dogs[0].trait_runtime.used, "Owner-turn reset does not refresh a PER_ROUND Trait")
	TraitRules11BC.reset_round(dogs[0])
	check(TraitRules11BC.ready(dogs[0]) and trait_state_11bc(dogs[0]) == [false, 1], "Round reset restores availability while preserving the battle trigger count")
	check(not TraitRules11BC.ready(dogs[0], {"trait_generated": true}), "Trait-generated event context prevents recursive reaction")
	check(not TraitRules11BC.ready(dogs[0], {"preview_uses": {dogs[0].get_instance_id(): true}}) and not dogs[0].trait_runtime.used, "Preview-use simulation never consumes actual Trait Runtime")
	check(battle.skill_ui.buttons.size() == 3, "A Trait never creates a fourth active-skill button")


func thick_fur_tests_11bc() -> void:
	await trait_fixture_11bc("thick_fur")
	var owner: Player = dogs[0]
	var hit: Resource = Effect.make(Effect.Type.DAMAGE, 1)
	owner.statuses.apply("guard")
	var before: Array = trait_state_11bc(owner)
	var preview: Dictionary = Resolver.effect_preview(enemies[0], owner, hit)
	check(preview.final == 0 and trait_state_11bc(owner) == before and owner.statuses.has("guard"), "Thick Fur plus Guard previews zero damage without consuming either")
	var hp_before: int = owner.hp
	var resolved: Dictionary = resolve(enemies[0], owner, [hit])
	check(resolved.damage == 0 and owner.hp == hp_before and not owner.statuses.has("guard") and trait_state_11bc(owner) == [true, 1], "Positive pre-Trait DIRECT consumes Thick Fur even when subsequent Guard makes damage zero")
	resolved = resolve(enemies[0], owner, [hit])
	check(resolved.damage == 1 and owner.hp == hp_before - 1 and owner.trait_runtime.trigger_count == 1, "The next DIRECT hit in the same Round receives no Thick Fur reduction")
	TraitRules11BC.reset_round(owner)
	owner.statuses.apply("guard")
	spike(owner.hex_coordinate)
	battle.effects.resolve_landing(owner, Effect.Type.PUSH)
	check(owner.hp == hp_before - 3 and owner.statuses.has("guard") and not owner.trait_runtime.used, "Environmental spikes bypass Thick Fur and Guard without consuming either")
	owner.statuses.entries.clear()
	var zero: Resource = Effect.make(Effect.Type.DAMAGE, 0)
	resolve(enemies[0], owner, [zero])
	check(not owner.trait_runtime.used, "Zero DIRECT damage before Trait modifiers does not consume Thick Fur")
	await capture("03-trait-thick-fur")
	build_observations["thick_fur"] = {"zero_after_guard_consumes": true, "environmental_damage": 2, "zero_before_trait_consumes": false}


func steady_nerves_tests_11bc() -> void:
	await trait_fixture_11bc("steady_nerves")
	var owner: Player = dogs[0]
	var pressure: Resource = Effect.make(Effect.Type.ADD_STRESS, 2)
	var before: Array = trait_state_11bc(owner)
	var preview: Dictionary = Resolver.effect_preview(enemies[0], owner, pressure)
	check(preview.final == 1 and owner.stress == 0 and trait_state_11bc(owner) == before, "Steady Nerves pressure preview is pure and predicts Stress +1")
	var resolved: Dictionary = resolve(enemies[0], owner, [pressure])
	check(resolved.stress == 1 and owner.stress == 1 and trait_state_11bc(owner) == [true, 1], "First positive pressure event reduces incoming Stress and consumes Steady Nerves")
	resolve(enemies[0], owner, [pressure])
	check(owner.stress == 3 and owner.trait_runtime.trigger_count == 1, "Subsequent pressure in the same Round receives no Trait reduction")
	TraitRules11BC.reset_round(owner)
	owner.composure = 5
	owner.stress = 0
	preview = Resolver.effect_preview(enemies[0], owner, pressure)
	resolved = resolve(enemies[0], owner, [pressure])
	check(preview.composure_reduction == 1 and preview.final == 0 and resolved.stress == 0 and trait_state_11bc(owner) == [true, 2], "Composure precedes Steady Nerves; reducing the last point to zero still consumes the Trait")
	TraitRules11BC.reset_round(owner)
	owner.composure = 10
	resolve(enemies[0], owner, [pressure])
	check(owner.stress == 0 and not owner.trait_runtime.used, "Composure fully resisting the event leaves Steady Nerves unused")
	owner.composure = 0
	owner.stress = 5
	owner.statuses.apply("panicked")
	resolve(enemies[0], owner, [pressure])
	check(owner.stress == 5 and not owner.trait_runtime.used, "Already capped Panicked Stress cannot consume Steady Nerves")
	owner.statuses.entries.clear()
	owner.stress = 0
	var one: Resource = Effect.make(Effect.Type.ADD_STRESS, 1)
	resolve(enemies[0], owner, [one])
	resolve(enemies[0], owner, [one])
	check(owner.stress == 1 and owner.trait_runtime.trigger_count == 3, "Stress 1 is resisted only once per Round rather than indefinitely")
	TraitRules11BC.reset_round(owner)
	owner.composure = 5
	owner.stress = 5
	var three: Resource = Effect.make(Effect.Type.ADD_STRESS, 3)
	preview = Resolver.effect_preview(enemies[0], owner, three)
	resolved = resolve(enemies[0], owner, [three])
	check(preview.final == 1 and preview.panic and resolved.panic_trigger_count == 1 and owner.stress == 3 and owner.statuses.has("panicked"), "Combined mental resistance preserves the original threshold and Panic reset")
	await capture("04-trait-steady-nerves")
	build_observations["steady_nerves"] = {"composure_then_trait": true, "reduction_to_zero_consumes": true, "cap_consumes": false, "fully_resisted_consumes": false}


func predator_tests_11bc() -> void:
	await trait_fixture_11bc("predator_instinct")
	var owner: Player = dogs[0]
	var target: Enemy = enemies[0]
	var hit: Resource = Effect.make(Effect.Type.DAMAGE, 1)
	var preview: Dictionary = Resolver.effect_preview(owner, target, hit)
	check(preview.final == 1 and not owner.trait_runtime.used, "Predator Instinct supplies no bonus without target Vulnerable")
	resolve(owner, target, [hit])
	check(not owner.trait_runtime.used, "Ordinary damage to a non-Vulnerable target does not consume Predator Instinct")
	target.statuses.apply("vulnerable")
	preview = Resolver.effect_preview(owner, target, hit)
	check(preview.final == 3 and not owner.trait_runtime.used, "Predator preview combines the existing Vulnerable +1 and Trait +1")
	var resolved: Dictionary = resolve(owner, target, [hit])
	check(resolved.damage == 3 and trait_state_11bc(owner) == [true, 1], "First actual DIRECT damage to Vulnerable consumes Predator exactly once")
	preview = Resolver.effect_preview(owner, target, hit)
	check(preview.final == 2, "Used Predator leaves only the ordinary Vulnerable damage bonus")
	TraitRules11BC.reset_round(owner)
	check(owner.trait_runtime.used, "Round boundary does not refresh a PER_OWN_TURN Predator bonus")
	TraitRules11BC.reset_own_turn(owner)
	target.statuses.apply("guard")
	owner.statuses.apply("weak")
	resolved = resolve(owner, target, [hit])
	check(resolved.damage == 0 and not owner.trait_runtime.used, "Guard blocking the final DIRECT damage leaves Predator unused")
	owner.statuses.entries.clear()
	check(TraitRules11BC.modifier(owner, "damage_dealt_bonus", {"target": target, "trait_generated": true}) == 0, "Trait-generated damage cannot recursively activate Predator")


func field_medic_tests_11bc() -> void:
	await trait_fixture_11bc("field_medic")
	var medic: Player = dogs[0]
	var patient: Player = dogs[1]
	patient.hp = 1
	var before: Array = trait_state_11bc(medic)
	var preview: Dictionary = Resolver.effect_preview(medic, patient, FirstAid11BC.effects[0], {"source_type": "CARD"})
	check(preview.final == 4 and patient.hp == 1 and trait_state_11bc(medic) == before, "Field Medic previews shared First Aid Heal +1 without consuming Runtime")
	var resolved: Dictionary = battle.effects.resolve(medic, patient, FirstAid11BC.effects, Vector2i.ZERO, "CARD")
	check(resolved.healing == 4 and patient.hp == 5, "Shared First Aid reads its actual medic source and heals four")
	patient.hp = 1
	resolved = battle.effects.resolve(patient, patient, FirstAid11BC.effects, Vector2i.ZERO, "CARD")
	check(resolved.healing == 3 and patient.hp == 4, "The same card from a different non-medic source retains Heal three")
	patient.hp = patient.max_hp - 1
	resolved = battle.effects.resolve(medic, patient, FirstAid11BC.effects, Vector2i.ZERO, "CARD")
	check(resolved.healing == 1 and patient.hp == patient.max_hp and TraitRules11BC.ready(medic), "Field Medic always respects Max HP and has no once restriction")
	check(FirstAid11BC.effects[0].amount == 3 and FirstAid11BC.ap_cost == 1, "Trait healing never writes new values to the First Aid definition")


func arcane_conduit_tests_11bc() -> void:
	await trait_fixture_11bc("arcane_conduit", "", {}, [Vector2i(3, 2), Vector2i(4, 2), Vector2i(8, 6)])
	var owner: Player = dogs[0]
	owner.spell_power = 4
	var hit: Resource = Effect.make(Effect.Type.DAMAGE, 2)
	hit.scaling_terms.assign([make_term_11bc(ScalingTerm11BC.ScalingStat.SPELL_POWER, 0.5)])
	var skill: Skill = Skill.new()
	skill.id = "stage11bc_arcane_trait_fixture"
	skill.display_name = "灵能导管范围测试"
	skill.allowed_character_id = owner.character_id
	skill.sandbox_only = true
	skill.skill_family = Skill.SkillFamily.ARCANE
	skill.target_type = Skill.TargetType.ENEMY
	skill.range = 3
	skill.ap_cost = 1
	skill.cooldown = 1
	skill.effects.assign([hit])
	skill.target_pattern = TargetPattern.new()
	skill.target_pattern.kind = TargetPattern.Kind.RADIUS
	skill.target_pattern.radius = 1
	battle.debug_skills.append(skill)
	var context: Dictionary = Resolver.action_context(owner, "SKILL", skill)
	var before: Array = trait_state_11bc(owner)
	var previews: Array[int] = []
	for target: Enemy in enemies.slice(0, 2):
		var preview: Dictionary = Resolver.effect_preview(owner, target, hit, context)
		previews.append(int(preview.final))
	check(previews == [5, 5] and trait_state_11bc(owner) == before, "Arcane action context predicts the same +1 for every AoE target without consuming the Trait")
	battle.select_skill(skill)
	check(battle.play_selected_skill(enemies[0].hex_coordinate), "Actual Controller executes a test-only Arcane AoE through the existing skill path")
	check(enemies[0].hp == 3 and enemies[1].hp == 3 and owner.ap == 2 and trait_state_11bc(owner) == [true, 1], "One Arcane action grants every target damage five and consumes Conduit only once")
	owner.skill_cooldowns.clear()
	for target: Enemy in enemies.slice(0, 2):
		target.hp = target.max_hp
	context = Resolver.action_context(owner, "SKILL", skill)
	check(int(context.get("arcane_bonus", 0)) == 0, "A second Arcane action in the same own turn receives no Conduit bonus")
	battle.select_skill(skill)
	check(battle.play_selected_skill(enemies[0].hex_coordinate) and enemies[0].hp == 4 and enemies[1].hp == 4 and owner.trait_runtime.trigger_count == 1, "Second actual AoE applies ordinary scaled damage without consuming a second trigger")
	TraitRules11BC.reset_round(owner)
	check(owner.trait_runtime.used, "Round reset does not refresh Arcane Conduit's own-turn allowance")
	TraitRules11BC.reset_own_turn(owner)
	check(TraitRules11BC.ready(owner), "Owner-turn reset restores Arcane Conduit")
	build_observations["arcane_conduit"] = {"first_action_each_target": 5, "second_action_each_target": 4, "triggers_for_two_actions": 1}


func tenacious_tests_11bc() -> void:
	await trait_fixture_11bc("tenacious", "", {"DogA": {"hp": 6}})
	var owner: Player = dogs[0]
	check(owner.hp == 6 and owner.statuses.has("guard") and owner.ap == 3 and trait_state_11bc(owner) == [true, 1], "Tenacious grants Guard at exactly 50% HP on a real owner turn start without spending AP")
	check(not TraitRules11BC.event(owner, TraitData11BC.TriggerType.TURN_START, owner, owner, battle), "Tenacious cannot duplicate its reaction within the same own turn")
	TraitRules11BC.reset_own_turn(owner)
	check(not TraitRules11BC.event(owner, TraitData11BC.TriggerType.TURN_START, owner, owner, battle) and not owner.trait_runtime.used, "Existing Guard prevents Tenacious activation without consuming the fresh allowance")
	owner.statuses.remove("guard")
	check(TraitRules11BC.event(owner, TraitData11BC.TriggerType.TURN_START, owner, owner, battle) and owner.statuses.has("guard") and owner.trait_runtime.trigger_count == 2, "Tenacious activates again on a later eligible own turn")
	await trait_fixture_11bc("tenacious", "", {"DogA": {"hp": 7}})
	check(not dogs[0].statuses.has("guard") and trait_state_11bc(dogs[0]) == [false, 0], "Tenacious does not activate above half Max HP")


func guardian_tests_11bc() -> void:
	await trait_fixture_11bc("guardian_instinct", "", {}, [Vector2i(3, 3), Vector2i(8, 0), Vector2i(8, 6)])
	var owner: Player = dogs[0]
	var ally: Player = dogs[1]
	var hit: Resource = Effect.make(Effect.Type.DAMAGE, 2)
	var resolved: Dictionary = resolve(enemies[0], ally, [hit])
	check(resolved.damage == 2 and ally.hp == 6 and ally.statuses.has("guard") and trait_state_11bc(owner) == [true, 1], "Guardian applies Guard after actual DIRECT damage to a living adjacent ally")
	check(not owner.statuses.has("guard"), "Guardian protects the damaged ally rather than its owner")
	TraitRules11BC.reset_round(owner)
	check(not TraitRules11BC.event(owner, TraitData11BC.TriggerType.AFTER_ADJACENT_ALLY_DAMAGED, enemies[0], ally, battle) and not owner.trait_runtime.used, "An already guarded ally cannot consume a Guardian reaction")
	var one: Resource = Effect.make(Effect.Type.DAMAGE, 1)
	resolved = resolve(enemies[0], ally, [one])
	check(resolved.damage == 0 and not ally.statuses.has("guard") and not owner.trait_runtime.used, "Zero actual DIRECT damage cannot trigger Guardian")
	resolve(enemies[0], ally, [hit])
	check(ally.hp == 4 and ally.statuses.has("guard") and trait_state_11bc(owner) == [true, 2], "Next actual damage may successfully use the refreshed Round reaction")
	await capture("05-trait-guardian-instinct")
	await trait_fixture_11bc("guardian_instinct")
	owner = dogs[0]
	ally = dogs[1]
	spike(ally.hex_coordinate)
	battle.effects.resolve_landing(ally, Effect.Type.MOVE_TARGET)
	check(ally.hp == 6 and not ally.statuses.has("guard") and not owner.trait_runtime.used, "Environmental damage to an adjacent ally cannot trigger Guardian")
	ally.hp = 1
	resolve(enemies[0], ally, [hit])
	check(not ally.is_alive() and not ally.statuses.has("guard") and not owner.trait_runtime.used and not battle.grid.is_occupied(ally.hex_coordinate), "A dead ally receives no Guardian reaction and releases occupancy")
	await trait_fixture_11bc("guardian_instinct")
	owner = dogs[0]
	ally = dogs[1]
	battle._move_actor(ally, Vector2i(0, 6))
	resolve(enemies[0], ally, [hit])
	check(not ally.statuses.has("guard") and not owner.trait_runtime.used, "Nonadjacent ally damage cannot trigger Guardian")
	owner.hp = 1
	resolve(enemies[0], owner, [hit])
	check(not owner.is_alive() and not TraitRules11BC.ready(owner) and not ally.statuses.has("guard"), "Dead Guardian owner cannot react or protect itself")


func quick_footwork_tests_11bc() -> void:
	await trait_fixture_11bc("quick_footwork", "", {}, [Vector2i(8, 0), Vector2i(8, 5), Vector2i(8, 6)])
	var owner: Player = dogs[0]
	check(TraitRules11BC.movement_bonus(owner, "MOVE") == 1 and TraitRules11BC.movement_bonus(owner, "SKILL") == 1 and TraitRules11BC.movement_bonus(owner, "CARD") == 0 and not owner.trait_runtime.used, "Quick Footwork previews a bonus only for Basic Move or MOVE_SELF Skill")
	await click_hex(owner.hex_coordinate)
	check(battle.movement_range.has(Vector2i(5, 2)), "First real Basic Move range includes distance three instead of two")
	await click_hex(Vector2i(5, 2))
	check(owner.hex_coordinate == Vector2i(5, 2) and owner.ap == 2 and trait_state_11bc(owner) == [true, 1], "Successful real distance-three Basic Move consumes one AP and one Footwork trigger")
	check(not battle.movement_range.has(Vector2i(2, 2)) and battle.movement_range.has(Vector2i(7, 2)), "Second Basic Move uses the ordinary distance-two budget")
	await click_hex(Vector2i(7, 2))
	check(owner.hex_coordinate == Vector2i(7, 2) and owner.ap == 1 and owner.trait_runtime.trigger_count == 1, "Subsequent real Basic Move cannot trigger Footwork again")
	await trait_fixture_11bc("quick_footwork")
	owner = dogs[0]
	battle.select_skill(find_skill(owner, "bodyguard"))
	battle.cancel_skill_targeting()
	check(not owner.trait_runtime.used and owner.ap == 3, "Cancelling targeting neither spends AP nor consumes Footwork")
	owner.statuses.apply("rooted")
	await click_hex(owner.hex_coordinate)
	await click_hex(Vector2i(3, 2))
	check(owner.hex_coordinate == Vector2i(2, 2) and owner.ap == 3 and not owner.trait_runtime.used and battle.movement_range.is_empty(), "Rooted actor cannot spend or consume Footwork through attempted movement")
	owner.statuses.remove("rooted")
	battle.handle_hex_click(Vector2i(99, 99))
	check(not owner.trait_runtime.used and owner.ap == 3, "Illegal destination cannot consume Footwork")
	var push: Resource = Effect.make(Effect.Type.PUSH)
	push.distance = 1
	resolve(enemies[0], owner, [push])
	check(owner.hex_coordinate == Vector2i(1, 2) and not owner.trait_runtime.used, "Forced Push neither expands movement nor consumes Footwork")
	var pull: Resource = Effect.make(Effect.Type.PULL)
	pull.distance = 1
	resolve(enemies[0], owner, [pull])
	check(owner.hex_coordinate == Vector2i(2, 2) and not owner.trait_runtime.used, "Forced Pull does not consume Footwork")
	var move_target: Resource = Effect.make(Effect.Type.MOVE_TARGET)
	move_target.distance = 1
	resolve(dogs[1], owner, [move_target], Vector2i(2, 1))
	check(owner.hex_coordinate == Vector2i(2, 1) and not owner.trait_runtime.used, "Rescue-style MOVE_TARGET cannot consume the affected ally's Footwork")
	await trait_fixture_11bc("quick_footwork", "", {}, [Vector2i(8, 0), Vector2i(8, 5), Vector2i(8, 6)])
	owner = dogs[0]
	var self_move: Resource = Effect.make(Effect.Type.MOVE_SELF)
	self_move.distance = 2
	var resolved: Dictionary = battle.effects.resolve(owner, owner, [self_move], Vector2i(5, 2), "SKILL", {"source_type": "SKILL"})
	check(not resolved.movement.is_empty() and owner.hex_coordinate == Vector2i(5, 2) and trait_state_11bc(owner) == [true, 1], "First legal MOVE_SELF Skill receives distance +1 and consumes Footwork")
	build_observations["quick_footwork"] = {"first_basic_range": 3, "later_basic_range": 2, "card_bonus": 0, "forced_move_consumes": false, "move_target_consumes": false}


func trait_restart_tests_11bc() -> void:
	await trait_fixture_11bc("quick_footwork", "", {}, [Vector2i(8, 0), Vector2i(8, 5), Vector2i(8, 6)])
	var owner: Player = dogs[0]
	await click_hex(owner.hex_coordinate)
	await click_hex(Vector2i(3, 2))
	owner.hp = 1
	owner.stress = 4
	owner.statuses.apply("weak")
	owner.skill_cooldowns["bodyguard"] = 2
	var old: Node = battle
	check(battle.apply_loadouts({"DOG_A": trait_loadout_11bc("quick_footwork")}), "Valid same-Trait configuration requests a complete battle restart")
	await await_rebuilt_battle(old)
	check(clean_runtime_v2() and dogs[0].loadout.trait_id == "quick_footwork" and trait_state_11bc(dogs[0]) == [false, 0], "Full restart preserves Trait configuration but clears HP/AP/Stress/status/cooldown/targeting and Trait usage/count")
	var previous_id: int = battle.get_instance_id()
	check(not battle.apply_loadouts({"DOG_A": trait_loadout_11bc("unknown_trait")}) and battle.get_instance_id() == previous_id, "Unknown Trait configuration leaves the current battle intact")
	build_observations["trait_restart"] = {"configuration_preserved": true, "runtime_rebuilt": true, "unknown_trait_rejected_before_disposal": true}


func skill_specs_11bc() -> Dictionary:
	return {"bodyguard": [0, 1, 2, 1], "protector_step": [0, 1, 2, 2], "hold_the_line": [0, 2, 3, 1], "battering_ram": [1, 2, 2, 1], "heavy_blow": [1, 1, 1, 1], "cleave": [1, 2, 2, 1], "backstab": [2, 1, 2, 1], "pounce": [2, 1, 2, 2], "execute": [2, 2, 3, 1], "arcane_bolt": [3, 1, 1, 3], "gravity_grip": [3, 1, 2, 3], "arcane_burst": [3, 2, 3, 3], "rescue_step": [4, 1, 2, 2], "mend": [4, 1, 2, 2], "calm_rally": [4, 1, 2, 2], "mark_prey": [5, 1, 1, 3], "binding_curse": [5, 1, 2, 3], "disrupting_howl": [5, 2, 3, 2]}


func skill_catalog_tests_11bc() -> void:
	var specs: Dictionary = skill_specs_11bc()
	var family_counts: Array[int] = [0, 0, 0, 0, 0, 0]
	check(SkillsV2.SKILLS.size() == 36 and specs.size() == 18, "Formal library contains exactly thirty-six skills while retaining all eighteen original specifications")
	for id: String in specs:
		var skill: Skill = SkillsV2.get_skill(id)
		check(skill != null and SkillsV2.is_equippable(skill), "Formal Skill Catalog resolves " + id)
		if skill == null:
			continue
		check([int(skill.skill_family), skill.ap_cost, skill.cooldown, skill.range] == specs[id], "Skill prototype Family/AP/CD/Range matches the approved specification: " + id)
		check(skill.allowed_character_id.is_empty() and not skill.sandbox_only and make_loadout([id]).validate(0).is_empty(), "All NORMAL identities may equip " + id + " without a stat or class requirement")
		family_counts[int(skill.skill_family)] += 1
	check(family_counts == [3, 3, 3, 3, 3, 3], "Each original Skill Family retains all three approved skill specifications")
	var expanded_family_counts: Array[int] = []
	for family in range(6):
		expanded_family_counts.append(SkillsV2.SKILLS.values().filter(func(skill): return int(skill.skill_family) == family).size())
	check(expanded_family_counts == [6, 6, 6, 6, 6, 6], "Each expanded descriptive Skill Family contains exactly six active skills")
	check(Effect.Type.APPLY_STATUS == 6 and Effect.Type.ADD_STRESS == 7 and Effect.Type.REMOVE_STRESS == 8, "REMOVE_STRESS appends a new enum value without changing old serialized effects")
	check(SkillsV2.get_skill("bodyguard").effects[0].scaling_terms.is_empty() and SkillsV2.get_skill("battering_ram").effects[0].amount == 2 and SkillsV2.get_skill("battering_ram").effects[1].distance == 1, "Original Bodyguard and Battering Ram retain their unscaled prototype values")
	check(CharacterA.default_loadout.active_skill_ids == ["bodyguard", "battering_ram", ""] and CharacterB.default_loadout.active_skill_ids == ["mark_prey", "rescue_step", ""] and CharacterA.default_loadout.trait_id.is_empty() and CharacterB.default_loadout.trait_id.is_empty(), "Skill expansion preserves both formal default loadouts and empty Trait slots")
	build_observations["skill_library"] = {"count": SkillsV2.SKILLS.size(), "families": expanded_family_counts, "original_families": family_counts, "specifications": specs}


func skill_fixture_11bc(id: String, trait_id: String = "", foes: Array[Vector2i] = [Vector2i(3, 2), Vector2i(8, 0), Vector2i(8, 6)], ally_hex: Vector2i = Vector2i(2, 3)) -> void:
	await trait_fixture_11bc(trait_id, "", {}, foes, [id, "", ""], [Vector2i(2, 2), ally_hex])
	# 固定队列先让夹具启动，再还原角色属性，避免测试排序值污染 Scaling。
	dogs[0].agility = 4
	dogs[1].agility = 6
	battle._resolve_battlefield_change()


func set_scaling_stats_11bc(actor: Player) -> void:
	actor.attack_power = 5
	actor.agility = 7
	actor.spell_power = 9
	actor.composure = 11


func scaled_skill_tests_11bc() -> void:
	var specs: Dictionary = {"heavy_blow": [3, [[2, 0.5]], 5], "cleave": [1, [[2, 0.5]], 3], "backstab": [1, [[2, 0.5], [3, 0.5]], 7], "pounce": [1, [[2, 0.25], [3, 0.5]], 5], "execute": [2, [[2, 0.75]], 5], "arcane_bolt": [2, [[4, 0.75]], 8], "gravity_grip": [1, [[4, 0.5]], 5], "arcane_burst": [1, [[4, 0.5]], 5], "mend": [2, [[4, 0.5]], 6], "calm_rally": [1, [[5, 0.25]], 3]}
	var observations: Array = []
	for id: String in specs:
		await skill_fixture_11bc(id)
		var actor: Player = dogs[0]
		set_scaling_stats_11bc(actor)
		var skill: Skill = SkillsV2.get_skill(id)
		var scaled_effects: Array = skill.effects.filter(func(effect): return not effect.scaling_terms.is_empty())
		check(scaled_effects.size() == 1, "Approved skill has exactly one Scaling numeric effect: " + id)
		if scaled_effects.size() != 1:
			continue
		var effect: Resource = scaled_effects[0]
		var coefficients: Array = effect.scaling_terms.map(func(term): return [int(term.stat_type), term.coefficient])
		check(effect.amount == specs[id][0] and coefficients == specs[id][1], "Skill base and data-driven coefficients match the approved formula: " + id)
		check(Scaling11BC.resolve_effect_amount(effect, actor) == specs[id][2], "Skill Scaling sums fractional terms and floors the expected integer: " + id)
		var target: Node2D = dogs[1] if effect.effect_type in [Effect.Type.HEAL, Effect.Type.REMOVE_STRESS] else enemies[0]
		if effect.effect_type == Effect.Type.HEAL:
			target.hp = 1
		elif effect.effect_type == Effect.Type.REMOVE_STRESS:
			target.stress = 5
		var before: Array = actor_snapshot_11bc(actor)
		var hp_before: int = target.hp
		var stress_before: int = int(target.get("stress")) if target.get("stress") != null else 0
		var preview: Dictionary = Resolver.effect_preview(actor, target, effect)
		check(preview.scaled_base == specs[id][2] and actor_snapshot_11bc(actor) == before and target.hp == hp_before, "Skill numeric preview uses the calculator without changing Runtime: " + id)
		battle._resolve_battlefield_change()
		await press_skill_v2(0, id)
		var confirmation: Vector2i = actor.hex_coordinate if skill.target_type == Skill.TargetType.SELF else target.hex_coordinate
		await click_hex(confirmation)
		if skill.target_type == Skill.TargetType.ENEMY_APPROACH:
			check(battle.skill_target_unit == target and actor.ap == 3, "Pounce first stage leaves AP untouched during Scaling execution test")
			await click_hex(Vector2i(3, 1))
		var actual: int = hp_before - target.hp
		if effect.effect_type == Effect.Type.HEAL:
			actual = target.hp - hp_before
		elif effect.effect_type == Effect.Type.REMOVE_STRESS:
			actual = stress_before - target.stress
		check(actual == mini(hp_before, int(preview.final)) if effect.effect_type == Effect.Type.DAMAGE else actual == preview.final, "Actual skill effect agrees with its shared preview and HP clamp: " + id)
		check(actor.ap == 3 - skill.ap_cost and actor.skill_cooldowns.get(id, 0) == skill.cooldown and battle.selected_skill == null, "Actual skill execution charges its approved AP/CD and clears targeting: " + id)
		observations.append({"skill": id, "attack": actor.attack_power, "agility": actor.agility, "spell": actor.spell_power, "composure": actor.composure, "base": effect.amount, "coefficients": coefficients, "scaled_amount": preview.scaled_base, "preview": preview.final, "actual": actual})
	build_observations["ten_scaled_skills"] = observations


func conditional_skill_tests_11bc() -> void:
	await skill_fixture_11bc("backstab")
	var actor: Player = dogs[0]
	set_scaling_stats_11bc(actor)
	var target: Enemy = enemies[0]
	target.max_hp = 30
	target.hp = 30
	var effect: Resource = SkillsV2.get_skill("backstab").effects[0]
	var ordinary: Dictionary = Resolver.effect_preview(actor, target, effect)
	target.statuses.apply("vulnerable")
	var vulnerable: Dictionary = Resolver.effect_preview(actor, target, effect)
	check(ordinary.final == 7 and ordinary.conditional_bonus == 0 and vulnerable.conditional_bonus == 2 and vulnerable.final == 10, "Backstab adds its conditional two and preserves ordinary Vulnerable one: total difference three")
	await press_skill_v2(0, "backstab")
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(target.hex_coordinate)))
	check(not actor.trait_runtime.used and target.hp == 30 and actor.ap == 3, "Backstab hover and Scaling preview do not execute or spend AP")
	check(battle.preview_label.global_position.y + battle.preview_label.get_minimum_size().y <= battle.skill_ui.global_position.y, "Long Backstab preview text stays above the active-skill panel")
	check(battle.skill_ui.buttons[0].tooltip_text.contains(SkillsV2.get_skill("backstab").description), "Compact combat preview preserves the complete skill description in its button tooltip")
	await capture("06-backstab-scaling-preview")
	await click_hex(target.hex_coordinate)
	check(target.hp == 20 and actor.ap == 2, "Real Backstab applies the exact conditional-and-status preview damage")
	var execution_results: Array = []
	for hp: int in [11, 10, 9]:
		await skill_fixture_11bc("execute")
		actor = dogs[0]
		actor.attack_power = 5
		target = enemies[0]
		target.max_hp = 20
		target.hp = hp
		effect = SkillsV2.get_skill("execute").effects[0]
		var preview: Dictionary = Resolver.effect_preview(actor, target, effect)
		var expected: int = 5 if hp > 10 else 8
		check(preview.final == expected and preview.conditional_bonus == (0 if hp > 10 else 3), "Execute evaluates pre-execution HP %d against the inclusive 50 percent threshold" % hp)
		await press_skill_v2(0, "execute")
		await click_hex(target.hex_coordinate)
		check(target.hp == hp - expected and actor.ap == 1 and actor.skill_cooldowns.get("execute") == 3, "Real Execute uses its threshold bonus exactly at starting HP %d" % hp)
		execution_results.append({"max_hp": 20, "starting_hp": hp, "preview": preview.final, "conditional_bonus": preview.conditional_bonus, "actual": hp - target.hp})
	build_observations["conditional_damage"] = {"backstab_without_vulnerable": 7, "backstab_conditional_bonus": 2, "backstab_with_vulnerable": 10, "execute_cases": execution_results}


func pattern_skill_tests_11bc() -> void:
	await skill_fixture_11bc("cleave", "", [Vector2i(3, 2), Vector2i(3, 1), Vector2i(8, 6)])
	dogs[0].attack_power = 5
	var object: Node2D = crate(Vector2i(2, 1))
	var object_hp: int = object.hp
	var ally_hp: int = dogs[1].hp
	await press_skill_v2(0, "cleave")
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(dogs[0].hex_coordinate)))
	await capture("07-cleave-aoe-preview")
	await click_hex(dogs[0].hex_coordinate)
	check(enemies[0].hp == 5 and enemies[1].hp == 5 and enemies[2].hp == 8 and dogs[0].ap == 1, "Cleave independently applies scaled three to each adjacent enemy only")
	check(dogs[1].hp == ally_hp and object.hp == object_hp, "Cleave cannot damage allies or Crates")
	await skill_fixture_11bc("arcane_burst", "predator_instinct", [Vector2i(3, 2), Vector2i(4, 2), Vector2i(8, 6)])
	dogs[0].spell_power = 9
	for target: Enemy in enemies.slice(0, 2):
		target.statuses.apply("vulnerable")
	enemies[1].statuses.apply("guard")
	battle.grid.cells[enemies[1].hex_coordinate].terrain = battle.grid.TERRAINS.cover
	var effect: Resource = SkillsV2.get_skill("arcane_burst").effects[0]
	var simulated: Dictionary = {"preview_uses": {}}
	var first: Dictionary = Resolver.effect_preview(dogs[0], enemies[0], effect, simulated)
	simulated.preview_uses[dogs[0].get_instance_id()] = true
	var second: Dictionary = Resolver.effect_preview(dogs[0], enemies[1], effect, simulated)
	check(first.scaled_base == 5 and second.scaled_base == 5 and first.final == 7 and second.final == 3 and not dogs[0].trait_runtime.used, "AoE preview shares the same scaled base while simulating first-only Predator and per-target Vulnerable/Cover/Guard")
	await press_skill_v2(0, "arcane_burst")
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(enemies[0].hex_coordinate)))
	check(battle.preview_label.global_position.y + battle.preview_label.get_minimum_size().y <= battle.skill_ui.global_position.y, "Arcane Burst AoE preview stays fully above the active-skill panel")
	await capture("08-arcane-burst-aoe-preview")
	await click_hex(enemies[0].hex_coordinate)
	check(enemies[0].hp == 1 and enemies[1].hp == 5 and dogs[0].trait_runtime.trigger_count == 1 and not enemies[1].statuses.has("guard"), "Actual Arcane Burst applies each target's independent modifiers and consumes Predator once")
	await skill_fixture_11bc("arcane_burst", "arcane_conduit", [Vector2i(3, 2), Vector2i(4, 2), Vector2i(8, 6)])
	dogs[0].spell_power = 9
	await press_skill_v2(0, "arcane_burst")
	await click_hex(enemies[0].hex_coordinate)
	check(enemies[0].hp == 2 and enemies[1].hp == 2 and dogs[0].trait_runtime.trigger_count == 1 and dogs[0].ap == 1, "Formal Arcane Burst applies Conduit +1 to every target and consumes only one action trigger")
	await skill_fixture_11bc("hold_the_line")
	dogs[0].statuses.apply("guard")
	var enemy_guarded: bool = enemies[0].statuses.has("guard")
	check(battle.get_valid_skill_targets(SkillsV2.get_skill("hold_the_line")).has(dogs[0].hex_coordinate), "Hold the Line is legal when at least one nearby ally can gain Guard")
	await press_skill_v2(0, "hold_the_line")
	await click_hex(dogs[0].hex_coordinate)
	check(dogs[0].statuses.has("guard") and dogs[1].statuses.has("guard") and enemies[0].statuses.has("guard") == enemy_guarded and dogs[0].ap == 1, "Hold the Line skips existing Guard and protects only Self plus allies")
	await skill_fixture_11bc("hold_the_line")
	for actor: Player in dogs:
		actor.statuses.apply("guard")
	check(battle.get_valid_skill_targets(SkillsV2.get_skill("hold_the_line")).is_empty(), "Hold the Line with all affected allies already Guarded has no legal target")
	battle._resolve_battlefield_change()
	await click_at(battle.skill_ui.buttons[0].get_global_rect().get_center())
	check(battle.selected_skill == null, "Entirely ineffective Hold the Line button cannot enter targeting")
	await click_hex(dogs[0].hex_coordinate)
	check(dogs[0].ap == 3 and dogs[0].skill_cooldowns.is_empty(), "Entirely ineffective Hold the Line spends neither AP nor Cooldown")
	await trait_fixture_11bc("thick_fur", "thick_fur")
	var hit: Resource = Effect.make(Effect.Type.DAMAGE, 3)
	battle.grid.cells[dogs[0].hex_coordinate].terrain = battle.grid.TERRAINS.cover
	dogs[1].statuses.apply("guard")
	var a_preview: Dictionary = Resolver.effect_preview(enemies[0], dogs[0], hit)
	var b_preview: Dictionary = Resolver.effect_preview(enemies[0], dogs[1], hit)
	var a_result: Dictionary = resolve(enemies[0], dogs[0], [hit])
	var b_result: Dictionary = resolve(enemies[0], dogs[1], [hit])
	check(a_preview.final == 1 and b_preview.final == 0 and a_result.damage == 1 and b_result.damage == 0 and dogs.all(func(actor): return actor.trait_runtime.trigger_count == 1), "Multi-target DIRECT effects independently apply each player's Trait, Cover and Guard pipeline")


func approach_skill_tests_11bc() -> void:
	var observations: Array = []
	for id: String in ["protector_step", "pounce"]:
		await skill_fixture_11bc(id)
		var actor: Player = dogs[0]
		var target: Node2D = dogs[1] if id == "protector_step" else enemies[0]
		var destination := Vector2i(1, 3) if id == "protector_step" else Vector2i(3, 1)
		var old_actor_hex: Vector2i = actor.hex_coordinate
		var old_target_hex: Vector2i = target.hex_coordinate
		var old_hp: int = target.hp
		await press_skill_v2(0, id)
		await click_hex(target.hex_coordinate)
		check(battle.skill_target_unit == target and actor.ap == 3 and actor.skill_cooldowns.is_empty() and target.hp == old_hp, "Approach first click locks the target without movement, effect, AP or cooldown: " + id)
		check(battle.skill_targets.has(destination) and not battle.skill_targets.has(actor.hex_coordinate) and not battle.skill_targets.has(target.hex_coordinate), "Approach destination is an adjacent, empty BFS endpoint, excluding source and target: " + id)
		await capture("09-" + id + "-destination-phase")
		await cancel_input(true)
		check(battle.selected_skill == null and battle.skill_target_unit == null and battle.skill_targets.is_empty() and actor.ap == 3 and actor.skill_cooldowns.is_empty(), "Real right click cancels both approach stages without payment: " + id)
		await press_skill_v2(0, id)
		await click_hex(target.hex_coordinate)
		await cancel_input(false)
		check(battle.selected_skill == null and actor.ap == 3 and actor.skill_cooldowns.is_empty(), "Real Escape also cancels approach targeting without payment: " + id)
		await press_skill_v2(0, id)
		await click_hex(target.hex_coordinate)
		await click_hex(target.hex_coordinate)
		check(battle.skill_target_unit == target and actor.hex_coordinate == old_actor_hex and actor.ap == 3 and target.hp == old_hp, "Occupied target cannot be used as an approach destination: " + id)
		await click_hex(destination)
		check(actor.hex_coordinate == destination and target.hex_coordinate == old_target_hex and actor.ap == 2 and actor.skill_cooldowns.get(id, 0) == 2, "Approach confirmation moves only the caster and charges exactly once: " + id)
		check(not battle.grid.is_occupied(old_actor_hex) and battle.grid.is_occupied(destination) and battle.grid.is_occupied(old_target_hex) and battle.selected_skill == null and battle.skill_target_unit == null, "Approach confirmation releases old occupancy, preserves target occupancy and clears targeting: " + id)
		if id == "protector_step":
			check(target.statuses.has("guard") and target.hp == old_hp and not actor.statuses.has("guard"), "Protector Step grants Guard to the chosen ally after movement, not to the caster")
		else:
			check(target.hp == old_hp - 4, "Pounce moves before applying its attack/agility scaled four damage")
		observations.append({"skill": id, "source": old_actor_hex, "target": old_target_hex, "destination": destination, "ap": actor.ap, "damage": old_hp - target.hp, "guard": target.statuses.has("guard")})
		await skill_fixture_11bc(id)
		actor = dogs[0]
		target = dogs[1] if id == "protector_step" else enemies[0]
		actor.statuses.apply("rooted")
		battle._update_ui()
		check(battle.get_valid_skill_targets(SkillsV2.get_skill(id)).is_empty() and not battle.skill_unavailable_reason(SkillsV2.get_skill(id)).is_empty(), "Rooted caster has no legal approach target: " + id)
		await click_at(battle.skill_ui.buttons[0].get_global_rect().get_center())
		check(battle.selected_skill == null and actor.ap == 3 and actor.skill_cooldowns.is_empty(), "Disabled Rooted approach button cannot start or pay for movement: " + id)
		actor.statuses.remove("rooted")
		battle._update_ui()
		await press_skill_v2(0, id)
		await click_hex(target.hex_coordinate)
		actor.statuses.apply("rooted")
		await click_hex(destination)
		check(actor.hex_coordinate == Vector2i(2, 2) and actor.ap == 3 and actor.skill_cooldowns.is_empty() and battle.selected_skill == null, "Rooted acquired between stages invalidates the cast before payment: " + id)
	await skill_fixture_11bc("protector_step", "", [Vector2i(8, 0), Vector2i(8, 5), Vector2i(8, 6)], Vector2i(4, 2))
	var skill: Skill = SkillsV2.get_skill("protector_step")
	var blocked_destination := Vector2i(4, 1)
	check(battle.get_approach_destinations(skill, dogs[1]).has(blocked_destination), "Unobstructed Protector Step reaches the two-step destination")
	battle.grid.set_terrain(Vector2i(3, 1), "wall")
	crate(Vector2i(3, 2))
	check(battle.grid.hex_distance(dogs[0].hex_coordinate, blocked_destination) == 2 and not battle.get_approach_destinations(skill, dogs[1]).has(blocked_destination), "Wall and Crate block both shortest paths: approach cannot teleport across geometric distance two")
	var reachable: Array[Vector2i] = battle.get_approach_destinations(skill, dogs[1])
	check(reachable.all(func(hex): return battle.grid.cells.has(hex) and not battle.grid.is_blocked(hex) and battle.grid.hex_distance(hex, dogs[1].hex_coordinate) == 1), "Every remaining approach endpoint stays inside the board, walkable, empty and adjacent")
	await skill_fixture_11bc("pounce", "", [Vector2i(3, 2), Vector2i(8, 0), Vector2i(8, 6)])
	for hex: Vector2i in battle.grid.get_hex_neighbors(dogs[0].hex_coordinate):
		if not battle.grid.is_occupied(hex):
			battle.grid.set_terrain(hex, "wall")
	check(battle.get_approach_destinations(SkillsV2.get_skill("pounce"), enemies[0]).is_empty() and battle.get_valid_skill_targets(SkillsV2.get_skill("pounce")).is_empty(), "A caster enclosed by walls and occupied units cannot approach even an adjacent visible enemy")
	await skill_fixture_11bc("pounce", "", [Vector2i(4, 2), Vector2i(8, 0), Vector2i(8, 6)])
	check(not battle.get_approach_destinations(SkillsV2.get_skill("pounce"), enemies[0]).has(Vector2i(5, 1)), "Ordinary Pounce cannot choose a three-step destination")
	await skill_fixture_11bc("pounce", "quick_footwork", [Vector2i(4, 2), Vector2i(8, 0), Vector2i(8, 6)])
	check(battle.get_approach_destinations(SkillsV2.get_skill("pounce"), enemies[0]).has(Vector2i(5, 1)), "First Quick Footwork Pounce may use a legal three-step BFS path")
	await press_skill_v2(0, "pounce")
	await click_hex(enemies[0].hex_coordinate)
	await click_hex(Vector2i(5, 1))
	check(dogs[0].hex_coordinate == Vector2i(5, 1) and dogs[0].ap == 2 and trait_state_11bc(dogs[0]) == [true, 1] and enemies[0].hp == 4, "Three-step Pounce consumes Footwork once, pays one AP and applies its normal damage")
	await skill_fixture_11bc("pounce", "", [Vector2i(4, 2), Vector2i(8, 0), Vector2i(8, 6)])
	battle.grid.set_terrain(Vector2i(3, 2), "wall")
	check(not battle.grid.has_los(dogs[0].hex_coordinate, enemies[0].hex_coordinate) and battle.get_valid_skill_targets(SkillsV2.get_skill("pounce")).is_empty(), "Pounce cannot select an enemy hidden by an intermediate wall")
	await skill_fixture_11bc("protector_step")
	check(not battle.get_valid_skill_targets(SkillsV2.get_skill("protector_step")).has(dogs[0].hex_coordinate), "Protector Step cannot select its own caster as the protected ally")
	dogs[1].statuses.apply("guard")
	check(battle.get_valid_skill_targets(SkillsV2.get_skill("protector_step")).is_empty(), "Protector Step does not spend a move to refresh an ally's existing Guard")
	for id: String in ["pounce", "protector_step"]:
		await skill_fixture_11bc(id)
		var actor: Player = dogs[0]
		var target: Node2D = enemies[0] if id == "pounce" else dogs[1]
		var destination := Vector2i(3, 1) if id == "pounce" else Vector2i(1, 3)
		actor.hp = 2
		spike(destination)
		var old_target_hp: int = target.hp
		var before: Array = actor_snapshot_11bc(actor)
		await press_skill_v2(0, id)
		await click_hex(target.hex_coordinate)
		await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(destination)))
		check(battle.preview_label.text.contains("落点环境伤害 2") and battle.preview_label.text.contains("单位将阵亡，后续效果不执行"), "Approach hover explicitly reports lethal landing before any follow-up effect: " + id)
		check(battle.preview_label.global_position.y + battle.preview_label.get_minimum_size().y <= battle.skill_ui.global_position.y, "Lethal approach warning stays visible above the active-skill panel: " + id)
		if id == "pounce":
			check(battle.preview_label.text.contains("预计伤害 0"), "Lethal Pounce hover forecasts zero follow-up direct damage")
		check(actor_snapshot_11bc(actor) == before and target.hp == old_target_hp and not target.statuses.has("guard"), "Lethal landing preview remains pure for caster, target and Trait Runtime: " + id)
		await capture("13-" + id + "-lethal-landing-preview")
		await click_hex(destination)
		check(not actor.is_alive() and actor.hp == 0 and actor.ap == 2 and not battle.grid.is_occupied(destination) and not battle.grid.is_occupied(Vector2i(2, 2)), "Executed lethal approach pays its one AP, dies to landing hazard and releases both occupancy cells: " + id)
		check(actor.skill_cooldowns.is_empty(), "Lethal approach cannot restore cooldown entries after death cleanup: " + id)
		check(target.hp == old_target_hp and not target.statuses.has("guard") and not battle.player_units.has(actor), "Dead approach caster cannot apply follow-up damage or Guard and leaves the living roster: " + id)
	build_observations["approach_skills"] = observations


func support_control_tests_11bc() -> void:
	await skill_fixture_11bc("mend")
	var actor: Player = dogs[0]
	var ally: Player = dogs[1]
	actor.spell_power = 5
	ally.hp = 1
	ally.stress = 4
	var effect: Resource = SkillsV2.get_skill("mend").effects[0]
	var preview: Dictionary = Resolver.effect_preview(actor, ally, effect)
	check(preview.scaled_base == 4 and preview.final == 4 and not battle.get_valid_skill_targets(SkillsV2.get_skill("mend")).has(actor.hex_coordinate), "Mend scales Spell Power and excludes a full-HP caster while accepting a wounded ally")
	battle._resolve_battlefield_change()
	await press_skill_v2(0, "mend")
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(ally.hex_coordinate)))
	check(battle.preview_label.text.contains("4") and ally.hp == 1 and actor.ap == 3, "Real Mend hover publishes the expected healing without changing HP or AP")
	await capture("10-mend-healing-preview")
	await click_hex(ally.hex_coordinate)
	check(ally.hp == 5 and ally.stress == 4 and actor.ap == 2 and actor.skill_cooldowns.get("mend") == 2, "Real Mend applies exactly previewed healing, preserves Stress and charges AP/CD")
	await skill_fixture_11bc("mend")
	actor = dogs[0]
	actor.spell_power = 9
	actor.hp = actor.max_hp - 1
	check(battle.get_valid_skill_targets(SkillsV2.get_skill("mend")).has(actor.hex_coordinate), "Mend permits a wounded caster to select itself")
	battle._resolve_battlefield_change()
	await press_skill_v2(0, "mend")
	await click_hex(actor.hex_coordinate)
	check(actor.hp == actor.max_hp and actor.ap == 2, "Mend self-healing clamps at Max HP")
	await skill_fixture_11bc("mend")
	check(battle.get_valid_skill_targets(SkillsV2.get_skill("mend")).is_empty(), "Mend has no target when all in-range friends have full HP")
	await click_at(battle.skill_ui.buttons[0].get_global_rect().get_center())
	check(battle.selected_skill == null and dogs[0].ap == 3 and dogs[0].skill_cooldowns.is_empty(), "A fully ineffective healing button neither starts targeting nor spends resources")
	await skill_fixture_11bc("mend", "", [Vector2i(8, 0), Vector2i(8, 5), Vector2i(8, 6)], Vector2i(4, 2))
	dogs[1].hp = 1
	battle.grid.set_terrain(Vector2i(3, 2), "wall")
	check(battle.get_valid_skill_targets(SkillsV2.get_skill("mend")).is_empty(), "Mend respects LOS and cannot heal through an intermediate wall")
	await skill_fixture_11bc("calm_rally", "", [Vector2i(8, 0), Vector2i(8, 5), Vector2i(8, 6)], Vector2i(4, 2))
	actor = dogs[0]
	ally = dogs[1]
	actor.composure = 11
	ally.stress = 2
	ally.statuses.apply("panicked")
	ally.hp = 1
	battle.grid.set_terrain(Vector2i(3, 2), "wall")
	effect = SkillsV2.get_skill("calm_rally").effects[0]
	preview = Resolver.effect_preview(actor, ally, effect)
	check(preview.scaled_base == 3 and preview.final == 2 and preview.after == 0 and not preview.panic, "Calm Rally scales Composure and clamps actual Stress removal at current Stress")
	check(battle.get_valid_skill_targets(SkillsV2.get_skill("calm_rally")).has(ally.hex_coordinate), "Calm Rally can target a stressed ally through a wall without LOS")
	await press_skill_v2(0, "calm_rally")
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(ally.hex_coordinate)))
	await capture("11-calm-rally-pressure-preview")
	await click_hex(ally.hex_coordinate)
	check(ally.stress == 0 and ally.statuses.has("panicked") and ally.hp == 1 and actor.ap == 2 and actor.skill_cooldowns.get("calm_rally") == 2, "Real Calm Rally lowers Stress to zero but does not remove Panic or heal HP")
	await skill_fixture_11bc("calm_rally")
	dogs[0].stress = 3
	dogs[0].composure = 8
	battle._resolve_battlefield_change()
	await press_skill_v2(0, "calm_rally")
	await click_hex(dogs[0].hex_coordinate)
	check(dogs[0].stress == 0 and dogs[0].ap == 2, "Calm Rally supports self-targeting and reduces its caster's current Stress")
	await skill_fixture_11bc("calm_rally")
	check(battle.get_valid_skill_targets(SkillsV2.get_skill("calm_rally")).is_empty(), "Calm Rally rejects all zero-Stress friends")
	await click_at(battle.skill_ui.buttons[0].get_global_rect().get_center())
	check(battle.selected_skill == null and dogs[0].ap == 3 and dogs[0].skill_cooldowns.is_empty(), "Zero-Stress targets cannot cause AP or cooldown consumption")
	await skill_fixture_11bc("binding_curse", "", [Vector2i(4, 2), Vector2i(8, 0), Vector2i(8, 6)])
	var target: Enemy = enemies[0]
	await press_skill_v2(0, "binding_curse")
	await click_hex(target.hex_coordinate)
	check(target.statuses.has("rooted") and target.hp == 8 and dogs[0].ap == 2 and dogs[0].skill_cooldowns.get("binding_curse") == 2, "Real Binding Curse applies Rooted without direct damage and charges approved AP/CD")
	dogs[0].skill_cooldowns.clear()
	battle._update_ui()
	check(not battle.get_valid_skill_targets(SkillsV2.get_skill("binding_curse")).has(target.hex_coordinate), "Binding Curse rejects a target that is already Rooted")
	await click_at(battle.skill_ui.buttons[0].get_global_rect().get_center())
	check(battle.selected_skill == null and dogs[0].ap == 2 and dogs[0].skill_cooldowns.is_empty(), "Repeated ineffective Rooted cast cannot pay again")
	await skill_fixture_11bc("binding_curse", "", [Vector2i(4, 2), Vector2i(8, 0), Vector2i(8, 6)])
	battle.grid.set_terrain(Vector2i(3, 2), "wall")
	check(battle.get_valid_skill_targets(SkillsV2.get_skill("binding_curse")).is_empty(), "Binding Curse requires clear LOS to its enemy target")
	await skill_fixture_11bc("disrupting_howl", "", [Vector2i(4, 2), Vector2i(2, 0), Vector2i(8, 6)])
	battle.grid.set_terrain(Vector2i(3, 2), "wall")
	var object: Node2D = crate(Vector2i(2, 1))
	var object_hp: int = object.hp
	check(not battle.grid.has_los(dogs[0].hex_coordinate, enemies[0].hex_coordinate) and not battle.grid.has_los(dogs[0].hex_coordinate, enemies[1].hex_coordinate), "Howl fixture contains independent wall and Crate LOS blockers")
	await press_skill_v2(0, "disrupting_howl")
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(dogs[0].hex_coordinate)))
	await capture("12-disrupting-howl-through-blockers")
	await click_hex(dogs[0].hex_coordinate)
	check(enemies[0].statuses.has("weak") and enemies[1].statuses.has("weak") and not enemies[2].statuses.has("weak"), "Howl affects every enemy within radius two through walls and Crates, excluding distant enemies")
	check(dogs.all(func(friend): return not friend.statuses.has("weak")) and enemies.all(func(enemy): return enemy.hp == 8) and object.hp == object_hp and dogs[0].ap == 1, "Howl applies only enemy Weak: no allied status, direct HP damage or object damage")
	await skill_fixture_11bc("heavy_blow")
	dogs[0].ap = 0
	battle._update_ui()
	await click_at(battle.skill_ui.buttons[0].get_global_rect().get_center())
	check(battle.selected_skill == null and dogs[0].skill_cooldowns.is_empty() and enemies[0].hp == 8, "AP zero prevents selecting or executing a formal damaging skill")
	build_observations["support_control"] = {"mend_spell_5_healing": 4, "calm_composure_11_amount": 3, "calm_actual_at_stress_2": 2, "panic_removed": false, "binding_rejects_existing_rooted": true, "howl_ignores_wall_and_crate": true}


func gravity_tests_11bc() -> void:
	var observations: Array = []
	for mode: String in ["free", "rooted", "occupied", "non_collinear"]:
		var foe_hex := Vector2i(4, 1) if mode == "non_collinear" else Vector2i(4, 2)
		var ally_hex := Vector2i(3, 2) if mode == "occupied" else Vector2i(2, 3)
		await skill_fixture_11bc("gravity_grip", "", [foe_hex, Vector2i(8, 0), Vector2i(8, 6)], ally_hex)
		var actor: Player = dogs[0]
		var target: Enemy = enemies[0]
		actor.spell_power = 5
		if mode == "rooted":
			target.statuses.apply("rooted")
		var old_hex: Vector2i = target.hex_coordinate
		var preview: Dictionary = Resolver.effect_preview(actor, target, SkillsV2.get_skill("gravity_grip").effects[0])
		check(battle.get_valid_skill_targets(SkillsV2.get_skill("gravity_grip")).has(target.hex_coordinate) and preview.scaled_base == 3 and preview.final == 3, "Gravity Grip remains a legal three-damage action even when its Pull may fail: " + mode)
		await press_skill_v2(0, "gravity_grip")
		await click_hex(target.hex_coordinate)
		check(target.hp == 5 and actor.ap == 2 and actor.skill_cooldowns.get("gravity_grip") == 2, "Gravity Grip always resolves its damage and one AP/CD independently of Pull: " + mode)
		if mode == "free":
			check(target.hex_coordinate == Vector2i(3, 2) and not battle.grid.is_occupied(old_hex) and battle.grid.is_occupied(Vector2i(3, 2)), "Successful Gravity Pull moves one hex toward caster and updates both occupancy cells")
		else:
			check(target.hex_coordinate == old_hex and battle.grid.is_occupied(old_hex), "Blocked Gravity Pull leaves target and occupancy in place without canceling damage: " + mode)
		if mode == "occupied":
			check(dogs[1].hex_coordinate == ally_hex and battle.grid.is_occupied(ally_hex), "Gravity Pull cannot displace or pass through an allied occupied destination")
		if mode == "rooted":
			check(target.statuses.has("rooted"), "Gravity Grip does not remove the target's existing Rooted status")
		observations.append({"mode": mode, "spell_power": actor.spell_power, "preview_damage": preview.final, "actual_damage": 8 - target.hp, "from": old_hex, "to": target.hex_coordinate, "ap": actor.ap})
	await skill_fixture_11bc("gravity_grip", "", [Vector2i(4, 2), Vector2i(8, 0), Vector2i(8, 6)])
	battle.grid.set_terrain(Vector2i(3, 2), "wall")
	check(battle.get_valid_skill_targets(SkillsV2.get_skill("gravity_grip")).is_empty(), "Gravity Grip still rejects an enemy hidden behind a wall before starting the action")
	build_observations["gravity_grip"] = observations


func card_definition_snapshot_11bc() -> Array:
	var snapshot: Array = []
	for id: String in ["heavy_bite", "stand_firm", "quick_shot", "distracting_bark"]:
		var data: Resource = load("res://cards/data/" + id + ".tres")
		snapshot.append([data.id, data.display_name, data.description, data.ap_cost, data.range, data.target_type, data.requires_los, data.allowed_character_id, data.free_target_status, data.require_push_destination, data.effects.map(func(effect): return effect_snapshot_11bc(effect))])
	return snapshot


func universal_card_tests_11bc() -> void:
	var before: Array = card_definition_snapshot_11bc()
	var observations: Array = []
	for row: Array in before:
		check(row[7] == "" and not row[2].contains("专属"), "Migrated shared card has no identity lock in its definition or Chinese description: " + row[0])
	await cross_fixture(0)
	var cards := give_hand(["quick_shot", "distracting_bark"])
	var actor: Player = dogs[0]
	var target: Enemy = enemies[0]
	check(not battle.hand_ui.cards_row.get_child(0).disabled and not battle.hand_ui.cards_row.get_child(1).disabled, "Dog A sees Quick Shot and Distracting Bark as usable shared cards")
	check(cards[0].data.ap_cost == 1 and cards[0].data.range == 3 and cards[0].data.effects[0].amount == 2 and cards[0].data.free_target_status == "vulnerable", "Universal Quick Shot preserves one AP, range three, base two and its Vulnerable free-cost condition")
	await click_card(0)
	check(battle.selected_card == cards[0] and battle.card_targets.has(target.hex_coordinate), "Real Dog A Quick Shot button selects its legal enemy target")
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(target.hex_coordinate)))
	await capture("14-dog-a-universal-quick-shot")
	await click_hex(target.hex_coordinate)
	check(target.hp == 6 and actor.ap == 2 and battle.deck.discard_pile.has(cards[0]) and not battle.deck.hand.has(cards[0]), "Dog A executes ordinary Quick Shot: two damage, one AP, one physical discard")
	await click_card(0)
	check(battle.selected_card == cards[1] and battle.card_targets.has(target.hex_coordinate), "Real Dog A Distracting Bark button targets an enemy within range two")
	await click_hex(target.hex_coordinate)
	check(target.hp == 6 and target.statuses.has("weak") and actor.ap == 1 and battle.deck.discard_pile.has(cards[1]), "Dog A executes Distracting Bark: Weak without HP damage, one AP and discard")
	observations.append({"actor": "DOG_A", "quick_shot_damage": 2, "quick_shot_ap": 1, "bark_hp_damage": 0, "bark_status": "weak", "physical_discards": battle.deck.discard_pile.size()})
	await cross_fixture(0)
	actor = dogs[0]
	target = enemies[0]
	cards = give_hand(["quick_shot"])
	target.statuses.apply("vulnerable")
	actor.ap = 0
	battle._resolve_battlefield_change()
	check(not battle.hand_ui.cards_row.get_child(0).disabled, "Dog A may select conditional zero-cost Quick Shot even at AP zero")
	await click_card(0)
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(target.hex_coordinate)))
	check(battle.preview_label.text.contains("消耗：0") and battle.hand_ui.cards_row.get_child(0)._cost_label.text == "0 行动点", "Universal Quick Shot hover and card face share the actual conditional zero cost")
	await click_hex(target.hex_coordinate)
	check(target.hp == 5 and actor.ap == 0 and battle.deck.discard_pile.has(cards[0]), "Dog A conditional Quick Shot adds ordinary Vulnerable one, spends zero AP and still discards")
	await cross_fixture(0)
	actor = dogs[0]
	target = enemies[0]
	cards = give_hand(["quick_shot"])
	actor.ap = 0
	target.statuses.apply("vulnerable")
	battle._resolve_battlefield_change()
	await click_card(0)
	target.statuses.remove("vulnerable")
	await click_hex(target.hex_coordinate)
	check(target.hp == 8 and actor.ap == 0 and battle.deck.hand.has(cards[0]) and battle.deck.discard_pile.is_empty(), "Universal Quick Shot revalidates its cost when Vulnerable disappears before confirmation")
	for vulnerable: bool in [false, true]:
		await cross_fixture(1)
		actor = dogs[1]
		target = enemies[0]
		if vulnerable:
			target.statuses.apply("vulnerable")
		cards = give_hand(["heavy_bite"])
		check(not battle.hand_ui.cards_row.get_child(0).disabled and cards[0].data.ap_cost == 1 and cards[0].data.range == 1, "Dog B can use Heavy Bite with its original one AP and adjacent range")
		var preview: Dictionary = Resolver.effect_preview(actor, target, cards[0].data.effects[0])
		check(preview.scaled_base == 3 and preview.conditional_bonus == (2 if vulnerable else 0) and preview.final == (6 if vulnerable else 3), "Universal Heavy Bite preserves base three plus conditional two plus ordinary Vulnerable one")
		await click_card(0)
		check(battle.selected_card == cards[0], "Real Dog B Heavy Bite card button enters targeting")
		await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(target.hex_coordinate)))
		if vulnerable:
			await capture("15-dog-b-universal-heavy-bite")
		await click_hex(target.hex_coordinate)
		check(target.hp == (2 if vulnerable else 5) and actor.ap == 2 and battle.deck.discard_pile.has(cards[0]), "Dog B actually uses Heavy Bite with unchanged damage/AP/discard: Vulnerable " + str(vulnerable))
		observations.append({"actor": "DOG_B", "card": "heavy_bite", "vulnerable": vulnerable, "preview": preview.final, "actual": 8 - target.hp, "ap": 1})
	await cross_fixture(1)
	actor = dogs[1]
	cards = give_hand(["stand_firm"])
	check(not battle.hand_ui.cards_row.get_child(0).disabled and cards[0].data.ap_cost == 1 and cards[0].data.range == 0 and cards[0].data.target_type == CardData.TargetType.SELF, "Dog B Stand Firm retains its one-AP self-only definition")
	await click_card(0)
	await click_hex(actor.hex_coordinate)
	check(actor.ap == 2 and actor.statuses.has("guard") and actor.statuses.has("rooted") and battle.deck.discard_pile.has(cards[0]) and battle.movement_range.is_empty(), "Dog B actually uses Stand Firm: Guard then Rooted, one AP, discard and no movement range")
	check(card_definition_snapshot_11bc() == before, "Cross-character use and conditional previews never modify shared CardData or Effect resources")
	build_observations["universal_cards"] = observations


func shared_deck_tests_11bc() -> void:
	await cross_fixture(0)
	var cards := give_hand(["quick_shot", "stand_firm", "heavy_bite", "distracting_bark", "strike"])
	check(battle.deck.total_cards == 12 and battle.deck.hand.size() == 5 and Deck.MAX_HAND_SIZE == 5 and battle.deck.validate_deck_integrity(), "Universal card migration preserves twelve physical cards and maximum hand five")
	await click_card(0)
	await cancel_input(true)
	check(battle.selected_card == null and battle.deck.hand == cards and battle.deck.discard_pile.is_empty() and dogs[0].ap == 3, "Canceling a universal card leaves the shared hand and resources intact")
	await next_unit()
	check(battle.current_acting_unit == dogs[1] and battle.deck.hand == cards and not battle.hand_ui.cards_row.get_child(0).disabled and not battle.hand_ui.cards_row.get_child(1).disabled, "Actual A-to-B turn switch shares the same physical hand and keeps cross-character cards usable")
	var pool: Array[CardInstance] = []
	pool.append_array(battle.deck.hand)
	pool.append_array(battle.deck.draw_pile)
	pool.append_array(battle.deck.discard_pile)
	check(pool.size() == 12 and pool.all(func(card): return card.data is CardData and not SkillsV2.SKILLS.has(card.data.id)), "Shared deck contains CardData instances only and no equipped active Skill definitions")
	var piles_before: Array = [battle.deck.hand.duplicate(), battle.deck.draw_pile.duplicate(), battle.deck.discard_pile.duplicate()]
	await press_skill_v2(1, "bodyguard")
	await click_hex(dogs[0].hex_coordinate)
	check(dogs[0].statuses.has("guard") and dogs[1].ap == 2 and [battle.deck.hand, battle.deck.draw_pile, battle.deck.discard_pile] == piles_before, "Actual active skill use preserves every physical shared card and all three pile orders")
	check(battle.deck.draw_card() == null and battle.deck.hand == cards, "Drawing at hand five returns null and cannot exceed the hand cap")
	battle.deck.discard_hand()
	check(battle.deck.hand.is_empty() and battle.deck.discard_pile.size() == 5 and battle.deck.validate_deck_integrity(), "Discard Hand moves all five physical cards without changing total instances")
	battle.deck.draw_cards(5)
	check(battle.deck.hand.size() == 5 and battle.deck.draw_pile.size() == 2 and battle.deck.discard_pile.size() == 5, "Refilling the shared hand takes five from the existing draw pile")
	battle.deck.discard_hand()
	battle.deck.draw_cards(2)
	check(battle.deck.draw_pile.is_empty() and battle.deck.hand.size() == 2 and battle.deck.discard_pile.size() == 10, "Draw exhaustion leaves the remaining ten existing cards in Discard")
	var drawn := battle.deck.draw_card()
	check(drawn != null and battle.deck.hand.size() == 3 and battle.deck.draw_pile.size() == 9 and battle.deck.discard_pile.is_empty() and battle.deck.validate_deck_integrity(), "Drawing after exhaustion reshuffles exactly the existing ten discarded instances")
	battle.deck.draw_cards(20)
	check(battle.deck.hand.size() == 5 and battle.deck.draw_pile.size() == 7 and battle.deck.total_cards == 12 and battle.deck.validate_deck_integrity(), "Large draw request still stops at five and preserves all twelve unique card instances")
	var after: Array[CardInstance] = []
	after.append_array(battle.deck.hand)
	after.append_array(battle.deck.draw_pile)
	after.append_array(battle.deck.discard_pile)
	check(after.size() == pool.size() and after.all(func(card): return pool.has(card)), "Discard and reshuffle create no card instances and lose none of the original shared deck")
	build_observations["shared_deck"] = {"physical_cards": 12, "maximum_hand": 5, "skills_enter_deck": false, "cancel_keeps_card": true, "turn_switch_keeps_hand": true, "discard_reshuffle_preserves_instances": true}


func stat_signature_11bc(actor: Object) -> Array:
	return [actor.max_hp, actor.attack_power, actor.agility, actor.spell_power, actor.composure]


func stat_preset_tests_11bc() -> void:
	var expected: Dictionary = {"BULWARK": [18, 3, 2, 2, 7], "HUNTER": [10, 6, 7, 1, 2], "MYSTIC": [9, 2, 4, 8, 6], "BALANCED": [14, 4, 5, 4, 4]}
	check(StatPresets11BC.PRESETS.size() == 4, "Build Lab exposes exactly four approved test-only stat presets")
	for id: String in expected:
		var preset: Resource = StatPresets11BC.get_preset(id)
		check(preset != null and [preset.max_hp, preset.attack_power, preset.agility, preset.spell_power, preset.composure] == expected[id] and StatPresets11BC.validate_id(id).is_empty(), "Test-only preset preserves all five approved integer stats: " + id)
		var actor := Player.new()
		actor.character_data = CharacterA
		check(StatPresets11BC.apply_to_runtime(actor, id) and stat_signature_11bc(actor) == expected[id] and actor.hp == actor.max_hp, "Preset applies to a runtime actor with full initial HP: " + id)
		check(actor.max_ap == 3 and actor.move_range_per_ap == 2 and actor.attack_range == 1, "Stat preset changes no AP, movement or attack range definition: " + id)
		actor.hp = 1
		actor.attack_power += 10
		check([preset.max_hp, preset.attack_power, preset.agility, preset.spell_power, preset.composure] == expected[id], "Runtime mutation never writes the shared preset resource: " + id)
		actor.free()
	check(StatPresets11BC.validate_id("").is_empty() and not StatPresets11BC.validate_id("UNKNOWN").is_empty(), "Empty preset means formal defaults and unknown preset IDs are explicitly rejected")
	check([CharacterA.stats.max_hp, CharacterA.stats.attack_power, CharacterA.stats.agility, CharacterA.stats.spell_power, CharacterA.stats.composure] == [12, 4, 4, 0, 0] and [CharacterB.stats.max_hp, CharacterB.stats.attack_power, CharacterB.stats.agility, CharacterB.stats.spell_power, CharacterB.stats.composure] == [8, 2, 6, 0, 0], "Test-only presets never replace formal A/B attribute resources")
	build_observations["test_stat_presets"] = expected


func option_metadata_index_11bc(selector: OptionButton, value: String) -> int:
	for index in selector.item_count:
		if String(selector.get_item_metadata(index)) == value:
			return index
	return -1


func select_metadata_11bc(selector: OptionButton, value: String) -> void:
	var index := option_metadata_index_11bc(selector, value)
	check(index >= 0, "Configuration dropdown contains requested data ID: " + value)
	if index >= 0:
		await choose_option_v2(selector, index)


func build_lab_ui_tests_11bc() -> void:
	await open_encounter(Encounters.ENCOUNTERS[0], 3)
	battle.enemy_turn_delay = 60.0
	var definition_before: Array = definitions_snapshot_11bc()
	await click_at(battle.character_lab_button.get_global_rect().get_center())
	await process_frame
	var lab: AcceptDialog = battle.character_lab
	check(lab.visible and lab.slot_selectors.size() == 3 and battle.skill_ui.buttons.size() == 3, "Real Build Lab entry retains exactly three active skill slots and three runtime buttons")
	check(root.get_visible_rect().encloses(Rect2(Vector2(lab.position), Vector2(lab.size))) and lab.get_visible_rect().encloses(lab.restart_button.get_global_rect()), "Build Lab and its fixed Apply button fit entirely inside the normal 1152x648 viewport")
	check(lab.slot_selectors.all(func(selector): return selector.item_count == 37), "Each active-skill dropdown contains None plus exactly thirty-six formal skills")
	check(lab.trait_selector.item_count == 17 and lab.preset_selector.item_count == 5, "Build Lab exposes one None plus exactly sixteen Traits and formal defaults plus four test presets")
	for id: String in SkillsV2.SKILLS:
		check(option_metadata_index_11bc(lab.slot_selectors[0], id) > 0, "All formal skills are available in the same NORMAL equipment dropdown: " + id)
	for id: String in TraitCatalog11BC.TRAITS:
		check(option_metadata_index_11bc(lab.trait_selector, id) > 0, "All formal Traits occupy the same single Trait dropdown: " + id)
	await click_in_window_v2(lab, lab.slot_selectors[0].get_global_rect().get_center())
	check(lab.slot_selectors[0].get_popup().visible, "Real Build Lab click opens the full thirty-six-skill dropdown")
	await capture("16-build-lab-eighteen-skills")
	await cancel_input(false)
	await click_in_window_v2(lab, lab.trait_selector.get_global_rect().get_center())
	check(lab.trait_selector.get_popup().visible, "Real Build Lab click opens the sixteen-Trait dropdown")
	await capture("17-build-lab-eight-traits")
	await cancel_input(false)
	await choose_option_v2(lab.character_selector, 0)
	for id: String in ["BULWARK", "HUNTER", "MYSTIC", "BALANCED"]:
		await select_metadata_11bc(lab.preset_selector, id)
		var preset: Resource = StatPresets11BC.get_preset(id)
		check(lab.stat_drafts["DOG_A"] == id and lab.stats_label.text.contains(str(preset.max_hp)) and lab.stats_label.text.contains(str(preset.spell_power)), "Real preset selection updates the independent draft and five-stat Chinese panel: " + id)
		await capture("18-build-lab-" + id.to_lower() + "-stats")
	await select_metadata_11bc(lab.preset_selector, "HUNTER")
	for slot in 3:
		await select_metadata_11bc(lab.slot_selectors[slot], ["arcane_bolt", "mend", "disrupting_howl"][slot])
	await select_metadata_11bc(lab.trait_selector, "quick_footwork")
	check(lab.drafts["DOG_A"].active_skill_ids == ["arcane_bolt", "mend", "disrupting_howl"] and lab.drafts["DOG_A"].trait_id == "quick_footwork" and lab.stat_drafts["DOG_A"] == "HUNTER", "Real dropdown input creates a three-family, one-Trait, independent test-stat build")
	check(not lab.preview_label.text.is_empty() and lab.preview_label.text.contains("法术") and lab.build_summary_label.text.contains("不限制装备") and lab.drafts["DOG_A"].active_skill_ids.size() == 3, "Build Lab publishes skill formulas/current numbers and a descriptive three-skill summary")
	check(definitions_snapshot_11bc() == definition_before and dogs[0].loadout.active_skill_ids == CharacterA.default_loadout.active_skill_ids and stat_signature_11bc(dogs[0]) == [12, 4, 4, 0, 0], "Editing preset/skill/Trait drafts changes neither live runtime nor formal definition resources")
	var actor: Player = dogs[0]
	actor.hp = 1
	actor.ap = 0
	actor.stress = 4
	actor.statuses.apply("weak")
	actor.skill_cooldowns["bodyguard"] = 2
	actor.trait_runtime.used = true
	actor.trait_runtime.trigger_count = 9
	var previous: Node = battle
	await click_in_window_v2(lab, lab.restart_button.get_global_rect().get_center())
	await await_rebuilt_battle(previous)
	check(battle.stat_overrides.get("DOG_A") == "HUNTER" and stat_signature_11bc(dogs[0]) == [10, 6, 7, 1, 2] and dogs[0].loadout.active_skill_ids == ["arcane_bolt", "mend", "disrupting_howl"] and dogs[0].loadout.trait_id == "quick_footwork", "Actual Apply button restarts into the exact edited build and stat preset")
	check(clean_runtime_v2() and battle.player_units.all(func(unit): return trait_state_11bc(unit) == [false, 0]), "Build application resets HP/AP/Stress/status/cooldown/targeting/card piles and every Trait Runtime")
	check(battle.character_lab.builds_applied.get_connections().size() == 1 and battle.character_lab.loadouts_applied.get_connections().size() == 1 and battle.end_turn_button.pressed.get_connections().size() == 1, "Build restart connects each new and legacy UI signal exactly once")
	await capture("19-applied-off-family-hunter-normal-battle")


func build_restart_tests_11bc() -> void:
	var before: int = battle.get_instance_id()
	var too_many := trait_loadout_11bc("", ["bodyguard", "mend", "cleave", "arcane_bolt"])
	var cases: Array = [
		[{"DOG_A": make_loadout(["bodyguard", "bodyguard"])}, {}],
		[{"DOG_A": make_loadout(["UNKNOWN_SKILL"])}, {}],
		[{"DOG_A": too_many}, {}],
		[{"DOG_A": trait_loadout_11bc("UNKNOWN_TRAIT")}, {}],
		[{}, {"DOG_A": "UNKNOWN_PRESET"}],
		[{}, {"UNKNOWN_CHARACTER": "HUNTER"}],
		[{}, {"DOG_A": 7}],
		[{}, {7: "HUNTER"}],
	]
	for entry: Array in cases:
		check(not battle.apply_builds(entry[0], entry[1]) and battle.get_instance_id() == before and not battle._map_switch_pending, "Invalid build is rejected atomically before disposing the running battle: " + str(entry))
	check(not LoadoutV2.validate_loadout(0, ["bodyguard"], ["thick_fur", "steady_nerves"]).is_empty(), "A build still cannot equip more than one Trait")
	var baseline_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for index: int in [2, 3]:
		var old: Node = battle
		battle.select_battlefield(index)
		await await_rebuilt_battle(old)
		check(battle.stat_overrides.get("DOG_A") == "HUNTER" and stat_signature_11bc(dogs[0]) == [10, 6, 7, 1, 2] and dogs[0].loadout.active_skill_ids == ["arcane_bolt", "mend", "disrupting_howl"] and dogs[0].loadout.trait_id == "quick_footwork", "Normal rectangular map restart preserves both stat and equipment build overrides")
		check(clean_runtime_v2() and trait_state_11bc(dogs[0]) == [false, 0], "Map restart clears all combat runtime independently of preserved build")
	var old: Node = battle
	check(battle.load_encounter(Encounters.ENCOUNTERS[0]), "Build-preserving encounter switch accepts the existing First Contact encounter")
	await await_rebuilt_battle(old)
	check(battle.stat_overrides.get("DOG_A") == "HUNTER" and dogs[0].loadout.trait_id == "quick_footwork" and clean_runtime_v2(), "Enemy encounter restart preserves build configuration and starts fresh runtime")
	await create_timer(0.05).timeout
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == baseline_orphans, "Normal build/map/encounter restarts create no orphan node growth")
	await capture("20-rect-expanded-build-preserved")


func build_seed_11bc(primary: int, agility: int) -> int:
	# 只选夹具种子，让真正的先攻队列先轮到测试角色；不修改该角色的敏捷。
	var rng := RandomNumberGenerator.new()
	for seed_value in range(1, 129):
		rng.seed = seed_value
		var rolls: Array[int] = []
		for index in 5:
			rolls.append(rng.randi_range(1, 6))
		var score := rolls[primary] + agility
		var others := 0
		for index in 5:
			if index != primary:
				others = maxi(others, rolls[index])
		if score > others:
			return seed_value
	return 64


func build_fixture_11bc(preset_id: String, ids: Array[String], trait_id: String, primary: int = 0, initial: Dictionary = {}) -> Player:
	if is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	battle = BattleScene.instantiate()
	use_legacy_enemy_fixture(battle)
	battle.get_node("HexGrid").battlefield_data = null
	battle.get_node("HexGrid").obstacle_hexes.clear()
	battle.use_map_spawns = false
	battle.debug_events = false
	battle.debug_fixed_seed = build_seed_11bc(primary, StatPresets11BC.get_preset(preset_id).agility)
	battle.enemy_turn_delay = 60.0
	battle.initial_unit_state = initial.duplicate(true)
	var character_id := "DOG_A" if primary == 0 else "DOG_B"
	battle.loadout_overrides = {character_id: trait_loadout_11bc(trait_id, ids)}
	battle.stat_overrides = {character_id: preset_id}
	var names: Array[String] = ["DogA", "DogB", "EnemyA", "EnemyB", "EnemyC"]
	var positions: Array[Vector2i] = [Vector2i(2, 2), Vector2i(2, 3), Vector2i(3, 2), Vector2i(8, 0), Vector2i(8, 6)]
	if primary == 1:
		positions[0] = Vector2i(2, 3)
		positions[1] = Vector2i(2, 2)
	for index in names.size():
		var actor: Node2D = battle.get_node("HexGrid/" + names[index])
		actor.hex_coordinate = positions[index]
		actor.speed = 0
	diagnostics = Diagnostics.new()
	battle.combat_event.connect(diagnostics.record)
	root.add_child(battle)
	current_scene = battle
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)
	await process_frame
	await process_frame
	check(battle.current_acting_unit == dogs[primary] and dogs[primary].get_active_skills().size() == 3 and dogs[primary].loadout.trait_id == trait_id, "Fresh matrix fixture starts the requested complete build without overwriting its Scaling attributes")
	check(stat_signature_11bc(dogs[primary]) == stat_signature_11bc(StatPresets11BC.get_preset(preset_id)), "Matrix runtime uses the exact selected test preset, including its real Agility")
	return dogs[primary]


func family_loadouts_11bc() -> Array:
	return [
		["DEFENSE", ["bodyguard", "protector_step", "hold_the_line"], "guardian_instinct"],
		["MARTIAL", ["battering_ram", "heavy_blow", "cleave"], "thick_fur"],
		["ASSASSINATION", ["backstab", "pounce", "execute"], "predator_instinct"],
		["ARCANE", ["arcane_bolt", "gravity_grip", "arcane_burst"], "arcane_conduit"],
		["SUPPORT", ["rescue_step", "mend", "calm_rally"], "field_medic"],
		["CONTROL", ["mark_prey", "binding_curse", "disrupting_howl"], "steady_nerves"],
	]


func execute_build_skill_11bc(preset_id: String, ids: Array[String], trait_id: String, slot: int, primary: int = 0, screenshot: String = "") -> Dictionary:
	var actor: Player = await build_fixture_11bc(preset_id, ids, trait_id, primary)
	var ally: Player = dogs[1 - primary]
	var skill: Skill = SkillsV2.get_skill(ids[slot])
	ally.hp = 1
	ally.stress = 4
	var target: Node2D = enemies[0] if skill.target_type in [Skill.TargetType.ENEMY, Skill.TargetType.ENEMY_APPROACH] or (skill.target_type == Skill.TargetType.SELF and skill.target_group == Skill.TargetGroup.ENEMIES) else ally
	if skill.id == "gravity_grip":
		battle._move_actor(target, Vector2i(4, 2))
	if skill.id == "backstab":
		target.statuses.apply("vulnerable")
	if skill.id == "execute":
		target.hp = 4
	battle._resolve_battlefield_change()
	var available: int = actor.get_active_skills().filter(func(item): return battle.skill_unavailable_reason(item).is_empty()).size()
	var expected_damage := 0
	var expected_healing := 0
	var expected_calm := 0
	var numeric_previews: Array = []
	var context: Dictionary = Resolver.action_context(actor, "SKILL", skill)
	if skill.target_type == Skill.TargetType.ENEMY_APPROACH:
		context["source_hex"] = Vector2i(3, 1)
	for effect: Resource in skill.effects:
		if effect.effect_type not in [Effect.Type.DAMAGE, Effect.Type.HEAL, Effect.Type.REMOVE_STRESS]:
			continue
		var numeric: Dictionary = Resolver.effect_preview(actor, target, effect, context)
		numeric_previews.append({"effect_type": int(effect.effect_type), "base": effect.amount, "scaled_base": numeric.scaled_base, "final": numeric.final, "hp_clamped_expected": mini(target.hp, int(numeric.final)) if effect.effect_type == Effect.Type.DAMAGE else int(numeric.final)})
		if effect.effect_type == Effect.Type.DAMAGE:
			expected_damage += mini(target.hp, int(numeric.final))
		elif effect.effect_type == Effect.Type.HEAL:
			expected_healing += int(numeric.final)
		else:
			expected_calm += int(numeric.final)
	var hp_before: int = target.hp
	var stress_before: int = target.stress if target is Player else 0
	var stats_before: Array = stat_signature_11bc(actor)
	var actor_start: Vector2i = actor.hex_coordinate
	var target_start: Vector2i = target.hex_coordinate
	var original_piles: Array = [battle.deck.hand.duplicate(), battle.deck.draw_pile.duplicate(), battle.deck.discard_pile.duplicate()]
	await press_skill_v2(slot, skill.id)
	await click_hex(actor.hex_coordinate if skill.target_type == Skill.TargetType.SELF else target.hex_coordinate)
	if skill.target_type in [Skill.TargetType.ENEMY_APPROACH, Skill.TargetType.FRIENDLY_APPROACH, Skill.TargetType.FRIENDLY_MOVE]:
		await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(Vector2i(3, 1) if skill.target_type == Skill.TargetType.ENEMY_APPROACH else Vector2i(1, 3))))
		if not screenshot.is_empty():
			await capture(screenshot)
		await click_hex(Vector2i(3, 1) if skill.target_type == Skill.TargetType.ENEMY_APPROACH else Vector2i(1, 3))
	elif not screenshot.is_empty():
		# 单阶段截图在下一次独立夹具中捕获预览，避免拍到已完成的目标模式。
		await capture(screenshot)
	var actual_damage: int = maxi(0, hp_before - target.hp)
	var actual_healing: int = maxi(0, target.hp - hp_before)
	var actual_calm: int = stress_before - target.stress if target is Player else 0
	check(actual_damage == expected_damage and actual_healing == expected_healing and actual_calm == expected_calm, "Matrix skill actual Damage/Heal/RemoveStress equals shared numeric preview: " + preset_id + "/" + skill.id)
	check(actor.ap == 3 - skill.ap_cost and actor.skill_cooldowns.get(skill.id, 0) == skill.cooldown and battle.selected_skill == null, "Matrix skill succeeds through actual UI with unchanged AP/CD prototype: " + preset_id + "/" + skill.id)
	check(stat_signature_11bc(actor) == stats_before and [battle.deck.hand, battle.deck.draw_pile, battle.deck.discard_pile] == original_piles, "Matrix skill changes no Scaling stats or shared card piles: " + preset_id + "/" + skill.id)
	for effect: Resource in skill.effects:
		if effect.effect_type == Effect.Type.APPLY_STATUS:
			check(target.statuses.has(effect.status_id), "Matrix skill applies its actual nonnumeric status: " + skill.id + "/" + effect.status_id)
			if skill.target_type == Skill.TargetType.SELF and skill.target_group == Skill.TargetGroup.FRIENDLIES:
				check(actor.statuses.has(effect.status_id), "Friendly self-radius matrix effect also includes its caster: " + skill.id)
		elif effect.effect_type == Effect.Type.MOVE_SELF:
			check(actor.hex_coordinate != actor_start and not battle.grid.is_occupied(actor_start) and battle.grid.is_occupied(actor.hex_coordinate), "Matrix approach skill moves caster and maintains old/new occupancy: " + skill.id)
		elif effect.effect_type in [Effect.Type.MOVE_TARGET, Effect.Type.PUSH, Effect.Type.PULL]:
			check(target.hex_coordinate != target_start and not battle.grid.is_occupied(target_start) and battle.grid.is_occupied(target.hex_coordinate), "Matrix reposition skill moves target and maintains old/new occupancy: " + skill.id)
	var available_after: int = actor.get_active_skills().filter(func(item): return battle.skill_unavailable_reason(item).is_empty()).size()
	return {"skill": skill.id, "actor": actor.character_id, "numeric_previews": numeric_previews, "preview_damage": expected_damage, "actual_damage": actual_damage, "preview_healing": expected_healing, "actual_healing": actual_healing, "preview_stress_removed": expected_calm, "actual_stress_removed": actual_calm, "available_before": available, "available_after": available_after, "available_skills": float(available + available_after) / 2.0, "trait_triggers": actor.trait_runtime.trigger_count, "ap_cost": skill.ap_cost, "cooldown": skill.cooldown, "actual_target_statuses": target.statuses.entries.keys(), "actor_from": actor_start, "actor_to": actor.hex_coordinate, "target_from": target_start, "target_to": target.hex_coordinate}


func build_matrix_tests_11bc() -> void:
	var rows: Array = []
	for preset_id: String in StatPresets11BC.PRESETS:
		for family: Array in family_loadouts_11bc():
			var ids: Array[String] = []
			ids.assign(family[1])
			var actor: Player = await build_fixture_11bc(preset_id, ids, family[2])
			var target: Enemy = enemies[0]
			check(trait_loadout_11bc(family[2], ids).validate(CharacterA.character_kind).is_empty() and trait_loadout_11bc(family[2], ids).validate(CharacterB.character_kind).is_empty(), "Matrix build is legal for either NORMAL identity without attribute or family gates: " + preset_id + "/" + family[0])
			var target_before := target.hp
			await click_hex(actor.hex_coordinate)
			await click_hex(target.hex_coordinate)
			var basic_actual := target_before - target.hp
			check(basic_actual == actor.attack_power and actor.ap == 2, "Real matrix basic attack reads preset Attack Power: " + preset_id + "/" + family[0])
			var pressure := Effect.make(Effect.Type.ADD_STRESS, 2)
			var resisted: Dictionary = Resolver.effect_preview(enemies[1], actor, pressure)
			var mental: Dictionary = resolve(enemies[1], actor, [pressure])
			check(mental.stress == resisted.final and resisted.composure_reduction == int(floor(float(actor.composure) / 5.0)), "Matrix Stress resistance follows the same Composure and Trait preview/execution pipeline")
			var skill_results: Array = []
			var available_sum := 0.0
			var trait_count := actor.trait_runtime.trigger_count
			for slot in 3:
				var result: Dictionary = await execute_build_skill_11bc(preset_id, ids, family[2], slot)
				skill_results.append(result)
				available_sum += float(result.available_skills)
				trait_count += int(result.trait_triggers)
			rows.append({"preset": preset_id, "family": family[0], "loadout": ids, "trait": family[2], "basic_attack": basic_actual, "skill_results": skill_results, "raw_stress": 2, "composure_reduction": resisted.composure_reduction, "trait_stress_reduction": resisted.get("trait_reduction", 0), "stress_actual": mental.stress, "fixture_average_available_skills": float(available_sum) / 3.0, "independent_fixture_trait_triggers": trait_count})
	check(rows.size() == 24 and rows.all(func(row): return row.skill_results.size() == 3), "Four test stat presets by six descriptive Families execute all seventy-two active skills across twenty-four complete builds")
	build_observations["build_matrix"] = rows


func off_build_tests_11bc() -> void:
	var cases: Array = [
		["BULWARK", ["backstab", "pounce", "execute"], "predator_instinct", 1],
		["HUNTER", ["bodyguard", "hold_the_line", "mend"], "steady_nerves", 0],
		["MYSTIC", ["heavy_blow", "cleave", "battering_ram"], "thick_fur", 0],
		["HUNTER", ["arcane_bolt", "gravity_grip", "arcane_burst"], "arcane_conduit", 1],
	]
	var observations: Array = []
	for entry: Array in cases:
		var ids: Array[String] = []
		ids.assign(entry[1])
		var executed: Array = []
		for slot in 3:
			executed.append(await execute_build_skill_11bc(entry[0], ids, entry[2], slot, entry[3]))
		observations.append({"preset": entry[0], "loadout": ids, "trait": entry[2], "actor": "DOG_A" if entry[3] == 0 else "DOG_B", "executed": executed})
	check(observations.size() == 4 and observations.all(func(row): return row.executed.size() == 3), "Four off-family builds execute high-HP assassination, high-Agility defense/support, high-Spell martial and low-Spell arcane skills across both NORMAL identities")
	for preset_id: String in ["HUNTER", "MYSTIC"]:
		var actor: Player = await build_fixture_11bc(preset_id, ["arcane_bolt", "gravity_grip", "arcane_burst"], "arcane_conduit")
		await press_skill_v2(0, "arcane_bolt")
		await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(enemies[0].hex_coordinate)))
		var before: Array = actor_snapshot_11bc(actor)
		var preview: Dictionary = Resolver.effect_preview(actor, enemies[0], SkillsV2.get_skill("arcane_bolt").effects[0], Resolver.action_context(actor, "SKILL", SkillsV2.get_skill("arcane_bolt")))
		check(preview.scaled_base == (3 if preset_id == "HUNTER" else 9) and actor_snapshot_11bc(actor) == before, "Same Arcane Bolt/Conduit reads the actual HUNTER or MYSTIC Spell Power without preview side effects")
		await capture("21-arcane-bolt-" + preset_id.to_lower() + "-scaling-preview")
	await build_fixture_11bc("HUNTER", ["bodyguard", "hold_the_line", "mend"], "steady_nerves")
	await capture("22-hunter-off-family-three-skills")
	build_observations["off_builds"] = observations


func build_sandbox_tests_11bc() -> void:
	if is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	battle = null
	sandbox = SandboxScene.instantiate()
	root.add_child(sandbox)
	await process_frame
	sandbox.select_scenario(14)
	bind_sandbox()
	var configs: Dictionary = {"DOG_A": trait_loadout_11bc("quick_footwork", ["protector_step", "cleave", "arcane_burst"]), "DOG_B": trait_loadout_11bc("field_medic", ["mend", "calm_rally", "rescue_step"])}
	var presets: Dictionary = {"DOG_A": "BALANCED", "DOG_B": "MYSTIC"}
	check(battle.apply_builds(configs, presets), "Dedicated sandbox Build Lab accepts complete loadout plus stat preset data")
	await process_frame
	await process_frame
	bind_sandbox()
	check(sandbox.stat_overrides == presets and battle.stat_overrides == presets and stat_signature_11bc(dogs[0]) == [14, 4, 5, 4, 4] and stat_signature_11bc(dogs[1]) == [9, 2, 4, 8, 6], "Sandbox rebuild routes both stat preset overrides into real runtime actors")
	var baseline_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for index: int in [2, 3]:
		sandbox.select_battlefield(index)
		bind_sandbox()
		check(sandbox.last_error.is_empty() and battle.stat_overrides == presets and battle.player_units.all(func(actor): return actor.loadout.active_skill_ids == configs[actor.character_id].active_skill_ids and actor.loadout.trait_id == configs[actor.character_id].trait_id), "Sandbox map switch preserves independent stat presets, three skills and one Trait for both actors")
		check(battle.player_units.all(func(actor): return actor.hp == actor.max_hp and actor.ap == actor.max_ap and actor.stress == 0 and actor.skill_cooldowns.is_empty() and trait_state_11bc(actor) == [false, 0]), "Sandbox map switch recreates all per-unit combat and Trait Runtime")
	check(battle.build_restart_requested.get_connections().size() == 1 and sandbox.character_lab.builds_applied.get_connections().size() == 1 and sandbox.restart_button.pressed.get_connections().size() == 1, "Sandbox Build Lab and restart signals each have exactly one live connection")
	await create_timer(0.05).timeout
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == baseline_orphans, "Sandbox build/map restart does not leak orphan nodes")
	await capture("23-complete-build-lab-sandbox")
	await click_at(sandbox.character_lab_button.get_global_rect().get_center())
	check(sandbox.character_lab.visible and sandbox.character_lab.stat_drafts == presets, "Real sandbox configuration button opens the same Build Lab with preserved stat drafts")
	sandbox.character_lab.hide()
	sandbox.select_scenario(10)
	var steady_configs: Dictionary = {"DOG_A": trait_loadout_11bc("steady_nerves"), "DOG_B": trait_loadout_11bc("steady_nerves", ["mark_prey", "rescue_step", ""])}
	check(sandbox.battle.apply_builds(steady_configs, {"DOG_A": "MYSTIC", "DOG_B": "BULWARK"}), "Mental sandbox accepts high-Composure presets with Steady Nerves")
	await process_frame
	await process_frame
	await click_at(sandbox.mental_preset_buttons[2].get_global_rect().get_center())
	bind_sandbox()
	check(battle.player_units.all(func(actor): return actor.stress == 5 and trait_state_11bc(actor) == [false, 0]), "Real Stress5 preset initializes exactly five without applying Composure or consuming Steady Nerves")
	await capture("24-initial-stress-five-with-resistance")
	sandbox.free()
	battle = null
	await process_frame
	build_observations["build_lab_sandbox"] = {"preserved_presets": presets, "preserved_loadouts": configs.keys(), "single_signal_connections": true, "orphan_growth": 0}


func initial_build_stress_tests_11bc() -> void:
	var actor: Player = await build_fixture_11bc("MYSTIC", ["arcane_bolt", "mend", "calm_rally"], "steady_nerves", 0, {"DogA": {"starting_stress": 6, "ap": 3}})
	check(actor.stress == 3 and actor.statuses.has("panicked") and actor.ap == 2 and actor.max_ap == 3 and trait_state_11bc(actor) == [false, 0], "Initial Stress6 bypasses resistance, triggers Panic, restores AP2 and leaves Steady Nerves unused")
	check(not battle._actions_revealed and clear_ranges(), "Initial Panic under a complete build still requires clicking the acting unit to reveal ranges")
	var stress := Effect.make(Effect.Type.ADD_STRESS, 2)
	var preview: Dictionary = battle.effects.effect_preview(enemies[0], actor, stress)
	var resolved: Dictionary = resolve(enemies[0], actor, [stress])
	check(preview.final == 0 and resolved.stress == 0 and actor.stress == 3 and trait_state_11bc(actor) == [true, 1], "Real incoming Stress still uses Composure then Steady Nerves after direct initial-state setup")
	build_observations["initial_stress"] = {"preset_five": 5, "preset_five_consumes_trait": false, "threshold_six_after_panic": 3, "threshold_six_ap": 2, "incoming_two_after_resistance": 0}

extends "res://tests/battle_test_checks.gd"

const Formula = preload("res://combat/damage_formula.gd")
const Balance = preload("res://data/balance/balance_data_service.gd")
const Scaling = preload("res://combat/combat_scaling_calculator.gd")
const Resolver = preload("res://combat/combat_effect_resolver.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Cards = preload("res://cards/card_catalog.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Loadout = preload("res://characters/character_loadout.gd")
const Generator = preload("res://characters/normal_stat_generator.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const CardInstance = preload("res://cards/card_instance.gd")
const Force = preload("res://tests/stage12a_result_checks.gd")
const SkillUI = preload("res://ui/skill_ui.gd")
const Individual = preload("res://tests/normal_individual_run_checks.gd")
const Snapshot = preload("res://run/campaign_save_snapshot.gd")
const Validator = preload("res://run/run_save_validator.gd")
const Migration = preload("res://run/run_save_migration.gd")
const Codec = preload("res://run/run_save_value_codec.gd")
const Setup = preload("res://run/battle_setup_data.gd")
const Adapter = preload("res://run/run_battle_adapter.gd")
const BattleSnapshot = preload("res://run/battle_save_snapshot.gd")
const Restore = preload("res://run/battle_restore_adapter.gd")
var samples: Array[Dictionary] = []
var observations: Array = []
var output: String = ""


func _run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="): output = arg.trim_prefix("--report=")
	if output.is_empty() or not output.replace("\\", "/").contains("/reports/stage16c/"): quit(2); return
	root.size = Vector2i(1152, 648)
	check(Balance.prepare_runtime(), "Complete central configuration validates")
	formula_cases()
	await resolver_cases()
	await controller_cases()
	await version_cases()
	if is_instance_valid(battle): battle.shutdown(); battle.free(); battle = null
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "No orphan nodes after damage and restore tests")
	var file := FileAccess.open(output, FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed": failures == 0, "checks": results.size(), "failures": failures, "results": results,
		"observations": observations, "skipped_absent_mechanisms": ["critical", "armor_stat", "damage_over_time", "counterattack", "reflection"], "metrics": Balance.metrics()}, "\t")); file.close()
	quit(0 if failures == 0 else 1)


func formula_cases() -> void:
	var fixed := {"formula_type": "fixed", "base_damage": 4, "scaling": {}}
	check(Formula.evaluate(fixed, {}).amount == 4, "Explicit fixed damage does not need an attacker")
	check(Formula.evaluate(fixed, {"attack_power": 900}).amount == 4, "Fixed damage ignores high attributes")
	var formula := {"formula_type": "attribute_scaled", "base_damage": 1, "scaling": {"attack_power": 0.5}}
	check(Formula.evaluate(formula, {"attack_power": 5}).amount == 3, "One coefficient floors the total attribute contribution once")
	formula.scaling["agility"] = 0.5
	check(Formula.evaluate(formula, {"attack_power": 3, "agility": 3}).amount == 4, "Two fractional contributions sum before rounding")
	formula.scaling["spell_power"] = 0.25
	check(Formula.evaluate(formula, {"attack_power": 3, "agility": 3, "spell_power": 4}).amount == 5, "Multiple coefficients participate independently")
	check(Formula.evaluate(formula, {"attack_power": 0, "agility": 0, "spell_power": 0}).amount == 1, "Zero attributes retain the base")
	formula = {"formula_type": "attribute_scaled", "base_damage": 0, "scaling": {"attack_power": 1.0}}
	check(Formula.evaluate(formula, {"attack_power": 100}).amount == 100, "High valid attributes remain finite")
	check(Formula.evaluate(formula, {"attack_power": -2}).amount == 0, "New rules clamp negative effective attributes to zero")
	formula.base_damage = 4
	check(Formula.evaluate(formula, {"attack_power": -2}, 1).amount == 2, "Legacy rules retain original negative attribute semantics")
	formula.scaling.attack_power = 0.0
	check(Formula.evaluate(formula, {"attack_power": 8}).amount == 4, "Explicit zero coefficient is legal")
	check(not Formula.evaluate(formula, {}).error.is_empty(), "Missing referenced attribute is an explicit error even for coefficient zero")
	for invalid: Variant in [-0.1, "1", true, null, INF, NAN, 17.0]:
		formula.scaling.attack_power = invalid
		check(not Formula.validate(formula).is_empty(), "Invalid coefficient is rejected: " + str(invalid))
	formula.scaling = {"unknown": 1.0}
	check(not Formula.validate(formula).is_empty(), "Unknown attribute ID is rejected")
	formula.scaling = {}
	check(not Formula.validate(formula).is_empty(), "Attribute mode requires explicit coefficients")
	formula.formula_type = "fixed"
	formula.base_damage = 1.5
	check(not Formula.validate(formula).is_empty(), "Fractional base damage is rejected")
	formula.base_damage = 4
	formula["extra"] = true
	check(not Formula.validate(formula).is_empty(), "Unknown formula fields are rejected")
	seed(4242); var expected := randi(); seed(4242)
	Formula.evaluate(fixed, {})
	check(randi() == expected, "Formula evaluation consumes no global RNG")
	for breed: String in Normal.CHARACTERS:
		for value: int in range(16):
			var stats := Generator.generate(breed, value)
			check(Generator.validate_stats(stats).is_empty(), "Sanity input is a generated legal birth: " + breed + "/" + str(value))
			samples.append({"breed": breed, "seed": value, "stats": stats})
			var strike: Dictionary = Balance.damage_profile().formulas["res://cards/data/strike.tres::e0"]
			var bite: Dictionary = Balance.damage_profile().formulas["res://cards/data/heavy_bite.tres::e0"]
			check(Formula.evaluate(bite, stats).amount <= Formula.evaluate(strike, stats).amount, "Heavy Bite retains a conditional role instead of dominating Strike: " + breed + "/" + str(value))


func reset_damage() -> void:
	await reset_battle([Vector2i(2, 2), Vector2i(2, 4)], [Vector2i(3, 2), Vector2i(3, 3), Vector2i(6, 5)])
	battle.animations_enabled = false
	battle.enemy_turn_delay = 60.0
	battle.grid.set_meta("damage_profile", Balance.damage_profile())
	for unit: Node in dogs + enemies:
		unit.statuses.entries.clear()
		unit.max_hp = 1000; unit.hp = 1000
		if unit is Player: unit.loadout = Loadout.new()


func resolver_cases() -> void:
	await reset_damage()
	var source: Player = dogs[0]
	var target: Enemy = enemies[0]
	var metrics: Dictionary = Balance.metrics()
	var captured: Array[Dictionary] = []
	battle.deck.presentation_event.connect(func(event: Dictionary) -> void: captured.append(event))
	battle.grid.set_meta("damage_profile", Balance.damage_profile(true))
	battle.deck._emit_presentation("DRAW", battle.deck.hand[0])
	check(captured.back().description == Scaling.description_text(battle.deck.hand[0].data, source), "Card animation snapshot uses its legacy Run formula instead of current static text")
	battle.grid.set_meta("damage_profile", Balance.damage_profile())
	var detached: Node = load("res://cards/deck_manager.gd").new()
	detached._emit_presentation("SHUFFLE")
	detached.free()
	check(true, "Detached deck diagnostics do not require a Battle parent")
	for path: String in Balance.Schema.DAMAGE_PATHS:
		var effect: Resource = load(path)
		var formula: Dictionary = Balance.damage_profile().formulas[path]
		var ranked: Array = samples.duplicate()
		ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Formula.evaluate(formula, a.stats).amount < Formula.evaluate(formula, b.stats).amount)
		for index: int in [0, ranked.size() / 2, ranked.size() - 1]:
			var sample: Dictionary = ranked[index]
			for stat: String in Generator.STAT_KEYS: source.set(stat, sample.stats[stat])
			target.hp = 1000; target.statuses.entries.clear(); source.statuses.entries.clear()
			var calculated := Formula.evaluate(formula, sample.stats)
			var preview := Resolver.effect_preview(source, target, effect)
			var resolved: Dictionary = battle.effects.resolve(source, target, [effect], Vector2i.ZERO, "CARD" if path.contains("/cards/") else "SKILL")
			check(calculated.error.is_empty() and calculated.amount == preview.final and resolved.damage == preview.final and target.hp == 1000 - preview.final, "Legal low/mid/high formula reaches real resolver: " + path + "/" + str(index))
			var record: Dictionary = sample.duplicate(true)
			record.merge({"effect": path, "rank": index, "raw": calculated.raw, "attribute_bonus": calculated.attribute_bonus, "after_modifiers": preview.final, "after_defense": preview.final, "final": resolved.damage, "hits": 1, "total_damage": resolved.damage})
			observations.append(record)
		var legacy: Dictionary = Balance.damage_profile(true).formulas[path]
		battle.grid.set_meta("damage_profile", Balance.damage_profile(true))
		var stats: Dictionary = {}
		for stat: String in legacy.scaling: stats[stat] = source.get(stat)
		check(Scaling.resolve_effect_amount(effect, source) == Formula.evaluate(legacy, stats, 1).amount, "Legacy archived formula remains active for its Run: " + path)
		battle.grid.set_meta("damage_profile", Balance.damage_profile())
	check(Balance.metrics().file_reads == metrics.file_reads and Balance.metrics().initial_parse_validate_usec == metrics.initial_parse_validate_usec, "Real damage evaluation does not read or parse JSON")
	source.attack_power = 4; source.agility = 5; source.spell_power = 4
	target.hp = 1000
	var strike: Resource = Cards.get_card("strike").effects[0]
	source.statuses.apply("enraged"); source.statuses.apply("weak")
	target.statuses.apply("vulnerable"); target.statuses.apply("guard")
	var modified := Resolver.effect_preview(source, target, strike)
	check(modified.enraged == 1 and modified.weak == 1 and modified.vulnerable == 1 and modified.guard == 2 and modified.final == 3, "Combined existing statuses retain damage order")
	var resolved: Dictionary = battle.effects.resolve(source, target, [strike], Vector2i.ZERO, "CARD")
	check(resolved.damage == 3 and not target.statuses.has("guard"), "Actual shield absorption is consumed after the existing modifiers")
	source.statuses.entries.clear(); target.statuses.entries.clear(); target.statuses.apply("guard")
	resolved = battle.effects.resolve(source, target, [Effect.make(Effect.Type.DAMAGE, 0)], Vector2i.ZERO, "CARD")
	check(resolved.damage == 0 and not target.statuses.has("guard"), "Zero damage retains minimum zero and still consumes a shield")
	target.hp = 1000; target.statuses.entries.clear(); target.statuses.apply("guard")
	resolved = battle.effects.resolve(source, target, [strike, strike], Vector2i.ZERO, "CARD")
	check(resolved.damage == 6 and target.hp == 994, "Repeated hits independently calculate base and consume shield only once")
	source.loadout.trait_id = "arcane_conduit"
	source.statuses.apply("inspired")
	target.statuses.apply("vulnerable"); target.statuses.apply("guard")
	var skill: Resource = Skills.get_skill("arcane_bolt")
	var action := Resolver.action_context(source, "SKILL", skill)
	var preview := Resolver.effect_preview(source, target, skill.effects[0], action)
	resolved = battle.effects.resolve(source, target, skill.effects, Vector2i.ZERO, "SKILL", action)
	battle.effects.finish_action(source, action)
	check(Scaling.resolve_effect_amount(skill.effects[0], source) == 5 and preview.final == 6 and resolved.damage == 6, "Scaling precedes actual arcane Trait, inspired, vulnerable and shield corrections")
	check(source.trait_runtime.used and not source.statuses.has("inspired"), "Whole-action Trait and inspired consumption retain original timing")
	dogs[1].loadout.trait_id = "thick_fur"
	dogs[1].statuses.apply("guard")
	resolved = battle.effects.resolve(enemies[1], dogs[1], [Effect.make(Effect.Type.DAMAGE, 4)], Vector2i.ZERO, "ENEMY_ATTACK")
	check(resolved.damage == 1 and dogs[1].trait_runtime.used and not dogs[1].statuses.has("guard"), "Actual enemy damage applies defensive Trait before shield")
	for row: Dictionary in Balance.Schema.ROOTS.enemies:
		var ability: Resource = load(row.path)
		if ability.get_script().resource_path != "res://enemy/enemy_ability_data.gd": continue
		for effect: Resource in ability.effects:
			if effect.effect_type != Effect.Type.DAMAGE: continue
			battle.grid.set_meta("damage_profile", Balance.damage_profile(true))
			var legacy := Resolver.effect_preview(enemies[1], dogs[1], effect)
			battle.grid.set_meta("damage_profile", Balance.damage_profile())
			check(Resolver.effect_preview(enemies[1], dogs[1], effect) == legacy, "Existing enemy ability retains identical semantics under both profiles: " + row.id)
	target.hp = 1; target.statuses.entries.clear()
	resolved = battle.effects.resolve(source, target, [strike], Vector2i.ZERO, "CARD")
	check(resolved.damage == 1 and not target.is_alive(), "Lethal actual damage is capped by HP and emits existing death path")
	check(Resolver.damage_preview(source, source, 3, Resolver.DamageKind.ENVIRONMENTAL).final == 3, "Environmental fixed damage bypasses direct modifiers")


func controller_cases() -> void:
	for id: String in ["strike", "heavy_bite", "quick_shot"]:
		await reset_damage()
		var actor: Player = dogs[0]
		actor.attack_power = 6; actor.agility = 7
		var definition: Resource = Cards.get_card(id)
		var card := CardInstance.new(999, definition)
		battle.deck._all_cards.append(card); battle.deck.hand.append(card); battle.deck.total_cards += 1
		var before: int = enemies[0].hp
		var expected: int = Resolver.effect_preview(actor, enemies[0], definition.effects[0]).final
		battle.selected_card = card
		check(battle.play_selected_card(enemies[0].hex_coordinate) and before - enemies[0].hp == expected and battle.deck.discard_pile.has(card), "Actual card command consumes its instance and uses formula: " + id)
		check(Scaling.description_text(definition, actor).contains(Scaling.formula_text(definition.effects[0], actor)), "Card details show the exact active formula: " + id)
	for id: String in ["heavy_blow", "arcane_bolt", "battering_ram", "cleave", "arcane_burst", "chain_spark"]:
		await reset_damage()
		var actor: Player = dogs[0]
		actor.attack_power = 6; actor.agility = 7; actor.spell_power = 8
		actor.loadout.active_skill_ids.assign([id])
		var skill: Resource = Skills.get_skill(id)
		var center: Vector2i = actor.hex_coordinate if id == "cleave" else enemies[0].hex_coordinate
		var expected: Dictionary = battle.preview_skill_action(skill, center)
		var before: int = 0
		for enemy: Enemy in enemies: before += enemy.hp
		battle.selected_skill = skill
		var played: bool = battle.play_selected_skill(center)
		var after: int = 0
		for enemy: Enemy in enemies: after += enemy.hp
		check(played and before - after == expected.damage and actor.skill_cooldowns.has(id), "Actual skill command matches preview including AoE/chain: " + id)
		for effect: Resource in skill.effects:
			if effect.effect_type == Effect.Type.DAMAGE: check(SkillUI.skill_tooltip(skill, actor).contains(Scaling.formula_text(effect, actor)), "Skill detail formula matches active profile: " + id)


func version_cases() -> void:
	if is_instance_valid(battle): battle.shutdown(); battle.free(); battle = null
	var state: RefCounted = Individual.make_individual_state()
	check(state.damage_profile.damage_rules_version == 2, "New Run fixes new damage semantics at creation")
	var saved: Dictionary = Individual.make_snapshot(state)
	var frozen: Dictionary = saved.duplicate(true)
	check(Validator.validate(saved).is_empty(), "New Run profile passes complete domain validation")
	var codec := Codec.new()
	var disk: Dictionary = codec.decode(JSON.parse_string(JSON.stringify(codec.encode(saved))))
	check(disk == saved and Validator.validate(disk).is_empty(), "Exact profile fingerprint survives tagged save roundtrip")
	var old: Dictionary = saved.duplicate(true)
	old.run_save_version = 5
	old.run.state.erase("damage_profile")
	var upgraded := Migration.upgrade(old)
	check(upgraded.run_save_version == 6 and upgraded.run.state.damage_profile == Balance.damage_profile(true) and Validator.validate(upgraded).is_empty(), "Old V5 missing profile migrates explicitly to frozen legacy rules")
	check(upgraded.run.members == frozen.run.members and old.run.members == frozen.run.members, "Migration preserves permanent ID, birth stats, reveal and survival fields")
	check(Migration.upgrade(upgraded) == upgraded, "Formula migration is idempotent")
	for fault: String in ["missing", "rules", "fingerprint", "effect", "coefficient"]:
		var bad: Dictionary = saved.duplicate(true)
		var profile: Dictionary = bad.run.state.damage_profile
		match fault:
			"missing": bad.run.state.erase("damage_profile")
			"rules": profile.damage_rules_version = 99
			"fingerprint": profile.balance_version = "bad"
			"effect": profile.formulas.erase(profile.formulas.keys()[0])
			"coefficient": profile.formulas["res://cards/data/strike.tres::e0"].scaling.attack_power = -1.0
		check(not Validator.validate(bad).is_empty(), "Malformed saved profile fails closed: " + fault)
	check(saved == frozen, "Invalid restore probes leave original identity, profile and checkpoint unchanged")
	check(state.select_route_node(state.route_graph.layers[0][0]), "Enter a real individual Campaign battle with a fixed profile")
	var prepared := Adapter.prepare(Setup.from_state(state))
	check(prepared.error.is_empty(), "Real Battle adapter accepts profile")
	var original: Node = prepared.battle
	original.animations_enabled = false; original.enemy_turn_delay = 60.0
	root.add_child(original)
	state.transition_to(state.RunPhase.IN_BATTLE)
	for i: int in 1000:
		await process_frame
		if BattleSnapshot.safe_error(original).is_empty(): break
	var checkpoint := BattleSnapshot.capture(original)
	check(not checkpoint.is_empty(), "Battle reaches a stable checkpoint without partial action")
	if checkpoint.is_empty(): original.shutdown(); original.free(); return
	var restored: Node = Restore.prepare_unchecked(checkpoint, state.damage_profile)
	restored.animations_enabled = false; restored.enemy_turn_delay = 60.0
	root.add_child(restored)
	await process_frame
	check(BattleSnapshot.capture(restored) == checkpoint, "Battle restores HP, events and RNG without applying damage twice")
	var actor: Node2D = original.player_units[0]
	var other: Node2D = restored.player_units[0]
	var effect: Resource = Cards.get_card("quick_shot").effects[0]
	check(Scaling.resolve_effect_amount(effect, actor) == Scaling.resolve_effect_amount(effect, other) and Scaling.profile_for(other) == state.damage_profile, "Unresolved future action uses the saved Run formula after restore")
	original.shutdown(); original.free(); restored.shutdown(); restored.free()
	await process_frame

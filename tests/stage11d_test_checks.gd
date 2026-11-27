extends "res://tests/stage11bc_test_checks.gd"

const Profile11D = preload("res://characters/special/special_character_profile_data.gd")
const Rule11D = preload("res://characters/special/special_rule_data.gd")
const RuleCatalog11D = preload("res://characters/special/special_rule_catalog.gd")
const Rules11D = preload("res://characters/special/special_rule_resolver.gd")
const Runtime11D = preload("res://characters/special/special_rule_runtime.gd")
const Initiative11D = preload("res://scripts/initiative_entry.gd")
const Characters11D = preload("res://characters/special/special_character_catalog.gd")
var special_observations: Dictionary = {}


func _run() -> void:
	requested_part = "all"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--part="): requested_part = argument.trim_prefix("--part=")
	if report_dir == "res://../reports/battle-stage5/battle/": report_dir = "res://../reports/battle-stage11d/stage11d/"
	check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir)) == OK, "Stage 11D reports are available")
	root.size = Vector2i(1280, 800)
	if requested_part in ["all", "data", "fixed"]:
		validation_tests()
		fixed_tests_11d()
	if requested_part in ["all", "liability"]:
		await liability_tests_11d()
	if requested_part in ["all", "heavy"]:
		await heavy_tests_11d()
	if requested_part in ["all", "killer"]:
		await killer_tests_11d()
	if requested_part in ["all", "lab"]:
		await special_lab_tests_11d()
	if requested_part not in ["all", "data", "fixed", "liability", "heavy", "killer", "lab"]:
		check(false, "Unknown Stage 11D part: " + requested_part)
	if is_instance_valid(sandbox): sandbox.free()
	elif is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Special fixtures leave zero orphan nodes")
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	write_json_11bc("checks-" + mode + ".json", {"part": requested_part, "checks": results.size(), "failures": failures, "results": results})
	write_json_11bc("observations-" + mode + ".json", special_observations)
	for id: String in ["fixture_massive", "fixture_slow", "fixture_predatory"]:
		RuleCatalog11D.RULES.erase(id)
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)


func synthetic_special_11d() -> Resource:
	var benefit := Rule11D.new()
	benefit.rule_id = "fixture_massive"
	benefit.display_name = "测试推拉免疫"
	benefit.description = "只供规则架构专项使用。"
	benefit.parameters = {"immune_push": true, "immune_pull": true}
	var liability := Rule11D.new()
	liability.rule_id = "fixture_slow"
	liability.display_name = "测试固定负面"
	liability.description = "固定敏捷与移动值。"
	liability.polarity = Rule11D.Polarity.LIABILITY
	liability.rule_type = Rule11D.RuleType.FIXED_STAT_LIABILITY
	liability.parameters = {"agility": 1, "move_range": 1}
	var predatory := Rule11D.new()
	predatory.rule_id = "fixture_predatory"
	predatory.display_name = "测试压力捕食负面"
	predatory.description = "自身回合结束时压力至少 4，则下次自身回合开始前攻击相邻友军。"
	predatory.polarity = Rule11D.Polarity.LIABILITY
	predatory.rule_type = Rule11D.RuleType.STRESS_PREDATORY_RISK
	predatory.parameters = {"stress_threshold": 4}
	RuleCatalog11D.RULES[benefit.rule_id] = benefit
	RuleCatalog11D.RULES[liability.rule_id] = liability
	RuleCatalog11D.RULES[predatory.rule_id] = predatory
	var profile := Profile11D.new()
	profile.special_id = "TEST_SPECIAL"
	profile.display_name = "测试特殊角色"
	profile.description = "固定配置专项，不属于正式角色目录。"
	profile.fixed_skill_ids.assign(["bodyguard", "hold_the_line", "battering_ram"])
	profile.special_rule_ids.assign([benefit.rule_id])
	profile.liability_ids.assign([liability.rule_id, predatory.rule_id])
	var definition := CharacterV2.new()
	definition.character_id = profile.special_id
	definition.display_name = profile.display_name
	definition.character_kind = CharacterV2.CharacterKind.SPECIAL
	definition.special_profile = profile
	definition.stats = CharacterA.stats.duplicate(true)
	definition.stats.agility = 1
	definition.move_range = 1
	definition.default_loadout = make_loadout(profile.fixed_skill_ids)
	return definition


func fixed_tests_11d() -> void:
	var definition := synthetic_special_11d()
	var profile: Resource = definition.special_profile
	check(Rules11D.validate_character(definition).is_empty(), "A valid SPECIAL has one fixed profile and real battle liability")
	check(definition.default_loadout.validate(1, profile).is_empty(), "Fixed three-skill configuration validates independently of NORMAL")
	var changed := make_loadout(["backstab", "hold_the_line", "battering_ram"])
	check(not changed.validate(1, profile).is_empty(), "Fixed kit rejects a different otherwise legal NORMAL skill")
	check(not definition.default_loadout.validate(1).is_empty(), "SPECIAL without its profile is rejected")
	var actor := Player.new()
	actor.character_data = definition
	var other := Player.new()
	other.character_data = definition
	check(actor.get_active_skills().map(func(skill): return skill.id) == profile.fixed_skill_ids, "SPECIAL runtime resolves all three slots from profile")
	check(not actor.try_set_loadout(changed), "Runtime setter rejects fixed kit replacement")
	actor.loadout.active_skill_ids[0] = "backstab"
	check(actor.get_skill_slots()[0].id == "bodyguard", "Modifying a returned array cannot bypass fixed kit")
	actor.loadout.trait_id = "thick_fur"
	check(actor.get_trait() == null, "Fixed empty Trait remains empty when unique rule provides the benefit")
	check(not StatPresets11BC.apply_to_runtime(actor, "HUNTER"), "SPECIAL cannot receive a NORMAL test stat preset")
	check(StatPresets11BC.apply_to_runtime(actor, "") and actor.agility == 1 and actor.move_range_per_ap == 1, "Empty preset leaves actual fixed slow stats intact")
	check(Rules11D.forced_move_immune(actor, Effect.Type.PUSH) and Rules11D.forced_move_immune(actor, Effect.Type.PULL), "Typed rule resolves PUSH and PULL immunity")
	for kind: int in [Effect.Type.MOVE_SELF, Effect.Type.MOVE_TARGET, Effect.Type.DAMAGE]:
		check(not Rules11D.forced_move_immune(actor, kind), "Unique immunity does not affect unrelated effect %d" % kind)
	var metadata := Rules11D.get_rule_metadata(actor)
	metadata[0].parameters.immune_push = false
	check(Rules11D.forced_move_immune(actor, Effect.Type.PUSH), "Public rule metadata is an isolated copy")
	actor.special_rule_runtime.frenzy_armed = true
	actor.special_rule_runtime.trigger_counts["test"] = 1
	check(not other.special_rule_runtime.frenzy_armed and other.special_rule_runtime.trigger_counts.is_empty(), "Rule Runtime is never shared between units")
	actor.special_rule_runtime.reset()
	check(not actor.special_rule_runtime.frenzy_armed and actor.special_rule_runtime.trigger_counts.is_empty(), "Rule Runtime reset clears all temporary state")
	var missing := definition.duplicate(true)
	missing.special_profile = null
	check(not Rules11D.validate_character(missing).is_empty(), "SPECIAL definition without Profile cannot enter battle")
	missing = definition.duplicate(true)
	missing.move_range = 2
	check(not Rules11D.validate_character(missing).is_empty(), "Declared fixed movement liability must match the real stat")
	missing = definition.duplicate(true)
	missing.special_profile.persistence_policy = Profile11D.PersistencePolicy.PERSISTENT_ROSTER
	check(not Rules11D.validate_character(missing).is_empty(), "PERSISTENT_ROSTER is not implemented for current SPECIAL")
	check(SkillsV2.SKILLS.size() == 36 and TraitCatalog11BC.TRAITS.size() == 16, "Fixed architecture preserves the current NORMAL libraries")
	actor.free()
	other.free()
	RuleCatalog11D.RULES.erase("fixture_massive")
	RuleCatalog11D.RULES.erase("fixture_slow")
	RuleCatalog11D.RULES.erase("fixture_predatory")


func liability_fixture_11d(third_ally: bool = false, ally_trait: String = "", third_max_hp: int = 12, definition: Resource = null) -> Player:
	if is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	battle = BattleScene.instantiate()
	use_legacy_enemy_fixture(battle)
	var grid: Node = battle.get_node("HexGrid")
	grid.battlefield_data = null
	grid.obstacle_hexes.clear()
	battle.use_map_spawns = false
	battle.debug_events = false
	battle.debug_fixed_seed = 42
	battle.enemy_turn_delay = 60.0
	var owner: Player = grid.get_node("DogA")
	owner.character_data = definition if definition != null else synthetic_special_11d()
	owner.hex_coordinate = Vector2i(2, 2)
	var ally: Player = grid.get_node("DogB")
	ally.hex_coordinate = Vector2i(2, 3)
	if not ally_trait.is_empty():
		battle.loadout_overrides = {"DOG_B": trait_loadout_11bc(ally_trait)}
	if third_ally:
		var third := Player.new()
		third.name = "DogC"
		var normal_definition_before := definition_signature_v2(CharacterB)
		var friend_definition := CharacterB.duplicate(true)
		friend_definition.stats = CharacterB.stats.duplicate(true)
		friend_definition.character_id = "TEST_FRIEND_C"
		friend_definition.display_name = "测试友军 C"
		friend_definition.stats.max_hp = third_max_hp
		check(friend_definition.stats != CharacterB.stats and definition_signature_v2(CharacterB) == normal_definition_before, "Third friend fixture owns isolated Stats without modifying the formal NORMAL definition")
		third.character_data = friend_definition
		third.hex_coordinate = Vector2i(3, 2)
		grid.add_child(third)
	var positions: Array[Vector2i] = [Vector2i(8, 0), Vector2i(8, 6), Vector2i(7, 6)]
	for index: int in 3:
		grid.get_node("Enemy" + ["A", "B", "C"][index]).hex_coordinate = positions[index]
	diagnostics = Diagnostics.new()
	battle.combat_event.connect(diagnostics.record)
	root.add_child(battle)
	current_scene = battle
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)
	await process_frame
	await process_frame
	force_actor_turn_11d(owner)
	check(battle.current_acting_unit == owner and owner.agility == owner.character_data.stats.agility and owner.move_range_per_ap == owner.character_data.move_range, "SPECIAL fixture starts without changing fixed stats to manipulate initiative")
	return owner


func prototype_fixture_11d(definition: Resource) -> Player:
	return await liability_fixture_11d(false, "", 12, definition)


func force_actor_turn_11d(owner: Player, following: Array = []) -> void:
	for actor: Node2D in battle.player_units + battle.enemy_units:
		actor.set_acting(false)
	battle._clear_selection()
	battle.initiative_queue.clear()
	battle.initiative_queue.append(Initiative11D.new(owner, 1))
	var remaining: Array = following if not following.is_empty() else battle.player_units + battle.enemy_units
	for actor: Node2D in remaining:
		if actor != owner:
			battle.initiative_queue.append(Initiative11D.new(actor, 1))
	battle.current_turn_index = 0
	battle.battle_state = Battle.BattleState.TURN_TRANSITION
	battle.start_current_unit_turn()


func predatory_state_snapshot_11d(actor: Player) -> Array:
	var runtime: Resource = actor.character_data.special_profile
	return [actor.hp, actor.ap, actor.stress, actor.skill_cooldowns.duplicate(true), actor.statuses.entries.duplicate(true),
		actor.trait_runtime.used, actor.trait_runtime.trigger_count, actor.special_rule_runtime.predatory_state,
		actor.special_rule_runtime.frenzy_armed, actor.special_rule_runtime.initialized_risk,
		actor.special_rule_runtime.trigger_counts.duplicate(true), runtime.fixed_skill_ids.duplicate(), runtime.liability_ids.duplicate()]


func liability_preview_snapshot_11d() -> Dictionary:
	return {"units": battle.player_units.map(func(actor):
		return [actor.hp, actor.ap, actor.stress, actor.skill_cooldowns.duplicate(true), actor.statuses.entries.duplicate(true),
			actor.trait_runtime.used, actor.trait_runtime.trigger_count, actor.special_rule_runtime.predatory_state,
			actor.special_rule_runtime.frenzy_armed, actor.special_rule_runtime.trigger_counts.duplicate(true)]),
		"events": diagnostics.events.duplicate(true), "occupied": occupied_hexes().duplicate(), "last_action": battle.last_action}


func special_metric_11d(name: String, special_id: String = "TEST_SPECIAL") -> int:
	return int(diagnostics.special_metrics.get(special_id, {}).get(name, 0))


func liability_tests_11d() -> void:
	await predatory_state_tests_11d()
	await predatory_preview_tests_11d()
	await predatory_resolution_tests_11d()
	await predatory_target_tests_11d()
	await predatory_controller_tests_11d()
	await predatory_friendly_death_tests_11d()
	special_observations["liability_architecture"] = {"rule": "STRESS_PREDATORY_RISK", "threshold": 4,
		"deterministic": true, "strike_source": "LIABILITY_PREDATORY", "normal_libraries": [SkillsV2.SKILLS.size(), TraitCatalog11BC.TRAITS.size()],
		"prototype_resources_created": false, "food_system_created": false, "last_fixture_metrics": diagnostics.special_metrics.duplicate(true)}


func predatory_state_tests_11d() -> void:
	var owner: Player = await liability_fixture_11d()
	var ally: Player = dogs[1]
	var hp_before := ally.hp
	for stress: int in [0, 3, 4, 5]:
		owner.stress = stress
		Rules11D.sync_predatory_state(owner, battle)
		var expected: int = Runtime11D.PredatoryState.SAFE if stress < 4 else Runtime11D.PredatoryState.AT_RISK
		check(owner.special_rule_runtime.predatory_state == expected and not owner.special_rule_runtime.frenzy_armed and ally.hp == hp_before, "Stress %d updates public SAFE/RISK state without an immediate attack" % stress)
	owner.stress = 4
	Rules11D.on_own_turn_end(owner, battle)
	check(owner.special_rule_runtime.predatory_state == Runtime11D.PredatoryState.ARMED and owner.special_rule_runtime.frenzy_armed and ally.hp == hp_before, "Owner Turn End arms the next turn without dealing damage")
	Rules11D.on_own_turn_end(owner, battle)
	check(special_metric_11d("predatory_armed_count") == 1, "Repeated Owner Turn End cannot double-count an existing ARM")
	owner.remove_stress(1)
	Rules11D.sync_predatory_state(owner, battle)
	check(owner.stress == 3 and not owner.special_rule_runtime.frenzy_armed and owner.special_rule_runtime.predatory_state == Runtime11D.PredatoryState.SAFE, "Recovery below threshold immediately cancels ARMED")
	check(special_metric_11d("frenzy_cancelled_by_stress_recovery") == 1, "Stress recovery records one explicit cancellation")
	owner.stress = 4
	Rules11D.sync_predatory_state(owner, battle)
	owner.ap = 0
	owner.skill_cooldowns["bodyguard"] = 2
	Rules11D.on_own_turn_start(owner, battle)
	check(ally.hp == hp_before and owner.ap == 0 and owner.skill_cooldowns.bodyguard == 2 and not owner.special_rule_runtime.frenzy_armed, "Risk at Turn Start without a preceding ARM never attacks")
	check(Rules11D.find_rule(owner, Rule11D.RuleType.STRESS_PREDATORY_RISK) != null and Rules11D.find_rule(ally, Rule11D.RuleType.STRESS_PREDATORY_RISK) == null, "Typed rule lookup leaves NORMAL allies outside the liability state machine")


func predatory_preview_tests_11d() -> void:
	var owner: Player = await liability_fixture_11d(false, "thick_fur")
	var ally: Player = dogs[1]
	owner.stress = 5
	owner.statuses.apply("weak")
	ally.statuses.apply("guard")
	Rules11D.on_own_turn_end(owner, battle)
	owner.ap = 0
	owner.skill_cooldowns["bodyguard"] = 2
	var before := liability_preview_snapshot_11d()
	var preview: Dictionary = {}
	for count: int in 20:
		preview = Rules11D.predatory_preview(owner, battle)
	check(preview.target_id == String(ally.name) and preview.target_name == ally.display_name and preview.expected_damage == 0 and preview.armed and preview.state == Runtime11D.PredatoryState.ARMED, "Preview publishes stable friend ID, visible name, state and exact zero direct damage")
	check(liability_preview_snapshot_11d() == before, "Twenty previews mutate no HP/AP/Stress/CD, Guard, Thick Fur, Runtime, occupancy or log")
	check(not preview.values().any(func(value): return value is Node), "Preview retains stable identifiers instead of a target Node reference")
	var state_before := predatory_state_snapshot_11d(owner)
	Rules11D.predatory_preview(owner, battle)
	check(predatory_state_snapshot_11d(owner) == state_before, "Preview never writes profile or fixed kit metadata")


func predatory_resolution_tests_11d() -> void:
	var owner: Player = await liability_fixture_11d()
	var ally: Player = dogs[1]
	owner.stress = 5
	owner.statuses.apply("panicked")
	Rules11D.on_own_turn_end(owner, battle)
	owner.ap = 0
	owner.skill_cooldowns["bodyguard"] = 2
	var hp_before := ally.hp
	var preview: Dictionary = Rules11D.predatory_preview(owner, battle)
	Rules11D.on_own_turn_start(owner, battle)
	check(hp_before - ally.hp == preview.expected_damage and preview.expected_damage == owner.attack_power, "Legal liability strike reuses current Attack and matches DIRECT preview")
	check(owner.ap == 0 and owner.skill_cooldowns.bodyguard == 2, "Predatory Strike spends no AP and starts no skill cooldown")
	check(owner.stress == 3 and owner.statuses.has("panicked") and not owner.special_rule_runtime.frenzy_armed and owner.special_rule_runtime.predatory_state == Runtime11D.PredatoryState.SAFE, "Legal attempt removes two Stress and preserves Panicked while clearing ARMED")
	check(special_metric_11d("predatory_strike_count") == 1 and special_metric_11d("predatory_friendly_damage") == hp_before - ally.hp and special_metric_11d("special_rule_trigger_count") == 1, "Strike and friendly damage are recorded as separate special metrics")
	check(diagnostics.events.any(func(event): return event.kind == "EFFECT" and event.get("source_type", "") == "LIABILITY_PREDATORY" and event.get("damage_kind", -1) == Resolver.DamageKind.DIRECT), "Actual direct damage log identifies its liability source")
	check(diagnostics.events.any(func(event): return event.kind == "PREDATORY_STRIKE" and event.get("attempted", false) and event.get("target_id", "") == String(ally.name)), "Player-readable strike attempt log names the selected friend")
	check(diagnostics.normal_attacks == 0 and diagnostics.damage_basic == 0 and diagnostics.damage_skills == 0, "Liability damage is not counted as a player basic attack or active skill")
	Rules11D.on_own_turn_start(owner, battle)
	check(ally.hp == hp_before - int(preview.expected_damage) and special_metric_11d("predatory_strike_count") == 1, "Repeated Turn Start cannot strike twice from the same ARM")
	owner = await liability_fixture_11d(false, "thick_fur")
	ally = dogs[1]
	owner.stress = 4
	owner.statuses.apply("weak")
	ally.statuses.apply("guard")
	Rules11D.on_own_turn_end(owner, battle)
	hp_before = ally.hp
	Rules11D.on_own_turn_start(owner, battle)
	check(ally.hp == hp_before and not ally.statuses.has("guard") and ally.trait_runtime.used and ally.trait_runtime.trigger_count == 1, "Zero final damage still executes the DIRECT Guard and Thick Fur pipeline")
	check(owner.stress == 2 and not owner.special_rule_runtime.frenzy_armed and special_metric_11d("predatory_strike_count") == 1 and special_metric_11d("predatory_friendly_damage") == 0, "Legal zero-damage attempt counts once and removes two Stress")
	owner = await liability_fixture_11d(false, "thick_fur")
	ally = dogs[1]
	owner.stress = 4
	owner.statuses.apply("enraged")
	owner.statuses.apply("weak")
	ally.statuses.apply("vulnerable")
	ally.statuses.apply("guard")
	Rules11D.on_own_turn_end(owner, battle)
	hp_before = ally.hp
	preview = Rules11D.predatory_preview(owner, battle)
	Rules11D.on_own_turn_start(owner, battle)
	check(preview.expected_damage == 2 and hp_before - ally.hp == 2, "Liability preview and execution reuse Enraged/Weak/Vulnerable, Thick Fur and Guard modifiers")
	owner = await liability_fixture_11d()
	ally = dogs[1]
	battle._move_actor(ally, Vector2i(5, 5))
	owner.stress = 4
	Rules11D.on_own_turn_end(owner, battle)
	hp_before = ally.hp
	preview = Rules11D.predatory_preview(owner, battle)
	Rules11D.on_own_turn_start(owner, battle)
	check(preview.target_id.is_empty() and ally.hp == hp_before and owner.stress == 4 and not owner.special_rule_runtime.frenzy_armed, "No adjacent living friend clears ARM without attack or Stress relief")
	check(special_metric_11d("predatory_strike_count") == 0 and diagnostics.events.any(func(event): return event.kind == "PREDATORY_STRIKE" and not event.get("attempted", true)), "No-target resolution records cancellation without inventing an attack")


func predatory_target_tests_11d() -> void:
	var owner: Player = await liability_fixture_11d(true)
	var ally_b: Player = battle.get_node("HexGrid/DogB")
	var ally_c: Player = battle.get_node("HexGrid/DogC")
	owner.stress = 4
	Rules11D.on_own_turn_end(owner, battle)
	ally_b.hp = 5
	ally_c.hp = 7
	check(Rules11D.predatory_preview(owner, battle).target_id == "DogC", "Target priority uses lowest HP ratio before lowest absolute HP")
	ally_b.hp = 4
	ally_c.hp = 6
	check(Rules11D.predatory_preview(owner, battle).target_id == "DogB", "Equal HP ratios use lowest absolute HP")
	ally_b.hp = 5
	ally_c.hp = 7
	battle._move_actor(ally_c, Vector2i(5, 5))
	var hp_before_b := ally_b.hp
	var hp_before_c := ally_c.hp
	Rules11D.on_own_turn_start(owner, battle)
	check(ally_b.hp == hp_before_b - owner.attack_power and ally_c.hp == hp_before_c, "Turn Start reselects the current adjacent target after a previously previewed friend moves")
	owner = await liability_fixture_11d(true, "", 8)
	ally_b = battle.get_node("HexGrid/DogB")
	ally_c = battle.get_node("HexGrid/DogC")
	owner.stress = 4
	Rules11D.on_own_turn_end(owner, battle)
	ally_b.hp = 6
	ally_c.hp = 6
	ally_b.stable_order = 99
	ally_c.stable_order = 0
	check(Rules11D.predatory_preview(owner, battle).target_id == "DogB", "Equal ratio and HP use stable unit ID, independent of initiative tie order")
	battle.player_units.reverse()
	check(Rules11D.predatory_preview(owner, battle).target_id == "DogB", "Reversing the unit array never changes the stable target tie break")
	ally_b.take_damage(99)
	check(Rules11D.predatory_preview(owner, battle).target_id == "DogC", "Dead friends are removed from potential targets before resolution")


func predatory_controller_tests_11d() -> void:
	var owner: Player = await liability_fixture_11d()
	var ally: Player = dogs[1]
	owner.stress = 4
	Rules11D.sync_predatory_state(owner, battle)
	var hp_before := ally.hp
	battle.end_current_unit_turn()
	check(owner.special_rule_runtime.frenzy_armed and ally.hp == hp_before, "Actual controller Turn End arms after owner status settlement")
	await process_frame
	await process_frame
	check(battle.current_acting_unit == ally and ally.hp == hp_before and owner.special_rule_runtime.frenzy_armed, "Following ally turn exposes a management window before the next owner turn")
	owner.statuses.apply("panicked")
	owner.ap = 0
	owner.skill_cooldowns["bodyguard"] = 2
	force_actor_turn_11d(owner)
	check(ally.hp == hp_before - owner.attack_power and owner.stress == 2, "Controller resolves a legal strike while owner AP is zero before normal restoration")
	check(owner.ap == 2 and owner.statuses.has("panicked") and owner.skill_cooldowns.bodyguard == 1 and battle.selected_unit == owner, "Liability preserves Panic and normal once-per-turn AP/CD restoration before granting control")
	var strikes: Array = diagnostics.events.filter(func(event): return event.kind == "PREDATORY_STRIKE" and event.get("attempted", false))
	var last_strike: Dictionary = strikes.back() if not strikes.is_empty() else {}
	var starts: Array = diagnostics.events.filter(func(event): return event.kind == "TURN_START" and event.get("unit", {}).get("id", "") == "DogA" and event.turn == battle.turn_serial)
	check(not last_strike.is_empty() and not starts.is_empty() and diagnostics.events.find(last_strike) < diagnostics.events.find(starts[0]), "Strike log precedes the owner TURN_START event and player control")
	check(special_metric_11d("special_character_turns") > 0, "Controller records SPECIAL turns through dedicated diagnostics")
	owner = await liability_fixture_11d()
	ally = dogs[1]
	owner.stress = 4
	Rules11D.on_own_turn_end(owner, battle)
	battle.effects.resolve(ally, owner, [Effect.make(Effect.Type.REMOVE_STRESS, 1)], Vector2i.ZERO, "SKILL")
	check(not owner.special_rule_runtime.frenzy_armed and special_metric_11d("frenzy_cancelled_by_stress_recovery") == 1, "Real RemoveStress effect cancels ARM through the ordinary stress hook")
	hp_before = ally.hp
	force_actor_turn_11d(owner)
	check(ally.hp == hp_before and owner.stress == 3 and battle.selected_unit == owner, "Controller grants the recovered owner normal control without a cancelled strike")


func predatory_friendly_death_tests_11d() -> void:
	var owner: Player = await liability_fixture_11d(true)
	var victim: Player = battle.get_node("HexGrid/DogB")
	var survivor: Player = battle.get_node("HexGrid/DogC")
	victim.hp = 1
	owner.stress = 4
	Rules11D.on_own_turn_end(owner, battle)
	var victim_hex := victim.hex_coordinate
	force_actor_turn_11d(owner, [victim, survivor, enemies[0]])
	check(not victim.is_alive() and not battle.player_units.has(victim) and not battle.grid.is_occupied(victim_hex) and battle.get_player_at(victim_hex) == null, "Lethal friendly strike clears HP, player list and occupancy through normal death handling")
	check(battle.initiative_queue[1].completed and special_metric_11d("predatory_friendly_kill") == 1, "Friendly death closes its pending initiative entry and records one friendly kill")
	check(diagnostics.events.filter(func(event): return event.kind == "DEATH" and event.get("unit", {}).get("id", "") == "DogB").size() == 1, "Friendly death event is emitted exactly once")
	check(battle.current_acting_unit == owner and battle.selected_unit == owner and battle._can_player_act(), "Surviving owner receives control only after friendly death has completed")
	battle.current_acting_unit = victim
	check(not battle._can_player_act(), "A dead friendly unit cannot receive player actions")
	battle.current_acting_unit = owner
	battle.end_current_unit_turn()
	await process_frame
	await process_frame
	check(battle.current_acting_unit == survivor and battle.selected_unit == survivor, "Initiative advances past the dead friend to the next living player")
	battle.battle_state = Battle.BattleState.ROUND_START
	battle.build_initiative_queue()
	check(not battle.initiative_queue.any(func(entry): return entry.unit == victim), "Future round queues never reintroduce a dead friend")
	check(Rules11D.validate_character(owner.character_data).is_empty() and owner.character_data.special_profile.persistence_policy == Profile11D.PersistencePolicy.RUN_BOUND and RuleCatalog11D.get_rule("fixture_predatory").parameters == {"stress_threshold": 4}, "Liability and friendly death never write battle state into Profile or RuleData")


func heavy_tests_11d() -> void:
	var definition: Resource = Characters11D.get_character("HEAVY_MASTIFF")
	var profile: Resource = Characters11D.get_profile("HEAVY_MASTIFF")
	check(definition != null and profile != null and Characters11D.validate_all().is_empty(), "Formal Heavy character and Profile resolve through a validated SPECIAL catalog")
	check(stat_signature_11bc(definition.stats) == [50, 5, 1, 0, 8] and [definition.max_ap, definition.move_range, definition.attack_range, definition.attack_ap_cost] == [3, 1, 1, 1], "Heavy prototype preserves HP50 Attack5 Agility1 Spell0 Composure8 AP3 Move1 Range1 Cost1")
	check(profile.fixed_skill_ids == ["bodyguard", "hold_the_line", "battering_ram"] and profile.fixed_trait_id.is_empty() and profile.persistence_policy == Profile11D.PersistencePolicy.RUN_BOUND, "Heavy kit is three fixed tank skills, unique Massive Frame and RUN_BOUND")
	var food: Resource = RuleCatalog11D.get_rule("heavy_appetite")
	check(food != null and food.scope == Rule11D.Scope.RUN and food.polarity == Rule11D.Polarity.LIABILITY and food.parameters.food_consumption_multiplier == 3.0, "Heavy Appetite is a public RUN liability with Food multiplier 3")
	check(profile.description.contains("Run系统接入后生效") and food.description.contains("Run系统接入后生效"), "Future Food liability explicitly says when its metadata becomes effective")
	var definition_before := definition_signature_v2(definition)
	var profile_before: Array = [profile.fixed_skill_ids.duplicate(), profile.fixed_trait_id, profile.special_rule_ids.duplicate(), profile.liability_ids.duplicate(), profile.acquisition_policy, profile.persistence_policy, profile.unlock_key]
	var owner: Player = await prototype_fixture_11d(definition)
	check(stat_signature_11bc(owner) == [50, 5, 1, 0, 8] and owner.hp == 50 and owner.ap == 3 and owner.get_trait() == null, "Real battle initializes Heavy directly from its shared immutable prototype")
	check(not owner.try_set_loadout(make_loadout(["backstab", "pounce", "execute"])) and not StatPresets11BC.apply_to_runtime(owner, "HUNTER"), "Heavy rejects an alternate kit and NORMAL stat preset")
	check(owner.get_active_skills().map(func(skill): return skill.id) == profile.fixed_skill_ids and stat_signature_11bc(owner) == [50, 5, 1, 0, 8], "Rejected configuration leaves actual Heavy skills and stats intact")
	var names: Array = owner.get_property_list().map(func(property): return property.name)
	check(not names.has("battle_food") and not names.has("food") and not names.has("hunger"), "Food metadata creates no fake battle Food or Hunger runtime")
	await capture("01-heavy-stats")
	battle.select_skill(SkillsV2.get_skill("bodyguard"))
	check(battle.skill_ui.buttons.size() == 3 and battle.selected_skill.id == "bodyguard", "Heavy exposes exactly its three fixed skill buttons")
	await capture("02-heavy-fixed-kit")
	battle.cancel_skill_targeting()
	owner.stress = 0
	var preview: Dictionary = owner.preview_stress(2)
	var incoming: Dictionary = battle.effects.resolve(enemies[0], owner, [Effect.make(Effect.Type.ADD_STRESS, 2)], Vector2i.ZERO, "ENEMY_ABILITY")
	check(preview.composure_reduction == 1 and preview.applied == 1 and incoming.stress == 1 and owner.stress == 1, "Heavy Composure8 reuses ordinary incoming Stress reduction by one")
	battle.last_action = profile.description
	battle._update_ui()
	await capture("06-heavy-run-liability-metadata")
	await heavy_movement_tests_11d(definition)
	await heavy_immunity_tests_11d(definition)
	await heavy_hook_tests_11d(definition)
	await heavy_fixed_skill_tests_11d(definition)
	check(definition_signature_v2(definition) == definition_before and [profile.fixed_skill_ids, profile.fixed_trait_id, profile.special_rule_ids, profile.liability_ids, profile.acquisition_policy, profile.persistence_policy, profile.unlock_key] == profile_before and food.parameters == {"food_consumption_multiplier": 3.0}, "Heavy movement, skills, damage and immunity never mutate prototype or RUN metadata")
	check(SkillsV2.SKILLS.size() == 36 and TraitCatalog11BC.TRAITS.size() == 16, "Heavy does not enter or expand NORMAL Skill/Trait equipment libraries")
	special_observations["heavy_mastiff"] = {"stats": [50, 5, 1, 0, 8], "ap": 3, "move": 1,
		"fixed_kit": profile.fixed_skill_ids.duplicate(), "persistence": "RUN_BOUND", "food_multiplier": 3.0,
		"food_runtime_implemented": false, "immunity": ["PUSH", "PULL"], "normal_active_movement_legal": true,
		"screenshot_prefixes": ["01-heavy-stats", "02-heavy-fixed-kit", "03-heavy-massive-frame-preview", "04-heavy-hook-immune", "05-heavy-damage-push-immune", "06-heavy-run-liability-metadata", "07-heavy-battering-ram", "08-heavy-move-one"]}


func heavy_movement_tests_11d(definition: Resource) -> void:
	var owner: Player = await prototype_fixture_11d(definition)
	var origin := owner.hex_coordinate
	await click_hex(origin)
	check(battle.movement_range.has(Vector2i(1, 2)) and not battle.movement_range.has(Vector2i(0, 2)), "Heavy Basic Move publishes exactly a one-step budget")
	await click_hex(Vector2i(0, 2))
	check(owner.hex_coordinate == origin and owner.ap == 3, "Attempting a two-step Basic Move cannot move Heavy or spend AP")
	await click_hex(Vector2i(1, 2))
	check(owner.hex_coordinate == Vector2i(1, 2) and owner.ap == 2 and not battle.grid.is_occupied(origin), "Legal one-step Basic Move spends exactly one AP and releases old occupancy")
	await capture("08-heavy-move-one")
	special_observations["heavy_movement_metrics"] = diagnostics.export_data()
	owner = await prototype_fixture_11d(definition)
	var move_self: Resource = Effect.make(Effect.Type.MOVE_SELF)
	var moved: Dictionary = battle.effects.resolve(owner, owner, [move_self], Vector2i(1, 2), "SKILL")
	check(not moved.movement.is_empty() and owner.hex_coordinate == Vector2i(1, 2), "Massive Frame permits legal MOVE_SELF effects")
	var move_target: Resource = Effect.make(Effect.Type.MOVE_TARGET)
	moved = battle.effects.resolve(dogs[1], owner, [move_target], Vector2i(1, 3), "SKILL")
	check(not moved.movement.is_empty() and owner.hex_coordinate == Vector2i(1, 3), "Massive Frame permits legal MOVE_TARGET effects")
	owner = await prototype_fixture_11d(definition)
	var ally: Player = dogs[1]
	owner.statuses.apply("rooted")
	await click_hex(owner.hex_coordinate)
	await click_hex(Vector2i(1, 2))
	check(owner.statuses.has("rooted") and owner.hex_coordinate == Vector2i(2, 2) and owner.ap == 3 and battle.movement_range.is_empty(), "Massive Frame does not prevent Rooted or bypass its Basic Move prohibition")
	force_actor_turn_11d(ally)
	var rescue: Skill = SkillsV2.get_skill("rescue_step")
	check(not battle.get_valid_skill_targets(rescue).has(owner.hex_coordinate), "Rooted Heavy is not a legal Rescue Step target")
	battle.select_skill(rescue)
	check(not battle.play_selected_skill(owner.hex_coordinate) and ally.ap == 3 and ally.skill_cooldowns.is_empty(), "Attempting to rescue Rooted Heavy consumes no AP or cooldown")
	owner.statuses.remove("rooted")
	battle.cancel_skill_targeting()
	battle.select_skill(rescue)
	battle.play_selected_skill(owner.hex_coordinate)
	check(battle.skill_target_unit == owner and battle.get_rescue_destinations().has(Vector2i(1, 2)), "Unrooted Heavy participates in ordinary two-stage Rescue Step targeting")
	check(battle.play_selected_skill(Vector2i(1, 2)) and owner.hex_coordinate == Vector2i(1, 2) and ally.ap == 2 and ally.skill_cooldowns.rescue_step == 2, "Actual Rescue Step moves Heavy and pays the existing NORMAL AP/CD cost")


func heavy_immunity_tests_11d(definition: Resource) -> void:
	var owner: Player = await prototype_fixture_11d(definition)
	var attacker: Enemy = enemies[0]
	battle._move_actor(attacker, Vector2i(1, 2))
	var origin := owner.hex_coordinate
	var counts_before := special_metric_11d("forced_move_immunity_count", "HEAVY_MASTIFF")
	for kind: int in [Effect.Type.PUSH, Effect.Type.PULL]:
		check(not battle.effects.can_force(attacker, owner, 1, kind == Effect.Type.PULL), "Forced-move legality exposes Heavy immunity for effect %d" % kind)
	check(special_metric_11d("forced_move_immunity_count", "HEAVY_MASTIFF") == counts_before, "Immunity legality checks never count a trigger or alter Runtime")
	for kind: int in [Effect.Type.PUSH, Effect.Type.PULL]:
		var resolved: Dictionary = battle.effects.resolve(attacker, owner, [Effect.make(kind)], Vector2i.ZERO, "ENEMY_ABILITY")
		check(resolved.movement.is_empty() and owner.hex_coordinate == origin and not resolved.effects[0].success and resolved.effects[0].reason == "forced_move_immune", "Actual effect %d is prevented by typed immunity with an explicit failure reason" % kind)
	check(owner.hp == 50 and special_metric_11d("forced_move_immunity_count", "HEAVY_MASTIFF") == counts_before + 2, "PUSH and PULL prevention leave HP intact and count only actual attempts")
	var resolved: Dictionary = battle.effects.resolve(attacker, owner, [Effect.make(Effect.Type.DAMAGE, 3), Effect.make(Effect.Type.PUSH)], Vector2i.ZERO, "ENEMY_ABILITY")
	check(resolved.damage == 3 and owner.hp == 47 and owner.hex_coordinate == origin and resolved.effects[0].success and not resolved.effects[1].success, "Damage plus Push resolves direct HP damage even when Heavy cannot move")
	battle.last_action = "重型獒犬受到 3 点伤害；推开免疫，位置保持不变。"
	battle._update_ui()
	await capture("05-heavy-damage-push-immune")
	var ally: Player = dogs[1]
	battle._move_actor(attacker, Vector2i(1, 3))
	resolved = battle.effects.resolve(attacker, ally, [Effect.make(Effect.Type.PUSH)], Vector2i.ZERO, "ENEMY_ABILITY")
	check(not resolved.movement.is_empty() and ally.hex_coordinate == Vector2i(3, 3), "An adjacent NORMAL ally retains ordinary PUSH behavior")
	special_observations["heavy_forced_movement"] = {"heavy_hp_after_composite": owner.hp, "normal_push_destination": [ally.hex_coordinate.x, ally.hex_coordinate.y], "metrics": diagnostics.special_metrics.duplicate(true)}


func heavy_hook_tests_11d(definition: Resource) -> void:
	var owner: Player = await prototype_fixture_11d(definition)
	var warden: Enemy = configure_enemy(0, "chain_warden")
	battle._move_actor(warden, Vector2i(5, 2))
	battle._move_actor(dogs[1], Vector2i(0, 6))
	var hook: Resource = battle.enemy_actions.find_ability(warden, "hook")
	check(battle.enemy_actions.invalid_reason(warden, hook, owner).is_empty(), "Pure Hook remains a legal telegraphed attempt against an immune Heavy")
	var before := owner.hp
	var origin := owner.hex_coordinate
	var plan: RefCounted = battle.enemy_actions.choose_ability(warden, [owner], ["hook"])
	check(plan != null and plan.target_unit == owner and plan.preview_effect.get("forced_move_immune", false) and plan.preview_effect.get("forced_move_type", -1) == Effect.Type.PULL, "Chain Warden Hook intent previews the correct explicit Pull immunity")
	if plan == null:
		return
	check(battle._describe_intent(warden, plan).contains("拉拽免疫") and battle._describe_intent(warden, plan).contains("无法拉动"), "Public enemy Intent explains why Heavy cannot be pulled")
	warden.intent = plan
	battle.last_action = battle._describe_intent(warden, plan)
	battle._update_ui()
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(owner.hex_coordinate)))
	await capture("03-heavy-massive-frame-preview")
	check(special_metric_11d("forced_move_immunity_count", "HEAVY_MASTIFF") == 0, "Hook planning and hover previews produce no immunity execution counter")
	battle.last_action = battle.enemy_actions.execute(warden, plan)
	battle._update_ui()
	check(owner.hp == before and owner.hex_coordinate == origin and special_metric_11d("forced_move_immunity_count", "HEAVY_MASTIFF") == 1, "Actual pure Hook attempt cannot move Heavy and records exactly one prevention")
	check(diagnostics.events.any(func(event): return event.kind == "EFFECT" and event.get("effect", -1) == Effect.Type.PULL and event.get("reason", "") == "forced_move_immune"), "Hook resolution logs the immunity rather than treating it as an unexplained blocked path")
	await capture("04-heavy-hook-immune")
	var composite: Resource = hook.duplicate(true)
	composite.effects.assign([Effect.make(Effect.Type.DAMAGE, 2), Effect.make(Effect.Type.PULL)])
	check(battle.enemy_actions.invalid_reason(warden, composite, owner).is_empty(), "A damage-plus-Pull ability remains legal when only its Pull is immune")
	var composite_plan := Intent.new()
	composite_plan.type = composite.intent_type
	composite_plan.ability = composite
	composite_plan.target_unit = owner
	composite_plan.target_hex = owner.hex_coordinate
	battle.enemy_actions.populate_preview(warden, owner, composite, composite_plan)
	check(composite_plan.damage == 2 and composite_plan.preview_effect.get("forced_move_immune", false), "Composite enemy preview preserves expected damage and Pull immunity together")
	battle.enemy_actions.execute(warden, composite_plan)
	check(owner.hp == before - 2 and owner.hex_coordinate == origin, "Executing damage-plus-Pull damages Heavy while independently skipping forced movement")
	special_observations["heavy_hook"] = {"initial_hp": before, "hp_after_composite": owner.hp, "pull_prevented": special_metric_11d("forced_move_immunity_count", "HEAVY_MASTIFF"), "preview": composite_plan.preview_effect.duplicate(true)}


func heavy_fixed_skill_tests_11d(definition: Resource) -> void:
	var owner: Player = await prototype_fixture_11d(definition)
	var ally: Player = dogs[1]
	battle.select_skill(SkillsV2.get_skill("bodyguard"))
	check(battle.play_selected_skill(ally.hex_coordinate) and ally.statuses.has("guard") and owner.ap == 2 and owner.skill_cooldowns.bodyguard == 2, "Heavy Bodyguard uses its ordinary AP1/CD2 and protects the selected friend")
	owner = await prototype_fixture_11d(definition)
	ally = dogs[1]
	battle.select_skill(SkillsV2.get_skill("hold_the_line"))
	check(battle.play_selected_skill(owner.hex_coordinate) and owner.statuses.has("guard") and ally.statuses.has("guard") and owner.ap == 1 and owner.skill_cooldowns.hold_the_line == 3, "Heavy Hold the Line uses its ordinary radius, AP2/CD3 and both friendly Guards")
	owner = await prototype_fixture_11d(definition)
	var target: Enemy = enemies[0]
	battle._move_actor(target, Vector2i(3, 2))
	var before := target.hp
	var ram: Skill = SkillsV2.get_skill("battering_ram")
	var preview: Dictionary = Resolver.effect_preview(owner, target, ram.effects[0])
	battle.select_skill(ram)
	check(battle.play_selected_skill(target.hex_coordinate) and target.hp == before - int(preview.final) and target.hex_coordinate == Vector2i(4, 2) and target.statuses.has("vulnerable"), "Heavy Battering Ram still damages, pushes its enemy and applies Vulnerable")
	check(owner.ap == 1 and owner.skill_cooldowns.battering_ram == 2 and owner.hex_coordinate == Vector2i(2, 2), "Owner immunity never changes Heavy's existing Battering Ram AP2/CD2 or self position")
	await capture("07-heavy-battering-ram")
	special_observations["heavy_skill_metrics"] = diagnostics.export_data()


func killer_tests_11d() -> void:
	var definition: Resource = Characters11D.get_character("KILLER_HOUND")
	var profile: Resource = Characters11D.get_profile("KILLER_HOUND")
	check(definition != null and profile != null and Characters11D.validate_all().is_empty(), "Formal Killer and its Profile resolve from the validated SPECIAL catalog")
	check(stat_signature_11bc(definition.stats) == [10, 8, 8, 0, 1] and [definition.max_ap, definition.move_range, definition.attack_range, definition.attack_ap_cost] == [3, 3, 1, 1], "Killer preserves HP10 Attack8 Agility8 Spell0 Composure1 AP3 Move3 Range1 Cost1")
	check(profile.fixed_skill_ids == ["backstab", "pounce", "execute"] and profile.fixed_trait_id == "blood_scent" and profile.persistence_policy == Profile11D.PersistencePolicy.RUN_BOUND, "Killer has its exact fixed assassination kit, Blood Scent and RUN_BOUND contract")
	var future: Resource = RuleCatalog11D.get_rule("low_food_predatory_trigger")
	check(future != null and future.scope == Rule11D.Scope.RUN and future.rule_type == Rule11D.RuleType.LOW_FOOD_PREDATORY_TRIGGER and future.parameters.is_empty(), "Future low Food trigger stays metadata without an invented Food threshold or runtime")
	var before := definition_signature_v2(definition)
	var profile_before: Array = [profile.fixed_skill_ids.duplicate(), profile.fixed_trait_id, profile.special_rule_ids.duplicate(), profile.liability_ids.duplicate(), profile.persistence_policy]
	var trait_before: Dictionary = TraitCatalog11BC.get_trait("blood_scent").modifier_data.duplicate(true)
	var owner: Player = await prototype_fixture_11d(definition)
	check(stat_signature_11bc(owner) == [10, 8, 8, 0, 1] and owner.hp == 10 and owner.ap == 3, "Real Killer runtime loads its unbalanced prototype values without adjustments")
	check(not owner.try_set_loadout(make_loadout(["bodyguard", "hold_the_line", "battering_ram"])) and not StatPresets11BC.apply_to_runtime(owner, "HUNTER"), "Killer rejects alternate skills and NORMAL stat presets")
	await capture("09-killer-stats")
	battle.select_skill(SkillsV2.get_skill("backstab"))
	await capture("10-killer-fixed-kit")
	battle.cancel_skill_targeting()
	await blood_scent_tests_11d(definition)
	await killer_skill_tests_11d(definition)
	await killer_predatory_tests_11d(definition)
	await special_shared_card_tests_11d()
	await special_enemy_and_battle_end_tests_11d()
	check(definition_signature_v2(definition) == before and definition.stats.attack_power == 8 and definition.stats.agility == 8 and future.parameters.is_empty(), "Killer combat, Liability, shared cards and AI never mutate its fixed prototype or future Food metadata")
	check([profile.fixed_skill_ids, profile.fixed_trait_id, profile.special_rule_ids, profile.liability_ids, profile.persistence_policy] == profile_before and TraitCatalog11BC.get_trait("blood_scent").modifier_data == trait_before, "Killer battle state and Blood Scent uses never enter shared Profile or TraitData")
	check(SkillsV2.SKILLS.size() == 36 and TraitCatalog11BC.TRAITS.size() == 16, "Two SPECIAL prototypes preserve the 36 NORMAL skills and 16 NORMAL traits")
	special_observations["killer_hound"] = {"stats": [10, 8, 8, 0, 1], "ap": 3, "move": 3,
		"fixed_kit": profile.fixed_skill_ids.duplicate(), "trait": "blood_scent", "persistence": "RUN_BOUND", "food_runtime_implemented": false}


func blood_scent_tests_11d(definition: Resource) -> void:
	var trait_definition: Resource = TraitCatalog11BC.get_trait("blood_scent")
	check(trait_definition != null and trait_definition.availability_scope == TraitData11BC.AvailabilityScope.SPECIAL_FIXED and trait_definition.once_scope == TraitData11BC.OnceScope.PER_OWN_TURN, "Blood Scent belongs exclusively to SPECIAL_FIXED with once-per-own-turn scope")
	check(not TraitCatalog11BC.is_equippable(trait_definition) and not trait_loadout_11bc("blood_scent").validate(0).is_empty(), "NORMAL characters cannot equip Blood Scent from their sixteen-trait library")
	var owner: Player = await prototype_fixture_11d(definition)
	var target: Enemy = enemies[0]
	target.hp = 4
	var hit: Resource = Effect.make(Effect.Type.DAMAGE, 1)
	var preview: Dictionary = Resolver.effect_preview(owner, target, hit)
	check(preview.trait_bonus == 1 and preview.final == 2 and not owner.trait_runtime.used, "Inclusive pre-hit 50 percent HP previews one extra DIRECT damage without consuming the trait")
	var damage: Dictionary = battle.effects.resolve(owner, target, [hit], Vector2i.ZERO, "SKILL")
	check(damage.damage == 2 and target.hp == 2 and owner.trait_runtime.used and owner.trait_runtime.trigger_count == 1, "First actual enemy HP damage applies and consumes Blood Scent once")
	check(special_metric_11d("special_rule_trigger_count", "KILLER_HOUND") == 1, "Successful Blood Scent consumption records its typed SPECIAL trait-reference trigger")
	var runtime_before: RefCounted = owner.trait_runtime
	check(owner.try_set_loadout(owner.loadout) and owner.trait_runtime == runtime_before and owner.trait_runtime.used and owner.trait_runtime.trigger_count == 1, "Reassigning the same SPECIAL fixed kit preserves consumed Blood Scent Runtime")
	damage = battle.effects.resolve(owner, target, [hit], Vector2i.ZERO, "SKILL")
	check(damage.damage == 1 and target.hp == 1 and owner.trait_runtime.trigger_count == 1, "Second qualifying hit in the same owner turn receives no bonus")
	force_actor_turn_11d(owner)
	target.hp = 4
	check(not owner.trait_runtime.used and Resolver.effect_preview(owner, target, hit).final == 2, "Starting a new owner turn resets Blood Scent availability")
	owner = await prototype_fixture_11d(definition)
	target = enemies[0]
	target.hp = 5
	damage = battle.effects.resolve(owner, target, [hit], Vector2i.ZERO, "SKILL")
	check(damage.damage == 1 and target.hp == 4 and not owner.trait_runtime.used, "A hit that first crosses 50 percent HP evaluates the original HP and does not consume Blood Scent")
	damage = battle.effects.resolve(owner, target, [hit], Vector2i.ZERO, "SKILL")
	check(damage.damage == 2 and owner.trait_runtime.used, "The following hit can use Blood Scent after the target was already wounded")
	owner = await prototype_fixture_11d(definition)
	target = enemies[0]
	target.hp = target.max_hp
	damage = battle.effects.resolve(owner, target, [hit], Vector2i.ZERO, "SKILL")
	check(damage.damage == 1 and not owner.trait_runtime.used, "Hitting a full-HP enemy leaves Blood Scent available")
	owner = await prototype_fixture_11d(definition)
	target = enemies[0]
	target.hp = 4
	target.statuses.apply("guard")
	preview = Resolver.effect_preview(owner, target, hit)
	damage = battle.effects.resolve(owner, target, [hit], Vector2i.ZERO, "SKILL")
	check(preview.final == 0 and damage.damage == 0 and target.hp == 4 and not target.statuses.has("guard") and not owner.trait_runtime.used, "Guard preventing all actual HP damage consumes Guard but leaves Blood Scent available")
	damage = battle.effects.resolve(owner, target, [hit], Vector2i.ZERO, "SKILL")
	check(damage.damage == 2 and owner.trait_runtime.trigger_count == 1, "The next successful hit consumes the still-available Blood Scent")
	owner = await prototype_fixture_11d(definition)
	var friend: Player = dogs[1]
	friend.hp = 4
	preview = Resolver.effect_preview(owner, friend, hit)
	damage = battle.effects.resolve(owner, friend, [hit], Vector2i.ZERO, "LIABILITY_PREDATORY")
	check(preview.trait_bonus == 0 and damage.damage == 1 and not owner.trait_runtime.used, "Low-HP friend damage never gains or consumes Blood Scent")
	var object: Node2D = crate(Vector2i(5, 4))
	object.hp = 2
	preview = Resolver.effect_preview(owner, object, hit)
	damage = battle.effects.resolve(owner, object, [hit], Vector2i.ZERO, "SKILL")
	check(preview.trait_bonus == 0 and damage.damage == 1 and not owner.trait_runtime.used, "Low-HP battlefield objects never gain or consume Blood Scent")
	target = enemies[0]
	target.hp = 4
	preview = Resolver.damage_preview(owner, target, 1, Resolver.DamageKind.ENVIRONMENTAL)
	spike(target.hex_coordinate)
	battle.effects.resolve_landing(target, Effect.Type.PUSH)
	check(preview.final == 1 and target.hp == 2 and not owner.trait_runtime.used, "Environmental damage bypasses Blood Scent without spending its DIRECT trigger")
	battle._update_ui()
	await capture("24-killer-blood-scent-boundaries")
	special_observations["blood_scent"] = {"bonus": 1, "pre_hit_hp_ratio_max": 0.5, "scope": "PER_OWN_TURN", "requires_actual_enemy_direct_hp_damage": true}


func killer_skill_tests_11d(definition: Resource) -> void:
	var observations: Array = []
	for id: String in ["backstab", "pounce", "execute"]:
		var owner: Player = await prototype_fixture_11d(definition)
		var target: Enemy = configure_enemy(0, "guardian")
		var skill: Skill = SkillsV2.get_skill(id)
		battle._move_actor(target, Vector2i(4, 2) if id == "pounce" else Vector2i(3, 2))
		if id == "execute": target.hp = 9
		var damage_effect: Resource = skill.effects[1] if id == "pounce" else skill.effects[0]
		var preview: Dictionary = Resolver.effect_preview(owner, target, damage_effect, Resolver.action_context(owner, "SKILL", skill))
		var expected: int = {"backstab": 9, "pounce": 7, "execute": 12}[id]
		check(preview.final == expected and preview.scaled_base == {"backstab": 9, "pounce": 7, "execute": 8}[id], "Killer %s reads ordinary Attack8/Agility8 Scaling and conditional bonuses" % id)
		var hp_before := target.hp
		await press_skill_v2(1 if id == "pounce" else (2 if id == "execute" else 0), id)
		await click_hex(target.hex_coordinate)
		if id == "pounce":
			check(battle.skill_target_unit == target and battle.get_approach_destinations(skill, target).has(Vector2i(3, 2)), "Killer Pounce retains ordinary two-stage adjacent landing selection")
			await click_hex(Vector2i(3, 2))
		check(hp_before - target.hp == mini(hp_before, expected) and owner.ap == 3 - skill.ap_cost and owner.skill_cooldowns.get(id) == skill.cooldown, "Real Killer %s matches previewed HP loss and unchanged AP/CD" % id)
		check(stat_signature_11bc(owner) == [10, 8, 8, 0, 1] and (id != "pounce" or owner.hex_coordinate == Vector2i(3, 2)), "Killer %s retains prototype stats and legal movement" % id)
		await capture({"backstab": "21-killer-backstab", "pounce": "22-killer-pounce", "execute": "23-killer-execute"}[id])
		observations.append({"skill": id, "preview": preview.duplicate(true), "actual_hp_damage": hp_before - target.hp, "ap": skill.ap_cost, "cooldown": skill.cooldown})
	special_observations["killer_skills"] = observations


func killer_predatory_tests_11d(definition: Resource) -> void:
	var owner: Player = await prototype_fixture_11d(definition)
	var friend: Player = dogs[1]
	check(owner.special_rule_runtime.predatory_state == Runtime11D.PredatoryState.SAFE, "Real Killer starts SAFE with no shared temporary state")
	await capture("11-predatory-safe")
	owner.stress = 4
	battle._update_ui()
	check(owner.special_rule_runtime.predatory_state == Runtime11D.PredatoryState.AT_RISK and not owner.special_rule_runtime.frenzy_armed and friend.hp == 8, "Killer Stress4 immediately warns but never immediately attacks")
	await capture("12-predatory-at-risk")
	await click_at(battle.end_turn_button.get_global_rect().get_center())
	check(owner.special_rule_runtime.frenzy_armed and battle.current_acting_unit == friend and friend.hp == 8, "Real End Turn button arms Killer and leaves a friendly management turn")
	await capture("13-predatory-armed")
	var before := liability_preview_snapshot_11d()
	var preview: Dictionary = {}
	for iteration: int in 20: preview = Rules11D.predatory_preview(owner, battle)
	check(preview.target_id == "DogB" and preview.expected_damage == 8 and liability_preview_snapshot_11d() == before, "Repeated real Killer preview publishes Attack8 friend damage without Runtime or log mutation")
	await capture("14-predatory-potential-friendly-target")
	friend.statuses.apply("guard")
	force_actor_turn_11d(owner)
	check(friend.hp == 2 and owner.stress == 2 and not owner.special_rule_runtime.frenzy_armed and not owner.trait_runtime.used, "Real Killer legal Strike uses Attack8 minus Guard2, removes Stress2 and never triggers enemy-only Blood Scent")
	check(owner.ap == 3 and owner.skill_cooldowns.is_empty() and special_metric_11d("predatory_strike_count", "KILLER_HOUND") == 1 and special_metric_11d("predatory_friendly_damage", "KILLER_HOUND") == 6, "Killer strike preserves normal AP/CD while diagnosing actual friendly damage")
	await capture("15-predatory-strike")
	special_observations["killer_predatory_metrics"] = diagnostics.special_metrics.duplicate(true)
	owner = await prototype_fixture_11d(definition)
	friend = dogs[1]
	owner.stress = 4
	Rules11D.on_own_turn_end(owner, battle)
	battle.effects.resolve(friend, owner, [Effect.make(Effect.Type.REMOVE_STRESS, 1)], Vector2i.ZERO, "SKILL")
	force_actor_turn_11d(owner)
	check(owner.stress == 3 and friend.hp == 8 and not owner.special_rule_runtime.frenzy_armed and special_metric_11d("frenzy_cancelled_by_stress_recovery", "KILLER_HOUND") == 1, "Ordinary Stress recovery cancels the real Killer strike before the next owner turn")
	await capture("16-predatory-cancelled")
	special_observations["killer_cancellation_metrics"] = diagnostics.special_metrics.duplicate(true)
	owner = await prototype_fixture_11d(definition)
	friend = dogs[1]
	battle._move_actor(friend, Vector2i(5, 5))
	owner.stress = 5
	Rules11D.on_own_turn_end(owner, battle)
	force_actor_turn_11d(owner)
	check(friend.hp == 8 and owner.stress == 5 and not owner.special_rule_runtime.frenzy_armed and owner.hex_coordinate == Vector2i(2, 2), "Killer with no adjacent friend neither strikes, reduces Stress nor moves automatically")
	await capture("17-predatory-no-adjacent-ally")
	special_observations["killer_no_ally_metrics"] = diagnostics.special_metrics.duplicate(true)
	owner = await prototype_fixture_11d(definition)
	friend = dogs[1]
	owner.stress = 4
	owner.statuses.apply("rooted")
	Rules11D.on_own_turn_end(owner, battle)
	force_actor_turn_11d(owner)
	check(friend.hp == 0 and not battle.player_units.has(friend) and not battle.grid.is_occupied(Vector2i(2, 3)) and owner.statuses.has("rooted") and owner.hex_coordinate == Vector2i(2, 2), "Rooted Killer can perform its fixed adjacent liability attack without moving, and can really kill a friend")
	check(special_metric_11d("predatory_friendly_kill", "KILLER_HOUND") == 1 and special_metric_11d("predatory_friendly_damage", "KILLER_HOUND") == 8 and battle._can_player_act(), "Friendly kill is counted separately before surviving Killer receives control")
	await capture("18-predatory-friendly-kill")
	special_observations["killer_friendly_kill_metrics"] = diagnostics.special_metrics.duplicate(true)


func special_shared_card_tests_11d() -> void:
	var observations: Array = []
	for character_id: String in ["HEAVY_MASTIFF", "KILLER_HOUND"]:
		for card_id: String in ["heavy_bite", "stand_firm", "quick_shot", "distracting_bark"]:
			var owner: Player = await prototype_fixture_11d(Characters11D.get_character(character_id))
			var target: Enemy = enemies[0]
			battle._move_actor(target, Vector2i(3, 2))
			var cards := give_hand([card_id])
			check(cards.size() == 1 and not battle.hand_ui.cards_row.get_child(0).disabled, "%s can select the same shared %s card" % [character_id, card_id])
			if cards.is_empty(): continue
			var kit_before := owner.loadout.active_skill_ids.duplicate()
			var hp_before := target.hp
			await click_card(0)
			await click_hex(owner.hex_coordinate if card_id == "stand_firm" else target.hex_coordinate)
			check(owner.ap == 2 and battle.deck.discard_pile.has(cards[0]) and owner.loadout.active_skill_ids == kit_before, "%s actually pays shared %s AP/discard without changing its fixed kit" % [character_id, card_id])
			if card_id == "stand_firm": check(owner.statuses.has("guard") and owner.statuses.has("rooted"), "Shared Stand Firm preserves Guard and Rooted on " + character_id)
			elif card_id == "distracting_bark": check(target.hp == hp_before and target.statuses.has("weak"), "Shared Bark preserves status-only behavior on " + character_id)
			else: check(hp_before - target.hp == (3 if card_id == "heavy_bite" else 2), "Shared damaging card preserves its ordinary base damage on " + character_id)
			observations.append({"character": character_id, "card": card_id, "actual_damage": hp_before - target.hp, "ap": 1, "fixed_kit_changed": false})
	special_observations["shared_cards"] = observations


func special_enemy_and_battle_end_tests_11d() -> void:
	var observations: Array = []
	for character_id: String in ["HEAVY_MASTIFF", "KILLER_HOUND"]:
		var owner: Player = await prototype_fixture_11d(Characters11D.get_character(character_id))
		for enemy_id: String in ["guardian", "marksman", "assassin"]:
			var foe: Enemy = configure_enemy(0, enemy_id)
			var evaluated: Dictionary = battle.enemy_actions.evaluate_targets(foe, battle.enemy_actions.players())
			check(evaluated.candidate_scores.any(func(row): return row.id == "DogA"), "%s includes %s in its real player target candidates" % [enemy_id, character_id])
		var whisperer: Enemy = configure_enemy(0, "dread_whisperer")
		battle._move_actor(whisperer, Vector2i(4, 2))
		owner.stress = 3 if character_id == "KILLER_HOUND" else 0
		var plan: RefCounted = ability_plan(whisperer, "whisper", owner)
		var expected: int = 2 if character_id == "KILLER_HOUND" else 1
		check(plan != null and plan.stress_preview.raw_amount == 2 and plan.stress_preview.applied == expected, "Whisper preview reads real Composure for " + character_id)
		if plan != null:
			whisperer.intent = plan
			battle._update_ui()
			await capture("20-whisperer-stress-vs-killer" if character_id == "KILLER_HOUND" else "19-whisperer-stress-vs-heavy")
			var hp_before := owner.hp
			battle.enemy_actions.execute(whisperer, plan)
			check(owner.stress == (5 if character_id == "KILLER_HOUND" else 1) and owner.hp == hp_before and not owner.special_rule_runtime.frenzy_armed, "Enemy Whisper executes exact Stress without premature ARM or direct damage on " + character_id)
			if character_id == "KILLER_HOUND": check(owner.special_rule_runtime.predatory_state == Runtime11D.PredatoryState.AT_RISK, "Enemy Stress3-to5 immediately updates Killer risk without random aggression")
			observations.append({"character": character_id, "composure": owner.composure, "preview": plan.stress_preview.duplicate(true), "actual_stress": owner.stress})
		for friend: Player in battle.player_units.duplicate():
			if friend != owner: friend.take_damage(99)
		check(battle.battle_state != Battle.BattleState.BATTLE_LOST and battle.player_units.has(owner), "Living " + character_id + " prevents defeat after all NORMAL allies die")
		owner.take_damage(99)
		check(battle.battle_state == Battle.BattleState.BATTLE_LOST and battle.current_acting_unit == null and battle.selected_unit == null, "Defeat counts the final SPECIAL death and closes player control on " + character_id)
		owner = await prototype_fixture_11d(Characters11D.get_character(character_id))
		for foe: Enemy in battle.enemy_units.duplicate(): foe.take_damage(99)
		check(battle.battle_state == Battle.BattleState.BATTLE_WON and owner.is_alive() and battle.current_acting_unit == null, "Normal victory handling includes a surviving " + character_id)
	special_observations["special_enemy_stress"] = observations


func bind_special_sandbox_11d() -> void:
	bind_sandbox()
	battle.enemy_turn_delay = 60.0
	diagnostics = sandbox.diagnostics


func special_sandbox_actor_11d() -> Player:
	for actor: Player in battle.player_units:
		if actor.is_special_character(): return actor
	return null


func select_special_lab_option_11d(selector: OptionButton, value: Variant) -> void:
	var index := -1
	for option: int in selector.item_count:
		if selector.get_item_metadata(option) == value:
			index = option
			break
	check(index >= 0, "Special Lab UI exposes option " + str(value))
	if index >= 0:
		await choose_option_v2(selector, index)


func dirty_special_runtime_11d(owner: Player) -> void:
	owner.hp = 1
	owner.ap = 0
	owner.stress = 5
	owner.statuses.apply("weak")
	owner.skill_cooldowns[owner.get_active_skills()[0].id] = 2
	owner.trait_runtime.used = true
	owner.trait_runtime.trigger_count = 9
	Rules11D.on_own_turn_end(owner, battle)
	owner.special_rule_runtime.trigger_counts["test"] = 9


func special_lab_runtime_clean_11d() -> bool:
	return battle.player_units.all(func(actor): return actor.hp == actor.max_hp and actor.ap == actor.max_ap and actor.stress == 0 and actor.statuses.entries.is_empty() and actor.skill_cooldowns.is_empty() and not actor.trait_runtime.used and actor.trait_runtime.trigger_count == 0 and not actor.special_rule_runtime.frenzy_armed and actor.special_rule_runtime.predatory_state == Runtime11D.PredatoryState.SAFE and actor.special_rule_runtime.trigger_counts.is_empty())


func special_lab_fixture_controls_11d() -> void:
	check(sandbox.select_special_encounter("") and sandbox.select_special_character("HEAVY_MASTIFF") and sandbox.set_special_stress(0) and sandbox.set_special_allies("ADJACENT"), "Public fixture controls create a fresh Heavy with an adjacent NORMAL friend")
	var observations: Array = []
	for fixture_id: String in ["HOOK", "PUSH", "RAM"]:
		check(sandbox.set_special_fixture(fixture_id), "Public Special Lab setter applies actual fixture " + fixture_id)
		await process_frame
		await process_frame
		bind_special_sandbox_11d()
		var owner: Player = special_sandbox_actor_11d()
		check(owner.character_id == "HEAVY_MASTIFF" and owner.hp == 50 and owner.ap == 3 and owner.get_active_skills().map(func(skill): return skill.id) == ["bodyguard", "hold_the_line", "battering_ram"], "Fixture " + fixture_id + " preserves the actual fixed Heavy definition")
		if fixture_id == "HOOK":
			sandbox.show_character_lab()
			var configuration_lab: AcceptDialog = sandbox.character_lab
			var heavy_index: int = configuration_lab.character_ids.find("HEAVY_MASTIFF")
			check(heavy_index >= 0, "Ordinary configuration can inspect Heavy's actual fixed definition")
			if heavy_index >= 0:
				await choose_option_v2(configuration_lab.character_selector, heavy_index)
				check(configuration_lab.slot_selectors.all(func(selector): return selector.disabled) and configuration_lab.trait_selector.disabled and configuration_lab.preset_selector.disabled and configuration_lab.build_summary_label.text.contains("固定"), "Ordinary configuration also disables Heavy's skill, Trait and stat preset editors")
			configuration_lab.hide()
		var attacker: Enemy = battle.enemy_units[0]
		if fixture_id == "RAM":
			force_actor_turn_11d(owner)
			var ram: Skill = SkillsV2.get_skill("battering_ram")
			check(battle.grid.hex_distance(owner.hex_coordinate, attacker.hex_coordinate) == 1 and battle.get_valid_skill_targets(ram).has(attacker.hex_coordinate), "RAM fixture places a living adjacent enemy in the real fixed skill's legal targets")
			var hp_before := attacker.hp
			var origin := attacker.hex_coordinate
			var expected: int = Resolver.effect_preview(owner, attacker, ram.effects[0]).final
			var offset: Vector2 = sandbox.viewport.get_parent().global_position
			await click_at(offset + battle.skill_ui.buttons[2].get_global_rect().get_center())
			check(battle.selected_skill == ram, "Real Sandbox fixed skill button selects Heavy Battering Ram")
			await click_at(offset + battle.grid.to_global(battle.grid.hex_to_pixel(origin)))
			check(attacker.hp == hp_before - expected and attacker.hex_coordinate != origin and attacker.statuses.has("vulnerable") and owner.ap == 1 and owner.skill_cooldowns.get("battering_ram") == 2, "RAM fixture's real click damages and pushes the enemy using the ordinary AP2/CD2 pipeline")
			await capture("33-special-lab-actual-ram")
			observations.append({"fixture": fixture_id, "actual_damage": hp_before - attacker.hp, "pushed": attacker.hex_coordinate != origin, "metrics": diagnostics.export_data()})
			continue
		var effect_type: int = Effect.Type.PULL if fixture_id == "HOOK" else Effect.Type.PUSH
		var abilities: Array = attacker.enemy_data.abilities.filter(func(ability): return ability.effects.any(func(effect): return effect.effect_type == effect_type))
		check(not abilities.is_empty(), "Fixture " + fixture_id + " configures an actual enemy forced-movement ability")
		if abilities.is_empty(): continue
		var ability: Resource = abilities[0]
		check(battle.enemy_actions.invalid_reason(attacker, ability, owner).is_empty(), "Fixture " + fixture_id + " offers a legal telegraphed attempt against Heavy")
		var before := liability_preview_snapshot_11d()
		var plan: RefCounted = ability_plan(attacker, ability.ability_id, owner)
		check(plan != null and plan.preview_effect.get("forced_move_immune", false) and plan.preview_effect.get("forced_move_type", -1) == effect_type and liability_preview_snapshot_11d() == before, "Fixture " + fixture_id + " previews typed Heavy immunity without mutating battle Runtime")
		if plan == null: continue
		check(fixture_id != "PUSH" or (ability.effects.any(func(effect): return effect.effect_type == Effect.Type.DAMAGE) and plan.damage > 0), "PUSH fixture carries actual damage plus Push effects instead of a menu-only choice")
		var hp_before := owner.hp
		var origin := owner.hex_coordinate
		battle.last_action = battle.enemy_actions.execute(attacker, plan)
		battle._update_ui()
		check(owner.hp == hp_before - plan.damage and owner.hex_coordinate == origin and special_metric_11d("forced_move_immunity_count", "HEAVY_MASTIFF") == 1, "Actual " + fixture_id + " fixture preserves damage independently and records one prevented displacement")
		await capture("31-special-lab-actual-hook" if fixture_id == "HOOK" else "32-special-lab-actual-push")
		observations.append({"fixture": fixture_id, "ability": ability.ability_id, "actual_damage": hp_before - owner.hp, "preview": plan.preview_effect.duplicate(true), "metrics": diagnostics.export_data()})
	check(sandbox.select_special_character("KILLER_HOUND") and sandbox.set_special_fixture("COMBAT"), "Stress and friend controls rebuild the real Killer COMBAT fixture")
	for value: int in [0, 3, 4, 5]:
		check(sandbox.set_special_stress(value), "Public Special Lab setter applies starting Stress%d" % value)
		await process_frame
		await process_frame
		bind_special_sandbox_11d()
		var owner: Player = special_sandbox_actor_11d()
		var expected_state: int = Runtime11D.PredatoryState.SAFE if value < 4 else Runtime11D.PredatoryState.AT_RISK
		check(owner.stress == value and owner.special_rule_runtime.predatory_state == expected_state and not owner.special_rule_runtime.frenzy_armed and owner.hp == 10 and owner.ap == 3 and owner.skill_cooldowns.is_empty(), "Stress%d fixture initializes the real safe/risk state without ARM, damage or skill costs" % value)
		observations.append({"starting_stress": owner.stress, "predatory_state": owner.special_rule_runtime.predatory_state, "armed": owner.special_rule_runtime.frenzy_armed, "metrics": diagnostics.special_metrics.duplicate(true)})
	check(sandbox.set_special_stress(0), "Friend fixture coverage starts from safe Stress0")
	for ally_id: String in ["ADJACENT", "NONE", "TWO", "LOW_HP"]:
		check(sandbox.set_special_allies(ally_id), "Public Special Lab setter applies actual friend fixture " + ally_id)
		await process_frame
		await process_frame
		bind_special_sandbox_11d()
		var owner: Player = special_sandbox_actor_11d()
		var friends: Array = battle.player_units.filter(func(actor): return actor != owner)
		var adjacent: Array = friends.filter(func(actor): return battle.grid.hex_distance(owner.hex_coordinate, actor.hex_coordinate) == 1)
		var expected_count: int = 2 if ally_id == "TWO" else 1
		var expected_adjacent: int = 0 if ally_id == "NONE" else expected_count
		check(friends.size() == expected_count and adjacent.size() == expected_adjacent and friends.all(func(actor): return not actor.is_special_character() and actor.is_alive()), "Friend fixture " + ally_id + " creates the specified number and adjacency of living NORMAL allies")
		check((ally_id == "LOW_HP" and friends[0].hp == 2) or (ally_id != "LOW_HP" and friends.all(func(actor): return actor.hp == actor.max_hp)), "Friend fixture " + ally_id + " applies only its explicit starting HP state")
		if ally_id == "NONE":
			check(Rules11D.predatory_preview(owner, battle).target_id.is_empty(), "NONE fixture has no adjacent friend target in the real liability preview")
		observations.append({"ally_fixture": ally_id, "normal_friends": friends.size(), "adjacent_friends": adjacent.size(), "friend_hp": friends.map(func(actor): return actor.hp)})
	special_observations["special_lab_fixtures"] = observations


func special_lab_tests_11d() -> void:
	if is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	battle = BattleScene.instantiate()
	battle.debug_fixed_seed = 42
	battle.debug_events = false
	battle.enemy_turn_delay = 60.0
	root.add_child(battle)
	current_scene = battle
	await process_frame
	await process_frame
	check(battle.player_units.map(func(actor): return actor.character_id) == ["DOG_A", "DOG_B"] and battle.player_units.map(func(actor): return actor.max_hp) == [12, 8], "F6 default battle still starts the two unchanged NORMAL dogs")
	var previous: Node = battle
	var parent: Node = previous.get_parent()
	check(battle.special_lab_button.visible and battle.special_lab_button.text.contains("特殊角色实验室"), "F6 exposes a real visible Special Lab entry button")
	await click_at(battle.special_lab_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	await process_frame
	sandbox = null
	for child: Node in parent.get_children():
		if child is Sandbox: sandbox = child
	check(sandbox != null and not is_instance_valid(previous), "Actual F6 button safely replaces the old battle with a Sandbox")
	if sandbox == null: return
	bind_special_sandbox_11d()
	check(sandbox.scenario_index == 15 and sandbox.selector.item_count == 16 and sandbox.selector.get_item_text(15).contains("特殊角色实验室"), "F6 opens real Scene16 at index15 without replacing the fifteen older scenarios")
	var lab: AcceptDialog = sandbox.special_lab
	check(lab.visible and lab.character_selector.item_count == 2 and lab.fixture_selector.item_count == 4, "Special Lab displays its two prototypes and four explicit debug fixtures")
	check(root.get_visible_rect().encloses(Rect2(Vector2(lab.position), Vector2(lab.size))) and lab.get_visible_rect().encloses(lab.apply_button.get_global_rect()), "Special Lab and its Apply button fit within the actual window")
	check(lab.stats_label.text.contains("50") and lab.kit_label.text.contains("固定") and lab.rules_label.text.contains(RuleCatalog11D.get_rule("massive_frame").display_name) and lab.liability_label.text.contains("Run系统接入后生效"), "Heavy Lab publishes fixed stats, Massive Frame, current liability and future Food boundary")
	for id: String in ["bodyguard", "hold_the_line", "battering_ram"]:
		check(lab.kit_label.text.contains(SkillsV2.get_skill(id).display_name), "Read-only Heavy kit names the actual fixed skill " + id)
	await capture("25-special-character-lab-heavy")
	await select_special_lab_option_11d(lab.character_selector, "KILLER_HOUND")
	await select_special_lab_option_11d(lab.fixture_selector, "COMBAT")
	await select_special_lab_option_11d(lab.stress_selector, 4)
	await select_special_lab_option_11d(lab.ally_selector, "ADJACENT")
	check(lab.stats_label.text.contains("10") and lab.rules_label.text.contains(TraitCatalog11BC.get_trait("blood_scent").display_name), "Real prototype selector previews Killer stats and its fixed Blood Scent")
	for id: String in ["backstab", "pounce", "execute"]:
		check(lab.kit_label.text.contains(SkillsV2.get_skill(id).display_name), "Read-only Killer kit names the actual fixed skill " + id)
	await capture("26-special-character-lab-killer")
	await click_in_window_v2(lab, lab.apply_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	bind_special_sandbox_11d()
	var owner: Player = special_sandbox_actor_11d()
	check(owner != null and owner.character_id == "KILLER_HOUND" and owner.stress == 4 and not owner.special_rule_runtime.frenzy_armed and owner.get_active_skills().map(func(skill): return skill.id) == ["backstab", "pounce", "execute"], "Actual UI Apply builds the selected Killer fixture with starting risk but no premature ARM")
	check(battle.skill_ui.buttons.size() == 3 and battle.special_status_label.text.contains("捕食"), "Applied battle retains three fixed skill buttons and visible Chinese liability state")
	check(not owner.try_set_loadout(make_loadout(["bodyguard", "hold_the_line", "battering_ram"])), "Lab-created SPECIAL still cannot replace its fixed kit through a runtime setter")
	await capture("27-special-character-lab-applied-risk")
	lab.hide()
	sandbox.show_character_lab()
	var normal_lab: AcceptDialog = sandbox.character_lab
	var special_index: int = normal_lab.character_ids.find("KILLER_HOUND")
	check(special_index >= 0, "Ordinary configuration can inspect the selected SPECIAL without granting edits")
	if special_index >= 0:
		await choose_option_v2(normal_lab.character_selector, special_index)
		check(normal_lab.slot_selectors.all(func(selector): return selector.disabled) and normal_lab.trait_selector.disabled and normal_lab.preset_selector.disabled and normal_lab.build_summary_label.text.contains("固定"), "Ordinary configuration disables all SPECIAL skill, Trait and stat preset editors")
		check(normal_lab.trait_selector.item_count == 17 and normal_lab.trait_label.text.contains(TraitCatalog11BC.get_trait("blood_scent").display_name), "Fixed Blood Scent is inspectable without entering the sixteen NORMAL Trait choices")
		await capture("28-special-fixed-kit-readonly")
	normal_lab.hide()
	check(sandbox.set_special_stress(0), "Public Lab Stress0 setting creates a clean replay fixture")
	await process_frame
	await process_frame
	bind_special_sandbox_11d()
	var configuration_before: Dictionary = sandbox.special_configuration.duplicate(true)
	owner = special_sandbox_actor_11d()
	dirty_special_runtime_11d(owner)
	var old_battle: Node = battle
	await click_at(sandbox.restart_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	bind_special_sandbox_11d()
	check(not is_instance_valid(old_battle) and sandbox.special_configuration == configuration_before and special_sandbox_actor_11d().character_id == "KILLER_HOUND" and special_lab_runtime_clean_11d(), "Real Restart preserves debug selection while clearing HP/AP/Stress/status/CD/Traits and predatory Runtime")
	for index: int in [3, 2]:
		dirty_special_runtime_11d(special_sandbox_actor_11d())
		sandbox.select_battlefield(index)
		await process_frame
		await process_frame
		bind_special_sandbox_11d()
		check(sandbox.last_error.is_empty() and sandbox.battlefield_index == index and sandbox.special_configuration == configuration_before and special_lab_runtime_clean_11d(), "Special Lab rectangular map %d preserves selection and resets all battle Runtime" % index)
	check(sandbox.select_special_encounter("first_contact"), "Special Lab reuses an existing first_contact encounter rather than creating another battle system")
	await process_frame
	await process_frame
	bind_special_sandbox_11d()
	check(sandbox.special_configuration.special_id == "KILLER_HOUND" and sandbox.special_configuration.encounter_id == "first_contact" and battle.encounter_data.encounter_id == "first_contact" and special_lab_runtime_clean_11d(), "Encounter selection preserves the chosen SPECIAL and recreates clean Runtime")
	check(sandbox.select_special_encounter("") and sandbox.set_special_allies("TWO") and sandbox.set_special_fixture("HOOK"), "Public debug controls select two living friends and the established Hook fixture")
	await process_frame
	await process_frame
	bind_special_sandbox_11d()
	check(battle.player_units.size() == 3 and special_sandbox_actor_11d().character_id == "KILLER_HOUND" and sandbox.special_configuration.fixture == "HOOK" and sandbox.special_configuration.ally_fixture == "TWO", "Debug fixture changes preserve the fixed character instead of editing its kit")
	await capture("29-special-lab-rect-encounter-restart")
	await special_lab_fixture_controls_11d()
	check(sandbox.special_lab.apply_button.pressed.get_connections().size() == 1 and sandbox.restart_button.pressed.get_connections().size() == 1 and battle.end_turn_button.pressed.get_connections().size() == 1, "Lab Apply, Restart and End Turn each retain exactly one live signal connection")
	lab = sandbox.special_lab
	lab.hide()
	sandbox.select_scenario(14)
	await process_frame
	await process_frame
	bind_special_sandbox_11d()
	await click_at(sandbox.character_lab_button.get_global_rect().get_center())
	normal_lab = sandbox.character_lab
	check(normal_lab.visible and normal_lab.slot_selectors.all(func(selector): return selector.item_count == 37 and not selector.disabled) and normal_lab.trait_selector.item_count == 17 and not normal_lab.trait_selector.disabled and normal_lab.preset_selector.item_count == 5 and not normal_lab.preset_selector.disabled, "NORMAL Build Lab keeps None+36 Skills, None+16 Traits, default+4 presets and fully editable controls")
	check(SkillsV2.SKILLS.size() == 36 and TraitCatalog11BC.TRAITS.size() == 16 and StatPresets11BC.PRESETS.size() == 4 and option_metadata_index_11bc(normal_lab.trait_selector, "blood_scent") == -1, "SPECIAL Lab never adds Blood Scent or another prototype to NORMAL build libraries")
	await capture("30-normal-build-lab-unchanged")
	var chinese := "特殊角色实验室重型獒犬血猎犬固定配置巨躯嗜血嗅觉捕食本性远征负面优势压力"
	check(Array(chinese.split("")).all(func(character): return normal_lab.get_theme_font("font").has_char(character.unicode_at(0))), "Actual Lab theme renders all required SPECIAL Chinese terminology")
	special_observations["special_lab"] = {"scene": 16, "index": 15, "f6_entry": true, "preserved_debug_special": "KILLER_HOUND", "runtime_reset": ["restart", "rect_compact", "rect_expanded", "encounter"], "normal_libraries": [36, 16, 4], "fixed_controls_disabled": true}

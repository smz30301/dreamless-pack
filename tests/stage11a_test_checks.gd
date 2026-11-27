extends "res://tests/stage10d_test_checks.gd"

const CharacterV2 = preload("res://characters/character_data.gd")
const StatsV2 = preload("res://characters/character_stats_data.gd")
const LoadoutV2 = preload("res://characters/character_loadout.gd")
const SkillsV2 = preload("res://skills/skill_catalog.gd")
const CharacterA = preload("res://characters/data/dog_a.tres")
const CharacterB = preload("res://characters/data/dog_b.tres")
const InitiativeV2 = preload("res://scripts/initiative_entry.gd")
var architecture_observations: Dictionary = {}


func _run() -> void:
	if report_dir == "res://../reports/battle-stage5/battle/": report_dir = "res://../reports/battle-stage11a/stage11a/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir))
	root.size = Vector2i(1152, 648)
	validation_tests()
	runtime_configuration_tests()
	await stats_and_default_tests()
	await cross_execution_tests()
	await loadout_ui_and_restart_tests()
	await map_and_encounter_tests()
	await architecture_sandbox_tests()
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	var file := FileAccess.open(report_dir + "checks-" + mode + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks": results.size(), "failures": failures, "passed": failures == 0, "results": results}, "\t") + "\n")
	file.close()
	file = FileAccess.open(report_dir + "observations-" + mode + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(architecture_observations, "\t") + "\n")
	file.close()
	if is_instance_valid(sandbox):
		sandbox.free()
	elif is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	await process_frame
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)


func make_loadout(ids: Array[String]) -> LoadoutV2:
	var configuration := LoadoutV2.new()
	configuration.active_skill_ids = ids.duplicate()
	return configuration


func cross_configs() -> Dictionary:
	return {"DOG_A": make_loadout(["mark_prey", "rescue_step", "bodyguard"]), "DOG_B": make_loadout(["battering_ram", "bodyguard", "mark_prey"])}


func validation_tests() -> void:
	check(CharacterA.character_kind == CharacterV2.CharacterKind.NORMAL and CharacterB.character_kind == CharacterV2.CharacterKind.NORMAL, "Both existing dogs are NORMAL")
	check(CharacterV2.CharacterKind.SPECIAL == 1, "SPECIAL exists only as an architecture enum boundary")
	for amount in range(4):
		var ids: Array[String] = []
		for id: String in ["bodyguard", "battering_ram", "mark_prey"].slice(0, amount): ids.append(id)
		check(LoadoutV2.validate_loadout(0, ids, []).is_empty(), "%d equipped skills is valid" % amount)
	check(not LoadoutV2.validate_loadout(0, ["bodyguard", "battering_ram", "mark_prey", "rescue_step"], []).is_empty(), "Four active skills are rejected")
	check(LoadoutV2.validate_loadout(0, ["", "bodyguard", ""], []).is_empty(), "Three slots permit independent empty positions")
	check(not LoadoutV2.validate_loadout(0, ["bodyguard", "bodyguard"], []).is_empty(), "Duplicate equipped skill is rejected")
	check(not LoadoutV2.validate_loadout(0, ["unknown_skill"], []).is_empty(), "Unknown skill is rejected")
	check(not LoadoutV2.validate_loadout(99, ["bodyguard"], []).is_empty(), "Unknown character kind is rejected")
	check(not LoadoutV2.validate_loadout(1, ["bodyguard"], []).is_empty(), "SPECIAL is not silently treated as a NORMAL character")
	check(LoadoutV2.validate_loadout(0, [], []).is_empty(), "Empty trait is valid")
	check(LoadoutV2.validate_loadout(0, [], ["thick_fur"]).is_empty(), "One catalog trait ID fits the serialized slot")
	check(not LoadoutV2.validate_loadout(0, [], ["test_only_dummy_trait"]).is_empty(), "Unknown trait IDs are rejected")
	check(not LoadoutV2.validate_loadout(0, [], ["test_only_trait_a", "test_only_trait_b"]).is_empty(), "Two traits are rejected")
	check(LoadoutV2.ACTIVE_SKILL_CAPACITY == 3 and LoadoutV2.TRAIT_CAPACITY == 1, "Capacity is three active skills plus one trait")
	for id: String in SkillsV2.SKILLS:
		var skill: Skill = SkillsV2.get_skill(id)
		check(skill != null and SkillsV2.is_equippable(skill) and skill.allowed_character_id.is_empty(), "NORMAL skill has no identity restriction: " + id)
		check(LoadoutV2.validate_loadout(CharacterA.character_kind, [id], []).is_empty() and LoadoutV2.validate_loadout(CharacterB.character_kind, [id], []).is_empty(), "Both dogs may equip " + id)
	for id: String in ["ground_slam_test", "line_attack_test"]:
		check(not LoadoutV2.validate_loadout(0, [id], []).is_empty(), "Sandbox-only skill is not a formal loadout entry: " + id)
	check(not SkillsV2.is_equippable(preload("res://skills/data/ground_slam_test.tres")), "Debug skill is explicitly not equippable")
	check(SkillsV2.SKILLS.size() == 36, "Formal skill library contains exactly thirty-six NORMAL skills")
	for family in range(6):
		check(SkillsV2.SKILLS.values().filter(func(skill): return int(skill.skill_family) == family).size() == 6, "Each formal skill family contains exactly six skills: %d" % family)
	check(SkillsV2.get_skill("bodyguard").skill_family == Skill.SkillFamily.DEFENSE and SkillsV2.get_skill("battering_ram").skill_family == Skill.SkillFamily.MARTIAL and SkillsV2.get_skill("mark_prey").skill_family == Skill.SkillFamily.CONTROL and SkillsV2.get_skill("rescue_step").skill_family == Skill.SkillFamily.SUPPORT, "Skill families are descriptive metadata")
	check(CharacterA.default_loadout.active_skill_ids == ["bodyguard", "battering_ram", ""] and CharacterB.default_loadout.active_skill_ids == ["mark_prey", "rescue_step", ""], "Default loadouts preserve two original skills and one empty slot")
	check(CharacterA.default_loadout.trait_id.is_empty() and CharacterB.default_loadout.trait_id.is_empty(), "Both default trait slots are empty")


func definition_signature_v2(data: Resource) -> Array:
	return [data.character_id, data.character_kind, data.stats.max_hp, data.stats.attack_power, data.stats.agility, data.stats.spell_power, data.stats.composure, data.max_ap, data.move_range, data.attack_range, data.attack_ap_cost, data.default_loadout.active_skill_ids.duplicate(), data.default_loadout.trait_id]


func runtime_configuration_tests() -> void:
	var actor := Player.new()
	actor.character_data = CharacterA
	for amount in range(4):
		var ids: Array[String] = []
		for id: String in ["bodyguard", "battering_ram", "mark_prey"].slice(0, amount): ids.append(id)
		var definition := make_loadout(ids)
		actor.loadout = definition
		check(actor.get_skill_slots().size() == 3 and actor.get_active_skills().size() == amount, "%d-skill runtime always exposes three visual slots" % amount)
		if amount > 0:
			actor.loadout.active_skill_ids[0] = "rescue_step"
			check(definition.active_skill_ids[0] == "bodyguard", "Runtime loadout edits cannot mutate external configuration resource")
	actor.loadout = make_loadout(["", "mark_prey", ""])
	check(actor.get_skill_slots()[0] == null and actor.get_skill_slots()[1].id == "mark_prey" and actor.get_skill_slots()[2] == null, "Empty slot positions are preserved instead of compressing skill buttons")
	var names: Array = actor.loadout.get_property_list().filter(func(property): return property.usage & PROPERTY_USAGE_STORAGE).map(func(property): return property.name)
	check(not ["hp", "ap", "stress", "skill_cooldowns", "hex_coordinate"].any(func(name): return names.has(name)), "Loadout stores configuration only, never battle runtime fields")
	var future_character := CharacterV2.new()
	future_character.character_id = "TEST_ONLY_DOG_C"
	future_character.display_name = "测试普通角色 C"
	future_character.stats = CharacterA.stats.duplicate(true)
	future_character.default_loadout = make_loadout(["bodyguard", "mark_prey", "rescue_step"])
	actor.character_data = future_character
	check(actor.character_id == "TEST_ONLY_DOG_C" and actor.get_active_skills().size() == 3 and actor.loadout.validate(future_character.character_kind).is_empty(), "A new NORMAL identity needs only definition, stats and default loadout")
	var stress_preview := actor.preview_stress(2)
	actor.spell_power = 50
	actor.composure = 50
	check(actor.attack_damage == 4 and int(stress_preview.amount) == 2 and int(actor.preview_stress(2).amount) == 0, "Spell power does not change basic attack; composure now reduces incoming Stress")
	check(CharacterA.stats.spell_power == 0 and CharacterA.stats.composure == 0, "Runtime new-stat overrides do not mutate shared StatsData")
	actor.free()


func skill_definitions_signature_v2() -> Array:
	return SkillsV2.SKILLS.values().map(func(skill): return [skill.id, skill.ap_cost, skill.cooldown, skill.range, skill.requires_los, skill.target_type, skill.skill_family, skill.effects.map(func(effect): return [effect.effect_type, effect.amount, effect.distance, effect.status_id, effect.bonus_status, effect.bonus_amount, effect.status_duration])])


func battle_signature_v2() -> Dictionary:
	return {"map": battle.grid.battlefield_data.battlefield_id, "encounter": battle.encounter_data.encounter_id, "players": battle.player_units.map(func(actor): return [actor.character_id, actor.hex_coordinate, actor.hp, actor.ap, actor.agility, actor.loadout.active_skill_ids.duplicate()]), "enemies": battle.enemy_units.map(func(actor): return [actor.enemy_data.enemy_id, actor.hex_coordinate, actor.hp, battle._intent_data(actor.intent)]), "order": battle.initiative_queue.map(func(entry): return [String(entry.unit.name), entry.speed, entry.hidden_roll, entry.initiative_score]), "hand": battle._hand_ids()}


func stats_and_default_tests() -> void:
	check([CharacterA.stats.max_hp, CharacterA.stats.attack_power, CharacterA.stats.agility, CharacterA.max_ap, CharacterA.move_range, CharacterA.attack_range] == [12, 4, 4, 3, 2, 1], "Dog A definition matches Stage 10D HP/AP/move/attack/initiative baseline")
	check([CharacterB.stats.max_hp, CharacterB.stats.attack_power, CharacterB.stats.agility, CharacterB.max_ap, CharacterB.move_range, CharacterB.attack_range] == [8, 2, 6, 3, 3, 2], "Dog B definition matches Stage 10D HP/AP/move/attack/initiative baseline")
	for data: Resource in [CharacterA, CharacterB]:
		check(data.stats is StatsV2 and data.get_speed() == data.stats.agility and data.speed == data.stats.agility, "Character definition speed aliases agility: " + data.character_id)
		check(data.max_hp == data.stats.max_hp and data.attack_damage == data.stats.attack_power, "Legacy read access uses the same stats resource: " + data.character_id)
		check(data.stats.spell_power == 0 and data.stats.composure == 0, "New unused attributes remain neutral data: " + data.character_id)
		var names: Array = data.get_property_list().filter(func(property): return property.usage & PROPERTY_USAGE_STORAGE).map(func(property): return property.name)
		check(not names.has("skills") and not names.has("speed") and not names.has("attack_damage"), "Definition serializes loadout and canonical stats, no fixed skills or duplicate legacy values")
	await open_encounter(Encounters.ENCOUNTERS[0], 3)
	battle.enemy_turn_delay = 60.0
	check(battle.skill_ui.buttons.size() == 3 and battle.skill_ui.buttons[2].disabled and not battle.skill_ui.buttons[2].has_meta("skill"), "Exactly three active buttons with inert empty third slot")
	check(battle.skill_ui.buttons[2].text.contains("空") and battle.skill_ui.trait_label.text.contains("无"), "Empty active and trait slots have Chinese labels")
	check(battle.skill_ui.buttons.all(func(button): return battle.skill_ui.get_global_rect().encloses(button.get_global_rect())) and battle.skill_ui.get_global_rect().encloses(battle.skill_ui.trait_label.get_global_rect()), "Three active buttons and trait footer fit the skill panel")
	check(not battle.skill_ui.get_global_rect().intersects(battle.hand_ui.get_global_rect()), "Three active slots and trait footer do not overlap shared cards")
	check(dogs[0].max_ap == 3 and dogs[1].max_ap == 3 and battle.deck.total_cards == 12 and battle.deck.hand.size() == 5, "Third slot adds neither AP nor hand size")
	await capture("01-dog-a-default-three-slots")
	await next_unit()
	check(battle.current_acting_unit == dogs[1] and battle.skill_ui.buttons[0].text.contains("标记猎物") and battle.skill_ui.buttons[1].text.contains("救援步"), "Default B skills occupy slots one and two")
	check(battle.skill_ui.buttons[2].disabled and not battle.skill_ui.buttons[2].has_meta("skill"), "B empty slot has no stale A skill metadata")
	await capture("02-dog-b-default-three-slots")
	var before := [definition_signature_v2(CharacterA), definition_signature_v2(CharacterB)]
	for actor: Player in dogs:
		var agility := actor.agility
		actor.speed = agility + 7
		check(actor.get_speed() == actor.agility and actor.agility == agility + 7, "Runtime legacy speed setter updates canonical agility only")
		actor.agility = agility
		check(actor.speed == agility, "Runtime canonical agility update is visible through old speed API")
		var attack := actor.attack_power
		actor.attack_damage = attack + 2
		check(actor.attack_power == attack + 2, "Runtime legacy damage setter updates attack power")
		actor.attack_power = attack
		actor.hp = 1
		actor.ap = 0
		actor.stress = 4
		actor.statuses.apply("guard")
		actor.skill_cooldowns["bodyguard"] = 2
	check([definition_signature_v2(CharacterA), definition_signature_v2(CharacterB)] == before, "Runtime stat overrides, HP, AP, stress, status and cooldown never write shared definitions")
	await open_encounter(Encounters.ENCOUNTERS[5], 3)
	battle.enemy_turn_delay = 60.0
	var signature := battle_signature_v2()
	for actor: Player in battle.player_units:
		check(actor.speed == actor.agility and actor.get_speed() == actor.character_data.stats.agility, "Fresh ordinary battle initiative reads agility")
		var entry := InitiativeV2.new(actor, 3)
		check(entry.speed == actor.agility and entry.initiative_score == actor.agility + 3, "Initiative score remains agility plus existing d6")
	await capture("03-rect-expanded-normal-battle")
	await open_encounter(Encounters.ENCOUNTERS[5], 3)
	battle.enemy_turn_delay = 60.0
	check(battle_signature_v2() == signature, "Default fixed-seed battle reproduces initiative, cards, positions and intents")


func cross_fixture(primary: int) -> void:
	if is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	battle = BattleScene.instantiate()
	use_legacy_enemy_fixture(battle)
	var map: Resource = Manager.load_map(3)
	map.terrain_placements.clear()
	map.object_placements.clear()
	battle.get_node("HexGrid").battlefield_data = map
	battle.use_map_spawns = false
	battle.debug_events = false
	battle.debug_fixed_seed = 42
	battle.enemy_turn_delay = 60.0
	battle.loadout_overrides = cross_configs()
	var names := ["DogA", "DogB", "EnemyA", "EnemyB", "EnemyC"]
	var positions := [Vector2i(2, 2), Vector2i(2, 3), Vector2i(3, 2) if primary == 0 else Vector2i(3, 3), Vector2i(12, 0), Vector2i(8, 8)]
	for index in names.size():
		var actor: Node2D = battle.get_node("HexGrid/" + names[index])
		actor.hex_coordinate = positions[index]
		actor.speed = 100 - index * 10
	battle.get_node("HexGrid/Dog" + ("A" if primary == 0 else "B")).speed = 110
	diagnostics = Diagnostics.new()
	battle.combat_event.connect(diagnostics.record)
	root.add_child(battle)
	current_scene = battle
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)
	await process_frame
	await process_frame
	check(battle.current_acting_unit == dogs[primary], "Cross-equipment fixture starts requested actor through real initiative")


func press_skill_v2(index: int, expected_id: String) -> void:
	await click_at(battle.skill_ui.buttons[index].get_global_rect().get_center())
	check(battle.selected_skill == SkillsV2.get_skill(expected_id), "Real skill button selects cross-equipped " + expected_id)


func cross_execution_tests() -> void:
	var resources_before := [definition_signature_v2(CharacterA), definition_signature_v2(CharacterB)]
	var skills_before := skill_definitions_signature_v2()
	await cross_fixture(0)
	await capture("04-dog-a-cross-equip")
	var original_piles := [battle.deck.hand.duplicate(), battle.deck.draw_pile.duplicate(), battle.deck.discard_pile.duplicate()]
	var old_intent: RefCounted = enemies[0].intent
	await press_skill_v2(0, "mark_prey")
	await click_hex(enemies[0].hex_coordinate)
	check(enemies[0].hp == 8 and enemies[0].statuses.has("vulnerable") and dogs[0].ap == 2 and dogs[0].skill_cooldowns.get("mark_prey") == 1, "Dog A actually uses Mark Prey: Vulnerable, 1 AP, CD 1, no damage")
	check(enemies[0].intent != old_intent and diagnostics.skills_by_type.mark_prey == 1, "Cross-equipped Mark Prey completes normal effect/intent pipeline")
	await capture("05-dog-a-real-mark-prey")
	old_intent = enemies[0].intent
	var old_hex: Vector2i = dogs[1].hex_coordinate
	await press_skill_v2(1, "rescue_step")
	await click_hex(old_hex)
	check(battle.skill_target_unit == dogs[1] and dogs[0].ap == 2, "Dog A Rescue first input chooses ally without charging")
	await capture("06-dog-a-rescue-targeting")
	await click_hex(Vector2i(1, 3))
	check(dogs[1].hex_coordinate == Vector2i(1, 3) and not battle.grid.is_occupied(old_hex) and battle.grid.is_occupied(Vector2i(1, 3)), "Dog A Rescue moves B and transfers occupancy")
	check(dogs[0].ap == 1 and dogs[0].skill_cooldowns.get("rescue_step") == 2 and enemies[0].intent != old_intent, "Dog A Rescue costs 1 AP, sets CD 2 and refreshes enemy preview")
	await press_skill_v2(2, "bodyguard")
	await click_hex(dogs[0].hex_coordinate)
	check(dogs[0].ap == 0 and dogs[0].statuses.has("guard") and dogs[0].skill_cooldowns.get("bodyguard") == 2, "Third equipped active slot executes Bodyguard with its unchanged rules")
	check(original_piles == [battle.deck.hand, battle.deck.draw_pile, battle.deck.discard_pile], "Three cross-equipped actions never alter the shared deck")
	check(battle.skill_ui.buttons.all(func(button): return button.disabled) and clear_ranges(), "Zero AP disables all three cross-equipped actions and ordinary ranges")
	architecture_observations["dog_a_cross_execution"] = diagnostics.export_data()
	await cross_fixture(1)
	await capture("07-dog-b-cross-equip")
	old_intent = enemies[0].intent
	await press_skill_v2(1, "bodyguard")
	await click_hex(dogs[0].hex_coordinate)
	check(dogs[0].statuses.has("guard") and dogs[1].ap == 2 and dogs[1].skill_cooldowns.get("bodyguard") == 2, "Dog B actually uses Bodyguard: guard ally, 1 AP, CD 2")
	check(enemies[0].intent != old_intent, "Dog B cross-equipped Bodyguard refreshes enemy intent")
	old_intent = enemies[0].intent
	var foe_hex: Vector2i = enemies[0].hex_coordinate
	await press_skill_v2(0, "battering_ram")
	await click_hex(foe_hex)
	check(enemies[0].hp == 6 and enemies[0].hex_coordinate == foe_hex + Vector2i(1, 0) and enemies[0].statuses.has("vulnerable"), "Dog B Battering Ram remains damage 2, push 1, then Vulnerable")
	check(dogs[1].ap == 0 and dogs[1].skill_cooldowns.get("battering_ram") == 2 and enemies[0].intent != old_intent, "Dog B Ram spends 2 AP, sets CD 2, refreshes final intent")
	check(not battle.grid.is_occupied(foe_hex) and battle.grid.is_occupied(enemies[0].hex_coordinate), "Cross-equipped Ram updates enemy occupancy")
	check(diagnostics.skills_by_type.bodyguard == 1 and diagnostics.skills_by_type.battering_ram == 1 and diagnostics.forced_movements.push == 1, "Actual B cross-actions are recorded once")
	await capture("08-dog-b-real-bodyguard-and-ram")
	architecture_observations["dog_b_cross_execution"] = diagnostics.export_data()
	await cross_fixture(1)
	await press_skill_v2(2, "mark_prey")
	await click_hex(enemies[0].hex_coordinate)
	check(dogs[1].ap == 2 and enemies[0].statuses.has("vulnerable"), "Dog B can also execute its third equipped slot")
	check([definition_signature_v2(CharacterA), definition_signature_v2(CharacterB)] == resources_before, "Cross-equipped actions leave CharacterData/Stats/default Loadout unchanged")
	check(skill_definitions_signature_v2() == skills_before, "Cross-equipped actions never write back SkillData or effect definitions")
	var skill_signature: Array = ["bodyguard", "battering_ram", "mark_prey", "rescue_step"].map(func(id):
		var skill: Skill = SkillsV2.get_skill(id)
		return [skill.id, skill.ap_cost, skill.cooldown, skill.range, skill.allowed_character_id])
	check(skill_signature == [["bodyguard", 1, 2, 1, ""], ["battering_ram", 2, 2, 1, ""], ["mark_prey", 1, 1, 3, ""], ["rescue_step", 1, 2, 2, ""]], "Original four skill AP/CD/range values match Stage 10D")
	await fixture()
	var cards := give_hand(["heavy_bite", "stand_firm", "quick_shot", "distracting_bark"])
	check(cards.size() == 4 and battle._can_use_card(cards[2]) and battle._can_use_card(cards[3]), "Dog A may use both former Dog B cards")
	await next_unit()
	check(battle._can_use_card(cards[0]) and battle._can_use_card(cards[1]), "Dog B may use both former Dog A cards")


func choose_option_v2(selector: OptionButton, index: int) -> void:
	await click_in_window_v2(selector.get_viewport(), selector.get_global_rect().get_center())
	var popup: PopupMenu = selector.get_popup()
	check(popup.visible, "Real click opens configuration dropdown")
	await process_frame
	var menu_scroll := popup_scroll_v2(popup)
	var row_height: float = ceilf(popup.get_theme_font("font").get_height(popup.get_theme_font_size("font_size"))) + popup.get_theme_constant("v_separation")
	var items: Control = menu_scroll.get_child(0, true) as Control
	var point := items.get_global_rect().position + Vector2(items.size.x / 2.0, row_height * (index + 0.5))
	for attempt: int in 60:
		var visible_rect: Rect2 = menu_scroll.get_global_rect().intersection(Rect2(Vector2.ZERO, Vector2(root.size)))
		if visible_rect.has_point(point): break
		var event := InputEventMouseButton.new()
		event.position = visible_rect.get_center() + (Vector2(popup.position) if popup.is_embedded() else Vector2.ZERO)
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_WHEEL_DOWN if point.y > visible_rect.end.y else MOUSE_BUTTON_WHEEL_UP
		event.pressed = true
		if popup.is_embedded(): root.push_input(event, true)
		else: popup.push_input(event, true)
		await process_frame
		point = items.get_global_rect().position + Vector2(items.size.x / 2.0, row_height * (index + 0.5))
	await click_in_window_v2(popup, point)
	check(selector.selected == index, "Real dropdown input selects configuration index %d (actual %d)" % [index, selector.selected])


func popup_scroll_v2(node: Node) -> ScrollContainer:
	for child: Node in node.get_children(true):
		if child is ScrollContainer: return child
		var found := popup_scroll_v2(child)
		if found != null: return found
	return null


func click_in_window_v2(window: Viewport, position: Vector2) -> void:
	if window is Window and window.is_embedded():
		await click_at(position + Vector2(window.position))
		return
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	window.push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		window.push_input(event, true)
	await process_frame


func await_rebuilt_battle(previous: Variant) -> void:
	await process_frame
	await process_frame
	await process_frame
	battle = current_scene
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)
	battle.enemy_turn_delay = 60.0
	check(not is_instance_valid(previous), "Full rebuild disposes old battle instance")


func clean_runtime_v2() -> bool:
	return battle.player_units.all(func(actor): return actor.hp == actor.max_hp and actor.ap == actor.max_ap and actor.stress == 0 and actor.statuses.entries.is_empty() and actor.skill_cooldowns.is_empty()) and not battle._actions_revealed and battle.selected_card == null and battle.selected_skill == null and battle.skill_target_unit == null and battle.skill_targets.is_empty() and clear_ranges() and battle.deck.total_cards == 12 and battle.deck.hand.size() == 5 and battle.deck.discard_pile.is_empty() and battle.deck.validate_deck_integrity()


func loadout_ui_and_restart_tests() -> void:
	await open_encounter(Encounters.ENCOUNTERS[0], 3)
	battle.enemy_turn_delay = 60.0
	var previous_id := battle.get_instance_id()
	check(not battle.apply_loadouts({"DOG_A": make_loadout(["bodyguard", "bodyguard"])}), "Invalid configuration is rejected before restart")
	check(battle.get_instance_id() == previous_id and not battle._map_switch_pending, "Invalid loadout leaves running battle intact")
	check(not battle.apply_loadouts({"UNKNOWN_CHARACTER": make_loadout(["mark_prey"])}), "Unknown player identity cannot receive configuration")
	check(not battle.apply_loadouts({7: make_loadout(["mark_prey"])}), "Non-string configuration key is explicitly rejected")
	check(not battle.apply_loadouts({"DOG_A": "invalid_resource"}), "Non-Loadout configuration value is explicitly rejected")
	await click_at(battle.character_lab_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	var lab: AcceptDialog = battle.character_lab
	check(lab.visible and lab.slot_selectors.size() == 3, "Actual normal battle button opens three-slot character architecture lab")
	check(root.get_visible_rect().encloses(Rect2(Vector2(lab.position), Vector2(lab.size))), "Character lab window fits the 1152x648 screen")
	check(lab.slot_selectors.all(func(selector): return lab.get_visible_rect().encloses(selector.get_global_rect())) and lab.get_visible_rect().encloses(lab.restart_button.get_global_rect()), "All three dropdowns and Restart button fit inside lab content")
	check(["生命", "攻击", "敏捷", "法术", "沉着"].all(func(text): return lab.stats_label.text.contains(text)), "Character lab displays all five stats in Chinese")
	check(lab.trait_label.text.contains("无"), "Character lab clearly displays empty trait")
	await capture("09-character-stats-panel")
	await capture("10-trait-empty-slot")
	await choose_option_v2(lab.character_selector, 0)
	# Catalogue ordering in the dropdown is None, Bodyguard, Ram, Mark, Rescue.
	await choose_option_v2(lab.slot_selectors[0], 3)
	await choose_option_v2(lab.slot_selectors[1], 4)
	await choose_option_v2(lab.slot_selectors[2], 1)
	check(lab.drafts["DOG_A"].active_skill_ids == ["mark_prey", "rescue_step", "bodyguard"], "Real loadout dropdowns build A cross-equipment draft")
	await choose_option_v2(lab.character_selector, 1)
	await choose_option_v2(lab.slot_selectors[0], 2)
	await choose_option_v2(lab.slot_selectors[1], 1)
	await choose_option_v2(lab.slot_selectors[2], 3)
	check(lab.drafts["DOG_B"].active_skill_ids == ["battering_ram", "bodyguard", "mark_prey"], "Real loadout dropdowns build B cross-equipment draft")
	check(dogs[0].get_active_skills()[0].id == "bodyguard" and dogs[1].get_active_skills()[0].id == "mark_prey", "Editing drafts never hot-swaps current battle skills")
	var old: Node = battle
	await click_in_window_v2(lab, lab.restart_button.get_global_rect().get_center())
	await await_rebuilt_battle(old)
	check(battle.player_units.all(func(actor): return actor.loadout.active_skill_ids == cross_configs()[actor.character_id].active_skill_ids), "Actual Restart Battle button applies both cross-loadouts")
	check(clean_runtime_v2(), "Loadout rebuild resets HP/AP/stress/status/CD/selection and all deck piles")
	await capture("11-applied-loadouts-normal-battle")
	var reproducible := battle_signature_v2()
	old = battle
	check(battle.apply_loadouts(cross_configs()), "Same loadout can restart battle")
	await await_rebuilt_battle(old)
	check(battle_signature_v2() == reproducible, "Same character/loadout/map/encounter/seed restart is deterministic")
	# Use Bodyguard, then change A to a sole Mark Prey through a full rebuild.
	old = battle
	check(battle.apply_loadouts({"DOG_A": make_loadout(["bodyguard", "", ""]), "DOG_B": CharacterB.default_loadout}), "Prepare real Bodyguard runtime fixture")
	await await_rebuilt_battle(old)
	check(battle.current_acting_unit == dogs[0], "Baseline seed reaches A first for restart cooldown test")
	await press_skill_v2(0, "bodyguard")
	await click_hex(dogs[0].hex_coordinate)
	check(dogs[0].skill_cooldowns.get("bodyguard") == 2, "Real Bodyguard establishes runtime cooldown before loadout change")
	dogs[0].hp = 2
	dogs[0].stress = 4
	dogs[0].statuses.apply("weak")
	old = battle
	check(battle.apply_loadouts({"DOG_A": make_loadout(["mark_prey", "", ""]), "DOG_B": CharacterB.default_loadout}), "Change Bodyguard to Mark Prey via configuration restart")
	await await_rebuilt_battle(old)
	check(clean_runtime_v2() and not dogs[0].skill_cooldowns.has("bodyguard") and find_skill(dogs[0], "mark_prey") != null, "New Mark Prey loadout has no Bodyguard cooldown or old runtime state")
	check(battle.skill_ui.buttons[1].disabled and not battle.skill_ui.buttons[1].has_meta("skill") and battle.skill_ui.buttons[2].disabled, "New empty slots cannot trigger stale equipped abilities")


func map_and_encounter_tests() -> void:
	var old: Node = battle
	check(battle.apply_loadouts(cross_configs()), "Apply loadouts for map/encounter persistence test")
	await await_rebuilt_battle(old)
	var baseline_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for index in [2, 3, 2, 3]:
		dogs[0].hp = 1
		dogs[0].ap = 0
		dogs[0].stress = 4
		dogs[0].statuses.apply("weak")
		dogs[0].skill_cooldowns["mark_prey"] = 1
		old = battle
		battle.select_battlefield(index)
		await await_rebuilt_battle(old)
		check(battle.grid.battlefield_data.battlefield_id == Manager.load_map(index).battlefield_id, "Map selector rebuilds requested rectangular map")
		check(battle.player_units.all(func(actor): return actor.loadout.active_skill_ids == cross_configs()[actor.character_id].active_skill_ids), "Compact/Expanded switch preserves both configured loadouts")
		check(clean_runtime_v2(), "Map switch rebuilds all runtime state independently of loadout")
		check(battle.end_turn_button.pressed.get_connections().size() == 1 and battle.character_lab_button.pressed.get_connections().size() == 1 and battle.character_lab.loadouts_applied.get_connections().size() == 1, "Rebuilt UI signals are connected exactly once")
	old = battle
	check(battle.load_encounter(Encounters.ENCOUNTERS[0]), "Actual encounter switch accepts First Contact")
	await await_rebuilt_battle(old)
	check(battle.encounter_data.encounter_id == "first_contact" and battle.enemy_units.size() == 2, "Encounter switch rebuilds requested enemy group")
	check(battle.player_units.all(func(actor): return actor.loadout.active_skill_ids == cross_configs()[actor.character_id].active_skill_ids) and clean_runtime_v2(), "Encounter switch retains loadouts but clears runtime")
	await create_timer(0.1).timeout
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == baseline_orphans, "Loadout/map/encounter rebuilds have no orphan node growth")
	architecture_observations["restart_signature"] = battle_signature_v2()
	await capture("12-map-and-encounter-config-preserved")


func architecture_sandbox_tests() -> void:
	if is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	battle = null
	sandbox = SandboxScene.instantiate()
	root.add_child(sandbox)
	await process_frame
	check(sandbox.SCENARIOS.size() == 16, "Existing fifteen sandbox scenarios plus Special Character Lab")
	if sandbox.SCENARIOS.size() < 15: return
	sandbox.select_scenario(14)
	bind_sandbox()
	check(sandbox.last_error.is_empty() and sandbox.character_lab_button.visible, "Dedicated Character Architecture Lab loads without errors")
	check(battle.apply_loadouts(cross_configs()), "Sandbox routes loadout application through its rebuild handler")
	await process_frame
	bind_sandbox()
	check(battle.player_units.all(func(actor): return actor.loadout.active_skill_ids == cross_configs()[actor.character_id].active_skill_ids), "Sandbox rebuilt actors use configured cross-loadouts")
	check(sandbox.diagnostics.skills_by_type.values().all(func(count): return count == 0) and sandbox.diagnostics.cards_played == 0, "Loadout restart begins fresh diagnostics")
	var first_diagnostics: RefCounted = sandbox.diagnostics
	sandbox.diagnostics.skills_by_type.bodyguard = 7
	for index in [2, 3]:
		sandbox.select_battlefield(index)
		bind_sandbox()
		check(sandbox.last_error.is_empty() and battle.player_units.all(func(actor): return actor.loadout.active_skill_ids == cross_configs()[actor.character_id].active_skill_ids), "Sandbox rectangular map switch retains loadouts")
		check(sandbox.diagnostics != first_diagnostics and sandbox.diagnostics.skills_by_type.bodyguard == 0, "Sandbox map rebuild discards previous diagnostics")
	await click_at(sandbox.character_lab_button.get_global_rect().get_center())
	check(sandbox.character_lab.visible, "Real sandbox toolbar button opens architecture lab")
	await capture("13-character-architecture-sandbox")
	sandbox.character_lab.hide()
	sandbox.free()
	battle = null
	await process_frame

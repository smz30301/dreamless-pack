extends "res://tests/stage11e_skills_checks.gd"

const Planner11E = preload("res://skills/skill_offer_planner.gd")
const Normal11E = preload("res://characters/normal_character_catalog.gd")
var lab_observations: Dictionary = {}


func run(test_suite: Variant) -> void:
	suite = test_suite
	await normal_lab_checks()
	await duplicate_slot_checks()
	await special_readonly_checks()
	await sandbox_lab_checks()
	suite.ecosystem_observations["character_synergy_lab"] = lab_observations


func show_lab() -> Variant:
	await suite.click_at(suite.battle.character_lab_button.get_global_rect().get_center())
	await suite.process_frame
	return suite.battle.character_lab


func select_ui(lab: Variant, selector: OptionButton, id: String) -> void:
	if lab.scroll.is_ancestor_of(selector):
		lab.scroll.ensure_control_visible(selector)
		await suite.process_frame
	var index: int = suite.option_metadata_index_11bc(selector, id)
	suite.check(index >= 0, "Pool dropdown contains formal ID: " + id)
	if index < 0: return
	await suite.choose_option_v2(selector, index)


func fit(lab: Variant, name: String) -> void:
	suite.check(suite.root.get_visible_rect().encloses(Rect2(Vector2(lab.position), Vector2(lab.size))) and lab.get_visible_rect().encloses(lab.restart_button.get_global_rect()), name + " fits viewport and keeps Apply outside the scroll")
	suite.check(lab.slot_selectors.size() == 3 and lab.slot_selectors.all(func(value): return value.item_count == 37) and lab.trait_selector.item_count == 17 and lab.template_selector.item_count == 16 and lab.preset_selector.item_count == 5, name + " exposes sixteen templates, thirty-six skills and sixteen Traits")


func click_offer_simulator(lab: Variant) -> void:
	var generated: Array[Dictionary] = []
	var receiver: Callable = func(plan: Dictionary) -> void: generated.append(plan.duplicate(true))
	lab.offer_generated.connect(receiver)
	var previous_rect := Rect2()
	var previous_scroll := -1
	var stable_frames := 0
	for frame: int in 12:
		lab.scroll.ensure_control_visible(lab.offer_button)
		await suite.process_frame
		var rect: Rect2 = lab.offer_button.get_global_rect()
		var scroll_value: int = lab.scroll.scroll_vertical
		stable_frames = stable_frames + 1 if rect.is_equal_approx(previous_rect) and scroll_value == previous_scroll else 0
		previous_rect = rect
		previous_scroll = scroll_value
		if stable_frames >= 2: break
	suite.check(stable_frames >= 2 and lab.scroll.get_global_rect().encloses(previous_rect) and not lab.offer_button.disabled, "Simulator real-click fixture waits for a visible enabled button and stable scroll layout")
	var clicks := 0
	for attempt: int in 2:
		await suite.click_in_window_v2(lab, lab.offer_button.get_global_rect().get_center())
		clicks += 1
		for frame: int in 8:
			if not generated.is_empty(): break
			await suite.process_frame
		if not generated.is_empty(): break
	lab.offer_generated.disconnect(receiver)
	suite.check(generated.size() == 1, "Actual simulator input emits exactly one offer plan; retry occurs only after zero observed signals")
	if not lab_observations.has("simulator_input"): lab_observations["simulator_input"] = []
	lab_observations.simulator_input.append({"seed": int(lab.offer_seed.value), "stable_frames": stable_frames, "real_clicks": clicks, "offer_generated_signals": generated.size(), "button_rect": [previous_rect.position.x, previous_rect.position.y, previous_rect.size.x, previous_rect.size.y], "scroll_vertical": previous_scroll})


func normal_lab_checks() -> void:
	await suite.open_encounter(suite.Encounters.ENCOUNTERS[0], 2)
	suite.battle.enemy_turn_delay = 60.0
	suite.diagnostics = suite.Diagnostics.new()
	suite.battle.combat_event.connect(suite.diagnostics.record)
	# The smaller supported viewport is more restrictive than the default window.
	suite.root.size = Vector2i(1152, 648)
	await suite.process_frame
	var lab: Variant = await show_lab()
	fit(lab, "Normal lab at 1152x648")
	await suite.click_in_window_v2(lab, lab.template_selector.get_global_rect().get_center())
	suite.check(lab.template_selector.get_popup().visible, "Real mouse opens the sixteen-template pool")
	await suite.capture("11e-01-normal-character-pool")
	await suite.cancel_input(false)
	var before := runtime()
	var rows: Array = []
	var screenshots := {"TIANYUAN_HOUND": "11e-02-tianyuan-stats", "POODLE": "11e-03-poodle-stats", "HUSKY": "11e-04-husky-stats", "GREYHOUND": "11e-05-greyhound-stats"}
	for id: String in Normal11E.CHARACTERS:
		await select_ui(lab, lab.template_selector, id)
		var definition: Resource = Normal11E.get_character(id)
		var preview: Variant = lab.preview_source
		var stats: Array = [preview.max_hp, preview.attack_power, preview.agility, preview.spell_power, preview.composure, preview.max_ap, preview.move_range_per_ap, preview.attack_range]
		var expected: Array = [definition.stats.max_hp, definition.stats.attack_power, definition.stats.agility, definition.stats.spell_power, definition.stats.composure, definition.max_ap, definition.move_range, definition.attack_range]
		suite.check(stats == expected and lab.template_drafts.DOG_A == id and lab.characters.DOG_A == definition, "Actual template menu reads the formal five-stat and action definition: " + id)
		suite.check(lab.drafts.DOG_A.active_skill_ids == definition.default_loadout.active_skill_ids and lab.drafts.DOG_A.trait_id == definition.default_loadout.trait_id, "Template change starts its own default build: " + id)
		suite.check(lab.stats_label.text.contains(definition.display_name) and not lab.stats_label.text.contains(String.chr(0xfffd)), "Chinese breed and stat text remains valid: " + id)
		rows.append({"id": id, "stats": stats, "name": definition.display_name})
		if screenshots.has(id): await suite.capture(screenshots[id])
	suite.check(runtime() == before, "Editing all sixteen template drafts leaves the running battle unchanged")
	await select_ui(lab, lab.template_selector, "POODLE")
	lab.scroll.scroll_vertical = 0
	await suite.process_frame
	await suite.click_in_window_v2(lab, lab.slot_selectors[0].get_global_rect().get_center())
	await suite.capture("11e-06-thirty-six-skill-menu")
	await suite.cancel_input(false)
	await suite.click_in_window_v2(lab, lab.trait_selector.get_global_rect().get_center())
	await suite.capture("11e-07-sixteen-trait-menu")
	await suite.cancel_input(false)
	for index: int in 3:
		await select_ui(lab, lab.slot_selectors[index], ["inspire", "arcane_bolt", "fortifying_hymn"][index])
	await select_ui(lab, lab.trait_selector, "tactical_relay")
	suite.check(lab.synergy_label.text.contains("供给") and lab.synergy_label.text.contains("利用") and lab.synergy_label.text.contains("协同包") and lab.synergy_label.text.contains("直接联动"), "Inspector exposes explicit setup, payoff, packages and current direct edges")
	lab.scroll.ensure_control_visible(lab.synergy_label)
	await suite.process_frame
	await suite.capture("11e-08-synergy-inspector")
	await click_offer_simulator(lab)
	var expected_plan: Dictionary = Planner11E.plan(suite.SkillsV2.SKILLS.values(), lab.drafts.DOG_A.active_skill_ids, int(lab.offer_seed.value))
	suite.check(lab.last_offer_plan == expected_plan and lab.last_offer_plan.ids.size() == 3 and lab.last_offer_plan.slots[0].selected_role == "COMPLEMENT", "Real simulator click displays the single deterministic plan used by the offer API")
	suite.check(lab.offer_label.text.contains("DEBUG / FUTURE_RUN_FOUNDATION") and lab.drafts.DOG_A.active_skill_ids == ["inspire", "arcane_bolt", "fortifying_hymn"], "Simulation is explicitly a debug foundation and grants no skills")
	var plan: Dictionary = lab.last_offer_plan.duplicate(true)
	for screenshot: String in ["11e-34-complement-offer", "11e-35-bridge-offer", "11e-36-wildcard-offer"]:
		lab.scroll.ensure_control_visible(lab.offer_label)
		await suite.process_frame
		await suite.capture(screenshot)
	fit(lab, "Inspector and offer simulation")
	lab.scroll.ensure_control_visible(lab.offer_seed)
	await suite.process_frame
	var seed_rect: Rect2 = lab.offer_seed.get_global_rect()
	await suite.click_in_window_v2(lab, Vector2(seed_rect.end.x - 6, seed_rect.position.y + seed_rect.size.y / 4.0))
	suite.check(int(lab.offer_seed.value) == 1 and lab.last_offer_plan.is_empty(), "Actual seed spinner changes seed and clears the stale offer plan")
	await click_offer_simulator(lab)
	suite.check(lab.last_offer_plan == Planner11E.plan(suite.SkillsV2.SKILLS.values(), lab.drafts.DOG_A.active_skill_ids, 1), "Actual second simulation uses the newly entered seed")
	lab_observations["template_menu"] = rows
	lab_observations["simulated_plan"] = plan
	# A second slot may share a template without sharing its equipment or test stats.
	await suite.choose_option_v2(lab.character_selector, 1)
	await select_ui(lab, lab.template_selector, "POODLE")
	for index: int in 3: await select_ui(lab, lab.slot_selectors[index], ["repulsion_pulse", "pin_down", "disrupt"][index])
	await select_ui(lab, lab.trait_selector, "anchor_stance")
	await select_ui(lab, lab.preset_selector, "HUNTER")
	suite.check(lab.template_drafts.DOG_A == lab.template_drafts.DOG_B and lab.drafts.DOG_A != lab.drafts.DOG_B and lab.drafts.DOG_A.active_skill_ids != lab.drafts.DOG_B.active_skill_ids and lab.stat_drafts.DOG_A == "" and lab.stat_drafts.DOG_B == "HUNTER", "Two Poodles keep independent slot builds and stat presets")
	var actor: Variant = suite.dogs[0]
	actor.hp = 1
	actor.ap = 0
	actor.stress = 4
	actor.statuses.apply("weak")
	actor.skill_cooldowns["bodyguard"] = 2
	actor.action_memory.record_card()
	actor.action_memory.record_active_move(2)
	actor.trait_runtime.used = true
	actor.trait_runtime.trigger_count = 9
	var old: Node = suite.battle
	await suite.click_in_window_v2(lab, lab.restart_button.get_global_rect().get_center())
	await suite.await_rebuilt_battle(old)
	suite.check(suite.battle.template_overrides == {"DOG_A": "POODLE", "DOG_B": "POODLE"}, "Actual Apply passes stable slot/template mappings to the fresh battle")


func check_slots(description: String) -> void:
	suite.check(suite.dogs.map(func(unit): return unit.character_id) == ["POODLE", "POODLE"] and suite.dogs.map(func(unit): return unit.build_slot_id) == ["DOG_A", "DOG_B"] and suite.dogs.map(func(unit): return unit.marker) == ["A", "B"], description + " retains two distinct team slots and map markers for one template")
	suite.check(suite.dogs[0].loadout.active_skill_ids == ["inspire", "arcane_bolt", "fortifying_hymn"] and suite.dogs[0].loadout.trait_id == "tactical_relay" and suite.dogs[1].loadout.active_skill_ids == ["repulsion_pulse", "pin_down", "disrupt"] and suite.dogs[1].loadout.trait_id == "anchor_stance", description + " preserves the different three-skill / one-Trait builds")
	suite.check(suite.stat_signature_11bc(suite.dogs[0]) == [9, 2, 5, 8, 7] and suite.stat_signature_11bc(suite.dogs[1]) == [10, 6, 7, 1, 2], description + " preserves formal Poodle versus independent Hunter test stats")
	suite.check(suite.clean_runtime_v2() and suite.dogs.all(func(unit): return not unit.action_memory.used_card_this_turn and unit.action_memory.active_move_hexes_this_turn == 0 and not unit.trait_runtime.used and unit.trait_runtime.trigger_count == 0) and suite.dogs[0].action_memory != suite.dogs[1].action_memory and suite.dogs[0].trait_runtime != suite.dogs[1].trait_runtime, description + " starts fresh independent runtime, AP, Memory, selection and shared deck")
	suite.check(suite.battle.character_lab.pool_builds_applied.get_connections().size() == 1 and suite.battle.character_lab.offer_generated.get_connections().size() == 1 and suite.battle.end_turn_button.pressed.get_connections().size() == 1, description + " connects new actions exactly once")


func duplicate_slot_checks() -> void:
	check_slots("Template apply")
	var old: Node = suite.battle
	for entry: Dictionary in [{"DOG_A": "HEAVY_MASTIFF"}, {"UNKNOWN_SLOT": "POODLE"}, {"DOG_A": "UNKNOWN_TEMPLATE"}, {"DOG_A": 7}]:
		suite.check(not suite.battle.apply_builds({}, {}, entry) and suite.battle == old and not suite.battle._map_switch_pending, "Invalid template override is rejected before destructive restart: " + str(entry))
	var lab: Variant = await show_lab()
	suite.check(lab.character_ids == ["DOG_A", "DOG_B"] and lab.template_drafts == {"DOG_A": "POODLE", "DOG_B": "POODLE"}, "Reopening the lab does not collapse equal-template team slots")
	lab.hide()
	for index: int in [3, 2]:
		old = suite.battle
		suite.battle.select_battlefield(index)
		await suite.await_rebuilt_battle(old)
		check_slots("Rectangular map switch")
		if index == 3: await suite.capture("11e-39-rect-expanded-normal-build")
	old = suite.battle
	suite.check(suite.battle.load_encounter(suite.Encounters.ENCOUNTERS[0]), "Encounter switch accepts the original encounter with pooled character builds")
	await suite.await_rebuilt_battle(old)
	check_slots("Encounter switch")
	force_turn(suite.dogs[0])
	await suite.click_hex(suite.dogs[0].hex_coordinate)
	suite.check(suite.battle.selected_unit == suite.dogs[0] and not suite.battle.movement_range.is_empty(), "Applied normal template still uses real selection and BFS movement")
	var origin: Vector2i = suite.dogs[0].hex_coordinate
	var ap: int = suite.dogs[0].ap
	var target: Vector2i = suite.battle.movement_range[0]
	await suite.click_hex(target)
	suite.check(suite.dogs[0].hex_coordinate == target and suite.dogs[0].ap == ap - 1 and not suite.battle.grid.is_occupied(origin) and suite.battle.grid.is_occupied(target), "Applied template moves through occupancy and pays one AP")


func special_readonly_checks() -> void:
	for id: String in ["HEAVY_MASTIFF", "KILLER_HOUND"]:
		var definition: Resource = suite.Characters11D.CHARACTERS[id]
		var owner: Variant = await fresh(definition)
		var lab: Variant = await show_lab()
		suite.check(lab.template_selector.disabled and lab.offer_button.disabled and lab.restart_button.disabled and lab.slot_selectors.all(func(value): return value.disabled) and lab.trait_selector.disabled and lab.preset_selector.disabled, "SPECIAL character remains read-only in every pooled normal-build control: " + id)
		suite.check(lab.characters[owner.build_slot_id] == definition and not suite.battle.apply_builds({}, {}, {owner.build_slot_id: "POODLE"}), "SPECIAL cannot be converted through a normal template override: " + id)
		await suite.capture("11e-37-heavy-fixed-build" if id == "HEAVY_MASTIFF" else "11e-38-killer-fixed-build")
		lab.hide()


func sandbox_lab_checks() -> void:
	if is_instance_valid(suite.battle):
		suite.battle.shutdown()
		suite.battle.free()
	suite.battle = null
	suite.sandbox = suite.SandboxScene.instantiate()
	suite.sandbox.initial_scenario_index = 14
	suite.root.add_child(suite.sandbox)
	suite.current_scene = suite.sandbox
	await suite.process_frame
	await suite.process_frame
	suite.bind_special_sandbox_11d()
	suite.check(suite.Sandbox.SCENARIOS.size() == 16 and suite.sandbox.scenario_index == 14, "Scene 15 remains the original character lab within sixteen scenarios")
	suite.sandbox.show_character_lab()
	await suite.process_frame
	var lab: Variant = suite.sandbox.character_lab
	fit(lab, "Scene 15 character lab")
	await select_ui(lab, lab.template_selector, "TIANYUAN_HOUND")
	for index: int in 3: await select_ui(lab, lab.slot_selectors[index], ["battering_ram", "gravity_grip", "follow_through"][index])
	await select_ui(lab, lab.trait_selector, "momentum")
	lab.scroll.ensure_control_visible(lab.offer_button)
	await suite.process_frame
	await suite.click_in_window_v2(lab, lab.offer_button.get_global_rect().get_center())
	var metrics: Dictionary = suite.diagnostics.synergy_metrics
	suite.check(metrics.offer_complement_count == 1 and metrics.offer_bridge_count == 1 and metrics.offer_wildcard_count == 1, "Scene 15 records each actual simulator role once from its published plan")
	lab.scroll.ensure_control_visible(lab.offer_label)
	await suite.process_frame
	await suite.capture("11e-40-scene15-character-synergy-lab")
	var old: Node = suite.battle
	await suite.click_in_window_v2(lab, lab.restart_button.get_global_rect().get_center())
	await suite.process_frame
	await suite.process_frame
	suite.bind_special_sandbox_11d()
	suite.check(not is_instance_valid(old) and suite.sandbox.template_overrides.DOG_A == "TIANYUAN_HOUND" and suite.dogs[0].character_id == "TIANYUAN_HOUND" and suite.dogs[0].build_slot_id == "DOG_A" and suite.dogs[0].loadout.trait_id == "momentum", "Scene 15 Apply rebuilds the actual scenario through stable slot configuration")
	old = suite.battle
	suite.sandbox.restart_scenario()
	await suite.process_frame
	suite.bind_special_sandbox_11d()
	suite.check(not is_instance_valid(old) and suite.dogs[0].character_id == "TIANYUAN_HOUND" and suite.dogs[0].loadout.active_skill_ids == ["battering_ram", "gravity_grip", "follow_through"] and suite.dogs[0].action_memory.active_move_hexes_this_turn == 0 and suite.dogs[0].trait_runtime.trigger_count == 0, "Scene 15 restart retains template/build and clears runtime")
	lab_observations["sandbox"] = {"scenario_count": suite.Sandbox.SCENARIOS.size(), "template_overrides": suite.sandbox.template_overrides.duplicate(), "metrics_before_restart": metrics.duplicate()}

extends Resource

const RunScene = preload("res://scenes/run_test.tscn")
const Controller = preload("res://run/run_controller.gd")
const SetupUI = preload("res://run/run_setup_ui.gd")
const State = preload("res://run/run_state.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Traits = preload("res://traits/trait_catalog.gd")
var suite: Variant


func run(test_suite: Variant) -> void:
	suite = test_suite
	var before: Dictionary = suite.definitions_snapshot_12a()
	await setup_ui_checks()
	controller_boundary_checks()
	suite.check(suite.definitions_snapshot_12a() == before, "Run Setup edits and accepted/rejected Start requests preserve all shared definitions")


func fresh(viewport_size: Vector2i) -> Controller:
	if is_instance_valid(suite.run_screen):
		suite.run_screen.shutdown()
		suite.run_screen.free()
	if is_instance_valid(suite.battle):
		suite.battle.shutdown()
		suite.battle.free()
	suite.battle = null
	suite.root.size = viewport_size
	var screen: Controller = RunScene.instantiate() as Controller
	suite.run_screen = screen
	suite.root.add_child(screen)
	screen.set_route_profile(preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	suite.current_scene = screen
	await suite.process_frame
	await suite.process_frame
	screen.setup_ui.start_requested.disconnect(screen.start_run)
	screen.setup_ui.start_requested.connect(screen.prepare_run)
	return screen


func choose(ui: SetupUI, selector: OptionButton, id: String) -> void:
	if ui.scroll.is_ancestor_of(selector):
		ui.scroll.ensure_control_visible(selector)
		await suite.process_frame
	var index: int = suite.option_metadata_index_11bc(selector, id)
	suite.check(index >= 0, "Run dropdown contains stable data ID: " + id)
	if index >= 0:
		await suite.choose_option_v2(selector, index)


func metadata_ids(selector: OptionButton) -> Array[String]:
	var ids: Array[String] = []
	for index: int in selector.item_count:
		ids.append(String(selector.get_item_metadata(index)))
	ids.sort()
	return ids


func assert_fit(screen: Controller, size: Vector2i) -> void:
	var viewport: Rect2 = suite.root.get_visible_rect()
	var ui: SetupUI = screen.setup_ui
	suite.check(viewport.encloses(screen.get_global_rect()) and viewport.encloses(ui.scroll.get_global_rect()), "Run Setup and its scroll remain inside viewport: " + str(size))
	suite.check(viewport.encloses(ui.start_button.get_global_rect()) and viewport.encloses(ui.quick_start_button.get_global_rect()), "Run Setup keeps both Start actions reachable: " + str(size))
	suite.check(ui.start_button.visible and ui.quick_start_button.visible and ui.scroll.visible, "Run Setup presents scrollable content and visible action buttons: " + str(size))


func setup_ui_checks() -> void:
	var screen := await fresh(Vector2i(1152, 648))
	var ui: SetupUI = screen.setup_ui
	assert_fit(screen, Vector2i(1152, 648))
	var expected_templates: Array = Normal.CHARACTERS.keys()
	expected_templates.sort()
	var expected_skills: Array = Skills.SKILLS.keys()
	expected_skills.append("")
	expected_skills.sort()
	var expected_traits: Array = Traits.TRAITS.keys()
	expected_traits.append("")
	expected_traits.sort()
	suite.check(ui.template_selectors.size() == 2 and ui.skill_selectors.size() == 2 and ui.trait_selectors.size() == 2 and ui.stats_labels.size() == 2, "Run Setup exposes exactly two party slots, with independent controls")
	for slot: int in 2:
		var template: OptionButton = ui.template_selectors[slot]
		suite.check(metadata_ids(template) == expected_templates and template.item_count == 16, "Each template dropdown contains exactly sixteen NORMAL templates and excludes SPECIAL: " + str(slot))
		suite.check(ui.skill_selectors[slot].size() == 2, "Each initial member exposes exactly two active-skill selectors: " + str(slot))
		for skill_slot: int in 2:
			var selector: OptionButton = ui.skill_selectors[slot][skill_slot]
			suite.check(metadata_ids(selector) == expected_skills and selector.item_count == 37, "Initial skill dropdown contains None plus all thirty-six formal skills, without TEST/SPECIAL: %d/%d" % [slot, skill_slot])
		var trait_selector: OptionButton = ui.trait_selectors[slot]
		suite.check(metadata_ids(trait_selector) == expected_traits and trait_selector.item_count == 17, "Each Trait dropdown contains None plus sixteen NORMAL Traits: " + str(slot))
	var visible_text := label_text(ui)
	suite.check(visible_text.contains("开发期全解锁池") and not visible_text.contains(String.chr(0xfffd)), "Run Setup clearly identifies the development pool and displays intact Chinese text")
	suite.check(not ["BULWARK", "HUNTER", "MYSTIC", "BALANCED"].any(func(id: String) -> bool: return visible_text.contains(id)), "Run Setup exposes formal template stats without Sandbox stat presets")
	await suite.capture("12a-01-setup")
	await suite.click_at(ui.template_selectors[0].get_global_rect().get_center())
	suite.check(ui.template_selectors[0].get_popup().visible, "A real mouse click opens the sixteen-character pool")
	await suite.capture("12a-02-sixteen-templates")
	await suite.cancel_input(false)
	var previous_seed: int = int(ui.seed_input.value)
	var spinner: Rect2 = ui.seed_input.get_global_rect()
	await suite.click_at(Vector2(spinner.end.x - 6, spinner.position.y + spinner.size.y / 4.0))
	suite.check(int(ui.seed_input.value) == previous_seed + 1, "Real seed spinner input increments the configured Run seed")
	await suite.click_at(ui.quick_start_button.get_global_rect().get_center())
	suite.check(screen.run_state != null and screen.run_state.run_phase == State.RunPhase.READY and screen.run_state.run_seed == int(ui.seed_input.value), "Quick Start uses the entered seed and reaches READY through the Start contract")
	if screen.run_state == null:
		return
	suite.check(screen.run_state.party_members.map(func(member: Member) -> String: return member.template_id) == ["DOG_A", "DOG_B"] and screen.run_state.party_members[0].active_skill_ids == ["bodyguard", "battering_ram", ""] and screen.run_state.party_members[1].active_skill_ids == ["mark_prey", "rescue_step", ""] and screen.run_state.party_members.all(func(member: Member) -> bool: return member.trait_id.is_empty()), "Quick Start selects the approved Dog A/B two-skill builds without Traits")
	suite.check(screen.find_child("HexGrid", true, false) == null and not is_instance_valid(suite.battle), "Step 12A-2 preparation reaches READY without constructing a Battle")
	await suite.capture("12a-03-initial-build")
	var template_rows: Array[Dictionary] = []
	for id: String in Normal.CHARACTERS:
		await choose(ui, ui.template_selectors[0], id)
		await choose(ui, ui.skill_selectors[0][0], "bodyguard")
		await choose(ui, ui.skill_selectors[0][1], "battering_ram")
		await choose(ui, ui.trait_selectors[0], "")
		var definition := Normal.get_character(id)
		var stats_label: Label = ui.stats_labels[0]
		var expected_stats: Array[String] = ["生命 %d" % definition.stats.max_hp, "攻击 %d" % definition.stats.attack_power, "敏捷 %d" % definition.stats.agility, "法术 %d" % definition.stats.spell_power, "沉着 %d" % definition.stats.composure]
		suite.check(stats_label.text.contains(definition.display_name) and expected_stats.all(func(text: String) -> bool: return stats_label.text.contains(text)) and not stats_label.text.contains(String.chr(0xfffd)), "Actual template selection displays the formal name and five correct stats in Chinese: " + id)
		await suite.click_at(ui.start_button.get_global_rect().get_center())
		suite.check(screen.run_state != null and screen.run_state.run_phase == State.RunPhase.READY and screen.run_state.party_members[0].template_id == id and screen.run_state.party_members[0].current_hp == definition.stats.max_hp, "Every NORMAL template can start as Slot 1 using its formal HP: " + id)
		template_rows.append({"template_id": id, "display_name": definition.display_name, "max_hp": definition.stats.max_hp})
	await choose(ui, ui.template_selectors[0], "POODLE")
	await choose(ui, ui.template_selectors[1], "POODLE")
	for slot: int in 2:
		await choose(ui, ui.skill_selectors[slot][0], "bodyguard")
		await choose(ui, ui.skill_selectors[slot][1], "battering_ram" if slot == 0 else "mark_prey")
		await choose(ui, ui.trait_selectors[slot], "" if slot == 0 else "thick_fur")
	await suite.click_at(ui.start_button.get_global_rect().get_center())
	var duplicate := screen.run_state
	suite.check(duplicate.party_members[0].template_id == "POODLE" and duplicate.party_members[1].template_id == "POODLE" and duplicate.party_members[0].run_member_id != duplicate.party_members[1].run_member_id, "Two real template dropdowns accept Poodles with separate Run IDs")
	var other_before := duplicate.party_members[1].export_data()
	duplicate.party_members[0].current_hp = 1
	duplicate.party_members[0].current_stress = 4
	duplicate.party_members[0].active_skill_ids[0] = "backstab"
	suite.check(duplicate.party_members[1].export_data() == other_before, "Duplicate templates keep independent HP, Stress, skills and Trait Runtime data")
	await suite.capture("12a-27-duplicate-templates")
	var preserved := duplicate.export_data()
	await choose(ui, ui.skill_selectors[0][1], "bodyguard")
	suite.check(not ui.validate_selection().is_empty() and not ui.error_label.text.is_empty(), "Real duplicate skill selection reports an explicit Setup error")
	await suite.click_at(ui.start_button.get_global_rect().get_center())
	suite.check(screen.run_state == duplicate and duplicate.export_data() == preserved, "Invalid duplicate initial skills cannot replace the active candidate Run")
	await choose(ui, ui.skill_selectors[0][1], "")
	suite.check(not ui.validate_selection().is_empty(), "A missing second active skill is illegal")
	await suite.click_at(ui.start_button.get_global_rect().get_center())
	suite.check(screen.run_state == duplicate, "Start refuses a one-skill initial member")
	await choose(ui, ui.skill_selectors[0][0], "")
	suite.check(not ui.validate_selection().is_empty(), "Two empty active selectors are illegal")
	await suite.click_at(ui.start_button.get_global_rect().get_center())
	suite.check(screen.run_state == duplicate, "Start refuses a zero-skill initial member")
	await choose(ui, ui.skill_selectors[0][0], "bodyguard")
	await choose(ui, ui.skill_selectors[0][1], "battering_ram")
	await choose(ui, ui.trait_selectors[0], "")
	suite.check(ui.validate_selection().is_empty() and ui.get_members().size() == 2, "None Trait is legal once each member has two unique active skills")
	await suite.click_at(ui.start_button.get_global_rect().get_center())
	suite.check(screen.run_state != duplicate and screen.run_state.party_members[0].trait_id.is_empty(), "Valid Start creates a new candidate with an optional empty Trait")
	assert_fit(screen, Vector2i(1152, 648))
	suite.root.size = Vector2i(1280, 800)
	await suite.process_frame
	await suite.process_frame
	assert_fit(screen, Vector2i(1280, 800))
	suite.ecosystem_observations["run_setup"] = {"templates_started": template_rows, "supported_viewports": [[1152, 648], [1280, 800]], "duplicate_template": "POODLE", "battle_created_in_step2": false}


func controller_boundary_checks() -> void:
	var screen: Controller = suite.run_screen as Controller
	var accepted: State = screen.run_state
	var invalid_parties: Array = [[], [Member.create_for_setup("ONE", "DOG_A", ["bodyguard", "battering_ram"])], [null, null], [{"template_id": "DOG_A"}, "DOG_B"]]
	invalid_parties.append([
		Member.create_for_setup("ONE", "DOG_A", ["bodyguard", "battering_ram"]),
		Member.create_for_setup("TWO", "DOG_B", ["mark_prey", "rescue_step"]),
		Member.create_for_setup("THREE", "POODLE", ["bodyguard", "battering_ram"]),
	])
	for members: Array in invalid_parties:
		suite.check(not screen.prepare_run(77, members) and screen.run_state == accepted and not screen.validation_error.is_empty(), "Controller rejects malformed or wrong-sized party arrays before replacing accepted Runtime")
	for invalid_ids: Array in [["bodyguard", "battering_ram"], ["", "bodyguard", "battering_ram"], ["bodyguard", "battering_ram", "mark_prey"]]:
		var member := Member.create_for_setup("ONE", "DOG_A", ["bodyguard", "battering_ram"])
		member.active_skill_ids.assign(invalid_ids)
		var other := Member.create_for_setup("TWO", "DOG_B", ["mark_prey", "rescue_step"])
		suite.check(not screen.prepare_run(77, [member, other]) and screen.run_state == accepted, "Controller rejects a noncanonical initial three-slot Runtime: " + str(invalid_ids))
	var max_hp: int = Normal.get_character("DOG_A").stats.max_hp
	for values: Dictionary in [{"hp": max_hp + 1, "stress": 0}, {"hp": 0, "stress": 0}, {"hp": max_hp, "stress": -1}, {"hp": max_hp, "stress": 7}]:
		var member := Member.create_for_setup("ONE", "DOG_A", ["bodyguard", "battering_ram"])
		member.current_hp = int(values.hp)
		member.current_stress = int(values.stress)
		var other := Member.create_for_setup("TWO", "DOG_B", ["mark_prey", "rescue_step"])
		suite.check(not screen.prepare_run(77, [member, other]) and screen.run_state == accepted, "Controller refuses an initial HP or Stress outside formal Runtime bounds: " + str(values))
	var state := State.new(77, "", preload("res://run/reward_offer_mode.gd").Mode.RANDOM_THREE, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	state.party_members.append(Member.create_for_setup("ONE", "DOG_A", ["bodyguard", "battering_ram"]))
	state.party_members.append(Member.create_for_setup("TWO", "DOG_B", ["mark_prey", "rescue_step"]))
	state.current_room_index = 1
	suite.check(not state.validate_setup().is_empty() and not state.transition_to(State.RunPhase.READY), "A new Run cannot start from a later room index")


func label_text(node: Node) -> String:
	var values: String = (node as Label).text if node is Label else ""
	for child: Node in node.get_children():
		values += "\n" + label_text(child)
	return values

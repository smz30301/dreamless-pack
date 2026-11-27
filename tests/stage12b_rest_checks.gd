extends Resource

const Helpers = preload("res://tests/stage12a_result_checks.gd")
const CardChecks = preload("res://tests/stage12b_cards_checks.gd")
const State = preload("res://run/run_state.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Model = preload("res://run/run_rest_model.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Character = preload("res://characters/character_data.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Result = preload("res://run/battle_result_data.gd")
const Battle = preload("res://scripts/battle_test.gd")
const Player = preload("res://scripts/test_unit.gd")
var suite: Variant
var helpers: Resource
var card_checks: Resource
var observations: Dictionary = {"sample_type": "DEBUG_ASSISTED", "controlled_combat_fixture": true, "natural_difficulty_inference": false}


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	card_checks = CardChecks.new()
	card_checks.suite = suite
	card_checks.helpers = helpers
	var before: Dictionary = suite.definitions_snapshot_12a()
	formula_checks()
	model_checks()
	await single_heal_ui_checks()
	await stress_ui_checks()
	await group_ui_checks()
	await dead_and_full_ui_checks()
	suite.check(suite.definitions_snapshot_12a() == before, "Rest calculation, recovery, Skip and true UI preserve all shared definitions")
	suite.ecosystem_observations["rest_node"] = observations.duplicate(true)


func rest_state(seed_value: int = 42, party: Array = []) -> State:
	var state := State.new(seed_value, "", preload("res://run/reward_offer_mode.gd").Mode.RANDOM_THREE, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	state.party_members.assign(helpers.members() if party.is_empty() else party)
	if not state.initialize_route_graph().is_empty() or not state.transition_to(State.RunPhase.READY) or not state.transition_to(State.RunPhase.ROUTE_SELECTION): return state
	state.select_route_node(state.route_graph.get_available_node_ids()[0])
	state.transition_to(State.RunPhase.IN_BATTLE)
	state.transition_to(State.RunPhase.BATTLE_RESULT)
	state.complete_route_node({"result_type": "VICTORY", "controlled_data_fixture": true})
	state.transition_to(State.RunPhase.SKILL_REWARD)
	state.transition_to(State.RunPhase.ROUTE_SELECTION)
	for id: String in state.route_graph.get_available_node_ids():
		if state.route_graph.get_node(id).node_type == RouteNode.NodeType.REST:
			state.select_route_node(id)
			break
	return state


func configured_party(first_template: String, second_template: String = "DOG_B") -> Array[Member]:
	return helpers.members(first_template, second_template)


func options_by_id(model: RefCounted) -> Dictionary:
	var options: Dictionary = {}
	for option: Dictionary in model.get_options(): options[option.id] = option
	return options


func build_facts(state: State) -> Dictionary:
	var rows: Array[Dictionary] = []
	for member: Member in state.party_members:
		rows.append({"id": member.run_member_id, "template": member.template_id, "skills": member.active_skill_ids.duplicate(), "trait": member.trait_id, "alive": member.is_alive, "battles_survived": member.battles_survived})
	return {"party": rows, "deck": state.run_deck_state.export_data()}


func formula_checks() -> void:
	var formulas: Array[Dictionary] = []
	for definition in Normal.get_characters():
		var maximum: int = definition.stats.max_hp
		var single_expected: int = ceili(float(maximum) * 0.35)
		var group_expected: int = ceili(float(maximum) * 0.15)
		var party: Array = configured_party(definition.character_id)
		party[0].current_hp = 1
		party[0].current_stress = 5
		var state := rest_state(42, party)
		var model := Model.new(state)
		suite.check(model.begin_node() and model.select_member("RUN_DOG_1") and model.choose_option("HEAL_SINGLE") and state.party_members[0].current_hp == mini(maximum, 1 + single_expected) and state.party_members[0].current_stress == 5, "Single Rest uses the real template maximum and ceil(35%) rather than a hardcoded HP value: " + definition.character_id)
		party = configured_party(definition.character_id)
		party[0].current_hp = 1
		party[0].current_stress = 5
		party[1].current_hp = 1
		party[1].current_stress = 1
		state = rest_state(42, party)
		model = Model.new(state)
		var second_maximum: int = Normal.get_character(party[1].template_id).stats.max_hp
		suite.check(model.begin_node() and model.choose_option("GROUP") and state.party_members[0].current_hp == mini(maximum, 1 + group_expected) and state.party_members[0].current_stress == 4 and state.party_members[1].current_hp == mini(second_maximum, 1 + ceili(float(second_maximum) * 0.15)) and state.party_members[1].current_stress == 0, "Group Rest computes ceil(15%) separately for both real templates and reduces each living member's Stress by one: " + definition.character_id)
		party = configured_party(definition.character_id)
		party[0].current_hp = maximum - 1
		state = rest_state(42, party)
		model = Model.new(state)
		suite.check(model.begin_node() and model.select_member("RUN_DOG_1") and model.choose_option("HEAL_SINGLE") and state.party_members[0].current_hp == maximum, "Single recovery clamps to the selected template's maximum HP: " + definition.character_id)
		formulas.append({"template_id": definition.character_id, "max_hp": maximum, "single_heal": single_expected, "group_heal": group_expected})
	observations["template_formulas"] = formulas


func model_checks() -> void:
	var state := rest_state()
	state.party_members[0].current_hp = 4
	state.party_members[0].current_stress = 5
	state.party_members[0].trait_id = "thick_fur"
	state.party_members[1].current_hp = 5
	state.party_members[1].current_stress = 1
	var model := Model.new(state)
	var initial_facts: Array = card_checks.party_facts(state)
	var build_before := build_facts(state)
	suite.check(state.run_phase == State.RunPhase.REST_NODE and model.begin_node() and not model.resolved and model.recipient_id.is_empty() and card_checks.party_facts(state) == initial_facts, "Two-member Rest begins unresolved without selecting or automatically recovering a member")
	var options: Dictionary = options_by_id(model)
	suite.check(options.size() == 3 and options.HEAL_SINGLE.disabled and options.STRESS_SINGLE.disabled and not options.GROUP.disabled and Result.is_plain(model.get_options()), "Rest has exactly three value-based options and requires a recipient only for single-target recovery")
	var before: Dictionary = state.export_data()
	suite.check(not model.choose_option("HEAL_SINGLE") and not model.choose_option("STRESS_SINGLE") and not model.choose_option("UNKNOWN") and not model.select_member("UNKNOWN") and state.export_data() == before, "Invalid Rest option, missing target or unknown target is rejected without mutation")
	suite.check(model.select_member("RUN_DOG_1") and model.get_recipient() == state.party_members[0] and not options_by_id(model).HEAL_SINGLE.disabled and not options_by_id(model).STRESS_SINGLE.disabled and state.export_data() == before, "Choosing a Rest recipient enables applicable single options but does not apply recovery")
	var exported: Array = model.get_options()
	exported[0].disabled = true
	exported[0].title = "CHANGED"
	suite.check(not options_by_id(model).HEAL_SINGLE.disabled and not options_by_id(model).HEAL_SINGLE.title.contains("CHANGED"), "Returned Rest options cannot mutate the model's real availability or labels")
	suite.check(model.choose_option("STRESS_SINGLE") and model.resolved and state.party_members[0].current_stress == 2 and state.party_members[0].current_hp == 4 and state.party_members[1].current_stress == 1 and build_facts(state) == build_before and state.run_phase == State.RunPhase.REST_NODE and state.rest_history.size() == 1 and state.rest_history[0] == model.last_change and Result.is_plain(model.last_change), "Single Stress recovery changes only the selected member from five to two and records one plain Rest result without advancing")
	var resolved: Dictionary = state.export_data()
	suite.check(not model.choose_option("GROUP") and not model.choose_option("HEAL_SINGLE") and not model.skip() and not model.select_member("RUN_DOG_2") and state.export_data() == resolved, "Resolved Rest refuses second recovery, Skip or target switch")
	var restored := Model.new(state)
	suite.check(restored.begin_node() and restored.resolved and restored.last_change == model.last_change and not restored.choose_option("GROUP") and state.export_data() == resolved, "Rest model reconstruction restores resolution without applying recovery twice")
	var clamped_state := rest_state()
	clamped_state.party_members[0].current_stress = 1
	var clamped := Model.new(clamped_state)
	suite.check(clamped.begin_node() and clamped.select_member("RUN_DOG_1") and clamped.choose_option("STRESS_SINGLE") and clamped_state.party_members[0].current_stress == 0, "Single Stress reduction clamps at zero instead of producing negative Stress")
	var full_state := rest_state()
	var full := Model.new(full_state)
	var full_facts: Array = card_checks.party_facts(full_state)
	suite.check(full.begin_node() and full.select_member("RUN_DOG_1") and options_by_id(full).HEAL_SINGLE.disabled and options_by_id(full).STRESS_SINGLE.disabled and options_by_id(full).GROUP.disabled and not full.choose_option("HEAL_SINGLE") and not full.choose_option("STRESS_SINGLE") and not full.choose_option("GROUP") and full.skip() and full.resolved and card_checks.party_facts(full_state) == full_facts and full_state.rest_history.size() == 1, "A fully healthy zero-Stress party disables ineffective options while Skip safely resolves the Rest node")
	var dead_state := rest_state()
	dead_state.party_members[0].current_hp = 4
	dead_state.party_members[0].current_stress = 5
	dead_state.party_members[1].current_hp = 0
	dead_state.party_members[1].is_alive = false
	dead_state.party_members[1].current_stress = 5
	var dead := Model.new(dead_state)
	suite.check(dead.begin_node() and dead.recipient_id == "RUN_DOG_1" and not dead.select_member("RUN_DOG_2") and dead.choose_option("GROUP") and dead_state.party_members[0].current_hp == 6 and dead_state.party_members[0].current_stress == 4 and dead_state.party_members[1].current_hp == 0 and not dead_state.party_members[1].is_alive and dead_state.party_members[1].current_stress == 5, "Rest automatically targets the only living member and Group never heals, reduces Stress for or resurrects a dead member")
	var skip_state := rest_state()
	skip_state.party_members[0].current_hp = 3
	skip_state.party_members[0].current_stress = 5
	var skip := Model.new(skip_state)
	var skip_facts: Array = card_checks.party_facts(skip_state)
	var skip_build := build_facts(skip_state)
	suite.check(skip.begin_node() and skip.skip() and skip.resolved and card_checks.party_facts(skip_state) == skip_facts and build_facts(skip_state) == skip_build and skip_state.rest_history.size() == 1, "Rest Skip without a target applies no recovery or compensation and preserves skills, traits and shared deck")
	var stale_state := rest_state()
	var stale := Model.new(stale_state)
	stale_state.run_phase = State.RunPhase.ROUTE_SELECTION
	suite.check(not stale.begin_node() and not stale.select_member("RUN_DOG_1") and not stale.choose_option("GROUP") and not stale.skip() and stale_state.rest_history.is_empty(), "Rest actions are rejected outside the active Rest node phase")
	var all_dead_state := rest_state()
	for member: Member in all_dead_state.party_members:
		member.current_hp = 0
		member.is_alive = false
	var all_dead := Model.new(all_dead_state)
	suite.check(not all_dead.begin_node() and not all_dead.choose_option("GROUP") and not all_dead.select_member("RUN_DOG_1"), "A wiped party cannot use Rest as an implicit resurrection path")
	var special_state := rest_state()
	special_state.party_members[1].character_kind = Character.CharacterKind.SPECIAL
	var special := Model.new(special_state)
	suite.check(special.begin_node() and not special.select_member("RUN_DOG_2"), "NORMAL Rest recipient controls do not silently equip or alter a SPECIAL member")


func click_button(button: Button, label: String) -> void:
	await card_checks.click_button(button, "Rest " + label)


func option_button(screen: Node, option_id: String) -> Button:
	return card_checks.choice_button(screen, option_id)


func rest_node_fixture(screen: Node, first_hp: int = 6, first_stress: int = 5, second_hp: int = 5, second_stress: int = 4, dead_second: bool = false) -> bool:
	if not helpers.start_battle_fixture(screen, 42, helpers.members()): return false
	var battle: Battle = await helpers.bind_battle(screen)
	if battle == null: return false
	var first: Player = battle.grid.get_node("RUN_DOG_1") as Player
	var second: Player = battle.grid.get_node("RUN_DOG_2") as Player
	if first.hp > first_hp: first.take_damage(first.hp - first_hp)
	first.stress = first_stress
	if dead_second:
		second.take_damage(second.hp)
	else:
		if second.hp > second_hp: second.take_damage(second.hp - second_hp)
		second.stress = second_stress
	await click_button(screen.debug_clear_button, "clear actual first Battle")
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	if screen.run_state.run_phase != State.RunPhase.SKILL_REWARD: return false
	await click_button(screen.reward_ui.skip_button, "Skill Skip")
	await click_button(screen.reward_ui.next_button, "Skill return to route")
	for id: String in screen.run_state.route_graph.get_available_node_ids():
		if screen.run_state.route_graph.get_node(id).node_type == RouteNode.NodeType.REST:
			if not screen.select_route_node(id): return false
			await suite.process_frame
			await suite.process_frame
			return screen.run_state.run_phase == State.RunPhase.REST_NODE and screen.battle == null and screen.node_ui.visible
	return false


func layout_checks(screen: Node, size: Vector2i, expected_members: int = 2) -> void:
	suite.root.size = size
	await suite.process_frame
	await suite.process_frame
	suite.check(screen.node_ui.choice_buttons.size() == 3 and screen.node_ui.choice_labels.size() == 3 and screen.node_ui.member_buttons.size() == expected_members and screen.node_ui.title_label.text.contains("休整"), "Rest UI displays exactly three Chinese options and living-member targets: " + str(size))
	for button: Button in screen.node_ui.member_buttons.values(): suite.check(button.is_visible_in_tree() and suite.root.get_visible_rect().encloses(button.get_global_rect()), "Rest recipient button remains inside the viewport: " + str(size))
	for index: int in screen.node_ui.choice_buttons.size():
		var button: Button = screen.node_ui.choice_buttons[index]
		var details: RichTextLabel = screen.node_ui.choice_labels[index]
		suite.check(button.is_visible_in_tree() and suite.root.get_visible_rect().encloses(button.get_global_rect()) and not button.text.is_empty() and not details.text.is_empty() and button.tooltip_text.contains(details.text) and not button.text.contains("�") and not details.text.contains("�"), "Rest option remains reachable with complete Chinese text and tooltip: %s/%d" % [size, index])
	suite.check(screen.node_ui.skip_button.is_visible_in_tree() and not screen.node_ui.skip_button.disabled and suite.root.get_visible_rect().encloses(screen.node_ui.skip_button.get_global_rect()), "Rest Skip stays available and visible even when recovery choices are disabled: " + str(size))


func finish_once(screen: Node) -> bool:
	var facts: Array = card_checks.party_facts(screen.run_state)
	suite.check(screen.rest_model.resolved and not screen.node_ui.next_button.disabled, "Resolved Rest waits for its actual return-to-route button")
	await click_button(screen.node_ui.next_button, "return to route")
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.battle == null and not screen.finish_utility_node() and not screen.choose_rest_option("GROUP") and not screen.skip_rest_node() and card_checks.party_facts(screen.run_state) == facts, "Rest Next completes once and returns to route without applying recovery again")
	return screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION


func single_heal_ui_checks() -> void:
	var screen: Node = await helpers.fresh(Vector2i(1152, 648))
	suite.check(await rest_node_fixture(screen), "Actual first Battle attrition and Skill Skip lead to an explicitly selected Rest node")
	if screen.run_state.run_phase != State.RunPhase.REST_NODE: return
	var before: Dictionary = screen.run_state.export_data()
	suite.check(not screen.finish_utility_node() and not screen.advance_room() and not screen.enter_battle() and screen.run_state.export_data() == before, "Unresolved real Rest node cannot be bypassed through completion or unrelated Battle APIs")
	await layout_checks(screen, Vector2i(1152, 648))
	await suite.capture("12b-22-rest-three-options")
	await click_button(screen.node_ui.member_buttons["RUN_DOG_1"], "select heal target")
	await layout_checks(screen, Vector2i(1280, 800))
	var build_before := build_facts(screen.run_state)
	await click_button(option_button(screen, "HEAL_SINGLE"), "recover one member")
	suite.check(screen.rest_model.resolved and screen.run_state.party_members[0].current_hp == 11 and screen.run_state.party_members[0].current_stress == 5 and screen.run_state.party_members[1].current_hp == 5 and build_facts(screen.run_state) == build_before and screen.run_state.rest_history.size() == 1, "Actual Single Heal restores five HP from six to eleven and preserves all other member and build data")
	await suite.capture("12b-23-rest-single-heal")
	observations["actual_single_heal"] = {"party": card_checks.party_facts(screen.run_state), "history": screen.run_state.rest_history.duplicate(true)}
	await finish_once(screen)


func stress_ui_checks() -> void:
	var screen: Node = await helpers.fresh(Vector2i(1152, 648))
	suite.check(await rest_node_fixture(screen, 11, 5, 8, 0), "Actual Stress recovery fixture reaches a real Rest node")
	if screen.run_state.run_phase != State.RunPhase.REST_NODE: return
	await click_button(screen.node_ui.member_buttons["RUN_DOG_1"], "select Stress target")
	await click_button(option_button(screen, "STRESS_SINGLE"), "reduce selected Stress")
	suite.check(screen.rest_model.resolved and screen.run_state.party_members[0].current_stress == 2 and screen.run_state.party_members[0].current_hp == 11 and screen.run_state.party_members[1].current_stress == 0 and screen.run_state.party_members[1].current_hp == 8, "Actual Single Stress action changes five to two without healing or affecting the other member")
	await suite.capture("12b-24-rest-stress")
	observations["actual_stress"] = {"party": card_checks.party_facts(screen.run_state), "history": screen.run_state.rest_history.duplicate(true)}
	await finish_once(screen)


func group_ui_checks() -> void:
	var screen: Node = await helpers.fresh(Vector2i(1152, 648))
	suite.check(await rest_node_fixture(screen, 7, 5, 1, 1), "Actual Group recovery fixture reaches a real Rest node")
	if screen.run_state.run_phase != State.RunPhase.REST_NODE: return
	var build_before := build_facts(screen.run_state)
	await click_button(option_button(screen, "GROUP"), "group recovery without target")
	suite.check(screen.rest_model.resolved and screen.run_state.party_members[0].current_hp == 9 and screen.run_state.party_members[1].current_hp == 3 and screen.run_state.party_members[0].current_stress == 4 and screen.run_state.party_members[1].current_stress == 0 and build_facts(screen.run_state) == build_before and screen.run_state.rest_history.size() == 1, "Actual Group action applies each template's ceil(15%) HP recovery and one Stress reduction without a recipient")
	await suite.capture("12b-25-rest-group")
	observations["actual_group"] = {"party": card_checks.party_facts(screen.run_state), "history": screen.run_state.rest_history.duplicate(true)}
	await finish_once(screen)


func dead_and_full_ui_checks() -> void:
	var screen: Node = await helpers.fresh(Vector2i(1152, 648))
	suite.check(await rest_node_fixture(screen, 8, 5, 0, 0, true), "Actual player death persists into the Rest node with one survivor")
	if screen.run_state.run_phase != State.RunPhase.REST_NODE: return
	await layout_checks(screen, Vector2i(1152, 648), 1)
	suite.check(not screen.node_ui.member_buttons.has("RUN_DOG_2") and screen.node_ui.member_buttons.has("RUN_DOG_1") and screen.rest_model.recipient_id == "RUN_DOG_1" and not screen.select_rest_member("RUN_DOG_2"), "Actual Rest UI cannot select the fallen member and automatically targets the only survivor")
	await suite.capture("12b-26-rest-dead-not-selectable")
	await click_button(option_button(screen, "GROUP"), "recover only survivors")
	suite.check(screen.run_state.party_members[0].current_hp == 10 and screen.run_state.party_members[0].current_stress == 4 and screen.run_state.party_members[1].current_hp == 0 and not screen.run_state.party_members[1].is_alive, "Actual Group Rest never resurrects the member lost in the preceding Battle")
	observations["actual_dead"] = {"party": card_checks.party_facts(screen.run_state), "history": screen.run_state.rest_history.duplicate(true)}
	await finish_once(screen)
	screen = await helpers.fresh(Vector2i(1152, 648))
	suite.check(await rest_node_fixture(screen, 12, 0, 8, 0), "Actual full-health zero-Stress fixture reaches a real Rest node")
	if screen.run_state.run_phase != State.RunPhase.REST_NODE: return
	await click_button(screen.node_ui.member_buttons["RUN_DOG_1"], "inspect full target")
	suite.check(screen.node_ui.choice_buttons.all(func(button: Button) -> bool: return button.disabled) and not screen.node_ui.skip_button.disabled, "Actual full-party Rest disables all ineffective recovery actions while leaving Skip usable")
	var facts: Array = card_checks.party_facts(screen.run_state)
	var deck: Dictionary = screen.run_state.run_deck_state.export_data()
	await click_button(screen.node_ui.skip_button, "Skip ineffective recovery")
	suite.check(screen.rest_model.resolved and card_checks.party_facts(screen.run_state) == facts and screen.run_state.run_deck_state.export_data() == deck and screen.run_state.rest_history.size() == 1, "Actual Rest Skip preserves the full party and deck with one history record")
	await finish_once(screen)
	observations["actual_full_skip"] = {"party": facts, "deck": deck, "history": screen.run_state.rest_history.duplicate(true)}

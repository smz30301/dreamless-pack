extends Resource

const Helpers = preload("res://tests/stage12a_result_checks.gd")
const CardChecks = preload("res://tests/stage12b_cards_checks.gd")
const State = preload("res://run/run_state.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Result = preload("res://run/battle_result_data.gd")
const Catalog = preload("res://traits/trait_catalog.gd")
const Trait = preload("res://traits/trait_data.gd")
const Planner = preload("res://traits/trait_offer_planner.gd")
const Model = preload("res://run/run_trait_reward_model.gd")
const Synergy = preload("res://run/run_offer_synergy.gd")
const Tags = preload("res://skills/skill_synergy_tag.gd")
const Character = preload("res://characters/character_data.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Battle = preload("res://scripts/battle_test.gd")
const Player = preload("res://scripts/test_unit.gd")
const Card = preload("res://cards/card_instance.gd")
var suite: Variant
var helpers: Resource
var card_checks: Resource
var observations: Dictionary = {"seed_count": 1000, "sample_type": "DEBUG_ASSISTED", "controlled_combat_fixture": true, "natural_difficulty_inference": false}


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	card_checks = CardChecks.new()
	card_checks.suite = suite
	card_checks.helpers = helpers
	var before: Dictionary = suite.definitions_snapshot_12a()
	planner_checks()
	model_checks()
	await replacement_ui_checks()
	await add_and_skip_ui_checks()
	suite.check(suite.definitions_snapshot_12a() == before, "Trait Reward planning, replacement, Skip and next-Battle activation preserve every shared definition")
	suite.ecosystem_observations["trait_reward"] = observations.duplicate(true)


func trait_state(seed_value: int, existing: String = "") -> State:
	var state: State = card_checks.card_state(seed_value)
	state.party_members[0].trait_id = existing
	if state.run_phase != State.RunPhase.CARD_REWARD: return state
	state.complete_route_node({"type": "SKIP", "controlled_data_fixture": true})
	state.transition_to(State.RunPhase.ROUTE_SELECTION)
	state.select_route_node(state.route_graph.get_available_node_ids()[0])
	state.transition_to(State.RunPhase.IN_BATTLE)
	state.transition_to(State.RunPhase.BATTLE_RESULT)
	state.complete_route_node({"result_type": "VICTORY", "controlled_data_fixture": true})
	state.transition_to(State.RunPhase.SKILL_REWARD)
	state.transition_to(State.RunPhase.ROUTE_SELECTION)
	for id: String in state.route_graph.get_available_node_ids():
		if state.route_graph.get_node(id).node_type == RouteNode.NodeType.TRAIT_REWARD:
			state.select_route_node(id)
			break
	return state


func formal_pool() -> Array:
	return Catalog.get_traits_by_scope(Trait.AvailabilityScope.NORMAL_LIBRARY)


func pairs_have_definitions(slot: Dictionary, build: Array, member_id: String) -> bool:
	var context: Array = build.duplicate(true)
	context.append(Synergy.describe_trait(slot.trait_id, member_id))
	for pair: Dictionary in slot.matching_pairs:
		var setup: Dictionary = card_checks.descriptor(context, pair.setup_kind, pair.setup_id, pair.setup_member_id)
		var payoff: Dictionary = card_checks.descriptor(context, pair.payoff_kind, pair.payoff_id, pair.payoff_member_id)
		if setup.is_empty() or payoff.is_empty() or pair.tags.is_empty(): return false
		for tag: int in pair.tags:
			if setup.setup_tags.has(tag) and payoff.payoff_tags.has(tag): continue
			if payoff.kind != "TRAIT": return false
			var capabilities: Dictionary = setup.get("capabilities", {})
			var special: bool = (payoff.id == "arcane_conduit" and tag == Tags.Tag.ARCANE and capabilities.get("arcane_numeric", false)) or (payoff.id == "steady_aim" and tag == Tags.Tag.RANGED and capabilities.get("ranged_damage", false)) or (payoff.id == "empathic_heart" and tag == Tags.Tag.STRESS and capabilities.get("remove_stress_other", false))
			if not special: return false
	return true


func planner_checks() -> void:
	var state := trait_state(42, "thick_fur")
	var member_id: String = state.party_members[0].run_member_id
	var build: Array = Synergy.build_context(state, member_id)
	var pool := formal_pool()
	suite.check(pool.size() == 16 and pool.all(func(definition: Trait) -> bool: return Catalog.is_equippable(definition)) and not Catalog.is_equippable(Catalog.get_trait("blood_scent")), "Trait reward library contains exactly sixteen formal NORMAL traits and excludes SPECIAL fixed Blood Scent")
	suite.check(build.all(func(item: Dictionary) -> bool: return item.kind == "CARD" or item.member_id == member_id) and build.any(func(item: Dictionary) -> bool: return item.kind == "CARD") and not build.any(func(item: Dictionary) -> bool: return item.id == "mark_prey"), "Trait planning reads only the recipient's skills and trait plus the shared deck without borrowing another member's personal skills")
	var roles := {"COMPLEMENT": 0, "BRIDGE": 0, "WILDCARD": 0}
	var fallbacks := {"COMPLEMENT": 0, "BRIDGE": 0, "WILDCARD": 0}
	var occurrences: Dictionary = {}
	var contents: Dictionary = {}
	for seed_value: int in 1000:
		var plan: Dictionary = Planner.plan(pool, build, seed_value, "thick_fur", member_id)
		suite.check(plan == Planner.plan(pool, build, seed_value, "thick_fur", member_id), "Same Trait reward seed reproduces every recipient-scoped choice: " + str(seed_value))
		suite.check(plan.ids.size() == 3 and plan.slots.size() == 3 and plan.ids[0] != plan.ids[1] and plan.ids[0] != plan.ids[2] and plan.ids[1] != plan.ids[2] and not plan.ids.has("thick_fur") and not plan.ids.has("blood_scent") and plan.legal_candidate_count == 15 and not plan.insufficient_candidates, "Trait plan has three distinct legal choices and excludes only the recipient's current trait: " + str(seed_value))
		contents["|".join(plan.ids)] = true
		for slot: Dictionary in plan.slots:
			var definition: Trait = Catalog.get_trait(slot.trait_id)
			var relation: Dictionary = Synergy.compare(Synergy.describe_trait(slot.trait_id, member_id), build)
			suite.check(Catalog.is_equippable(definition) and slot.display_name == definition.display_name and slot.family == definition.trait_family and slot.matching_pairs == relation.matching_pairs and slot.matching_tags == relation.matching_tags and slot.shared_packages == relation.shared_packages and slot.introduced_tags == relation.introduced_tags and pairs_have_definitions(slot, build, member_id), "Trait slot explanation comes from actual metadata and capabilities: %d/%d" % [seed_value, slot.slot])
			if slot.selected_role == "COMPLEMENT": suite.check(relation.is_complement and not slot.matching_pairs.is_empty(), "Trait Complement has a genuine directed setup/payoff relation: %d/%d" % [seed_value, slot.slot])
			if slot.selected_role == "BRIDGE": suite.check(relation.is_bridge and not slot.shared_packages.is_empty() and not slot.introduced_tags.is_empty(), "Trait Bridge shares an actual package and introduces an absent mechanism: %d/%d" % [seed_value, slot.slot])
			roles[slot.selected_role] += 1
			if slot.fallback: fallbacks[slot.requested_role] += 1
			occurrences[slot.trait_id] = int(occurrences.get(slot.trait_id, 0)) + 1
	var dirty_pool: Array = [Catalog.get_trait("field_medic"), "field_medic", "UNKNOWN", Catalog.get_trait("blood_scent"), null, "thick_fur"]
	var dirty: Dictionary = Planner.plan(dirty_pool, build, 7, "thick_fur", member_id)
	suite.check(dirty.ids == ["field_medic"] and dirty.insufficient_candidates and dirty.rejected_counts.duplicate == 1 and dirty.rejected_counts.unknown == 1 and dirty.rejected_counts.scope == 1 and dirty.rejected_counts.invalid == 1 and dirty.rejected_counts.equipped == 1, "Trait planner honestly reports a short filtered pool without SPECIAL, duplicate, invalid or current-trait compensation")
	seed(4578)
	var expected := [randi(), randi()]
	seed(4578)
	var actual: Array = [randi()]
	Planner.plan(pool, build, 444, "thick_fur", member_id)
	actual.append(randi())
	suite.check(actual == expected and contents.size() > 1 and roles.COMPLEMENT > 0, "Trait planning isolates global RNG and different seeds actually change real offers")
	var controlled_context: Array = []
	for item: Dictionary in Synergy.build_context(state, "RUN_DOG_2"):
		if item.kind == "SKILL" and item.id == "mark_prey": controlled_context.append(item)
	var controlled: Dictionary = Planner.plan(["predator_instinct", "opportunist", "thick_fur"], controlled_context, 42, "", "RUN_DOG_2")
	suite.check(controlled.slots.size() == 3 and controlled.slots[0].selected_role == "COMPLEMENT" and controlled.slots[0].trait_id == "predator_instinct" and controlled.slots[1].selected_role == "BRIDGE" and controlled.slots[1].trait_id == "opportunist", "Controlled recipient MarkPrey build demonstrates a real Complement and a real new-mechanism Bridge from formal trait definitions")
	var fallback: Dictionary = Planner.plan(["field_medic", "thick_fur", "steady_nerves"], [], 42, "", member_id)
	suite.check(fallback.slots.size() == 3 and fallback.slots[0].selected_role == "WILDCARD" and fallback.slots[1].selected_role == "WILDCARD" and fallback.slots[0].fallback and fallback.slots[1].fallback and not String(fallback.slots[0].reason).is_empty(), "A genuinely empty build labels unavailable Trait Complement and Bridge as truthful Wildcard fallbacks")
	var arcane := Synergy.compare(Synergy.describe_trait("arcane_conduit", member_id), build)
	var medic := Synergy.compare(Synergy.describe_trait("field_medic", member_id), build)
	suite.check(not arcane.matching_tags.has(Tags.Tag.ARCANE) and medic.matching_tags.has(Tags.Tag.HEAL), "A recipient cannot claim an absent personal Arcane skill while shared First Aid genuinely supplies that recipient's Field Medic")
	observations["formal_build"] = {"recipient_id": member_id, "pool_count": 16, "legal_after_current_exclusion": 15, "selected_roles": roles, "fallbacks": fallbacks, "trait_occurrences": occurrences, "unique_ordered_offers": contents.size()}
	observations["controlled_roles"] = {"fixture_label": "受控 MarkPrey 单技能构筑", "build": controlled_context, "plan": controlled}


func model_checks() -> void:
	var state := trait_state(42)
	var model := Model.new(state)
	suite.check(state.run_phase == State.RunPhase.TRAIT_REWARD and model.begin_node() and model.recipient_id.is_empty() and model.get_offer().is_empty() and model.reward_generation_count == 0, "Two living NORMAL members wait for an explicit Trait recipient before generating an offer")
	suite.check(model.select_member("RUN_DOG_1") and model.get_recipient() == state.party_members[0] and model.reward_generation_count == 1 and model.offer_history.size() == 1, "Selecting the first Trait recipient creates one member-specific locked offer")
	var first: Dictionary = model.get_offer()
	suite.check(model.select_member("RUN_DOG_2") and model.reward_generation_count == 2 and model.offer_history.size() == 2, "Selecting the second member creates its own independent cached Trait plan")
	var second: Dictionary = model.get_offer()
	for attempt: int in 20:
		suite.check(model.select_member("RUN_DOG_1") and model.get_offer() == first and model.select_member("RUN_DOG_2") and model.get_offer() == second and model.reward_generation_count == 2 and state.trait_offer_history.size() == 2, "Switching Trait recipients restores the same per-member cache without reroll: " + str(attempt))
	var clone: Dictionary = model.get_offer()
	clone.ids.clear()
	clone.slots[0].reason = "CHANGED"
	suite.check(model.get_offer() == second and Result.is_plain(second), "Trait offer exports contain independent nested plain values")
	var before: Dictionary = state.export_data()
	suite.check(not model.select_member("UNKNOWN") and model.choose_trait("UNKNOWN") == Model.SelectionResult.INVALID and model.choose_trait("blood_scent") == Model.SelectionResult.INVALID and state.export_data() == before, "Unknown recipient and unknown or SPECIAL traits are atomically rejected")
	var selected: String = second.ids[0]
	var deck: Dictionary = state.run_deck_state.export_data()
	var original_skills: Array = state.party_members[1].active_skill_ids.duplicate()
	suite.check(model.choose_trait(selected) == Model.SelectionResult.ADDED and model.resolved and state.party_members[1].trait_id == selected and state.party_members[0].trait_id.is_empty() and state.party_members[1].active_skill_ids == original_skills and state.run_deck_state.export_data() == deck and state.trait_reward_history.size() == 1 and state.run_phase == State.RunPhase.TRAIT_REWARD, "Empty Trait slot receives one ADD on the chosen member without changing other members, skills, deck or phase")
	var added: Dictionary = model.last_change
	suite.check(added.type == "ADD" and added.run_member_id == "RUN_DOG_2" and added.trait_before.is_empty() and added.trait_after == selected and added.replaced_trait_id.is_empty() and Result.is_plain(added), "Trait ADD records recipient and real before/after IDs as values")
	var resolved_before: Dictionary = state.export_data()
	suite.check(model.choose_trait(selected) == Model.SelectionResult.INVALID and not model.skip() and not model.select_member("RUN_DOG_1") and not model.confirm_replacement() and state.export_data() == resolved_before, "Resolved Trait node rejects every second choice, receiver switch, Skip or confirm")
	var reconstructed := Model.new(state)
	suite.check(reconstructed.begin_node() and reconstructed.resolved and reconstructed.last_change == added and reconstructed.get_offer("RUN_DOG_2") == second and reconstructed.reward_generation_count == 2, "Reconstructed Trait model restores per-member offers and one committed change without granting twice")
	var replace_state := trait_state(43, "thick_fur")
	var replace := Model.new(replace_state)
	suite.check(replace.begin_node() and replace.select_member("RUN_DOG_1") and not replace.get_offer().ids.has("thick_fur"), "Current recipient Trait is excluded before replacement is offered")
	var replace_plan: Dictionary = replace.get_offer()
	var replacement: String = replace_plan.ids[0]
	var pending_before: Dictionary = replace_state.export_data()
	suite.check(replace.choose_trait(replacement) == Model.SelectionResult.NEEDS_REPLACEMENT and replace.pending_trait_id == replacement and not replace.resolved and replace_state.export_data() == pending_before and not replace.select_member("RUN_DOG_2"), "Existing Trait choice requests confirmation and keeps the old Trait unchanged while pending")
	replace.cancel_replacement()
	suite.check(replace.pending_trait_id.is_empty() and not replace.resolved and replace_state.party_members[0].trait_id == "thick_fur" and replace.get_offer() == replace_plan and replace.reward_generation_count == 1 and replace_state.trait_reward_history.is_empty(), "Cancelling replacement keeps the old Trait and the same cached candidates without generation or history")
	suite.check(replace.choose_trait(replacement) == Model.SelectionResult.NEEDS_REPLACEMENT and replace.confirm_replacement() and replace.resolved and replace_state.party_members[0].trait_id == replacement and replace.last_change.type == "REPLACE" and replace.last_change.trait_before == "thick_fur" and replace.last_change.trait_after == replacement and replace.last_change.replaced_trait_id == "thick_fur" and replace_state.trait_reward_history.size() == 1, "Confirming a new replacement atomically records exactly one old-to-new Trait transition")
	var shared_state := trait_state(44, "thick_fur")
	shared_state.party_members[1].trait_id = "field_medic"
	var shared: Dictionary = Planner.plan(["field_medic", "thick_fur", "tenacious"], Synergy.build_context(shared_state, "RUN_DOG_1"), 42, "thick_fur", "RUN_DOG_1")
	suite.check(shared.ids.has("field_medic") and not shared.ids.has("thick_fur"), "Another member owning a trait does not prohibit the current recipient from choosing that same formal trait")
	var dead_state := trait_state(45)
	dead_state.party_members[1].is_alive = false
	dead_state.party_members[1].current_hp = 0
	var single := Model.new(dead_state)
	suite.check(single.begin_node() and single.recipient_id == "RUN_DOG_1" and single.reward_generation_count == 1 and not single.select_member("RUN_DOG_2"), "One surviving NORMAL member is automatically the only recipient and a dead member cannot receive rewards")
	var special_state := trait_state(46)
	special_state.party_members[1].character_kind = Character.CharacterKind.SPECIAL
	var special := Model.new(special_state)
	suite.check(special.begin_node() and special.recipient_id == "RUN_DOG_1" and not special.select_member("RUN_DOG_2"), "A SPECIAL member never becomes a NORMAL Trait reward recipient")
	var skip_state := trait_state(47, "thick_fur")
	skip_state.party_members[0].current_hp -= 2
	skip_state.party_members[0].current_stress = 3
	var skip := Model.new(skip_state)
	var skip_facts: Array = card_checks.party_facts(skip_state)
	var skip_deck: Dictionary = skip_state.run_deck_state.export_data()
	suite.check(skip.begin_node() and skip.skip() and skip.resolved and skip.last_change.type == "SKIP" and card_checks.party_facts(skip_state) == skip_facts and skip_state.run_deck_state.export_data() == skip_deck and skip_state.trait_reward_history.size() == 1, "Trait Skip without a selected recipient preserves every HP, Stress, Skill, Trait and card without compensation")
	var empty := Model.new(trait_state(48), [])
	suite.check(empty.begin_node() and empty.select_member("RUN_DOG_1") and empty.get_offer().ids.is_empty() and empty.get_offer().insufficient_candidates and empty.skip(), "Explicit empty Trait pool remains empty and supports normal Skip")
	var stale_state := trait_state(49)
	var stale := Model.new(stale_state)
	stale_state.run_phase = State.RunPhase.ROUTE_SELECTION
	suite.check(not stale.begin_node() and not stale.select_member("RUN_DOG_1") and stale.choose_trait("field_medic") == Model.SelectionResult.INVALID and not stale.skip(), "Trait model refuses generation and actions outside its active node phase")


func click_button(button: Button, label: String) -> void:
	await card_checks.click_button(button, "Trait " + label)


func clear_skill_to_route(screen: Node) -> bool:
	await click_button(screen.debug_clear_button, "clear controlled Battle")
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	if screen.run_state.run_phase != State.RunPhase.SKILL_REWARD: return false
	await click_button(screen.reward_ui.skip_button, "Skill Skip")
	await click_button(screen.reward_ui.next_button, "Skill return to route")
	return screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION


func trait_node_fixture(screen: Node, seed_value: int, starting_trait: String = "", attrition: bool = false) -> Dictionary:
	var party: Array = helpers.members()
	party[0].trait_id = starting_trait
	if not helpers.start_battle_fixture(screen, seed_value, party): return {}
	var battle: Battle = await helpers.bind_battle(screen)
	if battle == null: return {}
	if attrition:
		battle.player_units[0].take_damage(2)
		battle.player_units[0].stress = 3
	if not await clear_skill_to_route(screen): return {}
	if not helpers.finish_route_fixture(screen): return {}
	battle = await helpers.bind_battle(screen)
	if battle == null: return {}
	var old_runtime: WeakRef = weakref(battle.player_units[0].trait_runtime)
	battle.player_units[0].trait_runtime.used = true
	battle.player_units[0].trait_runtime.trigger_count = 7
	if not await clear_skill_to_route(screen): return {}
	for id: String in screen.run_state.route_graph.get_available_node_ids():
		if screen.run_state.route_graph.get_node(id).node_type == RouteNode.NodeType.TRAIT_REWARD:
			if not screen.select_route_node(id): return {}
			await suite.process_frame
			await suite.process_frame
			return {"old_runtime": old_runtime, "node_id": id}
	return {}


func offer_layout_checks(screen: Node, size: Vector2i) -> void:
	suite.root.size = size
	await suite.process_frame
	await suite.process_frame
	var plan: Dictionary = screen.trait_reward_model.get_offer()
	suite.check(screen.node_ui.title_label.text == "特质奖励" and screen.node_ui.choice_buttons.size() == 3 and screen.node_ui.choice_labels.size() == 3 and screen.node_ui.member_buttons.size() == 2, "Trait Reward shows three locked choices and two Chinese recipient controls: " + str(size))
	for button: Button in screen.node_ui.member_buttons.values(): suite.check(button.is_visible_in_tree() and not button.disabled and suite.root.get_visible_rect().encloses(button.get_global_rect()), "Trait recipient remains visible and reachable: " + str(size))
	for index: int in screen.node_ui.choice_buttons.size():
		var button: Button = screen.node_ui.choice_buttons[index]
		var details: RichTextLabel = screen.node_ui.choice_labels[index]
		var slot: Dictionary = plan.slots[index]
		var definition: Trait = Catalog.get_trait(slot.trait_id)
		suite.check(button.is_visible_in_tree() and not button.disabled and suite.root.get_visible_rect().encloses(button.get_global_rect()) and suite.root.get_visible_rect().encloses(details.get_global_rect()) and button.text.contains(definition.display_name) and details.text.contains(definition.description) and button.tooltip_text.contains(definition.description) and button.tooltip_text.contains(String(slot.reason)) and not details.text.contains("�"), "All compact Trait choices fit with complete Chinese effects and truthful strategy tooltips: %s/%d" % [size, index])
		if slot.fallback: suite.check(button.tooltip_text.contains("回退"), "Trait tooltip truthfully labels a requested-role fallback: %s/%d" % [size, index])


func find_seed(existing: String, target_id: String) -> int:
	for seed_value: int in 1000:
		var model := Model.new(trait_state(seed_value, existing))
		if model.begin_node() and model.select_member("RUN_DOG_1") and model.get_offer().ids.has(target_id): return seed_value
	return -1


func replacement_ui_checks() -> void:
	var selected_seed := find_seed("thick_fur", "field_medic")
	suite.check(selected_seed >= 0, "A formal deterministic Trait reward seed offers Field Medic to the actual initial Thick Fur recipient")
	if selected_seed < 0: return
	var screen: Node = await helpers.fresh(Vector2i(1152, 648))
	var fixture: Dictionary = await trait_node_fixture(screen, selected_seed, "thick_fur", true)
	suite.check(not fixture.is_empty() and screen.run_state.run_phase == State.RunPhase.TRAIT_REWARD and screen.battle == null and screen.node_ui.visible and screen.trait_reward_model.recipient_id.is_empty(), "Actual two-Battle flow and explicit route choice enter Trait Reward without automatically choosing either living recipient")
	if fixture.is_empty(): return
	var before: Dictionary = screen.run_state.export_data()
	suite.check(not screen.finish_utility_node() and not screen.advance_room() and not screen.select_route_node(fixture.node_id) and screen.run_state.export_data() == before, "Unresolved Trait node cannot be skipped through utility completion or reentered")
	await click_button(screen.node_ui.member_buttons["RUN_DOG_1"], "select recipient one")
	var first: Dictionary = screen.trait_reward_model.get_offer()
	await click_button(screen.node_ui.member_buttons["RUN_DOG_2"], "select recipient two")
	var second: Dictionary = screen.trait_reward_model.get_offer()
	await click_button(screen.node_ui.member_buttons["RUN_DOG_1"], "restore recipient one")
	suite.check(screen.trait_reward_model.get_offer() == first and screen.trait_reward_model.get_offer("RUN_DOG_2") == second and screen.trait_reward_model.reward_generation_count == 2, "Actual recipient buttons restore independent cached candidates without reroll")
	await offer_layout_checks(screen, Vector2i(1152, 648))
	await suite.capture("12b-19-trait-reward")
	await offer_layout_checks(screen, Vector2i(1280, 800))
	await click_button(card_checks.choice_button(screen, "field_medic"), "request Field Medic replacement")
	suite.check(not screen.trait_reward_model.resolved and screen.trait_reward_model.pending_trait_id == "field_medic" and screen.run_state.party_members[0].trait_id == "thick_fur" and screen.node_ui.confirm_button.visible and not screen.node_ui.confirm_button.disabled and screen.node_ui.cancel_button.visible and screen.node_ui.change_label.text.contains(Catalog.get_trait("thick_fur").display_name) and screen.node_ui.change_label.text.contains(Catalog.get_trait("field_medic").display_name), "Actual Trait choice displays old-to-new confirmation while retaining the existing Trait")
	await suite.capture("12b-20-trait-replace")
	await click_button(screen.node_ui.cancel_button, "cancel replacement")
	suite.check(screen.trait_reward_model.pending_trait_id.is_empty() and screen.run_state.party_members[0].trait_id == "thick_fur" and screen.trait_reward_model.get_offer() == first and screen.trait_reward_model.reward_generation_count == 2 and screen.run_state.trait_reward_history.is_empty(), "Actual replacement Cancel returns to the same offers without mutation or reroll")
	await click_button(card_checks.choice_button(screen, "field_medic"), "request replacement again")
	await click_button(screen.node_ui.confirm_button, "confirm replacement")
	suite.check(screen.trait_reward_model.resolved and screen.run_state.party_members[0].trait_id == "field_medic" and screen.run_state.party_members[1].trait_id.is_empty() and screen.run_state.trait_reward_history.size() == 1 and screen.run_state.trait_reward_history[0].type == "REPLACE" and screen.run_state.run_deck_state.card_definition_ids.size() == 12, "Actual confirmed Trait replacement grants exactly one personal change without changing the shared deck")
	var change: Dictionary = screen.trait_reward_model.last_change.duplicate(true)
	var resolved_before: Dictionary = screen.run_state.export_data()
	suite.check(screen.choose_reward_trait("field_medic") == Model.SelectionResult.INVALID and not screen.confirm_trait_replacement() and not screen.skip_trait_reward() and screen.run_state.export_data() == resolved_before, "Resolved actual Trait node rejects extra grants, confirmation and Skip")
	await click_button(screen.node_ui.next_button, "return from resolved Trait")
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and not screen.finish_utility_node() and helpers.finish_route_fixture(screen), "Trait Next completes one node and the next Battle is explicitly selected")
	var battle: Battle = await helpers.bind_battle(screen)
	if battle == null: return
	var actor: Player = battle.grid.get_node("RUN_DOG_1") as Player
	var other: Player = battle.grid.get_node("RUN_DOG_2") as Player
	suite.check(actor.loadout.trait_id == "field_medic" and actor.get_trait() == Catalog.get_trait("field_medic") and fixture.old_runtime.get_ref() == null and actor.trait_runtime != other.trait_runtime and not actor.trait_runtime.used and actor.trait_runtime.trigger_count == 0 and actor.hp == 10 and actor.stress == 3, "Next Battle materializes the selected Trait with a fresh independent TraitRuntime while retaining real HP and Stress attrition")
	actor.take_damage(3)
	var hp_before: int = actor.hp
	var heal_card: Card = card_checks.ensure_drawn(battle.deck, "first_aid")
	suite.check(heal_card != null and await card_checks.click_hand_card(screen, heal_card) and battle.card_targets.has(actor.hex_coordinate), "New Trait fixture selects a real existing First Aid card and a legal damaged self target")
	if heal_card == null: return
	await helpers.click_hex(screen, actor.hex_coordinate)
	suite.check(actor.hp == hp_before + 4 and battle.deck.discard_pile.has(heal_card) and actor.trait_runtime.trigger_count == 1 and other.trait_runtime.trigger_count == 0, "Acquired Field Medic actually triggers in the next Battle: real First Aid heals four instead of three only for its owner")
	await suite.capture("12b-21-next-battle-new-trait")
	observations["actual_replacement"] = {"seed": selected_seed, "recipient_id": "RUN_DOG_1", "plan": first, "change": change, "old_runtime_released": fixture.old_runtime.get_ref() == null, "new_runtime_trigger_count": actor.trait_runtime.trigger_count, "actual_first_aid_healing": actor.hp - hp_before, "other_runtime_trigger_count": other.trait_runtime.trigger_count, "persistent_deck_count": screen.run_state.run_deck_state.card_definition_ids.size()}


func add_and_skip_ui_checks() -> void:
	var screen: Node = await helpers.fresh(Vector2i(1152, 648))
	var fixture: Dictionary = await trait_node_fixture(screen, 51)
	suite.check(not fixture.is_empty(), "Actual empty-Trait fixture reaches the real Trait reward node")
	if fixture.is_empty(): return
	await click_button(screen.node_ui.member_buttons["RUN_DOG_1"], "empty-slot recipient")
	var selected: String = screen.trait_reward_model.get_offer().ids[0]
	await click_button(card_checks.choice_button(screen, selected), "add to empty Trait slot")
	suite.check(screen.trait_reward_model.resolved and screen.trait_reward_model.last_change.type == "ADD" and screen.run_state.party_members[0].trait_id == selected and not screen.node_ui.confirm_button.visible and not screen.node_ui.next_button.disabled, "Actual empty Trait slot receives ADD immediately without a replacement dialog")
	await click_button(screen.node_ui.next_button, "return from direct ADD")
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.run_state.trait_reward_history.size() == 1, "Actual direct Trait ADD completes once through Next")
	screen = await helpers.fresh(Vector2i(1152, 648))
	fixture = await trait_node_fixture(screen, 52, "thick_fur", true)
	suite.check(not fixture.is_empty(), "Actual depleted Trait Skip fixture reaches the reward node")
	if fixture.is_empty(): return
	var facts: Array = card_checks.party_facts(screen.run_state)
	var deck: Dictionary = screen.run_state.run_deck_state.export_data()
	await click_button(screen.node_ui.skip_button, "Skip with no recipient")
	suite.check(screen.trait_reward_model.resolved and screen.trait_reward_model.last_change.type == "SKIP" and card_checks.party_facts(screen.run_state) == facts and screen.run_state.run_deck_state.export_data() == deck and screen.run_state.trait_reward_history.size() == 1, "Actual Trait Skip needs no recipient and changes no existing build, HP, Stress or cards")
	var before: Dictionary = screen.run_state.export_data()
	suite.check(not screen.skip_trait_reward() and not screen.select_trait_reward_member("RUN_DOG_1") and screen.choose_reward_trait("field_medic") == Model.SelectionResult.INVALID and screen.run_state.export_data() == before, "Skipped actual Trait node rejects receiver selection and a later Trait choice")
	await click_button(screen.node_ui.next_button, "return from skipped Trait")
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and not screen.finish_utility_node() and card_checks.party_facts(screen.run_state) == facts and screen.run_state.run_deck_state.export_data() == deck, "Actual Trait Skip Next returns to route once without compensation")
	observations["actual_skip"] = {"party_before_after": facts, "deck_before_after": deck, "history": screen.run_state.trait_reward_history.duplicate(true)}

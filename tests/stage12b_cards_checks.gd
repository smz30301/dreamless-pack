extends Resource

const Helpers = preload("res://tests/stage12a_result_checks.gd")
const State = preload("res://run/run_state.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Result = preload("res://run/battle_result_data.gd")
const Catalog = preload("res://cards/card_catalog.gd")
const Planner = preload("res://cards/card_offer_planner.gd")
const Model = preload("res://run/run_card_reward_model.gd")
const Synergy = preload("res://run/run_offer_synergy.gd")
const Tags = preload("res://skills/skill_synergy_tag.gd")
const Deck = preload("res://cards/deck_manager.gd")
const Card = preload("res://cards/card_instance.gd")
const Battle = preload("res://scripts/battle_test.gd")
const Player = preload("res://scripts/test_unit.gd")
const Member = preload("res://run/run_party_member_state.gd")
const TestCard = preload("res://cards/data/leash_test.tres")
const OfferMode12C = preload("res://run/reward_offer_mode.gd")
var suite: Variant
var helpers: Resource
var controlled_bridge_plan: Dictionary = {}
var observations: Dictionary = {"seed_count": 1000, "sample_type": "DEBUG_ASSISTED", "controlled_combat_fixture": true, "natural_difficulty_inference": false}


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	var before: Dictionary = suite.definitions_snapshot_12a()
	planner_checks()
	model_checks()
	await acquisition_ui_checks()
	await skip_ui_checks()
	suite.check(suite.definitions_snapshot_12a() == before, "Card Reward planning, acquisition, Skip and actual next-Battle play preserve all shared definitions")
	suite.ecosystem_observations["card_reward"] = observations.duplicate(true)


func card_state(seed_value: int, mode: int = OfferMode12C.Mode.RANDOM_THREE) -> State:
	var state := State.new(seed_value, "", mode, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	state.party_members = helpers.members()
	if not state.initialize_route_graph().is_empty() or not state.transition_to(State.RunPhase.READY) or not state.transition_to(State.RunPhase.ROUTE_SELECTION): return state
	if not state.select_route_node(state.route_graph.get_available_node_ids()[0]): return state
	state.transition_to(State.RunPhase.IN_BATTLE)
	state.transition_to(State.RunPhase.BATTLE_RESULT)
	state.complete_route_node({"result_type": "VICTORY", "controlled_data_fixture": true})
	state.transition_to(State.RunPhase.SKILL_REWARD)
	state.transition_to(State.RunPhase.ROUTE_SELECTION)
	for id: String in state.route_graph.get_available_node_ids():
		if state.route_graph.get_node(id).node_type == RouteNode.NodeType.CARD_REWARD:
			state.select_route_node(id)
			break
	return state


func party_facts(state: State) -> Array[Dictionary]:
	var facts: Array[Dictionary] = []
	for member: Member in state.party_members:
		facts.append({"id": member.run_member_id, "hp": member.current_hp, "stress": member.current_stress, "alive": member.is_alive, "skills": member.active_skill_ids.duplicate(), "trait": member.trait_id})
	return facts


func descriptor(build: Array, kind: String, id: String, member: String) -> Dictionary:
	for item: Dictionary in build:
		if item.kind == kind and item.id == id and item.member_id == member: return item
	return {}


func genuine_pairs(slot: Dictionary, build: Array) -> bool:
	var context: Array = build.duplicate(true)
	var candidate: Dictionary = Synergy.describe_card(slot.card_id)
	context.append(candidate)
	for pair: Dictionary in slot.matching_pairs:
		var setup := descriptor(context, pair.setup_kind, pair.setup_id, pair.setup_member_id)
		var payoff := descriptor(context, pair.payoff_kind, pair.payoff_id, pair.payoff_member_id)
		if setup.is_empty() or payoff.is_empty() or pair.tags.is_empty(): return false
		for tag: int in pair.tags:
			if not setup.setup_tags.has(tag) or not payoff.payoff_tags.has(tag): return false
			if tag == Tags.Tag.MOVE and not setup.capabilities.get("active_move", false): return false
	return true


func planner_checks() -> void:
	var state := card_state(42)
	var build: Array = Synergy.build_context(state)
	var pool: Array = Catalog.get_cards()
	var occurrences: Dictionary = {}
	var selected_roles := {"COMPLEMENT": 0, "BRIDGE": 0, "WILDCARD": 0}
	var fallbacks := {"COMPLEMENT": 0, "BRIDGE": 0, "WILDCARD": 0}
	var contents: Dictionary = {}
	for seed_value: int in 1000:
		var plan: Dictionary = Planner.plan(pool, build, seed_value, state.run_deck_state.card_definition_ids)
		suite.check(plan == Planner.plan(pool, build, seed_value, state.run_deck_state.card_definition_ids), "Same Card reward seed reproduces every locked slot and reason: " + str(seed_value))
		suite.check(plan.ids.size() == 3 and plan.slots.size() == 3 and plan.ids[0] != plan.ids[1] and plan.ids[0] != plan.ids[2] and plan.ids[1] != plan.ids[2] and plan.legal_candidate_count == 9 and not plan.insufficient_candidates, "Formal Card plan has three distinct legal choices from all nine under-cap definitions: " + str(seed_value))
		suite.check(plan.bridge_available_count == 0 and plan.slots[1].requested_role == "BRIDGE" and plan.slots[1].selected_role == "WILDCARD" and plan.slots[1].fallback and String(plan.slots[1].reason).contains("无可用桥接"), "Real twelve-card starting build truthfully falls back from unavailable Bridge to Wildcard: " + str(seed_value))
		contents["|".join(plan.ids)] = true
		for slot: Dictionary in plan.slots:
			var relation: Dictionary = Synergy.compare(Synergy.describe_card(slot.card_id), build)
			var definition = Catalog.get_card(slot.card_id)
			suite.check(Catalog.is_playable(definition) and slot.display_name == definition.display_name and state.run_deck_state.count_card(slot.card_id) < 3 and slot.matching_pairs == relation.matching_pairs and slot.matching_tags == relation.matching_tags and slot.shared_packages == relation.shared_packages and slot.introduced_tags == relation.introduced_tags and genuine_pairs(slot, build), "Card offer explanation references genuine definition metadata and member-scoped edges: %d/%d" % [seed_value, slot.slot])
			if slot.selected_role == "COMPLEMENT": suite.check(relation.is_complement and not slot.matching_pairs.is_empty(), "Complement contains an actual setup/payoff pair: %d/%d" % [seed_value, slot.slot])
			if slot.selected_role == "BRIDGE": suite.check(relation.is_bridge and not slot.introduced_tags.is_empty() and not slot.shared_packages.is_empty(), "Bridge introduces a mechanism inside a genuine shared package: %d/%d" % [seed_value, slot.slot])
			selected_roles[slot.selected_role] += 1
			if slot.fallback: fallbacks[slot.requested_role] += 1
			occurrences[slot.card_id] = int(occurrences.get(slot.card_id, 0)) + 1
	var dirty_pool: Array = [Catalog.get_card("strike"), "strike", "UNKNOWN", TestCard, null, "dash"]
	var dirty: Dictionary = Planner.plan(dirty_pool, build, 3, state.run_deck_state.card_definition_ids)
	suite.check(dirty.ids.size() == 2 and dirty.ids.has("strike") and dirty.ids.has("dash") and dirty.insufficient_candidates and dirty.rejected_counts.duplicate == 1 and dirty.rejected_counts.unknown == 1 and dirty.rejected_counts.test_only == 1 and dirty.rejected_counts.invalid == 1, "Planner filters duplicates, unknown IDs, TEST resources and invalid candidates without inventing compensation")
	seed(8951)
	var expected := [randi(), randi()]
	seed(8951)
	var actual: Array = [randi()]
	Planner.plan(pool, build, 987654, state.run_deck_state.card_definition_ids)
	actual.append(randi())
	suite.check(actual == expected and contents.size() > 1, "Card planning uses isolated RNG while different seeds actually change offered card orders")
	var dash: Dictionary = Synergy.describe_card("dash")
	var step: Dictionary = Synergy.describe_card("tactical_step")
	var momentum: Dictionary = Synergy.describe_trait("momentum", "RUN_DOG_1")
	suite.check(dash.setup_tags.has(Tags.Tag.POSITION) and step.setup_tags.has(Tags.Tag.POSITION) and not dash.setup_tags.has(Tags.Tag.MOVE) and not step.setup_tags.has(Tags.Tag.MOVE) and not dash.capabilities.active_move and not step.capabilities.active_move and not Synergy.compare(dash, [momentum]).matching_tags.has(Tags.Tag.MOVE) and not Synergy.compare(step, [momentum]).matching_tags.has(Tags.Tag.MOVE), "CARD Dash and Tactical Step describe POSITION and CARD without falsely supplying active MOVE or Momentum")
	var controlled_build: Array = []
	for item: Dictionary in build:
		if item.kind == "SKILL" and item.id == "mark_prey": controlled_build.append(item)
	var bridge_relation := Synergy.compare(Synergy.describe_card("distracting_bark"), controlled_build)
	for seed_value: int in 256:
		var candidate: Dictionary = Planner.plan(["strike", "distracting_bark", "stand_firm"], controlled_build, seed_value, [])
		if candidate.slots.size() == 3 and candidate.slots[1].selected_role == "BRIDGE":
			controlled_bridge_plan = candidate
			break
	suite.check(controlled_build.size() == 1 and bridge_relation.is_bridge and not bridge_relation.introduced_tags.is_empty() and not bridge_relation.shared_packages.is_empty() and not controlled_bridge_plan.is_empty(), "Explicitly controlled MarkPrey-only build can generate a real Bridge from formal Distracting Bark metadata")
	observations["formal_build"] = {"initial_deck_count": 12, "bridge_available_count": 0, "selected_roles": selected_roles, "requested_role_fallbacks": fallbacks, "card_occurrences": occurrences, "unique_ordered_offers": contents.size()}
	observations["controlled_bridge"] = {"fixture_label": "受控小型构筑示例（非正式Run）", "build": controlled_build, "relation": bridge_relation, "plan": controlled_bridge_plan.duplicate(true)}


func model_checks() -> void:
	var state := card_state(42)
	var model := Model.new(state)
	suite.check(state.run_phase == State.RunPhase.CARD_REWARD and model.begin_node() and model.reward_generation_count == 1 and model.offer_history.size() == 1 and state.card_offer_history.size() == 1 and not model.resolved, "Current Card node creates one cached offer and waits for an explicit choice")
	var plan := model.get_offer()
	for attempt: int in 20:
		suite.check(model.begin_node() and model.get_offer() == plan and model.reward_generation_count == 1 and state.card_offer_history.size() == 1, "Reading or reopening a Card node cannot reroll its offer: " + str(attempt))
	var clone := model.get_offer()
	clone.ids.clear()
	clone.slots[0].reason = "CHANGED"
	suite.check(model.get_offer() == plan and Result.is_plain(plan), "Exported cached Card plan owns nested values and cannot mutate the live cache")
	var before := state.export_data()
	suite.check(not model.choose_card("UNKNOWN") and not model.choose_card("leash_test") and state.export_data() == before, "Unknown and TEST choices are atomically rejected")
	var selected: String = plan.ids[0]
	var facts := party_facts(state)
	suite.check(model.choose_card(selected) and model.resolved and state.run_phase == State.RunPhase.CARD_REWARD and state.run_deck_state.card_definition_ids.size() == 13 and state.run_deck_state.cards_acquired == [selected] and state.card_reward_history.size() == 1 and party_facts(state) == facts and state.current_node_id == model.node_id, "One valid Card choice adds one persistent definition and records ADD without completing or advancing the node")
	var change: Dictionary = model.last_change
	suite.check(change.type == "ADD" and change.card_id == selected and change.deck_size_before == 12 and change.deck_size_after == 13 and change.deck_before.size() == 12 and change.deck_after.size() == 13 and Result.is_plain(change), "Card change facts contain real before/after deck IDs and the locked offer role")
	var resolved_before := state.export_data()
	suite.check(not model.choose_card(selected) and not model.skip() and state.export_data() == resolved_before and model.get_offer() == plan, "Resolved node rejects repeated acquisition or Skip and keeps the displayed offer stable")
	var reconstructed := Model.new(state)
	suite.check(reconstructed.begin_node() and reconstructed.resolved and reconstructed.get_offer() == plan and reconstructed.last_change == change and reconstructed.reward_generation_count == 1 and not reconstructed.choose_card(selected), "Reconstructing a model from Run history restores its cache and resolution without reroll or duplicate grant")
	var skip_state := card_state(44)
	skip_state.party_members[0].current_hp -= 2
	skip_state.party_members[0].current_stress = 3
	var skip_model := Model.new(skip_state)
	var skip_facts := party_facts(skip_state)
	var deck_before := skip_state.run_deck_state.export_data()
	suite.check(skip_model.begin_node() and skip_model.skip() and skip_model.resolved and skip_model.last_change.type == "SKIP" and skip_model.last_change.deck_size_before == 12 and skip_model.last_change.deck_size_after == 12 and skip_state.run_deck_state.export_data() == deck_before and party_facts(skip_state) == skip_facts and skip_state.run_phase == State.RunPhase.CARD_REWARD, "Card Skip preserves HP, Stress, Skills, Trait and deck without compensation or automatic route advancement")
	var empty_state := card_state(45)
	var empty := Model.new(empty_state, [])
	suite.check(empty.begin_node() and empty.get_offer().ids.is_empty() and empty.get_offer().insufficient_candidates and empty.skip(), "Explicit empty Card pool stays empty and permits only normal Skip")
	var capped_state := card_state(46)
	suite.check(capped_state.run_deck_state.add_card("strike"), "Controlled copy-cap fixture acquires the third Strike")
	var capped := Model.new(capped_state)
	suite.check(capped.begin_node() and not capped.get_offer().ids.has("strike") and capped.get_offer().rejected_counts.copy_cap == 1 and not capped.choose_card("strike"), "A card at two starting copies may reach three once and is then excluded from reward candidates")
	for card in Catalog.get_cards():
		while capped_state.run_deck_state.can_add_card(card.id): capped_state.run_deck_state.add_card(card.id)
	var exhausted := Planner.plan(Catalog.get_cards(), Synergy.build_context(capped_state), 42, capped_state.run_deck_state.card_definition_ids)
	suite.check(exhausted.ids.is_empty() and exhausted.rejected_counts.copy_cap == 9 and exhausted.insufficient_candidates and capped_state.run_deck_state.validate().is_empty(), "All formal cards at copy cap produce an honest empty offer without illegal duplicates")
	var stale_state := card_state(47)
	var stale := Model.new(stale_state)
	stale_state.run_phase = State.RunPhase.ROUTE_SELECTION
	suite.check(not stale.begin_node() and not stale.choose_card("strike") and not stale.skip() and stale.get_offer().is_empty(), "Card Model rejects generation and actions outside the current Card node phase")


func click_button(button: Button, label: String) -> void:
	suite.check(button != null and button.is_visible_in_tree() and not button.disabled and suite.root.get_visible_rect().encloses(button.get_global_rect()), "Card Reward clicks visible enabled actual UI: " + label)
	if button == null or not button.is_visible_in_tree() or button.disabled: return
	await suite.click_at(button.get_global_rect().get_center())
	await suite.process_frame


func card_node_fixture(screen: Node, seed_value: int, attrition: bool = false) -> bool:
	if not helpers.start_battle_fixture(screen, seed_value, helpers.members()): return false
	var battle: Battle = await helpers.bind_battle(screen)
	if battle == null: return false
	if attrition:
		battle.player_units[0].take_damage(2)
		battle.player_units[0].stress = 3
	await click_button(screen.debug_clear_button, "clear first Battle")
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	if screen.run_state.run_phase != State.RunPhase.SKILL_REWARD: return false
	await click_button(screen.reward_ui.skip_button, "Skip Skill Reward")
	await click_button(screen.reward_ui.next_button, "return to route")
	for id: String in screen.run_state.route_graph.get_available_node_ids():
		if screen.run_state.route_graph.get_node(id).node_type == RouteNode.NodeType.CARD_REWARD:
			if not screen.select_route_node(id): return false
			await suite.process_frame
			await suite.process_frame
			return screen.run_state.run_phase == State.RunPhase.CARD_REWARD and screen.card_reward_model != null and screen.node_ui.visible
	return false


func choice_button(screen: Node, card_id: String) -> Button:
	for button: Button in screen.node_ui.choice_buttons:
		if button.get_meta("choice_id", "") == card_id: return button
	return null


func offer_layout_checks(screen: Node, size: Vector2i) -> void:
	suite.root.size = size
	await suite.process_frame
	await suite.process_frame
	var plan: Dictionary = screen.card_reward_model.get_offer()
	suite.check(screen.node_ui.choice_buttons.size() == 3 and screen.node_ui.choice_labels.size() == 3 and screen.node_ui.title_label.text == "卡牌奖励" and screen.node_ui.skip_button.text.contains("跳过") and screen.node_ui.next_button.text == "返回路线", "Card node shows three choices and readable Chinese controls: " + str(size))
	for index: int in screen.node_ui.choice_buttons.size():
		var button: Button = screen.node_ui.choice_buttons[index]
		var details: RichTextLabel = screen.node_ui.choice_labels[index]
		var slot: Dictionary = plan.slots[index]
		var card = Catalog.get_card(slot.card_id)
		suite.check(button.is_visible_in_tree() and not button.disabled and suite.root.get_visible_rect().encloses(button.get_global_rect()) and suite.root.get_visible_rect().encloses(details.get_global_rect()) and button.text.contains(card.display_name) and details.text.contains(card.description) and button.tooltip_text.contains(card.description) and button.tooltip_text.contains(String(slot.reason)) and not details.text.contains("�") and not button.text.contains("�"), "All three compact Card choices fit simultaneously with full Chinese descriptions and truthful Smart tooltips: %s/%d" % [size, index])
		suite.check(button.tooltip_text.contains("供给：") and button.tooltip_text.contains("利用：") and button.tooltip_text.contains("协同包：") and button.tooltip_text.contains("推荐原因："), "Card tooltip preserves actual Smart supply, payoff, package and recommendation fields: %s/%d" % [size, index])
		if slot.fallback: suite.check(button.tooltip_text.contains("回退"), "Unavailable Smart role is explicitly labeled as fallback in the Card tooltip: %s/%d" % [size, index])


func ensure_drawn(deck: Deck, definition_id: String, physical_id: int = -1) -> Card:
	var wanted: Card = null
	for card: Card in deck._all_cards:
		if card.data.id == definition_id and (physical_id < 0 or card.instance_id == physical_id):
			wanted = card
			break
	if wanted == null: return null
	if deck.hand.has(wanted): return wanted
	if not deck.draw_pile.has(wanted): return null
	if deck.hand.size() == deck.MAX_HAND_SIZE:
		var discard: Card = deck.hand[0]
		for card: Card in deck.hand:
			if card.data.id != "dash":
				discard = card
				break
		deck.discard_card(discard)
	deck.draw_pile.erase(wanted)
	deck.draw_pile.append(wanted)
	return wanted if deck.draw_card() == wanted else null


func click_hand_card(screen: Node, card: Card) -> bool:
	var battle: Battle = screen.battle
	battle._update_ui()
	await suite.process_frame
	await suite.process_frame
	for button: Button in battle.hand_ui.cards_row.get_children():
		if button.card == card:
			suite.check(not button.disabled and button.is_visible_in_tree(), "The newly drawn physical card is selectable through the actual shared hand UI")
			await suite.click_at(screen.battle_container.get_global_transform() * button.get_global_rect().get_center())
			await suite.process_frame
			return battle.selected_card == card
	return false


func acquisition_ui_checks() -> void:
	var selected_seed := -1
	for seed_value: int in 1000:
		var candidate := Model.new(card_state(seed_value, OfferMode12C.Mode.SMART_SYNERGY))
		if candidate.begin_node() and candidate.get_offer().ids.has("strike"):
			selected_seed = seed_value
			break
	suite.check(selected_seed >= 0, "A deterministic formal Run seed offers the real third Strike copy")
	if selected_seed < 0: return
	var screen: Node = await helpers.fresh(Vector2i(1152, 800))
	suite.check(screen.set_reward_offer_mode(OfferMode12C.Mode.SMART_SYNERGY), "Legacy Card role illustration explicitly enables SMART_SYNERGY")
	suite.check(await card_node_fixture(screen, selected_seed), "Actual Battle victory, Skill Skip and explicit Card node choice enter the real Card Reward screen")
	if screen.run_state.run_phase != State.RunPhase.CARD_REWARD: return
	var plan: Dictionary = screen.card_reward_model.get_offer()
	var before: Dictionary = screen.run_state.export_data()
	suite.check(not screen.finish_utility_node() and not screen.advance_room() and not screen.enter_battle() and not screen.select_route_node(screen.run_state.current_node_id) and screen.run_state.export_data() == before, "Unresolved Card node cannot be bypassed, reentered or advanced through unrelated controller APIs")
	await offer_layout_checks(screen, Vector2i(1152, 800))
	await suite.capture("12b-13-card-three-choices")
	await offer_layout_checks(screen, Vector2i(1152, 648))
	await suite.capture("12b-13-card-three-choices-1152x648")
	await offer_layout_checks(screen, Vector2i(1152, 800))
	var complement_visible: bool = plan.slots.any(func(slot: Dictionary) -> bool: return slot.selected_role == "COMPLEMENT")
	suite.check(complement_visible, "Formal Run Card screen includes an actual Complement with a genuine matching edge")
	await suite.capture("12b-14-card-complement")
	if not controlled_bridge_plan.is_empty():
		screen.node_ui.show_card_offer(controlled_bridge_plan, screen.run_state.run_deck_state, "受控小型构筑示例（非正式Run）")
		for button: Button in screen.node_ui.choice_buttons: button.disabled = true
		screen.node_ui.skip_button.disabled = true
		await suite.process_frame
		await suite.process_frame
		suite.check(screen.node_ui.title_label.text.contains("非正式Run") and screen.node_ui.choice_buttons[1].tooltip_text.contains("引入机制：") and screen.node_ui.choice_buttons[1].tooltip_text.contains("共享协同包：") and screen.card_reward_model.get_offer() == plan and screen.run_state.export_data() == before, "Controlled real Bridge illustration retains its truthful tooltip and cannot mutate the actual cached Run offer or deck")
		await suite.capture("12b-15-card-bridge-controlled")
		screen.node_ui.show_card_offer(plan, screen.run_state.run_deck_state)
		await suite.process_frame
		await suite.process_frame
	suite.check(screen.node_ui.choice_buttons[1].tooltip_text.contains("桥接 → 探索（回退）") and screen.node_ui.choice_buttons[1].tooltip_text.contains("无可用桥接"), "Formal twelve-card Run preserves honest Bridge-to-Wildcard fallback in its tooltip after restoring the real cached plan")
	await suite.capture("12b-16-card-wildcard-fallback")
	await offer_layout_checks(screen, Vector2i(1280, 800))
	await click_button(choice_button(screen, "strike"), "acquire third Strike")
	suite.check(screen.card_reward_model.resolved and screen.run_state.run_phase == State.RunPhase.CARD_REWARD and screen.run_state.run_deck_state.card_definition_ids.size() == 13 and screen.run_state.run_deck_state.count_card("strike") == 3 and screen.run_state.card_reward_history.size() == 1 and screen.run_state.card_reward_history[0].type == "ADD" and not screen.node_ui.next_button.disabled and screen.node_ui.change_label.text.contains("12") and screen.node_ui.change_label.text.contains("13"), "Actual Card choice adds one definition, displays twelve-to-thirteen change and waits for the explicit return button")
	await suite.capture("12b-17-card-deck12-to13")
	var acquired_snapshot: Dictionary = screen.run_state.export_data()
	suite.check(not screen.choose_reward_card("strike") and not screen.skip_card_reward() and screen.run_state.export_data() == acquired_snapshot, "Resolved real Card screen refuses repeated click APIs without extra card history")
	await click_button(screen.node_ui.next_button, "finish resolved Card node")
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and not screen.finish_utility_node() and helpers.finish_route_fixture(screen), "Resolved Card Next completes once and the next Battle still requires an explicit route selection")
	var battle: Battle = await helpers.bind_battle(screen)
	if battle == null: return
	suite.check(battle.deck.total_cards == 13 and battle.deck.hand.size() == 5 and battle.deck.draw_pile.size() == 8 and battle.deck.discard_pile.is_empty() and battle.deck.validate_deck_integrity(), "Next selected Battle owns thirteen fresh physical cards with clean opening piles")
	var acquired: Card = ensure_drawn(battle.deck, "strike", 13)
	suite.check(acquired != null and battle.deck.hand.has(acquired) and acquired.instance_id == 13 and battle.deck.validate_deck_integrity(), "The actual newly acquired thirteenth Strike instance enters hand through DeckManager.draw_card")
	if acquired == null: return
	var actor: Player = battle.current_acting_unit as Player
	var target: Node2D = battle.enemy_units[0]
	var destination := Vector2i(-999, -999)
	for coordinate: Vector2i in battle.grid.get_hex_neighbors(actor.hex_coordinate):
		if battle.grid.cells.has(coordinate) and battle.grid.cells[coordinate].walkable and not battle.grid.is_occupied(coordinate):
			destination = coordinate
			break
	suite.check(destination != Vector2i(-999, -999), "Controlled combat placement finds an ordinary free adjacent hex for a legal acquired Strike")
	if destination == Vector2i(-999, -999): return
	battle._move_actor(target, destination)
	battle._resolve_battlefield_change()
	var hp_before: int = target.hp
	var ap_before: int = actor.ap
	suite.check(await click_hand_card(screen, acquired) and battle.card_targets.has(target.hex_coordinate), "Actual hand button selects the exact acquired CardInstance and exposes a legal enemy target")
	await helpers.click_hex(screen, target.hex_coordinate)
	suite.check(target.hp == hp_before - 4 and actor.ap == ap_before - 1 and battle.deck.discard_pile.has(acquired) and not battle.deck.hand.has(acquired) and battle.deck.total_cards == 13 and battle.deck.validate_deck_integrity() and actor.action_memory.used_card_this_turn, "Clicking the real target executes acquired Strike for four damage and one AP, then discards that same physical copy")
	var dash: Card = ensure_drawn(battle.deck, "dash")
	var active_before: int = actor.action_memory.active_move_hexes_this_turn
	var origin: Vector2i = actor.hex_coordinate
	if dash != null and await click_hand_card(screen, dash):
		var move_to := Vector2i(-999, -999)
		for coordinate: Vector2i in battle.card_targets:
			if battle.grid.hex_distance(origin, coordinate) >= 2:
				move_to = coordinate
				break
		if move_to != Vector2i(-999, -999):
			await helpers.click_hex(screen, move_to)
			suite.check(actor.hex_coordinate == move_to and battle.deck.discard_pile.has(dash) and actor.action_memory.active_move_hexes_this_turn == active_before, "Actual CARD Dash changes position without recording active MOVE, matching the reward metadata negative case")
		else: suite.check(false, "Controlled Dash fixture has a legal two-hex target")
	else: suite.check(false, "Controlled Dash fixture draws and selects an existing physical card")
	await suite.capture("12b-18-next-battle-deck13")
	var after_cap: Dictionary = Planner.plan(Catalog.get_cards(), Synergy.build_context(screen.run_state), 55, screen.run_state.run_deck_state.card_definition_ids)
	suite.check(not after_cap.ids.has("strike") and after_cap.rejected_counts.copy_cap == 1 and screen.run_state.run_deck_state.cards_acquired == ["strike"], "Actual acquired third Strike is excluded from future offers without changing the persistent deck during play")
	observations["actual_acquisition"] = {"seed": selected_seed, "plan": plan, "change": screen.run_state.card_reward_history[0].duplicate(true), "next_battle_card_count": battle.deck.total_cards, "acquired_physical_id": acquired.instance_id, "actual_strike_damage": hp_before - target.hp, "actual_strike_ap_cost": 1, "card_dash_active_move_recorded": actor.action_memory.active_move_hexes_this_turn - active_before}


func skip_ui_checks() -> void:
	var screen: Node = await helpers.fresh(Vector2i(1152, 800))
	suite.check(await card_node_fixture(screen, 44, true), "Attrition fixture reaches a real Card Reward node through the Battle and Skill UI")
	if screen.run_state.run_phase != State.RunPhase.CARD_REWARD: return
	var facts := party_facts(screen.run_state)
	var deck_before: Dictionary = screen.run_state.run_deck_state.export_data()
	var plan: Dictionary = screen.card_reward_model.get_offer()
	await click_button(screen.node_ui.skip_button, "Skip Card node")
	suite.check(screen.card_reward_model.resolved and screen.card_reward_model.last_change.type == "SKIP" and screen.run_state.run_deck_state.export_data() == deck_before and party_facts(screen.run_state) == facts and screen.run_state.card_reward_history.size() == 1 and screen.run_state.card_reward_history[0].deck_size_after == 12 and screen.run_state.run_phase == State.RunPhase.CARD_REWARD and screen.card_reward_model.get_offer() == plan, "Actual Card Skip preserves depleted HP, Stress, Skills, Traits and twelve-card deck with exactly one SKIP fact")
	var before: Dictionary = screen.run_state.export_data()
	suite.check(not screen.skip_card_reward() and not screen.choose_reward_card(plan.ids[0]) and screen.run_state.export_data() == before, "Skipped actual Card node rejects a later acquisition or second Skip")
	await click_button(screen.node_ui.next_button, "finish skipped Card node")
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and party_facts(screen.run_state) == facts and screen.run_state.run_deck_state.export_data() == deck_before and not screen.finish_utility_node(), "Actual skipped Card Next returns to route once without compensation")
	observations["actual_skip"] = {"party_before_after": facts, "deck_before_after": deck_before, "history": screen.run_state.card_reward_history.duplicate(true)}

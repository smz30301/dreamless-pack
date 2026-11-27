extends Resource

const Helpers = preload("res://tests/stage12a_result_checks.gd")
const Catalog = preload("res://cards/card_catalog.gd")
const RunDeck = preload("res://run/run_deck_state.gd")
const State = preload("res://run/run_state.gd")
const Setup = preload("res://run/battle_setup_data.gd")
const Adapter = preload("res://run/run_battle_adapter.gd")
const Result = preload("res://run/battle_result_data.gd")
const Battle = preload("res://scripts/battle_test.gd")
const BattleScene = preload("res://scenes/battle_test.tscn")
const Deck = preload("res://cards/deck_manager.gd")
const Card = preload("res://cards/card_instance.gd")
const CardData = preload("res://cards/card_data.gd")
const TestCard = preload("res://cards/data/leash_test.tres")
const SandboxScene = preload("res://scenes/combat_sandbox.tscn")
const Sandbox = preload("res://sandbox/combat_sandbox.gd")
const EXPECTED_INITIAL: Array[String] = ["strike", "strike", "dash", "tactical_step", "shove", "first_aid", "heavy_bite", "heavy_bite", "stand_firm", "quick_shot", "quick_shot", "distracting_bark"]
var suite: Variant
var helpers: Resource
var observations: Dictionary = {"controlled_combat_fixture": true, "sample_type": "DEBUG_ASSISTED", "reward_ui_not_used_in_deck_foundation": true}


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	var before: Dictionary = suite.definitions_snapshot_12a()
	catalog_checks()
	run_data_checks()
	setup_adapter_checks()
	await persistent_battle_checks()
	await standalone_and_sandbox_checks()
	suite.check(suite.definitions_snapshot_12a() == before, "Persistent Run deck construction, acquisition, Battle materialization and restart preserve all shared definitions")
	suite.ecosystem_observations["run_deck"] = observations.duplicate(true)


func definition_ids(definitions: Array) -> Array[String]:
	var ids: Array[String] = []
	for definition: CardData in definitions: ids.append(definition.id)
	return ids


func instance_ids(cards: Array[Card]) -> Array[String]:
	var ids: Array[String] = []
	for card: Card in cards: ids.append(card.data.id)
	return ids


func object_ids(deck: Deck) -> Array[int]:
	var ids: Array[int] = []
	for card: Card in deck._all_cards: ids.append(card.get_instance_id())
	return ids


func weak_cards(deck: Deck) -> Array[WeakRef]:
	var references: Array[WeakRef] = []
	for card: Card in deck._all_cards: references.append(weakref(card))
	return references


func catalog_checks() -> void:
	var scene: Battle = BattleScene.instantiate() as Battle
	var actual: Array[String] = definition_ids(scene.get_node("DeckManager").starting_deck)
	scene.free()
	var script_default := Deck.new()
	var legacy: Array[String] = definition_ids(script_default.starting_deck)
	script_default.free()
	suite.check(actual == EXPECTED_INITIAL and Catalog.initial_deck_ids() == actual and actual.size() == 12 and legacy.size() == 10 and legacy != actual, "Run initial deck reads the real Battle scene's twelve definitions rather than the DeckManager script's legacy ten-card default")
	var cards: Array = Catalog.get_cards()
	var ids: Array[String] = definition_ids(cards)
	ids.sort()
	var expected: Array[String] = ["strike", "dash", "tactical_step", "shove", "first_aid", "heavy_bite", "stand_firm", "quick_shot", "distracting_bark"]
	expected.sort()
	suite.check(ids == expected and cards.size() == 9 and not ids.has("leash_test") and Catalog.get_card("leash_test") == null and Catalog.get_card("UNKNOWN") == null and not Catalog.is_playable(TestCard) and not Catalog.is_playable(null), "Formal CardCatalog contains exactly nine playable cards and excludes TEST, unknown and null definitions")
	for card: CardData in cards:
		suite.check(Catalog.is_playable(card) and Catalog.get_card(card.id) == card and not card.display_name.is_empty() and not card.effects.is_empty(), "Every formal CardCatalog entry resolves its existing readonly CardData: " + card.id)
	suite.check(not Catalog.is_playable(Catalog.get_card("strike").duplicate(true)), "A modified copy cannot impersonate a formal shared card definition merely by keeping its ID")
	cards.clear()
	var returned: Array[String] = Catalog.initial_deck_ids()
	returned.clear()
	suite.check(Catalog.get_cards().size() == 9 and Catalog.initial_deck_ids() == EXPECTED_INITIAL, "Mutating returned catalog and initial-deck arrays cannot alter source definitions")
	observations["initial_card_ids"] = actual
	observations["initial_card_count"] = actual.size()
	observations["legacy_script_default_count"] = legacy.size()
	observations["formal_card_ids"] = ids


func run_data_checks() -> void:
	var first := RunDeck.new()
	var second := RunDeck.new()
	suite.check(first.validate().is_empty() and first.max_copy_per_card == 3 and first.initial_card_ids == EXPECTED_INITIAL and first.card_definition_ids == EXPECTED_INITIAL and first.cards_acquired.is_empty(), "Fresh RunDeckState owns the scene-derived starting IDs with a default per-card cap of three")
	suite.check(first.count_card("strike") == 2 and first.can_add_card("strike") and first.add_card("strike") and first.count_card("strike") == 3 and not first.can_add_card("strike"), "A starting two-copy card may be acquired once to reach the three-copy cap")
	var capped: Dictionary = first.export_data()
	suite.check(not first.add_card("strike") and first.export_data() == capped and first.cards_acquired == ["strike"], "A capped acquisition is rejected atomically without an extra acquired-card record")
	suite.check(second.card_definition_ids == EXPECTED_INITIAL and second.cards_acquired.is_empty() and first.card_definition_ids.size() == 13 and first.initial_card_ids == EXPECTED_INITIAL, "Independent Run decks and their original starting snapshots are unaffected by another deck's acquisition")
	var invalid_before: Dictionary = second.export_data()
	suite.check(not second.can_add_card("leash_test") and not second.add_card("leash_test") and not second.add_card("UNKNOWN") and not second.add_card("") and second.export_data() == invalid_before, "Run deck refuses TEST, unknown and empty IDs without mutating its persistent list")
	suite.check(second.count_card("stand_firm") == 1 and second.add_card("stand_firm") and second.add_card("stand_firm") and second.count_card("stand_firm") == 3 and not second.add_card("stand_firm"), "Copy counting uses definition IDs and applies equally to cards starting with one copy")
	var snapshot: Dictionary = first.export_data()
	suite.check(Result.is_plain(snapshot), "Run deck export contains definition IDs and values without CardData or CardInstance references")
	snapshot.initial_card_ids.clear()
	snapshot.card_definition_ids.clear()
	snapshot.cards_acquired.clear()
	suite.check(first.initial_card_ids == EXPECTED_INITIAL and first.card_definition_ids.size() == 13 and first.cards_acquired == ["strike"], "Nested exported deck arrays own their data and cannot mutate the live deck")
	var bad := RunDeck.new()
	bad.card_definition_ids.append("leash_test")
	suite.check(not bad.validate().is_empty(), "Run deck validation detects a TEST ID inserted through a malformed external fixture")
	var state_a := State.new(42, "", preload("res://run/reward_offer_mode.gd").Mode.RANDOM_THREE, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	var state_b := State.new(42, "", preload("res://run/reward_offer_mode.gd").Mode.RANDOM_THREE, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	suite.check(state_a.run_deck_state != state_b.run_deck_state and state_a.run_deck_state.add_card("first_aid") and state_b.run_deck_state.card_definition_ids == EXPECTED_INITIAL, "Every newly constructed RunState owns a separate persistent deck even with the same seed")


func setup_adapter_checks() -> void:
	var state := State.new(42, "", preload("res://run/reward_offer_mode.gd").Mode.RANDOM_THREE, preload("res://run/run_route_profile.gd").ROUTE_PROFILE_V1)
	state.party_members = helpers.members()
	suite.check(state.run_deck_state.add_card("first_aid"), "Controlled Setup fixture acquires one formal card")
	var setup: Setup = Setup.from_state(state) as Setup
	suite.check(setup.deck_definition_ids == state.run_deck_state.card_definition_ids and setup.deck_definition_ids.size() == 13 and setup.validate().is_empty(), "BattleSetup copies the persistent thirteen-card definition list")
	setup.deck_definition_ids[0] = "UNKNOWN"
	suite.check(state.run_deck_state.card_definition_ids[0] == "strike" and not setup.validate().is_empty(), "BattleSetup owns its deck array and rejects unknown IDs before materializing Battle")
	setup = Setup.from_state(state) as Setup
	var prepared: Dictionary = Adapter.prepare(setup)
	suite.check(prepared.error.is_empty() and prepared.battle != null, "Run adapter accepts a validated persistent deck")
	if prepared.battle != null:
		var battle: Battle = prepared.battle as Battle
		suite.check(definition_ids(battle.get_node("DeckManager").starting_deck) == state.run_deck_state.card_definition_ids, "Adapter assigns new CardData array from persistent IDs before Battle enters the tree")
		battle.free()
	setup.deck_definition_ids.clear()
	suite.check(not setup.validate().is_empty() and Adapter.prepare(setup).battle == null, "A real Run setup rejects an accidentally empty persistent deck rather than silently restoring the default")
	setup.require_run_deck = false
	prepared = Adapter.prepare(setup)
	suite.check(prepared.error.is_empty() and prepared.battle != null, "An optional empty deck override preserves legacy BattleSetup callers")
	if prepared.battle != null:
		suite.check(definition_ids(prepared.battle.get_node("DeckManager").starting_deck) == EXPECTED_INITIAL, "Empty override retains the Battle scene's original twelve-card deck")
		prepared.battle.free()
	setup.deck_definition_ids.assign(["leash_test"])
	suite.check(not setup.validate().is_empty() and Adapter.prepare(setup).battle == null, "TEST card input cannot enter a Run Battle through the adapter contract")


func click_button(button: Button, label: String) -> void:
	suite.check(button != null and button.is_visible_in_tree() and not button.disabled, "Persistent-deck verification clicks a visible enabled UI button: " + label)
	if button == null or not button.is_visible_in_tree() or button.disabled: return
	await suite.click_at(button.get_global_rect().get_center())
	await suite.process_frame


func physical_copy_checks(deck: Deck) -> void:
	var strike_ids: Array[int] = []
	var physical_ids: Dictionary = {}
	var object_id_set: Dictionary = {}
	for card: Card in deck._all_cards:
		physical_ids[card.instance_id] = true
		object_id_set[card.get_instance_id()] = true
		if card.data.id == "strike": strike_ids.append(card.get_instance_id())
	suite.check(strike_ids.size() == 2 and strike_ids[0] != strike_ids[1] and physical_ids.size() == deck.total_cards and object_id_set.size() == deck.total_cards and deck.validate_deck_integrity(), "Repeated definition IDs produce distinct physical CardInstances and every physical card belongs to exactly one pile")


func draw_acquired_copy(deck: Deck) -> bool:
	# 只调整既有实体牌的抽取顺序，确保检查到追加在第十三位的那一份牌。
	var acquired: Card = null
	for card: Card in deck._all_cards:
		if card.instance_id == 13 and card.data.id == "first_aid": acquired = card
	if acquired == null: return false
	if deck.hand.has(acquired): return true
	if not deck.draw_pile.has(acquired): return false
	if deck.hand.size() == deck.MAX_HAND_SIZE: deck.discard_card(deck.hand[0])
	deck.draw_pile.erase(acquired)
	deck.draw_pile.append(acquired)
	return deck.draw_card() == acquired and deck.hand.has(acquired) and deck.validate_deck_integrity()


func persistent_battle_checks() -> void:
	var screen: Node = await helpers.fresh()
	suite.check(helpers.start_battle_fixture(screen, 42, helpers.members()), "Persistent deck fixture explicitly selects the first real Battle")
	var battle: Battle = await helpers.bind_battle(screen)
	if battle == null: return
	suite.check(battle.deck.total_cards == 12 and battle.deck.hand.size() == 5 and battle.deck.draw_pile.size() == 7 and battle.deck.discard_pile.is_empty() and instance_ids(battle.deck._all_cards) == EXPECTED_INITIAL, "First Battle creates the exact scene-derived twelve physical cards and fresh opening piles")
	physical_copy_checks(battle.deck)
	var old_ids: Array[int] = object_ids(battle.deck)
	var old_refs: Array[WeakRef] = weak_cards(battle.deck)
	battle.deck.discard_hand()
	battle.deck.draw_cards(3)
	suite.check(battle.deck.hand.size() == 3 and battle.deck.draw_pile.size() == 4 and battle.deck.discard_pile.size() == 5 and battle.deck.validate_deck_integrity(), "Outgoing Battle has real dirty hand, draw and discard runtime to release")
	suite.check(screen.run_state.run_deck_state.add_card("first_aid") and screen.run_state.run_deck_state.card_definition_ids.size() == 13 and screen.run_state.run_deck_state.cards_acquired == ["first_aid"] and battle.deck.total_cards == 12, "A controlled persistent acquisition changes only future Battle definitions and does not inject a physical card into the active Battle")
	await click_button(screen.debug_clear_button, "clear Battle one")
	await suite.process_frame
	await suite.process_frame
	suite.battle = null
	suite.check(not is_instance_valid(battle) and old_refs.all(func(reference: WeakRef) -> bool: return reference.get_ref() == null), "Releasing the old Battle frees every CardInstance without a strong instance reference retained by the Run")
	suite.check(screen.run_state.run_phase == State.RunPhase.SKILL_REWARD and screen.run_state.run_deck_state.card_definition_ids.size() == 13, "BattleResult preserves the acquired persistent deck independently of hand and discard runtime")
	await click_button(screen.reward_ui.skip_button, "Skill Skip")
	await click_button(screen.reward_ui.next_button, "return to route")
	suite.check(helpers.finish_route_fixture(screen), "Fixture explicitly skips Utility reward and selects Battle two")
	battle = await helpers.bind_battle(screen)
	if battle == null: return
	suite.check(battle.deck.total_cards == 13 and battle.deck.hand.size() == 5 and battle.deck.draw_pile.size() == 8 and battle.deck.discard_pile.is_empty() and instance_ids(battle.deck._all_cards) == screen.run_state.run_deck_state.card_definition_ids and object_ids(battle.deck).all(func(id: int) -> bool: return not old_ids.has(id)), "Next Battle materializes thirteen fresh physical cards and resets all three piles without reusing old instances")
	physical_copy_checks(battle.deck)
	suite.check(draw_acquired_copy(battle.deck) and battle.deck.hand.any(func(card: Card) -> bool: return card.instance_id == 13 and card.data.id == "first_aid"), "The newly acquired physical copy can actually enter the next Battle's hand through DeckManager.draw_card")
	battle._update_ui()
	await suite.process_frame
	await suite.capture("12b-18-next-battle-deck13")
	observations["next_battle"] = {"total_cards": battle.deck.total_cards, "persistent_ids": screen.run_state.run_deck_state.card_definition_ids.duplicate(), "cards_acquired": screen.run_state.run_deck_state.cards_acquired.duplicate(), "new_physical_copy_drawn": true, "old_card_instances_released": old_refs.all(func(reference: WeakRef) -> bool: return reference.get_ref() == null)}
	var second_refs: Array[WeakRef] = weak_cards(battle.deck)
	suite.check(screen.request_abandon() and screen.confirm_abandon() and screen.run_state.run_phase == State.RunPhase.ABANDONED and screen.restart_same_seed(), "Controlled thirteen-card Run can abandon and restart through normal Run lifecycle")
	await suite.process_frame
	suite.battle = null
	suite.check(second_refs.all(func(reference: WeakRef) -> bool: return reference.get_ref() == null) and screen.run_state.run_deck_state.card_definition_ids == EXPECTED_INITIAL and screen.run_state.run_deck_state.initial_card_ids == EXPECTED_INITIAL and screen.run_state.run_deck_state.cards_acquired.is_empty(), "Same-seed restart frees outgoing CardInstances and resets persistent deck and acquisition history to the initial twelve")
	suite.check(helpers.start_battle_fixture(screen, 42, screen.setup_ui.get_members()), "Restarted initial deck can enter a newly selected Battle")
	battle = await helpers.bind_battle(screen)
	suite.check(battle != null and battle.deck.total_cards == 12 and battle.deck.hand.size() == 5 and battle.deck.discard_pile.is_empty(), "Restarted real Battle again owns twelve cards with clean opening piles")


func release_fixture() -> void:
	if is_instance_valid(suite.run_screen):
		suite.run_screen.shutdown()
		suite.run_screen.free()
	suite.run_screen = null
	if is_instance_valid(suite.sandbox): suite.sandbox.free()
	suite.sandbox = null
	if is_instance_valid(suite.battle):
		suite.battle.shutdown()
		suite.battle.free()
	suite.battle = null


func standalone_and_sandbox_checks() -> void:
	release_fixture()
	var battle: Battle = BattleScene.instantiate() as Battle
	battle.debug_fixed_seed = 42
	battle.debug_events = false
	battle.enemy_turn_delay = 60.0
	suite.battle = battle
	suite.root.add_child(battle)
	suite.current_scene = battle
	await suite.process_frame
	suite.check(not battle.run_mode and battle.deck.total_cards == 12 and instance_ids(battle.deck._all_cards) == EXPECTED_INITIAL and battle.deck.validate_deck_integrity(), "Standalone F6 battle_test retains its original scene deck and does not acquire Run-only card state")
	for index: int in [0, 7]:
		release_fixture()
		var sandbox: Sandbox = SandboxScene.instantiate() as Sandbox
		sandbox.initial_scenario_index = index
		suite.sandbox = sandbox
		suite.root.add_child(sandbox)
		suite.current_scene = sandbox
		suite.battle = sandbox.battle
		sandbox.battle.enemy_turn_delay = 60.0
		await suite.process_frame
		await suite.process_frame
		var expected: Array[String] = []
		expected.assign(sandbox.SCENARIOS[index].starting_deck)
		suite.check(sandbox.last_error.is_empty() and sandbox.battle.deck.total_cards == expected.size() and instance_ids(sandbox.battle.deck._all_cards) == expected and sandbox.battle.deck.validate_deck_integrity(), "Sandbox retains its own fixture deck rather than applying the Run catalog or default deck: " + str(index))
		if index == 7: suite.check(expected.has("leash_test") and sandbox.battle.deck._all_cards.any(func(card: Card) -> bool: return card.data.id == "leash_test"), "Run exclusion of TEST cards does not remove the existing Sandbox Leash fixture")
		observations["sandbox_" + str(index)] = {"card_count": expected.size(), "definition_ids": expected}
	release_fixture()
	await suite.process_frame
	suite.check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Run, standalone and Sandbox deck fixtures release all owned nodes")

extends Resource

const Deck = preload("res://cards/deck_manager.gd")
const Cards = preload("res://cards/card_catalog.gd")
const RunDeck = preload("res://run/run_deck_state.gd")
const BattleScene = preload("res://scenes/battle_test.tscn")

var suite: Variant
var observations: Dictionary = {}


func run(test_suite: Variant) -> void:
	suite = test_suite
	await fresh_legacy()
	await card_interaction_checks()
	await successful_play_checks()
	await draw_discard_checks()
	await shuffle_and_skip_checks()
	await batch_draw_checks()
	await formal_deck_checks()
	await shutdown_checks()
	empty_deck_checks()
	suite.ecosystem_observations["cards_animation"] = observations.duplicate(true)
	cleanup_battle()
	await suite.process_frame


func fresh_legacy() -> void:
	cleanup_battle()
	var player_hexes: Array[Vector2i] = [Vector2i(2, 2), Vector2i(2, 4)]
	var enemy_hexes: Array[Vector2i] = [Vector2i(3, 2), Vector2i(6, 1), Vector2i(6, 5)]
	await suite.reset_battle(player_hexes, enemy_hexes)
	suite.battle.presentation.skip_all()
	suite.battle.animation_settings.headless_realtime = true
	suite.battle.animation_settings.skip_animations = false
	suite.battle.presentation.record_event_history = true
	suite.battle.presentation.event_history.clear()
	var hand_ids: Array[String] = ["strike", "dash", "tactical_step", "shove", "first_aid"]
	suite.give_hand(hand_ids)
	await suite.process_frame
	await suite.process_frame
	suite.check(suite.battle.card_animator != null, "Real Battle installs the card presentation adapter")
	suite.check(hand_matches_deck(), "Card presentation starts with five physical cards in authoritative hand order")


func card_interaction_checks() -> void:
	var battle: Node = suite.battle
	var button: Button = battle.hand_ui.cards_row.get_child(0)
	var card: RefCounted = button.card
	var initial: Dictionary = business_snapshot()
	var root_rect: Rect2 = suite.root.get_visible_rect()
	var fits := true
	for child: Button in battle.hand_ui.cards_row.get_children():
		fits = fits and root_rect.encloses(child.get_global_rect()) and not child._name_label.text.is_empty() and not child._cost_label.text.is_empty() and not child._status.text.is_empty()
	suite.check(fits and battle.hand_ui.cards_row.get_child_count() == 5, "Five real card Buttons retain readable name, AP and status inside the window")
	await suite.capture("12c-01-normal-hand-layout")
	suite.root.size = Vector2i(1152, 648)
	await suite.process_frame
	await suite.process_frame
	var narrow_fits := true
	var narrow_geometry: Array[Dictionary] = []
	for child: Button in battle.hand_ui.cards_row.get_children():
		narrow_geometry.append(card_geometry(child))
		narrow_fits = narrow_fits and suite.root.get_visible_rect().encloses(child.visual_root.get_global_rect()) and face_text_fits(child)
	suite.check(narrow_fits and hand_matches_deck(), "Five card faces and their status lines remain reachable at 1152x648")
	await suite.capture("12c-01b-hand-layout-1152x648")
	suite.root.size = Vector2i(1280, 800)
	await suite.process_frame
	await suite.process_frame
	var root_position: Vector2 = button.position
	observations["hand_layouts"] = {"wide": Vector2i(1280, 800), "narrow": Vector2i(1152, 648), "wide_fits": fits, "narrow_fits": narrow_fits, "narrow_geometry": narrow_geometry}
	await suite.hover_at(button.get_global_rect().get_center())
	var hover_samples: Array[float] = []
	var hover_middle := false
	var deadline: int = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		# Native focus/warp events may arrive after the first injected motion.
		# Keep exercising the real input path at the observed Button center.
		push_hover(button.get_global_rect().get_center())
		var value: float = button.visual_root.scale.x
		if hover_samples.is_empty() or absf(value - hover_samples.back()) > 0.0002: hover_samples.append(value)
		hover_middle = hover_middle or (value > 1.0001 and value < 1.0499)
		if is_equal_approx(value, 1.05): break
		await suite.process_frame
	suite.check(hover_middle and is_equal_approx(button.visual_root.scale.x, 1.05), "Actual card Hover produces an intermediate Tween and settles at 1.05 scale")
	suite.check(button.position.is_equal_approx(root_position) and business_snapshot() == initial, "Hover preserves the HBox slot, AP, hand and battle RNG")
	await suite.capture("12c-02-card-hover")
	await click_card(0)
	var selected_middle := false
	deadline = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		var value: float = button.visual_root.scale.x
		selected_middle = selected_middle or (value > 1.0501 and value < 1.1199)
		if is_equal_approx(value, 1.12) and is_equal_approx(button.visual_root.position.y, -12.0): break
		await suite.process_frame
	suite.check(battle.selected_card == card and selected_middle and is_equal_approx(button.visual_root.scale.x, 1.12), "Actual card click selects the same physical card and animates to 1.12")
	suite.check(is_equal_approx(button.visual_root.position.y, -12.0), "Selected card raises its visual surface by 12 pixels")
	suite.check(suite.root.get_visible_rect().encloses(button.visual_root.get_global_rect()) and face_text_fits(button), "Selected card face, name, AP and status remain fully visible inside the 1280x800 viewport")
	observations["selected_geometry"] = card_geometry(button)
	await suite.hover_at(Vector2(8, 8))
	await until(func() -> bool: return is_equal_approx(button.visual_root.scale.x, 1.12), "Selected card remains enlarged after the mouse leaves")
	suite.check(battle.selected_card == card and is_equal_approx(button.visual_root.position.y, -12.0) and business_snapshot() == initial, "Leaving a selected card preserves its raise and all business state")
	await suite.capture("12c-03-card-selected")
	var plays_before: int = event_count("CARD_PLAY")
	await click_hex(suite.dogs[1].hex_coordinate)
	suite.check(battle.selected_card == card and business_snapshot() == initial and event_count("CARD_PLAY") == plays_before and battle.card_animator.active_proxy_count() == 0, "Actual illegal friendly target creates no flight, AP payment or discard")
	await suite.cancel_input(false)
	var cancel_middle := false
	deadline = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		var value: float = button.visual_root.scale.x
		cancel_middle = cancel_middle or (value > 1.0001 and value < 1.1199)
		if is_equal_approx(value, 1.0) and button.visual_root.position.is_equal_approx(Vector2.ZERO) and button.interaction_tween_count() == 0: break
		await suite.process_frame
	suite.check(battle.selected_card == null and cancel_middle and button.visual_root.scale.is_equal_approx(Vector2.ONE) and button.visual_root.position.is_equal_approx(Vector2.ZERO), "Real Esc smoothly restores the selected card surface to its original slot")
	suite.check(business_snapshot() == initial and hand_matches_deck(), "Cancel leaves the same physical hand, AP, RNG and order")
	await suite.capture("12c-04-card-cancel-restored")
	observations["interaction"] = {"hover_samples": hover_samples, "hover_intermediate": hover_middle, "selected_intermediate": selected_middle, "cancel_intermediate": cancel_middle, "hover_scale": 1.05, "selected_scale": 1.12, "selected_raise": 12}


func successful_play_checks() -> void:
	var battle: Node = suite.battle
	var card: RefCounted = battle.deck.hand[0]
	var actor: Node2D = battle.current_acting_unit
	var target: Node2D = suite.enemies[0]
	var ap: int = actor.ap
	var hp: int = target.hp
	var history_start: int = battle.presentation.event_history.size()
	await click_card(0)
	await until(func() -> bool: return is_equal_approx(battle.hand_ui.get_card_button(card.instance_id).visual_root.scale.x, 1.12), "Successful play fixture reaches its selected card surface")
	await click_hex(target.hex_coordinate)
	suite.check(actor.ap == ap - 1 and target.hp == hp - 4 and not battle.deck.hand.has(card) and battle.deck.discard_pile.count(card) == 1, "Successful real card target commits one payment, four damage and one physical discard")
	suite.check(battle.presentation.is_busy() and not battle._can_player_act(), "A committed card flight holds the shared battle input lock")
	var committed: Dictionary = business_snapshot()
	push_click(suite.battle.grid.to_global(suite.battle.grid.hex_to_pixel(target.hex_coordinate)))
	battle._on_end_turn_pressed()
	battle.select_card(battle.deck.hand[0])
	suite.check(business_snapshot() == committed and battle.selected_card == null, "Repeated target, End Turn and another card cannot submit during the flight")
	var sample: Dictionary = await proxy_intermediate()
	suite.check(not sample.is_empty(), "Successful play has a real visible proxy at an intermediate flight position")
	await suite.capture("12c-05-play-flight-middle")
	await battle.presentation.drain()
	suite.check(event_count("CARD_PLAY", history_start) == 1 and battle.deck.discard_pile.count(card) == 1 and battle.deck.validate_deck_integrity(), "One successful play creates exactly one CARD_PLAY event and conserves the physical deck")
	suite.check(hand_matches_deck() and battle.card_animator.active_proxy_count() == 0 and not battle.presentation.is_busy() and battle._can_player_act(), "Flight completion leaves the authoritative hand order and releases input without a proxy")
	assert_counters("after successful play")
	await suite.capture("12c-06-real-draw-discard-counts")
	observations["successful_play"] = {"proxy_intermediate": sample, "ap_delta": ap - actor.ap, "damage": hp - target.hp, "play_events": event_count("CARD_PLAY", history_start)}


func draw_discard_checks() -> void:
	var battle: Node = suite.battle
	var history_start: int = battle.presentation.event_history.size()
	var drawn: RefCounted = battle.deck.draw_card()
	battle._update_ui()
	suite.check(drawn != null and battle.deck.hand.size() == 5 and event_count("CARD_DRAW", history_start) == 1, "Drawing one physical card creates one real CARD_DRAW event")
	var draw_sample: Dictionary = await proxy_intermediate()
	suite.check(not draw_sample.is_empty(), "Single draw has an observable draw-pile to hand intermediate proxy")
	await suite.capture("12c-07-draw-flight-middle")
	await battle.presentation.drain()
	assert_counters("after single draw")
	var full_snapshot: Dictionary = business_snapshot()
	var full_history: int = battle.presentation.event_history.size()
	suite.check(battle.deck.draw_card() == null, "A full five-card hand rejects an additional draw")
	battle.deck.draw_cards(0)
	suite.check(business_snapshot() == full_snapshot and battle.presentation.event_history.size() == full_history, "Full-hand and zero-count draws create no presentation event or pile mutation")
	history_start = battle.presentation.event_history.size()
	var discarded: Array = [battle.deck.hand[0], battle.deck.hand[1]]
	for card: RefCounted in discarded: suite.check(battle.deck.discard_card(card), "Controlled real discard accepts a current physical hand card")
	battle._update_ui()
	var discard_sample: Dictionary = await proxy_intermediate()
	suite.check(event_count("CARD_DISCARD", history_start) == 2 and not discard_sample.is_empty(), "Two real discards enqueue two distinct physical flights")
	await suite.capture("12c-08-discard-flight-middle")
	await battle.presentation.drain()
	suite.check(battle.deck.hand.size() == 3 and battle.deck.discard_pile.has(discarded[0]) and battle.deck.discard_pile.has(discarded[1]), "Discard animation never restores the logically discarded cards")
	history_start = battle.presentation.event_history.size()
	battle.deck.draw_cards(2)
	battle._update_ui()
	var multi_sample: Dictionary = await proxy_intermediate()
	suite.check(battle.deck.hand.size() == 5 and event_count("CARD_DRAW", history_start) == 2 and not multi_sample.is_empty(), "A two-card refill emits two real draw events with an intermediate visual")
	await suite.capture("12c-07b-multiple-draw")
	await battle.presentation.drain()
	suite.check(hand_matches_deck() and battle.deck.validate_deck_integrity() and battle.card_animator.active_proxy_count() == 0, "Multiple draws preserve physical instance order and clean every proxy")
	assert_counters("after multiple draws")
	observations["draw_discard"] = {"single_draw_intermediate": draw_sample, "discard_intermediate": discard_sample, "multi_draw_intermediate": multi_sample, "full_hand_guard": true}


func shuffle_and_skip_checks() -> void:
	var battle: Node = suite.battle
	# Controlled exhaustion only moves existing entities; the real draw method
	# performs the shuffle and next draw, including its actual local RNG use.
	var existing: Array = []
	existing.append_array(battle.deck.hand)
	existing.append_array(battle.deck.draw_pile)
	existing.append_array(battle.deck.discard_pile)
	battle.deck.hand.clear()
	battle.deck.draw_pile.clear()
	battle.deck.discard_pile.assign(existing)
	battle._update_ui()
	suite.check(battle.deck.validate_deck_integrity() and existing.size() == 10, "Controlled exhausted draw pile conserves all ten existing physical cards")
	var history_start: int = battle.presentation.event_history.size()
	var drawn: RefCounted = battle.deck.draw_card()
	battle._update_ui()
	var kinds: Array[String] = []
	for event: Dictionary in battle.presentation.event_history.slice(history_start): kinds.append(String(event.kind))
	suite.check(drawn != null and kinds == ["DECK_SHUFFLE", "CARD_DRAW"] and battle.deck.discard_pile.is_empty() and battle.deck.draw_pile.size() == 9, "Actual discard exhaustion emits shuffle then draw after authoritative piles are rebuilt")
	var shuffle_sample: Dictionary = await proxy_intermediate()
	suite.check(not shuffle_sample.is_empty() and battle.presentation.is_busy(), "Real reshuffle holds input and displays an intermediate proxy")
	await suite.capture("12c-09-real-reshuffle-middle")
	var committed: Dictionary = business_snapshot()
	await suite.click_at(battle.animation_skip_control.get_global_rect().get_center())
	suite.check(battle.animation_settings.skip_animations and not battle.presentation.is_busy() and battle.presentation.active_tween_count() == 0 and battle.card_animator.active_proxy_count() == 0, "Actual Skip control completes shuffle/draw and clears active Tweens and proxies")
	suite.check(business_snapshot() == committed and hand_matches_deck() and battle._can_player_act(), "Skip preserves the shuffled physical order and releases the battle input lock")
	await suite.click_at(battle.animation_skip_control.get_global_rect().get_center())
	suite.check(not battle.animation_settings.skip_animations, "Actual Skip control can restore normal animation playback")
	assert_counters("after shuffled draw and Skip")
	observations["shuffle"] = {"event_order": kinds, "proxy_intermediate": shuffle_sample, "draw_count": battle.deck.draw_pile.size(), "discard_count": battle.deck.discard_pile.size(), "hand_count": battle.deck.hand.size(), "skip_preserved_business": business_snapshot() == committed}


func formal_deck_checks() -> void:
	var run_deck: RefCounted = RunDeck.new()
	suite.check(run_deck.validate().is_empty() and run_deck.card_definition_ids.size() == 12, "Formal card definitions still supply the twelve-card Run deck")
	await fresh_formal(run_deck.card_definition_ids)
	suite.check(suite.battle.deck.total_cards == 12 and suite.battle.deck.hand.size() == 5 and suite.battle.deck.draw_pile.size() == 7 and hand_matches_deck(), "Formal twelve-card Battle initializes five hand and seven draw entities")
	assert_counters("formal twelve-card Battle")
	await suite.capture("12c-06b-formal-twelve-card-piles")
	suite.check(run_deck.add_card("first_aid") and run_deck.validate().is_empty(), "A genuine RunDeckState reward adds one legal definition")
	await fresh_formal(run_deck.card_definition_ids)
	suite.check(suite.battle.deck.total_cards == 13 and suite.battle.deck.hand.size() == 5 and suite.battle.deck.draw_pile.size() == 8 and suite.battle.deck.validate_deck_integrity(), "Next Battle reconstructs thirteen unique physical cards from the awarded Run definitions")
	assert_counters("formal thirteen-card Battle")
	await suite.capture("12c-37-next-battle-thirteen-cards")
	observations["formal_deck"] = {"initial_count": 12, "awarded_count": 13, "next_battle_hand": 5, "next_battle_draw": 8, "added_definition": "first_aid"}


func batch_draw_checks() -> void:
	var battle: Node = suite.battle
	battle.deck.discard_hand()
	await battle.presentation.drain()
	suite.check(battle.deck.hand.is_empty() and battle.deck.draw_pile.size() >= 5 and battle.deck.validate_deck_integrity(), "Five-card batch fixture empties hand using real discard operations")
	var history_start: int = battle.presentation.event_history.size()
	var flight_start: int = battle.card_animator.flight_history.size()
	var started: int = Time.get_ticks_usec()
	battle.deck.draw_cards(5)
	battle._update_ui()
	var middle: Dictionary = await proxy_intermediate()
	suite.check(battle.card_animator.active_proxy_count() == 5 and not middle.is_empty(), "Opening-size draw batch runs five simultaneous staggered proxies")
	await suite.capture("12c-07c-five-card-draw-batch")
	await battle.presentation.drain()
	var elapsed: float = float(Time.get_ticks_usec() - started) / 1000000.0
	var flights: Array = battle.card_animator.flight_history.slice(flight_start)
	var seen: Dictionary = {}
	var timing_matches: bool = flights.size() == 5
	var maximum_end: float = 0.0
	for index: int in flights.size():
		var flight: Dictionary = flights[index]
		seen[flight.instance_id] = true
		timing_matches = timing_matches and flight.kind == "CARD_DRAW" and is_equal_approx(float(flight.duration), battle.animation_settings.duration(0.18)) and is_equal_approx(float(flight.delay), battle.animation_settings.duration(0.04 * index))
		maximum_end = maxf(maximum_end, float(flight.duration) + float(flight.delay))
		var button: Button = battle.hand_ui.get_card_button(int(flight.instance_id))
		timing_matches = timing_matches and button != null and Vector2(flight.to).is_equal_approx(button.get_global_rect().get_center())
	suite.check(event_count("CARD_DRAW", history_start) == 5 and flights.size() == 5 and seen.size() == 5, "Each real drawn instance emits one event and one flight without follower duplication")
	suite.check(timing_matches and is_equal_approx(maximum_end, battle.animation_settings.duration(0.34)), "Five-card batch uses 0.18-second flights plus 0.04-second stagger for a 0.34-second total at 1x and exact slot destinations")
	suite.check(elapsed < battle.animation_settings.duration(0.9) and hand_matches_deck() and battle.card_animator.active_proxy_count() == 0, "Observed five-card draw completes before serial 0.9-second timing and cleans every proxy")
	observations["five_card_batch"] = {"flights": flights, "maximum_tween_end_seconds": maximum_end, "observed_elapsed_seconds": elapsed, "speed": battle.animation_settings.speed, "intermediate": middle, "physical_hand_order": business_snapshot().piles[1]}


func fresh_formal(ids: Array[String]) -> void:
	# drain() resumes from the queue's finished signal. Leave that signal stack
	# before releasing the controlled fixture's ancestor nodes.
	await suite.process_frame
	cleanup_battle()
	var battle: Node = BattleScene.instantiate()
	battle.animation_settings.skip_animations = true
	battle.animation_settings.headless_realtime = true
	battle.debug_events = false
	battle.debug_fixed_seed = 42
	battle.enemy_turn_delay = 60.0
	battle.get_node("DeckManager").shuffle_seed = 42
	var definitions: Array = []
	for id: String in ids: definitions.append(Cards.get_card(id))
	battle.get_node("DeckManager").starting_deck.assign(definitions)
	for actor_name: String in ["DogA", "DogB", "EnemyA", "EnemyB", "EnemyC", "EnemyD"]:
		battle.get_node("HexGrid/" + actor_name).speed = 100 if actor_name == "DogA" else 1
	suite.root.add_child(battle)
	suite.battle = battle
	suite.dogs.assign(battle.player_units)
	suite.enemies.assign(battle.enemy_units)
	await suite.process_frame
	await suite.process_frame
	battle.animation_settings.skip_animations = false
	battle.presentation.record_event_history = true
	battle.presentation.event_history.clear()


func shutdown_checks() -> void:
	var battle: Node = suite.battle
	var animator: Node = battle.card_animator
	var deck: Node = battle.deck
	var button: Button = battle.hand_ui.cards_row.get_child(0)
	await suite.hover_at(button.get_global_rect().get_center())
	battle.shutdown()
	var disconnected: bool = not deck.presentation_event.is_connected(Callable(animator, "_on_deck_event"))
	suite.check(disconnected and not animator.draw_pile_icon.visible and not animator.discard_pile_icon.visible, "Battle shutdown disconnects Deck events and hides both permanent pile icons")
	await suite.hover_at(Vector2(8, 8))
	await suite.hover_at(button.get_global_rect().get_center())
	var interactions_stopped := true
	for child: Button in battle.hand_ui.cards_row.get_children():
		interactions_stopped = interactions_stopped and child.interaction_tween_count() == 0 and child.visual_root.scale.is_equal_approx(Vector2.ONE) and child.visual_root.position.is_equal_approx(Vector2.ZERO)
	suite.check(interactions_stopped and not battle.presentation.is_busy() and battle.presentation.active_tween_count() == 0 and animator.active_proxy_count() == 0, "Actual mouse input after shutdown cannot recreate card interaction Tweens or visual input locks")
	var history_size: int = battle.presentation.event_history.size()
	suite.check(deck.discard_card(deck.hand[0]) and deck.draw_card() != null, "Shutdown isolation fixture still permits controlled physical deck operations")
	suite.check(battle.presentation.event_history.size() == history_size and not battle.presentation.is_busy() and animator.active_proxy_count() == 0 and not animator.draw_pile_icon.visible and not animator.discard_pile_icon.visible, "Deck activity after shutdown cannot enqueue presentations or redisplay pile icons")
	observations["shutdown"] = {"deck_signal_disconnected": disconnected, "card_interactions_stopped": interactions_stopped, "active_proxies": animator.active_proxy_count(), "active_tweens": battle.presentation.active_tween_count(), "queue_busy": battle.presentation.is_busy(), "new_events": battle.presentation.event_history.size() - history_size}


func empty_deck_checks() -> void:
	var deck := Deck.new()
	deck.starting_deck.clear()
	deck.shuffle_seed = 42
	deck.initialize_deck()
	var events: Array[Dictionary] = []
	deck.presentation_event.connect(func(event: Dictionary) -> void: events.append(event))
	suite.check(deck.draw_card() == null, "A truly empty deck returns null without inventing a card")
	deck.draw_cards(3)
	deck.reshuffle_discard_into_draw()
	suite.check(events.is_empty() and deck.total_cards == 0 and deck.validate_deck_integrity(), "Empty draw/discard exhaustion creates no shuffle, flight or duplicate entity")
	deck.free()


func until(predicate: Callable, label: String, timeout_ms: int = 3000) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while not predicate.call() and Time.get_ticks_msec() < deadline: await suite.process_frame
	var passed: bool = predicate.call()
	suite.check(passed, label)
	return passed


func proxy_intermediate() -> Dictionary:
	var battle: Node = suite.battle
	var deadline: int = Time.get_ticks_msec() + 3000
	var previous: Dictionary = {}
	while Time.get_ticks_msec() < deadline:
		for proxy: Control in battle.card_animator.active_proxies:
			if not is_instance_valid(proxy) or not proxy.is_visible_in_tree(): continue
			var identity: int = proxy.get_instance_id()
			var position: Vector2 = proxy.global_position
			if previous.has(identity) and not position.is_equal_approx(previous[identity]):
				return {"position_before": previous[identity], "position_after": position, "alpha": proxy.modulate.a, "scale": proxy.scale, "active_proxies": battle.card_animator.active_proxy_count(), "queue_busy": battle.presentation.is_busy()}
			previous[identity] = position
		if not battle.presentation.is_busy(): break
		await suite.process_frame
	return {}


func hand_matches_deck() -> bool:
	var battle: Node = suite.battle
	if battle.hand_ui.cards_row.get_child_count() != battle.deck.hand.size(): return false
	for index: int in battle.deck.hand.size():
		var button: Button = battle.hand_ui.cards_row.get_child(index)
		if button.card != battle.deck.hand[index]: return false
	return true


func face_text_fits(button: Button) -> bool:
	var face: Rect2 = button.visual_root.get_global_rect()
	return face.encloses(button._name_label.get_global_rect()) and face.encloses(button._cost_label.get_global_rect()) and face.encloses(button._status.get_global_rect())


func card_geometry(button: Button) -> Dictionary:
	return {"id": button.card.data.id, "button": rect_data(button.get_global_rect()), "visual": rect_data(button.visual_root.get_global_rect()), "name": rect_data(button._name_label.get_global_rect()), "cost": rect_data(button._cost_label.get_global_rect()), "status": rect_data(button._status.get_global_rect())}


func rect_data(rect: Rect2) -> Dictionary:
	return {"x": rect.position.x, "y": rect.position.y, "width": rect.size.x, "height": rect.size.y, "right": rect.end.x, "bottom": rect.end.y}


func assert_counters(label: String) -> void:
	var deck: Node = suite.battle.deck
	var text: String = suite.battle.hand_ui.counters.text
	suite.check(text.contains("抽牌堆：%d" % deck.draw_pile.size()) and text.contains("弃牌堆：%d" % deck.discard_pile.size()) and text.contains("手牌：%d / %d" % [deck.hand.size(), deck.MAX_HAND_SIZE]) and deck.hand.size() + deck.draw_pile.size() + deck.discard_pile.size() == deck.total_cards, "Visible counters reflect the real three-pile cardinalities: " + label)


func event_count(kind: String, from_index: int = 0) -> int:
	var count := 0
	for event: Dictionary in suite.battle.presentation.event_history.slice(from_index):
		if String(event.kind) == kind: count += 1
	return count


func business_snapshot() -> Dictionary:
	var battle: Node = suite.battle
	var piles: Array = []
	for pile: Array in [battle.deck.draw_pile, battle.deck.hand, battle.deck.discard_pile]:
		var ids: Array[int] = []
		for card: RefCounted in pile: ids.append(card.instance_id)
		piles.append(ids)
	var units: Array = []
	for actor: Node2D in battle.player_units + battle.enemy_units:
		units.append({"name": String(actor.name), "hp": actor.hp, "ap": actor.ap if actor.get("ap") != null else 0, "hex": actor.hex_coordinate})
	return {"piles": piles, "units": units, "turn_serial": battle.turn_serial, "battle_state": battle.battle_state, "deck_rng": battle.deck._rng.state, "initiative_rng": battle._initiative_rng.state}


func click_card(index: int) -> void:
	var button: Button = suite.battle.hand_ui.cards_row.get_child(index)
	await suite.click_at(button.get_global_rect().get_center())


func click_hex(hex: Vector2i) -> void:
	await suite.click_at(suite.battle.grid.to_global(suite.battle.grid.hex_to_pixel(hex)))


func push_click(position: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		suite.root.push_input(event, true)


func push_hover(position: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	suite.root.push_input(event, true)


func cleanup_battle() -> void:
	if is_instance_valid(suite.battle):
		suite.battle.shutdown()
		suite.battle.free()
	suite.battle = null

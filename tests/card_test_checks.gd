extends "res://tests/battle_test_checks.gd"
## Reuse the real scene/input/screenshot helpers; fixtures only reorder existing card instances.
const CardData = preload("res://cards/card_data.gd")
const CardInstance = preload("res://cards/card_instance.gd")
const Deck = preload("res://cards/deck_manager.gd")


func give_hand(ids: Array[String]) -> Array[CardInstance]:
	var pool: Array[CardInstance] = []
	pool.append_array(battle.deck.hand)
	pool.append_array(battle.deck.draw_pile)
	pool.append_array(battle.deck.discard_pile)
	battle.deck.hand.clear()
	battle.deck.draw_pile.clear()
	battle.deck.discard_pile.clear()
	for id in ids:
		for card in pool:
			if card.data.id == id:
				battle.deck.hand.append(card)
				pool.erase(card)
				break
	battle.deck.draw_pile.append_array(pool)
	battle._update_ui()
	return battle.deck.hand.duplicate()


func adjacent_battle() -> void:
	await reset_battle([Vector2i(2, 2), Vector2i(2, 4)], [Vector2i(3, 2), Vector2i(6, 1), Vector2i(6, 5)])


func click_card(index: int) -> void:
	await process_frame
	await process_frame
	var button: Button = battle.hand_ui.cards_row.get_child(index)
	await click_at(button.get_global_rect().get_center())


func cancel_input(right_click: bool) -> void:
	if right_click:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = true
		root.push_input(event, true)
	else:
		var event := InputEventKey.new()
		event.keycode = KEY_ESCAPE
		event.pressed = true
		root.push_input(event, true)
	await process_frame


func no_card_highlights() -> bool:
	for cell in battle.grid.cells.values():
		if cell.card_target >= 0:
			return false
	return battle.card_targets.is_empty()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir))
	root.size = Vector2i(1152, 648)
	await reset_battle()
	check(battle.deck.total_cards == 10 and battle.deck.validate_deck_integrity(), "Ten unique card instances at battle start")
	check(battle.deck.hand.size() == 5 and battle.deck.draw_pile.size() == 5 and battle.deck.discard_pile.is_empty(), "Opening piles: Draw 5 / Hand 5 / Discard 0")
	check(battle.selected_unit == dogs[0] and battle.selected_card == null and clear_ranges() and no_card_highlights(), "Opening draw leaves card and action ranges clear")
	check(battle.hand_ui.cards_row.get_child_count() == 5 and battle.hand_ui.counters.text.contains("手牌：5 / 5"), "Hand and pile UI reflect actual deck")
	var content_fits := true
	for button in battle.hand_ui.cards_row.get_children():
		content_fits = content_fits and button._status.get_global_rect().end.y <= button.get_global_rect().end.y and button.get_global_rect().end.x <= battle.hand_ui.get_global_rect().end.x
	check(content_fits, "All five cards and their status text fit inside hand panel")
	await click_card(0)
	check(battle.selected_unit == dogs[0] and battle.selected_card != null, "Current actor may select a card immediately at turn start")
	battle.cancel_card_targeting()
	await capture("01-opening-hand")
	var initial_hand: Array = battle.deck.hand.duplicate()
	await next_unit()
	check(battle.deck.hand == initial_hand and battle.current_acting_unit == dogs[1], "Next dog retains shared hand without drawing")
	check(battle.selected_unit == dogs[1] and battle.selected_card == null and clear_ranges(), "Next dog gets logical control without ranges")

	await adjacent_battle()
	var cards := give_hand(["strike", "dash", "tactical_step", "shove", "first_aid"])
	await click_hex(dogs[0].hex_coordinate)
	await click_card(0)
	check(battle.selected_card == cards[0] and battle.selected_unit == dogs[0], "Real hand click selects card with current dog as actor")
	check(clear_ranges() and battle.card_targets == [Vector2i(3, 2)], "Strike targeting suppresses ordinary ranges; highlights only adjacent enemy")
	check(battle.grid.cells[Vector2i(3, 2)].card_target == CardData.TargetType.ENEMY, "Card target has explicit visual state independent of colors")
	check(battle.preview_label.text.contains("打击") and battle.preview_label.text.contains("小狗 A"), "Targeting UI identifies card and acting unit")
	await capture("02-strike-targeting")
	await click_hex(Vector2i(2, 4))
	check(battle.selected_unit == dogs[0] and battle.selected_card == cards[0] and dogs[0].ap == 3 and battle.deck.hand.size() == 5, "Illegal friendly click neither switches actor nor pays/discards")
	await cancel_input(false)
	check(battle.selected_card == null and no_card_highlights() and dogs[0].ap == 3 and battle.deck.hand.has(cards[0]), "Esc cancels only card, preserving actor, AP and hand")
	check(not battle.movement_range.is_empty() and not battle.attack_targets.is_empty(), "Cancel restores ordinary movement and attack ranges")
	battle.select_card(cards[0])
	await cancel_input(true)
	check(battle.selected_card == null and dogs[0].ap == 3 and battle.deck.discard_pile.is_empty(), "Right click cancels without cost or discard")
	battle.select_card(cards[0])
	await click_hex(enemies[0].hex_coordinate)
	check(enemies[0].hp == 4 and dogs[0].ap == 2 and dogs[1].ap == 3, "Strike does exactly 4 damage and charges only acting dog's 1 AP")
	check(not battle.deck.hand.has(cards[0]) and battle.deck.discard_pile == [cards[0]] and battle.deck.validate_deck_integrity(), "Played physical card moves Hand -> Discard exactly once")
	check(battle.selected_card == null and no_card_highlights(), "Successful card clears targeting and refreshes ordinary actions")
	await click_hex(enemies[0].hex_coordinate)
	check(enemies[0].hp == 0 and dogs[0].ap == 1, "Dog A ordinary attack still does 4 damage for 1 AP after card use")
	check(not battle.deck.discard_card(cards[0]), "Already discarded card cannot be discarded a second time")

	await adjacent_battle()
	cards = give_hand(["strike", "dash", "tactical_step", "shove", "first_aid"])
	battle.handle_hex_click(dogs[0].hex_coordinate)
	dogs[0].ap = 0
	battle._resolve_battlefield_change()
	check(battle.hand_ui.cards_row.get_child(0).disabled and not battle.hand_ui.cards_row.get_child(2).disabled, "Zero AP dims paid cards while leaving Tactical Step available")
	await click_card(0)
	battle.select_card(cards[0])
	check(battle.selected_card == null and enemies[0].hp == 8, "Insufficient AP rejects both button and command entry")
	await click_card(2)
	check(battle.selected_card == cards[2] and battle.card_targets.has(Vector2i(1, 2)), "Zero-cost targeting works at zero AP")
	await click_hex(Vector2i(1, 2))
	check(dogs[0].hex_coordinate == Vector2i(1, 2) and dogs[0].ap == 0 and battle.deck.discard_pile.has(cards[2]), "Tactical Step moves one hex for zero AP and discards")
	check(not battle.grid.is_occupied(Vector2i(2, 2)) and battle.grid.is_occupied(Vector2i(1, 2)), "Step transfers occupancy")
	check(enemies[0].intent.type == Intent.Type.MOVE, "Zero-cost Step also refreshes the adjacent enemy's ATTACK intent")

	await adjacent_battle()
	cards = give_hand(["dash"])
	battle.handle_hex_click(dogs[0].hex_coordinate)
	check(enemies[0].intent.type == Intent.Type.ATTACK, "Dash tactical fixture starts with enemy ATTACK 小狗 A")
	battle.select_card(cards[0])
	check(battle.card_targets.has(Vector2i(0, 1)) and not battle.card_targets.has(Vector2i(0, 0)), "Dash includes BFS distance 3 but excludes distance 4")
	await capture("03-dash-targeting")
	check(battle.play_selected_card(Vector2i(0, 1)), "Dash legal target executes")
	check(dogs[0].hex_coordinate == Vector2i(0, 1) and dogs[0].ap == 2 and not battle.grid.is_occupied(Vector2i(2, 2)), "Dash moves three hexes for one AP and releases old occupancy")
	check(enemies[0].intent.type == Intent.Type.MOVE, "Dash immediately refreshes prior ATTACK into MOVE")
	await reset_battle([Vector2i(2, 2), Vector2i(2, 3)], [Vector2i(3, 2), Vector2i(6, 1), Vector2i(6, 5)], [Vector2i(2, 1), Vector2i(3, 1), Vector2i(1, 2), Vector2i(1, 3)])
	cards = give_hand(["dash"])
	battle.handle_hex_click(dogs[0].hex_coordinate)
	battle.select_card(cards[0])
	check(battle.card_targets.is_empty(), "Dash BFS cannot cross enclosing walls, ally or enemy")
	check(not battle.play_selected_card(Vector2i(2, 4)) and dogs[0].ap == 3 and battle.deck.hand.has(cards[0]), "Unreachable Dash target is rejected before payment")

	for direction: Vector2i in [Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]:
		await reset_battle([Vector2i(3, 3), Vector2i(0, 0)], [Vector2i(3, 3) + direction, Vector2i(8, 0), Vector2i(8, 6)])
		cards = give_hand(["shove"])
		battle.handle_hex_click(dogs[0].hex_coordinate)
		battle.select_card(cards[0])
		var old_hex := enemies[0].hex_coordinate
		check(battle.play_selected_card(old_hex) and enemies[0].hex_coordinate == old_hex + direction, "Shove uses correct axial direction: " + str(direction))
		check(not battle.grid.is_occupied(old_hex) and battle.grid.is_occupied(old_hex + direction) and enemies[0].hp == 8 and dogs[0].ap == 2, "Shove transfers occupancy, charges 1 AP, causes no damage: " + str(direction))
		check(enemies[0].intent.type == Intent.Type.MOVE, "Shove immediately changes adjacent ATTACK into MOVE: " + str(direction))
	await capture("04-after-shove")
	await adjacent_battle()
	cards = give_hand(["shove"])
	battle.handle_hex_click(dogs[0].hex_coordinate)
	battle.grid.set_walkable(Vector2i(4, 2), false)
	battle.select_card(cards[0])
	check(not battle.card_targets.has(enemies[0].hex_coordinate) and not battle.play_selected_card(enemies[0].hex_coordinate), "Shove against wall cannot target or execute")
	check(dogs[0].ap == 3 and battle.deck.hand.has(cards[0]), "Blocked Shove never pays or discards")
	battle.grid.set_walkable(Vector2i(4, 2), true)
	battle.grid.set_occupied(Vector2i(4, 2), true)
	battle._resolve_battlefield_change()
	check(battle.card_targets.is_empty() and not battle.play_selected_card(enemies[0].hex_coordinate), "Shove into occupied destination is rejected")
	await reset_battle([Vector2i(7, 3), Vector2i(0, 0)], [Vector2i(8, 3), Vector2i(8, 0), Vector2i(8, 6)])
	cards = give_hand(["shove"])
	battle.handle_hex_click(dogs[0].hex_coordinate)
	battle.select_card(cards[0])
	check(battle.card_targets.is_empty() and not battle.play_selected_card(Vector2i(8, 3)), "Shove beyond board edge is rejected")

	await adjacent_battle()
	cards = give_hand(["first_aid"])
	dogs[0].take_damage(5)
	await next_unit()
	battle.handle_hex_click(dogs[1].hex_coordinate)
	battle.select_card(cards[0])
	check(battle.card_targets == [dogs[0].hex_coordinate], "First Aid highlights only injured ally within two hexes")
	await capture("05-first-aid")
	await click_hex(dogs[0].hex_coordinate)
	check(dogs[0].hp == 10 and dogs[0].ap == 3 and dogs[1].ap == 2 and battle.selected_unit == dogs[1], "Dog B heals Dog A 7 -> 10, pays own AP, does not switch actor")
	check(battle.deck.discard_pile.has(cards[0]), "First Aid goes to Discard")
	cards = give_hand(["first_aid"])
	dogs[0].hp = dogs[0].max_hp - 1
	battle.select_card(cards[0])
	battle.play_selected_card(dogs[0].hex_coordinate)
	check(dogs[0].hp == dogs[0].max_hp, "Healing clamps at max HP")
	cards = give_hand(["first_aid"])
	battle.select_card(cards[0])
	check(battle.card_targets.is_empty() and not battle.play_selected_card(dogs[0].hex_coordinate), "Full health targets cannot waste First Aid")
	dogs[1].take_damage(2)
	battle._resolve_battlefield_change()
	check(battle.card_targets.has(dogs[1].hex_coordinate) and battle.play_selected_card(dogs[1].hex_coordinate) and dogs[1].hp == dogs[1].max_hp, "First Aid can heal acting unit itself")
	await reset_battle([Vector2i(0, 0), Vector2i(3, 0)], [Vector2i(8, 0), Vector2i(8, 3), Vector2i(8, 6)])
	cards = give_hand(["first_aid"])
	dogs[1].take_damage(5)
	battle.handle_hex_click(dogs[0].hex_coordinate)
	battle.select_card(cards[0])
	check(battle.card_targets.is_empty() and not battle.play_selected_card(dogs[1].hex_coordinate) and dogs[0].ap == 3, "First Aid cannot heal injured ally beyond range two")
	battle._move_actor(dogs[1], Vector2i(2, 0))
	battle._resolve_battlefield_change()
	check(battle.card_targets.has(dogs[1].hex_coordinate), "Targeting updates after external battlefield changes")
	dogs[1].take_damage(99)
	check(not battle.play_selected_card(Vector2i(2, 0)) and battle.deck.hand.has(cards[0]) and dogs[0].ap == 3, "First Aid cannot resurrect an ally that dies before execution")

	await adjacent_battle()
	cards = give_hand(["strike", "dash"])
	battle.handle_hex_click(dogs[0].hex_coordinate)
	battle.select_card(cards[1])
	var stale_hex := Vector2i(1, 2)
	battle.grid.set_occupied(stale_hex, true)
	check(not battle.play_selected_card(stale_hex) and dogs[0].ap == 3 and battle.deck.hand.has(cards[1]), "Revalidation rejects destination occupied after targeting")
	battle.select_card(cards[0])
	enemies[0].take_damage(99)
	check(not battle.play_selected_card(Vector2i(3, 2)) and dogs[0].ap == 3 and battle.deck.hand.has(cards[0]), "Target dying during targeting cannot consume card or AP")
	dogs[0].take_damage(99)
	check(battle.selected_unit == null and battle.selected_card == null and no_card_highlights(), "Acting unit death clears selection and card references safely")
	check(not battle.play_selected_card(Vector2i(1, 1)) and battle.deck.hand.has(cards[0]), "Dead actor cannot execute card")

	await adjacent_battle()
	cards = give_hand(["strike", "strike", "dash", "shove", "first_aid"])
	battle.handle_hex_click(dogs[0].hex_coordinate)
	for card in cards.slice(0, 2):
		battle.select_card(card)
		battle.play_selected_card(Vector2i(3, 2))
	check(enemies[0].hp == 0 and not enemies[0].visible and not battle.grid.is_occupied(Vector2i(3, 2)), "Damage cards kill and release occupancy")
	check(battle.enemy_units.size() == 2 and not battle.intent_label.text.contains("敌人 A"), "Killed enemy immediately leaves Intent list")
	check(battle.deck.hand.size() == 3 and battle.deck.discard_pile.size() == 2, "Two copies of Strike are spent as two distinct cards")
	var retained: Array = battle.deck.hand.duplicate()
	battle.select_card(cards[2])
	battle.enemy_turn_delay = 1.0 # 留足图形模式输入/截图的帧时间。
	await next_unit()
	check(battle.current_acting_unit == dogs[1] and battle.selected_card == null and no_card_highlights(), "End Turn transfers to next dog and clears card targeting")
	check(battle.deck.hand.size() == 3, "Second dog does not refill shared hand")
	await next_unit()
	check(battle.battle_state == Battle.BattleState.ENEMY_UNIT_TURN, "Following enemy acts automatically")
	var all_disabled := true
	for button in battle.hand_ui.cards_row.get_children():
		all_disabled = all_disabled and button.disabled
	check(all_disabled, "Enemy turn disables every card button")
	battle.select_card(cards[2])
	check(battle.selected_card == null and not battle.play_selected_card(Vector2i(0, 0)), "Enemy turn rejects card commands")
	await capture("06-enemy-turn")
	await wait_enemy()
	check(battle.round_number == 2 and battle.deck.hand.size() == 5 and battle.deck.draw_pile.size() == 3, "Only new round refills missing two cards")
	check(battle.deck.hand.has(retained[0]) and battle.deck.hand.has(retained[1]) and battle.deck.hand.has(retained[2]), "Unused identities survive round transition")
	check(battle.selected_unit == dogs[0] and battle.selected_card == null and clear_ranges() and no_card_highlights(), "Round start leaves action ranges hidden")
	await capture("07-new-turn")

	var deck := Deck.new()
	deck.shuffle_seed = 17
	deck.initialize_deck()
	var composition: Dictionary[String, int] = {}
	for card in deck.draw_pile:
		composition[card.data.id] = composition.get(card.data.id, 0) + 1
	check(composition == {"strike": 3, "dash": 2, "tactical_step": 2, "shove": 2, "first_aid": 1}, "Default deck has exactly required 3/2/2/2/1 composition")
	deck.draw_cards(100)
	check(deck.hand.size() == 5 and deck.draw_pile.size() == 5, "Draw respects max hand size even when request is larger")
	deck.discard_hand()
	deck.draw_cards(5)
	check(deck.draw_pile.is_empty() and deck.hand.size() == 5 and deck.discard_pile.size() == 5, "Draw pile can exhaust without duplicating or losing cards")
	var kept := deck.hand[0]
	deck.discard_card(kept)
	deck.draw_card()
	check(deck.hand.size() == 5 and deck.draw_pile.size() == 5 and deck.discard_pile.is_empty() and deck.validate_deck_integrity(), "Empty Draw reshuffles all Discard and continues drawing")
	var repeated_ok := true
	for cycle in range(40):
		deck.discard_card(deck.hand[cycle % deck.hand.size()])
		deck.draw_cards(5)
		repeated_ok = repeated_ok and deck.validate_deck_integrity() and deck.hand.size() == 5
	check(repeated_ok, "Forty draw/discard cycles preserve all ten unique instances")
	deck.draw_pile.append(deck.hand[0])
	check(not deck.validate_deck_integrity(), "Integrity check detects duplicated physical card")
	deck.draw_pile.pop_back()
	deck.free()
	var small := Deck.new()
	small.starting_deck = [Deck.STEP]
	small.initialize_deck()
	small.draw_cards(5)
	check(small.hand.size() == 1 and small.draw_card() == null and small.validate_deck_integrity(), "Empty Draw and Discard stop safely below hand cap")
	small.free()

	await adjacent_battle()
	cards = give_hand(["strike"])
	enemies[1].take_damage(99)
	enemies[2].take_damage(99)
	enemies[0].take_damage(4)
	battle.handle_hex_click(dogs[0].hex_coordinate)
	battle.select_card(cards[0])
	battle.play_selected_card(enemies[0].hex_coordinate)
	check(battle.battle_state == Battle.BattleState.BATTLE_WON and battle.selected_card == null and battle.selected_unit == null and no_card_highlights(), "Last enemy killed by card produces VICTORY and clears targeting")
	check(battle.deck.discard_pile.has(cards[0]) and battle.deck.validate_deck_integrity(), "Winning card completes discard even when battle ends")
	await capture("08-card-victory")
	await adjacent_battle()
	cards = give_hand(["dash"])
	battle.handle_hex_click(dogs[0].hex_coordinate)
	battle.select_card(cards[0])
	dogs[0].take_damage(99)
	dogs[1].take_damage(99)
	check(battle.battle_state == Battle.BattleState.BATTLE_LOST and battle.selected_card == null and no_card_highlights() and battle.hand_ui.cards_row.get_child(0).disabled, "DEFEAT clears targeting and disables hand")

	var file_name := "checks-visual.json" if OS.get_cmdline_user_args().has("--capture") else "checks-headless.json"
	var report := {"engine": Engine.get_version_info().string, "checks": results.size(), "failures": failures, "passed": failures == 0, "results": results}
	var file := FileAccess.open(report_dir + file_name, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	battle.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)

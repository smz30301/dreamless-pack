extends "res://tests/card_test_checks.gd"

const Effect = preload("res://combat/combat_effect_data.gd")
const Resolver = preload("res://combat/combat_effect_resolver.gd")
const Status = preload("res://combat/status_state.gd")
const Skill = preload("res://skills/skill_data.gd")
const Diagnostics = preload("res://sandbox/combat_diagnostics.gd")
const SandboxScene = preload("res://scenes/combat_sandbox.tscn")
const Sandbox = preload("res://sandbox/combat_sandbox.gd")
var diagnostics: Diagnostics
var observations: Dictionary = {}
var sandbox: Sandbox


func fixture(order: Array[int] = [0, 1, 2, 3, 4], player_hexes: Array[Vector2i] = [Vector2i(2, 2), Vector2i(2, 3)], enemy_hexes: Array[Vector2i] = [Vector2i(3, 2), Vector2i(8, 0), Vector2i(8, 6)]) -> void:
	if is_instance_valid(battle): battle.free()
	battle = BattleScene.instantiate()
	use_legacy_enemy_fixture(battle)
	battle.get_node("HexGrid").battlefield_data = null
	battle.debug_events = false
	battle.debug_fixed_seed = 42
	battle.enemy_turn_delay = 0.01
	battle.get_node("DeckManager").shuffle_seed = 42
	battle.get_node("HexGrid").obstacle_hexes.clear()
	var names := ["DogA", "DogB", "EnemyA", "EnemyB", "EnemyC"]
	for i in order.size(): battle.get_node("HexGrid/" + names[order[i]]).speed = 100 - i * 10
	for i in range(2): battle.get_node("HexGrid/" + names[i]).hex_coordinate = player_hexes[i]
	for i in range(3): battle.get_node("HexGrid/" + names[i + 2]).hex_coordinate = enemy_hexes[i]
	diagnostics = Diagnostics.new()
	battle.combat_event.connect(diagnostics.record)
	root.add_child(battle)
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)
	await process_frame
	await process_frame


func status_effect(id: String) -> Resource:
	var effect := Effect.make(Effect.Type.APPLY_STATUS)
	effect.status_id = id
	return effect


func resolve(source: Node2D, target: Node2D, action_effects: Array, destination: Vector2i = Vector2i.ZERO) -> Dictionary:
	battle._action_in_progress = true
	var result: Dictionary = battle.effects.resolve(source, target, action_effects, destination, "TEST")
	battle._action_in_progress = false
	battle._resolve_battlefield_change()
	return result


func find_skill(actor: Player, id: String) -> Skill:
	for skill: Skill in actor.get_active_skills():
		if skill.id == id: return skill
	return null


func use_skill(id: String, target: Vector2i) -> bool:
	battle.select_skill(find_skill(battle.current_acting_unit, id))
	return battle.play_selected_skill(target)


func return_to(actor: Player) -> void:
	await next_unit()
	var deadline := Time.get_ticks_msec() + 5000
	while battle.current_acting_unit != actor and Time.get_ticks_msec() < deadline and actor.is_alive():
		if battle._can_player_act(): await next_unit()
		else: await create_timer(0.02).timeout
	check(battle.current_acting_unit == actor, "Own turn is reached through actual queue")


func _run() -> void:
	if report_dir == "res://../reports/battle-stage5/battle/": report_dir = "res://../reports/battle-stage7/stage7/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir))
	root.size = Vector2i(1280, 800)
	await normal_entry_tests()
	await effect_tests()
	await lifecycle_tests()
	await skill_tests()
	await card_tests()
	await intent_tests()
	await sandbox_tests()
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	var file := FileAccess.open(report_dir + "checks-" + mode + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks": results.size(), "failures": failures, "passed": failures == 0, "results": results}, "\t") + "\n")
	file.close()
	file = FileAccess.open(report_dir + "observations-" + mode + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(observations, "\t") + "\n")
	file.close()
	if is_instance_valid(sandbox): sandbox.free()
	elif is_instance_valid(battle): battle.free()
	await process_frame
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)


func normal_entry_tests() -> void:
	root.size = Vector2i(1152, 648)
	battle = BattleScene.instantiate()
	use_legacy_enemy_fixture(battle)
	battle.get_node("HexGrid").battlefield_data = null
	battle.debug_events = false
	battle.debug_fixed_seed = 64
	battle.enemy_turn_delay = 0.01
	root.add_child(battle)
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)
	await process_frame
	await process_frame
	check(dogs[0].speed == 4 and dogs[1].speed == 6 and battle.deck.total_cards == 12, "Legacy entry fixture uses real shared stats and mixed twelve-card deck")
	check(battle.skill_ui.buttons[0].text.contains("护卫") and battle.skill_ui.buttons[1].text.contains("猛撞"), "Normal F6 entry displays A skills at actual window size")
	var cards := give_hand(["heavy_bite", "stand_firm", "quick_shot", "distracting_bark", "strike"])
	await click_at(battle.skill_ui.buttons[0].get_global_rect().get_center())
	await click_hex(dogs[0].hex_coordinate)
	check(dogs[0].statuses.has("guard") and dogs[0].ap == 2 and battle.status_label.text.contains("护盾") and battle.skill_ui.buttons[0].text.contains("冷却 2"), "Normal entry real click executes skill, shows status and cooldown")
	var font_ok := true
	for control in battle.find_children("*", "Control", true, false):
		if control is Label or control is Button:
			for character in control.text + control.tooltip_text:
				if character.unicode_at(0) >= 0x4e00 and character.unicode_at(0) <= 0x9fff:
					font_ok = font_ok and control.get_theme_font("font").has_char(character.unicode_at(0))
	check(font_ok, "New skill/status/card Chinese glyphs resolve in normal entry")
	await capture("00-normal-entry-skills-cards")
	check(battle.deck.hand == cards, "Normal skill use leaves mixed character hand intact")
	root.size = Vector2i(1280, 800)


func effect_tests() -> void:
	await fixture()
	check(dogs[0].character_id == "DOG_A" and dogs[1].character_id == "DOG_B", "Stable character IDs come from shared resources")
	check(battle.deck.total_cards == 12 and battle.deck.validate_deck_integrity(), "Actual normal scene has twelve physical test cards")
	check(dogs[0].get_active_skills().size() == 2 and dogs[1].get_active_skills().size() == 2 and dogs[0].get_skill_slots().size() == 3 and dogs[1].get_skill_slots().size() == 3, "Default loadouts retain two skills inside three active slots")
	for id in ["heavy_bite", "stand_firm", "quick_shot", "distracting_bark"]:
		check(battle.deck._all_cards.any(func(card): return card.data.id == id), "Normal entry includes character card " + id)
	var result := resolve(dogs[0], enemies[0], [Effect.make(Effect.Type.DAMAGE, 2)])
	check(result.damage == 2 and enemies[0].hp == 6, "DAMAGE effect applies actual HP loss")
	result = resolve(dogs[0], enemies[0], [Effect.make(Effect.Type.HEAL, 99)])
	check(result.healing == 2 and enemies[0].hp == 8, "HEAL effect clamps to maximum for either team")
	result = resolve(dogs[0], dogs[0], [Effect.make(Effect.Type.MOVE_SELF)], Vector2i(1, 2))
	check(dogs[0].hex_coordinate == Vector2i(1, 2) and not battle.grid.is_occupied(Vector2i(2, 2)), "MOVE_SELF updates occupancy")
	result = resolve(dogs[0], dogs[1], [Effect.make(Effect.Type.MOVE_TARGET)], Vector2i(1, 3))
	check(dogs[1].hex_coordinate == Vector2i(1, 3) and result.movement.unit == "DogB", "MOVE_TARGET moves only its friendly target")
	result = resolve(dogs[0], enemies[0], [Effect.make(Effect.Type.PULL)])
	check(enemies[0].hex_coordinate == Vector2i(2, 2) and not battle.grid.is_occupied(Vector2i(3, 2)), "PULL uses aligned axial direction and occupancy")
	result = resolve(dogs[0], enemies[0], [Effect.make(Effect.Type.PUSH)])
	check(enemies[0].hex_coordinate == Vector2i(3, 2), "PUSH reverses pull along axial direction")
	resolve(dogs[0], enemies[0], [status_effect("vulnerable")])
	check(enemies[0].statuses.has("vulnerable"), "APPLY_STATUS installs runtime status")
	resolve(dogs[0], enemies[0], [status_effect("vulnerable")])
	check(enemies[0].statuses.entries.size() == 1 and diagnostics.status_refreshed.vulnerable == 1, "Repeated Vulnerable refreshes instead of stacking")

	var cases: Array = [
		[4, false, true, false, 5], [2, true, false, false, 1],
		[4, true, true, false, 4], [3, false, false, true, 1],
		[1, false, false, true, 0], [4, true, true, true, 2], [0, true, false, false, 0]]
	var actual: Array = []
	for row: Array in cases:
		dogs[0].statuses.entries.clear()
		enemies[0].statuses.entries.clear()
		enemies[0].hp = 8
		if row[1]: dogs[0].statuses.apply("weak")
		if row[2]: enemies[0].statuses.apply("vulnerable")
		if row[3]: enemies[0].statuses.apply("guard")
		var before: Dictionary = enemies[0].statuses.entries.duplicate(true)
		var preview := Resolver.damage_preview(dogs[0], enemies[0], row[0])
		check(preview.final == row[4] and enemies[0].statuses.entries == before, "Damage preview is pure and correct: " + str(row))
		result = resolve(dogs[0], enemies[0], [Effect.make(Effect.Type.DAMAGE, row[0])])
		check(result.damage == row[4] and not enemies[0].statuses.has("guard"), "Damage pipeline executes once and consumes Guard even at zero: " + str(row))
		actual.append(result.damage)
	observations["damage_matrix"] = actual

	await fixture()
	result = resolve(dogs[0], enemies[0], [Effect.make(Effect.Type.DAMAGE, 2), Effect.make(Effect.Type.PUSH), status_effect("vulnerable")])
	check(enemies[0].hp == 6 and enemies[0].hex_coordinate == Vector2i(4, 2) and enemies[0].statuses.has("vulnerable"), "Ordered chain damages, pushes, then applies Vulnerable")
	check(result.effects.map(func(event): return event.effect) == [0, 4, 6], "Effect order is explicit array order")
	await fixture()
	enemies[0].hp = 1
	result = resolve(dogs[0], enemies[0], [Effect.make(Effect.Type.DAMAGE, 2), Effect.make(Effect.Type.PUSH), status_effect("vulnerable")])
	check(result.damage == 1 and result.effects.size() == 1 and not battle.grid.is_occupied(Vector2i(3, 2)) and enemies[0].statuses.entries.is_empty(), "Lethal damage stops later effects and releases occupancy")

	await fixture()
	resolve(dogs[0], enemies[0], [status_effect("rooted")])
	var position := enemies[0].hex_coordinate
	resolve(dogs[0], enemies[0], [Effect.make(Effect.Type.PUSH), Effect.make(Effect.Type.PULL), Effect.make(Effect.Type.MOVE_TARGET)], Vector2i(4, 2))
	check(enemies[0].hex_coordinate == position and diagnostics.status_triggers.rooted == 3, "Rooted blocks push, pull and target movement; actual attempts counted")
	resolve(dogs[0], dogs[0], [status_effect("rooted")])
	battle.handle_hex_click(dogs[0].hex_coordinate)
	check(battle.movement_range.is_empty() and battle.attack_targets.has(position), "Rooted hides movement but preserves ordinary attack")
	battle.handle_hex_click(Vector2i(1, 2))
	check(dogs[0].ap == 3 and dogs[0].hex_coordinate == Vector2i(2, 2), "Rooted movement command costs no AP")
	var cards := give_hand(["dash", "tactical_step", "strike"])
	check(battle.hand_ui.cards_row.get_child(0).disabled and battle.hand_ui.cards_row.get_child(1).disabled and not battle.hand_ui.cards_row.get_child(2).disabled, "Rooted disables movement cards before targeting, preserves attacks")
	for card in cards.slice(0, 2):
		battle.select_card(card)
		check(battle.selected_card == null and dogs[0].ap == 3, "Rooted cannot select movement card " + card.data.id)
	battle.handle_hex_click(position)
	check(enemies[0].hp == 4 and dogs[0].ap == 2, "Rooted actor can still perform ordinary attack")
	observations["rooted"] = diagnostics.export_data()


func lifecycle_tests() -> void:
	var status := Status.new()
	status.apply("vulnerable")
	check(status.end_turn().is_empty(), "Status does not expire before owner begins a turn")
	status.begin_turn()
	check(status.end_turn() == ["vulnerable"], "Status applied before turn expires after next own turn")
	status.begin_turn()
	status.apply("rooted")
	check(status.end_turn().is_empty() and status.has("rooted"), "Status applied during own turn survives that turn end")
	status.begin_turn()
	check(status.end_turn() == ["rooted"], "Self-applied status expires after following own turn")
	status.apply("guard")
	status.begin_turn()
	status.end_turn()
	check(status.has("guard") and status.apply("guard") == "blocked", "Guard has no duration and cannot stack")

	await fixture([0, 1, 2, 3, 4], [Vector2i(2, 2), Vector2i(2, 3)], [Vector2i(8, 0), Vector2i(8, 3), Vector2i(8, 6)])
	check(use_skill("bodyguard", dogs[1].hex_coordinate), "Bodyguard executes in real own turn")
	check(dogs[0].ap == 2 and dogs[1].statuses.has("guard") and dogs[0].skill_cooldowns.bodyguard == 2, "Bodyguard pays 1 AP and sets CD 2")
	await next_unit()
	check(dogs[0].skill_cooldowns.bodyguard == 2, "Other dog turn does not reduce cooldown")
	await return_to(dogs[0])
	check(dogs[0].skill_cooldowns.bodyguard == 1 and not use_skill("bodyguard", dogs[0].hex_coordinate), "Next owner turn CD 1 remains unavailable")
	await return_to(dogs[0])
	check(dogs[0].skill_cooldowns.bodyguard == 0 and use_skill("bodyguard", dogs[0].hex_coordinate), "Second next owner turn CD 0 becomes usable")
	observations["cooldown"] = diagnostics.export_data()

	await fixture([0, 1, 2, 3, 4], [Vector2i(2, 2), Vector2i(2, 3)], [Vector2i(8, 0), Vector2i(8, 3), Vector2i(8, 6)])
	resolve(dogs[0], dogs[0], [status_effect("rooted")])
	await next_unit()
	check(dogs[0].statuses.has("rooted"), "Real own-turn end retains newly applied Rooted")
	await return_to(dogs[0])
	check(dogs[0].statuses.has("rooted") and battle.movement_range.is_empty(), "Rooted survives round start and other unit turns")
	await next_unit()
	check(not dogs[0].statuses.has("rooted"), "Real following own-turn end expires Rooted")


func skill_tests() -> void:
	await fixture()
	var original_deck: Array = [battle.deck.draw_pile.duplicate(), battle.deck.hand.duplicate(), battle.deck.discard_pile.duplicate()]
	await click_at(battle.skill_ui.buttons[0].get_global_rect().get_center())
	check(battle.selected_skill == find_skill(dogs[0], "bodyguard") and battle.selected_card == null, "Real skill button selects current actor skill")
	check(battle.skill_targets.has(dogs[0].hex_coordinate) and battle.skill_targets.has(dogs[1].hex_coordinate), "Bodyguard permits self and adjacent ally")
	await cancel_input(false)
	check(battle.selected_skill == null and dogs[0].ap == 3 and dogs[0].skill_cooldowns.is_empty(), "Esc cancels skill without AP or cooldown")
	battle.select_skill(find_skill(dogs[1], "mark_prey"))
	check(battle.selected_skill == null, "Non-current character skill cannot execute")
	battle.select_skill(find_skill(dogs[0], "bodyguard"))
	check(not battle.play_selected_skill(Vector2i(8, 5)) and dogs[0].ap == 3, "Invalid skill target never charges AP")
	var cards := give_hand(["strike"])
	battle.select_card(cards[0])
	check(battle.selected_skill == null and battle.selected_card == cards[0], "Card selection cancels skill targeting")
	battle.select_skill(find_skill(dogs[0], "bodyguard"))
	check(battle.selected_card == null and battle.card_targets.is_empty(), "Skill selection cancels card targeting")
	original_deck = [battle.deck.draw_pile.duplicate(), battle.deck.hand.duplicate(), battle.deck.discard_pile.duplicate()]
	check(battle.play_selected_skill(dogs[1].hex_coordinate), "Bodyguard resolves through skill targeting")
	check(original_deck == [battle.deck.draw_pile, battle.deck.hand, battle.deck.discard_pile], "Skills never change card piles or physical card count")
	dogs[0].skill_cooldowns.bodyguard = 0
	check(not battle.get_valid_skill_targets(find_skill(dogs[0], "bodyguard")).has(dogs[1].hex_coordinate), "Already guarded ally is not a legal Bodyguard target")
	await capture("01-bodyguard-status")

	for mode in ["free", "wall", "occupied", "edge", "rooted"]:
		await fixture()
		if mode == "wall": battle.grid.set_walkable(Vector2i(4, 2), false)
		if mode == "occupied": battle._move_actor(dogs[1], Vector2i(4, 2))
		if mode == "edge":
			battle._move_actor(dogs[0], Vector2i(7, 2))
			battle._move_actor(enemies[0], Vector2i(8, 2))
		if mode == "rooted": enemies[0].statuses.apply("rooted")
		var old_hex := enemies[0].hex_coordinate
		check(use_skill("battering_ram", old_hex), "Battering Ram accepts target when push is " + mode)
		check(enemies[0].hp == 6 and enemies[0].statuses.has("vulnerable") and dogs[0].ap == 1, "Battering Ram always deals two and applies Vulnerable: " + mode)
		check(enemies[0].hex_coordinate == (Vector2i(4, 2) if mode == "free" else old_hex), "Battering Ram movement respects destination and Rooted: " + mode)
		var intent_events: int = diagnostics.events.filter(func(event): return event.kind == "INTENT").size()
		check(intent_events <= 3, "One final intent refresh after effect chain: " + mode)
		observations["ram_" + mode] = diagnostics.export_data()
		if mode == "free": await capture("02-ram-result")

	await fixture([1, 0, 2, 3, 4])
	check(use_skill("mark_prey", enemies[0].hex_coordinate) and enemies[0].hp == 8 and enemies[0].statuses.has("vulnerable"), "Mark Prey applies Vulnerable without damage")
	check(dogs[1].ap == 2 and dogs[1].skill_cooldowns.mark_prey == 1, "Mark Prey costs one AP and CD 1")
	await return_to(dogs[1])
	check(dogs[1].skill_cooldowns.mark_prey == 0, "CD 1 returns on next own turn")

	await fixture([1, 0, 2, 3, 4])
	var rescue := find_skill(dogs[1], "rescue_step")
	await click_at(battle.skill_ui.buttons[1].get_global_rect().get_center())
	await click_hex(dogs[0].hex_coordinate)
	check(battle.selected_skill == rescue and battle.skill_target_unit == dogs[0] and dogs[1].ap == 3, "Rescue real mouse first stage selects friend without payment")
	check(battle.skill_targets.has(Vector2i(1, 2)) and not battle.skill_targets.has(dogs[1].hex_coordinate), "Rescue destination highlights only adjacent legal empty cells")
	await capture("03-rescue-targeting")
	await cancel_input(true)
	check(battle.selected_skill == null and battle.skill_target_unit == null and dogs[1].skill_cooldowns.is_empty(), "Right click cancels both rescue stages without cooldown")
	battle.select_skill(rescue)
	battle.play_selected_skill(dogs[0].hex_coordinate)
	battle.grid.set_occupied(Vector2i(1, 2), true)
	check(not battle.play_selected_skill(Vector2i(1, 2)) and dogs[1].ap == 3, "Rescue revalidates newly occupied destination")
	battle.grid.set_occupied(Vector2i(1, 2), false)
	check(battle.play_selected_skill(Vector2i(1, 2)), "Rescue second stage commits action")
	check(dogs[0].hex_coordinate == Vector2i(1, 2) and dogs[1].ap == 2 and not battle.grid.is_occupied(Vector2i(2, 2)), "Rescue moves target, updates occupancy, charges only owner")
	check(diagnostics.rescue_intent_changes > 0 and diagnostics.forced_movements.rescue == 1, "Rescue records actual dynamic intent changes")
	observations["rescue"] = diagnostics.export_data()
	await fixture([1, 0, 2, 3, 4])
	dogs[0].statuses.apply("rooted")
	check(not battle.get_valid_skill_targets(rescue).has(dogs[0].hex_coordinate), "Rooted friend cannot be selected for Rescue")
	dogs[0].statuses.remove("rooted")
	battle.select_skill(rescue)
	battle.play_selected_skill(dogs[0].hex_coordinate)
	dogs[0].take_damage(99)
	check(battle.selected_skill == null and battle.skill_target_unit == null and dogs[1].ap == 3, "Friend death cancels stale rescue target safely")


func card_tests() -> void:
	for vulnerable in [false, true]:
		await fixture()
		if vulnerable: enemies[0].statuses.apply("vulnerable")
		var cards := give_hand(["heavy_bite"])
		battle.select_card(cards[0])
		check(battle.play_selected_card(enemies[0].hex_coordinate), "Heavy Bite executes")
		check(enemies[0].hp == (2 if vulnerable else 5) and dogs[0].ap == 2, "Heavy Bite actual damage is six vs Vulnerable, otherwise three")
		check(diagnostics.combos.heavy_bite_vulnerable == (1 if vulnerable else 0), "Heavy Bite bonus counted once only on marked target")
		observations["bite_" + str(vulnerable)] = diagnostics.export_data()

	await fixture()
	var cards := give_hand(["stand_firm", "dash", "tactical_step", "strike"])
	battle.select_card(cards[0])
	check(battle.play_selected_card(dogs[0].hex_coordinate) and dogs[0].statuses.has("guard") and dogs[0].statuses.has("rooted"), "Stand Firm applies Guard then Rooted to self")
	check(dogs[0].ap == 2 and battle.deck.discard_pile.has(cards[0]) and battle.movement_range.is_empty(), "Stand Firm remains a paid physical card")
	observations["stand_firm"] = diagnostics.export_data()
	await capture("04-stand-firm")

	await fixture([1, 0, 2, 3, 4])
	cards = give_hand(["quick_shot", "quick_shot", "distracting_bark"])
	battle.select_card(cards[0])
	check(battle.play_selected_card(enemies[0].hex_coordinate) and enemies[0].hp == 6 and dogs[1].ap == 2, "Quick Shot normal target costs one and deals two")
	enemies[0].statuses.apply("vulnerable")
	dogs[1].ap = 0
	battle._resolve_battlefield_change()
	check(not battle.hand_ui.cards_row.get_child(0).disabled, "Zero AP can select Quick Shot with a legal Vulnerable target")
	await click_card(0)
	await hover_at(battle.grid.to_global(enemies[0].position))
	check(battle.preview_label.text.contains("消耗：0") and battle.hand_ui.cards_row.get_child(0)._cost_label.text == "0 行动点", "Quick Shot preview and card face show actual zero cost")
	await capture("05-quick-shot-zero")
	battle._clear_hover()
	check(battle.hand_ui.cards_row.get_child(0)._cost_label.text == "1 / 0 行动点", "Leaving viewport clears stale target-specific cost")
	check(battle.play_selected_card(enemies[0].hex_coordinate) and enemies[0].hp == 3 and dogs[1].ap == 0, "Quick Shot at zero AP deals three once without refund logic")
	check(diagnostics.combos.quick_shot_free == 1 and battle.deck.discard_pile.size() == 2, "Free Quick Shot is discarded and counted once")
	observations["quick_shot"] = diagnostics.export_data()

	await fixture([1, 0, 2, 3, 4])
	cards = give_hand(["quick_shot"])
	dogs[1].ap = 0
	enemies[0].statuses.apply("vulnerable")
	battle.select_card(cards[0])
	enemies[0].statuses.remove("vulnerable")
	check(not battle.play_selected_card(enemies[0].hex_coordinate) and dogs[1].ap == 0 and battle.deck.hand.has(cards[0]), "Dynamic cost is revalidated before payment when Vulnerable disappears")

	await fixture()
	cards = give_hand(["quick_shot", "distracting_bark", "heavy_bite", "stand_firm"])
	check(not battle.hand_ui.cards_row.get_child(0).disabled and not battle.hand_ui.cards_row.get_child(1).disabled, "A can use both former B-specific cards")
	battle.select_card(cards[0])
	check(battle.selected_card == cards[0] and battle.deck.hand.has(cards[0]), "Cross-character card can be selected without automatic discard")
	battle.cancel_card_targeting()
	check(battle.selected_card == null and battle.deck.hand.has(cards[0]), "Cancelling a shared card retains the original hand instance")
	await next_unit()
	check(not battle.hand_ui.cards_row.get_child(2).disabled and not battle.hand_ui.cards_row.get_child(3).disabled, "B can use both former A-specific cards")
	dogs[1].display_name = "改名测试"
	battle.select_card(cards[0])
	check(battle.selected_card == cards[0] and battle.deck.hand.size() == 4, "Shared card selection survives actor and display-name change")


func intent_tests() -> void:
	await fixture([1, 2, 0, 3, 4], [Vector2i(0, 6), Vector2i(2, 2)])
	var cards := give_hand(["distracting_bark"])
	battle.select_card(cards[0])
	check(battle.play_selected_card(enemies[0].hex_coordinate) and enemies[0].statuses.has("weak") and enemies[0].hp == 8, "Distracting Bark applies Weak without damage")
	check(enemies[0].intent.damage == 1 and battle.intent_label.text.contains("1 伤害"), "Weak updates expected enemy attack damage")
	var before := dogs[1].hp
	await next_unit()
	await wait_enemy()
	check(dogs[1].hp == before - 1 and not enemies[0].statuses.has("weak"), "Weak modifies actual enemy hit once and expires at enemy own end")
	check(diagnostics.status_triggers.weak == 1, "Weak real damage trigger counted, preview not counted")
	observations["weak_attack"] = diagnostics.export_data()

	await fixture([0, 2, 1, 3, 4], [Vector2i(1, 2), Vector2i(2, 2)])
	check(use_skill("bodyguard", dogs[1].hex_coordinate), "A protects threatened B")
	check(enemies[0].intent.target_unit == dogs[1] and enemies[0].intent.damage == 0 and dogs[1].statuses.has("guard"), "Guard preview shows zero without consuming Guard")
	before = dogs[1].hp
	await capture("06-guard-preview")
	await next_unit()
	await wait_enemy()
	check(dogs[1].hp == before and not dogs[1].statuses.has("guard") and diagnostics.status_triggers.guard == 1, "Actual zero damage consumes Guard exactly once")
	observations["guard_attack"] = diagnostics.export_data()


func sandbox_tests() -> void:
	battle.free()
	battle = null
	sandbox = SandboxScene.instantiate()
	root.add_child(sandbox)
	await process_frame
	for index in range(7):
		sandbox.select_scenario(index)
		bind_sandbox()
		check(sandbox.last_error.is_empty() and battle.player_units.size() == 2, "Scenario %d loads" % (index + 1))
		check(dogs[0].character_data == preload("res://characters/data/dog_a.tres") and dogs[1].character_data == preload("res://characters/data/dog_b.tres"), "Scenario %d shares exact character definitions" % (index + 1))
		if index >= 5: await capture("0%d-scenario" % (index + 2))

	sandbox.select_scenario(5)
	bind_sandbox()
	check(battle.current_acting_unit == dogs[1], "Combo scenario fixed seed legitimately gives B before A")
	if battle.current_acting_unit == dogs[1]:
		check(use_skill("mark_prey", enemies[0].hex_coordinate), "Scenario 6 Mark Prey setup")
		await next_unit()
		check(battle.current_acting_unit == dogs[0], "Scenario 6 actual queue reaches A after B")
		var card: CardInstance = battle.deck.hand.filter(func(c): return c.data.id == "heavy_bite")[0]
		battle.select_card(card)
		check(battle.play_selected_card(enemies[0].hex_coordinate) and enemies[0].hp == 2, "Scenario 6 Heavy Bite payoff deals six")
		observations["scenario6_mark_bite"] = sandbox.diagnostics.export_data()
		await capture("09-combo-result")
	sandbox.seed_input.value = 64
	sandbox.restart_scenario()
	bind_sandbox()
	check(battle.current_acting_unit == dogs[0], "Alternate real seed permits A before B without changing speeds")
	check(use_skill("battering_ram", enemies[0].hex_coordinate), "Scenario 6 Ram setup")
	await next_unit()
	var quick: CardInstance = battle.deck.hand.filter(func(c): return c.data.id == "quick_shot")[0]
	battle.select_card(quick)
	check(battle.play_selected_card(enemies[0].hex_coordinate) and dogs[1].ap == 3 and enemies[0].hp == 3, "Scenario 6 B uses free Quick Shot after Ram")
	observations["scenario6_ram_shot"] = sandbox.diagnostics.export_data()

	sandbox.select_scenario(6)
	bind_sandbox()
	check(use_skill("bodyguard", dogs[1].hex_coordinate), "Scenario 7 protects B with Guard")
	await next_unit()
	await next_unit()
	await wait_enemy()
	check(dogs[1].hp == 8 and sandbox.diagnostics.status_triggers.guard == 1, "Scenario 7 guarded enemy attack causes zero")
	observations["scenario7_guard"] = sandbox.diagnostics.export_data()
	sandbox.restart_scenario()
	bind_sandbox()
	await next_unit()
	check(battle.current_acting_unit == dogs[1], "Scenario 7 B can choose reposition instead")
	battle.select_skill(find_skill(dogs[1], "rescue_step"))
	battle.play_selected_skill(dogs[1].hex_coordinate)
	check(battle.play_selected_skill(Vector2i(2, 3)), "Scenario 7 self rescue to legal neighbor")
	check(sandbox.diagnostics.rescue_intent_changes > 0, "Scenario 7 reposition changes enemy preview")
	observations["scenario7_rescue"] = sandbox.diagnostics.export_data()
	sandbox.show_summary()
	await capture("10-stage7-summary")
	sandbox.summary_dialog.hide()

	for index in [5, 6]:
		sandbox.select_scenario(index)
		bind_sandbox()
		var baseline := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		for repeat in range(10):
			dogs[0].statuses.apply("rooted")
			dogs[1].statuses.apply("guard")
			dogs[0].skill_cooldowns.bodyguard = 2
			battle.select_skill(find_skill(battle.current_acting_unit, "rescue_step" if battle.current_acting_unit == dogs[1] else "battering_ram"))
			var old: WeakRef = weakref(battle)
			sandbox.restart_scenario()
			bind_sandbox()
			await process_frame
			check(old.get_ref() == null and dogs[0].statuses.entries.is_empty() and dogs[1].statuses.entries.is_empty() and dogs[0].skill_cooldowns.is_empty() and dogs[1].skill_cooldowns.is_empty(), "Scenario %d restart %d clears old units/status/cooldowns" % [index + 1, repeat + 1])
			check(battle.selected_card == null and battle.selected_skill == null and battle.skill_target_unit == null and battle.grid.cells.values().filter(func(cell): return cell.occupied).size() == 5 and battle.deck.validate_deck_integrity() and sandbox.diagnostics.skills_by_type.bodyguard == 0, "Restart resets targets/occupancy/cards/diagnostics")
		var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		check(after == baseline, "Scenario %d repeated restart has no orphan growth" % (index + 1))
		observations["restart_%d" % (index + 1)] = {"restarts": 10, "orphan_before": baseline, "orphan_after": after}
	observations["speed_order"] = sandbox.simulate_initiative(1000, 12345)
	for index in [5, 6]:
		sandbox.select_scenario(index)
		bind_sandbox()
		battle.enemy_turn_delay = 0.15
		await next_unit()
		await next_unit()
		check(battle.battle_state == Battle.BattleState.ENEMY_UNIT_TURN, "New scenario timer test begins during enemy action")
		sandbox.restart_scenario()
		bind_sandbox()
		var actor: Node2D = battle.current_acting_unit
		var event_count: int = sandbox.diagnostics.events.size()
		await create_timer(0.25).timeout
		check(battle.current_acting_unit == actor and sandbox.diagnostics.events.size() == event_count and dogs[0].hp == 12 and dogs[1].hp == 8, "New scenario restart cancels old enemy callback")
		await complete_current_scenario(index)


func complete_current_scenario(index: int) -> void:
	var deadline := Time.get_ticks_msec() + 12000
	while battle.battle_state not in [Battle.BattleState.BATTLE_WON, Battle.BattleState.BATTLE_LOST] and Time.get_ticks_msec() < deadline:
		if battle._can_player_act():
			var actor := battle.current_acting_unit as Player
			battle.handle_hex_click(actor.hex_coordinate)
			if actor.ap == 0:
				battle._on_end_turn_pressed()
			elif not battle.attack_targets.is_empty():
				battle.handle_hex_click(battle.attack_targets[0])
			else:
				var best: Array[Vector2i] = []
				for enemy in battle.enemy_units:
					for goal in battle.grid.get_hex_neighbors(enemy.hex_coordinate):
						var route := battle.grid.get_shortest_path(actor.hex_coordinate, goal, 100)
						if not route.is_empty() and (best.is_empty() or route.size() < best.size()): best = route
				if best.is_empty(): battle._on_end_turn_pressed()
				else: battle.handle_hex_click(best[mini(actor.move_range_per_ap, best.size()) - 1])
		await create_timer(0.01).timeout
	check(battle.battle_state in [Battle.BattleState.BATTLE_WON, Battle.BattleState.BATTLE_LOST] and sandbox.diagnostics.result != "进行中", "Scenario %d completes using legal ordinary actions" % (index + 1))
	check(battle.deck.validate_deck_integrity() and battle.selected_skill == null and battle.selected_card == null and battle.skill_targets.is_empty(), "New scenario terminal state preserves deck and clears targeting")
	observations["completed_scenario_%d" % (index + 1)] = sandbox.diagnostics.export_data()
	sandbox.summary_dialog.hide()


func bind_sandbox() -> void:
	battle = sandbox.battle
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)
	battle.enemy_turn_delay = 0.01

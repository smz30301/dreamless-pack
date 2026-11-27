extends "res://tests/card_test_checks.gd"
const Entry = preload("res://scripts/initiative_entry.gd")


func roll_signature() -> Array[int]:
	var rolls: Array[int] = []
	for id in range(5):
		for entry in battle.initiative_queue:
			if entry.stable_order == id:
				rolls.append(entry.hidden_roll)
	return rolls


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir))
	root.size = Vector2i(1152, 648)
	await reset_battle([], [], [], [])
	check([dogs[0].speed, dogs[1].speed, enemies[0].speed, enemies[1].speed, enemies[2].speed] == [4, 6, 5, 3, 4], "Default public speeds are 4/6/5/3/4")
	check(battle.round_number == 1 and battle.initiative_queue.size() == 5, "Round one contains every living unit once")
	var rolls := roll_signature()
	var valid := true
	var unique: Array[int] = []
	for entry in battle.initiative_queue:
		valid = valid and entry.hidden_roll >= 1 and entry.hidden_roll <= 6 and entry.initiative_score == entry.speed + entry.hidden_roll
		unique.append(entry.stable_order)
	check(valid and unique.size() == 5, "Every entry contains exactly one hidden d6 plus speed")
	for i in range(1, 5):
		check(not Entry.acts_before(battle.initiative_queue[i], battle.initiative_queue[i - 1]), "Queue is sorted deterministically: " + str(i))
	var text := battle.order_label.text
	check(not text.contains("骰") and not text.contains("分数") and not text.contains("Roll") and not text.contains("Total"), "Timeline exposes names/status only")
	await reset_battle([], [], [], [])
	check(roll_signature() == rolls, "Same initiative seed reproduces per-unit rolls independently of deck")
	var chinese_count := 0
	var fonts_ok := true
	for node in battle.find_children("*", "Control", true, false):
		if node is Label or node is Button:
			var font: Font = node.get_theme_font("font")
			for character in node.text:
				var code: int = character.unicode_at(0)
				if code >= 0x4E00 and code <= 0x9FFF:
					chinese_count += 1
					fonts_ok = fonts_ok and font.has_char(code)
	check(fonts_ok and chinese_count > 100, "Chinese UI font resolves all displayed Chinese glyphs")
	await capture("00-default-speeds")
	var a := Entry.new(dogs[1], 1)
	var b := Entry.new(enemies[0], 2)
	check(a.initiative_score == b.initiative_score and Entry.acts_before(a, b), "Equal scores prefer higher speed without reroll")
	a = Entry.new(dogs[0], 3)
	b = Entry.new(enemies[2], 3)
	check(Entry.acts_before(a, b) and not Entry.acts_before(b, a), "Equal scores/speed prefer stable spawn order")

	await reset_battle()
	rolls = roll_signature()
	check(battle.current_acting_unit == dogs[0] and dogs[0].acting and not dogs[1].acting, "Only current actor has acting marker")
	check(clear_ranges() and battle.selected_card == null, "Unit start shows no ordinary or card ranges")
	var preview: Intent = enemies[0].intent
	await click_hex(dogs[0].hex_coordinate)
	await hover_at(battle.grid.to_global(battle.grid.hex_to_pixel(Vector2i(0, 2))))
	check(enemies[0].intent == preview and roll_signature() == rolls, "Selection and hover neither refresh intents nor reroll")
	await click_hex(dogs[1].hex_coordinate)
	check(battle.current_acting_unit == dogs[0] and battle.selected_unit == dogs[0], "Other dog cannot become actor")
	dogs[0].ap = 1
	dogs[1].ap = 0
	var first_serial := battle.turn_serial
	battle._on_end_turn_pressed()
	battle._on_end_turn_pressed()
	check(battle.battle_state == Battle.BattleState.TURN_TRANSITION and clear_ranges(), "Repeated End Turn is guarded during transition")
	await process_frame
	await process_frame
	check(battle.current_acting_unit == dogs[1] and battle.turn_serial == first_serial + 1 and battle.current_turn_index == 1, "One transition advances exactly once to next dog")
	check(dogs[1].ap == 3 and dogs[0].ap == 1 and clear_ranges(), "Only new actor AP restores, ranges remain hidden")
	check(roll_signature() == rolls and battle.round_number == 1, "Unit transition does not rebuild queue")
	battle.enemy_turn_delay = 1.0
	await next_unit()
	check(battle.current_acting_unit == enemies[0] and enemies[0].acting and not dogs[1].acting, "Next enemy starts automatically with acting marker")
	check(battle.current_enemy_action_snapshot != null and battle.current_enemy_action_snapshot != enemies[0].intent, "Only current enemy receives independent action snapshot")
	var locked := battle.current_enemy_action_snapshot
	var destination := locked.target_hex
	enemies[0].intent.target_hex = Vector2i(99, 99)
	battle.refresh_enemy_intents()
	battle._update_ui()
	check(battle._display_intent(enemies[0]) == locked and locked.target_hex == destination and not battle.intent_label.text.contains("99"), "Displayed and executed snapshot survives preview mutation")
	var enemy_serial := battle.turn_serial
	await click_hex(dogs[0].hex_coordinate)
	battle._on_end_turn_pressed()
	check(battle.turn_serial == enemy_serial and battle.selected_unit == null, "Enemy turn rejects player selection/end commands")
	await capture("01-enemy-lock")
	await wait_enemy()
	check(enemies[0].hex_coordinate == destination, "Enemy executes its locked MOVE")
	check(battle.round_number == 2 and roll_signature() != rolls, "Queue exhaustion starts a new round and new rolls")
	check(dogs[0].ap == 3 and clear_ranges(), "Next round actor AP restores without movement highlight")
	await capture("02-round-two")

	# 两个小狗先后行动，后一名的推击继续更新同一敌人的预览。
	await reset_battle([Vector2i(2, 2), Vector2i(3, 3)], [Vector2i(3, 2), Vector2i(8, 0), Vector2i(8, 6)])
	check(enemies[0].intent.type == Intent.Type.ATTACK and enemies[0].intent.target_unit == dogs[0], "Enemy initially previews ATTACK Dog A")
	await click_hex(dogs[0].hex_coordinate)
	await click_hex(Vector2i(1, 2))
	check(enemies[0].intent.target_unit == dogs[1], "Dog A movement immediately retargets dynamic preview")
	await next_unit()
	var cards := give_hand(["shove"])
	preview = enemies[0].intent
	battle.select_card(cards[0])
	check(battle.play_selected_card(enemies[0].hex_coordinate), "Dog B may Shove during its own turn")
	check(enemies[0].intent != preview and enemies[0].intent.type == Intent.Type.MOVE, "Shove refreshes waiting enemy preview again")
	var final_hex := enemies[0].intent.target_hex
	battle.enemy_turn_delay = 1.0
	await next_unit()
	check(battle.current_enemy_action_snapshot.target_hex == final_hex, "Enemy locks final preview only at its own turn start")

	# 已行动敌人排在本轮尚未行动敌人后，再按公开速度稳定排序。
	await reset_battle([], [], [], [0, 2, 1, 4, 3])
	check(battle.get_enemy_planning_order() == [enemies[0], enemies[2], enemies[1]], "Reservations follow current-round enemy queue order")
	await next_unit()
	await wait_enemy()
	check(battle.current_acting_unit == dogs[1] and battle.has_acted(enemies[0]), "Interleaved enemy yields to next dog")
	check(battle.get_enemy_planning_order() == [enemies[2], enemies[1], enemies[0]], "Acted enemy preview plans after remaining current-round enemies")
	check(battle.intent_label.text.contains("已行动") and battle.intent_label.text.contains("预测"), "Acted enemy preview is explicitly labeled")
	var before := occupied_hexes()
	battle.refresh_enemy_intents()
	check(before == occupied_hexes(), "Reservations never mutate occupancy")
	var moves: Array[Vector2i] = []
	for enemy in enemies:
		if enemy.intent.type == Intent.Type.MOVE:
			moves.append(enemy.intent.target_hex)
	check(moves.size() == battle.reserved_hexes.size(), "MOVE previews reserve distinct endpoints")
	await capture("03-interleaved-queue")

	await reset_battle([Vector2i(2, 2), Vector2i(2, 4)], [Vector2i(8, 0), Vector2i(3, 2), Vector2i(8, 6)], [], [0, 3, 1, 2, 4])
	enemies[1].take_damage(6)
	await click_hex(dogs[0].hex_coordinate)
	await click_hex(enemies[1].hex_coordinate)
	check(not enemies[1].is_alive() and battle.initiative_queue.size() == 5, "Queued enemy death retains entry, releases occupancy")
	await next_unit()
	check(battle.current_acting_unit == dogs[1] and battle.current_turn_index == 2 and battle.initiative_queue[1].completed, "Dead queued enemy safely skipped without skipping next dog")
	check(battle.order_label.text.contains("阵亡"), "Timeline shows dead entry explicitly")
	dogs[1].take_damage(99)
	check(battle.selected_unit == null and clear_ranges(), "Current dog death clears temporary selection immediately")
	await process_frame
	await process_frame
	check(battle.current_acting_unit != dogs[1], "Current dog death safely advances queue")

	await reset_battle([], [], [], [0, 2, 1, 3, 4])
	battle.enemy_turn_delay = 1.0
	await next_unit()
	enemies[0].take_damage(99)
	await process_frame
	await process_frame
	var serial := battle.turn_serial
	check(battle.current_acting_unit == dogs[1], "Current enemy death advances to dog while timer is pending")
	await create_timer(1.1).timeout
	check(battle.current_acting_unit == dogs[1] and battle.turn_serial == serial, "Stale enemy timer cannot advance next dog twice")

	await reset_battle([Vector2i(2, 2), Vector2i(0, 6)], [Vector2i(3, 2), Vector2i(8, 0), Vector2i(8, 6)], [], [0, 2, 1, 3, 4])
	battle.enemy_turn_delay = 1.0
	await next_unit()
	check(battle.current_enemy_action_snapshot.type == Intent.Type.ATTACK, "Adjacent enemy locks attack")
	var hp := dogs[0].hp
	var old_hex := enemies[0].hex_coordinate
	battle._move_actor(dogs[0], Vector2i(0, 0))
	battle._resolve_battlefield_change()
	await wait_enemy()
	check(dogs[0].hp == hp and enemies[0].hex_coordinate == old_hex, "Invalidated locked ATTACK misses instead of changing to MOVE")

	await reset_battle([], [], [], [0, 2, 1, 3, 4])
	battle.enemy_turn_delay = 1.0
	await next_unit()
	destination = battle.current_enemy_action_snapshot.target_hex
	old_hex = enemies[0].hex_coordinate
	battle.grid.set_occupied(destination, true)
	await wait_enemy()
	check(enemies[0].hex_coordinate == old_hex, "Occupied locked MOVE fails without choosing a new endpoint")

	await adjacent_battle()
	cards = give_hand(["first_aid"])
	dogs[1].take_damage(5)
	battle.select_card(cards[0])
	check(battle.play_selected_card(dogs[1].hex_coordinate) and dogs[1].hp == 6 and dogs[0].ap == 2 and dogs[1].ap == 3, "Dog A First Aid heals Dog B but charges only Dog A")
	check(battle.current_acting_unit == dogs[0], "Friendly target never becomes controller")

	await reset_battle([], [], [], [0, 2, 1, 3, 4])
	battle.enemy_turn_delay = 1.0
	await next_unit()
	for enemy in enemies:
		enemy.take_damage(99)
	serial = battle.turn_serial
	await create_timer(1.1).timeout
	check(battle.battle_state == Battle.BattleState.BATTLE_WON and battle.current_acting_unit == null and battle.turn_serial == serial, "Mid-queue victory invalidates pending enemy timer and stops queue")
	await reset_battle([], [], [], [0, 2, 1, 3, 4])
	battle.enemy_turn_delay = 1.0
	await next_unit()
	for dog in dogs:
		dog.take_damage(99)
	serial = battle.turn_serial
	await create_timer(1.1).timeout
	check(battle.battle_state == Battle.BattleState.BATTLE_LOST and battle.current_acting_unit == null and battle.turn_serial == serial, "Mid-queue defeat stops queue and stale timer")
	await finish_report()

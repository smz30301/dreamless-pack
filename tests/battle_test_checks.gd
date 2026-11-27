extends SceneTree
## 无第三方插件；-- --capture 输出实际视口截图。
const BattleScene = preload("res://scenes/battle_test.tscn")
const Battle = preload("res://scripts/battle_test.gd")
const Player = preload("res://scripts/test_unit.gd")
const Enemy = preload("res://scripts/enemy_unit.gd")
const Intent = preload("res://scripts/enemy_intent.gd")
var report_dir: String = "res://../reports/battle-stage5/battle/"

var battle: Battle
var dogs: Array[Player] = []
var enemies: Array[Enemy] = []
var results: Array[Dictionary] = []
var failures: int = 0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--report-dir="):
			report_dir = argument.trim_prefix("--report-dir=").trim_suffix("/") + "/"
	_run.call_deferred()


func check(condition: bool, description: String) -> void:
	results.append({"check": description, "passed": condition})
	if not condition:
		failures += 1
	print("%s: %s" % ["PASS" if condition else "FAIL", description])


func use_legacy_enemy_fixture(instance: Battle) -> void:
	instance.encounter_data = null
	# 旧机制测试保持三步兵夹具；实际 F6 入口使用场景的四职业编组。
	instance.get_node("HexGrid/EnemyD").free()
	for actor_name in ["EnemyA", "EnemyB", "EnemyC"]:
		instance.get_node("HexGrid/" + actor_name).enemy_data = null


func reset_battle(player_hexes: Array[Vector2i] = [], enemy_hexes: Array[Vector2i] = [], walls: Array[Vector2i] = [], order: Array[int] = [0, 1, 2, 3, 4]) -> void:
	if is_instance_valid(battle):
		battle.free()
	battle = BattleScene.instantiate()
	use_legacy_enemy_fixture(battle)
	battle.get_node("HexGrid").battlefield_data = null
	var old_deck: Node = battle.get_node("DeckManager")
	old_deck.starting_deck.assign([old_deck.STRIKE, old_deck.STRIKE, old_deck.STRIKE, old_deck.DASH, old_deck.DASH, old_deck.STEP, old_deck.STEP, old_deck.SHOVE, old_deck.SHOVE, old_deck.AID])
	battle.debug_events = false
	battle.debug_fixed_seed = 42
	var names := ["DogA", "DogB", "EnemyA", "EnemyB", "EnemyC"]
	for i in order.size():
		battle.get_node("HexGrid/" + names[order[i]]).speed = 100 - i * 10
	battle.enemy_turn_delay = 0.01
	battle.get_node("DeckManager").shuffle_seed = 42
	if not player_hexes.is_empty():
		battle.get_node("HexGrid").obstacle_hexes = walls
		for i in range(2):
			battle.get_node("HexGrid/Dog" + ["A", "B"][i]).hex_coordinate = player_hexes[i]
		for i in range(3):
			battle.get_node("HexGrid/Enemy" + ["A", "B", "C"][i]).hex_coordinate = enemy_hexes[i]
	root.add_child(battle)
	dogs.assign(battle.player_units)
	enemies.assign(battle.enemy_units)
	await process_frame
	await process_frame


func hover_at(position: Vector2) -> void:
	# 图形窗口会产生真实鼠标移动；同步位置，避免覆盖随后注入的测试事件。
	if DisplayServer.get_name() != "headless":
		Input.warp_mouse(position)
		await create_timer(0.04).timeout
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	root.push_input(event, true)
	await process_frame
	# 帧内可能收到系统定位/窗口退出事件，断言前再次发送最后一次目标鼠标事件。
	root.push_input(event, true)


func click_at(position: Vector2) -> void:
	await hover_at(position)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = pressed
		root.push_input(event, true)
	await process_frame
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	root.push_input(motion, true)


func click_hex(coordinate: Vector2i) -> void:
	await click_at(battle.grid.to_global(battle.grid.hex_to_pixel(coordinate)))


func clear_ranges() -> bool:
	if not battle.movement_range.is_empty() or not battle.attack_targets.is_empty():
		return false
	for cell: Node2D in battle.grid.cells.values():
		if cell.reachable or cell.attackable:
			return false
	return true


func occupied_hexes() -> Array[Vector2i]:
	var occupied: Array[Vector2i] = []
	for coordinate: Vector2i in battle.grid.cells:
		if battle.grid.is_occupied(coordinate):
			occupied.append(coordinate)
	return occupied


func wait_enemy() -> void:
	var deadline := Time.get_ticks_msec() + 4000
	while battle.battle_state in [Battle.BattleState.ENEMY_UNIT_TURN, Battle.BattleState.TURN_TRANSITION] and Time.get_ticks_msec() < deadline:
		await create_timer(0.01).timeout
	check(battle.battle_state not in [Battle.BattleState.ENEMY_UNIT_TURN, Battle.BattleState.TURN_TRANSITION], "Enemy/transition finishes within timeout")


func next_unit() -> void:
	battle._on_end_turn_pressed()
	await process_frame
	await process_frame


func finish_report() -> void:
	var report := {"engine": Engine.get_version_info().string, "checks": results.size(), "failures": failures, "passed": failures == 0, "results": results}
	var file_name := "checks-visual.json" if OS.get_cmdline_user_args().has("--capture") else "checks-headless.json"
	var file := FileAccess.open(report_dir + file_name, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	battle.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)


func capture(name: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"):
		return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(report_dir + name + ".png") == OK, "Screenshot: " + name)


func _run() -> void:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir)) != OK:
		quit(1)
		return
	root.size = Vector2i(1152, 648)
	await reset_battle()
	check(battle.grid.cells.size() == 63 and dogs.size() == 2 and enemies.size() == 3, "Legacy fixture: 63 hexes, 2 dogs and 3 enemies")
	check(battle.selected_unit == dogs[0] and clear_ranges(), "Battle starts with logical actor but no action ranges")
	check(dogs[0].ap == 3 and dogs[1].ap == 3, "Both dogs begin with independent full AP")
	check(dogs[0].hp == 12 and dogs[1].hp == 8, "F6 battle entry initializes different A/B HP")
	check(battle.preview_label.text.contains("小狗 A：生命上限 12") and battle.preview_label.text.contains("小狗 B：生命上限 8") and battle.preview_label.text.contains("普攻 2 伤害 / 2 格"), "Idle preview shows actual A/B attribute comparison")
	check(occupied_hexes().size() == 5, "Five units own five distinct occupied hexes")
	check(battle.grid.obstacle_hexes.size() == 6, "Map has six obstacles")
	for wall in battle.grid.obstacle_hexes:
		check(not battle.grid.cells[wall].walkable and not battle.grid.is_occupied(wall), "Obstacle is unwalkable and unoccupied: " + str(wall))
	check(not battle.grid.set_occupied(Vector2i(4, 1), true), "Occupancy cannot overwrite an obstacle")
	check(not battle.grid.set_walkable(dogs[0].hex_coordinate, false), "Cannot place obstacle underneath a unit")
	var roundtrip := true
	for q in range(-8, 9):
		for r in range(-8, 9):
			var hex := Vector2i(q, r)
			roundtrip = roundtrip and battle.grid.pixel_to_hex(battle.grid.hex_to_pixel(hex) + Vector2(3, -2)) == hex
	check(roundtrip, "Axial conversions including negative coordinates remain correct")
	check(battle.grid.hex_distance(Vector2i.ZERO, Vector2i(2, -2)) == 2, "Hex distance uses cube axes")
	check(battle.grid.get_hex_neighbors(Vector2i.ZERO).size() == 6, "Six-neighbor topology retained")
	check(battle.grid.get_reachable_costs(Vector2i(-1, -1), 2).is_empty(), "Off-board BFS origin is rejected")
	var distinct: bool = enemies[0].intent != enemies[1].intent and enemies[1].intent != enemies[2].intent
	check(distinct, "Three enemies hold distinct preview objects")
	var before := occupied_hexes()
	battle.refresh_enemy_intents()
	check(occupied_hexes() == before, "Intent reservations do not mutate actual occupancy")
	check(battle.intent_label.text.find("敌人 A") < battle.intent_label.text.find("敌人 B") and battle.intent_label.text.find("敌人 B") < battle.intent_label.text.find("敌人 C"), "UI order is 敌人 A, B, C")
	check(battle.grid.cells[enemies[0].intent.target_hex].move_threat, "Enemy MOVE destination has threat overlay")
	await capture("01-opening")
	await click_hex(Vector2i(3, 2))
	check(dogs[0].ap == 3 and dogs[0].hex_coordinate == Vector2i(2, 2), "Movement requires selecting a dog")
	await click_hex(dogs[0].hex_coordinate)
	check(battle.selected_unit == dogs[0] and dogs[0].selected and not dogs[1].selected, "Click selects 小狗 A only")
	check(battle.grid.cells[dogs[0].hex_coordinate].hovered and battle.hex_label.text == "坐标：(2, 2)", "Hover and axial UI retained")
	check(not battle.movement_range.has(dogs[1].hex_coordinate) and not battle.movement_range.has(Vector2i(4, 2)), "Player BFS excludes ally and obstacle")
	await click_hex(Vector2i(4, 2))
	check(dogs[0].ap == 3, "Clicking obstacle costs no AP")
	await click_hex(Vector2i(8, 0))
	check(dogs[0].ap == 3, "Over-range click costs no AP")
	var old_intent: Intent = enemies[0].intent
	await click_hex(Vector2i(3, 2))
	check(dogs[0].ap == 2 and dogs[1].ap == 3, "小狗 A movement spends only 小狗 A AP")
	check(not battle.grid.is_occupied(Vector2i(2, 2)) and battle.grid.is_occupied(Vector2i(3, 2)), "Player movement transfers occupancy")
	check(enemies[0].intent != old_intent, "Player move immediately refreshes preview objects")
	await click_hex(dogs[1].hex_coordinate)
	check(battle.selected_unit == dogs[0] and battle.current_acting_unit == dogs[0], "Clicking another dog never transfers control")
	await capture("02-current-unit")

	# BFS 的阻挡与真实路径成本使用隔离地图验证。
	await reset_battle([Vector2i(0, 0), Vector2i(0, 1)], [Vector2i(8, 0), Vector2i(8, 3), Vector2i(8, 6)], [Vector2i(1, 0)])
	check(battle.grid.get_movement_range(Vector2i(0, 0), 2).is_empty(), "BFS cannot cross either a wall or another unit in a corner")
	battle.grid.set_walkable(Vector2i(1, 0), true)
	var path: Array[Vector2i] = battle.grid.get_shortest_path(Vector2i(0, 0), Vector2i(2, 0), 2)
	check(path == [Vector2i(1, 0), Vector2i(2, 0)], "Shortest path reconstructs legal two-step route")
	check(battle.grid.get_shortest_path(Vector2i(0, 0), Vector2i(2, 0), 2, [Vector2i(1, 0)]).is_empty(), "Reserved hex blocks traversal in planning BFS")

	await reset_battle([Vector2i(2, 2), Vector2i(2, 4)], [Vector2i(3, 2), Vector2i(8, 0), Vector2i(8, 6)])
	check(enemies[0].intent.type == Intent.Type.ATTACK, "Adjacent enemy previews attack")
	await click_hex(dogs[0].hex_coordinate)
	await hover_at(battle.grid.to_global(enemies[0].position))
	check(battle.preview_label.text.contains("生命：8 → 4"), "Chinese attack preview is accurate")
	await capture("03-attack-preview")
	await click_hex(enemies[0].hex_coordinate)
	check(enemies[0].hp == 4 and dogs[0].ap == 2, "Dog A ordinary attack costs one AP and deals four damage")
	await click_hex(enemies[0].hex_coordinate)
	check(enemies[0].hp == 0 and not battle.grid.is_occupied(enemies[0].hex_coordinate), "Death clamps HP and releases occupancy")
	await click_hex(Vector2i(1, 2))
	check(dogs[0].ap == 0 and clear_ranges(), "Zero AP clears ordinary actions")
	var location := dogs[0].hex_coordinate
	await click_hex(Vector2i(1, 2))
	check(dogs[0].hex_coordinate == location, "Zero AP prevents movement")
	check(battle.current_acting_unit == dogs[0], "Zero AP does not auto-end turn")
	enemies[1].take_damage(99)
	enemies[2].take_damage(99)
	check(battle.battle_state == Battle.BattleState.BATTLE_WON and battle.end_turn_button.disabled and clear_ranges(), "All enemies dead wins and disables actions")
	await capture("04-victory")
	await reset_battle([Vector2i(2, 2), Vector2i(0, 6)], [Vector2i(4, 2), Vector2i(8, 0), Vector2i(8, 6)])
	await click_hex(dogs[0].hex_coordinate)
	check(battle.movement_range.has(Vector2i(0, 2)) and not battle.movement_range.has(Vector2i(0, 1)), "Dog A movement reaches two hexes but not three")
	check(not battle.attack_targets.has(enemies[0].hex_coordinate), "Dog A cannot attack an enemy two hexes away")
	await reset_battle([Vector2i(0, 6), Vector2i(2, 2)], [Vector2i(4, 2), Vector2i(8, 0), Vector2i(8, 6)], [], [1, 0, 2, 3, 4])
	await click_hex(dogs[1].hex_coordinate)
	check(battle.movement_range.has(Vector2i(0, 1)) and not battle.movement_range.has(Vector2i(0, 0)), "Dog B movement reaches three hexes but not four")
	check(battle.attack_targets.has(enemies[0].hex_coordinate), "Dog B can target an enemy two hexes away")
	await click_hex(enemies[0].hex_coordinate)
	check(enemies[0].hp == 6 and dogs[1].ap == 2, "Dog B ranged ordinary attack deals two damage for one AP")
	await click_hex(Vector2i(0, 1))
	check(dogs[1].hex_coordinate == Vector2i(0, 1) and dogs[1].ap == 1 and not battle.grid.is_occupied(Vector2i(2, 2)), "Dog B really moves three hexes for one AP and releases occupancy")
	await capture("06-dog-b-range")
	# 只发起合法普通移动/攻击，不修改生命值，跑完默认数值战斗。
	await reset_battle([], [], [], [])
	var win_deadline := Time.get_ticks_msec() + 10000
	while battle.battle_state not in [Battle.BattleState.BATTLE_WON, Battle.BattleState.BATTLE_LOST] and Time.get_ticks_msec() < win_deadline:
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
						if not route.is_empty() and (best.is_empty() or route.size() < best.size()):
							best = route
				if best.is_empty():
					battle._on_end_turn_pressed()
				else:
					battle.handle_hex_click(best[mini(actor.move_range_per_ap, best.size()) - 1])
		await create_timer(0.01).timeout
	check(battle.battle_state == Battle.BattleState.BATTLE_WON, "Default speeds/HP battle reaches victory using only legal player actions")
	await reset_battle()
	var deadline := Time.get_ticks_msec() + 10000
	while battle.battle_state != Battle.BattleState.BATTLE_LOST and Time.get_ticks_msec() < deadline:
		if battle._can_player_act():
			battle._on_end_turn_pressed()
		await create_timer(0.01).timeout
	check(battle.battle_state == Battle.BattleState.BATTLE_LOST, "Full default battle reaches defeat through legal unit turns")
	check(battle.player_units.is_empty() and battle.current_acting_unit == null and battle.end_turn_button.disabled, "Defeat clears actor and disables input")
	check(occupied_hexes().size() == battle.enemy_units.size(), "Dead dogs leave no stale occupancy")
	await capture("05-defeat")
	await finish_report()

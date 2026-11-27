extends SceneTree

const Screen = preload("res://content_integration/campaign_screen.gd")
const Content = preload("res://content_integration/battle_content.gd")
const Session = preload("res://content_integration/campaign_run.gd")
const Snapshot = preload("res://run/battle_save_snapshot.gd")
const MapSnapshot = preload("res://content_integration/map_checkpoint.gd")
const BASE_MAP := "behemoth_ribcage_rework"
const TIDE_MAP := "tidal_archipelago_rework"
const RELIC_MAP := "sin_stele_maze_rework"

var screen: Screen
var checks: Array[Dictionary] = []
var events: Array[Dictionary] = []
var evidence := {}
var output := ""
var mode := "flow"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): mode = args[0]
	if args.size() > 1: output = args[1]
	var profile := OS.get_environment("DOGDUNGEON_INTEGRATION_TEST_ROOT").replace("\\", "/").simplify_path()
	var user_path := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path()
	if profile.is_empty() or not user_path.to_lower().begins_with(profile.to_lower() + "/"):
		printerr("Isolated Godot test profile was not configured: ", user_path)
		quit(1)
		return
	root.size = Vector2i(1280, 820)
	match mode:
		"flow", "graphics": await _flow()
		"checkpoint-write": await _checkpoint_write()
		"checkpoint-read": await _checkpoint_read()
		"rules": await _rules()
		"catalog": await _catalog(args[2] if args.size() > 2 else "")
		_: check(false, "unknown check mode")
	if is_instance_valid(screen): screen.free()
	await frames()
	var failures := checks.filter(func(row: Dictionary) -> bool: return not row.passed)
	var report := {"mode": mode, "checks": checks, "passed": checks.size() - failures.size(), "failures": failures, "evidence": evidence}
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		if file == null:
			printerr("Cannot write test evidence")
			quit(1)
			return
		file.store_string(JSON.stringify(report, "  ") + "\n")
		file.close()
	print("Content integration ", mode, ": ", report.passed, "/", checks.size(), " passed")
	quit(0 if failures.is_empty() and not checks.is_empty() else 1)


func _open() -> bool:
	screen = load("res://scenes/content_integration_campaign.tscn").instantiate()
	screen.save_directory += "/automated"
	var test_store := Session.Store.new(screen.save_directory)
	if test_store.read_latest().is_empty() and test_store.error.is_empty():
		var kennel := Session.Kennel.defaults(true)
		var failure := Session.Dogs.ensure_initialized(kennel, "STAGE16F_B_CHECKS")
		check(failure.is_empty() and test_store.commit({"version": 1, "kennel": kennel, "run": {}}), "uses the real dog generator with a fixed test profile")
	screen.animation.skip_animations = true
	root.add_child(screen)
	await frames()
	check(screen.loaded, "opens isolated campaign: " + screen.session.error)
	return screen.loaded


func _enter(map_id: String, enemies: Array, seed_value: int) -> Node:
	events.clear()
	screen.route.restore_controls({"map_id": map_id, "enemy_ids": enemies, "seed": seed_value})
	screen.launch_button.pressed.emit()
	var battle := screen.battle
	check(is_instance_valid(battle), "starts actual scene for " + map_id + ": " + screen.session.error)
	if battle != null:
		battle.enemy_turn_delay = 0.001
		battle.combat_event.connect(func(event: Dictionary) -> void: events.append(event))
	return battle


func _flow() -> void:
	if not await _open(): return
	check(screen.route.map_select.item_count == 20, "20 selectable real map IDs")
	check(screen.route.enemy_select.item_count == 49, "49 selectable real enemy IDs")
	check(screen.route.preset_select.item_count == 26, "23 existing encounters plus basic, map default and custom")
	check(Content.random_ids(1601, 8) == Content.random_ids(1601, 8), "fixed seed reproduces random composition")
	await _capture("01-entry.png")
	var battle := _enter(BASE_MAP, ["grunt"], 16016)
	if battle == null: return
	await _capture("02-basic-battle.png")
	if not await _play(battle, 14): return
	await _capture("03-card-reward.png")
	var deck_size: int = screen.session.state.run_deck_state.card_definition_ids.size()
	if not await _reward(true): return
	check(screen.session.state.run_deck_state.card_definition_ids.size() == deck_size + 1, "selected card added to persistent deck")
	var survivors: Dictionary = {}
	for member in screen.session.state.living_members():
		survivors[member.run_member_id] = [member.current_hp, member.current_stress]
	battle = _enter(TIDE_MAP, ["bulwark" if Content.Catalog.TYPES.has("bulwark") else "grunt"], 16021)
	if battle == null or not await stable(battle): return
	check(battle.deck.total_cards == deck_size + 1, "battle two starts with the awarded card")
	for actor: Node in battle.player_units:
		var carried: Array = survivors[str(actor.name)]
		check(actor.hp == carried[0] and actor.stress == carried[1], "HP and stress carry to the next battle")
	var runtime: RefCounted = battle.get_meta("lab_mechanism")
	while is_instance_valid(battle) and battle.round_number < 3:
		if not await stable(battle): break
		battle.end_current_unit_turn()
		await frames()
	if not is_instance_valid(battle) or not await stable(battle): return
	check(battle.round_number >= 3 and runtime.state.round_number == battle.round_number, "tide advances through the actual initiative queue")
	check(runtime.state.events.any(func(event: Dictionary) -> bool: return event.kind == "NETWORK_WARNING"), "tide stages a real mechanism warning")
	check(runtime.state.resolutions > 0, "tide commits a real network change")
	await _capture("04-tidal-battle.png")
	var beacon: Vector2i = battle.grid.blueprint.controls.values()[0]
	var actor: Node = battle.current_acting_unit
	check(fixture(battle, {actor: beacon}), "positions a player on the lighthouse in a controlled fixture")
	screen._update_map_status()
	check(not screen.operate_button.disabled, "lighthouse interaction available in campaign UI")
	if not screen.operate_button.disabled: screen.operate_button.pressed.emit()
	if not await _reward(false): return
	battle = _enter(BASE_MAP, ["brood_mother", "moss_nurse", "chorus_polyp", "web_widow"], 16023)
	if battle == null: return
	for iteration: int in 12:
		if not await stable(battle): break
		if _event_count("ECOLOGY_SUMMON") > 0 and _ability_used("chorus") and _ability_used("root"): break
		battle.end_current_unit_turn()
		await frames()
	if not is_instance_valid(battle):
		check(false, "complex battle terminated before ability verification")
		return
	check(_event_count("ECOLOGY_SUMMON") > 0, "brood mother produces an actual summon")
	check(_ability_used("chorus"), "chorus polyp executes its real support ability")
	check(_ability_used("root"), "web widow executes its real control ability")
	check(battle.enemy_units.any(func(enemy: Node) -> bool: return enemy.intent != null), "complex battle exposes production Intent")
	var abilities := events.filter(func(event: Dictionary) -> bool: return event.kind == "ECOLOGY_ABILITY")
	evidence["complex_events"] = {"abilities": abilities.map(func(event: Dictionary) -> String: return event.action),
		"summons": _event_count("ECOLOGY_SUMMON")}
	await _capture("05-ecology-battle.png")
	for enemy: Node in battle.enemy_units.duplicate(): enemy.take_damage(enemy.hp)
	if not await _reward(false): return
	check(screen.session.state.completed_battles.size() == 3 and screen.session.state.current_room_index == 3, "same Run returns to the route after three real Battle results")
	check(screen.session.state.supply.food == Session.State.Survival.INITIAL_FOOD + 3 * Session.State.Survival.VICTORY_FOOD and screen.session.state.supply.currency == 3 * Session.State.Survival.VICTORY_CURRENCY, "victory supplies granted exactly once per battle")
	check(screen.battle_viewport.get_child_count() == 0, "all prior battle nodes are released")
	evidence["battle_results"] = screen.session.state.completed_battles
	await _capture("06-three-battles-route.png")


func _play(battle: Node, round_limit: int) -> bool:
	for turn: int in 150:
		if not is_instance_valid(battle): break
		if not await stable(battle): break
		if battle.round_number > round_limit: break
		var actor: Node = battle.current_acting_unit
		for decision: int in 5:
			if not is_instance_valid(battle) or not battle._can_player_act() or actor.ap < 1 or battle.enemy_units.is_empty(): break
			battle.handle_hex_click(actor.hex_coordinate)
			var target: Node = battle.enemy_units[0]
			var before: int = actor.ap
			for skill: Resource in actor.get_active_skills():
				if battle.get_valid_skill_targets(skill).has(target.hex_coordinate):
					battle.select_skill(skill)
					if battle.play_selected_skill(target.hex_coordinate): break
			if actor.ap == before:
				battle.cancel_skill_targeting(false)
				battle._refresh_action_ranges()
				if battle.attack_targets.has(target.hex_coordinate): battle.handle_hex_click(target.hex_coordinate)
				else:
					var costs: Dictionary = battle.grid.navigation_costs(target.hex_coordinate)
					var current_cost := int(costs.get(actor.hex_coordinate, 9999))
					var choice: Vector2i = actor.hex_coordinate
					for key: Vector2i in battle.movement_range:
						var distance := int(costs.get(key, 9999))
						if distance < current_cost:
							current_cost = distance
							choice = key
					if choice != actor.hex_coordinate: battle.handle_hex_click(choice)
			if actor.ap == before: break
			await frames()
		if is_instance_valid(battle) and battle._can_player_act(): battle.end_current_unit_turn()
		await frames()
	await frames(4)
	var won := screen.session.state.run_phase == Session.State.RunPhase.CARD_REWARD
	check(won, "legal movement and attacks win the basic battle: " + screen.status_label.text)
	return won


func _reward(choose: bool) -> bool:
	for frame: int in 450:
		if screen.reward_view.visible and screen.session.reward != null: break
		await process_frame
	var shown := screen.reward_view.visible and screen.session.reward != null
	check(shown, "real Battle result opens existing card reward screen: " + screen.status_label.text)
	if not shown: return false
	if choose:
		var offered: Array = screen.session.reward.get_offer().get("ids", [])
		if offered.is_empty(): return false
		screen.reward_view.choice_selected.emit(offered[0])
	else:
		screen.reward_view.skip_button.pressed.emit()
	await frames(3)
	check(screen.session.reward.resolved and not screen.write_failed, "reward choice is saved: " + screen.session.error)
	if not screen.session.reward.resolved or screen.write_failed: return false
	screen.reward_view.next_button.pressed.emit()
	await frames()
	var route := screen.session.state.run_phase == Session.State.RunPhase.ROUTE_SELECTION
	check(route, "next button returns to the integration route")
	return route


func _checkpoint_write() -> void:
	if not await _open(): return
	var battle := _enter(RELIC_MAP, ["brood_mother"], 16077)
	if battle == null or not await stable(battle): return
	var runtime: RefCounted = battle.get_meta("lab_mechanism")
	var actor: Node = battle.current_acting_unit
	var relic: Vector2i = runtime.interaction_states.relic.hex
	check(fixture(battle, {actor: relic}), "controlled placement at the actual relic")
	for index: int in screen.interaction_select.item_count:
		if screen.interaction_select.get_item_metadata(index) == "relic": screen.interaction_select.select(index)
	screen._update_map_status()
	check(not screen.operate_button.disabled, "relic available through integrated UI")
	screen.operate_button.pressed.emit()
	await frames(4)
	check(runtime.objective_progress.get("carrier_id") == actor.get_instance_id(), "real objective stores live relic carrier")
	check(screen._save(), "writes battle and objective at a stable player checkpoint: " + screen.session.error)
	evidence["carrier"] = screen.session.saved_map.get("carrier", "")
	if not screen.session.saved_battle.is_empty(): evidence["current_actor"] = screen.session.saved_battle.current_actor_id


func _checkpoint_read() -> void:
	if not await _open(): return
	var battle := screen.battle
	check(is_instance_valid(battle), "new Godot process reconstructs the saved battle scene")
	if battle == null or not await stable(battle): return
	check(Snapshot.capture(battle) == screen.session.saved_battle, "units, AP, deck order, initiative, AI and terrain snapshots equal after load")
	check(MapSnapshot.capture(battle) == screen.session.saved_map, "native map mechanism and objective equal after load")
	var runtime: RefCounted = battle.get_meta("lab_mechanism")
	var actor: Node = battle.current_acting_unit
	check(runtime.objective_progress.get("carrier_id") == actor.get_instance_id(), "relic carrier rebound to the restored actor")
	var exit: Vector2i = battle.grid.blueprint.objective_data.exit_cells[0]
	check(fixture(battle, {actor: exit}), "restored carrier placed on legal exit in controlled fixture")
	await _reward(false)


func _rules() -> void:
	if not await _open(): return
	var battle := _enter(BASE_MAP, ["grunt"], 16083)
	if battle == null or not await stable(battle): return
	for actor: Node in battle.player_units.duplicate(): actor.take_damage(actor.hp)
	await frames(12)
	check(screen.session.state.run_outcome == "DEFEAT", "actual player deaths settle the defeat result")
	for member in screen.session.state.party_members:
		check(screen.session.kennel.persistent_dogs[member.persistent_dog_id].life_status == "DEAD", "defeat commits permanent death to test kennel")
	check(screen.session.new_session(), "test reserves remain usable after defeat")
	var ready := Session.Dogs.eligible_ids(screen.session.kennel)
	if ready.size() < 2:
		check(false, "independent test kennel has at least two ready dogs")
		return
	var ids := [ready[0], ready[1]]
	check(screen.session.start(16084, ids), "starts new test Run with reserve dogs")
	check(screen.session.dismiss("RUN_DOG_1"), "route dismissal uses existing individual ledger")
	battle = screen.session.begin_battle(BASE_MAP, ["grunt"], 16084)
	if battle == null:
		check(false, "starts next battle with one remaining dog")
		return
	screen._mount(battle, false)
	if not await stable(battle): return
	check(battle.player_units.size() == 1, "dismissed member is absent in next battle")
	for enemy: Node in battle.enemy_units.duplicate(): enemy.take_damage(enemy.hp)
	if not await _reward(false): return
	check(screen.session.finish(), "finishes the test Run with the original kennel lifecycle")
	check(screen.session.kennel.persistent_dogs[ids[0]].life_status == "MISSING", "voluntary departure marks the dog missing")
	check(Session.Dogs.availability(screen.session.kennel.persistent_dogs[ids[1]]) == "恢复中", "survivor cannot deploy in the immediately following Run")
	var reloaded := Session.new(screen.save_directory)
	check(reloaded.open() and reloaded.state.run_outcome == "RETREATED", "terminal Run and kennel reopen together")
	check(not Session.Dogs.eligible_ids(reloaded.kennel).has(ids[1]), "rest restriction survives closing and reopening")
	_store_rules()


func _store_rules() -> void:
	var directory := screen.save_directory + "/store-check"
	var saved := Session.Store.new(directory)
	var stale := Session.Store.new(directory)
	check(stale.read_latest().is_empty() and saved.commit({"version": 1, "mark": "first"}), "writes the first complete save generation")
	check(not stale.commit({"version": 1, "mark": "stale"}), "stale window cannot overwrite the committed generation")
	var latest := saved.directory.path_join("%020d.json" % saved.generation)
	var file := FileAccess.open(latest, FileAccess.WRITE)
	if file == null:
		check(false, "can stage corrupt data in the isolated test folder")
		return
	file.store_string("incomplete")
	file.close()
	var damaged := Session.Store.new(directory)
	check(damaged.read_latest().is_empty() and not damaged.error.is_empty(), "invalid generation is reported on open")
	check(not damaged.commit({"version": 1}) and FileAccess.get_file_as_string(latest) == "incomplete", "invalid generation is preserved")


func _catalog(helper_path: String) -> void:
	if not await _open(): return
	var helper_script := load(helper_path) as Script
	check(helper_script != null, "loads existing controlled objective drivers")
	if helper_script == null: return
	var goals: RefCounted = helper_script.new()
	var ids: Array = Content.Catalog.TYPES.keys()
	ids.sort()
	var scheduled := 0
	var tested := {}
	var rows: Array[Dictionary] = []
	for definition: Resource in Content.maps():
		var id: String = definition.battlefield.battlefield_id
		var group: Array = ids.slice(scheduled, scheduled + 3)
		scheduled += group.size()
		if group.is_empty(): group = ["grunt", "marksman"]
		check(not Content.preset_ids(definition, "map_default").is_empty(), id + " has its existing default encounter")
		var battle := _enter(id, group, 16100 + rows.size())
		if battle == null or not await stable(battle): break
		check(screen._save(), id + " saves an actual stable checkpoint: " + screen.session.error)
		# The existing fixture probes inspect terminal actors before the campaign releases them.
		var terminal: Array[RefCounted] = []
		battle.battle_finished.disconnect(screen._on_battle_finished)
		battle.battle_finished.connect(func(result: RefCounted) -> void: terminal.append(result), CONNECT_ONE_SHOT)
		var runtime: RefCounted = battle.get_meta("lab_mechanism")
		check(battle.player_units.size() == 2 and occupied_consistent(battle), id + " has legal initial deployment")
		for enemy: Node in battle.enemy_units:
			var enemy_id: String = enemy.enemy_data.enemy_id
			if not group.has(enemy_id): continue
			check(enemy.intent != null, id + " evaluates real Intent for " + enemy_id)
			if enemy.intent != null: tested[enemy_id] = true
		var warning: String = "WARNING" if definition is Content.Expansion else "NETWORK_WARNING"
		check(runtime.state.events.any(func(event: Dictionary) -> bool: return event.kind == warning), id + " opens with an actual warning")
		var blocked: Array = runtime.state.warning_cells.duplicate()
		for direction: Vector2i in battle.grid.DIRECTIONS:
			for key: Vector2i in runtime.state.warning_cells:
				if not blocked.has(key + direction): blocked.append(key + direction)
		var placed := fixture(battle, {}, blocked, false)
		if not placed: placed = fixture(battle, {}, runtime.state.warning_cells, false)
		check(placed, id + " isolates hazardous tiles for a controlled phase check")
		round_event(battle, runtime.state.round_number + 1)
		await frames()
		check(runtime.state.resolutions > 0, id + " commits the authored mechanism phase")
		if not is_instance_valid(battle): break
		check(screen._save(), id + " saves the committed map phase: " + screen.session.error)
		var objective_kind := "elimination"
		if definition is Content.Expansion and not definition.objective_data.is_empty():
			objective_kind = definition.objective_data.kind
			await goals.complete_objective(self, battle, definition, false)
		elif not definition is Content.Expansion:
			objective_kind = definition.objective_kind
			await _prototype_goal(battle, definition)
		else:
			for enemy: Node in battle.enemy_units.duplicate(): enemy.take_damage(enemy.hp)
		await frames()
		check(terminal.size() == 1 and terminal[0].result_type == "VICTORY", id + " emits one real victory")
		if terminal.is_empty(): break
		screen._on_battle_finished(terminal[0])
		if not await _reward(false): break
		check(screen.battle_viewport.get_child_count() == 0, id + " releases the battle and returns to the route")
		rows.append({"map_id": id, "enemy_ids": group, "objective": objective_kind, "resolutions": runtime.state.resolutions})
	check(rows.size() == 20, "all 20 maps enter and end a battle through the campaign")
	check(tested.size() == 49, "all 49 real enemy configurations are deployed with production Intent")
	for preset: Dictionary in Content.Threat.encounters():
		var expected: Array[String] = []
		for row: Dictionary in preset.composition:
			for index: int in int(row.count): expected.append(row.enemy_id)
		check(Content.preset_ids(Content.maps()[0], preset.id) == expected, preset.id + " uses its existing encounter composition")
	evidence["maps"] = rows
	evidence["enemy_ids"] = tested.keys()


func _prototype_goal(battle: Node, definition: Resource) -> void:
	if not await stable(battle): return
	var runtime: RefCounted = battle.get_meta("lab_mechanism")
	var actor: Node = battle.current_acting_unit
	var positions: Dictionary = {actor: definition.controls.values()[0]}
	if definition.objective_kind == "clock":
		var partner: Node = battle.player_units.filter(func(unit: Node) -> bool: return unit != actor)[0]
		positions[partner] = definition.goal_cells[0]
	check(fixture(battle, positions, definition.controls.values()), definition.objective_kind + " can reach the actual control fixture")
	check(runtime.operate(actor), definition.objective_kind + " invokes the actual control with AP")
	if definition.objective_kind != "tidal":
		while not runtime.completed and runtime.state.round_number < runtime.captured_round + 5 and is_instance_valid(battle):
			round_event(battle, runtime.state.round_number + 1)
			await frames()


func occupied_consistent(battle: Node) -> bool:
	var seen: Array[Vector2i] = []
	for actor: Node in battle.player_units + battle.enemy_units:
		var key: Vector2i = actor.hex_coordinate
		if seen.has(key) or not battle.grid.cells.has(key) or not battle.grid.cells[key].walkable or not battle.grid.is_occupied(key): return false
		seen.append(key)
	return true


func check(passed: bool, label: String) -> void:
	checks.append({"passed": passed, "check": label})
	if not passed: printerr("FAIL: ", label)


func frames(count: int = 2) -> void:
	for frame: int in count: await process_frame


func stable(battle: Node, limit: int = 650) -> bool:
	for frame: int in limit:
		if not is_instance_valid(battle) or battle.battle_state in [battle.BattleState.BATTLE_WON, battle.BattleState.BATTLE_LOST]: return false
		if Snapshot.safe_error(battle).is_empty(): return true
		await process_frame
	if is_instance_valid(battle): check(false, "reaches stable player turn: " + Snapshot.safe_error(battle))
	return false


func fixture(battle: Node, assigned: Dictionary, reserved: Array = [], avoid_controls: bool = true) -> bool:
	var actors: Array = battle.player_units + battle.enemy_units
	var used: Array = assigned.values() + reserved
	var definition: Resource = battle.grid.blueprint
	for actor: Node in actors:
		if assigned.has(actor): continue
		for key: Vector2i in safe_cells(battle):
			if used.has(key): continue
			if avoid_controls and definition is Content.Expansion and definition.mechanic_kind != "mirror" and near_interaction(battle.grid, definition, key): continue
			assigned[actor] = key
			used.append(key)
			break
	if assigned.size() != actors.size(): return false
	for actor: Node in actors: battle.grid.set_occupied(actor.hex_coordinate, false)
	for actor: Node in actors: _place(battle, actor, assigned[actor])
	battle._resolve_battlefield_change()
	return true


func relocate(battle: Node, actor: Node, key: Vector2i) -> void:
	battle.grid.set_occupied(actor.hex_coordinate, false)
	_place(battle, actor, key)
	battle._resolve_battlefield_change()


func _place(battle: Node, actor: Node, key: Vector2i) -> void:
	actor.hex_coordinate = key
	actor.position = battle.grid.hex_to_pixel(key)
	actor.z_index = battle.grid.layer_of(key) * 10 + 5
	battle.grid.set_occupied(key, true)


func round_event(battle: Node, number: int) -> void:
	battle.round_number = number
	var order: Array[Dictionary] = []
	for entry in battle.initiative_queue: order.append(battle._unit_data(entry.unit))
	battle._emit_combat_event("ROUND_START", {"order": order, "fixture": "controlled_round"})


func safe_cells(battle: Node) -> Array:
	return battle.grid.cells.keys().filter(func(key: Vector2i) -> bool:
		return battle.grid.cells[key].walkable and not battle.grid.is_hazard(key) and battle.grid.get_object_at(key) == null)


func near_interaction(grid: Node, definition: Resource, key: Vector2i, radius: int = 2) -> bool:
	return definition.interactions.any(func(row: Dictionary) -> bool:
		return grid.layer_of(key) == grid.layer_of(row.hex) and grid.hex_distance(key, row.hex) <= radius)


func _event_count(kind: String) -> int:
	return events.filter(func(event: Dictionary) -> bool: return event.kind == kind).size()


func _ability_used(action: String) -> bool:
	return events.any(func(event: Dictionary) -> bool: return event.kind == "ECOLOGY_ABILITY" and event.action == action and event.outcome != "blocked")


func _capture(name: String) -> void:
	if mode != "graphics": return
	await frames(6)
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.get_base_dir().path_join(name)) == OK, "graphic evidence " + name)

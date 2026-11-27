extends "res://tests/content_integration_checks.gd"

const Adventure = preload("res://content_integration/adventure_controller.gd")
const AdventureScene = preload("res://scenes/content_integration_adventure.tscn")
const CampaignFixture = preload("res://tests/stage14a_campaign_fixture.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const State = preload("res://run/run_state.gd")
const RunValidator = preload("res://run/run_save_validator.gd")
const Codec = preload("res://run/run_save_value_codec.gd")
const DogService = preload("res://meta/persistent_dog_service.gd")
const SavedRun = preload("res://run/campaign_save_snapshot.gd")
const Events = preload("res://run/run_event_model.gd")
const Injuries = preload("res://run/run_injury_state.gd")
const MetaStore = preload("res://meta/meta_store.gd")
const SEED := 16031
const EXPECTED := "user://content_integration_v1/adventure/test_expected.json"

var adventure: Adventure
var goals: RefCounted
var formal_combat := CampaignFixture.new()
var observations14: Dictionary = {}


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): mode = args[0]
	if args.size() > 1: output = args[1]
	var isolated := OS.get_environment("DOGDUNGEON_INTEGRATION_TEST_ROOT").replace("\\", "/").simplify_path()
	var actual := ProjectSettings.globalize_path("user://").replace("\\", "/")
	if isolated.is_empty() or not actual.to_lower().begins_with(isolated.to_lower() + "/"):
		printerr("The adventure test requires an isolated Godot data folder.")
		quit(1)
		return
	root.size = Vector2i(1280, 820)
	if args.size() > 2: goals = load(args[2]).new()
	await _open_adventure()
	match mode:
		"entry": await _entry()
		"flow", "graphics": await _full_adventure(false)
		"hidden": await _full_adventure(true)
		"write-battle": await _write_battle()
		"write-shop": await _write_shop()
		"read-shop": await _read_shop()
		"lifecycle": await _lifecycle()
		"camp": await _camp()
		"services": await _services()
		"events": await _events()
		_: check(false, "known test case")
	if mode in ["flow", "graphics", "hidden", "write-battle", "write-shop", "read-shop", "camp", "services"]:
		check(evidence.has("run"), "the scenario reaches its required completion point")
	if is_instance_valid(adventure):
		adventure.shutdown()
		adventure.free()
	await frames()
	var failures := checks.filter(func(row: Dictionary) -> bool: return not row.passed)
	var row := {"mode": mode, "passed": checks.size() - failures.size(), "checks": checks, "failures": failures, "evidence": evidence}
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(row, "  ") + "\n")
		file.close()
	print("Content adventure ", mode, ": ", row.passed, "/", checks.size(), " passed")
	quit(0 if failures.is_empty() and not checks.is_empty() and file != null else 1)


func _open_adventure() -> void:
	var save_path := Adventure.DIRECTORY + "/kennel-meta.json"
	if not FileAccess.file_exists(save_path):
		var initial := MetaStore.State.defaults(true)
		var error := DogService.ensure_initialized(initial.kennel_data, "STAGE16F_C_TEST_PROFILE")
		var store := MetaStore.new(save_path, true)
		check(error.is_empty() and store.save_data(initial), "test profile uses stock generation with a fixed namespace")
	adventure = AdventureScene.instantiate() as Adventure
	adventure.animation_settings.skip_animations = true
	adventure.sample_kind = "CONTROLLED_CAMPAIGN_FIXTURE"
	root.add_child(adventure)
	await frames(4)
	check(adventure.uses_individual_system(), "the real persistent dog rules are enabled")
	check(adventure.run_store.directory.begins_with(ProjectSettings.globalize_path("user://content_integration_v1/adventure")), "the adventure journal is isolated")


func _start() -> bool:
	var loadout: Dictionary = adventure.builds.get_preset(adventure.builds.selected_id())
	if loadout.is_empty():
		check(false, "a legal Build exists")
		return false
	loadout.starting_skill_loadouts = [["heavy_blow", "arcane_bolt", ""], ["mend", "calm_rally", ""]]
	check(not adventure.builds.save_preset(loadout).is_empty(), "selects existing attack/support skills in the test kennel")
	adventure._refresh_build_setup()
	var started := adventure.start_run(SEED, adventure.setup_ui.get_members())
	check(started, "two persistent dogs start a real adventure: " + adventure.validation_error + " " + adventure.setup_ui.error_label.text)
	if not started: return false
	check(adventure.run_state.campaign.integration_adventure and adventure.run_state.living_members().size() == 2, "campaign uses its independent profile and two dogs")
	await frames()
	return true


func _entry() -> void:
	if not await _start(): return
	var state := adventure.run_state
	var separate := State.Campaign.new(SEED, true)
	var repeated := separate.generate_chapter(1).graph
	check(repeated.layers == state.route_graph.layers, "seed reproduces route layers")
	for id: String in repeated.nodes:
		var expected := repeated.get_node(id).preview_data
		var actual := state.route_graph.get_node(id).preview_data
		check(expected.get("reworked_selection") == actual.get("reworked_selection") and expected.get("adventure_event_id") == actual.get("adventure_event_id"), "seed pins room content " + id)
	check(state.route_graph.get_available_node_ids().size() == 3, "opening offers more than one genuine branch")
	check(not state.can_select_route_node(state.route_graph.layers[5][0]), "cannot jump directly to Boss")
	check(adventure.save_checkpoint(), "initial route checkpoint is accepted: " + adventure.save_error)
	if not await _visit(0, 0): return
	if not await stable(adventure.battle): return
	check(adventure.battle.encounter_predeployed and adventure.battle.grid.blueprint.battlefield.battlefield_id == BASE_MAP, "the real route node mounts a reworked battlefield")
	check(adventure.map_controls.visible, "battle shows native mechanism and goal status")
	check(adventure.save_checkpoint(), "actual route battle saves its mechanism: " + adventure.save_error)
	check(RunValidator.validate(adventure._capture_checkpoint()).contains("未知字段"), "a formal store refuses the isolated battle record")


func _visit(layer: int, lane: int) -> bool:
	var state := adventure.run_state
	var node_id: String = state.route_graph.layers[layer][lane]
	var selected := adventure.select_route_node(node_id)
	check(selected, "selects connected room " + node_id + ": " + adventure.save_error + adventure.validation_error)
	if not selected: return false
	if adventure.ration_model.pending():
		var count := adventure.ration_model.max_fed()
		for id: String in state.active_party_member_ids.slice(0, count): adventure.select_ration_member(id)
		check(adventure.confirm_rations(), "confirms the required ration decision")
	if is_instance_valid(adventure.battle): adventure.battle.enemy_turn_delay = 0.001
	await frames(4)
	var mounted := state.current_node_id == node_id
	check(mounted, "room remains active " + node_id + ": " + adventure.validation_error)
	return mounted


func _full_adventure(secret: bool) -> void:
	if not await _start(): return
	var lanes: Array = [[0, 0, 0, 1, 1, 0], [1, 1, 0, 3, 2, 0], [2, 2, 0, 0, 0, 0]]
	if secret: lanes = [[2, 2, 0, 1, 1, 0], [2, 2, 0, 3, 2, 0], [0, 0, 0, 1, 1, 0], [0, 1, 1, 0]]
	var state := adventure.run_state
	for chapter_index: int in lanes.size():
		var chapter := chapter_index + 1
		check(state.campaign.current_chapter == chapter, "enters chapter %d exactly once" % chapter)
		await _capture("chapter-%d-route.png" % chapter)
		for layer: int in lanes[chapter_index].size():
			if not await _visit(layer, lanes[chapter_index][layer]): return
			var node := state.route_graph.get_node(state.current_node_id)
			if is_instance_valid(adventure.battle):
				if node.node_type == RouteNode.NodeType.BOSS_BATTLE: await _capture("chapter-%d-boss.png" % chapter)
				elif chapter == 1 and layer == 0: await _capture("opening-battle.png")
				if not await _win(not secret and chapter == 1 and layer == 0): return
			else:
				await _capture("chapter-%d-room-%d.png" % [chapter, layer + 1])
				if not await _utility(node, secret): return
			if state.run_outcome != "IN_PROGRESS": break
		check(state.campaign.completed_chapters.has(chapter), "the real chapter Boss completes chapter %d" % chapter)
		if not state.campaign.completed_chapters.has(chapter): return
		if chapter < State.ChapterConfig.STANDARD_CHAPTERS:
			var deck := state.run_deck_state.export_data()
			var living := state.active_party_member_ids
			var supply := state.supply.export_data()
			check(adventure.continue_chapter() and not adventure.continue_chapter(), "chapter transition is idempotent")
			check(state.run_deck_state.export_data() == deck and state.active_party_member_ids == living and state.supply.export_data() == supply,
				"chapter transition preserves roster, deck and economy")
		elif chapter == 3 and secret:
			check(state.campaign.clues.size() >= 3 and state.run_phase == State.CampaignPhase.SECRET_CHOICE, "a genuine clue chain opens the optional ending choice")
			check(adventure.save_checkpoint(), "the hidden choice is saved before entering")
			check(adventure.enter_secret_chapter(), "opens the hidden fourth chapter")
		elif chapter == 3 and state.run_phase == State.CampaignPhase.SECRET_CHOICE:
			check(adventure.finish_campaign(), "standard ending remains selectable")
	check(state.run_outcome == "VICTORY" and state.campaign.final_ending == ("SECRET_VICTORY" if secret else "STANDARD_VICTORY"), "the full campaign reaches its real ending")
	check(adventure.result_ui.visible and adventure.run_store.inspect_status().get("status") == "CLOSED", "the summary archives the finished adventure")
	for survivor in state.living_members():
		var dog: Dictionary = adventure.ownership.state_data().persistent_dogs[survivor.persistent_dog_id]
		check(dog.rest_adventures_remaining > 0 and not DogService.deployment_error(dog).is_empty(), "surviving participants must sit out the next adventure")
	if not secret:
		check(state.party_members.size() >= 4, "the chapter route recruits independent dogs")
		check(not state.shop_purchase_history.is_empty() and not state.event_history.is_empty() and not state.rest_history.is_empty(), "the complete Run includes economic, event and camp receipts")
	evidence["run"] = _summary()
	await _capture("final-ending.png")


func _utility(node: RefCounted, clues: bool) -> bool:
	var state := adventure.run_state
	match node.node_type:
		RouteNode.NodeType.REST:
			var food := state.supply.food
			var choices := state.living_members()
			choices.sort_custom(func(a,b): return a.current_stress > b.current_stress)
			if clues and food >= 8 and not choices.is_empty() and choices[0].current_stress > 0:
				var before: int = choices[0].current_stress
				check(adventure.select_rest_member(choices[0].run_member_id) and adventure.choose_rest_option("STRESS_SINGLE"), "camp relieves pressure after a clue")
				check(choices[0].current_stress < before and not adventure.choose_rest_option("FORAGE"), "stress relief uses the only camp action")
			else:
				check(adventure.choose_rest_option("FORAGE"), "the camp chooses food over another service")
				check(state.supply.food > food and not adventure.choose_rest_option("FORAGE"), "the camp commits exactly one action")
		RouteNode.NodeType.EVENT:
			var plan: Dictionary = adventure.event_model.get_offer()
			check(plan.id == node.preview_data.adventure_event_id, "the runtime uses the pinned event")
			var options: Array = plan.choices.filter(func(row: Dictionary) -> bool:
				return adventure.event_model.choice_available(row) and (row.food_result > 0 or row.currency_result > 0))
			var chapter: int = state.campaign.current_chapter
			var current_clue: bool = state.campaign.clues.values().any(func(clue: Dictionary) -> bool: return clue.chapter_index == chapter)
			if clues and chapter <= 3 and not current_clue:
				var before: int = state.campaign.clues.size()
				check(adventure.choose_event("CAMPAIGN_CLUE") and state.campaign.clues.size() == before + 1, "an event commits a real hidden clue")
				check(not adventure.choose_event("CAMPAIGN_CLUE"), "a clue result cannot be applied twice")
			elif not options.is_empty():
				check(adventure.choose_event(options[0].id), "a visible event option changes Run resources")
			else:
				check(adventure.skip_event(), "the chosen event can be left in its current party state")
		RouteNode.NodeType.CARD_REWARD:
			var offers: Array = adventure.card_reward_model.get_offer().get("ids", [])
			var accepted := adventure.skip_card_reward() if offers.is_empty() else adventure.choose_reward_card(offers[0])
			check(accepted, "card reward uses the existing shared deck model")
		RouteNode.NodeType.RECRUIT:
			if not _recruit(): return false
		RouteNode.NodeType.SHOP:
			if not await _purchase("FOOD_PACK"): return false
			if state.supply.currency >= 4 and not adventure.shop_model.quote("CARD_TRAINING").is_empty():
				var deck_before := state.run_deck_state.card_definition_ids.size()
				if not await _purchase("CARD_TRAINING"): return false
				check(state.run_deck_state.card_definition_ids.size() == deck_before + 1, "paid training adds one real card")
			if not clues and state.living_members().size() == 4 and state.supply.currency >= 5:
				check(adventure.choose_shop_product("HIRE_COMPANION"), "a full party can inspect a shop recruit")
				if state.run_phase == State.RunPhase.RECRUITMENT:
					if not _recruit(): return false
					check(adventure.finish_utility_node() and state.run_phase == State.RunPhase.REST_NODE, "after replacement the shop session resumes")
		_: check(false, "a distinct utility model serves node " + node.node_id); return false
	var done := adventure.finish_utility_node()
	check(done, "finishes utility node " + node.node_id + ": " + adventure.save_error)
	return done


func _recruit() -> bool:
	var state := adventure.run_state
	var count := state.living_members().size()
	var offer := adventure.recruitment_model.get_offer()
	if offer.get("candidates", []).is_empty():
		check(false, "recruitment has a generated persistent candidate")
		return false
	var candidate: Dictionary = offer.candidates[0]
	var dog: Dictionary = candidate.persistent_dog
	check(not dog.persistent_dog_id.is_empty() and dog.reveal_mask != 3 and not candidate.trait_id.is_empty(), "candidate has persistent identity, hidden attributes and a trait")
	check(adventure.select_recruit_candidate(candidate.candidate_id), "selects the generated candidate")
	var removed := ""
	if count == State.MAX_LIVING_MEMBERS:
		check(not adventure.confirm_recruitment(), "cannot add a fifth dog")
		var member := state.living_members()[-1]
		removed = member.persistent_dog_id
		check(adventure.select_dismissed_member(member.run_member_id), "selects a replacement when full")
	var accepted := adventure.confirm_recruitment()
	check(accepted, "accepts the fixed candidate and journals the kennel: " + adventure.save_error)
	if not accepted: return false
	var kennel: Dictionary = adventure.ownership.state_data().persistent_dogs
	check(kennel.has(dog.persistent_dog_id) and state.living_members().size() == mini(count + 1, State.MAX_LIVING_MEMBERS), "the recruit joins the Run and actual kennel")
	if not removed.is_empty(): check(kennel[removed].life_status == "MISSING", "replacement makes the departing dog missing")
	return true


func _purchase(product: String) -> bool:
	var balance := adventure.run_state.supply.currency
	var quote := adventure.shop_model.quote(product)
	check(not quote.is_empty(), "shop can quote " + product)
	if quote.is_empty(): return false
	check(adventure.choose_shop_product(product), "selects " + product)
	await frames()
	var bought := adventure.confirm_shop_purchase()
	check(bought, "confirms an actual paid option")
	if not bought: return false
	check(adventure.run_state.supply.currency == balance - quote.price and not adventure.confirm_shop_purchase(), "purchase deducts the displayed price once")
	await frames()
	return true


func _win(natural: bool = false) -> bool:
	var engine := adventure.battle
	if not is_instance_valid(engine): return false
	if engine.boss_runtime != null:
		if mode == "hidden" and adventure.run_state.campaign.current_chapter >= 3 and engine.boss_runtime.config.kind == "BOSS":
			return await _controlled_final_boss(engine)
		await formal_combat.battle(self, adventure)
		return adventure.validation_error.is_empty() and adventure.run_state.run_outcome in ["IN_PROGRESS", "VICTORY"]
	if not await stable(engine):
		check(false, "battle can reach player input: " + adventure.run_state.run_outcome + " " + adventure.validation_error)
		return false
	if natural:
		await _legal_intro(engine)
	else:
		await _finish_reworked(engine)
	await wait13b(func() -> bool: return not is_instance_valid(adventure.battle), "actual battle releases after result")
	check(adventure.validation_error.is_empty() and adventure.last_battle_result.get("result_type") == "VICTORY", "victory is accepted by campaign settlement: " + adventure.validation_error)
	if adventure.run_state.run_phase == State.RunPhase.RECRUITMENT:
		await _capture("rescue-recruit.png")
		return _recruit() and adventure.finish_utility_node()
	if adventure.run_state.run_phase != State.RunPhase.SKILL_REWARD:
		check(false, "ordinary victory opens its skill reward")
		return false
	var advanced := adventure.skip_reward() and adventure.advance_room()
	check(advanced, "the real skill award resolves before the next room")
	return advanced


func _controlled_final_boss(engine: Node) -> bool:
	if not await stable(engine):
		check(false, "hidden route still has a player able to act at the Boss")
		return false
	var boss: RefCounted = engine.boss_runtime
	var actor: Node = boss.carrier()
	actor.take_damage(actor.hp - 1)
	boss.refresh_phase()
	check(boss.phase.current_phase == 2 and actor.is_alive(), "the existing Boss enters phase two at its configured HP threshold")
	for enemy: Node in engine.enemy_units.duplicate(): enemy.take_damage(enemy.hp)
	await wait13b(func() -> bool: return not is_instance_valid(adventure.battle), "controlled Boss victory releases the actual battle")
	var won: bool = adventure.last_battle_result.get("result_type") == "VICTORY" and adventure.validation_error.is_empty()
	check(won, "the real Boss result is accepted by chapter progression")
	return won


func _finish_reworked(engine: Node) -> void:
	var definition: Resource = engine.grid.blueprint if engine.encounter_predeployed else null
	if definition == null or (definition is Content.Expansion and definition.objective_data.is_empty()):
		for enemy: Node in engine.enemy_units.duplicate(): enemy.take_damage(enemy.hp)
		return
	var result: Array[RefCounted] = []
	var callback := adventure._on_battle_finished.bind(engine, adventure.generation)
	engine.battle_finished.disconnect(callback)
	engine.battle_finished.connect(func(value: RefCounted) -> void: result.append(value), CONNECT_ONE_SHOT)
	if definition is Content.Expansion and goals != null:
		await goals.complete_objective(self, engine, definition, false)
	else:
		await _prototype_goal(engine, definition)
	check(result.size() == 1, "native reworked objective emits one result")
	if not result.is_empty(): adventure._on_battle_finished(result[0], engine, adventure.generation)


func _legal_intro(engine: Node) -> void:
	for turn: int in 40:
		if not is_instance_valid(engine) or not await stable(engine): break
		var actor: Node = engine.current_acting_unit
		for decision: int in 5:
			if not engine._can_player_act() or actor.ap <= 0 or engine.enemy_units.is_empty(): break
			engine.handle_hex_click(actor.hex_coordinate)
			var target: Node = engine.enemy_units[0]
			var ap: int = actor.ap
			if engine.attack_targets.has(target.hex_coordinate):
				engine.handle_hex_click(target.hex_coordinate)
			else:
				var costs: Dictionary = engine.grid.navigation_costs(target.hex_coordinate)
				var position: Vector2i = actor.hex_coordinate
				var best := int(costs.get(position, 9999))
				for hex: Vector2i in engine.movement_range:
					var distance := int(costs.get(hex, 9999))
					if distance < best: best = distance; position = hex
				if position != actor.hex_coordinate: engine.handle_hex_click(position)
			if actor.ap == ap: break
			await frames()
			if not is_instance_valid(engine): return
		if engine._can_player_act(): engine.end_current_unit_turn()
		await frames()


func _write_battle() -> void:
	if not await _start() or not await _visit(0, 0): return
	if not await stable(adventure.battle): return
	check(adventure.battle.round_number >= 1 and adventure.map_controls.visible, "uses the current reworked Battle")
	_write_expected()


func _write_shop() -> void:
	if not _restore_expected(): return
	check(is_instance_valid(adventure.battle) and adventure.map_controls.visible, "new process mounts the same map and objective")
	if not await _win(true): return
	if not await _visit(1, 0) or not adventure.choose_rest_option("FORAGE") or not adventure.finish_utility_node(): return
	if not await _visit(2, 0) or not await _win(): return
	if not await _visit(3, 0): return
	if not await _purchase("FOOD_PACK") or not await _purchase("CARD_TRAINING"): return
	check(adventure.finish_utility_node(), "leaves the actual shop and returns to the route")
	_write_expected()


func _read_shop() -> void:
	if not _restore_expected(): return
	var state := adventure.run_state
	check(state.shop_purchase_history.size() == 2 and state.shop_visit_history.size() == 1, "shop receipts retain exactly two purchases and one closed visit")
	check(not state.can_select_route_node(state.shop_visit_history[0].node_id) and not adventure.confirm_shop_purchase(), "the closed shop cannot be revisited or charged again")
	check(state.run_deck_state.cards_acquired.has(state.shop_purchase_history[1].card_id), "the purchased card survived process restart")
	evidence["run"] = _summary()


func _write_expected() -> void:
	var committed := adventure.save_checkpoint()
	check(committed, "legal stable checkpoint is written: " + adventure.save_error)
	if not committed: return
	var file := FileAccess.open(EXPECTED, FileAccess.WRITE)
	if file == null:
		check(false, "writes fixture expectation")
		return
	file.store_string(JSON.stringify(Codec.new().encode(adventure._capture_checkpoint())))
	file.close()
	evidence["run"] = _summary()


func _restore_expected() -> bool:
	var expected: Variant = Codec.new().decode(JSON.parse_string(FileAccess.get_file_as_string(EXPECTED)))
	var restored := adventure.continue_saved_run()
	check(restored, "different process resumes the saved adventure: " + adventure.save_status.text)
	if not restored: return false
	var same: bool = adventure._capture_checkpoint() == expected
	check(same, "routes, models, dog identity, resources, inventory and active battle restore exactly")
	return same


func _lifecycle() -> void:
	if not await _start() or not await _visit(0, 0): return
	if not await stable(adventure.battle): return
	var members := adventure.run_state.living_members()
	var dead_id: String = members[0].persistent_dog_id
	var lost_id: String = members[1].persistent_dog_id
	adventure.battle.player_units[0].take_damage(adventure.battle.player_units[0].hp)
	await frames(6)
	if not await stable(adventure.battle): return
	check(adventure.save_checkpoint(), "a player's death is journaled at a valid battle checkpoint")
	check(adventure.ownership.state_data().persistent_dogs[dead_id].life_status == "DEAD", "the permanent kennel records the death before the Run ends")
	adventure.shutdown()
	adventure.free()
	await _open_adventure()
	check(adventure.continue_saved_run(), "reopens an active Run after a recorded death")
	check(adventure.battle.player_units.size() == 1 and adventure.ownership.state_data().persistent_dogs[dead_id].life_status == "DEAD", "the restored battle cannot revive the dog")
	adventure.battle.player_units[0].take_damage(adventure.battle.player_units[0].hp)
	await wait13b(func() -> bool: return adventure.result_ui.visible, "losing all dogs reaches the real defeat summary")
	check(adventure.run_state.run_outcome == "DEFEAT" and adventure.ownership.state_data().persistent_dogs[lost_id].life_status == "DEAD", "defeat archives the second permanent death")
	await _capture("defeat.png")


func _camp() -> void:
	if not await _start() or not await _visit(0, 0) or not await _win(true) or not await _visit(1, 0): return
	var member := adventure.run_state.living_members()[0]
	var absent := member.persistent_dog_id
	check(adventure.select_rest_member(member.run_member_id) and adventure.choose_rest_option("DISMISS_MEMBER"), "camp stages a deliberate departure")
	check(member.is_active, "opening the confirmation does not dismiss")
	adventure._dismiss_dialog.get_ok_button().pressed.emit()
	await frames(6)
	var kennel: Dictionary = adventure.ownership.state_data().persistent_dogs
	check(kennel[absent].life_status == "MISSING" and adventure.run_state.living_members().size() == 1, "confirming camp departure commits permanent missing state")
	var receipt: String = kennel[absent].missing_record.receipt_id
	check(adventure.finish_utility_node() and adventure.save_checkpoint(), "camp and route history commit the same departure")
	adventure.shutdown()
	adventure.free()
	await _open_adventure()
	check(adventure.continue_saved_run(), "camp departure can be reopened")
	kennel = adventure.ownership.state_data().persistent_dogs
	check(kennel[absent].missing_record.receipt_id == receipt and adventure.run_state.living_members().size() == 1, "missing receipt survives restoring the route")
	if not await _visit(2, 0) or not await stable(adventure.battle): return
	check(adventure.save_checkpoint(), "the next battle can checkpoint the same missing receipt")
	check(adventure.ownership.state_data().persistent_dogs[absent].missing_record.receipt_id == receipt, "travel does not replace a prior missing receipt")
	evidence["run"] = _summary()


func _services() -> void:
	if not await _start() or not await _visit(0, 0) or not await stable(adventure.battle): return
	var member := adventure.run_state.living_members()[0]
	var wounded: Node = adventure.battle.player_units[0]
	wounded.take_damage(wounded.hp - 1)
	if not await _win(): return
	check(not Injuries.active(member).is_empty(), "a low-HP survivor acquires the existing battle injury")
	if not await _visit(1, 0): return
	var treated := adventure.select_rest_member(member.run_member_id) and adventure.choose_rest_option("INJURY_CARE")
	check(treated and Injuries.active(member).is_empty(), "camp actually treats the leg injury")
	check(not adventure.choose_rest_option("TRAIN_CARD"), "the treated camp room cannot grant a second service")
	if not adventure.finish_utility_node() or not await _visit(2, 0) or not await _win(): return
	if not await _visit(3, 3) or not await _win() or not await _visit(4, 2): return
	var before := adventure.run_state.run_deck_state.card_definition_ids.size()
	var food := adventure.run_state.supply.food
	check(adventure.choose_rest_option("TRAIN_CARD"), "another camp offers paid card training")
	check(adventure.run_state.run_deck_state.card_definition_ids.size() == before + 1 and adventure.run_state.supply.food == food - 3, "camp training spends food and adds a shared card")
	check(adventure.finish_utility_node() and adventure.save_checkpoint(), "treatment and card training are saved")
	evidence["run"] = _summary()


func _events() -> void:
	if not await _start(): return
	var events := Adventure.AdventureRoutes.Events
	var unique: Dictionary = {}
	var base := SavedRun.capture_run(adventure.run_state)
	for chapter: int in range(1, 4):
		for id: String in events.BY_CHAPTER[chapter]:
			var row: Dictionary = events.for_id(id)
			check(not unique.has(id) and row.choices.size() >= 2, "one distinct playable event with two base choices: " + id)
			var alternatives: Array = []
			for option: Dictionary in row.choices:
				var trial := SavedRun.restore_run_unchecked(base)
				var chapter_state := trial.campaign.generate_chapter(chapter)
				trial.campaign.current_chapter = chapter
				trial.route_graph = chapter_state.graph
				var event_node := trial.route_graph.get_node(trial.route_graph.layers[1][2])
				event_node.preview_data["adventure_event_id"] = id
				trial.route_graph.current_node_id = event_node.node_id
				trial.run_phase = State.RunPhase.REST_NODE
				trial.survival_rules_version = 3
				trial.supply.currency = 8
				trial.supply.food = 9
				var member := trial.living_members()[0]
				member.current_hp = 1
				member.current_stress = 3
				var traits: Variant = trial.trait_pool_snapshot()
				if traits != null and not traits.is_empty(): member.trait_id = traits[0]
				Injuries.settle(member, "EVENT_TEST_BATTLE", chapter)
				var event := Events.new(trial)
				if not event.begin_node() or not event.select_member(member.run_member_id):
					check(false, "event fixture prepares the real model for " + id)
					continue
				if not event.choose(option.id): continue
				check(not event.choose(option.id), "resolved option cannot repeat: " + id + "/" + option.id)
				alternatives.append({"choice": option.id, "food": trial.supply.food, "currency": trial.supply.currency,
					"hp": member.current_hp, "stress": member.current_stress, "deck": trial.run_deck_state.card_definition_ids.size(),
					"injuries": member.injuries.size()})
			check(alternatives.size() >= 2, "multiple choices execute through the real event model: " + id)
			unique[id] = alternatives
	check(unique.size() >= 8, "the standard three chapters have at least eight data-driven events")
	evidence["official_event_ids"] = unique


func _summary() -> Dictionary:
	var state := adventure.run_state
	return {"seed": state.run_seed, "ending": state.campaign.final_ending, "chapters": state.campaign.export_data().chapters,
		"battles": state.completed_battles, "resources": state.supply.export_data(), "events": state.event_history,
		"recruits": state.recruitment_history, "camp": state.rest_history, "shop": state.shop_purchase_history,
		"deaths": state.death_history, "fled": state.flee_history, "party": state.party_member_history}


func frames13b() -> void:
	await frames(2)


func wait13b(condition: Callable, label: String) -> void:
	for frame: int in 1600:
		if condition.call(): return
		await process_frame
	check(false, label + " timed out")

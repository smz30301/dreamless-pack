extends "res://tests/stage14b_dynamic_recruitment_checks.gd"

const Probe16 = preload("res://tests/stage16a_probe_support.gd")
const Individuals16 = preload("res://tests/normal_individual_run_checks.gd")
const Record16 = preload("res://meta/persistent_dog_record.gd")
const Member16 = preload("res://run/run_party_member_state.gd")
const Initial16 = preload("res://meta/build_preset_data.gd")
var part16: String = "battle"
var samples16: int = 10
var skip16: bool = false
var dimensions16: Vector2i = Vector2i(1152, 648)
var observations16: Array[Dictionary] = []
var sampler16: Probe16.FrameSampler
var battle16: Node
var completed16: int = 0
var continuous16: Array[Dictionary] = []
var measured_sources16: Dictionary = {}
var serial16: int = 0

var _initial_meta_info16: Dictionary = {}


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="): report_path = argument.trim_prefix("--report=")
		elif argument.begins_with("--report-dir="): report_path = argument.trim_prefix("--report-dir=").path_join("checks.json")
		elif argument.begins_with("--part="): part16 = argument.trim_prefix("--part=")
		elif argument.begins_with("--samples="): samples16 = int(argument.trim_prefix("--samples="))
		elif argument.begins_with("--animation="): skip16 = argument.trim_prefix("--animation=") == "skip"
		elif argument.begins_with("--resolution="):
			var values: PackedStringArray = argument.trim_prefix("--resolution=").split("x")
			if values.size() == 2: dimensions16 = Vector2i(int(values[0]), int(values[1]))
	_run.call_deferred()


func _fresh() -> Node:
	var initial_source16: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--initial-meta="): initial_source16 = argument.trim_prefix("--initial-meta=").replace("\\", "/").simplify_path()
	var initial_data16: Dictionary = {}
	if not initial_source16.is_empty():
		var source_valid16: bool = initial_source16.is_absolute_path() and initial_source16.contains("/reports/stage16a/fixtures/") and FileAccess.file_exists(initial_source16)
		check(source_valid16, "Matched initial Meta is an explicit immutable Stage16A report fixture")
		if not source_valid16: quit(1); return null
		var hash16: String = FileAccess.get_sha256(initial_source16)
		if _initial_meta_info16.is_empty(): _initial_meta_info16 = {"source": initial_source16, "source_sha256_before": hash16, "copies": 0, "existing_profiles_preserved": 0, "copy_timing": "Fixture preparation; formal_start_setup includes this copy and validation, not an empty-profile startup comparison"}
		check(_initial_meta_info16.source == initial_source16 and _initial_meta_info16.source_sha256_before == hash16, "Frozen initial Meta bytes stay identical across all scene creations")
		var target16: String = sandbox.path_join("meta.json")
		_initial_meta_info16["current_sandbox"] = sandbox
		_initial_meta_info16["current_sandbox_seeded_now"] = false
		if not FileAccess.file_exists(target16):
			var entries16: DirAccess = DirAccess.open(sandbox)
			if entries16 != null: entries16.include_hidden = true
			var new_profile16: bool = entries16 != null and entries16.get_files().is_empty() and entries16.get_directories().is_empty()
			check(new_profile16, "Only a new empty sandbox receives initial Meta; missing active/recovery files are never replaced")
			if not new_profile16: quit(1); return null
			var parsed16: Variant = JSON.parse_string(FileAccess.get_file_as_string(initial_source16))
			check(parsed16 is Dictionary, "Matched initial Meta source decodes as a complete dictionary")
			if not parsed16 is Dictionary: quit(1); return null
			var expected16: RefCounted = preload("res://meta/meta_state.gd").new(true)
			var expected_valid16: bool = expected16.import_data(parsed16)
			check(expected_valid16, "Frozen Meta passes the complete existing MetaState import before any copy")
			if not expected_valid16: quit(1); return null
			initial_data16 = expected16.export_data()
			_initial_meta_info16["expected_uses_full_strict_normalized_import"] = true
			check(DirAccess.copy_absolute(initial_source16, target16) == OK and FileAccess.get_sha256(target16) == hash16, "New sandbox starts from exact frozen Meta bytes without regenerating or sanitizing dogs")
			_initial_meta_info16.copies += 1
			_initial_meta_info16.current_sandbox_seeded_now = true
		else:
			_initial_meta_info16.existing_profiles_preserved += 1
	var result: Node = CampaignScene.instantiate()
	result.sample_kind = "CONTROLLED_CAMPAIGN_FIXTURE"
	result.meta_save_path = sandbox.path_join("meta.json")
	result.run_save_path = sandbox.path_join("run")
	result.autosave_enabled = true
	result.animation_settings.skip_animations = skip16
	result.animation_settings.speed = 1.0
	result.animation_settings.headless_realtime = not skip16
	root.add_child(result)
	if not initial_data16.is_empty():
		check(result.ownership.open() and result.meta.state_data() == initial_data16, "Real MetaStore/Ownership strictly loads the exact frozen four-dog Meta without mutation")
		check(FileAccess.get_sha256(initial_source16) == _initial_meta_info16.source_sha256_before, "Initializing the disposable scene preserves immutable source bytes")
	return result


func _open_room(kind: int, suffix: String = "") -> void:
	await super._open_room(kind, suffix)
	await wait13b(func() -> bool: return screen.checkpoint_error().is_empty(), "Normal-animation source fixture reaches a genuinely stable checkpoint")
	sampler16.watch_viewport(screen.battle_viewport, "campaign_battle")


func _run() -> void:
	check(not report_path.is_empty() and samples16 > 0, "Explicit report directory and positive samples are required")
	check(part16 in ["battle", "campaign", "continuous", "all"], "Supported isolated complex Battle or Campaign timing part")
	if not failures.is_empty(): _write16(); quit(1); return
	DirAccess.make_dir_recursive_absolute(report_path.get_base_dir())
	root.size = dimensions16
	sampler16 = Probe16.FrameSampler.new()
	root.add_child(sampler16)
	sampler16.watch_viewport(root, "root")
	await _frames16(6)
	if part16 in ["battle", "all"]: await _battle_actions16()
	if part16 in ["campaign", "all"]: await _campaign_actions16()
	if part16 == "continuous": await _continuous16()
	await _cleanup16()
	await _frames16(4)
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Complex Battle and Campaign timing fixtures release all scene nodes")
	sampler16.active = false
	_write16()
	sampler16.free()
	quit(0 if failures.is_empty() else 1)


func _frames16(count: int) -> void:
	for index: int in count: await process_frame


func _cleanup16() -> void:
	if is_instance_valid(battle16): battle16.shutdown(); battle16.free(); battle16 = null
	if is_instance_valid(screen): screen.shutdown(); screen.free(); screen = null
	await _frames16(2)


func _measure16(label: String, action: Callable, ready: Callable = Callable(), context: Dictionary = {}) -> Dictionary:
	serial16 += 1
	sampler16.label = "%03d:%s" % [serial16, label]
	var before: Dictionary = Probe16.monitors()
	var origin: int = Time.get_ticks_usec()
	var result: Variant = action.call()
	var sync: int = Time.get_ticks_usec() - origin
	var waited: int = 0
	if ready.is_valid():
		while not bool(ready.call()) and waited < 3000:
			await process_frame
			waited += 1
		check(waited < 3000, "Timed action reaches its declared completion predicate: " + label)
	await _frames16(4)
	var row: Dictionary = {"operation": label, "sample": observations16.filter(func(item: Dictionary) -> bool: return item.operation == label).size(),
		"sync_usec": sync, "end_to_end_usec": Time.get_ticks_usec() - origin, "settle_frames": 4,
		"wait_frames": waited, "before": before, "after": Probe16.monitors(), "context": context,
		"returned": result if result == null or result is bool or result is String or result is int else "RUNTIME_VALUE"}
	observations16.append(row)
	sampler16.label = "IDLE"
	if not _initial_meta_info16.is_empty():
		_initial_meta_info16["source_sha256_after"] = FileAccess.get_sha256(_initial_meta_info16.source)
		check(_initial_meta_info16.source_sha256_after == _initial_meta_info16.source_sha256_before, "Matched source remains immutable through actual Battle/Campaign measurement")
		row["initial_meta_fixture"] = _initial_meta_info16.duplicate(true)
	return row


func _ready16(engine: Node) -> bool:
	return not is_instance_valid(engine) or (not engine.presentation_busy() and not engine._action_in_progress)


func _force16(engine: Node, actor: Node) -> void:
	ForceTurn.new().force_turn(engine, actor)
	await wait13b(func() -> bool: return _ready16(engine), "Fixture turn preparation drains before measurement")


func _place_near16(engine: Node, actor: Node, target: Node, distance: int = 1) -> bool:
	if engine.grid.hex_distance(actor.hex_coordinate, target.hex_coordinate) <= distance and engine.grid.has_los(actor.hex_coordinate, target.hex_coordinate): return true
	for coordinate: Vector2i in engine.grid.cells:
		if engine.grid.is_blocked(coordinate) or engine.grid.is_hazard(coordinate) or engine.grid.is_occupied(coordinate): continue
		if engine.grid.hex_distance(coordinate, target.hex_coordinate) <= distance and engine.grid.has_los(coordinate, target.hex_coordinate):
			engine._move_actor(actor, coordinate)
			return true
	return false


func _battle_actions16() -> void:
	sandbox = report_path.get_base_dir().path_join("complex-four-owned-dogs")
	DirAccess.make_dir_recursive_absolute(sandbox)
	screen = _fresh()
	await _frames16(6)
	var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
	preset.starting_skill_loadouts = [["heavy_blow", "arcane_bolt", ""], ["mend", "calm_rally", ""]]
	check(not screen.builds.save_preset(preset).is_empty(), "Complex Battle fixture configures original legal shared-pool Build")
	screen._refresh_build_setup()
	check(screen.start_run(4242, screen.setup_ui.get_members()), "Complex Battle starts a real isolated Campaign with default autosave enabled")
	if screen.run_state == null: return
	await wait13b(func() -> bool: return screen.checkpoint_error().is_empty(), "Complex fixture reaches the actual map stable point")
	var state: RefCounted = screen.run_state
	var owned: Dictionary = screen.ownership.get_individuals()
	var initial: Array = state.party_members.map(func(member: RefCounted) -> String: return member.persistent_dog_id)
	for id: String in owned:
		if initial.has(id): continue
		var loadout: Array[String] = ["heavy_blow", "arcane_bolt"]
		state.party_members.append(Member16.create_from_persistent(state.allocate_member_id(), owned[id], loadout))
	check(state.living_members().size() == 4 and screen.save_checkpoint(), "Controlled four actual owned members pass full existing Run and permanent checkpoint validation before timing")
	check(screen.select_route_node(state.route_graph.layers[0][0]), "Four actual persistent NORMAL members enter an existing Battle through the formal controller")
	if not is_instance_valid(screen.battle): return
	var engine: Node = screen.battle
	sampler16.watch_viewport(screen.battle_viewport, "complex_battle")
	await _stable(engine)
	check(engine.player_units.size() == 4 and engine.enemy_units.size() >= 2, "Measured complex Battle contains four distinct persistent NORMAL actors and multiple formal enemies")
	if engine.player_units.size() != 4 or engine.enemy_units.size() < 2: return
	var actor: Node = engine.player_units[0]
	var healer: Node = engine.player_units[1]
	var target: Node = engine.enemy_units[0]
	for enemy: Node in engine.enemy_units:
		enemy.hp = 500
		enemy.max_hp = 500
	for sample: int in samples16:
		await _force16(engine, actor)
		engine.handle_hex_click(actor.hex_coordinate)
		var destination: Vector2i = actor.hex_coordinate
		for coordinate: Vector2i in engine.movement_range:
			if coordinate != actor.hex_coordinate and not engine.grid.is_hazard(coordinate): destination = coordinate; break
		check(destination != actor.hex_coordinate, "Measured movement has an actually legal unoccupied destination")
		if destination != actor.hex_coordinate:
			var old_ap: int = actor.ap
			await _measure16("battle_move", func() -> void: engine.handle_hex_click(destination), func() -> bool: return _ready16(engine), {"party_size": 4, "enemies": engine.enemy_units.size()})
			check(actor.hex_coordinate == destination and actor.ap == old_ap - 1, "Measured movement changes actual occupancy and consumes one AP")
		await _force16(engine, actor)
		check(_place_near16(engine, actor, target), "Controlled placement prepares legal card and skill range")
		for card: RefCounted in engine.deck.hand.duplicate(): engine.deck.discard_card(card, "STAGE16A_FIXTURE_RESET")
		await _measure16("battle_draw_cards", func() -> void: engine.deck.draw_cards(engine.deck.MAX_HAND_SIZE), func() -> bool: return _ready16(engine), {"requested": engine.deck.MAX_HAND_SIZE})
		check(not engine.deck.hand.is_empty() and engine.deck.validate_deck_integrity(), "Measured draw uses original physical deck without duplicates")
		await _force16(engine, actor)
		var selected: RefCounted
		var targets: Array = []
		for card: RefCounted in engine.deck.hand:
			var legal: Array = engine.get_valid_card_targets(card.data, actor)
			if not legal.is_empty() and engine._can_use_card(card): selected = card; targets = legal; break
		check(selected != null, "An actual playable physical card exists for the measured card command")
		if selected != null:
			engine.select_card(selected)
			var card_id: String = selected.data.id
			var result: Dictionary = await _measure16("battle_play_card", func() -> bool: return engine.play_selected_card(targets[0]), func() -> bool: return _ready16(engine), {"card_id": card_id})
			check(result.returned == true and not engine.deck.hand.has(selected) and engine.deck.validate_deck_integrity(), "Measured card command legally resolves and moves its physical instance once")
		await _force16(engine, actor)
		await _force16(engine, actor)
		check(_place_near16(engine, actor, target), "Off-clock placement prepares original heavy_blow range")
		var heavy: Resource = Skills.get_skill("heavy_blow")
		engine.select_skill(heavy)
		var hp_before: int = target.hp
		var skill_row: Dictionary = await _measure16("battle_play_skill", func() -> bool: return engine.play_selected_skill(target.hex_coordinate), func() -> bool: return _ready16(engine), {"skill": heavy.id})
		check(skill_row.returned == true and target.hp < hp_before, "Measured equipped skill causes actual enemy damage")
		actor.hp = actor.max_hp
		var damage_hp: int = actor.hp
		await _measure16("battle_damage_feedback", func() -> void: actor.take_damage(1), func() -> bool: return _ready16(engine), {"kind": "DIRECT_REAL_DOMAIN_DAMAGE_FEEDBACK", "amount": 1})
		check(actor.hp == damage_hp - 1, "Actual damage signal reduces HP and runs the existing feedback")
		await _force16(engine, healer)
		await _force16(engine, healer)
		check(_place_near16(engine, healer, actor, 2), "Healing target is inside legal original skill range")
		var mend: Resource = Skills.get_skill("mend")
		engine.select_skill(mend)
		var heal_before: int = actor.hp
		var heal_row: Dictionary = await _measure16("battle_healing_feedback", func() -> bool: return engine.play_selected_skill(actor.hex_coordinate), func() -> bool: return _ready16(engine), {"skill": mend.id})
		check(heal_row.returned == true and actor.hp > heal_before, "Measured healing executes legal equipped mend and actual healed feedback")
		await _enemy_turn16(engine, actor)
	check(screen.autosave_enabled and screen.save_checkpoint(), "Complex measured Battle retains default autosave and remains a fully valid real checkpoint")
	await _cleanup16()


func _enemy_turn16(engine: Node, actor: Node) -> void:
	var enemy: Node
	for candidate: Node in engine.enemy_units:
		if candidate.enemy_data.enemy_id == "grunt": enemy = candidate; break
	if enemy == null: enemy = engine.enemy_units[0]
	actor.hp = actor.max_hp
	check(_place_near16(engine, enemy, actor), "Controlled enemy starts in legal action range")
	await _force16(engine, actor)
	engine.initiative_queue.clear()
	engine.initiative_queue.append(ForceTurn.Initiative.new(actor, engine.round_number))
	engine.initiative_queue.append(ForceTurn.Initiative.new(enemy, engine.round_number))
	for unit: Node in engine.player_units + engine.enemy_units:
		if unit != actor and unit != enemy: engine.initiative_queue.append(ForceTurn.Initiative.new(unit, engine.round_number))
	engine.current_turn_index = 0
	var turn_before: int = engine.turn_serial
	await _measure16("battle_enemy_turn", func() -> void: engine._on_end_turn_pressed(), func() -> bool: return engine.turn_serial >= turn_before + 2 and engine.battle_state == engine.BattleState.PLAYER_UNIT_TURN and _ready16(engine), {"enemy": enemy.enemy_data.enemy_id, "enemy_turn_delay": engine.enemy_turn_delay})
	check(engine.turn_serial >= turn_before + 2 and actor.is_alive(), "Measured enemy turn uses actual delayed enemy AI and advances to a living player's turn")


func _campaign_actions16() -> void:
	for sample: int in samples16:
		for kind: int in [4, 5, 6]:
			await _cleanup16()
			sampler16.label = "UNMEASURED_SOURCE_FIXTURE_PREPARATION"
			await _open_room(kind, "-stage16a-%d" % sample)
			if is_instance_valid(screen.battle):
				screen.battle.enemy_turn_delay = 0.55
				await _complete_actual_battle16()
			else:
				var choice: String = "INVITE_COMPANION" if kind == 5 else "HIRE_COMPANION"
				var open_row: Dictionary = await _measure16("event_invitation" if kind == 5 else "shop_invitation", func() -> bool: return screen.choose_event(choice) if kind == 5 else screen.choose_shop_product(choice), func() -> bool: return not screen.recruitment_ui.presentation_busy(), {"source_kind": kind, "autosave_enabled": screen.autosave_enabled})
				check(open_row.returned == true, "Real source choice opens the common recruitment workflow")
			if screen.run_state.run_phase != screen.run_state.RunPhase.RECRUITMENT:
				check(false, "Measured source reaches genuine recruitment confirmation"); continue
			await _settle()
			var plan: Dictionary = screen.recruitment_model.get_offer()
			check(not plan.get("candidates", []).is_empty(), "Measured recruitment has an actual cached candidate")
			if plan.get("candidates", []).is_empty(): continue
			var candidate: Dictionary = plan.candidates[0]
			check(screen.select_recruit_candidate(candidate.candidate_id), "Actual candidate is selected before timed confirmation")
			await wait13b(func() -> bool: return not screen.recruitment_ui.presentation_busy() and screen.checkpoint_error().is_empty(), "Normal candidate selection drains before a real confirmation")
			var before: int = screen.run_state.living_members().size()
			var confirm_row: Dictionary = await _measure16("recruit_confirm_%d" % kind, func() -> bool: return screen.confirm_recruitment(), func() -> bool: return not screen.recruitment_ui.presentation_busy() and not screen._recruit_sync_pending and screen.ownership.store.state.data.kennel_data.persistent_dogs.has(candidate.persistent_dog.persistent_dog_id), {"source_kind": kind, "autosave_enabled": screen.autosave_enabled, "sample_kind": "CONTROLLED_CONNECTED_SOURCE_FIXTURE"})
			confirm_row.context["resolved"] = screen.recruitment_model.resolved
			check(screen.recruitment_model.resolved and screen.run_state.living_members().size() == before + 1, "Measured confirmation creates one actual permanent dog and Run Member")
			var new_dog: String = screen.run_state.party_members.back().persistent_dog_id
			check(screen.ownership.get_individuals().has(new_dog) and new_dog == candidate.persistent_dog.persistent_dog_id, "Recruitment sync saves the exact frozen candidate identity into isolated Meta")
			measured_sources16[str(kind)] = int(measured_sources16.get(str(kind), 0)) + 1
			await _frames16(4)
			check(screen.finish_utility_node(), "Accepted recruit exits through the original normal room action")
			if kind == 6: check(screen.finish_utility_node(), "Shop source returns to browsing before its original exit")
			await _measure16("campaign_summary", func() -> bool: return screen.request_abandon() and screen.confirm_abandon(), func() -> bool: return screen.result_ui.visible and not screen._summary_pending, {"source_kind": kind, "completed_battles": screen.run_state.completed_battles.size(), "autosave_enabled": screen.autosave_enabled})
			check(screen.run_state.run_outcome == "ABANDONED" and screen.run_store.inspect().status == "CLOSED", "Measured summary closes only after real Run and Meta transactions commit")
		await _replacement16(sample)
		await _camp16(sample)
		await _skill_reward16(sample)
	check(completed16 >= samples16, "At least the requested number of actual guard Battles complete through original skill damage and result commits")
	await _continuous16()


func _continuous16() -> void:
	await _cleanup16()
	sandbox = report_path.get_base_dir().path_join("continuous-ten-battles")
	DirAccess.make_dir_recursive_absolute(sandbox)
	screen = _fresh()
	await _frames16(6)
	var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
	preset.starting_skill_loadouts = [["heavy_blow", "arcane_bolt", ""], ["mend", "calm_rally", ""]]
	check(not screen.builds.save_preset(preset).is_empty(), "Continuous Campaign uses original legal heavy_blow and mend initial Build")
	screen._refresh_build_setup()
	check(screen.start_run(42, screen.setup_ui.get_members()), "Continuous Battle timing starts one actual isolated Run")
	if screen.run_state == null: return
	var token: String = screen.meta_run_token
	var desired: int = mini(samples16, 10)
	screen.run_state.supply.grant("STAGE16A_CONTINUOUS_SUPPLY", "CONTROLLED_FIXTURE", 100, 100)
	var helper := CampaignFixture.new()
	for chapter: int in range(1, 4):
		var path: Array[String] = []
		for first: String in screen.run_state.route_graph.layers[0]:
			path = helper.path(screen.run_state.route_graph, first, false, true, chapter)
			if not path.is_empty(): break
		check(not path.is_empty(), "Continuous Battle test uses a connected existing full-party route")
		if path.is_empty(): return
		for id: String in path:
			await wait13b(func() -> bool: return screen.checkpoint_error().is_empty(), "Continuous route is stable before next genuine map selection")
			check(screen.select_route_node(id), "Continuous Campaign follows its actual reachable map edge")
			await wait13b(func() -> bool: return screen.route_ui.active_tween_count() == 0, "Normal route animation drains before continuous room action")
			if is_instance_valid(screen.battle):
				await _complete_actual_battle16()
				continuous16.append({"campaign_id": screen.meta_run_token, "chapter": chapter, "node_id": id,
					"completed_battles": screen.run_state.completed_battles.size(), "party_size": screen.run_state.living_members().size(),
					"monitors": Probe16.monitors()})
				check(screen.meta_run_token == token, "Consecutive measured Battles retain exactly one Campaign identity")
				if continuous16.size() >= desired: break
			if screen.run_state.run_phase == screen.run_state.RunPhase.RECRUITMENT:
				await wait13b(func() -> bool: return not screen.recruitment_ui.presentation_busy(), "Continuous rescued companion offer is actually ready")
				var offer: Dictionary = screen.recruitment_model.get_offer()
				check(not offer.get("candidates", []).is_empty() and screen.select_recruit_candidate(offer.candidates[0].candidate_id), "Continuous route selects its actual rescued permanent candidate")
				if screen.run_state.living_members().size() == 4: check(screen.select_dismissed_member(screen.run_state.active_party_member_ids.back()), "Continuous full party chooses an exact real outgoing recruit")
				await wait13b(func() -> bool: return not screen.recruitment_ui.presentation_busy(), "Continuous actual source confirmation is ready")
				screen.confirm_recruitment()
				await wait13b(func() -> bool: return not screen.recruitment_ui.presentation_busy() and not screen._recruit_sync_pending, "Continuous original recruitment and permanent sync both finish")
				check(screen.recruitment_model.resolved and screen.finish_utility_node(), "Continuous actual source completes before the next connected room")
			elif screen.run_state.run_phase == screen.run_state.RunPhase.SKILL_REWARD:
				check(screen.skip_reward(), "Continuous Battle reward uses its original explicit skip")
				await wait13b(func() -> bool: return not screen.reward_ui.presentation_busy(), "Continuous reward feedback drains")
				check(screen.advance_room(), "Continuous completed reward advances normally")
			elif screen.run_state.run_phase == screen.run_state.RunPhase.REST_NODE:
				screen.choose_rest_option("FORAGE")
				await wait13b(func() -> bool: return not screen.node_ui.presentation_busy(), "Continuous Camp feedback drains")
				check(screen.run_state.rest_history.back().get("option_id") == "FORAGE", "Continuous route commits the original Camp main action")
				check(screen.finish_utility_node(), "Continuous Camp returns to the actual connected map")
			await _frames16(4)
		if continuous16.size() >= desired: break
		check(screen.continue_chapter(), "Continuous Battle sequence advances the original chapter without creating a new Run")
		await _frames16(4)
	check(continuous16.size() == desired and screen.run_state.completed_battles.size() == desired, "Requested consecutive real Battle completions belong to the same actual Campaign")
	if screen.chapter_ui.visible:
		check(screen.continue_chapter(), "A chapter-clear sequence legally returns to the following map before abandonment")
		await wait13b(func() -> bool: return screen.checkpoint_error().is_empty(), "Normal following chapter map is ready for legal settlement")
	await _measure16("continuous_campaign_summary", func() -> bool: return screen.request_abandon() and screen.confirm_abandon(), func() -> bool: return screen.result_ui.visible and not screen._summary_pending, {"consecutive_battles": continuous16.size(), "same_campaign_id": token, "autosave_enabled": screen.autosave_enabled})
	check(screen.run_store.inspect().status == "CLOSED", "Continuous same-Campaign results settle and close the real Run slot")


func _replacement16(sample: int) -> void:
	await _cleanup16()
	await _open_room(5, "-full-replacement-stage16a-%d" % sample)
	var row: Dictionary = await _measure16("replacement_invitation", func() -> bool: return screen.choose_event("INVITE_COMPANION"), func() -> bool: return not screen.recruitment_ui.presentation_busy())
	check(row.returned == true, "Full-party fixture opens the real Event invitation")
	if row.returned != true: return
	var dogs: Dictionary = screen.ownership.get_individuals()
	var already: Array = screen.run_state.party_members.map(func(member: RefCounted) -> String: return member.persistent_dog_id)
	for id: String in dogs:
		if already.has(id): continue
		var skills: Array[String] = ["heavy_blow", "arcane_bolt"]
		var member: RefCounted = Member16.create_from_persistent(screen.run_state.allocate_member_id(), dogs[id], skills)
		check(member != null, "Controlled roster extends with an actually owned and legal permanent reserve")
		if member != null: screen.run_state.party_members.append(member)
		if screen.run_state.living_members().size() == 4: break
	check(screen.run_state.living_members().size() == 4, "Replacement timing starts with four actual owned persistent NORMAL members")
	if screen.run_state.living_members().size() != 4: return
	check(screen.save_checkpoint(), "Off-clock four-member controlled fixture passes complete unchanged Run and Meta validation")
	if not screen.save_error.is_empty(): return
	screen._show_recruitment()
	await wait13b(func() -> bool: return not screen.recruitment_ui.presentation_busy(), "Full-party selection UI settles")
	var plan: Dictionary = screen.recruitment_model.get_offer()
	var outgoing: RefCounted = screen.run_state.living_members()[0]
	var original_id: String = outgoing.persistent_dog_id
	check(screen.select_recruit_candidate(plan.candidates[0].candidate_id) and screen.select_dismissed_member(outgoing.run_member_id), "Actual replacement confirmation selects one cached candidate and exact outgoing member")
	await wait13b(func() -> bool: return not screen.recruitment_ui.presentation_busy() and screen.checkpoint_error().is_empty(), "Normal replacement selection drains before confirmation")
	var replaced: Dictionary = await _measure16("full_party_replacement", func() -> bool: return screen.confirm_recruitment(), func() -> bool: return not screen.recruitment_ui.presentation_busy() and not screen._recruit_sync_pending and screen.ownership.store.state.data.kennel_data.persistent_dogs[original_id].life_status == "MISSING", {"fixture": "Two actual owned reserves joined outside measurement, no fabricated candidate/recruitment receipt; complete snapshot strictly validated.", "autosave_enabled": screen.autosave_enabled})
	replaced.context["resolved"] = screen.recruitment_model.resolved
	check(screen.recruitment_model.resolved and screen.run_state.living_members().size() == 4 and not outgoing.is_active, "Measured full-party replacement keeps four living active members and retires the exact old member")
	check(screen.ownership.get_individuals()[original_id].life_status == "MISSING", "Actual full-party replacement permanently archives original outgoing dog as MISSING")
	check(screen.finish_utility_node(), "Replacement exits through the common original source result action")
	await _measure16("replacement_summary", func() -> bool: return screen.request_abandon() and screen.confirm_abandon(), func() -> bool: return screen.result_ui.visible and not screen._summary_pending)


func _camp16(sample: int) -> void:
	await _cleanup16()
	await _open_room(1, "-camp-stage16a-%d" % sample)
	var food: int = screen.run_state.supply.food
	var row: Dictionary = await _measure16("camp_main_action", func() -> bool: return screen.choose_rest_option("FORAGE"), func() -> bool: return not screen.node_ui.presentation_busy(), {"option": "FORAGE", "autosave_enabled": screen.autosave_enabled})
	check(row.returned == true and screen.run_state.supply.food > food and not screen.choose_rest_option("FORAGE"), "Measured Camp main action actually grants its original food once and rejects replay")
	check(screen.finish_utility_node(), "Resolved Camp exits by the original action")
	await _measure16("camp_summary", func() -> bool: return screen.request_abandon() and screen.confirm_abandon(), func() -> bool: return screen.result_ui.visible and not screen._summary_pending)


func _skill_reward16(sample: int) -> void:
	await _cleanup16()
	await _open_room(0, "-reward-stage16a-%d" % sample)
	if not is_instance_valid(screen.battle): check(false, "Reward timing requires an actual preceding normal Battle"); return
	screen.battle.enemy_turn_delay = 0.55
	await _complete_actual_battle16()
	if screen.run_state.run_phase != screen.run_state.RunPhase.SKILL_REWARD: check(false, "Original normal Battle reaches its actual skill reward phase"); return
	await wait13b(func() -> bool: return not screen.reward_ui.presentation_busy(), "Actual reward offer presentation settles")
	var recipient: RefCounted = screen.run_state.living_members()[0]
	check(screen.select_reward_member(recipient.run_member_id), "Reward timing selects an actual participating member")
	var offer: Dictionary = screen.reward_model.get_offer(recipient.run_member_id)
	check(not offer.get("ids", []).is_empty(), "Measured skill reward has an actually legal offered skill")
	if offer.get("ids", []).is_empty(): return
	var acquired: String = offer.ids[0]
	await _measure16("skill_reward_select", func() -> int: return screen.choose_reward_skill(acquired), func() -> bool: return not screen.reward_ui.presentation_busy(), {"skill_id": acquired, "autosave_enabled": screen.autosave_enabled})
	check(recipient.active_skill_ids.has(acquired) and screen.reward_model.resolved, "Measured real skill reward fills an actual empty slot with one offered legal skill")
	check(screen.advance_room(), "Resolved actual skill reward returns through normal advance")
	await _measure16("reward_summary", func() -> bool: return screen.request_abandon() and screen.confirm_abandon(), func() -> bool: return screen.result_ui.visible and not screen._summary_pending)


func _complete_actual_battle16() -> void:
	var engine: Node = screen.battle
	await wait13b(func() -> bool: return _ready16(engine), "Guard Battle is ready before controlled completion")
	var row_start: int = observations16.size()
	for target: Node in engine.enemy_units.duplicate():
		if not is_instance_valid(target): continue
		# Only this isolated test actor's HP is reduced; formal enemy resources and damage rules remain unchanged.
		target.hp = mini(target.hp, 2)
		var attempts: int = 0
		while is_instance_valid(target) and target.is_alive() and attempts < 40:
			attempts += 1
			var actor: Node = engine.player_units[0]
			await _force16(engine, actor)
			await _force16(engine, actor)
			check(_place_near16(engine, actor, target), "Controlled guard completion prepares a legal heavy_blow target")
			engine.select_skill(Skills.get_skill("heavy_blow"))
			var row: Dictionary = await _measure16("campaign_battle_finish_hit", func() -> bool: return engine.play_selected_skill(target.hex_coordinate), func() -> bool: return not is_instance_valid(screen.battle) or _ready16(engine), {"sample_kind": "CONTROLLED_ENEMY_HP_2_AND_POSITION", "autosave_enabled": screen.autosave_enabled})
			check(row.returned == true, "Guard completion uses an equipped legal skill instead of debug-clear")
			if row.returned != true: return
			if not is_instance_valid(screen.battle): break
		check(not is_instance_valid(target) or not target.is_alive(), "Controlled actual skill damage defeats each original enemy")
		if not is_instance_valid(screen.battle): break
	await wait13b(func() -> bool: return not is_instance_valid(screen.battle), "Real guard result drains and releases Battle")
	await _frames16(4)
	check(not screen.run_state.completed_battles.is_empty() and screen.run_state.completed_battles.back().result_type == "VICTORY" and not screen.run_state.debug_assisted, "Actual controlled guard Battle completes with original non-debug result and autosave enabled")
	completed16 += 1
	if observations16.size() > row_start: observations16.back().context["completed_battle_count"] = completed16


func _write16() -> void:
	var frames: Array = sampler16.rows if sampler16 != null else []
	var result: Dictionary = {"passed": failures.is_empty(), "checks": checks, "failures": failures,
		"configuration": {"part": part16, "samples": samples16, "animation": "skip" if skip16 else "normal", "resolution": [dimensions16.x, dimensions16.y], "display_server": DisplayServer.get_name()},
		"fixture": {"scope": "CONTROLLED_ACTUAL_BATTLE_AND_CAMPAIGN_OPERATIONS", "natural_play_samples": 0,
			"complex_battle": "Four actual owned permanent NORMAL records through formal Campaign controller and original Adapter. Two reserves join outside measurement and full snapshot validation precedes timing. Repeated force-turn and placement occur off clock; enemy HP500 only in isolated runtime.",
			"battle_autosave": "Actual Campaign controller defaults autosave=true during all measured complex Battle and source operations.",
			"campaign": "Existing connected source fixture skips intermediate unmeasured rooms; guard HP2 and positions controlled; original skill damage, candidate confirmation, permanent sync and settlement execute.",
			"full_party_fixture": "Two existing owned reserves extend runtime roster outside timing before strict complete checkpoint validation. The measured replacement uses an original cached candidate, payment and missing transaction.",
			"not_yet_measured": []},
		"observations": observations16, "frames": frames, "completed_battles": completed16, "recruitment_sources": measured_sources16,
		"consecutive_battles_one_campaign": continuous16}
	if not report_path.is_empty(): check(Probe16.write_json(report_path, result), "Write complete isolated operation/frame evidence")
	print(JSON.stringify({"passed": failures.is_empty(), "checks": checks, "failures": failures, "observations": observations16.size(), "completed_battles": completed16}))

extends "res://tests/stage16a_battle_checks.gd"

const RunStore16E = preload("res://run/run_save_service.gd")
var fixture_root16e: String = ""
var restore_sources16e: Array[Dictionary] = []
var source_hashes16e: Dictionary = {}
var five_enemy_configuration16e: Dictionary = {}


func _initialize() -> void:
	part16 = "extended"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="): report_path = argument.trim_prefix("--report=")
		elif argument.begins_with("--report-dir="): report_path = argument.trim_prefix("--report-dir=").path_join("checks.json")
		elif argument.begins_with("--part="): part16 = argument.trim_prefix("--part=")
		elif argument.begins_with("--samples="): samples16 = int(argument.trim_prefix("--samples="))
		elif argument.begins_with("--fixture-root="): fixture_root16e = argument.trim_prefix("--fixture-root=").replace("\\", "/").simplify_path()
		elif argument.begins_with("--animation="): skip16 = argument.trim_prefix("--animation=") == "skip"
		elif argument.begins_with("--resolution="):
			var values: PackedStringArray = argument.trim_prefix("--resolution=").split("x")
			if values.size() == 2: dimensions16 = Vector2i(int(values[0]), int(values[1]))
	_run.call_deferred()


func _run() -> void:
	check(not report_path.is_empty() and samples16 > 0, "Explicit isolated evidence directory and positive sample count")
	check(part16 in ["extended", "dark-company", "phase-restore", "extra-ui"], "Select a supported supplementary measurement")
	check(not skip16, "Supplementary acceptance uses normal presentation, including headless realtime")
	if part16 in ["extended", "phase-restore"]:
		check(fixture_root16e.is_absolute_path() and fixture_root16e.contains("/reports/normal-individual-v1/") and fixture_root16e.ends_with("/independent-fixtures"), "Read only explicitly selected archived V1 evidence fixtures")
	if not failures.is_empty(): _write16(); quit(1); return
	DirAccess.make_dir_recursive_absolute(report_path.get_base_dir())
	root.size = dimensions16
	sampler16 = Probe16.FrameSampler.new()
	root.add_child(sampler16)
	sampler16.watch_viewport(root, "root")
	await _frames16(6)
	if part16 in ["extended", "dark-company"]: await _dark_company16e()
	if part16 in ["extended", "phase-restore"]: await _restore_profiles16e()
	if part16 in ["extended", "extra-ui"]: await _ui16e()
	await _cleanup16()
	await _frames16(4)
	for source: String in source_hashes16e:
		check(FileAccess.get_sha256(source) == source_hashes16e[source], "Archived source fixture bytes remain unchanged: " + source.get_file())
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Supplementary fixtures release all nodes")
	sampler16.active = false
	_write16()
	sampler16.free()
	quit(0 if failures.is_empty() else 1)


func _measure16(label: String, action: Callable, ready: Callable = Callable(), context: Dictionary = {}) -> Dictionary:
	var operation: String = "five_enemy_enemy_turn" if label == "battle_enemy_turn" and is_instance_valid(battle16) else label
	var started: int = Time.get_ticks_usec()
	var first_frame: int = sampler16.rows.size()
	var row: Dictionary = await super._measure16(operation, action, ready, context)
	row["started_usec"] = started
	row["ended_usec"] = Time.get_ticks_usec()
	row["frame_start"] = first_frame
	row["frame_end"] = sampler16.rows.size()
	return row


func _dark_company16e() -> void:
	await _cleanup16()
	sandbox = report_path.get_base_dir().path_join("dark-company-owned-profile")
	DirAccess.make_dir_recursive_absolute(sandbox)
	screen = _fresh()
	await _frames16(6)
	var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
	preset.starting_skill_loadouts = [["heavy_blow", "arcane_bolt", ""], ["mend", "calm_rally", ""]]
	check(not screen.builds.save_preset(preset).is_empty(), "Four-dog encounter uses original legal shared skills")
	screen._refresh_build_setup()
	check(screen.start_run(4242, screen.setup_ui.get_members()), "Create actual permanent members through the formal Campaign entry")
	if screen.run_state == null: return
	var state: RefCounted = screen.run_state
	var owned: Dictionary = screen.ownership.get_individuals()
	var existing: Array = state.party_members.map(func(member: RefCounted) -> String: return member.persistent_dog_id)
	for id: String in owned:
		if existing.has(id): continue
		var slots: Array[String] = ["heavy_blow", "arcane_bolt"]
		var reserve: RefCounted = Member16.create_from_persistent(state.allocate_member_id(), owned[id], slots)
		check(reserve != null, "Owned reserve creates a legal permanent Run Member")
		if reserve != null: state.party_members.append(reserve)
	check(state.living_members().size() == 4 and screen.save_checkpoint(), "Four real owned NORMAL identities pass strict existing Run/Meta checkpoint validation")
	var setup := Setup.new()
	setup.encounter_id = "dark_company"
	setup.battlefield_id = "rect_expanded_arena"
	setup.seed = 164242
	setup.require_run_deck = true
	setup.deck_definition_ids.assign(state.run_deck_state.card_definition_ids)
	setup.content_access = state.content_snapshot()
	for member: RefCounted in state.living_members():
		setup.player_party_entries.append({"run_member_id": member.run_member_id, "template_id": member.template_id,
			"current_hp": member.current_hp, "current_stress": member.current_stress,
			"active_skill_ids": member.active_skill_ids.duplicate(), "trait_id": member.trait_id,
			"persistent_dog_id": member.persistent_dog_id, "persistent_dog_snapshot": member.persistent_dog_snapshot.duplicate(true)})
	var prepared: Dictionary = Adapter.prepare(setup)
	check(prepared.error.is_empty() and prepared.battle != null, "Original Adapter validates existing five-enemy encounter and its original battlefield")
	if prepared.battle == null: return
	battle16 = prepared.battle
	battle16.animation_settings = screen.animation_settings
	screen.hide()
	root.add_child(battle16)
	await _stable(battle16)
	var engine: Node = battle16
	check(engine.player_units.size() == 4 and engine.enemy_units.size() == 5, "Measured dark_company contains four permanent NORMAL actors and all five original enemies")
	if engine.player_units.size() != 4 or engine.enemy_units.size() != 5: return
	five_enemy_configuration16e = {"encounter_id": engine.encounter_data.encounter_id, "battlefield_id": engine.grid.battlefield_data.battlefield_id,
		"party_size": engine.player_units.size(), "enemy_count": engine.enemy_units.size(),
		"enemy_types": engine.enemy_units.map(func(enemy: Node) -> String: return enemy.enemy_data.enemy_id),
		"persistent_dog_ids": state.living_members().map(func(member: RefCounted) -> String: return member.persistent_dog_id),
		"resource_description": engine.encounter_data.debug_description}
	var actor: Node = engine.player_units[0]
	var healer: Node = engine.player_units[1]
	var target: Node = engine.enemy_units[0]
	for enemy: Node in engine.enemy_units:
		enemy.hp = 500
		enemy.max_hp = 500
	for sample: int in samples16:
		await _force16(engine, actor)
		await _measure16("five_enemy_select_unit", func() -> void: engine.handle_hex_click(actor.hex_coordinate), func() -> bool: return _ready16(engine), {"party_size": 4, "enemy_count": 5})
		check(engine.selected_unit == actor, "Five-enemy actual unit selection updates the selected actor and ranges")
		var destination: Vector2i = actor.hex_coordinate
		for coordinate: Vector2i in engine.movement_range:
			if coordinate != actor.hex_coordinate and not engine.grid.is_hazard(coordinate): destination = coordinate; break
		check(destination != actor.hex_coordinate, "Five-enemy movement has a legal unoccupied destination")
		if destination != actor.hex_coordinate:
			var ap: int = actor.ap
			await _measure16("five_enemy_move", func() -> void: engine.handle_hex_click(destination), func() -> bool: return _ready16(engine), {"party_size": 4, "enemy_count": 5})
			check(actor.hex_coordinate == destination and actor.ap == ap - 1, "Five-enemy move updates actual position and AP")
		await _force16(engine, actor)
		check(_place_near16(engine, actor, target), "Prepare legal range outside the timed five-enemy card action")
		for card: RefCounted in engine.deck.hand.duplicate(): engine.deck.discard_card(card, "STAGE16A_FIXTURE_RESET")
		await _measure16("five_enemy_draw", func() -> void: engine.deck.draw_cards(engine.deck.MAX_HAND_SIZE), func() -> bool: return _ready16(engine))
		check(not engine.deck.hand.is_empty() and engine.deck.validate_deck_integrity(), "Five-enemy actual physical deck remains complete after drawing")
		await _force16(engine, actor)
		var selected: RefCounted
		var targets: Array = []
		for card: RefCounted in engine.deck.hand:
			var legal: Array = engine.get_valid_card_targets(card.data, actor)
			if not legal.is_empty() and engine._can_use_card(card): selected = card; targets = legal; break
		check(selected != null, "Five-enemy fixture has an actual legally playable physical card")
		if selected != null:
			await _measure16("battle_select_card", func() -> void: engine.select_card(selected), func() -> bool: return _ready16(engine), {"card_id": selected.data.id, "party_size": 4, "enemy_count": 5})
			check(engine.selected_card == selected, "Measured card selection sets the actual selected physical instance")
			var row: Dictionary = await _measure16("five_enemy_play_card", func() -> bool: return engine.play_selected_card(targets[0]), func() -> bool: return _ready16(engine))
			check(row.returned == true and not engine.deck.hand.has(selected) and engine.deck.validate_deck_integrity(), "Five-enemy actual card resolves and leaves the hand once")
		await _force16(engine, actor)
		await _force16(engine, actor)
		check(_place_near16(engine, actor, target), "Prepare original heavy_blow range outside timing")
		var heavy: Resource = Skills.get_skill("heavy_blow")
		await _measure16("battle_select_skill", func() -> void: engine.select_skill(heavy), func() -> bool: return _ready16(engine), {"skill_id": heavy.id, "party_size": 4, "enemy_count": 5})
		check(engine.selected_skill == heavy and engine.get_valid_skill_targets(heavy).has(target.hex_coordinate), "Measured skill selection sets the real skill and legal target preview")
		var hp: int = target.hp
		var row: Dictionary = await _measure16("five_enemy_play_skill", func() -> bool: return engine.play_selected_skill(target.hex_coordinate), func() -> bool: return _ready16(engine))
		check(row.returned == true and target.hp < hp, "Five-enemy original equipped skill causes actual damage")
		actor.hp = actor.max_hp
		await _measure16("five_enemy_damage_feedback", func() -> void: actor.take_damage(1), func() -> bool: return _ready16(engine), {"kind": "DIRECT_REAL_DAMAGE_FEEDBACK"})
		check(actor.hp == actor.max_hp - 1, "Five-enemy direct feedback fixture applies actual domain damage")
		await _force16(engine, healer)
		await _force16(engine, healer)
		check(_place_near16(engine, healer, actor, 2), "Original mend has legal range before measurement")
		engine.select_skill(Skills.get_skill("mend"))
		hp = actor.hp
		row = await _measure16("five_enemy_healing_feedback", func() -> bool: return engine.play_selected_skill(actor.hex_coordinate), func() -> bool: return _ready16(engine))
		check(row.returned == true and actor.hp > hp, "Five-enemy original mend produces actual healing feedback")
		await _enemy_turn16(engine, actor)
		observations16.back().context["party_size"] = 4
		observations16.back().context["enemy_count"] = engine.enemy_units.size()
	check(engine.deck.validate_deck_integrity() and not BattleSnapshot.capture(engine).is_empty(), "Independent five-enemy encounter still captures a complete stable Battle snapshot")
	await _cleanup16()


func _copy_profile16e(point: int, sample: int, label: String) -> bool:
	var source: String = fixture_root16e.path_join("point-%03d" % point)
	sandbox = report_path.get_base_dir().path_join("copied-%s-%02d" % [label, sample])
	check(not DirAccess.dir_exists_absolute(sandbox), "Each restore uses a new isolated copy, never a reused or source save")
	if DirAccess.dir_exists_absolute(sandbox): return false
	DirAccess.make_dir_recursive_absolute(sandbox.path_join("run"))
	for relative: String in ["meta.json", "run/00000000000000000001.json"]:
		var origin: String = source.path_join(relative)
		if not FileAccess.file_exists(origin): check(false, "Archived fixture file exists: " + origin); return false
		var fingerprint: String = FileAccess.get_sha256(origin)
		if source_hashes16e.has(origin): check(source_hashes16e[origin] == fingerprint, "Archived source is consistent across all copies")
		source_hashes16e[origin] = fingerprint
		check(DirAccess.copy_absolute(origin, sandbox.path_join(relative)) == OK, "Copy archived evidence fixture without changing its bytes")
		check(FileAccess.get_sha256(sandbox.path_join(relative)) == fingerprint, "Isolated restore input is byte-identical to the archived source")
	return true


func _restore_profiles16e() -> void:
	for spec: Dictionary in [{"point": 13, "label": "boss_phase1", "boss_phase": 1, "chapter": 1}, {"point": 14, "label": "boss_phase2", "boss_phase": 2, "chapter": 1}, {"point": 15, "label": "chapter_cleared", "boss_phase": 0, "chapter": 1}, {"point": 16, "label": "next_chapter_map", "boss_phase": 0, "chapter": 2}]:
		for sample: int in samples16:
			await _cleanup16()
			if not _copy_profile16e(int(spec.point), sample, spec.label): return
			var store := RunStore16E.new(sandbox.path_join("run"))
			var record: Dictionary = store.inspect()
			check(record.get("status") == "ACTIVE", "Original strict RunStore accepts copied archived checkpoint: " + store.error_message)
			if record.get("status") != "ACTIVE": return
			var saved: Dictionary = record.snapshot
			var saved_phase: int = int(saved.battle.get("boss", {}).get("phase", {}).get("current_phase", 0))
			check(saved_phase == int(spec.boss_phase), "Boss phase comes from validated typed payload, never old JSON index")
			if sample == 0: restore_sources16e.append({"point": spec.point, "label": spec.label, "source": fixture_root16e.path_join("point-%03d" % spec.point), "validated_boss_phase": saved_phase})
			await _measure16("new_scene_" + spec.label, func() -> void: screen = _fresh(), func() -> bool: return is_instance_valid(screen) and screen.setup_ui.visible, {"fixture_point": spec.point, "kind": "SAME_PROCESS_NEW_SCENE_INIT_INCLUDING_META_OPEN"})
			sampler16.watch_viewport(screen.battle_viewport, spec.label)
			var permanent: Dictionary = screen.meta.state_data()
			var row: Dictionary = await _measure16("restore_" + spec.label, func() -> bool: return screen.continue_saved_run(), func() -> bool: return screen.run_state != null and screen.checkpoint_error().is_empty(), {"fixture_point": spec.point, "boss_phase": saved_phase, "same_process_new_scene": true, "autosave_enabled": screen.autosave_enabled})
			check(row.returned == true and screen.run_state != null, "Real controller continues the copied stable checkpoint")
			if screen.run_state == null: return
			var live: Dictionary = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle) if is_instance_valid(screen.battle) else {})
			check(live == saved, "Restored complete Campaign, party, deck, candidates, Battle/Boss and RNG snapshot is exactly equal")
			check(screen.meta.state_data() == permanent, "Normal active checkpoint restoration does not duplicate permanent transactions")
			check(screen.run_state.campaign.current_chapter == int(spec.chapter), "Restored chapter matches the selected real archived checkpoint")
			if is_instance_valid(screen.battle):
				var engine: Node = screen.battle
				check(engine.boss_runtime != null and engine.boss_runtime.phase.current_phase == saved_phase, "Actual restored Boss runtime retains the original phase")
				check(engine._initiative_rng.state == saved.battle.initiative_rng.state and engine.deck._rng.state == saved.battle.deck.rng_state, "Restore consumes neither original initiative nor deck RNG")
				var turn: int = engine.turn_serial
				await _measure16("restored_" + spec.label + "_real_turn", func() -> void: engine._on_end_turn_pressed(), func() -> bool: return is_instance_valid(screen.battle) and screen.battle.turn_serial > turn and screen.checkpoint_error().is_empty(), {"boss_phase_at_restore": saved_phase, "enemy_turn_delay": engine.enemy_turn_delay})
				check(is_instance_valid(screen.battle) and screen.battle.turn_serial > turn, "Actual restored Boss advances a genuine turn under normal presentation")
			elif spec.label == "chapter_cleared":
				var party: Array = screen.run_state.party_member_history.duplicate(true)
				var deck: Dictionary = screen.run_state.run_deck_state.export_data()
				var supply: Dictionary = screen.run_state.supply.export_data()
				row = await _measure16("continue_cross_chapter", func() -> bool: return screen.continue_chapter(), func() -> bool: return screen.run_state.campaign.current_chapter == 2 and screen.checkpoint_error().is_empty(), {"from_chapter": 1, "to_chapter": 2})
				check(row.returned == true and not screen.continue_chapter(), "Real chapter continuation advances once and rejects a duplicate")
				check(screen.run_state.party_member_history == party and screen.run_state.run_deck_state.export_data() == deck and screen.run_state.supply.export_data() == supply, "Cross-chapter continuation preserves actual roster, deck and resources")
			else:
				var target: String = screen.run_state.route_graph.layers[0][0]
				row = await _measure16("restored_next_chapter_map_select", func() -> bool: return screen.select_route_node(target), func() -> bool: return is_instance_valid(screen.battle) and screen.checkpoint_error().is_empty(), {"chapter": 2, "node_id": target})
				check(row.returned == true and is_instance_valid(screen.battle), "Restored next-chapter map enters its original connected first Battle")
			check(screen.save_checkpoint(), "Restored actual action writes a new strict checkpoint only in its disposable copy: " + screen.save_error)
	await _cleanup16()


func _ui16e() -> void:
	await _cleanup16()
	sandbox = report_path.get_base_dir().path_join("extra-ui-owned-profile")
	DirAccess.make_dir_recursive_absolute(sandbox)
	screen = _fresh()
	await _frames16(6)
	screen.open_kennel()
	for sample: int in samples16:
		var index: int = sample % 4
		await _measure16("kennel_pure_detail_selection", func() -> void: screen.kennel_ui.character_list.select(index); screen.kennel_ui._select_character(index), Callable(), {"index": index, "dogs": 4, "full_list_refresh": false})
		check(screen.kennel_ui.selected_id == str(screen.kennel_ui.character_list.get_item_metadata(index)) and screen.kennel_ui.character_list.get_selected_items().has(index), "Pure detail path selects the actual ItemList row and metadata identity")
	screen.kennel_ui.close()
	for sample: int in samples16:
		await _cleanup16()
		await _open_room(0, "-extra-ui-reward-%d" % sample)
		if not is_instance_valid(screen.battle): check(false, "Supplementary reward UI requires a real normal Battle"); return
		await _complete_actual_battle16()
		check(screen.run_state.run_phase == screen.run_state.RunPhase.SKILL_REWARD, "Real legal Battle result reaches the original skill reward phase")
		await wait13b(func() -> bool: return not screen.reward_ui.presentation_busy(), "Normal reward entrance drains before separate redisplay timing")
		screen.reward_ui.hide()
		await _measure16("reward_page_redisplay", func() -> void: screen._show_reward(), func() -> bool: return screen.reward_ui.visible and not screen.reward_ui.presentation_busy(), {"kind": "REAL_EXISTING_REWARD_PAGE_REDISPLAY_NOT_FIRST_RESULT_ENTRANCE"})
		check(screen.reward_ui.visible, "Measured original reward show path displays the genuine unresolved reward page")
	var engine: Node
	await _cleanup16()
	sandbox = report_path.get_base_dir().path_join("extra-ui-map-profile")
	DirAccess.make_dir_recursive_absolute(sandbox)
	screen = _fresh()
	await _frames16(6)
	check(screen.start_run(4242, screen.setup_ui.get_members()), "Window/transform measurement starts a real isolated Run")
	check(screen.select_route_node(screen.run_state.route_graph.layers[0][0]), "Window/transform measurement uses the original Battle map")
	engine = screen.battle
	await _stable(engine)
	var grid: Node2D = engine.grid
	var original_scale: Vector2 = grid.scale
	var original_position: Vector2 = grid.position
	var point: Vector2i = engine.current_acting_unit.hex_coordinate
	for sample: int in samples16:
		var dimensions: Vector2i = Vector2i(1280, 800) if sample % 2 == 0 else Vector2i(1152, 648)
		await _measure16("actual_window_resize", func() -> void: root.size = dimensions, func() -> bool: return root.size == dimensions, {"requested": [dimensions.x, dimensions.y], "rendered": DisplayServer.get_name() != "headless"})
		check(root.size == dimensions, "Actual root window adopts the requested physical dimensions")
		var factor: float = 1.5 if sample % 2 == 0 else 0.6
		await _measure16("controlled_grid_transform", func() -> void: grid.scale = original_scale * factor; grid.position = original_position + Vector2(9, -5), Callable(), {"factor": factor, "kind": "TEST_ONLY_TRANSFORM_NOT_PLAYER_ZOOM_OR_DRAG"})
		var transformed: Vector2 = grid.to_global(grid.hex_to_pixel(point))
		check(grid.pixel_to_hex(grid.to_local(transformed)) == point, "Controlled visual transform preserves exact axial coordinate roundtrip")
		grid.scale = original_scale
		grid.position = original_position
	root.size = dimensions16
	await _cleanup16()


func _write16() -> void:
	var result: Dictionary = {"passed": failures.is_empty(), "checks": checks, "failures": failures,
		"configuration": {"part": part16, "samples": samples16, "animation": "normal", "resolution": [dimensions16.x, dimensions16.y], "display_server": DisplayServer.get_name()},
		"fixture": {"scope": "SUPPLEMENTARY_CONTROLLED_FORMAL_ENCOUNTER_AND_ARCHIVED_CHECKPOINTS", "natural_play_samples": 0,
			"five_enemy": "Original dark_company resource explicitly describes a high-pressure functionality test, not a balance standard. Original Adapter/map/AI and four distinct actual permanent NORMAL members. Runtime HP500, force-turn and legal placement are controlled outside timing. Independent encounter has no linked Campaign result/autosave; the owned source Run remains separately valid. No Campaign encounter or formal resource is replaced.",
			"restore": "Byte-identical disposable copies of archived V1 Meta and strict RunStore generation. New Scene per sample in one process, normal animation and autosave=true. Full snapshot and both RNG equality checked before each actual resumed action. No independent-process-cold claim.",
			"source_index": "Old independent-fixtures JSON boss_phase index is not trusted; phase is read from strict validated typed RunStore payload.",
			"ui": "Pure detail selection, original real reward page redisplay after genuine Battle, actual window resize and controlled grid transform. Redisplay is not the original first result entrance; no player zoom/drag feature is added."},
		"restore_sources": restore_sources16e, "archived_source_sha256": source_hashes16e, "five_enemy_configuration": five_enemy_configuration16e,
		"observations": observations16, "frames": sampler16.rows if sampler16 != null else [], "completed_battles": completed16}
	if not report_path.is_empty(): Probe16.write_json(report_path, result)
	print(JSON.stringify({"passed": failures.is_empty(), "checks": checks, "failures": failures, "observations": observations16.size()}))

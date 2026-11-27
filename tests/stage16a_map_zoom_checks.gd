extends "res://tests/stage14b_campaign_restore_checks.gd"

const MapProbe16 = preload("res://tests/stage16a_probe_support.gd")
var map_sampler16: MapProbe16.FrameSampler
var map_frames16: Array[Dictionary] = []
var map_operations16: Array[Dictionary] = []
var hover_warp_mode16: String = "viewport"

var samples: int = 10
var skip_presentation: bool = false
var observations: Dictionary = {"scope": "ACTUAL_WINDOW_LAYOUT_AND_CONTROLLED_TRANSFORM_INPUT", "harness_version": "STAGE16A_MAP_LOGICAL_PHYSICAL_V3_HOVER_TRACE", "player_zoom_feature": false, "player_drag_feature": false, "windows": [], "transforms": [], "route_scroll": [], "route_clicks": [], "screenshots": []}


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--samples="): samples = maxi(1, int(argument.trim_prefix("--samples=")))
		if argument == "--animation=skip": skip_presentation = true
		if argument.begins_with("--hover-warp="): hover_warp_mode16 = argument.trim_prefix("--hover-warp=")
		if argument.begins_with("--report-dir=") and report_path.is_empty(): report_path = argument.trim_prefix("--report-dir=").path_join("checks.json")
	if report_path.is_empty(): print("Explicit --report or --report-dir is required"); quit(2); return
	check(hover_warp_mode16 in ["input", "viewport"], "Hover diagnostic selects one explicit warp coordinate API")
	observations["hover_warp_mode"] = hover_warp_mode16
	observations["hover_inputs"] = []
	DirAccess.make_dir_recursive_absolute(report_path.get_base_dir())
	map_sampler16 = MapProbe16.FrameSampler.new()
	root.add_child(map_sampler16)
	map_sampler16.watch_viewport(root, "root")
	for sample: int in samples:
		sandbox = report_path.get_base_dir().path_join("isolated-map-%03d" % sample)
		DirAccess.make_dir_recursive_absolute(sandbox)
		screen = _fresh()
		await _settle()
		check(screen.start_run(4242, screen.setup_ui.get_members()), "Map sample starts a real isolated campaign")
		await _settle()
		for dimensions: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800), Vector2i(1920, 1080)]:
			await _resize_window16(dimensions, "route", sample)
			await _route_scroll_input(sample, dimensions)
		await _resize_window16(Vector2i(1152, 648), "route_click_preparation", sample)
		var button: Button = screen.route_ui.node_buttons[screen.run_state.route_graph.layers[0][0]]
		screen.route_ui.route_scroll.ensure_control_visible(button)
		await _settle_layout()
		var point: Vector2 = button.get_global_rect().get_center()
		await _root_hover(point)
		var hovered: Control = root.gui_get_hovered_control()
		observations.route_clicks.append({"sample": sample, "node_id": button.get_meta("node_id"), "button_logical_position": _xy(button.get_global_rect().position), "button_logical_size": _xy(button.size), "center_logical_position": _xy(point), "disabled": button.disabled, "hovered": String(hovered.get_path()) if hovered != null else "", "root_visible_logical_size": _xy(root.get_visible_rect().size), "root_window_physical_pixels": _xy(root.size), "root_final_transform": str(root.get_final_transform()), "route_scroll": screen.route_ui.route_scroll.scroll_vertical, "route_tweens": screen.route_ui.active_tween_count()})
		check(not button.disabled and (hovered == button or button.is_ancestor_of(hovered)), "Route center input is verified against the actual GUI hit target")
		var click_trace: Dictionary = {"button_down": 0, "button_up": 0, "pressed": 0, "gui_events": []}
		button.button_down.connect(func() -> void: click_trace.button_down += 1)
		button.button_up.connect(func() -> void: click_trace.button_up += 1)
		button.pressed.connect(func() -> void: click_trace.pressed += 1)
		button.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton: click_trace.gui_events.append({"button": event.button_index, "pressed": event.pressed, "position": _xy(event.position)}))
		await _root_click(point)
		for wait_frame: int in 300:
			if is_instance_valid(screen.battle): break
			await process_frame
		check(is_instance_valid(screen.battle), "An actual campaign node center click enters Battle")
		observations.route_clicks.back()["input_trace"] = click_trace
		observations.route_clicks.back()["after_click_phase"] = screen.run_state.run_phase
		observations.route_clicks.back()["after_click_error"] = screen.validation_error
		if not is_instance_valid(screen.battle): await _dispose(); continue
		await _stable(screen.battle)
		for dimensions: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800), Vector2i(1920, 1080)]:
			await _resize_window16(dimensions, "battle", sample)
			await _window_and_transforms(sample, dimensions)
		await _dispose()
	map_sampler16.active = false
	map_frames16.assign(map_sampler16.rows)
	map_sampler16.free()
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Map input samples release all owned nodes")
	_write_result()


func _fresh() -> Node:
	var result: Node = CampaignScene.instantiate()
	result.sample_kind = "CONTROLLED_CAMPAIGN_FIXTURE"
	result.meta_save_path = sandbox.path_join("meta.json")
	result.run_save_path = sandbox.path_join("run")
	result.autosave_enabled = false
	result.animation_settings.skip_animations = skip_presentation
	result.animation_settings.headless_realtime = true
	root.add_child(result)
	map_sampler16.watch_viewport(result.battle_viewport, "battle")
	return result


func _route_scroll_input(sample: int, dimensions: Vector2i) -> void:
	var ui: Control = screen.route_ui
	var scroll: ScrollContainer = ui.route_scroll
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	var before: float = bar.value
	var scroll_started16: int = Time.get_ticks_usec()
	var dispatch_usec16: int = 0
	map_sampler16.label = "ROUTE_REAL_WHEEL/%dx%d/sample-%d" % [dimensions.x, dimensions.y, sample]
	var point: Vector2 = scroll.get_global_rect().get_center()
	await _root_hover(point)
	for repeat: int in 14:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_DOWN
		event.position = point
		event.global_position = point
		event.pressed = true
		var event_started16: int = Time.get_ticks_usec()
		root.push_input(event, true)
		dispatch_usec16 += Time.get_ticks_usec() - event_started16
		var release: InputEventMouseButton = event.duplicate() as InputEventMouseButton
		release.pressed = false
		event_started16 = Time.get_ticks_usec()
		root.push_input(release, true)
		dispatch_usec16 += Time.get_ticks_usec() - event_started16
		await process_frame
	await _settle()
	var has_overflow: bool = bar.max_value > bar.page + 1.0
	check(not has_overflow or bar.value > before, "Actual route mouse wheel scrolls overflowing rows")
	var hit_count: int = 0
	for id: String in ui.node_buttons:
		var route_button: Button = ui.node_buttons[id]
		var center: Vector2 = route_button.get_global_rect().get_center()
		if scroll.get_global_rect().has_point(center):
			await _root_hover(center)
			var hovered: Control = root.gui_get_hovered_control()
			if not route_button.disabled:
				check(hovered == route_button or route_button.is_ancestor_of(hovered), "Scrolled enabled route button center keeps its actual GUI target")
				hit_count += 1
	observations.route_scroll.append({"sample": sample, "requested_window_physical_pixels": _xy(dimensions), "actual_window_physical_pixels": _xy(root.size), "root_visible_logical_size": _xy(root.get_visible_rect().size), "before": before, "after": bar.value, "page": bar.page, "maximum": bar.max_value, "overflow": has_overflow, "enabled_center_hits": hit_count})
	map_operations16.append({"operation": "route_real_wheel_14_press_release_pairs", "sample": sample, "window_physical_pixels": _xy(root.size), "dispatch_callback_usec": dispatch_usec16, "end_to_end_usec": Time.get_ticks_usec() - scroll_started16, "end_to_end_includes": "real hover, 14 press/release pairs, frame waits, actual enabled button hover verification", "hardware_input_latency_measured": false})
	map_sampler16.label = "IDLE"
	if sample == 0: await _shot("route-scroll-%dx%d" % [dimensions.x, dimensions.y])
	scroll.scroll_vertical = 0
	await _settle()


func _window_and_transforms(sample: int, dimensions: Vector2i) -> void:
	var battle: Node = screen.battle
	var container: Control = screen.battle_container
	var viewport: SubViewport = screen.battle_viewport
	var render_container: SubViewportContainer = viewport.get_parent() as SubViewportContainer
	var grid: Node2D = battle.grid
	var actor: Node2D = battle.current_acting_unit
	check(is_instance_valid(actor) and battle.battle_state == battle.BattleState.PLAYER_UNIT_TURN, "Map inspection uses a real stable player turn")
	if not is_instance_valid(actor): return
	var logical_size: Vector2 = viewport.get_visible_rect().size
	var raster_scale: Vector2 = Vector2(viewport.size) / logical_size
	var viewport_screen: Transform2D = viewport.get_screen_transform()
	var output_scale: Vector2 = Vector2(viewport_screen.x.length(), viewport_screen.y.length())
	var output_pixels: Vector2 = logical_size * output_scale
	var battle_to_root: Transform2D = root.get_screen_transform().affine_inverse() * viewport_screen
	var wrapper_to_root: Transform2D = container.get_global_transform_with_canvas()
	var font: Font = battle.stats_label.get_theme_font("font")
	observations.windows.append({"sample": sample, "requested_window_physical_pixels": _xy(dimensions), "actual_window_physical_pixels": _xy(root.size), "root_visible_logical_size": _xy(root.get_visible_rect().size), "root_texture_physical_pixels": _xy(root.get_texture().get_size()), "logical_container_position": _xy(container.global_position), "logical_container_size": _xy(container.size), "render_container_position": _xy(render_container.global_position) if render_container != null else [], "render_container_size": _xy(render_container.size) if render_container != null else [], "render_container_scale": _xy(render_container.scale) if render_container != null else [], "subviewport_raster_pixels": _xy(viewport.size), "subviewport_visible_logical_size": _xy(logical_size), "subviewport_size_2d_override": _xy(viewport.size_2d_override), "subviewport_override_stretch": viewport.size_2d_override_stretch, "stretch": render_container.stretch if render_container != null else false, "stretch_shrink": render_container.stretch_shrink if render_container != null else 0, "logic_to_raster_scale": _xy(raster_scale), "logical_to_screen_pixel_scale": _xy(output_scale), "texture_output_physical_pixels": _xy(output_pixels), "texture_display_scale": _xy(output_pixels / Vector2(viewport.size)), "battle_to_root_transform": str(battle_to_root), "logical_container_to_root_transform": str(wrapper_to_root), "root_content_scale_mode": root.content_scale_mode, "root_content_scale_factor": root.content_scale_factor, "root_content_scale_size": _xy(root.content_scale_size), "render_container_texture_filter": render_container.texture_filter if render_container != null else -1, "viewport_default_filter": viewport.canvas_item_default_texture_filter, "font_resource": font.resource_path, "font_size": battle.stats_label.get_theme_font_size("font_size"), "grid_default_scale": _xy(grid.scale), "hex_draw_line_local_pixels": 1.5, "hex_line_antialias": true})
	check(viewport.size.x > 0 and viewport.size.y > 0 and raster_scale.x > 0.0 and raster_scale.y > 0.0, "Actual SubViewport has valid physical raster pixels and logical input scale")
	check(render_container != null and render_container.stretch and viewport.size == Vector2i(render_container.size / float(render_container.stretch_shrink)), "SubViewport raster pixels match the actual render container rather than assuming logical wrapper size")
	check(logical_size.is_equal_approx(Vector2(Vector2i(container.size))), "Battle layout remains in the same logical wrapper coordinate space")
	if viewport.size_2d_override != Vector2i.ZERO:
		check(viewport.size_2d_override_stretch and logical_size == Vector2(viewport.size_2d_override), "An explicit logical override uses the actual SubViewport stretch transform")
	for basis_point: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, logical_size]:
		check((battle_to_root * basis_point).is_equal_approx(wrapper_to_root * basis_point), "Actual viewport screen-transform chain preserves Battle logical positions in the root viewport")
	await _battle_click(grid.to_global(grid.hex_to_pixel(actor.hex_coordinate)))
	check(battle.selected_unit == actor, "Actual root event reaches the current unit through SubViewportContainer")
	var reachable: Array = battle.movement_range.duplicate()
	var attackable: Array = battle.attack_targets.duplicate()
	var target: Vector2i = actor.hex_coordinate
	if not reachable.is_empty(): target = reachable[0]
	var path: Array = grid.get_shortest_path(actor.hex_coordinate, target, actor.effective_move_range())
	var original_scale: Vector2 = grid.scale
	var original_position: Vector2 = grid.position
	var anchor_local: Vector2 = grid.hex_to_pixel(actor.hex_coordinate)
	var anchor: Vector2 = grid.to_global(anchor_local)
	for case: Dictionary in [{"label": "default", "factor": 1.0, "translation": Vector2.ZERO}, {"label": "minimum-controlled", "factor": 0.6, "translation": Vector2.ZERO}, {"label": "middle-controlled", "factor": 1.0, "translation": Vector2(9, -5)}, {"label": "maximum-controlled", "factor": 1.5, "translation": Vector2(9, -5)}]:
		grid.scale = original_scale * float(case.factor)
		grid.position = anchor - anchor_local * grid.scale + Vector2(case.translation)
		await _settle()
		var actor_point: Vector2 = grid.to_global(anchor_local)
		check(actor_point.is_equal_approx(anchor + Vector2(case.translation)), "Controlled transform preserves the chosen anchor plus explicit translation")
		var coordinate_hits: int = 0
		for coordinate: Vector2i in grid.cells:
			var point: Vector2 = grid.to_global(grid.hex_to_pixel(coordinate))
			check(grid.pixel_to_hex(grid.to_local(point)) == coordinate, "Every transformed grid center roundtrips to its original axial coordinate")
			coordinate_hits += 1
		await _battle_click(actor_point)
		check(battle.selected_unit == actor, "Unit center click remains correct after controlled grid transform")
		await _battle_hover(grid.to_global(grid.hex_to_pixel(target)))
		check(battle.hovered_hex == target, "Actual transformed mouse motion maps to the intended hex")
		check(battle.movement_range == reachable and battle.attack_targets == attackable and grid.get_shortest_path(actor.hex_coordinate, target, actor.effective_move_range()) == path, "Controlled visual scale/translation changes neither movement, attack range nor path")
		observations.transforms.append({"sample": sample, "window_physical_pixels": _xy(root.size), "label": case.label, "kind": "TEST_ONLY_GRID_TRANSFORM_NOT_PLAYER_ZOOM", "factor": case.factor, "grid_scale": _xy(grid.scale), "grid_position": _xy(grid.position), "anchor_logical_position": _xy(actor_point), "mapped_hex": _xy(battle.hovered_hex), "expected_target_hex": _xy(target), "hover_trace_index": observations.hover_inputs.size() - 1, "grid_center_hits": coordinate_hits, "reachable_count": reachable.size(), "path_steps": path.size(), "raster_border_pixels": 1.5 * grid.scale.x * raster_scale.x, "output_border_physical_pixels": 1.5 * grid.scale.x * output_scale.x})
		# Exclude image readback and file writing from stable render frame samples.
		for warm_frame16: int in 8: await process_frame
		map_sampler16.label = "BATTLE_STABLE/%dx%d/%s/sample-%d" % [dimensions.x, dimensions.y, case.label, sample]
		for measured_frame16: int in 60: await process_frame
		map_sampler16.label = "IDLE"
		if sample == 0: await _shot("battle-%dx%d-%s" % [dimensions.x, dimensions.y, case.label])
		if dimensions == Vector2i(1920, 1080) and case.label == "maximum-controlled" and target != actor.hex_coordinate:
			var ap_before: int = actor.ap
			await _battle_click(grid.to_global(grid.hex_to_pixel(target)))
			await _stable(battle)
			check(actor.hex_coordinate == target and actor.ap == ap_before - 1, "Actual empty-cell click at the maximum controlled transform moves to that axial hex and spends exactly one AP")
			observations["actual_moves"] = observations.get("actual_moves", [])
			observations.actual_moves.append({"sample": sample, "target": _xy(target), "actual_hex": _xy(actor.hex_coordinate), "ap_before": ap_before, "ap_after": actor.ap, "transform_factor": case.factor})
	grid.scale = original_scale
	grid.position = original_position
	await _settle()


func _battle_click(point: Vector2) -> void:
	await _root_click(_battle_point_in_root(point))


func _battle_hover(point: Vector2) -> void:
	await _root_hover(_battle_point_in_root(point))


func _battle_point_in_root(point: Vector2) -> Vector2:
	return root.get_screen_transform().affine_inverse() * screen.battle_viewport.get_screen_transform() * point


func _root_hover(point: Vector2) -> void:
	var expected_pixels: Vector2 = root.get_screen_transform() * point
	var trace: Dictionary = {"requested_root_logical": _xy(point), "expected_focused_window_physical": _xy(expected_pixels), "warp_api": hover_warp_mode16, "warp_call_argument": _xy(point), "expected_low_level_input_warp_argument": _xy(expected_pixels if hover_warp_mode16 == "viewport" else point), "window_physical_pixels": _xy(root.size), "root_screen_transform": str(root.get_screen_transform()), "snapshots": [_hover_snapshot16("before_warp")]}
	if is_instance_valid(screen) and is_instance_valid(screen.battle):
		var battle_expected: Vector2 = screen.battle_viewport.get_screen_transform().affine_inverse() * root.get_screen_transform() * point
		trace["expected_battle_logical"] = _xy(battle_expected)
		trace["expected_grid_hex"] = _xy(screen.battle.grid.pixel_to_hex(screen.battle.grid.to_local(battle_expected)))
	if DisplayServer.get_name() != "headless":
		if hover_warp_mode16 == "viewport": root.warp_mouse(point)
		else: Input.warp_mouse(point)
	trace.snapshots.append(_hover_snapshot16("immediately_after_warp"))
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	root.push_input(event, true)
	trace.snapshots.append(_hover_snapshot16("immediately_after_synthetic_1"))
	await process_frame
	trace.snapshots.append(_hover_snapshot16("after_process_frame_1"))
	root.push_input(event, true)
	trace.snapshots.append(_hover_snapshot16("immediately_after_synthetic_2"))
	await process_frame
	trace.snapshots.append(_hover_snapshot16("after_process_frame_2"))
	observations.hover_inputs.append(trace)


func _hover_snapshot16(stage: String) -> Dictionary:
	var row: Dictionary = {"stage": stage, "ticks_usec": Time.get_ticks_usec(), "process_frame": Engine.get_process_frames(), "root_mouse_logical": _xy(root.get_mouse_position()), "os_mouse_global_physical": _xy(DisplayServer.mouse_get_position()) if DisplayServer.get_name() != "headless" else [], "window_position": _xy(root.position)}
	if is_instance_valid(screen) and is_instance_valid(screen.battle):
		row["battle_mouse_logical"] = _xy(screen.battle_viewport.get_mouse_position())
		row["battle_hovered_hex"] = _xy(screen.battle.hovered_hex)
		row["battle_hover_active"] = screen.battle.hover_active
	return row


func _root_click(point: Vector2) -> void:
	var started16: int = Time.get_ticks_usec()
	var dispatch_usec16: int = 0
	var previous_label16: String = map_sampler16.label
	map_sampler16.label = "MAP_ACTUAL_ROOT_CLICK"
	await _root_hover(point)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		var event_started16: int = Time.get_ticks_usec()
		root.push_input(event, true)
		dispatch_usec16 += Time.get_ticks_usec() - event_started16
		await process_frame
	await _settle()
	map_operations16.append({"operation": "actual_root_left_press_release", "root_logical_point": _xy(point), "window_physical_pixels": _xy(root.size), "dispatch_callback_usec": dispatch_usec16, "end_to_end_usec": Time.get_ticks_usec() - started16, "end_to_end_includes": "hover 2 frames, press/release frame waits, 5 settle frames; no animation completion claim", "hardware_input_latency_measured": false})
	map_sampler16.label = previous_label16


func _shot(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var path: String = report_path.get_base_dir().path_join(label + ".png")
	check(image.get_size() == root.size and image.save_png(path) == OK, "PNG stores actual root render pixels: " + label)
	observations.screenshots.append({"path": path, "pixels": _xy(image.get_size())})


func _dispose() -> void:
	if is_instance_valid(screen): screen.shutdown(); screen.free(); screen = null
	await _settle()


func _settle_layout() -> void:
	for frame: int in 20: await process_frame
	for frame: int in 300:
		if not is_instance_valid(screen) or screen.route_ui.active_tween_count() == 0: break
		await process_frame


func _resize_window16(dimensions: Vector2i, phase: String, sample: int) -> void:
	map_sampler16.label = "WINDOW_RESIZE/%s/%dx%d/sample-%d" % [phase, dimensions.x, dimensions.y, sample]
	var previous: Vector2i = root.size
	var started: int = Time.get_ticks_usec()
	root.size = dimensions
	var dispatch_usec: int = Time.get_ticks_usec() - started
	await _settle_layout()
	map_operations16.append({"operation": "actual_window_resize", "phase": phase, "sample": sample, "before_physical_pixels": _xy(previous), "requested_physical_pixels": _xy(dimensions), "actual_physical_pixels": _xy(root.size), "size_setter_usec": dispatch_usec, "end_to_end_usec": Time.get_ticks_usec() - started, "end_to_end_includes": "20 frames and actual route tween drain; layout and input checked separately"})
	map_sampler16.label = "IDLE"


func _xy(value: Variant) -> Array:
	return [value.x, value.y]


func _write_result() -> void:
	var result: Dictionary = {"passed": failures.is_empty(), "complete": true, "checks": checks, "failures": failures, "samples": samples, "observations": observations, "operations": map_operations16, "frames": map_frames16, "frame_sampling": {"stable_frames_per_transform": 60, "warmup_frames_per_transform": 8, "stable_label_prefix": "BATTLE_STABLE/", "idle_label_contains_screenshot_readback_and_file_io": true, "headless_render_fps_is_not_display_fps": true, "controlled_transforms_are_test_only": true}}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(result, "\t", false)); file.close()
	else: check(false, "Cannot write Stage16A map report")
	print(JSON.stringify({"passed": failures.is_empty(), "checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)

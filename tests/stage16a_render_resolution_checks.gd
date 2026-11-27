extends "res://tests/stage16a_map_zoom_checks.gd"


func _window_and_transforms(sample: int, dimensions: Vector2i) -> void:
	_assert_native_resolution16("before actual input " + str(dimensions))
	await super._window_and_transforms(sample, dimensions)
	_assert_native_resolution16("after actual input " + str(dimensions))


func _assert_native_resolution16(label: String) -> void:
	var wrapper: Control = screen.battle_container
	var viewport: SubViewport = screen.battle_viewport
	var renderer: SubViewportContainer = viewport.get_parent() as SubViewportContainer
	var logical: Vector2i = Vector2i(wrapper.size)
	var stretch: Transform2D = root.get_stretch_transform()
	var density := Vector2(stretch.x.length(), stretch.y.length())
	var pixels := Vector2i(maxi(2, ceili(logical.x * density.x)), maxi(2, ceili(logical.y * density.y)))
	check(not wrapper is SubViewportContainer and renderer != null and renderer.get_parent() == wrapper, "Native render container remains inside the original logical Control wrapper: " + label)
	check(wrapper.scale.is_equal_approx(Vector2.ONE), "VBox layout retains an unscaled logical Battle wrapper: " + label)
	check(viewport.size_2d_override == logical and viewport.size_2d_override_stretch, "Battle logical extent explicitly remains the original wrapper size: " + label)
	check(viewport.size == pixels, "Battle raster extent matches actual root stretch pixel density: " + label)
	if renderer != null:
		check(renderer.stretch and renderer.stretch_shrink == 1 and Vector2i(renderer.size) == pixels, "Stretch container owns the native raster size without shrink: " + label)
		check((renderer.size * renderer.scale).is_equal_approx(Vector2(logical)), "Inverse display scale exactly covers the original logical extent: " + label)
	var logical_to_root: Transform2D = root.get_screen_transform().affine_inverse() * viewport.get_screen_transform()
	for point: Vector2 in [Vector2.ZERO, Vector2(17, 29), Vector2(logical)]:
		check((logical_to_root * point).is_equal_approx(wrapper.get_global_transform_with_canvas() * point), "Native raster compensation preserves the complete logical input transform: " + label)


func _dispose() -> void:
	if is_instance_valid(screen) and is_instance_valid(screen.battle):
		check(screen.save_checkpoint(), "Native-resolution Battle saves through the unchanged formal checkpoint service")
		var snapshot_before: Dictionary = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle))
		await _reopen()
		check(screen.continue_saved_run(), "Fresh controller restores the same native-resolution Battle")
		await _settle_layout()
		if is_instance_valid(screen.battle):
			await _stable(screen.battle)
			_assert_native_resolution16("restored Battle")
			check(Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle)) == snapshot_before, "Native render allocation and restore leave all Battle and Run business values unchanged")
			var actor: Node2D = screen.battle.current_acting_unit
			check(is_instance_valid(actor), "Restored native-resolution Battle has an actual acting unit")
			if is_instance_valid(actor):
				await _battle_click(screen.battle.grid.to_global(screen.battle.grid.hex_to_pixel(actor.hex_coordinate)))
				check(screen.battle.selected_unit == actor, "Actual root click selects the same unit after native-resolution Battle restore")
	await super._dispose()

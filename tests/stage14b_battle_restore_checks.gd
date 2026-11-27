extends "res://tests/stage14b_save_contract_checks.gd"

const Setup = preload("res://run/battle_setup_data.gd")
const Adapter = preload("res://run/run_battle_adapter.gd")
const BattleSnapshot = preload("res://run/battle_save_snapshot.gd")
const Restore = preload("res://run/battle_restore_adapter.gd")
const BattleValidator = preload("res://run/battle_save_validator.gd")


func _run() -> void:
	root.size = Vector2i(1152, 648)
	var state: RefCounted = Fixture.make_state(4242)
	check(state.select_route_node(state.route_graph.layers[0][0]), "Enter a real campaign battle node")
	var prepared := Adapter.prepare(Setup.from_state(state))
	check(prepared.error.is_empty(), "Prepare real battle")
	if prepared.battle == null: _finish(); return
	var original: Node = prepared.battle
	original.animations_enabled = false
	original.enemy_turn_delay = 0.001
	root.add_child(original)
	check(state.transition_to(state.RunPhase.IN_BATTLE), "Run enters IN_BATTLE")
	await _stable(original)
	var data := BattleSnapshot.capture(original)
	check(not data.is_empty(), "Actual player stable checkpoint captured")
	if data.is_empty(): original.shutdown(); original.free(); _finish(); return
	var error := BattleValidator.validate(data, state)
	check(error.is_empty(), "Actual Battle snapshot validates: " + error)
	if not error.is_empty(): original.shutdown(); original.free(); _finish(); return
	var codec := Codec.new()
	var disk: Dictionary = codec.decode(JSON.parse_string(JSON.stringify(codec.encode(data))))
	check(codec.error_message.is_empty() and disk == data, "Battle state survives JSON without precision or identity loss")
	var restored: Node = Restore.prepare_unchecked(disk)
	restored.animations_enabled = false
	restored.enemy_turn_delay = 0.001
	root.add_child(restored)
	await process_frame
	var after := BattleSnapshot.capture(restored)
	check(after == data, "Battle restore equals original business snapshot")
	if after != data:
		for key: String in data:
			if after.get(key) != data[key]: print("DIFFERENCE: ", key, " BEFORE=", data[key], " AFTER=", after.get(key))
	check(restored._initiative_rng.state == original._initiative_rng.state and restored.deck._rng.state == original.deck._rng.state, "Restoration consumes neither initiative nor deck RNG")
	check(restored.deck.validate_deck_integrity(), "All physical cards present exactly once")
	var bad: Dictionary = data.duplicate(true)
	bad.deck.piles.hand.append(bad.deck.piles.draw_pile[0])
	check(not BattleValidator.validate(bad, state).is_empty(), "Duplicate physical card rejected before scene construction")
	bad = data.duplicate(true)
	bad.units[1].state.hex_coordinate = bad.units[0].state.hex_coordinate
	check(not BattleValidator.validate(bad, state).is_empty(), "Duplicate occupancy rejected before scene construction")
	bad = data.duplicate(true); bad.current_actor_id = "MISSING"
	check(not BattleValidator.validate(bad, state).is_empty(), "Missing actor rejected before scene construction")
	bad = data.duplicate(true)
	for index: int in range(bad.initiative.size() - 1, -1, -1):
		if bad.initiative[index].unit_id != bad.current_actor_id:
			bad.initiative.remove_at(index); break
	check(not BattleValidator.validate(bad, state).is_empty(), "Missing living initiative participant rejected")
	original.shutdown(); original.free()
	restored.shutdown(); restored.free()
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Battle restore cleanup has no orphan nodes")
	_finish()


func _stable(battle: Node) -> void:
	for iteration: int in 1000:
		await process_frame
		if BattleSnapshot.safe_error(battle).is_empty(): return


func _finish() -> void:
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "scope": "REAL_BATTLE_CHECKPOINT_ROUNDTRIP"}
	if not report_path.is_empty():
		var file := FileAccess.open(report_path, FileAccess.WRITE)
		if file != null: file.store_string(JSON.stringify(result, "\t")); file.close()
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)

extends "res://tests/stage14b_battle_restore_checks.gd"

const IndividualFixture = preload("res://tests/normal_individual_run_checks.gd")


func _run() -> void:
	root.size = Vector2i(1152, 648)
	var state: RefCounted = IndividualFixture.make_individual_state()
	check(state.select_route_node(state.route_graph.layers[0][0]), "Enter actual individual Campaign battle")
	var setup := Setup.from_state(state)
	var prepared := Adapter.prepare(setup)
	check(prepared.error.is_empty(), "Prepare individual Battle: " + prepared.error)
	if prepared.battle == null: _finish(); return
	var original: Node = prepared.battle
	original.animations_enabled = false
	original.enemy_turn_delay = 0.001
	root.add_child(original)
	check(state.transition_to(state.RunPhase.IN_BATTLE), "Individual Run enters Battle")
	await _stable(original)
	for member: RefCounted in state.party_members:
		var actor: Node = original.grid.get_node(NodePath(member.run_member_id))
		check(actor.max_hp == member.stats_snapshot.max_hp and actor.attack_power == member.stats_snapshot.attack_power and actor.agility == member.stats_snapshot.agility and actor.spell_power == member.stats_snapshot.spell_power and actor.composure == member.stats_snapshot.composure, "Battle uses all five true fixed individual stats")
		check(actor.get_meta("persistent_dog_snapshot") == member.persistent_dog_snapshot, "Battle carries visibility metadata without changing actual combat stats")
	var data := BattleSnapshot.capture(original)
	check(data.get("version") == (4 if setup.layout_snapshot.layout_version == 2 else BattleSnapshot.LAYOUT_VERSION) and data.get("map_layout") == setup.layout_snapshot, "Individual Battle uses the current schema and exact frozen map layout")
	var error := BattleValidator.validate(data, state)
	check(error.is_empty(), "Actual individual Battle checkpoint validates: " + error)
	if not error.is_empty(): original.shutdown(); original.free(); _finish(); return
	var codec := Codec.new()
	var disk: Dictionary = codec.decode(JSON.parse_string(JSON.stringify(codec.encode(data))))
	var restored: Node = Restore.prepare_unchecked(disk)
	restored.animations_enabled = false
	restored.enemy_turn_delay = 0.001
	root.add_child(restored)
	await process_frame
	check(BattleSnapshot.capture(restored) == data, "Battle identity, true stats, hidden stats and RNG restore exactly")
	check(restored._initiative_rng.state == original._initiative_rng.state and restored.deck._rng.state == original.deck._rng.state, "Restore consumes no combat or deck random draw")
	var bad := data.duplicate(true)
	for row: Dictionary in bad.units:
		if row.kind == "PLAYER": row.state.spell_power += 1; break
	check(not BattleValidator.validate(bad, state).is_empty(), "Altered hidden combat attribute rejected before restore")
	bad = data.duplicate(true)
	for row: Dictionary in bad.units:
		if row.kind == "PLAYER": row.persistent_dog_snapshot.persistent_dog_id = "DOG_WRONG"; break
	check(not BattleValidator.validate(bad, state).is_empty(), "Altered permanent battle identity rejected")
	original.shutdown(); original.free(); restored.shutdown(); restored.free()
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Individual Battle roundtrip cleanup leaves no orphan nodes")
	_finish()

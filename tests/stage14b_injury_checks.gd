extends "res://tests/stage14b_full_campaign_restore_checks.gd"

const Injuries = preload("res://run/run_injury_state.gd")
const Migration = preload("res://run/run_save_migration.gd")
const Rest = preload("res://run/run_rest_model.gd")
const Shop = preload("res://run/run_shop_model.gd")
const Event = preload("res://run/run_event_model.gd")


func _run() -> void:
	_pure_rules()
	_rooms()
	_migration()
	await _real_battle()
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Injury lifecycle leaves no orphan nodes")
	_finish()


func _pure_rules() -> void:
	for iteration: int in 100:
		var state: RefCounted = Fixture.make_state(iteration)
		state.survival_rules_version = 1
		var member: RefCounted = state.party_members[0]
		var template: Resource = state.NormalCatalog.get_character(member.template_id)
		var base_move: int = template.move_range
		member.current_hp = 1
		check(not Injuries.settle(member, "BATTLE-A", 1).is_empty(), "Low HP survivor acquires deterministic injury")
		var snapshot: Dictionary = member.export_data()
		check(Injuries.settle(member, "BATTLE-A", 1).is_empty() and member.export_data() == snapshot, "Same battle cannot evaluate injury twice")
		check(Injuries.effective_move(base_move, member.injuries) < base_move and Injuries.effective_move(1, member.injuries) == 1, "Injury reduces movement within legal lower bound")
		Injuries.settle(member, "BATTLE-B", 1)
		check(member.injuries.size() == 1 and Injuries.validate(member.injuries).is_empty(), "Repeated low health cannot stack past injury cap")
		check(not Injuries.treat(member, "CAMP:ONE").is_empty() and Injuries.active(member).is_empty(), "Treatment clears active penalty and retains historical injury")
		var treated: Dictionary = member.export_data()
		check(Injuries.treat(member, "CAMP:ONE").is_empty() and member.export_data() == treated, "Treatment receipt is idempotent")
		check(Injuries.effective_move(base_move, member.injuries) == base_move and template.move_range == base_move, "Recovery restores effective movement without modifying template")
		member.current_hp = template.max_hp
		check(Injuries.settle(member, "HEALTHY", 2).is_empty(), "Healthy survivor receives no injury")
		member.current_hp = 1; member.is_active = false
		check(Injuries.settle(member, "DISMISSED", 2).is_empty(), "Dismissed member does not receive future battle injury")
		member.is_active = true; member.is_alive = false; member.current_hp = 0
		check(Injuries.settle(member, "DEAD", 2).is_empty() and Injuries.treat(member, "REVIVE").is_empty(), "Injury treatment cannot revive dead member")
	var state: RefCounted = Fixture.make_state(42)
	state.survival_rules_version = 1
	var member: RefCounted = state.party_members[0]
	member.current_hp = 3
	Injuries.settle(member, "LIGHT", 1)
	check(Injuries.active(member).severity == 1, "25 percent HP gives light injury")
	member.current_hp = 1
	Injuries.settle(member, "SEVERE", 1)
	check(Injuries.active(member).severity == 2, "10 percent HP worsens injury once")
	var before: Array = member.injuries.duplicate(true)
	Fixture.clear_data_fixture(state)
	check(Fixture.Progression.complete_chapter(state) and Fixture.Progression.continue_chapter(state), "Controlled chapter boundary uses original progression service")
	check(member.injuries == before and state.party_members[1].injuries.is_empty(), "Cross-chapter state persists without spreading injury to another member")


func _room_state(kind: int, seed_value: int = 4242) -> RefCounted:
	var state: RefCounted = Fixture.make_state(seed_value)
	state.survival_rules_version = 1
	var target: String = ""
	for id: String in state.route_graph.nodes:
		if state.route_graph.get_node(id).node_type == kind: target = id; break
	var helper := preload("res://tests/stage14b_transaction_restore_checks.gd").new()
	var path: Array[String] = []
	for id: String in state.route_graph.layers[0]:
		path = helper._path_to(state.route_graph, id, target)
		if not path.is_empty(): break
	helper.free()
	for id: String in path:
		check(state.select_route_node(id), "Controlled room fixture follows existing graph edge")
		if id != target:
			state.route_graph.complete_current_node()
			state.run_phase = state.RunPhase.ROUTE_SELECTION
	return state


func _rooms() -> void:
	var state := _room_state(1)
	var member: RefCounted = state.party_members[0]
	member.current_hp = 1; Injuries.settle(member, "CAMP_FIXTURE", 1)
	var rest := Rest.new(state)
	check(rest.begin_node() and rest.select_member(member.run_member_id), "Camp selects injured active member")
	var supply: Dictionary = state.supply.export_data()
	check(rest.choose_option("INJURY_CARE") and not rest.choose_option("INJURY_CARE"), "Camp treatment commits only once")
	check(Injuries.active(member).is_empty() and member.current_hp == 1 and state.supply.export_data() == supply, "Camp treatment does not also grant HP or food")
	check(not rest.choose_option("HEAL_SINGLE") and not rest.choose_option("FORAGE"), "Treatment consumes camp's one action")
	state = _room_state(6); member = state.party_members[0]
	member.current_hp = 1; Injuries.settle(member, "SHOP_FIXTURE", 1)
	state.supply.grant("TEST", "CONTROLLED", 0, 10)
	var shop := Shop.new(state)
	check(shop.begin_node() and shop.select_member(member.run_member_id), "Shop selects injured member")
	check(shop.choose_product("INJURY_CARE") and not Injuries.active(member).is_empty() and state.supply.currency == 10, "Shop quote does not treat or charge")
	check(shop.cancel() and state.supply.currency == 10, "Cancel medical service retains money and injury")
	check(shop.choose_product("INJURY_CARE") and shop.confirm() and not shop.confirm(), "Confirmed injury service commits once")
	check(state.supply.currency == 7 and member.current_hp == 1 and Injuries.active(member).is_empty(), "Shop charges three currency and treats only injury")
	var found: bool = false
	for seed_value: int in 30:
		state = _room_state(5, seed_value)
		var event := Event.new(state)
		if not event.begin_node(): continue
		if not event.get_offer().choices.any(func(choice: Dictionary) -> bool: return choice.id == "INJURY_CARE"): continue
		member = state.party_members[0]
		member.current_hp = 1; Injuries.settle(member, "EVENT_FIXTURE", 1)
		check(event.select_member(member.run_member_id), "Medical event selects injured member")
		check(event.choose("INJURY_CARE") and not event.choose("INJURY_CARE"), "Medical event treatment is once-only")
		check(member.current_hp == 1 and Injuries.active(member).is_empty(), "Medical event trades HP recovery for persistent injury recovery")
		found = true; break
	check(found, "Existing generated medical event offers reachable treatment")


func _migration() -> void:
	var legacy: Dictionary = make_snapshot(Fixture.make_state(42))
	legacy.run_save_version = 1
	legacy.run.state.erase("survival_rules_version")
	for member: Dictionary in legacy.run.members:
		for field: String in ["injuries", "injury_battle_ids", "injury_history"]: member.erase(field)
	var migrated := Migration.upgrade(legacy)
	check(migrated.run_save_version == Snapshot.RUN_SAVE_VERSION and Validator.validate(migrated).is_empty(), "Old Gate2 snapshot migrates to valid injury-capable schema")
	check(Migration.upgrade(migrated) == migrated and not legacy.run.state.has("survival_rules_version"), "Migration is idempotent and does not mutate source")
	var invalid: Dictionary = migrated.duplicate(true)
	invalid.run.members[0].injuries.append({"injury_id": "INVALID"})
	check(not Validator.validate(invalid).is_empty(), "Malformed injury rejected before battle creation")


func _real_battle() -> void:
	sandbox = report_path.get_base_dir().path_join("real-battle")
	DirAccess.make_dir_recursive_absolute(sandbox)
	screen = _fresh()
	var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
	preset.starting_skill_loadouts = [["heavy_blow", "arcane_bolt", ""], ["mend", "calm_rally", ""]]
	screen.builds.save_preset(preset); screen._refresh_build_setup()
	check(screen.start_run(42, screen.setup_ui.get_members()) and screen.run_state.survival_rules_version >= 2, "Formal new Campaign enables injury rules")
	var helper := CampaignFixture.new()
	var route: Array[String] = []
	for id: String in screen.run_state.route_graph.layers[0]:
		route = helper.path(screen.run_state.route_graph, id, false)
		if not route.is_empty(): break
	await helper.visit(self, screen, route[0])
	ForceTurn.new().force_turn(screen.battle, screen.battle.player_units[0])
	var actor: Node = screen.battle.player_units[0]
	actor.take_damage(actor.hp - 1)
	await helper.battle(self, screen)
	var member: RefCounted = screen.run_state.party_members[0]
	check(member.current_hp == 1 and not Injuries.active(member).is_empty(), "Real completed battle creates injury from surviving HP")
	check(await _checkpoint(), "Injury and receipts survive full controller storage restoration")
	await helper.visit(self, screen, route[1])
	await helper.utility(self, screen, screen.run_state.route_graph.get_node(route[1]), false, false)
	await helper.visit(self, screen, route[2])
	ForceTurn.new().force_turn(screen.battle, screen.battle.player_units[0])
	await _stable(screen.battle)
	actor = screen.battle.player_units[0]
	check(actor.move_range_per_ap == 1 and actor.character_data.move_range == 2, "Next real battle applies leg penalty without altering formal template")
	screen.battle.handle_hex_click(actor.hex_coordinate)
	check(screen.battle.movement_range == screen.battle.grid.get_movement_range(actor.hex_coordinate, 1), "Actual movement target range uses injured movement allowance")
	actor.statuses.apply("rooted")
	screen.battle.handle_hex_click(actor.hex_coordinate)
	check(screen.battle.movement_range.is_empty(), "Persistent injury remains compatible with rooted status")
	actor.statuses.remove("rooted")
	check(await _checkpoint(), "Injured battle checkpoint restores exact effective attributes")
	screen.shutdown(); screen.free(); screen = null

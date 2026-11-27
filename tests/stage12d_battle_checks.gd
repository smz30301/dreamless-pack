extends Resource

const State = preload("res://run/run_state.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Setup = preload("res://run/battle_setup_data.gd")
const Adapter = preload("res://run/run_battle_adapter.gd")
const Maps = preload("res://battlefields/battlefield_manager.gd")
const Encounters = preload("res://encounters/encounter_manager.gd")
const Spawns = preload("res://encounters/player_spawn_resolver.gd")
const EnemySpawns = preload("res://encounters/formation_spawn_resolver.gd")
const Helpers = preload("res://tests/stage12a_result_checks.gd")
const RecruitChecks = preload("res://tests/stage12d_recruit_checks.gd")
const RecruitModel = preload("res://run/run_recruitment_model.gd")
const Persistence = preload("res://run/run_persistence.gd")
const Metrics = preload("res://run/run_diagnostics.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Player = preload("res://scripts/test_unit.gd")
const Effects = preload("res://combat/combat_effect_resolver.gd")
const Effect = preload("res://combat/combat_effect_data.gd")

var suite: Variant
var helpers: Resource
var fixture_state: State
var created: int = 0
var released: int = 0


func cleanup() -> void:
	if is_instance_valid(suite.run_screen):
		suite.run_screen.shutdown()
		suite.run_screen.free()
		suite.run_screen = null
	if is_instance_valid(suite.battle):
		suite.battle.shutdown()
		suite.battle.free()
		released += 1
	suite.battle = null
	await suite.process_frame
	await suite.process_frame


func party(count: int) -> Array[Member]:
	var members: Array[Member] = []
	var templates: Array[String] = ["DOG_A", "DOG_B", "POODLE", "CORGI"]
	var skills: Array = [["bodyguard", "battering_ram", "interpose"], ["mark_prey", "rescue_step", "inspire"], ["phase_exchange", "fortifying_hymn", "shared_burden"], ["backstab", "mend", "guard_breaker"]]
	for index: int in count:
		var ids: Array[String] = []
		ids.assign(skills[index].slice(0, 2))
		var member := Member.create_for_setup("RUN_DOG_%d" % (index + 1), templates[index], ids, "field_medic" if index == 2 else "thick_fur")
		member.active_skill_ids[2] = skills[index][2]
		members.append(member)
	return members


func encounter_on(map: Resource) -> Resource:
	var encounter: Resource = Encounters.ENCOUNTERS[0].duplicate(true)
	encounter.battlefield_id = map.battlefield_id
	if map.layout_mode == 0:
		for index: int in encounter.enemy_spawns.size():
			encounter.enemy_spawns[index].spawn_coordinate = map.default_spawns["Enemy" + String.chr(65 + index)]
	return encounter


func fresh(count: int = 4, mode: String = "skip", map: Resource = Maps.MAPS[0]) -> Variant:
	await cleanup()
	fixture_state = State.new(42)
	fixture_state.route_profile = preload("res://run/run_route_profile.gd").ROUTE_PROFILE_RECRUITMENT_V2
	fixture_state.party_members = party(count)
	fixture_state.route_definition = fixture_state.route_definition.duplicate(true)
	fixture_state.route_definition.battle_nodes[0] = Encounters.ENCOUNTERS[0].encounter_id
	var setup: Setup = Setup.from_state(fixture_state) as Setup
	var prepared := Adapter.prepare(setup)
	suite.check(prepared.error.is_empty() and is_instance_valid(prepared.battle), "Formal Run adapter prepares " + str(count) + " independent players")
	if not is_instance_valid(prepared.battle): return null
	var battle: Variant = prepared.battle
	var encounter: Resource = encounter_on(map)
	var resolved := Spawns.resolve(map, encounter, count)
	suite.check(resolved.error.is_empty(), "Controlled cloned Encounter resolves players on " + map.battlefield_id)
	battle.encounter_data = encounter
	battle.encounter_map_override = map
	battle.get_node("HexGrid").battlefield_data = map
	var index: int = 0
	for child: Node in battle.get_node("HexGrid").get_children():
		if child is Player:
			child.hex_coordinate = resolved.positions[index]
			index += 1
	battle.enemy_turn_delay = 60.0
	battle.animation_settings.skip_animations = mode == "skip"
	battle.animation_settings.speed = 1.0 if mode == "skip" else float(mode)
	battle.animation_settings.headless_realtime = true
	suite.battle = battle
	suite.root.add_child(battle)
	suite.current_scene = battle
	suite.dogs.assign(battle.player_units)
	suite.enemies.assign(battle.enemy_units)
	created += 1
	await suite.process_frame
	await suite.process_frame
	await battle.presentation.drain()
	return battle


func place(battle: Variant, actor: Node2D, hex: Vector2i) -> void:
	actor.hex_coordinate = hex
	actor.position = battle.grid.hex_to_pixel(hex)
	battle.grid.set_occupied(hex, true)


func cluster(battle: Variant) -> void:
	for hex: Vector2i in battle.grid.cells: battle.grid.set_occupied(hex, false)
	var positions: Array[Vector2i] = [Vector2i(2, 2), Vector2i(2, 3), Vector2i(1, 3), Vector2i(1, 2)]
	for index: int in battle.player_units.size():
		place(battle, battle.player_units[index], positions[index])
		battle.player_units[index].hp = battle.player_units[index].max_hp - 3
		battle.player_units[index].stress = 2
	for index: int in battle.enemy_units.size():
		place(battle, battle.enemy_units[index], Vector2i(6 + index, 0))
	battle.presentation.record_event_history = true
	battle.presentation.event_history.clear()


func drain(battle: Variant) -> void:
	await battle.presentation.drain()
	await suite.process_frame
	await suite.process_frame
	suite.check(not battle.presentation_busy() and battle.unit_animator.active_proxy_count() == 0 and battle.card_animator.active_proxy_count() == 0 and battle.feedback_animator.active_feedback_count() == 0, "Four-dog visual queue releases every proxy, feedback and input lock")


func cast(battle: Variant, actor: Node2D, id: String, target: Node2D) -> void:
	helpers.force_turn(battle, actor)
	await suite.process_frame
	battle.select_skill(Skills.get_skill(id))
	suite.check(battle.selected_skill == Skills.get_skill(id) and battle.get_valid_skill_targets(Skills.get_skill(id)).has(target.hex_coordinate), "Four-dog equipped skill selects a legal target: " + id)
	await suite.click_hex(target.hex_coordinate)
	if id == "rescue_step":
		var destinations: Array = battle.get_rescue_destinations()
		suite.check(not destinations.is_empty(), "Rescue Step has a legal second-stage destination with four occupied allies")
		if not destinations.is_empty(): await suite.click_hex(destinations[0])
	if battle.presentation_busy():
		var ap: int = actor.ap
		var serial: int = battle.turn_serial
		battle._on_end_turn_pressed()
		suite.check(actor.ap == ap and battle.turn_serial == serial and not battle._can_player_act(), "Four-dog skill presentation keeps the existing input lock")
	await drain(battle)
	suite.check(actor.skill_cooldowns.has(id), "Successful skill starts only its owner's cooldown: " + id)


func run(test_suite: Variant) -> void:
	suite = test_suite
	helpers = Helpers.new()
	helpers.suite = suite
	await spawn_checks()
	await skill_checks()
	await linked_effect_checks()
	await card_and_enemy_checks()
	await death_checks()
	await cleanup()
	suite.check(created == released, "Every four-dog fixture Battle is explicitly released")
	suite.ecosystem_observations["four_dog_battle"] = {"actual_battles_created": created, "actual_battles_released": released, "maps": 4, "party_sizes": [1, 2, 3, 4], "animation_modes": ["1", "2", "4", "skip"], "placement_is_controlled": true, "skill_and_card_inputs_are_actual": true}


func spawn_checks() -> void:
	for index: int in Maps.MAPS.size():
		var map: Resource = Maps.load_map(index)
		var encounter: Resource = encounter_on(map)
		var original := EnemySpawns.resolve(map, encounter, [map.default_spawns.DogA, map.default_spawns.DogB])
		for count: int in range(1, 5):
			var resolved := Spawns.resolve(map, encounter, count)
			suite.check(resolved.error.is_empty() and resolved.positions.size() == count and resolved.enemy_positions == original.positions, "Player Spawn Resolver preserves original Enemy Formation for map/count " + map.battlefield_id + "/" + str(count))
			var battle: Variant = await fresh(count, "skip", map)
			if battle == null: continue
			var stable: Dictionary = {}
			for actor: Node2D in battle.player_units + battle.enemy_units: stable[actor.stable_order] = true
			suite.check(battle.player_units.size() == count and stable.size() == count + battle.enemy_units.size() and battle.initiative_queue.size() == stable.size(), "All entrants receive unique stable order, independent Initiative and legal occupancy")
			for actor: Node2D in battle.player_units:
				suite.check(battle.grid.is_occupied(actor.hex_coordinate) and not battle.grid.is_hazard(actor.hex_coordinate) and battle.grid.cells[actor.hex_coordinate].walkable and battle.grid.get_object_at(actor.hex_coordinate) == null and battle.get_player_at(actor.hex_coordinate) == actor, "Each player has one legal safe occupied spawn " + String(actor.name))
			if count >= 3:
				await suite.capture("12d-16-spawn-" + str(count) + "-" + map.battlefield_id)
				await suite.capture("12d-17-initiative-" + str(count) + "-" + map.battlefield_id)
		var blocked: Resource = map.duplicate(true)
		for hex: Vector2i in blocked.valid_cells():
			if not original.positions.has(hex): blocked.terrain_placements[hex] = "wall"
		suite.check(not Spawns.resolve(blocked, encounter, 4).error.is_empty(), "Insufficient legal player space reports an explicit configuration error on " + map.battlefield_id)
	var setup := Setup.new()
	setup.encounter_id = Encounters.ENCOUNTERS[0].encounter_id
	setup.battlefield_id = Encounters.ENCOUNTERS[0].battlefield_id
	for index: int in 5:
		var member := Member.create_for_setup("FIFTH_%d" % index, "DOG_A", ["bodyguard", "battering_ram"])
		setup.player_party_entries.append(member.export_data())
	suite.check(not setup.validate().is_empty() and Adapter.prepare(setup).battle == null, "Five living players cannot pass the formal BattleSetup boundary")


func skill_checks() -> void:
	for mode: String in ["1", "2", "4", "skip"]:
		for id: String in ["bodyguard", "rescue_step", "interpose", "phase_exchange", "fortifying_hymn", "inspire", "shared_burden"]:
			var battle: Variant = await fresh(4, mode)
			if battle == null: continue
			cluster(battle)
			var owner_index: int = {"bodyguard": 0, "interpose": 0, "rescue_step": 1, "inspire": 1}.get(id, 2)
			var actor: Node2D = battle.player_units[owner_index]
			var target: Node2D = actor if id == "fortifying_hymn" else battle.player_units[3]
			helpers.force_turn(battle, actor)
			var targets: Array = battle.get_valid_skill_targets(Skills.get_skill(id))
			var expected: int = 1 if id == "fortifying_hymn" else (3 if id in ["interpose", "phase_exchange", "shared_burden"] else 4)
			suite.check(targets.size() == expected, "Friendly target collection includes all legal members under four-dog rules " + id + "/" + mode)
			var source_hex: Vector2i = actor.hex_coordinate
			var target_hex: Vector2i = target.hex_coordinate
			var target_stress: int = target.stress
			var hp_before: int = 0
			for player: Node2D in battle.player_units: hp_before += player.hp
			await cast(battle, actor, id, target)
			if id == "bodyguard": suite.check(target.statuses.has("guard"), "Bodyguard protects the fourth member")
			elif id == "inspire": suite.check(target.statuses.has("inspired"), "Inspire applies to the fourth member")
			elif id == "shared_burden": suite.check(target.stress == maxi(0, target_stress - 2), "Shared Burden calms the fourth member through actual stress resolution")
			elif id == "rescue_step": suite.check(target.hex_coordinate != target_hex and battle.grid.is_occupied(target.hex_coordinate), "Rescue Step actually relocates the fourth member without overlap")
			elif id in ["interpose", "phase_exchange"]:
				suite.check(actor.hex_coordinate == target_hex and target.hex_coordinate == source_hex and battle.get_player_at(source_hex) == target and battle.get_player_at(target_hex) == actor, "Atomic friendly swap updates both identities and occupancy " + id)
				if id == "interpose": suite.check(actor.statuses.has("guard"), "Interpose gives Guard only to its source")
			else:
				var gain: int = 0
				for player: Node2D in battle.player_units: gain += player.hp
				gain -= hp_before
				suite.check(gain > 0 and battle.player_units.all(func(player: Node2D) -> bool: return player.stress == 1 and player.hp > player.max_hp - 3), "Fortifying Hymn heals and calms all four actual friendly targets")
				var partial: Dictionary = battle.capture_run_progress()
				partial.room_index = 0
				var metrics := Metrics.new().rebuild(fixture_state, [], [{"room_index": 0, "run_member_ids": fixture_state.active_party_member_ids}], partial)
				suite.check(metrics.member_metrics[String(actor.name)].healing_done == gain, "Per-member healing counts actual capped positive effect results exactly once")
				await suite.capture("12d-23-four-friendly-heal-" + mode)
			if id == "phase_exchange": await suite.capture("12d-24-four-position-swap-" + mode)
			for other: Node2D in battle.player_units:
				if other != actor: suite.check(not other.skill_cooldowns.has(id) and other.ap == other.max_ap, "Cooldown and AP remain independent for every other member")
			await suite.capture("12d-18-four-skill-" + id + "-" + mode)


func linked_effect_checks() -> void:
	var battle: Variant = await fresh(3, "1")
	cluster(battle)
	await cast(battle, battle.player_units[0], "bodyguard", battle.player_units[2])
	suite.check(battle.player_units[2].statuses.has("guard"), "Three-member actual skill reaches the newly added third member")
	await suite.capture("12d-18-three-skill-bodyguard")
	battle = await fresh(4, "1")
	cluster(battle)
	var target: Node2D = battle.player_units[3]
	await cast(battle, battle.player_units[0], "bodyguard", target)
	var damage := Effect.new()
	damage.effect_type = Effect.Type.DAMAGE
	damage.amount = 4
	var enemy: Node2D = battle.enemy_units[0]
	var expected := Effects.damage_preview(enemy, target, 4)
	var hp: int = target.hp
	Effects.new(battle).resolve(enemy, target, [damage], Vector2i.ZERO, "ENEMY")
	await drain(battle)
	suite.check(target.hp == hp - int(expected.final) and not target.statuses.has("guard") and expected.guard == 2, "Fourth member consumes only its own Guard through the actual damage resolver")
	battle.grid.set_occupied(enemy.hex_coordinate, false)
	place(battle, enemy, Vector2i(2, 1))
	await cast(battle, battle.player_units[1], "mark_prey", enemy)
	suite.check(enemy.statuses.has("vulnerable"), "Second member sets up Vulnerable for a different member")
	await cast(battle, battle.player_units[0], "battering_ram", enemy)
	suite.check(enemy.hex_coordinate == Vector2i(2, 0) and battle.grid.is_occupied(enemy.hex_coordinate), "Four-member Battering Ram applies forced movement and occupancy")
	battle.grid.set_occupied(target.hex_coordinate, false)
	place(battle, target, Vector2i(1, 1))
	await cast(battle, target, "backstab", enemy)
	suite.check(target.action_memory != battle.player_units[1].action_memory and target.skill_cooldowns.has("backstab"), "Fourth member consumes another member's setup with its own successful payoff and action memory")
	battle = await fresh()
	cluster(battle)
	enemy = battle.enemy_units[0]
	battle.grid.set_occupied(enemy.hex_coordinate, false)
	place(battle, enemy, Vector2i(5, 2))
	var actor: Node2D = battle.player_units[1]
	helpers.force_turn(battle, actor)
	var ap: int = actor.ap
	battle.select_skill(Skills.get_skill("mark_prey"))
	await suite.click_hex(enemy.hex_coordinate)
	await drain(battle)
	suite.check(not battle.grid.has_los(actor.hex_coordinate, enemy.hex_coordinate) and actor.ap == ap and not actor.skill_cooldowns.has("mark_prey") and not enemy.statuses.has("vulnerable"), "Four-member illegal LOS click spends no AP, cooldown or effect")


func card_and_enemy_checks() -> void:
	var battle: Variant = await fresh()
	cluster(battle)
	var actor: Node2D = battle.player_units[3]
	helpers.force_turn(battle, actor)
	var hand_ids: Array[String] = ["first_aid", "strike", "dash", "tactical_step", "shove"]
	var cards: Array = suite.give_hand(hand_ids)
	var target: Node2D = battle.player_units[2]
	var hp: int = target.hp
	battle.select_card(cards[0])
	await suite.click_hex(target.hex_coordinate)
	await drain(battle)
	suite.check(target.hp > hp and battle.deck.discard_pile.has(cards[0]) and battle.deck.validate_deck_integrity() and battle.find_children("DeckManager", "", true, false).size() == 1, "Fourth member uses the one shared physical Deck to heal a different member and discard exactly once")
	await suite.capture("12d-25-four-shared-card")
	for index: int in 4:
		for hex: Vector2i in battle.grid.cells: battle.grid.set_occupied(hex, false)
		var distant: Array[Vector2i] = [Vector2i(0, 4), Vector2i(0, 5), Vector2i(0, 6)]
		var other_index: int = 0
		for player: Node2D in battle.player_units:
			place(battle, player, Vector2i(2, 2) if player == battle.player_units[index] else distant[other_index])
			if player != battle.player_units[index]: other_index += 1
		for number: int in battle.enemy_units.size(): place(battle, battle.enemy_units[number], Vector2i(3, 2 + number))
		for player: Node2D in battle.player_units: player.hp = player.max_hp
		battle.player_units[index].hp = 1
		battle.refresh_enemy_intents()
		suite.check(battle.enemy_units.any(func(enemy: Node2D) -> bool: return enemy.intent != null and is_instance_valid(enemy.intent.target_unit) and enemy.intent.target_unit == battle.player_units[index]), "Enemy planning can legally select member " + str(index + 1))
	cluster(battle)
	for player: Node2D in battle.player_units: player.ap = player.max_ap
	var first: Node2D = battle.player_units[0]
	first.ap = 0
	first.statuses.apply("guard", "independence_fixture")
	first.skill_cooldowns["bodyguard"] = 3
	suite.check(battle.player_units.slice(1).all(func(player: Node2D) -> bool: return player.ap == player.max_ap and not player.statuses.has("guard") and not player.skill_cooldowns.has("bodyguard") and player.statuses != first.statuses and player.action_memory != first.action_memory and player.trait_runtime != first.trait_runtime and player.loadout != first.loadout), "Four members own separate AP, statuses, CD, Memory, TraitRuntime and loadouts")
	for size: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		suite.root.size = size
		await suite.process_frame
		await suite.process_frame
		battle._update_ui()
		suite.check(battle.team_label.text.split("\n").size() == 4 and battle.team_label.text.contains("压力") and suite.root.get_visible_rect().encloses(battle.end_turn_button.get_global_rect()), "Compact four-member HUD and End Turn remain usable " + str(size.x))
		suite.check(battle.preview_label.get_line_count() == 3 and battle.preview_label.get_minimum_size().y <= 78, "Four-member attribute comparison fits above the skill panel without covering any member " + str(size.x))
		await suite.capture("12d-" + ("37" if size.x == 1152 else "38") + "-four-hud-" + str(size.x))


func death_checks() -> void:
	var battle: Variant = await fresh()
	var original_ids: Array[String] = fixture_state.active_party_member_ids
	var dead_id: String = String(battle.player_units[1].name)
	var receipts: Array[Dictionary] = []
	battle.battle_finished.connect(func(value: RefCounted) -> void: receipts.append(value.export_data()))
	battle.player_units[1].take_damage(battle.player_units[1].hp)
	await drain(battle)
	suite.check(battle.player_units.size() == 3 and not battle.player_units.any(func(player: Node2D) -> bool: return String(player.name) == dead_id), "One of four actual entrants dies and leaves the living roster")
	for enemy: Node2D in battle.enemy_units.duplicate(): enemy.take_damage(enemy.hp)
	await drain(battle)
	suite.check(receipts.size() == 1, "Four-dog battle emits one authoritative terminal receipt")
	if receipts.is_empty(): return
	var result: Dictionary = receipts[0]
	fixture_state.run_phase = State.RunPhase.BATTLE_RESULT
	suite.check(Persistence.apply_result(fixture_state, result).is_empty() and fixture_state.living_members().size() == 3 and fixture_state.party_members.size() == 4 and fixture_state.death_history.size() == 1, "Actual four-dog victory persists one death and its history by member identity")
	var next_setup: Setup = Setup.from_state(fixture_state) as Setup
	suite.check(next_setup.player_party_entries.size() == 3 and not next_setup.player_party_entries.any(func(row: Dictionary) -> bool: return row.run_member_id == dead_id), "Next BattleSetup excludes the dead member without moving another member's data into its ID")
	var prepared := Adapter.prepare(next_setup)
	suite.check(prepared.error.is_empty() and prepared.battle.run_initial_members.size() == 3, "Next three-member Battle is prepared from living IDs")
	if is_instance_valid(prepared.battle): prepared.battle.free()
	var state := RecruitChecks.new().state_at_recruit()
	state.party_members = fixture_state.party_members
	state.death_history = fixture_state.death_history.duplicate(true)
	var model := RecruitModel.new(state)
	suite.check(model.begin_node() and model.choose_candidate(model.get_offer().candidates[0].candidate_id) and model.confirm() and state.living_members().size() == 4 and state.party_members.size() == 5 and state.death_history.size() == 1 and state.party_members.back().run_member_id not in original_ids, "Recruitment replaces a real dead entrant with a new ID while all history survives")
	battle = await fresh()
	var defeat_receipts: Array[Dictionary] = []
	battle.battle_finished.connect(func(value: RefCounted) -> void: defeat_receipts.append(value.export_data()))
	for actor: Node2D in battle.player_units.duplicate(): actor.take_damage(actor.hp)
	await drain(battle)
	fixture_state.run_phase = State.RunPhase.BATTLE_RESULT
	suite.check(defeat_receipts.size() == 1 and defeat_receipts[0].result_type == "DEFEAT" and Persistence.apply_result(fixture_state, defeat_receipts[0]).is_empty() and fixture_state.living_members().is_empty() and fixture_state.death_history.size() == 4, "Four actual entrants dying produces one authoritative defeat and four retained death records")

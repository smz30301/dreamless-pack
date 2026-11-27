extends SceneTree

const Generator = preload("res://characters/normal_stat_generator.gd")
const Record = preload("res://meta/persistent_dog_record.gd")
const Catalog = preload("res://characters/normal_character_catalog.gd")
const Setup = preload("res://run/battle_setup_data.gd")
const Adapter = preload("res://run/run_battle_adapter.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Resolver = preload("res://combat/combat_effect_resolver.gd")
const Initiative = preload("res://scripts/initiative_entry.gd")
const BUILDS: Dictionary = {
	"PHYSICAL": {"skills": ["heavy_blow", "backstab", ""], "trait": "thick_fur"},
	"ARCANE": {"skills": ["arcane_bolt", "mend", ""], "trait": "arcane_conduit"},
	"SUPPORT": {"skills": ["bodyguard", "calm_rally", ""], "trait": "steady_nerves"},
}
const BREEDS: Array[String] = ["DOG_A", "DOG_B", "GERMAN_SHEPHERD", "GREYHOUND", "GOLDEN_RETRIEVER", "POODLE"]

var failures: Array[String] = []
var checks: int = 0
var report_dir: String = ""
var battle: Node
var combat_events: Array[Dictionary] = []
var observations: Array[Dictionary] = []


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report-dir="): report_dir = argument.trim_prefix("--report-dir=")
	_run.call_deferred()


func _run() -> void:
	if report_dir.is_empty(): report_dir = ProjectSettings.globalize_path("res://../reports/normal-individual-v1/balance/")
	check(DirAccess.make_dir_recursive_absolute(report_dir) == OK, "Controlled battle evidence directory is available")
	root.size = Vector2i(1280, 800)
	var before: Dictionary = _resource_hashes()
	for breed_id: String in BREEDS:
		for generation_seed: int in [17, 42, 703]:
			for build_id: String in BUILDS:
				var row: Dictionary = await _observe(breed_id, generation_seed, build_id)
				observations.append(row)
	var repeated: Dictionary = await _observe("DOG_A", 17, "PHYSICAL")
	check(repeated == observations[0], "Same generation Seed, Battle seed and assisted policy reproduce identical measured outcomes")
	check(before == _resource_hashes(), "Controlled encounters preserve every formal character, skill, Trait, map and enemy resource")
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Controlled battle cleanup leaves no orphan nodes")
	var summary: Dictionary = {"passed": failures.is_empty(), "checks": checks, "failures": failures,
		"scope": "CONTROLLED_REAL_BATTLE_ACTIONS_WITH_RUNTIME_ASSISTANCE", "natural_play_samples": 0,
		"completed_victory_campaigns": 0, "observed_cases": observations.size(), "determinism_repeat_cases": 1,
		"assistance": ["Explicit actor turn scheduling bypasses enemy responses", "Runtime-only placement on the unchanged formal map",
			"A 100 HP runtime enemy isolates output from overkill", "Ally starts damaged and stressed to expose support effects"],
		"observations": observations}
	_write("checks.json", summary)
	print("RESULT: %d checks, %d failures; %d real Battle action cases" % [checks, failures.size(), observations.size()])
	quit(0 if failures.is_empty() else 1)


func _observe(breed_id: String, generation_seed: int, build_id: String) -> Dictionary:
	var dog: Dictionary = Record.create(breed_id, "DOG:CONTROLLED:PRIMARY", generation_seed)
	var ally: Dictionary = Record.create("TIANYUAN_HOUND", "DOG:CONTROLLED:ALLY", 42)
	var setup := Setup.new()
	setup.seed = 4242
	setup.encounter_id = "first_contact"
	setup.battlefield_id = "rect_expanded_arena"
	setup.player_party_entries = [_entry(dog, "RUN_DOG_1", BUILDS[build_id].skills, BUILDS[build_id].trait),
		_entry(ally, "RUN_DOG_2", ["mend", "calm_rally", ""], "")]
	var prepared: Dictionary = Adapter.prepare(setup)
	check(prepared.error.is_empty() and prepared.battle != null, "Actual adapter accepts generated " + breed_id + " with " + build_id)
	if prepared.battle == null: return {"error": prepared.error}
	battle = prepared.battle
	battle.animations_enabled = false
	battle.enemy_turn_delay = 60.0
	battle.debug_events = false
	combat_events.clear()
	battle.combat_event.connect(_record_event)
	root.add_child(battle)
	await process_frame
	var actor: Node2D = battle.player_units[0]
	var companion: Node2D = battle.player_units[1]
	var target: Node2D = battle.enemy_units[0]
	var other: Node2D = battle.enemy_units[1]
	for unit: Node2D in battle.player_units + battle.enemy_units: battle.grid.set_occupied(unit.hex_coordinate, false)
	_place(actor, Vector2i(2, 3))
	_place(companion, Vector2i(1, 3))
	_place(target, Vector2i(3, 3))
	_place(other, Vector2i(10, 0))
	target.max_hp = 100
	target.hp = 100
	companion.hp = 1
	companion.stress = 4
	_force_turn(actor)
	await process_frame
	check(actor.max_hp == dog.base_stats.max_hp and actor.attack_power == dog.base_stats.attack_power and actor.agility == dog.base_stats.agility and actor.spell_power == dog.base_stats.spell_power and actor.composure == dog.base_stats.composure, "Real Battle actor uses all five immutable individual stats")
	var row: Dictionary = {"breed_id": breed_id, "generation_seed": generation_seed, "battle_seed": 4242,
		"build_id": build_id, "trait": BUILDS[build_id].trait, "base_stats": dog.base_stats.duplicate(true),
		"movement": actor.move_range_per_ap, "attack_range": actor.attack_range,
		"budget": Generator.budget(dog.base_stats, actor.move_range_per_ap, actor.attack_range), "actions": []}
	for slot: int in 2:
		var skill: Resource = Skills.get_skill(BUILDS[build_id].skills[slot])
		var receiver: Node2D = companion if skill.id in ["mend", "bodyguard", "calm_rally"] else target
		var before_hp: int = receiver.hp
		var before_stress: int = int(receiver.get("stress")) if receiver.get("stress") != null else 0
		var before_ap: int = actor.ap
		battle.select_skill(skill)
		var selected: bool = battle.selected_skill == skill
		var played: bool = battle.play_selected_skill(receiver.hex_coordinate)
		await process_frame
		check(selected and played and actor.ap == before_ap - skill.ap_cost, "Formal skill command executes and spends AP: " + breed_id + "/" + skill.id)
		row.actions.append({"skill_id": skill.id, "executed": played, "damage": maxi(0, before_hp - receiver.hp),
			"healing": maxi(0, receiver.hp - before_hp), "stress_removed": maxi(0, before_stress - int(receiver.get("stress") if receiver.get("stress") != null else 0)),
			"guard": receiver.statuses.has("guard"), "ap_spent": before_ap - actor.ap,
			"cooldown": actor.skill_cooldowns.get(skill.id, 0)})
	# The same two-hex target distinguishes the unchanged template attack ranges.
	battle.grid.set_occupied(target.hex_coordinate, false)
	_place(target, Vector2i(4, 3))
	battle.handle_hex_click(actor.hex_coordinate)
	var hp_before: int = target.hp
	var ap_before: int = actor.ap
	battle.handle_hex_click(target.hex_coordinate)
	await process_frame
	row["two_hex_basic_attack"] = {"executed": target.hp < hp_before, "damage": hp_before - target.hp, "ap_spent": ap_before - actor.ap}
	check((target.hp < hp_before) == (actor.attack_range >= 2), "Real two-hex basic attack respects fixed template range")
	var stress: Dictionary = actor.add_stress(2, "CONTROLLED_OBSERVATION")
	row["incoming_stress"] = {"raw": stress.raw_amount, "composure_reduction": stress.composure_reduction,
		"trait_reduction": stress.trait_reduction, "applied": stress.applied}
	check(stress.composure_reduction == int(floor(float(actor.composure) / 5.0)), "Actual stress receipt uses the existing Composure threshold")
	_force_turn(actor)
	await process_frame
	battle.handle_hex_click(actor.hex_coordinate)
	var goal: Vector2i = actor.hex_coordinate
	var distance: int = 0
	for hex: Vector2i in battle.movement_range:
		var candidate_distance: int = battle.grid.hex_distance(actor.hex_coordinate, hex)
		if battle.grid.cells[hex].terrain.hazard_damage == 0 and candidate_distance > distance:
			goal = hex
			distance = candidate_distance
	var from: Vector2i = actor.hex_coordinate
	ap_before = actor.ap
	battle.handle_hex_click(goal)
	await process_frame
	row["one_ap_move"] = {"distance": battle.grid.hex_distance(from, actor.hex_coordinate), "ap_spent": ap_before - actor.ap,
		"expected_maximum": actor.effective_move_range()}
	check(actor.hex_coordinate == goal and ap_before - actor.ap == 1 and distance == actor.effective_move_range(), "Real move consumes one AP and retains template movement")
	row["real_command_events"] = combat_events.duplicate(true)
	battle.shutdown()
	battle.free()
	battle = null
	await process_frame
	return row


func _entry(dog: Dictionary, member_id: String, skill_ids: Array, trait_id: String) -> Dictionary:
	return {"run_member_id": member_id, "template_id": dog.breed_template_id, "persistent_dog_id": dog.persistent_dog_id,
		"persistent_dog_snapshot": dog.duplicate(true), "current_hp": dog.base_stats.max_hp, "current_stress": 0,
		"active_skill_ids": skill_ids.duplicate(), "trait_id": trait_id}


func _place(unit: Node2D, coordinate: Vector2i) -> void:
	check(battle.grid.cells.has(coordinate) and battle.grid.cells[coordinate].walkable, "Controlled placement remains on a real walkable map cell")
	unit.hex_coordinate = coordinate
	unit.position = battle.grid.hex_to_pixel(coordinate)
	battle.grid.set_occupied(coordinate, true)


func _force_turn(actor: Node2D) -> void:
	for unit: Node2D in battle.player_units + battle.enemy_units: unit.set_acting(false)
	battle._clear_selection()
	battle.initiative_queue.clear()
	battle.initiative_queue.append(Initiative.new(actor, 1))
	for unit: Node2D in battle.player_units + battle.enemy_units:
		if unit != actor: battle.initiative_queue.append(Initiative.new(unit, 1))
	battle.current_turn_index = 0
	battle.battle_state = battle.BattleState.TURN_TRANSITION
	battle.start_current_unit_turn()


func _record_event(data: Dictionary) -> void:
	var kind: String = str(data.get("kind", ""))
	if kind not in ["SKILL", "BASIC_ATTACK", "MOVE"]: return
	var row: Dictionary = {"type": kind}
	for key: String in ["skill", "ap", "damage", "healing"]:
		if data.has(key): row[key] = data[key]
	combat_events.append(row)


func _resource_hashes() -> Dictionary:
	var result: Dictionary = {}
	_hash_resources("res://", result)
	return result


func _hash_resources(folder: String, result: Dictionary) -> void:
	var directory := DirAccess.open(folder)
	if directory == null: return
	for name_value: String in directory.get_files():
		if name_value.ends_with(".tres"): result[folder.path_join(name_value)] = FileAccess.get_sha256(folder.path_join(name_value))
	for name_value: String in directory.get_directories():
		if not name_value.begins_with("."): _hash_resources(folder.path_join(name_value), result)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		print("FAILED: " + message)


func _write(name_value: String, data: Dictionary) -> void:
	var file := FileAccess.open(report_dir.path_join(name_value), FileAccess.WRITE)
	if file == null:
		failures.append("Evidence file unavailable: " + name_value)
		return
	file.store_string(JSON.stringify(data, "\t", false))
	file.close()

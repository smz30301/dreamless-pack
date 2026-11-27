extends SceneTree

const Balance = preload("res://data/balance/balance_data_service.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Cards = preload("res://cards/card_catalog.gd")
const Enemies = preload("res://enemy/enemy_catalog.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Generator = preload("res://characters/normal_stat_generator.gd")
const Record = preload("res://meta/persistent_dog_record.gd")
const Fixture = preload("res://tests/normal_individual_run_checks.gd")
const Validator = preload("res://run/run_save_validator.gd")
const Codec = preload("res://run/run_save_value_codec.gd")
const Scaling = preload("res://combat/combat_scaling_calculator.gd")
const Player = preload("res://scripts/test_unit.gd")
const Enemy = preload("res://scripts/enemy_unit.gd")
var results: Array = []
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	results.append({"check": label, "passed": ok})
	if not ok: failures += 1; print("FAIL: " + label)


func _run() -> void:
	var output: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="): output = arg.trim_prefix("--report=")
	if output.is_empty() or not output.replace("\\", "/").contains("/reports/stage16b/"): quit(2); return
	check(Balance.prepare_runtime(), "All configuration validates and prepares: " + Balance.error_message)
	check(Normal.CHARACTERS.size() == 16 and Enemies.TYPES.size() == 49 and Cards.CARDS.size() == 9 and Skills.SKILLS.size() == 36, "Player/card/skill sizes unchanged; enemy roster extended to49")
	for path: String in Balance._records:
		var resource: Resource = load(path)
		check(resource != null, "Resource reference loads: " + path)
		for field: String in Balance._records[path]["values"]:
			var parts: PackedStringArray = field.split(".")
			var actual: Variant = resource.get(parts[0]) if parts.size() == 1 else resource.get(parts[0])[parts[1]]
			check(actual == Balance._records[path]["values"][field], "Actual Resource uses central value: " + path + "/" + field)
	check(load("res://cards/data/strike.tres") == Cards.get_card("strike") and Cards.is_playable(Cards.get_card("strike")), "Card identity contract retained")
	check(load("res://skills/data/heavy_blow.tres") == Skills.get_skill("heavy_blow") and Skills.is_equippable(Skills.get_skill("heavy_blow")), "Skill identity contract retained")
	var actor := Player.new()
	actor.character_data = Normal.get_character("DOG_A")
	var target := Enemy.new()
	target.enemy_data = Enemies.TYPES.grunt
	check(actor.max_hp == Normal.get_character("DOG_A").stats.max_hp and actor.move_range_per_ap == Normal.get_character("DOG_A").move_range, "Actual player setter uses centralized template")
	check(target.max_hp == Enemies.TYPES.grunt.max_hp, "Actual enemy setter uses centralized template")
	var original: Dictionary = Record.create("DOG_A", "BALANCE_FIXED_OLD", 4242)
	var frozen: Dictionary = original.duplicate(true)
	check(Record.validate(original).is_empty() and Record.character(original).stats.max_hp == original.base_stats.max_hp, "Permanent birth stats retain original semantics")
	var state := Fixture.make_individual_state()
	var snapshot: Dictionary = Fixture.make_snapshot(state)
	check(Validator.validate(snapshot).is_empty(), "Current Run snapshot passes complete validation")
	var saved: Dictionary = Codec.new().decode(JSON.parse_string(JSON.stringify(Codec.new().encode(snapshot))))
	check(saved == snapshot and Validator.validate(saved).is_empty(), "Run identity and numeric types survive codec unchanged")
	var before: Dictionary = Balance.metrics()
	for i: int in 1000:
		Cards.get_card("strike")
		Skills.get_skill("heavy_blow")
		Normal.get_character("DOG_A")
		Scaling.resolve_effect_amount(Cards.get_card("strike").effects[0], actor)
		Scaling.resolve_effect_amount(Skills.get_skill("heavy_blow").effects[0], actor)
	check(Balance.metrics().file_reads == before.file_reads and Balance.metrics().initial_parse_validate_usec == before.initial_parse_validate_usec, "Repeated real card/skill/stat queries perform zero file reads or JSON parses")
	check(original == frozen, "Repeated reads never mutate permanent individual")
	var epoch: int = Balance.epoch
	check(Balance.reload_for_development() and Balance.epoch == epoch + 1, "Stopped debug configuration can reload with new epoch")
	check(Record.validate(original).is_empty(), "Reload preserves old saved birth record")
	Balance.lock_runtime()
	check(not Balance.reload_for_development() and Balance.ensure_loaded(), "Active runtime rejects hot reload without invalidating valid configuration")
	actor.free(); target.free()
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Contract cleanup has no orphan nodes")
	var file := FileAccess.open(output, FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed": failures == 0, "checks": results.size(), "failures": failures, "results": results, "metrics": Balance.metrics()}, "\t"))
	file.close()
	print(JSON.stringify({"checks": results.size(), "failures": failures, "metrics": Balance.metrics()}))
	quit(0 if failures == 0 else 1)

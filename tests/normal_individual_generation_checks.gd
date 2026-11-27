extends SceneTree

const Generator = preload("res://characters/normal_stat_generator.gd")
const Record = preload("res://meta/persistent_dog_record.gd")
const Catalog = preload("res://characters/normal_character_catalog.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Scaling = preload("res://combat/combat_scaling_calculator.gd")
const EXPECTED_BUDGETS: Dictionary = {"DOG_A": 32, "DOG_B": 36, "TIANYUAN_HOUND": 48,
	"GERMAN_SHEPHERD": 52, "BORDER_COLLIE": 60, "GREYHOUND": 46, "LABRADOR": 53,
	"GOLDEN_RETRIEVER": 65, "CORGI": 51, "POODLE": 67, "HUSKY": 50, "BEAGLE": 54,
	"JACK_RUSSELL": 52, "SHIBA": 59, "SCHNAUZER": 59, "DOBERMAN": 55}

class ScalingProbe extends Node2D:
	var max_hp: int = 12
	var attack_power: int = 4
	var agility: int = 4
	var spell_power: int = 0
	var composure: int = 0

var results: Array[Dictionary] = []
var failures: int = 0
var report_dir: String = ""
var samples_per_breed: int = 10000
var observations: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report-dir="): report_dir = argument.trim_prefix("--report-dir=")
		if argument.begins_with("--samples="): samples_per_breed = maxi(1, int(argument.trim_prefix("--samples=")))
	if report_dir.is_empty(): report_dir = ProjectSettings.globalize_path("res://../reports/normal-individual-v1/generation/")
	check(DirAccess.make_dir_recursive_absolute(report_dir) == OK, "Generation evidence directory is available")
	var source_before: Dictionary = _source_hashes()
	var started: int = Time.get_ticks_usec()
	_contract()
	_record_contract()
	_scaling_contract()
	_distribution()
	check(_source_hashes() == source_before, "Generation and cloned character use never mutate formal resources")
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Generation checks leave zero orphan nodes")
	observations["elapsed_usec"] = Time.get_ticks_usec() - started
	observations["samples_per_breed"] = samples_per_breed
	observations["total_samples"] = samples_per_breed * Catalog.CHARACTERS.size()
	observations["sample_requirement_complete"] = samples_per_breed >= 10000
	observations["evidence_kind"] = "ACTUAL_GENERATOR_SAMPLING_AND_REAL_SCALING_CALCULATOR; NOT_CONTROLLED_BATTLE_BALANCE"
	_write_json("observations.json", observations)
	_write_json("checks.json", {"passed": failures == 0, "checks": results.size(), "failures": failures,
		"sample_requirement_complete": samples_per_breed >= 10000, "results": results})
	print("RESULT: %d checks, %d failures; %d samples" % [results.size(), failures, samples_per_breed * Catalog.CHARACTERS.size()])
	quit(0 if failures == 0 else 1)


func _contract() -> void:
	check(Catalog.CHARACTERS.size() == 16, "Existing sixteen NORMAL breeds remain the only generation inputs")
	check(Generator.generate("HEAVY_MASTIFF", 42).is_empty() and Generator.generate("unknown", 42).is_empty(), "Special prototypes and unknown breeds cannot be generated")
	check(Generator.generate("DOG_A", -1).is_empty() and Generator.generate("DOG_A", Generator.MAX_SEED + 1).is_empty(), "Seed bounds protect Meta JSON precision")
	for breed_id: String in Catalog.CHARACTERS:
		var definition: Resource = Catalog.get_character(breed_id)
		var original: Dictionary = {}
		for key: String in Generator.STAT_KEYS: original[key] = int(definition.stats.get(key))
		check(Generator.budget(original, definition.move_range, definition.attack_range) == EXPECTED_BUDGETS[breed_id], "True original budget is recorded for " + breed_id)
		var config: Dictionary = Generator.configuration(breed_id)
		var bonus: int = 5 * (definition.move_range - 2) + 5 * (definition.attack_range - 1)
		var expected: Array = {0: [4022, 902], 5: [3361, 806], 10: [2281, 587]}[bonus]
		check(config.budget_combinations == expected[0] and config.sampling_combinations == expected[1], "Finite feasible set and strict-dominance frontier are explicit for " + breed_id)
		check(config.total_weight > 0 and config.total_weight < Generator.MAX_SEED, "Integer CDF stays below exact 53-bit arithmetic range for " + breed_id)
		for seed_value: int in [0, 1, Generator.MAX_SEED]:
			var first: Dictionary = Generator.generate(breed_id, seed_value)
			check(first == Generator.generate(breed_id, seed_value) and Generator.is_sampling_combination(breed_id, first), "Boundary seed is deterministic and feasible for " + breed_id)
	var external := RandomNumberGenerator.new()
	external.seed = 764
	var state_before: int = external.state
	Generator.generate("POODLE", 42)
	check(external.state == state_before, "Generator does not consume another random domain")
	check(Generator.derive_seed(42, "ATTRIBUTES") != Generator.derive_seed(42, "APPEARANCE"), "Stat and appearance domain derivations are independent")
	check(not Generator.validate_stats({"max_hp": 10, "attack_power": 4, "agility": 4, "spell_power": 1, "composure": 2, "level": 1}).is_empty(), "Unknown stat fields are rejected")


func _record_contract() -> void:
	var ids: Dictionary = {}
	for index: int in 1000:
		var record: Dictionary = Record.create("DOG_A", "DOG:UNIQUE:%d" % index, index)
		check(not record.is_empty() and not ids.has(record.persistent_dog_id), "Provided independent identity remains unique %d" % index)
		ids[record.persistent_dog_id] = true
	var first: Dictionary = Record.create("DOG_A", "DOG:ONE", 702)
	var second: Dictionary = Record.create("DOG_A", "DOG:TWO", 703)
	check(first.persistent_dog_id != second.persistent_dog_id and first.breed_template_id == second.breed_template_id, "One breed supports separate persistent dogs")
	check(first.visual_seed != second.visual_seed and first.generation_seed != second.generation_seed, "Independent dog seeds are retained in pure values")
	var visible: Dictionary = Record.visible_stats(first)
	check(visible.spell_power == "?" and visible.composure == "?" and visible.max_hp == first.base_stats.max_hp, "Initial profile hides exactly Spell and Composure")
	var revealed: Dictionary = first.duplicate(true)
	revealed.reveal_mask = Record.REVEAL_SPELL
	revealed.reveal_progress = 1
	check(Record.visible_stats(revealed).spell_power == first.base_stats.spell_power and Record.visible_stats(revealed).composure == "?", "Reveal mask changes visible knowledge without changing true stats")
	revealed.reveal_mask = Record.REVEAL_SPELL | Record.REVEAL_COMPOSURE
	revealed.reveal_progress = 2
	check(Record.visible_stats(revealed).composure == first.base_stats.composure, "Full knowledge exposes original Composure")
	var renamed: Dictionary = first.duplicate(true)
	renamed.display_name = "同名伙伴"
	check(Record.validate(renamed).is_empty() and renamed.base_stats == first.base_stats and renamed.persistent_dog_id == first.persistent_dog_id, "Renaming never rerolls stats or identity")
	var definition: Resource = Catalog.get_character("DOG_A")
	var original_hp: int = definition.stats.max_hp
	var actual: Resource = Record.character(first)
	check(actual != null and actual != definition and actual.stats != definition.stats and actual.stats.max_hp == first.base_stats.max_hp, "Battle character is an independent Resource using actual random stats")
	actual.stats.max_hp = 1
	check(definition.stats.max_hp == original_hp and first.base_stats.max_hp != 1, "Changing a Battle clone cannot mutate persistent or template stats")
	var legacy_stats: Dictionary = {"max_hp": 12, "attack_power": 4, "agility": 4, "spell_power": 0, "composure": 0}
	var legacy: Dictionary = Record.create("DOG_A", "DOG:LEGACY", 1, -1, "旧小狗", legacy_stats)
	check(legacy.generation_version == 0 and legacy.base_stats == legacy_stats and Record.validate(legacy).is_empty() and Generator.budget(legacy_stats) == 32, "Legacy fixed stats survive outside the new random budget")
	var false_legacy: Dictionary = first.duplicate(true)
	false_legacy.generation_version = 0
	check(not Record.validate(false_legacy).is_empty(), "Legacy version cannot bypass original fixed-template provenance")
	for mutation: Dictionary in [{"schema_version": 99}, {"generation_version": 99}, {"generation_config_version": 99}, {"persistent_dog_id": "DOG_A"}, {"rest_adventures_remaining": 2}, {"reveal_mask": 4}, {"reveal_progress": 1}, {"life_status": "DEAD"}, {"life_status": "MISSING"}, {"observation_receipts": ["ONE", "ONE"]}]:
		var invalid: Dictionary = first.duplicate(true)
		invalid.merge(mutation, true)
		check(not Record.validate(invalid).is_empty(), "Strict record rejects malformed state " + str(mutation.keys()))
	var tampered: Dictionary = first.duplicate(true)
	tampered.base_stats.max_hp = 9 if first.base_stats.max_hp != 9 else 10
	check(not Record.validate(tampered).is_empty(), "Generated attributes cannot be silently changed while preserving a Seed")
	var deceased: Dictionary = first.duplicate(true)
	deceased.life_status = "DEAD"
	deceased.history.deaths = 1
	deceased.death_record = {"receipt_id": "DEATH:ONE", "persistent_dog_id": first.persistent_dog_id, "run_token": "RUN:ONE", "run_id": "RUN_SEED:42",
		"run_member_id": "RUN_DOG_1", "chapter": 1, "battle_id": "C1:L1:N1", "reason": "DAMAGE",
		"display_name": first.display_name, "base_stats": first.base_stats.duplicate(true)}
	check(Record.validate(deceased).is_empty(), "Strict permanent death record retains original identity, name and attributes")
	var foreign_death: Dictionary = deceased.duplicate(true)
	foreign_death.death_record.persistent_dog_id = "DOG:OTHER_PERMANENT_ID"
	check(not Record.validate(foreign_death).is_empty(), "Death event cannot claim a different permanent identity from its enclosing record")
	var absent_death_id: Dictionary = deceased.duplicate(true)
	absent_death_id.death_record.erase("persistent_dog_id")
	check(not Record.validate(absent_death_id).is_empty(), "Death event must contain its own permanent identity")
	var missing: Dictionary = first.duplicate(true)
	missing.life_status = "MISSING"
	missing.missing_reason = "FLED"
	missing.history.fled = 1
	missing.missing_record = deceased.death_record.duplicate(true)
	missing.missing_record.merge({"reason": "FLED", "recovered": false, "recovery_receipt_id": ""}, true)
	check(Record.validate(missing).is_empty(), "Strict missing event contains the matching permanent identity")
	missing.missing_record.persistent_dog_id = "DOG:OTHER_PERMANENT_ID"
	check(not Record.validate(missing).is_empty(), "Missing event cannot claim a different permanent identity from its enclosing record")
	deceased.death_record.base_stats.max_hp = 9 if first.base_stats.max_hp != 9 else 10
	check(not Record.validate(deceased).is_empty(), "Historical death attributes cannot contradict immutable birth stats")
	var extra: Dictionary = first.duplicate(true)
	extra["future_extension"] = {}
	check(not Record.validate(extra).is_empty(), "Unknown persistent fields require an explicit schema migration")
	check(Record.create("DOG_A", "DOG:BAD", 42, Generator.MAX_SEED + 1).is_empty(), "Out of range appearance Seed is rejected")
	observations["record_schema"] = {"schema_version": Record.SCHEMA_VERSION, "fields": Record.FIELDS,
		"history_keys": Record.HISTORY_KEYS, "reveal_bits": {"spell_power": 1, "composure": 2}}


func _scaling_contract() -> void:
	var actor := ScalingProbe.new()
	var formulas: Dictionary = {}
	for value: int in range(0, 9):
		actor.attack_power = clampi(value, 2, 6)
		actor.spell_power = value
		actor.composure = value
		var row: Dictionary = {}
		for skill_id: String in ["heavy_blow", "arcane_bolt", "mend", "calm_rally"]:
			var skill: Resource = Skills.get_skill(skill_id)
			row[skill_id] = Scaling.resolve_effect_amount(skill.effects[0], actor)
		check(row.heavy_blow == 3 + int(floor(actor.attack_power * 0.5)) and row.arcane_bolt == 2 + int(floor(value * 0.75)) and row.mend == 2 + int(floor(value * 0.5)) and row.calm_rally == 1 + int(floor(value * 0.25)), "Actual skill scaling and floor thresholds agree at value %d" % value)
		row["incoming_stress_reduction"] = int(floor(float(value) / 5.0))
		formulas[str(value)] = row
	actor.free()
	observations["actual_scaling_calculator"] = formulas
	var injury: Array = []
	for hp: int in range(8, 17):
		injury.append({"max_hp": hp, "light_max_surviving_hp": int(floor(hp * 0.25)), "severe_max_surviving_hp": int(floor(hp * 0.10))})
	observations["injury_integer_thresholds_static"] = injury


func _distribution() -> void:
	var distributions: Dictionary = {}
	for breed_id: String in Catalog.CHARACTERS:
		var definition: Resource = Catalog.get_character(breed_id)
		var sums: Array[int] = [0, 0, 0, 0, 0]
		var bins: Dictionary = {}
		for key: String in Generator.STAT_KEYS: bins[key] = {}
		var budgets: Dictionary = {}
		var combinations: Dictionary = {}
		var invalid: int = 0
		var nondeterministic: int = 0
		var dominated: int = 0
		var generation_usec: int = 0
		var started: int = Time.get_ticks_usec()
		for index: int in samples_per_breed:
			var seed_value: int = Generator.derive_seed(index + 1, "SAMPLE:" + breed_id)
			var call_started: int = Time.get_ticks_usec()
			var stats: Dictionary = Generator.generate(breed_id, seed_value)
			generation_usec += Time.get_ticks_usec() - call_started
			if not Generator.validate_stats(stats).is_empty():
				invalid += 1
				continue
			if stats != Generator.generate(breed_id, seed_value): nondeterministic += 1
			if not Generator.is_sampling_combination(breed_id, stats): dominated += 1
			var point_budget: int = Generator.budget(stats, definition.move_range, definition.attack_range)
			if point_budget < 48 or point_budget > 52: invalid += 1
			var combination: String = ""
			for stat_index: int in Generator.STAT_KEYS.size():
				var key: String = Generator.STAT_KEYS[stat_index]
				var value: int = int(stats[key])
				sums[stat_index] += value
				bins[key][str(value)] = int(bins[key].get(str(value), 0)) + 1
				combination += "%d," % value
			combinations[combination] = int(combinations.get(combination, 0)) + 1
			budgets[str(point_budget)] = int(budgets.get(str(point_budget), 0)) + 1
		var means: Dictionary = {}
		for index: int in Generator.STAT_KEYS.size(): means[Generator.STAT_KEYS[index]] = float(sums[index]) / samples_per_breed
		var row: Dictionary = {"samples": samples_per_breed, "means": means, "attribute_histograms": bins,
			"budget_histogram": budgets, "unique_combinations": combinations.size(), "combination_histogram": combinations,
			"generation_failures": invalid, "nondeterministic_samples": nondeterministic, "dominated_samples": dominated,
			"generator_usec": generation_usec, "observation_usec": Time.get_ticks_usec() - started,
			"configuration": Generator.configuration(breed_id)}
		distributions[breed_id] = row
		check(invalid == 0 and nondeterministic == 0 and dominated == 0, "Sampled attributes stay feasible, deterministic and nondominated for " + breed_id)
		check(combinations.size() > mini(20, samples_per_breed - 1), "Different generation Seeds retain combination diversity for " + breed_id)
		print("SAMPLES %s: %d generated, %d unique, %d usec, %d invalid" % [breed_id, samples_per_breed, combinations.size(), generation_usec, invalid])
	if samples_per_breed >= 10000:
		check(distributions.GREYHOUND.means.agility > distributions.TIANYUAN_HOUND.means.agility, "Greyhound agility tendency survives constrained sampling")
		check(distributions.POODLE.means.spell_power > distributions.GERMAN_SHEPHERD.means.spell_power, "Poodle Spell tendency survives the common budget")
		check(distributions.HUSKY.means.max_hp > distributions.POODLE.means.max_hp and distributions.GERMAN_SHEPHERD.means.attack_power > distributions.POODLE.means.attack_power, "Husky HP and Shepherd Attack tendencies remain probabilistic")
		check(distributions.GOLDEN_RETRIEVER.means.composure > distributions.HUSKY.means.composure, "Golden Retriever Composure tendency survives constrained sampling")
	observations["breeds"] = distributions


func _source_hashes() -> Dictionary:
	var hashes: Dictionary = {}
	for breed_id: String in Catalog.CHARACTERS:
		var definition: Resource = Catalog.get_character(breed_id)
		for path: String in [definition.resource_path, definition.stats.resource_path, definition.default_loadout.resource_path]:
			hashes[path] = FileAccess.get_sha256(path)
	return hashes


func check(condition: bool, message: String) -> void:
	results.append({"passed": condition, "message": message})
	if not condition:
		failures += 1
		print("FAIL: " + message)


func _write_json(name_value: String, data: Dictionary) -> void:
	var file := FileAccess.open(report_dir.path_join(name_value), FileAccess.WRITE)
	if file == null:
		failures += 1
		print("FAIL: Evidence file is unavailable: " + name_value)
		return
	file.store_string(JSON.stringify(data, "\t", false))
	file.close()

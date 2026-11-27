extends "res://tests/normal_individual_lifecycle_checks.gd"

const MetaState = preload("res://meta/meta_state.gd")
const MetaStore = preload("res://meta/meta_store.gd")
const Ownership = preload("res://meta/character_ownership_manager.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const MetaService = preload("res://meta/meta_service.gd")

class FaultStore extends "res://meta/meta_store.gd":
	var fail_next: bool = false

	func save_data(candidate: Dictionary) -> bool:
		if fail_next:
			error_message = "CONTROLLED_META_WRITE_FAILURE"
			return false
		return super.save_data(candidate)

var observations: Dictionary = {}


func _run() -> void:
	if report_path.is_empty(): quit(1); return
	DirAccess.make_dir_recursive_absolute(report_path.get_base_dir())
	_legacy_fixture()
	_migration()
	_write_failure()
	_terminal_backup()
	_strict_validation()
	_size_observation()
	var file := FileAccess.open(report_path.get_base_dir().path_join("meta-observations.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(observations, "\t"))
	file.close()
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Meta tests leave no orphan nodes")
	_finish()


func _legacy_fixture() -> void:
	var state := MetaState.new()
	check(state.data.meta_version == 1 and state.data.kennel_data.kennel_version == 1, "Explicit legacy fixture keeps original Meta1 and Kennel1 contract")
	check(state.import_data({"meta_version": 1, "currency": {"research_points": 7}}), "Legacy direct import remains compatible")
	check(state.data.currency.research_points == 7 and not state.data.kennel_data.has("persistent_dogs"), "Legacy fixture data is not silently changed into individual data")
	var store := MetaStore.new(report_path.get_base_dir().path_join("legacy-fixture.json"))
	var manager := Ownership.new(store)
	check(manager.open() and manager.available_characters() == ["DOG_A", "DOG_B"], "Existing template ownership fixture still initializes original two templates")
	check(manager.get_individuals().is_empty(), "Legacy fixture does not claim permanent individual capability")


func _migration() -> void:
	var path: String = report_path.get_base_dir().path_join("migration-meta.json")
	var old_store := MetaStore.new(path)
	var old_manager := Ownership.new(old_store)
	check(old_manager.open(), "Create actual version-one Meta fixture")
	var old_data: Dictionary = old_store.state.export_data()
	old_data.currency.research_points = 37
	old_data.kennel_data.character_history.DOG_A.runs = 9
	old_data.kennel_data.character_history.DOG_A.damage_dealt = 123
	check(old_store.save_data(old_data), "Persist original currency and template history")
	var original_sha: String = FileAccess.get_sha256(path)
	var store := MetaStore.new(path, true)
	var manager := Ownership.new(store)
	check(manager.open(), "Official individual mode explicitly upgrades old Meta: " + manager.error_message)
	check(store.state.data.meta_version == 2 and store.state.data.kennel_data.kennel_version == 2, "Official migration increments both Meta and Kennel versions")
	check(store.state.data.currency.research_points == 37 and manager.history("DOG_A").runs == 9 and manager.history("DOG_A").damage_dealt == 123, "Migration preserves currency and real old template aggregate history")
	check(not store.migration_backup_path.is_empty() and FileAccess.get_sha256(store.migration_backup_path) == original_sha, "Exact original old Meta is backed up and SHA verified before migration commits")
	var dogs: Dictionary = manager.get_individuals()
	check(dogs.size() == 4, "Migrated initial two templates receive representatives plus enough initial rotation dogs")
	var originals: Array = dogs.values().filter(func(dog: Dictionary) -> bool: return dog.generation_version == 0)
	check(originals.size() == 2, "Exactly one representative retains each previously owned fixed-template identity")
	for dog: Dictionary in originals:
		var template: Resource = Normal.get_character(dog.breed_template_id)
		check(dog.base_stats == {"max_hp": template.stats.max_hp, "attack_power": template.stats.attack_power, "agility": template.stats.agility,
			"spell_power": template.stats.spell_power, "composure": template.stats.composure}, "Migration retains exact original fixed stats for " + dog.breed_template_id)
		check(dog.history.runs == 0 and dog.adventure_history.is_empty(), "Aggregate template history is not fabricated as an individual history")
	var expected: Dictionary = store.state.export_data()
	var reopened := MetaStore.new(path, true)
	check(reopened.load_state() and reopened.state.export_data() == expected, "Restarting Meta2 retains all IDs, seeds, stats, reveal states and migration mappings exactly")
	check(Ownership.new(reopened).open() and reopened.state.export_data() == expected, "Repeated ownership opening cannot rerun migration or issue more dogs")
	var old_mode_reader := MetaStore.new(path)
	check(old_mode_reader.load_state() and old_mode_reader.state.data.meta_version == 2 and old_mode_reader.state.export_data() == expected, "Legacy default store can read Meta2 without downgrading or deleting individuals")
	var corrupt := FileAccess.open(path, FileAccess.WRITE)
	corrupt.store_string("{controlled-corruption")
	corrupt.close()
	var recovered := MetaStore.new(path, true)
	check(recovered.load_state() and recovered.state.export_data() == expected, "Recovering old Meta1 backup deterministically preserves all migrated permanent identities")
	var identity_sha: String = FileAccess.get_sha256(store.migration_identity_path)
	check(not identity_sha.is_empty() and JSON.parse_string(FileAccess.get_file_as_string(store.migration_identity_path)).profile_namespace == expected.kennel_data.profile_namespace, "Atomic migration identity receipt matches the permanent namespace")
	var older: Dictionary = old_data.duplicate(true)
	older.revision += 17
	older.currency.research_points = 51
	var older_file := FileAccess.open(path, FileAccess.WRITE)
	older_file.store_string(JSON.stringify(older, "\t"))
	older_file.close()
	var remigrated := MetaStore.new(path, true)
	check(remigrated.load_state() and remigrated.state.data.kennel_data.persistent_dogs == expected.kennel_data.persistent_dogs and remigrated.state.data.currency.research_points == 51, "Different old Meta revision reuses the persisted identity namespace while retaining its actual currency")
	check(FileAccess.get_sha256(store.migration_identity_path) == identity_sha, "Migration retry never replaces its original identity receipt")
	observations["migration_backup"] = store.migration_backup_path
	observations["old_meta_sha256"] = original_sha
	observations["migration_identity_receipt"] = store.migration_identity_path


func _write_failure() -> void:
	var path: String = report_path.get_base_dir().path_join("failed-transaction.json")
	var store := FaultStore.new(path, true)
	var manager := Ownership.new(store)
	check(manager.open(), "Transactional individual kennel initializes")
	var ids: Array = manager.eligible_individual_ids().slice(0, 2)
	var members := _members(manager.state_data(), ids)
	check(manager.individual_begin("FAIL_WRITE_RUN", ids), "Initial participation reservation commits")
	var run := _run_data(members, "FAIL_WRITE_RUN")
	var battle: Dictionary = {"units": [{"id": "RUN_DOG_1", "kind": "PLAYER", "state": {"hp": 0}}]}
	var original: Dictionary = store.state.export_data()
	var sha: String = FileAccess.get_sha256(path)
	store.fail_next = true
	check(not manager.individual_checkpoint("FAIL_WRITE_RUN", run, battle) and manager.error_message == "CONTROLLED_META_WRITE_FAILURE", "Failed Meta archive reports failure instead of pretending permanent death committed")
	check(store.state.export_data() == original and FileAccess.get_sha256(path) == sha, "Failed write leaves both committed Meta memory and file untouched")
	store.fail_next = false
	check(manager.individual_checkpoint("FAIL_WRITE_RUN", run, battle), "Exact death checkpoint can retry after storage failure")
	check(manager.get_individuals()[ids[0]].life_status == "DEAD" and manager.get_individuals()[ids[0]].history.deaths == 1, "Successful retry commits exactly one permanent death")
	var reopened := Ownership.new(MetaStore.new(path, true))
	check(reopened.open() and reopened.get_individuals()[ids[0]] == manager.get_individuals()[ids[0]], "New store process-equivalent load preserves death event and identity")
	check(reopened.individual_checkpoint("FAIL_WRITE_RUN", run, battle) and reopened.get_individuals()[ids[0]].history.deaths == 1, "Repeated death checkpoint after restart stays idempotent")


func _strict_validation() -> void:
	var manager := Ownership.new(MetaStore.new(report_path.get_base_dir().path_join("strict-meta.json"), true))
	check(manager.open(), "Strict schema profile initializes")
	var original: Dictionary = manager.store.state.export_data()
	var id: String = manager.get_individuals().keys()[0]
	for key: String in ["schema_version", "persistent_dog_id", "base_stats", "life_status", "rest_adventures_remaining"]:
		var changed: Dictionary = original.duplicate(true)
		changed.kennel_data.persistent_dogs[id].erase(key)
		check(not MetaState.new(true).import_data(changed), "Missing individual field is rejected: " + key)
	var changed: Dictionary = original.duplicate(true)
	changed.kennel_data.persistent_dogs[id]["future_unknown"] = true
	check(not MetaState.new(true).import_data(changed), "Unknown individual fields cannot bypass version and whitelist")
	changed = original.duplicate(true)
	changed.meta_version = 99
	check(not MetaState.new(true).import_data(changed), "Unknown future Meta version is rejected")
	changed = original.duplicate(true)
	changed.kennel_data.kennel_version = 99
	check(not MetaState.new(true).import_data(changed), "Unknown future Kennel version is rejected")
	changed = original.duplicate(true)
	changed.kennel_data.persistent_dogs[id].generation_seed = 9007199254740992
	check(not MetaState.new(true).import_data(changed), "Meta generation seeds cannot exceed exact JSON-safe range")
	changed = original.duplicate(true)
	changed.kennel_data.persistent_dogs[id].life_status = "DEAD"
	check(not MetaState.new(true).import_data(changed), "Dead state cannot exist without an actual death record")
	for side_value: String in ["{broken", '{"version":99,"profile_namespace":"0123456789abcdef0123456789abcdef"}']:
		var path: String = report_path.get_base_dir().path_join("protected-identity-%d.json" % side_value.length())
		var legacy := MetaStore.new(path)
		check(legacy.load_state(), "Create independent old Meta for migration identity protection")
		var original_sha: String = FileAccess.get_sha256(path)
		var side := FileAccess.open(path + ".individual-migration.json", FileAccess.WRITE)
		side.store_string(side_value)
		side.close()
		var protected := MetaStore.new(path, true)
		check(not protected.load_state() and protected.read_only and FileAccess.get_sha256(path) == original_sha and FileAccess.get_file_as_string(path + ".individual-migration.json") == side_value, "Corrupt or future identity receipt preserves both old Meta and receipt under read-only protection")


func _terminal_backup() -> void:
	var path: String = report_path.get_base_dir().path_join("terminal-archive-backup.json")
	var service := MetaService.new(path, true)
	var manager := Ownership.new(service.store)
	check(manager.open(), "Terminal backup profile initializes through actual Store")
	var ids: Array = manager.eligible_individual_ids().slice(0, 2)
	var members := _members(manager.state_data(), ids)
	check(manager.individual_begin("TERMINAL_BACKUP", ids), "Terminal backup reserves initial participants")
	var run := _run_data(members, "TERMINAL_BACKUP", "DEFEAT", true)
	run.run.members[0].is_alive = false
	run.run.members[0].current_hp = 0
	run.run.state.death_history.append({"run_member_id": "RUN_DOG_1", "node_id": "C1_N1"})
	check(manager.individual_checkpoint("TERMINAL_BACKUP", run) and manager.individual_finish("TERMINAL_BACKUP", run), "Actual permanent lifecycle checkpoint and finish commit separately")
	var summary: Dictionary = Dogs._run_values(run)
	summary["recruit_offer_history"] = []
	summary["debug_assisted"] = false
	check(service.stage_reward("TERMINAL_BACKUP", summary), "Existing Meta reward staging follows individual finish")
	check(manager.commit_run("TERMINAL_BACKUP", summary), "Existing template archive is the final Meta write before Run close")
	var backup: Variant = JSON.parse_string(FileAccess.get_file_as_string(path + ".bak"))
	check(backup.kennel_data.persistent_dogs[ids[0]].life_status == "DEAD" and backup.kennel_data.individual_runs.TERMINAL_BACKUP.settled, "Normal terminal backup already contains permanent death and completed lifecycle ledger")
	var corrupt := FileAccess.open(path, FileAccess.WRITE)
	corrupt.store_string("{controlled-after-terminal-corruption")
	corrupt.close()
	var recovered := MetaStore.new(path, true)
	check(recovered.load_state() and recovered.state.data.kennel_data.persistent_dogs[ids[0]].life_status == "DEAD" and recovered.state.data.kennel_data.persistent_dogs[ids[0]].history.deaths == 1 and recovered.state.data.kennel_data.individual_runs.TERMINAL_BACKUP.settled, "Actual .bak recovery after legal terminal ordering cannot revive the latest dead dog")


func _size_observation() -> void:
	var measurements: Array = []
	for count: int in [100, 500]:
		var store := MetaStore.new(report_path.get_base_dir().path_join("population-%d.json" % count), true)
		var manager := Ownership.new(store)
		check(manager.open(), "Population benchmark profile initializes")
		var data: Dictionary = store.state.export_data()
		while data.kennel_data.persistent_dogs.size() < count:
			var index: int = data.kennel_data.persistent_dogs.size()
			var id: String = "POPULATION_%d_%d" % [count, index]
			data.kennel_data.persistent_dogs[id] = DogRecord.create("DOG_A" if index % 2 == 0 else "DOG_B", id, 10000 + index, 20000 + index, "观察伙伴%d" % index)
		var started: int = Time.get_ticks_usec()
		check(store.save_data(data), "Pure-value population commits with strict validation: %d" % count)
		var save_usec: int = Time.get_ticks_usec() - started
		started = Time.get_ticks_usec()
		var reopened := MetaStore.new(store.save_path, true)
		check(reopened.load_state() and reopened.state.export_data() == data, "Population round trip preserves every individual: %d" % count)
		var load_usec: int = Time.get_ticks_usec() - started
		started = Time.get_ticks_usec()
		var ids: Array = Dogs.eligible_ids(reopened.state.data.kennel_data)
		var eligibility_usec: int = Time.get_ticks_usec() - started
		check(ids.size() == count, "Every benchmark dog remains a distinct eligible identity")
		measurements.append({"individuals": count, "save_usec": save_usec, "load_usec": load_usec,
			"eligibility_usec": eligibility_usec, "bytes": FileAccess.get_file_as_bytes(store.save_path).size(),
			"static_memory_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC))})
	observations["population_measurements"] = measurements
	observations["population_scope"] = "ACTUAL_META_STORE_WRITE_READ_AND_ELIGIBILITY; NO_KENNEL_UI_RENDER_BENCHMARK"

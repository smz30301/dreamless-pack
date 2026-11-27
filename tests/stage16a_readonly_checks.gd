extends SceneTree

const Store = preload("res://meta/meta_store.gd")
const Ownership = preload("res://meta/character_ownership_manager.gd")
const Builds = preload("res://meta/meta_build_service.gd")
const Validation = preload("res://meta/build_validation_service.gd")
const Individuals = preload("res://meta/persistent_dog_service.gd")
var report_path: String = ""
var checks: int = 0
var failures: Array[String] = []


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="): report_path = argument.trim_prefix("--report=")
	_run.call_deferred()


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition: failures.append(description)


func _run() -> void:
	if report_path.is_empty(): quit(1); return
	DirAccess.make_dir_recursive_absolute(report_path.get_base_dir())
	var store := Store.new(report_path.get_base_dir().path_join("readonly-meta.json"), true)
	var owner_service := Ownership.new(store)
	var builds := Builds.new(store)
	check(owner_service.open() and builds.open(), "Create a real initialized permanent Build and ownership profile")
	var before: Dictionary = store.state.export_data()
	var disk_hash: String = FileAccess.get_sha256(store.save_path)
	var ids: Array[String] = owner_service.eligible_individual_ids()
	check(ids.size() == 4, "Fresh profile exposes the four eligible actual permanent identities")
	check(owner_service.open() and owner_service.ensure_departure_roster() and store.state.export_data() == before and FileAccess.get_sha256(store.save_path) == disk_hash, "Initialized ownership and sufficient departure queries preserve every value and exact save bytes")
	var id: String = ids[0]
	var dog: Dictionary = owner_service.get_individual(id)
	dog.base_stats.max_hp += 100
	dog.adventure_history.append({"controlled_mutation": true})
	dog.display_name = "MUTATED_COPY"
	var dogs: Dictionary = owner_service.get_individuals()
	dogs[id].history.runs += 100
	dogs[id].base_stats.clear()
	dogs.clear()
	ids.clear()
	check(store.state.export_data() == before, "Mutating all returned ownership values cannot alter any nested permanent state")
	check(owner_service.get_individual("UNKNOWN").is_empty(), "Unknown permanent identity returns an independent empty value")
	var access: Dictionary = Validation.permissions(store.state.data)
	access.individual_dogs[id].display_name = "MUTATED_PERMISSION"
	access.skills.clear()
	check(store.state.export_data() == before, "Public frozen permissions remain deep isolated from live permanent state")
	var valid: Dictionary = builds.get_preset(builds.selected_id())
	for _sample: int in 10:
		var cases: Array = [valid, {}, null, "INVALID"]
		var unknown: Dictionary = valid.duplicate(true)
		unknown.selected_persistent_dog_ids[0] = "UNKNOWN"
		cases.append(unknown)
		var duplicate: Dictionary = valid.duplicate(true)
		duplicate.selected_persistent_dog_ids[1] = duplicate.selected_persistent_dog_ids[0]
		cases.append(duplicate)
		for preset: Variant in cases:
			var legacy_errors: Array[String] = Validation.errors(preset, Validation.permissions(store.state.data))
			check(Validation.errors_for_meta(preset, store.state.data) == legacy_errors, "Borrowed validation preserves the full original rejection list and ordering")
		check(store.state.export_data() == before, "All validation paths leave live data unchanged")
	var selected: String = valid.selected_persistent_dog_ids[0]
	for status: String in ["MISSING", "DEAD", "ALIVE"]:
		store.state.data.kennel_data.persistent_dogs[selected].life_status = status
		var current_errors: Array[String] = Validation.errors(valid, Validation.permissions(store.state.data))
		check(Validation.errors_for_meta(valid, store.state.data) == current_errors, "Each invocation reads the current life state without stale legality caching")
		check(owner_service.eligible_individual_ids() == Individuals.eligible_ids(store.state.data.kennel_data), "Eligibility reads current permanent conditions without exposing mutable state")
	store.state.data = before.duplicate(true)
	store.state.data.kennel_data.persistent_dogs[selected].rest_adventures_remaining = 1
	check(not Validation.errors_for_meta(valid, store.state.data).is_empty() and not owner_service.eligible_individual_ids().has(selected), "A newly resting dog immediately becomes unavailable without cached permissions")
	store.state.data.kennel_data.persistent_dogs[selected].rest_adventures_remaining = 0
	check(Validation.errors_for_meta(valid, store.state.data).is_empty() and owner_service.eligible_individual_ids().has(selected), "A recovered dog immediately becomes available without stale legality")
	store.state.data = before.duplicate(true)
	var legacy_store := Store.new(report_path.get_base_dir().path_join("legacy-meta.json"))
	var legacy_owner := Ownership.new(legacy_store)
	check(legacy_owner.open() and legacy_owner.get_individuals().is_empty() and legacy_owner.get_individual(id).is_empty(), "Legacy template ownership has no fabricated individual records")
	check(store.state.export_data() == before and FileAccess.get_sha256(store.save_path) == disk_hash, "Read-only queries and validation retain exact permanent state and save bytes")
	var result: Dictionary = {"passed": failures.is_empty(), "complete": true, "checks": checks, "failures": failures,
		"scope": "Ownership returned-value isolation; identical strict validation; live-state refresh; no player save access"}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	quit(0 if failures.is_empty() else 1)

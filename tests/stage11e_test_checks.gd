extends "res://tests/stage11d_test_checks.gd"

const NormalCatalog11E = preload("res://characters/normal_character_catalog.gd")
const CatalogDataChecks11E = preload("res://tests/stage11e_data_checks.gd")
const PARTS11E: Array[String] = ["catalog", "metadata", "foundation", "skills", "traits", "offers", "lab"]
const PART_HELPERS11E: Dictionary = {
	"metadata": preload("res://tests/stage11e_metadata_checks.gd"),
	"foundation": preload("res://tests/stage11e_foundation_checks.gd"),
	"skills": preload("res://tests/stage11e_skills_checks.gd"),
	"traits": preload("res://tests/stage11e_traits_checks.gd"),
	"offers": preload("res://tests/stage11e_offers_checks.gd"),
	"lab": preload("res://tests/stage11e_lab_checks.gd"),
}
var ecosystem_observations: Dictionary = {}
var completed_parts_11e: Array[String] = []


func _run() -> void:
	requested_part = "all"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--part="):
			requested_part = argument.trim_prefix("--part=")
	if report_dir == "res://../reports/battle-stage5/battle/":
		report_dir = "res://../reports/battle-stage11e/stage11e/"
	check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir)) == OK, "Stage 11E report directory is available")
	root.size = Vector2i(1280, 800)
	var definitions_before := definitions_snapshot_11e()
	if requested_part == "all":
		for part: String in PARTS11E:
			await run_part_11e(part)
	elif PARTS11E.has(requested_part):
		await run_part_11e(requested_part)
	else:
		check(false, "Unknown Stage 11E part: " + requested_part)
	check_resource_purity_11e(definitions_before, "Stage 11E checks preserve all shared definition resources")
	if is_instance_valid(sandbox):
		sandbox.free()
	elif is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Stage 11E cleanup leaves zero orphan nodes")
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	ecosystem_observations["requested_part"] = requested_part
	ecosystem_observations["completed_parts"] = completed_parts_11e.duplicate()
	write_json_11bc("checks-" + mode + ".json", {"part": requested_part, "completed_parts": completed_parts_11e, "checks": results.size(), "failures": failures, "passed": failures == 0, "results": results})
	write_json_11bc("observations-" + mode + ".json", ecosystem_observations)
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)


func run_part_11e(part: String) -> void:
	if part == "catalog":
		catalog_tests_11e()
		completed_parts_11e.append(part)
		return
	if not PART_HELPERS11E.has(part):
		check(false, "Stage 11E part is not implemented yet: " + part)
		return
	var helper_script: GDScript = PART_HELPERS11E[part] as GDScript
	if helper_script == null or helper_script.get_instance_base_type() != "Resource":
		check(false, "Stage 11E helper must extend Resource: " + part)
		return
	var helper: Resource = helper_script.new() as Resource
	if helper == null or not helper.has_method("run"):
		check(false, "Stage 11E helper lacks run(suite): " + part)
		return
	var assertion_count := results.size()
	await helper.call("run", self)
	if results.size() == assertion_count:
		check(false, "Stage 11E helper executed no checks: " + part)
		return
	completed_parts_11e.append(part)


func catalog_tests_11e() -> void:
	var expected: Dictionary = CatalogDataChecks11E.EXPECTED
	var expected_ids: Array = expected.keys()
	var actual_ids: Array = NormalCatalog11E.CHARACTERS.keys()
	expected_ids.sort()
	actual_ids.sort()
	check(actual_ids == expected_ids and actual_ids.size() == 16, "NORMAL catalog contains exactly the sixteen approved template IDs")
	check(NormalCatalog11E.get_characters().size() == 16 and NormalCatalog11E.validate_all().is_empty(), "All sixteen typed NORMAL definitions validate")
	check(NormalCatalog11E.get_character("UNKNOWN_TEMPLATE") == null, "Unknown NORMAL template IDs return null")
	check(NormalCatalog11E.get_character("DOG_A") == CharacterA and NormalCatalog11E.get_character("DOG_B") == CharacterB, "Original Dog A/B definitions retain their resource identity")
	check(NormalCatalog11E.get_character("HEAVY_MASTIFF") == null and NormalCatalog11E.get_character("KILLER_HOUND") == null, "SPECIAL templates remain outside the NORMAL catalog")
	var stat_resources: Dictionary = {}
	var loadout_resources: Dictionary = {}
	var rows: Array[Dictionary] = []
	for id: String in expected:
		var definition: Resource = NormalCatalog11E.get_character(id)
		check(definition != null, "NORMAL template resolves: " + id)
		if definition == null:
			continue
		check(definition.character_kind == CharacterV2.CharacterKind.NORMAL and definition.special_profile == null, "Template has NORMAL kind and no SPECIAL profile: " + id)
		var values: Array = [definition.stats.max_hp, definition.stats.attack_power, definition.stats.agility, definition.stats.spell_power, definition.stats.composure, definition.max_ap, definition.move_range, definition.attack_range]
		check(values == expected[id] and definition.attack_ap_cost == 1, "Template prototype values match the approved data: " + id)
		check(not stat_resources.has(definition.stats.get_instance_id()) and not loadout_resources.has(definition.default_loadout.get_instance_id()), "Template owns distinct Stats and default Loadout resources: " + id)
		stat_resources[definition.stats.get_instance_id()] = true
		loadout_resources[definition.default_loadout.get_instance_id()] = true
		check(definition.default_loadout.validate(CharacterV2.CharacterKind.NORMAL).is_empty(), "Template default build validates: " + id)
		if CatalogDataChecks11E.NEW_NAMES.has(id):
			check(definition.display_name == CatalogDataChecks11E.NEW_NAMES[id], "New template preserves its approved Chinese breed name: " + id)
			check(definition.default_loadout.active_skill_ids == ["", "", ""] and definition.default_loadout.trait_id.is_empty(), "New NORMAL template starts with three empty skill slots and no Trait: " + id)
		else:
			var defaults: Array = ["bodyguard", "battering_ram", ""] if id == "DOG_A" else ["mark_prey", "rescue_step", ""]
			check(definition.default_loadout.active_skill_ids == defaults and definition.default_loadout.trait_id.is_empty(), "Original Dog A/B default build remains unchanged: " + id)
		rows.append({"template_id": id, "display_name": definition.display_name, "values": values, "skills": definition.default_loadout.active_skill_ids.duplicate(), "trait": definition.default_loadout.trait_id})
	check(Characters11D.CHARACTERS.size() == 2 and Characters11D.validate_all().is_empty(), "Both original SPECIAL templates remain separate and valid")
	ecosystem_observations["normal_templates"] = rows
	ecosystem_observations["normal_template_count"] = rows.size()


func definitions_snapshot_11e() -> Dictionary:
	return resource_snapshot_11e({
		"normal_characters": NormalCatalog11E.CHARACTERS,
		"special_characters": Characters11D.CHARACTERS,
		"skills": SkillsV2.SKILLS,
		"normal_traits": TraitCatalog11BC.TRAITS,
		"special_traits": TraitCatalog11BC.SPECIAL_TRAITS,
		"special_rules": RuleCatalog11D.RULES,
		"enemies": Catalog.TYPES,
		"cards": Sandbox.CARDS,
		"encounters": Encounters.ENCOUNTERS,
		"battlefields": Sandbox.MAPS,
		"scenarios": Sandbox.SCENARIOS,
		"stat_presets": StatPresets11BC.PRESETS,
	}) as Dictionary


func check_resource_purity_11e(before: Dictionary, description: String) -> void:
	check(definitions_snapshot_11e() == before, description)


func resource_snapshot_11e(value: Variant) -> Variant:
	return _resource_snapshot_value_11e(value, {})


func _resource_snapshot_value_11e(value: Variant, seen: Dictionary) -> Variant:
	if value is Script or typeof(value) == TYPE_RID:
		return "<ignored>"
	if value is Resource:
		var definition: Resource = value
		var instance_id := definition.get_instance_id()
		if seen.has(instance_id):
			return {"resource_ref": instance_id}
		seen[instance_id] = true
		var fields: Dictionary = {}
		var properties: Array[Dictionary] = definition.get_property_list()
		properties.sort_custom(func(a: Dictionary, b: Dictionary): return String(a.name) < String(b.name))
		for property: Dictionary in properties:
			var name: String = property.name
			if not (int(property.usage) & PROPERTY_USAGE_STORAGE) or name in ["script", "rid"]:
				continue
			var stored: Variant = definition.get(name)
			if stored is Script or typeof(stored) == TYPE_RID:
				continue
			fields[name] = _resource_snapshot_value_11e(stored, seen)
		return {"resource_id": instance_id, "fields": fields}
	if value is Dictionary:
		var dictionary: Dictionary = value
		var keys: Array = dictionary.keys()
		keys.sort_custom(func(a: Variant, b: Variant): return var_to_str(a) < var_to_str(b))
		var entries: Array = []
		for key: Variant in keys:
			if key is Script or typeof(key) == TYPE_RID:
				continue
			entries.append([_resource_snapshot_value_11e(key, seen), _resource_snapshot_value_11e(dictionary[key], seen)])
		return {"dictionary": entries}
	if value is Array:
		var entries: Array = []
		for item: Variant in value:
			entries.append(_resource_snapshot_value_11e(item, seen))
		return entries
	return var_to_str(value)

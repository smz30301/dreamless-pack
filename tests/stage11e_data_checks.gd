extends SceneTree

const NormalCatalog = preload("res://characters/normal_character_catalog.gd")
const CharacterData = preload("res://characters/character_data.gd")
const Loadout = preload("res://characters/character_loadout.gd")
const Player = preload("res://scripts/test_unit.gd")
const SkillCatalog = preload("res://skills/skill_catalog.gd")
const TraitCatalog = preload("res://traits/trait_catalog.gd")
const SpecialCatalog = preload("res://characters/special/special_character_catalog.gd")
const SkillData = preload("res://skills/skill_data.gd")
const EffectData = preload("res://combat/combat_effect_data.gd")
const ConditionData = preload("res://combat/combat_condition_data.gd")
const ScalingData = preload("res://combat/scaling_term_data.gd")
const PatternData = preload("res://combat/target_pattern.gd")
const TagData = preload("res://skills/skill_synergy_tag.gd")
const PackageData = preload("res://skills/skill_synergy_package.gd")
const Synergy = preload("res://skills/skill_synergy.gd")
const PoolHealth = preload("res://skills/skill_pool_health_validator.gd")
const LEGACY_RESOURCE_HASHES: Dictionary = {
	"bodyguard": "a3031859bfd6ad8f53d8e0a7135b9ba84bfe79662bb59f96cdd2aa9a76f2f553",
	"protector_step": "43676ce0d5c6fb9a342b55afe9a392771f3c1f818a2d12f51d433c8899114ca4",
	"hold_the_line": "5518db582830a14470a00664777ed193ab9619050e1d1223e594b56741a31b31",
	"battering_ram": "586d9d2a1bb33899a432cd3f4bdc04b8fdfc8af042f03c0ccea365455a4bc91e",
	"heavy_blow": "b51d8d0f2ca4bb06338bb4b82abbdf4754d040c507f834195821e3880513974c",
	"cleave": "ccf13b4f737c41c321d03a7903f8272b473a7a5ca9fff9e416f6ad63aa17a13f",
	"backstab": "d08465d9940ca04a92c8a7b0ef4dcf06a676a92de7e10d26d7f141cfeea9dac8",
	"pounce": "b9606a6e6a8cce6252e2f282d0cea4c15cf0558c5965dd638f3c1634d0d0da79",
	"execute": "6ba034bb0032463e2a7970e1f25250cdc169acb6339371585208b2a0d6925aa5",
	"arcane_bolt": "35f2e598b525704463e8fcedfe0f14af86453c44f864e1e700b601803a3fadb3",
	"gravity_grip": "fdd36b277698e03e8e01f4e91a108d69b5bb4b45a8d488ffec11eb6474c13792",
	"arcane_burst": "cbce5ba77d79f6b3d6736ccad0b3de205b92b780c4d7fa2eeb7cbb611d1c7a9e",
	"rescue_step": "929dcca1a8935e9a36e8e71ea8a90560c758076e6168c83cbaffb781ee4c6615",
	"mend": "6c6b0b3bf3a78e5af0112e6279414980b360fab1c82ca113843b3c60ff58ff9d",
	"calm_rally": "de55ee4082acbee8f87e785b6b20da2dd0bc0ae9e940728589886308bcc768d8",
	"mark_prey": "706ece63bf5b291b9d5058e1ceb52d993c56a03bebeab0c3a40b73d953610441",
	"binding_curse": "81e36fdf97a0fa37ed1bc6c8ce9beab0658cc70806f1c4088ce80b6720429db3",
	"disrupting_howl": "1939f1c128c5c913d6a8071d1bec838db01dd1a18fcb85868be363fecd532b05",
}
const LEGACY_METADATA: Dictionary = {
	"bodyguard": [[0],[],[0]],
	"protector_step": [[0,4,9],[],[0,2]],
	"hold_the_line": [[0],[],[0]],
	"battering_ram": [[1,5,6,9],[1,15,17],[1,3,7]],
	"heavy_blow": [[6],[1,15],[1,7]],
	"cleave": [[6],[1,9,15],[1,2,7]],
	"backstab": [[6],[1,15],[1,7]],
	"pounce": [[4,6,9],[1,15],[1,2,7]],
	"execute": [[6],[1,6,15],[1,7]],
	"arcane_bolt": [[6],[1,15],[1,6,7]],
	"gravity_grip": [[5,6,9],[1,15,17],[1,3,6,7]],
	"arcane_burst": [[6],[1,9,15],[1,2,6,7]],
	"rescue_step": [[9],[],[0,2]],
	"mend": [[8],[15],[5,6,7]],
	"calm_rally": [[],[7,15],[5,7]],
	"mark_prey": [[1],[],[1,4]],
	"binding_curse": [[3],[],[4]],
	"disrupting_howl": [[2],[],[4]],
}
const PLANNED_NEW_METADATA: Dictionary = {
	"shield_bash": {"family":0,"setup_tags":[2,6],"payoff_tags":[0,1,15],"package_tags":[0,1,4,7]},
	"brace": {"family":0,"setup_tags":[19],"payoff_tags":[],"package_tags":[0]},
	"interpose": {"family":0,"setup_tags":[0,9],"payoff_tags":[],"package_tags":[0,2]},
	"guard_breaker": {"family":1,"setup_tags":[1,6],"payoff_tags":[1,15],"package_tags":[0,1,7]},
	"follow_through": {"family":1,"setup_tags":[6],"payoff_tags":[1,5,15],"package_tags":[1,3,7]},
	"overrun": {"family":1,"setup_tags":[0,4,6,9],"payoff_tags":[1,15],"package_tags":[0,1,2,7]},
	"ambush": {"family":2,"setup_tags":[1,6],"payoff_tags":[1,4,15],"package_tags":[1,2,7]},
	"hamstring": {"family":2,"setup_tags":[3,6],"payoff_tags":[1,15],"package_tags":[1,4,7]},
	"ghost_retreat": {"family":2,"setup_tags":[0,4,9],"payoff_tags":[9],"package_tags":[0,2]},
	"chain_spark": {"family":3,"setup_tags":[6],"payoff_tags":[1,9,15],"package_tags":[1,2,6,7]},
	"arcane_barrier": {"family":3,"setup_tags":[14],"payoff_tags":[],"package_tags":[0,6]},
	"phase_exchange": {"family":3,"setup_tags":[9],"payoff_tags":[],"package_tags":[2,6]},
	"fortifying_hymn": {"family":4,"setup_tags":[8],"payoff_tags":[7,15],"package_tags":[5,6,7]},
	"inspire": {"family":4,"setup_tags":[15],"payoff_tags":[],"package_tags":[6,7]},
	"shared_burden": {"family":4,"setup_tags":[7],"payoff_tags":[7,15],"package_tags":[5,7]},
	"repulsion_pulse": {"family":5,"setup_tags":[5,9],"payoff_tags":[17],"package_tags":[2,3,4]},
	"pin_down": {"family":5,"setup_tags":[2,3],"payoff_tags":[1],"package_tags":[1,4]},
	"disrupt": {"family":5,"setup_tags":[18],"payoff_tags":[],"package_tags":[4,5]},
}
const NEW_SKILL_SPECS: Dictionary = {
	"shield_bash": ["盾击", 1, 2, 1, SkillData.TargetType.ENEMY, true, [EffectData.Type.DAMAGE, EffectData.Type.APPLY_STATUS, EffectData.Type.REMOVE_STATUS]],
	"brace": ["稳固阵脚", 1, 2, 1, SkillData.TargetType.SELF, false, [EffectData.Type.APPLY_STATUS]],
	"interpose": ["介入", 1, 2, 1, SkillData.TargetType.FRIENDLY, true, [EffectData.Type.SWAP, EffectData.Type.APPLY_STATUS]],
	"guard_breaker": ["破阵击", 1, 2, 1, SkillData.TargetType.ENEMY, true, [EffectData.Type.DAMAGE, EffectData.Type.APPLY_STATUS]],
	"follow_through": ["追势", 1, 1, 1, SkillData.TargetType.ENEMY, true, [EffectData.Type.DAMAGE]],
	"overrun": ["越阵", 2, 3, 1, SkillData.TargetType.ENEMY, true, [EffectData.Type.DAMAGE, EffectData.Type.MOVE_INTO_DEFEATED_TARGET, EffectData.Type.APPLY_STATUS]],
	"ambush": ["伏袭", 1, 2, 1, SkillData.TargetType.ENEMY, true, [EffectData.Type.DAMAGE, EffectData.Type.APPLY_STATUS]],
	"hamstring": ["断筋", 1, 2, 1, SkillData.TargetType.ENEMY, true, [EffectData.Type.DAMAGE, EffectData.Type.APPLY_STATUS]],
	"ghost_retreat": ["脱影", 1, 2, 2, SkillData.TargetType.EMPTY_HEX, false, [EffectData.Type.MOVE_SELF, EffectData.Type.APPLY_STATUS]],
	"chain_spark": ["连锁电弧", 1, 2, 3, SkillData.TargetType.ENEMY, true, [EffectData.Type.DAMAGE]],
	"arcane_barrier": ["奥术壁垒", 1, 3, 3, SkillData.TargetType.EMPTY_HEX, true, [EffectData.Type.CREATE_OBJECT]],
	"phase_exchange": ["相位互换", 1, 2, 3, SkillData.TargetType.FRIENDLY, true, [EffectData.Type.SWAP]],
	"fortifying_hymn": ["坚心颂", 2, 3, 1, SkillData.TargetType.SELF, false, [EffectData.Type.HEAL, EffectData.Type.REMOVE_STRESS]],
	"inspire": ["鼓舞", 1, 2, 2, SkillData.TargetType.FRIENDLY, true, [EffectData.Type.APPLY_STATUS]],
	"shared_burden": ["共担", 1, 2, 2, SkillData.TargetType.FRIENDLY, false, [EffectData.Type.REMOVE_STRESS, EffectData.Type.ADD_STRESS]],
	"repulsion_pulse": ["斥力波", 1, 2, 1, SkillData.TargetType.SELF, false, [EffectData.Type.PUSH]],
	"pin_down": ["钉制", 1, 2, 3, SkillData.TargetType.ENEMY, true, [EffectData.Type.APPLY_STATUS, EffectData.Type.APPLY_STATUS]],
	"disrupt": ["断术", 1, 3, 3, SkillData.TargetType.ENEMY, true, [EffectData.Type.APPLY_STATUS]],
}
const EXPECTED: Dictionary = {
	"DOG_A": [12,4,4,0,0,3,2,1],
	"DOG_B": [8,2,6,0,0,3,3,2],
	"TIANYUAN_HOUND": [12,4,4,4,4,3,2,1],
	"GERMAN_SHEPHERD": [15,5,4,1,5,3,2,1],
	"BORDER_COLLIE": [10,3,6,5,6,3,3,1],
	"GREYHOUND": [8,3,8,1,3,3,3,1],
	"LABRADOR": [14,3,3,4,7,3,2,1],
	"GOLDEN_RETRIEVER": [13,3,4,5,8,3,2,2],
	"CORGI": [13,4,3,3,6,3,2,1],
	"POODLE": [9,2,5,8,7,3,3,2],
	"HUSKY": [16,5,5,1,1,3,3,1],
	"BEAGLE": [10,5,6,2,4,3,3,1],
	"JACK_RUSSELL": [9,6,7,1,2,3,3,1],
	"SHIBA": [11,5,5,3,5,3,3,1],
	"SCHNAUZER": [11,3,4,6,6,3,2,2],
	"DOBERMAN": [12,6,6,1,3,3,3,1],
}
const NEW_NAMES: Dictionary = {
	"TIANYUAN_HOUND": "中华田园犬",
	"GERMAN_SHEPHERD": "德国牧羊犬",
	"BORDER_COLLIE": "边境牧羊犬",
	"GREYHOUND": "灵缇",
	"LABRADOR": "拉布拉多",
	"GOLDEN_RETRIEVER": "金毛",
	"CORGI": "柯基",
	"POODLE": "贵宾犬",
	"HUSKY": "哈士奇",
	"BEAGLE": "比格犬",
	"JACK_RUSSELL": "杰克罗素梗",
	"SHIBA": "柴犬",
	"SCHNAUZER": "雪纳瑞",
	"DOBERMAN": "杜宾犬",
}
var failures: int = 0
var results: Array[Dictionary] = []
var requested_part: String = "catalog"
var report_dir: String = "res://../reports/battle-stage11e/step1/"
var observations: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--part="):
			requested_part = argument.trim_prefix("--part=")
		elif argument.begins_with("--report-dir="):
			report_dir = argument.trim_prefix("--report-dir=")
	var before := definitions_snapshot()
	var metadata_before := metadata_snapshot()
	if requested_part in ["catalog", "all"]:
		await catalog_checks()
	if requested_part in ["metadata", "all"]:
		metadata_checks()
	if requested_part in ["skills", "all"]:
		await active_skill_structure_checks()
	if requested_part not in ["catalog", "metadata", "skills", "all"]:
		check(false, "Unknown or not yet implemented Stage 11E data part: " + requested_part)
	check(definitions_snapshot() == before, "Catalog tests preserve every NORMAL and SPECIAL shared definition")
	check(metadata_snapshot() == metadata_before, "Data checks do not mutate shared synergy metadata")
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Catalog fixture cleanup leaves no orphan nodes")
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	write_json("checks-" + mode + ".json", {"part": requested_part, "checks": results.size(), "failures": failures, "passed": failures == 0, "results": results})
	write_json("observations-" + mode + ".json", observations)
	print("Stage 11E data ", requested_part, ": ", results.size(), " checks, ", failures, " failures")
	quit(0 if failures == 0 else 1)


func catalog_checks() -> void:
	check(NormalCatalog.CHARACTERS.size() == 16, "NORMAL template catalog contains exactly 16 characters")
	check(NormalCatalog.get_characters().size() == 16, "Typed NORMAL template list contains all 16 characters")
	check(NormalCatalog.validate_all().is_empty(), "All NORMAL templates pass catalog validation")
	check(NormalCatalog.get_character("UNKNOWN_TEMPLATE") == null, "Unknown template IDs return null")
	check(NormalCatalog.get_character("HEAVY_MASTIFF") == null and NormalCatalog.get_character("KILLER_HOUND") == null, "SPECIAL templates remain outside NORMAL catalog")
	check(NormalCatalog.get_character("DOG_A") == preload("res://characters/data/dog_a.tres"), "Dog A uses its original shared definition")
	check(NormalCatalog.get_character("DOG_B") == preload("res://characters/data/dog_b.tres"), "Dog B uses its original shared definition")
	check(SpecialCatalog.CHARACTERS.size() == 2 and SpecialCatalog.validate_all().is_empty(), "Both original SPECIAL profiles remain valid")
	var rows: Array[Dictionary] = []
	var stat_resources: Dictionary = {}
	var loadout_resources: Dictionary = {}
	for id: String in EXPECTED:
		var definition: CharacterData = NormalCatalog.get_character(id)
		check(definition != null, "NORMAL template resolves: " + id)
		if definition == null:
			continue
		check(definition.character_kind == CharacterData.CharacterKind.NORMAL and definition.special_profile == null, "Template is NORMAL and has no special profile: " + id)
		check(definition_vector(definition) == EXPECTED[id], "Prototype HP/Attack/Agility/Spell/Composure/AP/Move/Range match: " + id)
		check(definition.attack_ap_cost == 1, "Basic attack costs one AP: " + id)
		check(not stat_resources.has(definition.stats.get_instance_id()), "Stats resource is distinct from other templates: " + id)
		check(not loadout_resources.has(definition.default_loadout.get_instance_id()), "Default loadout resource is distinct from other templates: " + id)
		stat_resources[definition.stats.get_instance_id()] = true
		loadout_resources[definition.default_loadout.get_instance_id()] = true
		check(definition.default_loadout.validate(CharacterData.CharacterKind.NORMAL).is_empty(), "Default loadout validates without a class requirement: " + id)
		var properties: Array[String] = []
		for entry: Dictionary in definition.get_property_list():
			properties.append(entry.name)
		check(not properties.has("role") and not properties.has("class_id") and not properties.has("allowed_skill_families"), "Template has no role, class or family gate: " + id)
		check(not properties.has("individual_name") and not properties.has("trauma") and not properties.has("run_count") and not properties.has("permanent_history"), "Template does not contain persistent individual history: " + id)
		if NEW_NAMES.has(id):
			check(definition.display_name == NEW_NAMES[id], "UTF-8 breed display name matches request: " + id)
			check(definition.default_loadout.active_skill_ids == ["", "", ""] and definition.default_loadout.trait_id.is_empty(), "New template starts with exactly three empty skills and no trait: " + id)
		else:
			var defaults: Array = ["bodyguard", "battering_ram", ""] if id == "DOG_A" else ["mark_prey", "rescue_step", ""]
			check(definition.default_loadout.active_skill_ids == defaults and definition.default_loadout.trait_id.is_empty(), "Original Dog A/B default build is unchanged: " + id)
		for skill_id: String in SkillCatalog.SKILLS:
			var configured := Loadout.new()
			configured.active_skill_ids.assign([skill_id, "", ""])
			check(configured.validate(definition.character_kind).is_empty(), "Every NORMAL skill can be equipped by " + id + ": " + skill_id)
		for trait_id: String in TraitCatalog.TRAITS:
			var configured := Loadout.new()
			configured.trait_id = trait_id
			check(configured.validate(definition.character_kind).is_empty(), "Every NORMAL trait can be equipped by " + id + ": " + trait_id)
		var actor := Player.new()
		actor.character_data = definition
		root.add_child(actor)
		var second := Player.new()
		second.character_data = definition
		root.add_child(second)
		check(runtime_vector(actor) == EXPECTED[id], "Real Player instance copies all prototype fields: " + id)
		check(actor.hp == definition.max_hp and actor.ap == definition.max_ap and actor.attack_damage == definition.stats.attack_power and actor.get_speed() == definition.stats.agility, "Real Player starts alive with full HP/AP and correct basic damage/initiative: " + id)
		check(not actor.selected and actor.get_active_skills().size() == (0 if NEW_NAMES.has(id) else 2), "Player selection and default skill slots initialize correctly: " + id)
		check(actor.loadout != definition.default_loadout and actor.loadout != second.loadout, "Each Player receives an independent loadout copy: " + id)
		var shared_before := definition_fingerprint(definition)
		actor.hp = 1
		actor.ap = 0
		actor.attack_power += 7
		actor.agility += 3
		actor.spell_power += 2
		actor.composure += 4
		actor.loadout.active_skill_ids[0] = "arcane_bolt"
		actor.skill_cooldowns["arcane_bolt"] = 2
		check(definition_fingerprint(definition) == shared_before, "Runtime HP/AP/stats/loadout/cooldown mutations never write the template: " + id)
		check(runtime_vector(second) == EXPECTED[id] and second.hp == definition.max_hp and second.ap == definition.max_ap and second.loadout.active_skill_ids == definition.default_loadout.active_skill_ids and second.skill_cooldowns.is_empty(), "A second instance is unaffected by the first instance: " + id)
		var mixed := Loadout.new()
		mixed.active_skill_ids.assign(["bodyguard", "arcane_bolt", "mark_prey"])
		mixed.trait_id = "thick_fur"
		check(mixed.validate(definition.character_kind).is_empty() and actor.try_set_loadout(mixed) and actor.get_active_skills().size() == 3 and actor.get_trait() == TraitCatalog.get_trait("thick_fur"), "Real Player accepts a mixed-family NORMAL build: " + id)
		rows.append({"template_id": id, "display_name": definition.display_name, "stats": definition_vector(definition).slice(0, 5), "max_ap": definition.max_ap, "move_range": definition.move_range, "basic_attack_range": definition.attack_range, "basic_attack_damage": definition.attack_damage, "default_skills": definition.default_loadout.active_skill_ids.duplicate(), "default_trait": definition.default_loadout.trait_id})
		actor.free()
		second.free()
	check(definition_vector(SpecialCatalog.get_character("HEAVY_MASTIFF")) == [50, 5, 1, 0, 8, 3, 1, 1], "Heavy Mastiff keeps its original stats and movement")
	check(definition_vector(SpecialCatalog.get_character("KILLER_HOUND")) == [10, 8, 8, 0, 1, 3, 3, 1], "Killer Hound keeps its original stats and movement")
	check(SpecialCatalog.get_profile("HEAVY_MASTIFF").fixed_skill_ids == ["bodyguard", "hold_the_line", "battering_ram"] and SpecialCatalog.get_profile("HEAVY_MASTIFF").fixed_trait_id.is_empty(), "Heavy Mastiff fixed build remains unchanged")
	check(SpecialCatalog.get_profile("KILLER_HOUND").fixed_skill_ids == ["backstab", "pounce", "execute"] and SpecialCatalog.get_profile("KILLER_HOUND").fixed_trait_id == "blood_scent", "Killer Hound fixed build remains unchanged")
	observations["normal_templates"] = rows
	observations["normal_template_count"] = rows.size()
	observations["new_template_count"] = NEW_NAMES.size()
	await process_frame


func definition_vector(definition: CharacterData) -> Array:
	return [definition.stats.max_hp, definition.stats.attack_power, definition.stats.agility, definition.stats.spell_power, definition.stats.composure, definition.max_ap, definition.move_range, definition.attack_range]


func runtime_vector(actor: Player) -> Array:
	return [actor.max_hp, actor.attack_power, actor.agility, actor.spell_power, actor.composure, actor.max_ap, actor.move_range_per_ap, actor.attack_range]


func definition_fingerprint(definition: CharacterData) -> Dictionary:
	return {"id": definition.character_id, "name": definition.display_name, "marker": definition.marker, "kind": definition.character_kind, "values": definition_vector(definition), "attack_ap_cost": definition.attack_ap_cost, "skills": definition.default_loadout.active_skill_ids.duplicate(), "trait": definition.default_loadout.trait_id, "special_profile": var_to_str(definition.special_profile)}


func definitions_snapshot() -> Dictionary:
	var snapshot: Dictionary = {}
	for id: String in NormalCatalog.CHARACTERS:
		snapshot[id] = definition_fingerprint(NormalCatalog.get_character(id))
	for id: String in SpecialCatalog.CHARACTERS:
		snapshot[id] = definition_fingerprint(SpecialCatalog.get_character(id))
	return snapshot


func check(passed: bool, message: String) -> void:
	results.append({"passed": passed, "message": message})
	if not passed:
		failures += 1
	print("PASS: " if passed else "FAIL: ", message)


func metadata_checks() -> void:
	for tag: int in TagData.Tag.values():
		check(TagData.is_valid(tag) and not TagData.tag_name(tag).is_empty() and not TagData.display_name(tag).is_empty() and not TagData.describe(tag).is_empty(), "Synergy tag has a stable ID, Chinese label and explicit meaning: " + TagData.tag_name(tag))
	check(TagData.Tag.size() >= 19 and not TagData.is_valid(-1) and not TagData.is_valid(999), "Tag taxonomy includes required states and rejects unknown values")
	check(PackageData.Package.size() == 8, "Package taxonomy contains exactly eight organizational packages")
	for package: int in PackageData.Package.values():
		check(PackageData.is_valid(package) and not PackageData.display_name(package).is_empty() and not PackageData.describe(package).is_empty(), "Package metadata is readable and valid: " + PackageData.package_name(package))
	check(not PackageData.is_valid(-1) and not PackageData.is_valid(999), "Package taxonomy rejects unknown values")
	for id: String in LEGACY_METADATA:
		var skill: SkillData = SkillCatalog.get_skill(id)
		check(skill != null, "Original formal skill remains available: " + id)
		if skill == null:
			continue
		var expected: Array = LEGACY_METADATA[id]
		check(skill.setup_tags == expected[0] and skill.payoff_tags == expected[1] and skill.package_tags == expected[2], "Original skill receives only its declared synergy metadata: " + id)
		check(Synergy.validate_metadata(skill).is_empty(), "Formal skill metadata contains known unique tags: " + id)
		check(legacy_resource_hash(skill.resource_path) == LEGACY_RESOURCE_HASHES[id], "Every original byte-normalized mechanical/description field is unchanged: " + id)
		check(skill.availability_scope == SkillData.AvailabilityScope.NORMAL_LIBRARY and skill.allowed_character_id.is_empty(), "Metadata adds no scope or character gate: " + id)
	var mark: SkillData = SkillCatalog.get_skill("mark_prey")
	var backstab: SkillData = SkillCatalog.get_skill("backstab")
	var ram: SkillData = SkillCatalog.get_skill("battering_ram")
	var gravity: SkillData = SkillCatalog.get_skill("gravity_grip")
	var rescue: SkillData = SkillCatalog.get_skill("rescue_step")
	var pounce: SkillData = SkillCatalog.get_skill("pounce")
	var cleave: SkillData = SkillCatalog.get_skill("cleave")
	var follow := metadata_fixture("fixture_follow", [], [TagData.Tag.FORCED_MOVE], [PackageData.Package.DISPLACEMENT], SkillData.SkillFamily.MARTIAL)
	var ambush := metadata_fixture("fixture_ambush", [], [TagData.Tag.MOVE], [PackageData.Package.SKIRMISH], SkillData.SkillFamily.ASSASSINATION)
	var shield := metadata_fixture("fixture_shield", [], [TagData.Tag.GUARD], [PackageData.Package.FORTRESS], SkillData.SkillFamily.DEFENSE)
	check(Synergy.has_synergy(mark, backstab) and Synergy.has_synergy(backstab, mark), "Mark Prey and Backstab have a bidirectional-query cross-family direct synergy")
	check(Synergy.matching_tags(mark, backstab) == [TagData.Tag.VULNERABLE] and Synergy.matching_tags(backstab, mark).is_empty(), "Directed tags distinguish the supplier from the payoff")
	check(Synergy.has_synergy(ram, follow) and Synergy.has_synergy(gravity, follow), "MARTIAL and ARCANE both provide real forced-movement setup")
	check(Synergy.has_synergy(pounce, ambush), "MOVE_SELF Pounce supplies active movement to Ambush")
	check(not rescue.setup_tags.has(TagData.Tag.MOVE) and not Synergy.has_synergy(rescue, ambush), "MOVE_TARGET Rescue Step never pretends to supply active-movement memory")
	check(rescue.setup_tags.has(TagData.Tag.POSITION) and Synergy.has_synergy(rescue, cleave), "Rescue Step supplies positioning for a self-centered area attack")
	check(Synergy.has_synergy(SkillCatalog.get_skill("bodyguard"), shield), "Guard setup feeds an explicit own-guard payoff")
	check(not Synergy.has_synergy(mark, mark) and not Synergy.has_synergy(null, mark), "Synergy excludes self edges and null definitions")
	check(Synergy.is_complement(backstab, [mark]) and not Synergy.is_complement(SkillCatalog.get_skill("bodyguard"), [mark]), "Complement is determined by real setup/payoff intersection")
	check(Synergy.is_bridge(pounce, [rescue]) and Synergy.introduced_tags(pounce, [rescue]).has(TagData.Tag.MOVE), "Bridge shares a package and introduces a previously absent mechanic")
	check(not Synergy.is_bridge(rescue, [rescue]) and not Synergy.is_bridge(null, [mark]), "Bridge rejects unchanged metadata and null candidates")
	var same_package := metadata_fixture("fixture_same_package", [], [], mark.package_tags, mark.skill_family)
	check(not Synergy.has_synergy(mark, same_package), "Package membership alone never creates a direct synergy")
	var ranged_a := metadata_fixture("fixture_ranged_a", [], [], [PackageData.Package.ARCANE_ENGINE], SkillData.SkillFamily.ARCANE)
	var ranged_b := metadata_fixture("fixture_ranged_b", [], [], [PackageData.Package.ARCANE_ENGINE], SkillData.SkillFamily.ARCANE)
	ranged_a.range = 3
	ranged_b.range = 3
	check(not Synergy.has_synergy(ranged_a, ranged_b), "Shared range and family are context, not a fabricated direct edge")
	var directed := Synergy.get_directed_edges([backstab, mark, mark])
	check(directed.size() == 1 and directed[0].setup_skill_id == mark.id and directed[0].payoff_skill_id == backstab.id, "Directed edge enumeration deduplicates and sorts definitions")
	check(Synergy.get_directed_edges([mark, backstab]) == directed and Synergy.direct_synergy_count([mark, backstab, mark]) == 1, "Graph output is deterministic and undirected counts avoid double counting")
	var invalid := metadata_fixture("fixture_invalid", [999], [TagData.Tag.GUARD, TagData.Tag.GUARD], [999], SkillData.SkillFamily.DEFENSE)
	check(Synergy.validate_metadata(invalid).size() == 3, "Metadata validation reports unknown and duplicate tags explicitly")
	var scoped := metadata_fixture("fixture_scope", [], [], [], SkillData.SkillFamily.UNIVERSAL)
	scoped.availability_scope = SkillData.AvailabilityScope.SPECIAL_FIXED
	var invalid_report := PoolHealth.inspect_pool([mark, mark, scoped, null, invalid])
	check(invalid_report.errors.size() >= 6 and int(invalid_report.skill_count) == 2, "Pool health rejects duplicates, special scope, null entries and invalid metadata")
	var report := PoolHealth.inspect_pool(SkillCatalog.SKILLS.values())
	check(int(report.skill_count) == SkillCatalog.SKILLS.size() and report.errors.is_empty(), "Current registered library is counted honestly and has valid structural metadata")
	check(int(report.direct_edge_count) == Synergy.direct_synergy_count(SkillCatalog.SKILLS.values()), "Pool direct-edge metric comes from the same pure graph query")
	check(int(report.cross_family_direct_edge_count) > 0 and int(report.standalone_skill_count) > 0, "Health report records real cross-family links and permits standalone skills")
	check(int(report.linked_skill_count) + int(report.standalone_skill_count) == int(report.skill_count), "Linked and standalone metrics account for every formal skill")
	check(report.packages.size() == 8 and report.setup_tag_coverage.size() == TagData.Tag.size() and report.payoff_tag_coverage.size() == TagData.Tag.size(), "Health report includes all package and tag coverage dimensions")
	check(not PoolHealth.validate_pool(SkillCatalog.SKILLS.values(), 999).is_empty(), "Strict validator reports a caller-specified wrong pool size")
	var reordered: Array = SkillCatalog.SKILLS.values()
	reordered.reverse()
	check(PoolHealth.inspect_pool(reordered) == report, "Pool health is deterministic across candidate input order")
	var test_skill: SkillData = SkillCatalog.get_skill("ground_slam_test")
	check(test_skill.setup_tags.is_empty() and test_skill.payoff_tags.is_empty() and test_skill.package_tags.is_empty(), "Legacy TEST_ONLY skill remains outside formal metadata expansion")
	observations["registered_normal_skill_count"] = report.skill_count
	observations["current_pool_health"] = report
	observations["planned_new_metadata"] = PLANNED_NEW_METADATA.duplicate(true)
	observations["metadata_notes"] = ["Rescue Step only supplies POSITION; MOVE_TARGET is not active movement.", "AOE/RANGED/MELEE/ARCANE are not assigned as fake setup/payoff edges.", "The original step-2 planning table is now checked against the registered new resources in the skills part.", "MINDCARE crosses family through Disrupt preventing mental special abilities; ARCANE_ENGINE includes Spell-scaled SUPPORT."]


func active_skill_structure_checks() -> void:
	var expected_ids: Array = LEGACY_METADATA.keys() + PLANNED_NEW_METADATA.keys()
	var actual_ids: Array = SkillCatalog.SKILLS.keys()
	expected_ids.sort()
	actual_ids.sort()
	check(actual_ids == expected_ids and actual_ids.size() == 36, "NORMAL library contains exactly the approved old 18 plus new 18 skill IDs")
	check(SkillCatalog.get_skills_by_scope(SkillData.AvailabilityScope.NORMAL_LIBRARY).size() == 36, "Scope query contains exactly 36 formal NORMAL active skills")
	check(SkillCatalog.TEST_SKILLS.size() == 2 and not actual_ids.has("ground_slam_test") and not actual_ids.has("line_attack_test"), "Both existing TEST_ONLY definitions remain outside the 36-skill library")
	var family_counts: Dictionary = {}
	var rows: Array[Dictionary] = []
	for id: String in actual_ids:
		var skill: SkillData = SkillCatalog.get_skill(id)
		check(skill != null and skill.id == id and SkillCatalog.is_equippable(skill), "Registered skill resolves to its own equippable definition: " + id)
		if skill == null:
			continue
		check(skill.availability_scope == SkillData.AvailabilityScope.NORMAL_LIBRARY and not skill.sandbox_only and skill.allowed_character_id.is_empty(), "Formal skill has no special, test or character restriction: " + id)
		check(Synergy.validate_metadata(skill).is_empty(), "Registered metadata uses only distinct known tags: " + id)
		family_counts[skill.skill_family] = int(family_counts.get(skill.skill_family, 0)) + 1
		rows.append({"id": id, "display_name": skill.display_name, "family": SkillData.SkillFamily.keys()[skill.skill_family], "ap": skill.ap_cost, "cooldown": skill.cooldown, "range": skill.range, "los": skill.requires_los, "target_type": SkillData.TargetType.keys()[skill.target_type], "setup_tags": skill.setup_tags.duplicate(), "payoff_tags": skill.payoff_tags.duplicate(), "package_tags": skill.package_tags.duplicate()})
	check(family_counts.size() == 6 and not family_counts.has(SkillData.SkillFamily.UNIVERSAL), "Formal library has exactly the six requested families and no UNIVERSAL entries")
	for family: int in range(SkillData.SkillFamily.UNIVERSAL):
		check(int(family_counts.get(family, 0)) == 6, "Family has exactly six active skills: " + SkillData.SkillFamily.keys()[family])
	for id: String in NEW_SKILL_SPECS:
		var skill: SkillData = SkillCatalog.get_skill(id)
		var spec: Array = NEW_SKILL_SPECS[id]
		check(skill != null, "New definition loads without a missing script: " + id)
		if skill == null:
			continue
		check([skill.display_name, skill.ap_cost, skill.cooldown, skill.range, skill.target_type, skill.requires_los] == spec.slice(0, 6), "New Chinese name/AP/CD/range/target/LOS match the approved specification: " + id)
		var types: Array[int] = []
		for effect: EffectData in skill.effects:
			types.append(effect.effect_type)
		check(types == spec[6], "New effect sequence matches the approved mechanic: " + id)
		var metadata: Dictionary = PLANNED_NEW_METADATA[id]
		check(skill.skill_family == int(metadata.family) and skill.setup_tags == metadata.setup_tags and skill.payoff_tags == metadata.payoff_tags and skill.package_tags == metadata.package_tags, "New metadata matches the frozen step-2 planning table exactly: " + id)
	new_effect_spec_checks()
	var report := PoolHealth.inspect_pool(SkillCatalog.SKILLS.values())
	check(int(report.skill_count) == 36 and report.errors.is_empty() and report.warnings.is_empty() and bool(report.structurally_healthy), "Actual registered 36-skill pool passes structural health without warnings")
	check(int(report.linked_skill_count) >= 27 and float(report.linked_skill_ratio) >= 0.75, "At least 27 of 36 actual skills have a direct setup/payoff edge")
	check(PoolHealth.validate_pool(SkillCatalog.SKILLS.values(), 36).is_empty(), "Strict pool validator accepts the complete actual 36-skill library")
	for package_name: String in report.packages:
		var package: Dictionary = report.packages[package_name]
		check(int(package.skill_count) >= 4 and int(package.family_count) >= 2, "Actual package covers at least four skills and two families: " + package_name)
	check(int(report.cross_family_direct_edge_count) > 0 and int(report.direct_edge_count) >= int(report.cross_family_direct_edge_count), "Actual graph records cross-family links without double-counting edges")
	var combination_count: int = 0
	var runtime_equip_count: int = 0
	for definition: CharacterData in NormalCatalog.get_characters():
		var all_combinations_valid: bool = true
		for first: int in range(actual_ids.size() - 2):
			for second: int in range(first + 1, actual_ids.size() - 1):
				for third: int in range(second + 1, actual_ids.size()):
					var ids: Array[String] = [actual_ids[first], actual_ids[second], actual_ids[third]]
					all_combinations_valid = Loadout.validate_loadout(definition.character_kind, ids, []).is_empty() and all_combinations_valid
					combination_count += 1
		check(all_combinations_valid, "All 7140 distinct three-skill combinations are legal on NORMAL template: " + definition.character_id)
		var actor := Player.new()
		actor.character_data = definition
		root.add_child(actor)
		var all_runtime_equips_valid: bool = true
		for index: int in actual_ids.size():
			var loadout := Loadout.new()
			loadout.active_skill_ids.assign([actual_ids[index], actual_ids[(index + 1) % actual_ids.size()], actual_ids[(index + 12) % actual_ids.size()]])
			all_runtime_equips_valid = actor.try_set_loadout(loadout) and actor.get_active_skills().size() == 3 and all_runtime_equips_valid
			runtime_equip_count += 1
		check(all_runtime_equips_valid, "Real Player equips all 36 skills in mixed three-slot builds: " + definition.character_id)
		actor.free()
	check(combination_count == 114240 and runtime_equip_count == 576, "All 16 templates cover 114240 legal three-skill combinations and 576 actual loadout applications")
	for id: String in ["HEAVY_MASTIFF", "KILLER_HOUND"]:
		var special := SpecialCatalog.get_character(id)
		var profile := SpecialCatalog.get_profile(id)
		var illegal: Array[String] = ["arcane_barrier", "disrupt", "chain_spark"]
		check(not Loadout.validate_loadout(special.character_kind, illegal, [], profile).is_empty(), "SPECIAL fixed kit cannot acquire new NORMAL skills: " + id)
	observations["active_skill_rows"] = rows
	observations["actual_36_pool_health"] = report
	observations["legal_three_skill_combinations_checked"] = combination_count
	observations["actual_three_skill_loadout_applications"] = runtime_equip_count
	await process_frame


func new_effect_spec_checks() -> void:
	var shield: SkillData = SkillCatalog.get_skill("shield_bash")
	check_damage_spec(shield.effects[0], 1, [[ScalingData.ScalingStat.ATTACK_POWER, 0.5]], "Shield Bash")
	check(shield.effects[0].bonus_amount == 2 and condition_matches(shield.effects[0].bonus_conditions, ConditionData.ConditionType.SOURCE_HAS_STATUS, "guard", 0, ConditionData.ReadTiming.ACTION_START), "Shield Bash snapshots source Guard for its +2 bonus")
	check(shield.effects[1].status_id == "weak" and condition_matches(shield.effects[1].conditions, ConditionData.ConditionType.SOURCE_HAS_STATUS, "guard", 0, ConditionData.ReadTiming.ACTION_START), "Shield Bash Weak is conditional on the same starting Guard snapshot")
	check(shield.effects[2].recipient == EffectData.Recipient.SOURCE and shield.effects[2].status_id == "guard" and condition_matches(shield.effects[2].conditions, ConditionData.ConditionType.SOURCE_HAS_STATUS, "guard", 0, ConditionData.ReadTiming.ACTION_START), "Shield Bash consumes source Guard through a source-recipient effect")
	var brace: SkillData = SkillCatalog.get_skill("brace")
	check(radius_group_matches(brace, SkillData.TargetGroup.FRIENDLIES) and brace.effects[0].status_id == "braced" and brace.reject_existing_status == "braced" and brace.require_effective_target, "Brace is friendly radius one, skips existing Braced and requires an effective target")
	var interpose: SkillData = SkillCatalog.get_skill("interpose")
	check(not interpose.allow_self and interpose.effects[1].recipient == EffectData.Recipient.SOURCE and interpose.effects[1].status_id == "guard", "Interpose exchanges with another ally and guards only its source")
	var breaker: SkillData = SkillCatalog.get_skill("guard_breaker")
	check_damage_spec(breaker.effects[0], 2, [[ScalingData.ScalingStat.ATTACK_POWER, 0.5]], "Guard Breaker")
	check(breaker.effects[1].status_id == "vulnerable" and condition_matches(breaker.effects[1].conditions, ConditionData.ConditionType.TARGET_HAS_STATUS, "guard", 0, ConditionData.ReadTiming.ACTION_START), "Guard Breaker applies Vulnerable only from the starting target Guard snapshot")
	var follow: SkillData = SkillCatalog.get_skill("follow_through")
	check_damage_spec(follow.effects[0], 2, [[ScalingData.ScalingStat.ATTACK_POWER, 0.5]], "Follow Through")
	check(follow.effects[0].bonus_amount == 2 and condition_matches(follow.effects[0].bonus_conditions, ConditionData.ConditionType.TARGET_FORCED_MOVED_THIS_ROUND, "", 0, ConditionData.ReadTiming.ACTION_START), "Follow Through has exactly a +2 real forced-movement payoff")
	var overrun: SkillData = SkillCatalog.get_skill("overrun")
	check_damage_spec(overrun.effects[0], 3, [[ScalingData.ScalingStat.ATTACK_POWER, 0.5]], "Overrun")
	check(not overrun.require_all_effects and overrun.effects[1].recipient == EffectData.Recipient.SOURCE and condition_matches(overrun.effects[1].conditions, ConditionData.ConditionType.TARGET_DIED_FROM_THIS_ACTION, "", 0, ConditionData.ReadTiming.CURRENT), "Overrun proceeds only from this action's kill and does not require its optional move")
	check(overrun.effects[2].recipient == EffectData.Recipient.SOURCE and overrun.effects[2].status_id == "guard" and condition_matches(overrun.effects[2].conditions, ConditionData.ConditionType.SOURCE_MOVED_THIS_ACTION, "", 0, ConditionData.ReadTiming.CURRENT), "Overrun Guard depends on successful post-kill source movement")
	var ambush: SkillData = SkillCatalog.get_skill("ambush")
	check_damage_spec(ambush.effects[0], 1, [[ScalingData.ScalingStat.ATTACK_POWER, 0.5], [ScalingData.ScalingStat.AGILITY, 0.25]], "Ambush")
	check(ambush.effects[0].bonus_amount == 2 and condition_matches(ambush.effects[0].bonus_conditions, ConditionData.ConditionType.SOURCE_MOVED_AT_LEAST, "", 2, ConditionData.ReadTiming.ACTION_START), "Ambush snapshots at least two active movement hexes for its +2 bonus")
	check(ambush.effects[1].status_id == "vulnerable" and condition_matches(ambush.effects[1].conditions, ConditionData.ConditionType.SOURCE_MOVED_AT_LEAST, "", 2, ConditionData.ReadTiming.ACTION_START), "Ambush conditional Vulnerable reads active movement rather than position alone")
	var hamstring: SkillData = SkillCatalog.get_skill("hamstring")
	check_damage_spec(hamstring.effects[0], 1, [[ScalingData.ScalingStat.ATTACK_POWER, 0.5]], "Hamstring")
	check(hamstring.effects[1].status_id == "rooted" and condition_matches(hamstring.effects[1].conditions, ConditionData.ConditionType.TARGET_HAS_STATUS, "vulnerable", 0, ConditionData.ReadTiming.ACTION_START), "Hamstring snapshots Vulnerable before its damage effect")
	var ghost: SkillData = SkillCatalog.get_skill("ghost_retreat")
	check(ghost.effects[0].distance == 2 and ghost.effects[0].recipient == EffectData.Recipient.SOURCE and not ghost.effects[0].ignore_units, "Ghost Retreat is a normal two-step active self movement")
	check(ghost.effects[1].recipient == EffectData.Recipient.SOURCE and ghost.effects[1].status_id == "guard" and condition_matches(ghost.effects[1].conditions, ConditionData.ConditionType.ADJACENT_ENEMY_MIN, "", 1, ConditionData.ReadTiming.CURRENT, true), "Ghost Retreat checks its current landing position for absence of a living adjacent enemy")
	var chain: SkillData = SkillCatalog.get_skill("chain_spark")
	check_damage_spec(chain.effects[0], 2, [[ScalingData.ScalingStat.SPELL_POWER, 0.5]], "Chain Spark primary")
	check(chain.target_pattern != null and chain.target_pattern.kind == PatternData.Kind.CHAIN and chain.target_pattern.max_secondary_targets == 1 and chain.target_pattern.secondary_radius == 1 and chain.target_pattern.secondary_effects.size() == 1, "Chain Spark uses a generic CHAIN pattern with one adjacent secondary target")
	check_damage_spec(chain.target_pattern.secondary_effects[0], 1, [[ScalingData.ScalingStat.SPELL_POWER, 0.25]], "Chain Spark secondary")
	var barrier: SkillData = SkillCatalog.get_skill("arcane_barrier")
	check(barrier.effects[0].object_type == "arcane_barrier" and barrier.effects[0].object_hp == 3 and barrier.effects[0].object_blocks_movement and barrier.effects[0].object_blocks_los, "Arcane Barrier creates a three-HP runtime movement and LOS blocker")
	check(not SkillCatalog.get_skill("phase_exchange").allow_self, "Phase Exchange cannot choose its own source")
	var hymn: SkillData = SkillCatalog.get_skill("fortifying_hymn")
	check(radius_group_matches(hymn, SkillData.TargetGroup.FRIENDLIES) and not hymn.require_all_effects and hymn.require_effective_target, "Fortifying Hymn has independent friendly radius-one effects and rejects an entirely ineffective action")
	check_damage_spec(hymn.effects[0], 1, [[ScalingData.ScalingStat.SPELL_POWER, 0.25]], "Fortifying Hymn healing", EffectData.Type.HEAL)
	check(hymn.effects[1].amount == 1 and hymn.effects[1].scaling_terms.is_empty(), "Fortifying Hymn removes exactly one base stress independently of healing")
	var inspire: SkillData = SkillCatalog.get_skill("inspire")
	check(inspire.effects[0].status_id == "inspired" and inspire.reject_existing_status == "inspired", "Inspire explicitly rejects an already Inspired target")
	var burden: SkillData = SkillCatalog.get_skill("shared_burden")
	check(not burden.allow_self and burden.effects[0].amount == 2 and burden.effects[0].recipient == EffectData.Recipient.TARGET and burden.effects[1].amount == 1 and burden.effects[1].recipient == EffectData.Recipient.SOURCE and burden.require_effective_target, "Shared Burden removes two target stress and adds one source stress, never targeting self")
	var repulsion: SkillData = SkillCatalog.get_skill("repulsion_pulse")
	check(radius_group_matches(repulsion, SkillData.TargetGroup.ENEMIES) and repulsion.effects[0].distance == 1 and repulsion.require_actual_forced_move, "Repulsion Pulse is enemy radius-one Push1 and requires an actual movement")
	var pin: SkillData = SkillCatalog.get_skill("pin_down")
	check(pin.effects[0].status_id == "rooted" and pin.effects[1].status_id == "weak" and condition_matches(pin.effects[0].conditions, ConditionData.ConditionType.TARGET_HAS_STATUS, "vulnerable", 0, ConditionData.ReadTiming.ACTION_START) and condition_matches(pin.effects[1].conditions, ConditionData.ConditionType.TARGET_HAS_STATUS, "vulnerable", 0, ConditionData.ReadTiming.ACTION_START, true), "Pin Down is an explicit starting-Vulnerable if/else with no damage effect")
	var disrupt: SkillData = SkillCatalog.get_skill("disrupt")
	check(disrupt.effects[0].status_id == "disrupted" and disrupt.reject_existing_status == "disrupted" and disrupt.require_enemy_special_ability, "Disrupt explicitly requires a special enemy ability and rejects existing Disrupted")


func check_damage_spec(effect: EffectData, amount: int, terms: Array, label: String, effect_type: int = EffectData.Type.DAMAGE) -> void:
	var actual: Array = []
	for term: ScalingData in effect.scaling_terms:
		actual.append([term.stat_type, term.coefficient])
	check(effect.effect_type == effect_type and effect.amount == amount and actual == terms, "Prototype base amount and scaling match: " + label)


func condition_matches(conditions: Array[ConditionData], kind: int, status: String, threshold: float, timing: int, negate: bool = false) -> bool:
	if conditions.size() != 1:
		return false
	var condition: ConditionData = conditions[0]
	return condition.condition_type == kind and condition.status_id == status and condition.threshold == threshold and condition.read_timing == timing and condition.negate == negate


func radius_group_matches(skill: SkillData, group: int) -> bool:
	return skill.target_type == SkillData.TargetType.SELF and skill.target_group == group and skill.target_pattern != null and skill.target_pattern.kind == PatternData.Kind.RADIUS and skill.target_pattern.radius == 1


func metadata_fixture(id: String, setup: Array, payoff: Array, packages: Array, family: int) -> SkillData:
	var skill := SkillData.new()
	skill.id = id
	skill.skill_family = family
	skill.setup_tags.assign(setup)
	skill.payoff_tags.assign(payoff)
	skill.package_tags.assign(packages)
	return skill


func legacy_resource_hash(path: String) -> String:
	var lines := PackedStringArray()
	for line: String in FileAccess.get_file_as_string(path).replace("\r\n", "\n").split("\n"):
		if line.begins_with("setup_tags = ") or line.begins_with("payoff_tags = ") or line.begins_with("package_tags = "):
			continue
		lines.append(line)
	return ("\n".join(lines).strip_edges() + "\n").sha256_text()


func metadata_snapshot() -> Dictionary:
	var snapshot: Dictionary = {}
	for id: String in SkillCatalog.SKILLS:
		var skill: SkillData = SkillCatalog.get_skill(id)
		snapshot[id] = {"setup": skill.setup_tags.duplicate(), "payoff": skill.payoff_tags.duplicate(), "packages": skill.package_tags.duplicate()}
	return snapshot



func write_json(filename: String, value: Variant) -> void:
	var absolute := ProjectSettings.globalize_path(report_dir)
	if DirAccess.make_dir_recursive_absolute(absolute) != OK:
		failures += 1
		push_error("Cannot create Stage 11E data report directory: " + absolute)
		return
	var output := FileAccess.open(absolute.path_join(filename), FileAccess.WRITE)
	if output == null:
		failures += 1
		push_error("Cannot write Stage 11E data report: " + filename)
		return
	output.store_string(JSON.stringify(value, "\t"))


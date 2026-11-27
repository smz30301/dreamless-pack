extends SceneTree

const ProfileData = preload("res://characters/special/special_character_profile_data.gd")
const RuleData = preload("res://characters/special/special_rule_data.gd")
const CharacterData = preload("res://characters/character_data.gd")
const SkillData = preload("res://skills/skill_data.gd")
const SkillCatalog = preload("res://skills/skill_catalog.gd")
const TraitData = preload("res://traits/trait_data.gd")
const TraitCatalog = preload("res://traits/trait_catalog.gd")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	availability_checks()
	rule_checks()
	profile_checks()
	print("Stage 11D-1 data checks: ", checks, " checks, ", failures, " failures")
	quit(0 if failures == 0 else 1)


func availability_checks() -> void:
	check(SkillCatalog.SKILLS.size() == 36, "NORMAL skill catalog contains exactly 36 skills")
	check(TraitCatalog.TRAITS.size() == 16, "NORMAL trait catalog contains exactly 16 traits")
	check(SkillCatalog.get_skills_by_scope(SkillData.AvailabilityScope.NORMAL_LIBRARY).size() == 36, "Scope query returns exactly 36 NORMAL skills")
	check(TraitCatalog.get_traits_by_scope(TraitData.AvailabilityScope.NORMAL_LIBRARY).size() == 16, "Scope query returns exactly 16 NORMAL traits")
	for skill: SkillData in SkillCatalog.SKILLS.values():
		check(skill.availability_scope == SkillData.AvailabilityScope.NORMAL_LIBRARY and SkillCatalog.is_equippable(skill), "NORMAL skill remains equippable: " + skill.id)
	for trait_definition: TraitData in TraitCatalog.TRAITS.values():
		check(trait_definition.availability_scope == TraitData.AvailabilityScope.NORMAL_LIBRARY and TraitCatalog.is_equippable(trait_definition), "NORMAL trait remains equippable: " + trait_definition.trait_id)
	for id: String in ["ground_slam_test", "line_attack_test"]:
		var skill := SkillCatalog.get_skill(id)
		check(skill != null and skill.availability_scope == SkillData.AvailabilityScope.TEST_ONLY and not SkillCatalog.is_equippable(skill), "Legacy debug skill is TEST_ONLY: " + id)
	check(SkillCatalog.get_skills_by_scope(SkillData.AvailabilityScope.TEST_ONLY).size() == 2, "Debug scope contains the two legacy skills")
	var skill := SkillData.new()
	skill.id = "stage11d_data_special_skill_fixture"
	skill.availability_scope = SkillData.AvailabilityScope.SPECIAL_FIXED
	check(SkillCatalog.register_special_skill(skill).is_empty(), "SPECIAL_FIXED skill registration succeeds")
	check(SkillCatalog.get_skill(skill.id) == skill and not SkillCatalog.is_equippable(skill), "Registered SPECIAL skill stays outside NORMAL equipment")
	check(SkillCatalog.get_skills_by_scope(SkillData.AvailabilityScope.SPECIAL_FIXED).has(skill), "Special skill scope query resolves registered definitions")
	var conflicting_skill := skill.duplicate(true) as SkillData
	check(not SkillCatalog.register_special_skill(conflicting_skill).is_empty(), "Skill registration rejects conflicting IDs")
	check(not SkillCatalog.register_special_skill(SkillCatalog.get_skill("bodyguard")).is_empty(), "Skill registration rejects NORMAL scope")
	SkillCatalog.SPECIAL_SKILLS.erase(skill.id)
	var trait_definition := TraitData.new()
	trait_definition.trait_id = "stage11d_data_special_trait_fixture"
	trait_definition.availability_scope = TraitData.AvailabilityScope.SPECIAL_FIXED
	check(TraitCatalog.register_special_trait(trait_definition).is_empty(), "SPECIAL_FIXED trait registration succeeds without nonexistent resource preloads")
	check(TraitCatalog.get_trait(trait_definition.trait_id) == trait_definition and not TraitCatalog.is_equippable(trait_definition), "Registered SPECIAL trait stays outside NORMAL equipment")
	check(TraitCatalog.get_traits_by_scope(TraitData.AvailabilityScope.SPECIAL_FIXED).has(trait_definition), "Special trait scope query resolves registered definitions")
	var conflicting_trait := trait_definition.duplicate(true) as TraitData
	check(not TraitCatalog.register_special_trait(conflicting_trait).is_empty(), "Trait registration rejects conflicting IDs")
	check(not TraitCatalog.register_special_trait(TraitCatalog.get_trait("thick_fur")).is_empty(), "Trait registration rejects NORMAL scope")
	TraitCatalog.SPECIAL_TRAITS.erase(trait_definition.trait_id)
	check(SkillCatalog.SKILLS.size() == 36 and TraitCatalog.TRAITS.size() == 16, "Special registration preserves NORMAL catalogs")


func rule_checks() -> void:
	var immunity := make_rule("fixture_immunity", RuleData.RuleType.FORCED_MOVE_IMMUNITY, RuleData.Polarity.BENEFIT, RuleData.Scope.BATTLE, {"immune_push": true, "immune_pull": true})
	check(immunity.validate().is_empty(), "Forced movement immunity validates as BATTLE benefit")
	var invalid := immunity.duplicate(true) as RuleData
	invalid.parameters["immune_push"] = "true"
	check(not invalid.validate().is_empty(), "Immunity rejects string flags")
	invalid.parameters = {"immune_push": false, "immune_pull": false}
	check(not invalid.validate().is_empty(), "Immunity must affect PUSH or PULL")
	var food := make_rule("fixture_food", RuleData.RuleType.FOOD_CONSUMPTION_MULTIPLIER, RuleData.Polarity.LIABILITY, RuleData.Scope.RUN, {"food_consumption_multiplier": 3.0})
	check(food.validate().is_empty(), "Food multiplier validates as RUN metadata")
	for multiplier: Variant in [0.0, 1.0, "3.0", INF, NAN]:
		invalid = food.duplicate(true) as RuleData
		invalid.parameters["food_consumption_multiplier"] = multiplier
		check(not invalid.validate().is_empty(), "Food multiplier rejects invalid value: " + str(multiplier))
	invalid = food.duplicate(true) as RuleData
	invalid.scope = RuleData.Scope.BATTLE
	check(not invalid.validate().is_empty(), "Food metadata cannot pretend to execute in BATTLE")
	var pressure := make_rule("fixture_pressure", RuleData.RuleType.STRESS_PREDATORY_RISK, RuleData.Polarity.LIABILITY, RuleData.Scope.BATTLE, {"stress_threshold": 4})
	check(pressure.validate().is_empty(), "Deterministic pressure threshold metadata validates")
	invalid = pressure.duplicate(true) as RuleData
	invalid.parameters["stress_threshold"] = 0
	check(not invalid.validate().is_empty(), "Pressure threshold must be positive")
	var slow := make_rule("fixture_slow", RuleData.RuleType.FIXED_STAT_LIABILITY, RuleData.Polarity.LIABILITY, RuleData.Scope.BATTLE, {"move_range": 1, "agility": 1})
	check(slow.validate().is_empty(), "Fixed slow movement is an explicit BATTLE liability")
	invalid = slow.duplicate(true) as RuleData
	invalid.parameters["agility"] = -1
	check(not invalid.validate().is_empty(), "Fixed stat liability rejects negative values")
	var trait_rule := make_rule("fixture_trait", RuleData.RuleType.TRAIT_REFERENCE, RuleData.Polarity.BENEFIT, RuleData.Scope.BATTLE, {"trait_id": "fixture_unique_trait"})
	check(trait_rule.validate().is_empty(), "Unique trait advantage uses a typed reference rule")
	invalid = trait_rule.duplicate(true) as RuleData
	invalid.parameters.clear()
	check(not invalid.validate().is_empty(), "Trait reference requires a nonempty trait ID")
	check(make_rule("fixture_run_bound", RuleData.RuleType.RUN_BOUND_ONLY, RuleData.Polarity.LIABILITY, RuleData.Scope.RUN).validate().is_empty(), "Run-bound rule defines lifecycle metadata without a Run system")
	check(make_rule("fixture_low_food", RuleData.RuleType.LOW_FOOD_PREDATORY_TRIGGER, RuleData.Polarity.LIABILITY, RuleData.Scope.RUN).validate().is_empty(), "Future low food rule does not invent an unimplemented threshold")
	invalid = immunity.duplicate(true) as RuleData
	invalid.description = ""
	check(not invalid.validate().is_empty(), "Rules require a public description")


func profile_checks() -> void:
	var profile := ProfileData.new()
	profile.special_id = "STAGE11D_DATA_FIXTURE"
	profile.display_name = "Data contract fixture"
	profile.description = "Transient validation fixture, not a shipped character."
	profile.fixed_skill_ids.assign(["bodyguard", "hold_the_line", "battering_ram"])
	profile.special_rule_ids.assign(["fixture_immunity"])
	profile.liability_ids.assign(["fixture_slow", "fixture_food"])
	var immunity := make_rule("fixture_immunity", RuleData.RuleType.FORCED_MOVE_IMMUNITY, RuleData.Polarity.BENEFIT, RuleData.Scope.BATTLE, {"immune_push": true, "immune_pull": true})
	var slow := make_rule("fixture_slow", RuleData.RuleType.FIXED_STAT_LIABILITY, RuleData.Polarity.LIABILITY, RuleData.Scope.BATTLE, {"move_range": 1, "agility": 1})
	var food := make_rule("fixture_food", RuleData.RuleType.FOOD_CONSUMPTION_MULTIPLIER, RuleData.Polarity.LIABILITY, RuleData.Scope.RUN, {"food_consumption_multiplier": 3.0})
	var rules: Array = [immunity, slow, food]
	check(profile.validate().is_empty() and profile.validate_rules(rules).is_empty(), "Profile accepts exactly 3 fixed skills, explicit advantage and current battle liability")
	check(profile.persistence_policy == ProfileData.PersistencePolicy.RUN_BOUND, "Profile defaults to RUN_BOUND")
	var character := CharacterData.new()
	check(character.special_profile == null, "NORMAL character keeps its existing default path")
	character.character_kind = CharacterData.CharacterKind.SPECIAL
	character.special_profile = profile
	check(character.special_profile == profile, "CharacterData links a profile without changing stats or loadout data")
	var invalid := profile.duplicate(true) as ProfileData
	invalid.fixed_skill_ids.pop_back()
	check(not invalid.validate().is_empty(), "Profile rejects fewer than 3 fixed skills")
	invalid = profile.duplicate(true) as ProfileData
	invalid.fixed_skill_ids[2] = invalid.fixed_skill_ids[0]
	check(not invalid.validate().is_empty(), "Profile rejects duplicate fixed skills")
	invalid = profile.duplicate(true) as ProfileData
	invalid.fixed_skill_ids[2] = ""
	check(not invalid.validate().is_empty(), "Profile rejects empty fixed skill slots")
	invalid = profile.duplicate(true) as ProfileData
	invalid.special_rule_ids.clear()
	check(not invalid.validate().is_empty(), "Profile requires an advantage rule")
	invalid = profile.duplicate(true) as ProfileData
	invalid.liability_ids.clear()
	check(not invalid.validate().is_empty(), "Profile requires a liability")
	invalid = profile.duplicate(true) as ProfileData
	invalid.liability_ids.assign(["fixture_food"])
	check(not invalid.validate_rules(rules).is_empty(), "Future RUN food cost alone cannot satisfy current battle liability")
	invalid = profile.duplicate(true) as ProfileData
	invalid.persistence_policy = ProfileData.PersistencePolicy.PERSISTENT_ROSTER
	check(not invalid.validate().is_empty(), "Current SPECIAL profile rejects permanent roster persistence")
	invalid = profile.duplicate(true) as ProfileData
	invalid.acquisition_policy = ProfileData.AcquisitionPolicy.META_UNLOCKED_RUN_EVENT
	check(not invalid.validate().is_empty(), "Meta acquisition requires unlock metadata")
	invalid.unlock_key = "special.validation_fixture"
	check(invalid.validate().is_empty(), "Unlock metadata validates without performing account lookup")
	check(not profile.validate_rules([immunity, food]).is_empty(), "Profile rejects missing rule references")
	check(not profile.validate_rules([immunity, slow, food, immunity]).is_empty(), "Profile rejects duplicate rule definitions")
	check(not profile.validate_rules([immunity, slow, food, CharacterData.new()]).is_empty(), "Profile rejects incorrectly typed rule definitions")
	var wrong_polarity := slow.duplicate(true) as RuleData
	wrong_polarity.polarity = RuleData.Polarity.BENEFIT
	check(not profile.validate_rules([immunity, wrong_polarity, food]).is_empty(), "Profile cannot relabel a liability as a benefit")
	check(profile.validate_rules(rules).is_empty() and slow.parameters == {"move_range": 1, "agility": 1} and food.parameters == {"food_consumption_multiplier": 3.0}, "Validation preserves original profile and rule definitions")


func make_rule(id: String, type: int, polarity: int, scope: int, parameters: Dictionary = {}) -> RuleData:
	var rule := RuleData.new()
	rule.rule_id = id
	rule.display_name = id
	rule.description = "Public data contract fixture."
	rule.rule_type = type
	rule.polarity = polarity
	rule.scope = scope
	rule.parameters = parameters.duplicate(true)
	return rule


func check(passed: bool, message: String) -> void:
	checks += 1
	if not passed:
		failures += 1
	print("PASS: " if passed else "FAIL: ", message)

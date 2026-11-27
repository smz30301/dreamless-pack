extends Resource

const Catalog = preload("res://skills/skill_catalog.gd")
const Skill = preload("res://skills/skill_data.gd")
const DataChecks = preload("res://tests/stage11e_data_checks.gd")
const Tags = preload("res://skills/skill_synergy_tag.gd")
const Packages = preload("res://skills/skill_synergy_package.gd")
const Synergy = preload("res://skills/skill_synergy.gd")
const Health = preload("res://skills/skill_pool_health_validator.gd")
const LEGACY_FAMILIES: Dictionary = {
	Skill.SkillFamily.DEFENSE: ["bodyguard", "protector_step", "hold_the_line"],
	Skill.SkillFamily.MARTIAL: ["battering_ram", "heavy_blow", "cleave"],
	Skill.SkillFamily.ASSASSINATION: ["backstab", "pounce", "execute"],
	Skill.SkillFamily.ARCANE: ["arcane_bolt", "gravity_grip", "arcane_burst"],
	Skill.SkillFamily.SUPPORT: ["rescue_step", "mend", "calm_rally"],
	Skill.SkillFamily.CONTROL: ["mark_prey", "binding_curse", "disrupting_howl"],
}


func run(suite: Variant) -> void:
	var before: Dictionary = suite.definitions_snapshot_11e()
	var expected: Dictionary = frozen_definitions()
	var expected_ids: Array = expected.keys()
	var actual_ids: Array = Catalog.SKILLS.keys()
	expected_ids.sort()
	actual_ids.sort()
	suite.check(actual_ids == expected_ids and actual_ids.size() == 36, "Metadata uses exactly the approved old 18 plus new 18 formal skill IDs")
	suite.check(Catalog.get_skills_by_scope(Skill.AvailabilityScope.NORMAL_LIBRARY).size() == 36, "Metadata scope query returns exactly 36 NORMAL skills")
	var family_counts: Dictionary = {}
	var rows: Array[Dictionary] = []
	for id: String in actual_ids:
		var skill: Skill = Catalog.get_skill(id)
		suite.check(skill != null and skill.id == id and Catalog.is_equippable(skill), "Metadata definition is a registered equippable NORMAL skill: " + id)
		if skill == null or not expected.has(id):
			continue
		var frozen: Skill = expected[id]
		suite.check(skill.availability_scope == Skill.AvailabilityScope.NORMAL_LIBRARY and not skill.sandbox_only and skill.allowed_character_id.is_empty(), "Metadata does not introduce Special, test or character gates: " + id)
		suite.check(skill.skill_family == frozen.skill_family and skill.setup_tags == frozen.setup_tags and skill.payoff_tags == frozen.payoff_tags and skill.package_tags == frozen.package_tags, "Actual family/setup/payoff/packages match the frozen metadata definition: " + id)
		suite.check(Synergy.validate_metadata(skill).is_empty(), "All setup/payoff/package tags are known and unique: " + id)
		family_counts[skill.skill_family] = int(family_counts.get(skill.skill_family, 0)) + 1
		rows.append({"id": id, "display_name": skill.display_name, "family": Skill.SkillFamily.keys()[skill.skill_family], "setup_tags": skill.setup_tags.duplicate(), "payoff_tags": skill.payoff_tags.duplicate(), "package_tags": skill.package_tags.duplicate()})
	suite.check(family_counts.size() == 6 and not family_counts.has(Skill.SkillFamily.UNIVERSAL), "Metadata library covers exactly six formal families")
	for family: int in range(Skill.SkillFamily.UNIVERSAL):
		suite.check(int(family_counts.get(family, 0)) == 6, "Metadata family has exactly six skills: " + Skill.SkillFamily.keys()[family])
	for tag: int in Tags.Tag.values():
		suite.check(Tags.is_valid(tag) and not Tags.tag_name(tag).is_empty() and not Tags.display_name(tag).is_empty() and not Tags.describe(tag).is_empty(), "Tag has stable identity, Chinese label and stated semantics: " + Tags.tag_name(tag))
	suite.check(not Tags.is_valid(-1) and not Tags.is_valid(999), "Metadata taxonomy rejects unknown tags")
	suite.check(Packages.Package.size() == 8, "Metadata taxonomy contains exactly eight organizational packages")
	for package: int in Packages.Package.values():
		suite.check(Packages.is_valid(package) and not Packages.package_name(package).is_empty() and not Packages.display_name(package).is_empty() and not Packages.describe(package).is_empty(), "Package has stable identity and readable meaning: " + Packages.package_name(package))
	var pair_checks: int = 0
	for first: int in actual_ids.size():
		var source: Skill = Catalog.get_skill(actual_ids[first])
		for second: int in actual_ids.size():
			var target: Skill = Catalog.get_skill(actual_ids[second])
			var expected_tags: Array[int] = intersection(source.setup_tags, target.payoff_tags)
			suite.check(Synergy.matching_tags(source, target) == expected_tags, "Directed setup/payoff intersection is exact: " + source.id + " -> " + target.id)
			var opposite: Array[int] = intersection(target.setup_tags, source.payoff_tags)
			var direct: bool = first != second and (not expected_tags.is_empty() or not opposite.is_empty())
			suite.check(Synergy.has_synergy(source, target) == direct, "Undirected synergy matches the two real intersections and excludes self: " + source.id + " / " + target.id)
			pair_checks += 1
	var actual_report := Health.inspect_pool(Catalog.SKILLS.values())
	var frozen_report := Health.inspect_pool(expected.values())
	suite.check(actual_report == frozen_report, "Actual 36-skill graph and all health dimensions equal the frozen metadata graph")
	suite.check(int(actual_report.skill_count) == 36 and actual_report.errors.is_empty() and actual_report.warnings.is_empty() and bool(actual_report.structurally_healthy), "Actual 36-skill pool passes structural health without warnings")
	suite.check(int(actual_report.linked_skill_count) >= 27 and float(actual_report.linked_skill_ratio) >= 0.75, "Actual setup/payoff graph links at least 75 percent of the formal pool")
	suite.check(int(actual_report.linked_skill_count) + int(actual_report.standalone_skill_count) == 36, "Linked and standalone counts account for every formal skill")
	suite.check(int(actual_report.direct_edge_count) == Synergy.get_direct_edges(Catalog.SKILLS.values()).size() and int(actual_report.directed_edge_count) == Synergy.get_directed_edges(Catalog.SKILLS.values()).size(), "Health edge metrics come from the same complete pure graph queries")
	suite.check(int(actual_report.cross_family_direct_edge_count) > 0 and int(actual_report.cross_family_direct_edge_count) <= int(actual_report.direct_edge_count), "Actual cross-family edges are nonzero and do not double-count direct edges")
	suite.check(actual_report.packages.size() == 8 and actual_report.setup_tag_coverage.size() == Tags.Tag.size() and actual_report.payoff_tag_coverage.size() == Tags.Tag.size(), "Actual health report includes every package and tag coverage dimension")
	for name: String in actual_report.packages:
		var package: Dictionary = actual_report.packages[name]
		suite.check(int(package.skill_count) >= 4 and int(package.family_count) >= 2, "Actual package covers at least four skills and two families: " + name)
	suite.check(Health.validate_pool(Catalog.SKILLS.values(), 36).is_empty(), "Strict metadata health validator accepts the actual pool size and coverage")
	var reordered: Array = Catalog.SKILLS.values()
	reordered.reverse()
	suite.check(Health.inspect_pool(reordered) == actual_report, "Metadata health output is deterministic across input ordering")
	query_boundary_checks(suite)
	suite.check_resource_purity_11e(before, "Metadata inspection and fixture graph calculations preserve all shared definition resources")
	suite.ecosystem_observations["actual_36_metadata_rows"] = rows
	suite.ecosystem_observations["actual_36_pool_health"] = actual_report
	suite.ecosystem_observations["metadata_directed_pairs_checked"] = pair_checks
	suite.ecosystem_observations["metadata_frozen_definition_count"] = expected.size()


func frozen_definitions() -> Dictionary:
	var definitions: Dictionary = {}
	for family: int in LEGACY_FAMILIES:
		for id: String in LEGACY_FAMILIES[family]:
			var row: Array = DataChecks.LEGACY_METADATA[id]
			definitions[id] = fixture(id, family, row[0], row[1], row[2])
	for id: String in DataChecks.PLANNED_NEW_METADATA:
		var row: Dictionary = DataChecks.PLANNED_NEW_METADATA[id]
		definitions[id] = fixture(id, int(row.family), row.setup_tags, row.payoff_tags, row.package_tags)
	return definitions


func fixture(id: String, family: int, setup: Array, payoff: Array, packages: Array) -> Skill:
	var result := Skill.new()
	result.id = id
	result.skill_family = family
	result.setup_tags.assign(setup)
	result.payoff_tags.assign(payoff)
	result.package_tags.assign(packages)
	return result


func intersection(setup: Array[int], payoff: Array[int]) -> Array[int]:
	var result: Array[int] = []
	for tag: int in setup:
		if payoff.has(tag) and not result.has(tag):
			result.append(tag)
	result.sort()
	return result


func query_boundary_checks(suite: Variant) -> void:
	var mark: Skill = Catalog.get_skill("mark_prey")
	var backstab: Skill = Catalog.get_skill("backstab")
	var rescue: Skill = Catalog.get_skill("rescue_step")
	var ambush: Skill = Catalog.get_skill("ambush")
	suite.check(Synergy.matching_tags(mark, backstab) == [Tags.Tag.VULNERABLE] and Synergy.matching_tags(backstab, mark).is_empty(), "Mark Prey supplies Vulnerable in the declared direction")
	suite.check(Synergy.is_complement(backstab, [mark]) and not Synergy.is_complement(Catalog.get_skill("bodyguard"), [mark]), "Complement requires an actual setup/payoff intersection")
	suite.check(not rescue.setup_tags.has(Tags.Tag.MOVE) and not Synergy.has_synergy(rescue, ambush), "MOVE_TARGET Rescue Step never fabricates active movement for Ambush")
	suite.check(Synergy.has_synergy(Catalog.get_skill("pounce"), ambush), "MOVE_SELF Pounce supplies real active-movement metadata to Ambush")
	suite.check(Synergy.is_bridge(Catalog.get_skill("ghost_retreat"), [rescue]) and Synergy.introduced_tags(Catalog.get_skill("ghost_retreat"), [rescue]).has(Tags.Tag.MOVE), "Bridge shares a package while adding a previously absent mechanic")
	var package_only := fixture("package_only", mark.skill_family, [], [], mark.package_tags)
	suite.check(not Synergy.has_synergy(mark, package_only), "Shared package alone never creates a direct synergy edge")
	suite.check(not Synergy.has_synergy(mark, mark) and not Synergy.has_synergy(null, mark) and Synergy.matching_tags(null, mark).is_empty(), "Metadata queries reject self synergy and handle null definitions")
	suite.check(Synergy.get_directed_edges([backstab, mark, mark]).size() == 1 and Synergy.direct_synergy_count([mark, backstab, mark]) == 1, "Graph enumeration deduplicates definitions and counts one undirected edge")
	var invalid := fixture("invalid_metadata", Skill.SkillFamily.DEFENSE, [999], [Tags.Tag.GUARD, Tags.Tag.GUARD], [999])
	suite.check(Synergy.validate_metadata(invalid).size() == 3, "Metadata validator reports unknown setup/package tags and duplicate payoff tags")
	var special := fixture("special_metadata", Skill.SkillFamily.DEFENSE, [], [], [])
	special.availability_scope = Skill.AvailabilityScope.SPECIAL_FIXED
	var invalid_pool := Health.inspect_pool([mark, mark, special, null, invalid])
	suite.check(invalid_pool.errors.size() >= 6 and int(invalid_pool.skill_count) == 2, "Pool health explicitly rejects duplicates, special scope, null entries and invalid tags")
	for skill: Skill in Catalog.TEST_SKILLS.values():
		suite.check(not Catalog.is_equippable(skill) and skill.setup_tags.is_empty() and skill.payoff_tags.is_empty() and skill.package_tags.is_empty(), "TEST_ONLY resources stay outside the expanded metadata library: " + skill.id)

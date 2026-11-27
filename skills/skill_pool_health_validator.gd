extends RefCounted

const SkillData = preload("res://skills/skill_data.gd")
const Synergy = preload("res://skills/skill_synergy.gd")
const TagData = preload("res://skills/skill_synergy_tag.gd")
const PackageData = preload("res://skills/skill_synergy_package.gd")
const MIN_LINKED_RATIO: float = 0.75
const MIN_PACKAGE_SKILLS: int = 4
const MIN_PACKAGE_FAMILIES: int = 2


static func inspect_pool(skills: Array) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var definitions: Array[SkillData] = []
	var seen: Dictionary = {}
	for candidate: Variant in skills:
		if not candidate is SkillData or candidate.id.is_empty():
			errors.append("技能池包含无效定义或空 ID。")
			continue
		var definition := candidate as SkillData
		if definition.availability_scope != SkillData.AvailabilityScope.NORMAL_LIBRARY or definition.sandbox_only:
			errors.append("正式技能池包含非法 Scope：" + definition.id)
			continue
		if seen.has(definition.id):
			errors.append("正式技能池包含重复技能：" + definition.id)
			continue
		seen[definition.id] = true
		definitions.append(definition)
		errors.append_array(Synergy.validate_metadata(definition))
	definitions.sort_custom(func(a: SkillData, b: SkillData) -> bool: return a.id < b.id)
	var family_counts: Dictionary = {}
	var setup_coverage: Dictionary = {}
	var payoff_coverage: Dictionary = {}
	var packages: Dictionary = {}
	for package: int in PackageData.Package.values():
		packages[PackageData.package_name(package)] = {"skill_count": 0, "family_count": 0, "skill_ids": [], "families": []}
	for tag: int in TagData.Tag.values():
		setup_coverage[TagData.tag_name(tag)] = 0
		payoff_coverage[TagData.tag_name(tag)] = 0
	for definition: SkillData in definitions:
		var family := _family_name(definition.skill_family)
		family_counts[family] = int(family_counts.get(family, 0)) + 1
		for tag: int in definition.setup_tags:
			if TagData.is_valid(tag):
				var key := TagData.tag_name(tag)
				setup_coverage[key] = int(setup_coverage[key]) + 1
		for tag: int in definition.payoff_tags:
			if TagData.is_valid(tag):
				var key := TagData.tag_name(tag)
				payoff_coverage[key] = int(payoff_coverage[key]) + 1
		for package: int in definition.package_tags:
			if not PackageData.is_valid(package):
				continue
			var row: Dictionary = packages[PackageData.package_name(package)]
			row.skill_ids.append(definition.id)
			if not row.families.has(family):
				row.families.append(family)
	var edges := Synergy.get_direct_edges(definitions)
	var directed_edges := Synergy.get_directed_edges(definitions)
	var linked: Dictionary = {}
	var cross_family_edges: int = 0
	var by_id: Dictionary = {}
	for definition: SkillData in definitions:
		by_id[definition.id] = definition
	for edge: Dictionary in edges:
		linked[edge.skill_a] = true
		linked[edge.skill_b] = true
		if by_id[edge.skill_a].skill_family != by_id[edge.skill_b].skill_family:
			cross_family_edges += 1
	var standalone: Array[String] = []
	for definition: SkillData in definitions:
		if not linked.has(definition.id):
			standalone.append(definition.id)
	var ratio := float(linked.size()) / definitions.size() if not definitions.is_empty() else 0.0
	if ratio < MIN_LINKED_RATIO:
		warnings.append("具有直接联动的技能比例低于 75%。")
	for package_name: String in packages:
		var row: Dictionary = packages[package_name]
		row.families.sort()
		row["skill_count"] = row.skill_ids.size()
		row["family_count"] = row.families.size()
		if int(row.skill_count) < MIN_PACKAGE_SKILLS or int(row.family_count) < MIN_PACKAGE_FAMILIES:
			warnings.append("%s 未达到至少 4 个技能、2 个 Family。" % package_name)
	return {
		"skill_count": definitions.size(), "family_counts": family_counts,
		"linked_skill_count": linked.size(), "linked_skill_ratio": ratio,
		"standalone_skill_count": standalone.size(), "standalone_skill_ids": standalone,
		"direct_edge_count": edges.size(), "direct_edges": edges,
		"directed_edge_count": directed_edges.size(), "directed_edges": directed_edges,
		"cross_family_direct_edge_count": cross_family_edges,
		"setup_tag_coverage": setup_coverage, "payoff_tag_coverage": payoff_coverage,
		"packages": packages, "errors": errors, "warnings": warnings,
		"structurally_healthy": errors.is_empty() and warnings.is_empty(),
	}


static func validate_pool(skills: Array, expected_count: int = 36) -> String:
	var report := inspect_pool(skills)
	var messages := PackedStringArray()
	for error: String in report.errors:
		messages.append(error)
	if expected_count >= 0 and int(report.skill_count) != expected_count:
		messages.append("正式技能池数量应为 %d，实际为 %d。" % [expected_count, report.skill_count])
	for warning: String in report.warnings:
		messages.append(warning)
	return "\n".join(messages)


static func _family_name(value: int) -> String:
	var keys := SkillData.SkillFamily.keys()
	return keys[value] if value >= 0 and value < keys.size() else "UNKNOWN"


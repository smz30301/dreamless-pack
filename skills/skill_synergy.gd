extends RefCounted

const SkillData = preload("res://skills/skill_data.gd")
const TagData = preload("res://skills/skill_synergy_tag.gd")
const PackageData = preload("res://skills/skill_synergy_package.gd")


static func matching_tags(setup: SkillData, payoff: SkillData) -> Array[int]:
	var tags: Array[int] = []
	if setup == null or payoff == null:
		return tags
	for tag: int in setup.setup_tags:
		if payoff.payoff_tags.has(tag) and not tags.has(tag):
			tags.append(tag)
	tags.sort()
	return tags


static func has_synergy(skill_a: SkillData, skill_b: SkillData) -> bool:
	if skill_a == null or skill_b == null or skill_a == skill_b or skill_a.id == skill_b.id:
		return false
	return not matching_tags(skill_a, skill_b).is_empty() or not matching_tags(skill_b, skill_a).is_empty()


static func is_complement(candidate: SkillData, build: Array) -> bool:
	for configured: SkillData in unique_skills(build):
		if has_synergy(candidate, configured):
			return true
	return false


static func introduced_tags(candidate: SkillData, build: Array) -> Array[int]:
	var current: Array[int] = []
	for configured: SkillData in unique_skills(build):
		for tags: Array[int] in [configured.setup_tags, configured.payoff_tags]:
			for tag: int in tags:
				if not current.has(tag):
					current.append(tag)
	var added: Array[int] = []
	if candidate != null:
		for tags: Array[int] in [candidate.setup_tags, candidate.payoff_tags]:
			for tag: int in tags:
				if not current.has(tag) and not added.has(tag):
					added.append(tag)
	added.sort()
	return added


static func is_bridge(candidate: SkillData, build: Array) -> bool:
	if candidate == null or introduced_tags(candidate, build).is_empty():
		return false
	for configured: SkillData in unique_skills(build):
		for package: int in candidate.package_tags:
			if configured.package_tags.has(package):
				return true
	return false


static func get_directed_edges(skills: Array) -> Array[Dictionary]:
	var edges: Array[Dictionary] = []
	var definitions := unique_skills(skills)
	for setup: SkillData in definitions:
		for payoff: SkillData in definitions:
			if setup.id == payoff.id:
				continue
			var tags := matching_tags(setup, payoff)
			if not tags.is_empty():
				edges.append({"setup_skill_id": setup.id, "payoff_skill_id": payoff.id, "tags": tags})
	return edges


static func get_direct_edges(skills: Array) -> Array[Dictionary]:
	var edges: Array[Dictionary] = []
	var definitions := unique_skills(skills)
	for index in definitions.size():
		var skill_a: SkillData = definitions[index]
		for other in range(index + 1, definitions.size()):
			var skill_b: SkillData = definitions[other]
			if not has_synergy(skill_a, skill_b):
				continue
			var tags := matching_tags(skill_a, skill_b)
			for tag: int in matching_tags(skill_b, skill_a):
				if not tags.has(tag):
					tags.append(tag)
			tags.sort()
			edges.append({"skill_a": skill_a.id, "skill_b": skill_b.id, "tags": tags})
	return edges


static func direct_synergy_count(skills: Array) -> int:
	return get_direct_edges(skills).size()


static func validate_metadata(skill: SkillData) -> Array[String]:
	var errors: Array[String] = []
	if skill == null:
		errors.append("缺少技能定义。")
		return errors
	for field: String in ["setup_tags", "payoff_tags", "package_tags"]:
		var seen: Dictionary = {}
		for value: int in skill.get(field):
			var valid := PackageData.is_valid(value) if field == "package_tags" else TagData.is_valid(value)
			if not valid:
				errors.append("%s.%s 包含未知标签：%d" % [skill.id, field, value])
			elif seen.has(value):
				errors.append("%s.%s 包含重复标签：%d" % [skill.id, field, value])
			seen[value] = true
	return errors


static func unique_skills(skills: Array) -> Array[SkillData]:
	var by_id: Dictionary = {}
	for candidate: Variant in skills:
		if candidate is SkillData and not candidate.id.is_empty():
			by_id[candidate.id] = candidate
	var definitions: Array[SkillData] = []
	for definition: SkillData in by_id.values():
		definitions.append(definition)
	definitions.sort_custom(func(a: SkillData, b: SkillData) -> bool: return a.id < b.id)
	return definitions


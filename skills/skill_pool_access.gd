extends RefCounted

const Skills = preload("res://skills/skill_catalog.gd")


static func normal_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: String in Skills.SKILLS:
		if Skills.is_equippable(Skills.SKILLS[id]): ids.append(id)
	ids.sort()
	return ids


static func valid_ids(values: Variant) -> bool:
	if not values is Array: return false
	var seen: Dictionary = {}
	for id: Variant in values:
		if not id is String or not Skills.is_equippable(Skills.SKILLS.get(id)) or seen.has(id): return false
		seen[id] = true
	return true


static func filter_pool(pool: Array, allowed: Array) -> Array:
	var result: Array = []
	var by_id: Dictionary = {}
	for value: Variant in pool:
		var id: String = value.id if value is Skills.SkillData else (str(value) if value is String or value is StringName else "")
		var definition: Skills.SkillData = Skills.SKILLS.get(id)
		if allowed.has(id) and Skills.is_equippable(definition) and not by_id.has(id): by_id[id] = definition
	var ids: Array = by_id.keys()
	ids.sort()
	for id: String in ids: result.append(by_id[id])
	return result


static func definitions(ids: Array) -> Array:
	return filter_pool(Skills.SKILLS.values(), ids)

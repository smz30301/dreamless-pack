extends RefCounted

const Skill = preload("res://skills/skill_data.gd")
const Formula = preload("res://combat/damage_formula.gd")
const STATS := ["max_hp", "attack_power", "agility", "spell_power", "composure"]
const PATH := "res://data/core_specials/"
const PREFIX := "special/"
static var _roster: Dictionary
static var _balance: Dictionary


static func roster() -> Dictionary:
	if _roster.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH + "roster.json"))
		if parsed is Dictionary:
			_roster = parsed
	return _roster


static func balance() -> Dictionary:
	if _balance.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH + "balance.json"))
		if parsed is Dictionary:
			_balance = parsed
	return _balance


static func validate() -> String:
	var data := roster()
	if not data.has_all(["roles", "skills", "encounters"]) or data.roles.size() != 12 or data.skills.size() != 33:
		return "P3 特殊角色资源不完整。"
	if balance().get("hp", {}).size() != 19:
		return "P3 生命配置不完整。"
	for key: String in data.roles:
		var row: Dictionary = data.roles[key]
		if int(row.stats[0]) not in range(40, 81) or int(row.stats[1]) not in range(1, 17) or row.kit.size() != 3:
			return "P3 角色生命、攻击或技能槽无效：" + key
	for key: String in data.skills:
		if not Formula.validate(data.skills[key].formula).is_empty():
			return "P3 技能公式无效：" + key
	return ""


static func role(id: String) -> String:
	var key := id.trim_prefix(PREFIX)
	return key if id.begins_with(PREFIX) and roster().get("roles", {}).has(key) else ""


static func member_id(key: String) -> String:
	return PREFIX + key


static func kit(key: String) -> Array[String]:
	var result: Array[String] = []
	result.assign(roster().roles[key].kit)
	return result


static func member(key: String, slots: Array = []) -> Dictionary:
	var row: Dictionary = roster().roles[key]
	var attributes := {}
	for index in STATS.size():
		attributes[STATS[index]] = int(row.stats[index])
	return {"id": member_id(key), "breed": row.breed, "name": row.name, "stats": attributes,
		"reveal_mask": 3, "move_range": int(row.move), "attack_range": 1, "skills": kit(key) if slots.is_empty() else slots.duplicate()}


static func normal_hp(original: int) -> int:
	return clampi(roundi(original * float(balance().normal_hp)), 40, 80)


static func normal_attack(original: int) -> int:
	# 2-8 gene attack -> 7-12 core attack; an average 4-5 hits for 9-10 damage.
	return clampi(original + 5, 7, 12)


static func normal_spell(original: int) -> int:
	return clampi(original + 1, 1, 9)


static func skill_spec(id: String) -> Dictionary:
	return roster().get("skills", {}).get(id, {})


static func make_skill(id: String) -> Skill:
	var spec := skill_spec(id)
	var skill := Skill.new()
	skill.id = id
	skill.display_name = spec.label
	skill.description = spec.desc
	skill.ap_cost = int(spec.ap)
	skill.cooldown = int(spec.cooldown)
	skill.range = int(spec.range)
	skill.target_type = {
		"self": Skill.TargetType.SELF, "near_self": Skill.TargetType.SELF,
		"mine": Skill.TargetType.EMPTY_HEX, "summon": Skill.TargetType.EMPTY_HEX,
		"direction": Skill.TargetType.DIRECTION, "heal": Skill.TargetType.FRIENDLY,
		"heal_or_guard": Skill.TargetType.FRIENDLY, "future_ally": Skill.TargetType.FRIENDLY,
		"pet_friend": Skill.TargetType.FRIENDLY, "echo": Skill.TargetType.FRIENDLY,
		"dash": Skill.TargetType.ENEMY_APPROACH,
	}.get(spec.target, Skill.TargetType.ENEMY)
	skill.availability_scope = Skill.AvailabilityScope.SPECIAL_FIXED
	skill.skill_family = Skill.SkillFamily.CONTROL
	return skill


static func amount(id: String, unit: Node) -> int:
	var stats := {}
	for key: String in STATS:
		stats[key] = unit.get(key)
	return int(Formula.evaluate(skill_spec(id).formula, stats).amount)


static func valid_member(member_data: Dictionary) -> bool:
	var key := role(member_data.id)
	if key.is_empty():
		return false
	var defined := member(key)
	return member_data.breed == defined.breed and member_data.stats == defined.stats and (
		key == "CARTER" or member_data.skills == defined.skills)

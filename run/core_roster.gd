extends RefCounted

const Character = preload("res://characters/character_data.gd")
const Skill = preload("res://skills/skill_data.gd")
const Formula = preload("res://combat/damage_formula.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Specials = preload("res://run/core_special_catalog.gd")
const MIN_PARTY_SIZE := 2
const MAX_PARTY_SIZE := 4
const STAT_KEYS := ["max_hp", "attack_power", "agility", "spell_power", "composure"]

const TEAMS := {
	"CORGI": ["heavy_blow", "bodyguard", "cleave"],
	"GOLDEN_RETRIEVER": ["mend", "arcane_burst", "binding_curse"],
	"BORDER_COLLIE": ["arcane_bolt", "binding_curse", "inspire"],
	"DOBERMAN": ["execute", "hamstring", "brace"],
}
const DUTIES := {
	"heavy_blow": ["SINGLE"], "bodyguard": ["PROTECT"], "cleave": ["AOE"],
	"mend": ["HEAL"], "arcane_burst": ["AOE"], "binding_curse": ["CONTROL"],
	"arcane_bolt": ["SINGLE"], "inspire": ["BUFF"], "execute": ["SINGLE", "EXECUTE"],
	"hamstring": ["SINGLE", "CONTROL"], "brace": ["PROTECT"],
	"ambush": ["SINGLE", "DEBUFF"], "arcane_barrier": ["TERRAIN", "CONTROL"],
	"backstab": ["SINGLE", "EXECUTE"], "battering_ram": ["FORCE_MOVE", "DEBUFF"],
	"calm_rally": ["STRESS"], "chain_spark": ["AOE"], "disrupt": ["CONTROL"],
	"disrupting_howl": ["AOE", "DEBUFF"], "follow_through": ["SINGLE"],
	"fortifying_hymn": ["HEAL", "STRESS"], "ghost_retreat": ["MOBILITY", "PROTECT"],
	"gravity_grip": ["FORCE_MOVE", "CONTROL"], "guard_breaker": ["SINGLE", "ANTI_GUARD"],
	"hold_the_line": ["PROTECT"], "interpose": ["MOBILITY", "PROTECT"], "mark_prey": ["DEBUFF"],
	"overrun": ["MOBILITY", "PROTECT"], "phase_exchange": ["MOBILITY"],
	"pin_down": ["FORCE_MOVE", "CONTROL"], "pounce": ["SINGLE", "MOBILITY"],
	"protector_step": ["MOBILITY", "PROTECT"], "repulsion_pulse": ["FORCE_MOVE", "CONTROL"],
	"rescue_step": ["MOBILITY"], "shared_burden": ["HEAL", "STRESS"], "shield_bash": ["SINGLE", "ANTI_GUARD"],
}
const DEFERRED := ["ambush", "arcane_barrier", "fortifying_hymn", "gravity_grip", "phase_exchange",
	"pin_down", "repulsion_pulse", "shared_burden", "disrupt"]
const OUTPUT := ["SINGLE", "AOE", "EXECUTE"]
const RESPONSE := ["MOBILITY", "PROTECT", "CONTROL", "HEAL"]
const TITLES := {"brace": "锚定阵脚"}

var dogs: Dictionary[String, Character] = {}
var skills: Dictionary[String, Skill] = {}
var damage_profile: Dictionary = {}
var damage_descriptions: Dictionary = {}


func load_definitions() -> String:
	var special_error := Specials.validate()
	if not special_error.is_empty():
		return special_error
	var balance: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/balance/skills.json"))
	if not balance is Dictionary or not balance.get("damage_formulas") is Dictionary:
		return "技能伤害配置无法读取。"
	var formulas: Dictionary = {}
	for path: String in balance.damage_formulas:
		if not path.begins_with("res://skills/") or not Formula.validate(balance.damage_formulas[path]).is_empty():
			return "技能伤害公式无效。"
		formulas[path] = balance.damage_formulas[path]
	damage_profile = Formula.profile(formulas, 2)
	damage_descriptions = balance.get("damage_descriptions", {})

	for id: String in DUTIES:
		var skill := load("res://skills/data/%s.tres" % id) as Skill
		if skill == null or skill.id != id or skill.sandbox_only:
			return "技能资源不匹配：" + id
		for effect in skill.effects:
			if int(effect.effect_type) == 0 and not formulas.has(effect.resource_path):
				return "技能缺少伤害公式：" + id
		skills[id] = skill
	for id: String in Specials.roster().skills:
		skills[id] = Specials.make_skill(id)
	for id: String in TEAMS:
		var dog := load("res://characters/data/%s.tres" % id.to_lower()) as Character
		if dog == null or dog.character_id != id or not meets_contract(TEAMS[id]):
			return "犬种或三槽配置不匹配：" + id
		dogs[id] = dog
	return ""


static func meets_contract(ids: Array) -> bool:
	if ids.size() != 3 or ids[0] == ids[1] or ids[0] == ids[2] or ids[1] == ids[2]:
		return false
	var has_output := false
	var has_response := false
	for id: String in ids:
		if not DUTIES.has(id):
			return false
		has_output = has_output or DUTIES[id].any(func(tag: String) -> bool: return tag in OUTPUT)
		has_response = has_response or DUTIES[id].any(func(tag: String) -> bool: return tag in RESPONSE)
	return has_output and has_response and not DUTIES[ids[0]].any(func(tag: String) -> bool:
		return tag in DUTIES[ids[1]] and tag in DUTIES[ids[2]])


static func valid_team(ids: Variant) -> bool:
	return ids is Array and valid_party_size(ids.size()) and ids.all(func(id: Variant) -> bool: return id is String and TEAMS.has(id)) \
		and ids.size() == _unique_count(ids)


static func valid_party_size(count: int) -> bool:
	return count >= MIN_PARTY_SIZE and count <= MAX_PARTY_SIZE


static func _unique_count(ids: Array) -> int:
	var seen := {}
	for id: Variant in ids:
		seen[id] = true
	return seen.size()


func title(id: String) -> String:
	return TITLES.get(id, skills[id].display_name)


func skill_detail(id: String) -> String:
	var skill := skills[id]
	var special := Specials.skill_spec(id)
	if not special.is_empty():
		var amount := Formula.text(special.formula) if int(special.formula.base_damage) > 0 else ""
		return "%d AP · 冷却 %d · 射程 %d\n%s\n%s" % [skill.ap_cost, skill.cooldown, skill.range, skill.description, amount]
	var text: String = damage_descriptions.get(id, skill.description)
	var formulas := PackedStringArray()
	for effect in skill.effects:
		if damage_profile.formulas.has(effect.resource_path):
			var rule := Formula.text(damage_profile.formulas[effect.resource_path])
			formulas.append(rule)
			text = text.replace("{" + effect.resource_path + "}", rule)
	if id == "mend":
		text += " 压力 ≤34 时治疗 +1。"
	return "%d AP · 冷却 %d 回合 · 射程 %d 格\n%s\n%s\n%s" % [
		skill.ap_cost, skill.cooldown, skill.range, " / ".join(DUTIES[id]),
		"伤害 " + "；".join(formulas) if not formulas.is_empty() else "无直接伤害", text]


static func departure_error(team: Variant, members: Variant) -> String:
	if not team is Array or not members is Array or not valid_party_size(team.size()) or members.size() != team.size():
		return "开局队伍须有 2 至 4 名队员，且与个体记录对应。"
	var seen := {}
	for index in members.size():
		var row: Variant = members[index]
		var required := ["id", "breed", "name", "stats", "reveal_mask", "move_range", "attack_range", "skills"]
		if not row is Dictionary or row.size() != required.size() or not required.all(func(key: String) -> bool: return row.has(key)):
			return "开局个体快照字段无效。"
		if not row.id is String or row.id.is_empty() or row.id.length() > 128 or seen.has(row.id):
			return "开局个体身份无效或重复。"
		seen[row.id] = true
		if not row.breed is String or row.breed != team[index] or not Normal.CHARACTERS.has(row.breed) or row.id == row.breed:
			return "开局犬种与个体身份不匹配。"
		if not row.name is String or row.name.strip_edges().is_empty() or row.name.length() > 64 or row.name.contains("\n") or row.name.contains("\r"):
			return "开局个体名称无效。"
		if not row.stats is Dictionary or row.stats.size() != STAT_KEYS.size():
			return "开局个体属性不完整。"
		for key: String in STAT_KEYS:
			if not _integer_between(row.stats.get(key), 1 if key == "max_hp" else 0, 100):
				return "开局个体属性超出合法范围。"
		if not _integer_between(row.reveal_mask, 0, 3) or not _integer_between(row.move_range, 0, 20) or not _integer_between(row.attack_range, 1, 20):
			return "开局属性揭示或行动范围无效。"
		if not row.skills is Array or not row.skills.all(func(id: Variant) -> bool: return id is String):
			return "开局技能无效。"
		var role := Specials.role(row.id)
		if (role.is_empty() or role == "CARTER") and not meets_contract(row.skills):
			return "开局技能不符合三槽职责要求。"
		if not role.is_empty() and not Specials.valid_member(normalize_numbers(row)):
			return "特殊队员身份或固定配装无效。"
	return ""


static func normalize_numbers(value: Variant) -> Variant:
	if value is Dictionary:
		var normalized := {}
		for key: String in value:
			normalized[key] = normalize_numbers(value[key])
		return normalized
	if value is Array:
		return value.map(normalize_numbers)
	if value is float and _integer_between(value, -9007199254740991, 9007199254740991):
		return int(value)
	return value


static func _integer_between(value: Variant, lower: int, upper: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= lower and value <= upper and value == floor(value)

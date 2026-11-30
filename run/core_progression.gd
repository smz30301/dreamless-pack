extends RefCounted

const Roster = preload("res://run/core_roster.gd")
const Catalog = preload("res://run/core_demo_catalog.gd")
const Inventory = preload("res://run/core_inventory.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Skill = preload("res://skills/skill_data.gd")
const Specials = preload("res://run/core_special_catalog.gd")
const FILTERS := {"offense": ["SINGLE", "EXECUTE", "ANTI_GUARD"], "response": ["MOBILITY", "PROTECT", "CONTROL", "HEAL"],
	"synergy": ["AOE", "FORCE_MOVE", "BUFF", "DEBUFF"], "boss": []}
const TITLES := {"cooldown": "冷却", "range": "射程", "shield": "护盾"}


static func pool(profile: Dictionary) -> Array:
	var locked: Array = Catalog.content().unlocks.memory_skill
	return Roster.DUTIES.keys().filter(func(id: String) -> bool:
		return (id not in Roster.DEFERRED or id in locked) and (id not in locked or id in profile.unlocks))


static func ordered_pool(profile: Dictionary, seed_value: int, node: String) -> Array:
	return Catalog.shuffle(pool(profile), seed_value, "lesson", node)


static func offers(data: Dictionary, ordered: Array, category: String, target: int, slot: int) -> Array[String]:
	var result: Array[String] = []
	if slot not in [1, 2] or not Inventory.living(data, target) or Inventory.special(data, target) not in ["", "CARTER"]:
		return result
	var member: Dictionary = data.departure[target]
	if slot in data.run.demo.lessons.get(member.id, []):
		return result
	var tags: Array = FILTERS[category]
	for id: String in ordered:
		if id in member.skills or (not tags.is_empty() and not Roster.DUTIES[id].any(func(tag: String) -> bool: return tag in tags)):
			continue
		var updated: Array = member.skills.duplicate()
		updated[slot] = id
		if Roster.meets_contract(updated):
			result.append(id)
		if result.size() == 3:
			break
	if category != "boss" and result.size() < 3:
		result.clear()
	return result


static func learn(data: Dictionary, ordered: Array, category: String, target: int, slot: int, id: String) -> String:
	if id not in offers(data, ordered, category, target, slot):
		return "该候选、队员或技能槽不可学习。"
	var member: Dictionary = data.departure[target]
	if not data.run.demo.lessons.has(member.id):
		data.run.demo.lessons[member.id] = []
	data.run.demo.lessons[member.id].append(slot)
	var replaced: String = member.skills[slot]
	member.skills[slot] = id
	data.units[target].cooldowns.erase(replaced)
	return ""


static func skill(id: String) -> Skill:
	if not Specials.skill_spec(id).is_empty():
		return Specials.make_skill(id)
	return load("res://skills/data/%s.tres" % id) as Skill


static func upgrades_for(data: Dictionary, target: int) -> Dictionary:
	if not Inventory.living(data, target):
		return {}
	return data.run.demo.upgrades.get(data.departure[target].id, {})


static func upgrade_reason(data: Dictionary, kind: String, target: int, slot: int) -> String:
	if slot not in [0, 1, 2] or not Inventory.living(data, target):
		return "请选择存活队员和技能槽。"
	var owns := upgrades_for(data, target)
	if owns.size() >= 2 or owns.has(kind):
		return "该队员的维度或强化次数已达上限。"
	var id: String = data.departure[target].skills[slot]
	if id.is_empty():
		return "该槽未装备技能。"
	var selected := skill(id)
	if kind == "cooldown" and selected.cooldown <= 1:
		return "该技能冷却已经是 1。"
	if kind == "range" and (selected.range < 1 or selected.target_type == Skill.TargetType.SELF):
		return "该技能没有可强化的目标射程。"
	if kind == "shield":
		if Inventory.special(data, target) == "MAGNET":
			return "磁石拒绝护盾。"
		if not selected.effects.any(func(effect: Effect) -> bool: return effect.status_id == "guard"):
			return "该技能不施加护盾。"
	return ""


static func upgrade(data: Dictionary, kind: String, target: int, slot: int) -> String:
	var error := upgrade_reason(data, kind, target, slot)
	if not error.is_empty():
		return error
	var member: Dictionary = data.departure[target]
	if not data.run.demo.upgrades.has(member.id):
		data.run.demo.upgrades[member.id] = {}
	data.run.demo.upgrades[member.id][kind] = {"slot": slot, "skill": member.skills[slot]}
	if kind == "cooldown":
		var id: String = member.skills[slot]
		if data.units[target].cooldowns.has(id):
			data.units[target].cooldowns[id] = mini(int(data.units[target].cooldowns[id]), skill(id).cooldown - 1)
	return ""


static func upgrade_text(kind: String, id: String) -> String:
	var selected := skill(id)
	match kind:
		"cooldown": return "冷却 %d → %d" % [selected.cooldown, maxi(1, selected.cooldown - 1)]
		"range": return "射程 %d → %d" % [selected.range, selected.range + 1]
		"shield": return "护盾减伤 2 → 3"
	return ""

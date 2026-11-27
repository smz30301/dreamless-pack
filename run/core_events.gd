extends RefCounted

const Catalog = preload("res://run/core_demo_catalog.gd")
const Economy = preload("res://run/core_economy.gd")
const Recruitment = preload("res://run/core_recruitment.gd")
const Inventory = preload("res://run/core_inventory.gd")
const Relics = preload("res://run/core_relics.gd")
const Roster = preload("res://run/core_roster.gd")
const Loot = preload("res://run/core_loot.gd")
const Specials = preload("res://run/core_special_adventure.gd")
const Questions = preload("res://run/core_question_events.gd")


static func resolve(data: Dictionary, node: Dictionary, args: Dictionary) -> Dictionary:
	if str(node.content).begins_with("G") or str(node.content).begins_with("CH"):
		return Questions.resolve(data, node, args)
	var definition := Specials.event_definition(data, node)
	var choice := int(args.get("choice", -1))
	var receipt := {"event": node.content, "choice": choice, "roll": -1, "text": "队伍直接离开。"}
	if choice == -1:
		return {"error": "", "receipt": receipt}
	if choice not in range(definition.choices.size()):
		return {"error": "事件选项无效。"}
	var spec: Array = definition.choices[choice]
	var target := int(args.get("target", -1))
	var error := ""
	receipt.text = spec[0]
	match spec[2]:
		"scout":
			if not Inventory.living(data, target):
				return {"error": "请选择存活队员探查。"}
			Inventory.raise_pressure(data, target, node.content)
			data.run.demo.scout = true
		"buy_cleanser":
			error = _cost(data, node, -8)
			if error.is_empty():
				error = Inventory.give(data.backpack, "cleanser", int(args.get("replace", -1)))
		"bloody_relic":
			error = _blood_cost(data, target)
			if error.is_empty():
				var reward := "R06" if Relics.owns(data, "R08") else "R08"
				error = Relics.grant(data, reward, node.id)
				receipt.text = "取得 " + String(Relics.definition(reward)[0])
		"chain":
			if not Inventory.living(data, target):
				return {"error": "请选择承担风险的存活队员。"}
			if not Inventory.pay(data.backpack, "bandage"):
				return {"error": "需要一份绷带。"}
			if Loot.available_slot(data.backpack, "well_imprint") < 0 and int(args.get("replace", -1)) not in range(9):
				return {"error": "需要留出可拾取的一格。"}
			receipt.roll = int(node.roll)
			if receipt.roll < 75:
				error = Inventory.give(data.backpack, "well_imprint", int(args.get("replace", -1)))
				receipt.text = "找到井盖纹。"
			else:
				Inventory.raise_pressure(data, target, node.content)
				receipt.text = "只找到压痕，指定队员压力 +5。"
		"mirror":
			if not Inventory.living(data, target):
				return {"error": "请选择承担压力的存活队员。"}
			receipt.roll = int(node.roll)
			var id := "reverse_eye" if receipt.roll < 70 else "well_imprint"
			error = Inventory.give(data.backpack, id, int(args.get("replace", -1)))
			if error.is_empty():
				Inventory.raise_pressure(data, target, node.content, 10)
				receipt.text = "找到倒印眼。" if id == "reverse_eye" else "找到井盖纹。"
		"curse":
			if not args.get("confirmed", false):
				return {"error": "请选择确认永久携带与信息代价。"}
			error = Relics.grant(data, "R01", node.id)
		"recruit":
			error = _recruit(data, node, spec[3], args)
		"p3_recruit":
			error = Specials.recruit(data, node, spec[3], args)
	return {"error": error, "receipt": receipt}


static func _cost(data: Dictionary, node: Dictionary, amount: int) -> String:
	return Economy.change(data, "echoes", "event/" + node.id, node.content, "事件", amount)


static func _blood_cost(data: Dictionary, target: int) -> String:
	if not Inventory.living(data, target) or data.units[target].hp <= 2:
		return "承担代价后，队员必须至少剩 1 生命。"
	data.units[target].hp -= 2
	return ""


static func _recruit(data: Dictionary, node: Dictionary, id: String, args: Dictionary) -> String:
	var demo: Dictionary = data.run.demo
	var slot := int(args.get("member", -1))
	if not Recruitment.valid_slot(data, slot) or id in demo.special.values():
		return "请选择可替换的席位，特殊身份本局只出现一次。"
	if Inventory.living(data, slot) and not args.get("confirmed", false):
		return "请明确确认现有队员的离队后果。"
	if id == "DECOY" and data.departure.any(func(member: Dictionary) -> bool: return demo.special.get(member.id) == "DECOY"):
		return "队伍只能有一名死亡系特殊角色。"
	var error := ""
	match id:
		"CONDUCTOR":
			if not Inventory.pay(data.backpack, "ration"):
				return "需要一份口粮。"
		"CREDITOR":
			error = _cost(data, node, 30)
			demo.debt = 30
		"LONER": error = _cost(data, node, -6)
		"MAGNET": error = _blood_cost(data, int(args.get("target", -1)))
		"MINDREADER":
			if id not in data.run.profile.unlocks or not Inventory.pay(data.backpack, "sedative"):
				return "需要读心的永久解锁和一份镇定剂。"
		"DECOY": error = _cost(data, node, -12)
	if not error.is_empty():
		return error
	var spec: Dictionary = Catalog.content().recruits[id]
	var stats := {}
	for index in Roster.STAT_KEYS.size():
		stats[Roster.STAT_KEYS[index]] = int(spec.stats[index])
	var member_id := "%s-%s" % [id, data.run.id]
	Recruitment.install(data, slot, id, {"id": member_id, "breed": spec.breed, "name": spec.name, "stats": stats,
		"reveal_mask": 3, "move_range": int(spec.motion[0]), "attack_range": int(spec.motion[1]), "skills": spec.skills.duplicate()})
	return ""

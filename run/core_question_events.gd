extends RefCounted

const Catalog = preload("res://run/core_demo_catalog.gd")
const Economy = preload("res://run/core_economy.gd")
const Recruitment = preload("res://run/core_recruitment.gd")
const Inventory = preload("res://run/core_inventory.gd")
const Loot = preload("res://run/core_loot.gd")
const Relics = preload("res://run/core_relics.gd")
const Progression = preload("res://run/core_progression.gd")
const Roster = preload("res://run/core_roster.gd")
const Route = preload("res://run/core_route.gd")


static func resolve(data: Dictionary, node: Dictionary, args: Dictionary) -> Dictionary:
	var id: String = node.content
	var choice := int(args.get("choice", -1))
	var target := int(args.get("target", -1))
	var other := int(args.get("target2", -1))
	var slot := int(args.get("skill_slot", -1))
	var receipt := {"event": id, "choice": choice, "roll": -1, "text": "事件已结算。"}
	if choice == -1:
		receipt.text = "队伍直接离开。"
		if Relics.enabled(data.run.demo.relics, "R18"):
			var chapter := str(data.run.demo.chapter)
			var used: Dictionary = data.run.demo.get("relic_leave_chapters", {})
			if not bool(used.get(chapter, false)):
				var error := Economy.change(data, "echoes", "relic/R18/" + chapter, "退房押金牌", "遗物", 6)
				if not error.is_empty():
					return {"error": error, "receipt": receipt}
				used[chapter] = true
				data.run.demo.relic_leave_chapters = used
				receipt.text = "队伍直接离开，退房押金牌返还 6 残响。"
		return {"error": "", "receipt": receipt}
	if choice not in [0, 1]:
		return {"error": "事件选项无效。"}
	var error := "该选项当前不可执行。"
	match id:
		"G01":
			if choice == 0: error = _trade(data, node, 11, {}, {"ration": 1, "bandage": 1}, args)
			else: error = _echo(data, node, 3)
		"G02":
			if choice == 0:
				if _can_target(data, target) and Inventory.special(data, target) != "MAGNET" and Inventory.count(data.backpack, "bandage") > 0 and not _pending(data, target, "guard"):
					Inventory.pay(data.backpack, "bandage")
					_set_pending(data, target, "guard", 3, "G02/" + node.id)
					error = ""
			else:
				var changed := false
				var seen := {}
				for index in [target, other]:
					if index >= 0 and not seen.has(index) and _can_target(data, index) \
							and int(data.units[index].stress) > 0:
						seen[index] = true
						changed = Inventory.calm(data, index, 5) or changed
				error = "" if changed else _fallback(data, node, receipt)
		"G03":
			if choice == 0:
				var category := str(args.get("category", "offense"))
				if category in ["offense", "response", "synergy"] and data.run.demo.pending_ap == -1 and _can_target(data, target):
					var ordered := Progression.ordered_pool(data.run.profile, int(data.run.seed), node.id)
					var offers := Progression.offers(data, ordered, category, target, slot)
					if offers.size() == 3 and data.run.echoes >= 36:
						var picked: String = offers[Catalog.seed_for(int(data.run.seed), "question-lesson", "%s/%s/%d/%s" % [node.id, data.departure[target].id, slot, category]) % 3]
						error = Progression.learn(data, ordered, category, target, slot, picked)
						if error.is_empty():
							error = _echo(data, node, -36)
							data.run.demo.pending_ap = target
			else:
				error = _heal(data, target, 8)
				if not _has_heal_target(data): error = _fallback(data, node, receipt)
		"G04":
			if choice == 0:
				if _can_target(data, target) and Inventory.pay(data.backpack, "ration"):
					Inventory.calm(data, target, 14)
					error = _echo(data, node, 5)
			else:
				error = prepare_guard(data, node, target, 8)
				if error == "no_targets": error = _fallback(data, node, receipt)
		"G05":
			if choice == 0:
				if data.run.echoes >= 8 and args.get("confirmed", false):
					receipt.roll = int(node.roll)
					error = _echo(data, node, 20 if receipt.roll < 60 else -8)
			else: error = _echo(data, node, 4)
		"G06":
			if choice == 0: error = _relic(data, node, "R09", 40, target)
			else:
				error = _relic(data, node, "R10", 55, target)
				if not error.is_empty() and (int(data.run.echoes) < 55 or not _has_relic_target(data, "R10")):
					error = _fallback(data, node, receipt)
		"G07":
			if choice == 0:
				if _can_heal(data, target) and Inventory.pay(data.backpack, "bandage"):
					_heal(data, target, 16)
					data.units[target].statuses.erase("bleeding")
					error = ""
			else:
				error = _two_heal(data, target, other, 4, 6)
				if error == "no_targets": error = _fallback(data, node, receipt)
		"G08":
			if choice == 0: error = _upgrade(data, node, "cooldown", 36, target, slot)
			else:
				error = _two_calm(data, target, other, 4, 6)
				if error == "no_targets": error = _fallback(data, node, receipt)
		"G09":
			if choice == 0:
				var encounter := _g09_candidate(data, node)
				if encounter.is_empty() or not args.get("confirmed", false):
					error = "没有不重复的普通遭遇，或尚未确认开战。"
				else:
					node.event_encounter = encounter
					var chapter := str(data.run.demo.chapter)
					var by_chapter: Dictionary = data.run.demo.get("encounter_used", {})
					var used: Array = by_chapter.get(chapter, [])
					var key := encounter_key(encounter)
					used.append(key)
					by_chapter[chapter] = used
					data.run.demo.encounter_used = by_chapter
					receipt.encounter = encounter
					receipt.key = key
					receipt.text = "已锁定遭遇，准备开战。"
					error = ""
			else:
				error = _give(data, {"bandage": 1}, false, args)
				if not error.is_empty(): error = _fallback(data, node, receipt)
		"G10":
			if choice == 0: error = _trade(data, node, 6, {"ration": 2}, {"bandage": 1, "cleanser": 1}, args)
			else:
				error = _trade(data, node, -6, {"bandage": 1, "cleanser": 1}, {"ration": 2}, args)
				if not error.is_empty(): error = _fallback(data, node, receipt)
		"CH1_01":
			if choice == 0: error = _hurt_reward(data, node, target, 6, 14)
			else: error = _item_base(data, node, receipt, {"bandage": 1}, args)
		"CH1_02":
			if choice == 0:
				error = prepare_guard(data, node, target, 5)
				if error == "no_targets": error = _fallback(data, node, receipt)
			else:
				error = _calm(data, target, 10)
				if not _has_calm_target(data): error = _fallback(data, node, receipt)
		"CH1_03":
			if choice == 0:
				if _can_heal(data, target):
					_heal(data, target, 8)
					data.units[target].statuses.erase("bleeding")
					error = ""
				elif not _has_heal_target(data): error = _fallback(data, node, receipt)
			else: error = _trade(data, node, 8, {}, {"cleanser": 1}, args)
		"CH1_04":
			if choice == 0: error = _relic(data, node, "R08", 42, -1)
			else: error = _item_base(data, node, receipt, {"bandage": 1}, args)
		"CH1_05":
			if choice == 0: error = _hurt_pressure_items(data, target, 8, 5, {"ration": 1, "cleanser": 1}, args)
			else:
				if _can_pressure(data, target, 4) and not Relics.owns(data, "R08") and not _pending(data, target, "braced"):
					Inventory.raise_pressure(data, target, node.id, 4)
					_set_pending(data, target, "braced", 1, node.id)
					error = ""
				elif not _any_pending_target(data, "braced", 4) or Relics.owns(data, "R08"):
					error = _fallback(data, node, receipt)
		"CH2_01":
			if choice == 0: error = _hurt_reward(data, node, target, 8, 20)
			else:
				if _can_pressure(data, target, 5):
					Inventory.raise_pressure(data, target, node.id, 5)
					error = _echo(data, node, 10)
				elif not _any_pressure_target(data, 5): error = _fallback(data, node, receipt)
		"CH2_02":
			if choice == 0:
				if data.run.demo.pending_ap == -1 and _can_heal(data, target):
					error = _heal(data, target, ceili(int(data.departure[target].stats.max_hp) * 0.35))
					data.run.demo.pending_ap = target
			else:
				error = _calm(data, target, 14)
				if not _has_calm_target(data): error = _fallback(data, node, receipt)
		"CH2_03":
			if choice == 0: error = _trade(data, node, 0, {"bandage": 1}, {"sedative": 1}, args)
			else:
				error = _trade(data, node, 0, {"sedative": 1}, {"bandage": 1}, args)
				if not error.is_empty():
					if _has_calm_target(data): error = _calm(data, target, 8)
					else: error = _fallback(data, node, receipt)
		"CH2_04":
			if choice == 0: error = _upgrade(data, node, "range", 34, target, slot)
			else:
				error = _upgrade(data, node, "shield", 30, target, slot)
				if not error.is_empty() and (int(data.run.echoes) < 30 or not _has_upgrade_target(data, "shield")):
					error = _fallback(data, node, receipt)
		"CH2_05":
			if choice == 0:
				if _can_pressure(data, target, 10):
					error = _give(data, {"cleanser": 1, "sedative": 1}, true, args)
					if error.is_empty(): Inventory.raise_pressure(data, target, node.id, 10)
			else:
				var has_bandage := Inventory.count(data.backpack, "bandage") > 0
				if has_bandage:
					error = _two_heal(data, target, other, 5, 10, true)
					if error.is_empty():
						Inventory.pay(data.backpack, "bandage")
						data.units[target].statuses.erase("bleeding")
						data.units[other].statuses.erase("bleeding")
				if error == "no_targets" or not has_bandage: error = _fallback(data, node, receipt)
		"CH3_01":
			if choice == 0: error = _recruit_decoy(data, node, args)
			else:
				if Inventory.pay(data.backpack, "ration"): error = _echo(data, node, 7)
				else: error = _fallback(data, node, receipt)
		"CH3_02":
			if choice == 0:
				if args.get("confirmed", false) and data.run.demo.relics.size() < 13:
					error = Relics.grant(data, "R01", node.id)
					if error.is_empty(): error = _echo(data, node, 14)
			else:
				error = _calm(data, target, 14)
				if not _has_calm_target(data): error = _fallback(data, node, receipt)
		"CH3_03":
			if choice == 0:
				if _can_pressure(data, target, 10) and _can_heal(data, target):
					_heal(data, target, 22)
					Inventory.raise_pressure(data, target, node.id, 10)
					error = ""
				elif not _any_heal_pressure_target(data, 10): error = _fallback(data, node, receipt)
			else:
				if data.run.echoes >= 14:
					error = _calm(data, target, 25)
					if error.is_empty(): error = _echo(data, node, -14)
		"CH3_04":
			if choice == 0: error = _relic(data, node, "R03", 42, -1)
			else:
				error = _two_calm(data, target, other, 4, 8)
				if error == "no_targets": error = _fallback(data, node, receipt)
		"CH3_05":
			if choice == 0:
				if target != other and _can_target(data, target) and _can_pressure(data, other, 22) and int(data.units[target].stress) >= 22:
					Inventory.calm(data, target, 22)
					Inventory.raise_pressure(data, other, node.id, 22)
					error = ""
			else:
				error = _calm(data, target, 10)
				if not _has_calm_target(data): error = _fallback(data, node, receipt)
	if error.is_empty():
		receipt.text = "事件已结算。" if receipt.text == "事件已结算。" else receipt.text
	return {"error": error, "receipt": receipt, "battle": id == "G09" and choice == 0 and error.is_empty()}


static func _fallback(data: Dictionary, node: Dictionary, receipt: Dictionary) -> String:
	receipt.text = "主效果不可执行，拾得 2 残响。"
	return _echo(data, node, 2)


static func _echo(data: Dictionary, node: Dictionary, amount: int) -> String:
	return Economy.change(data, "echoes", "event/" + node.id + "/%d" % amount, node.content, "事件", amount)


static func _can_target(data: Dictionary, target: int) -> bool:
	return Inventory.living(data, target)


static func _can_pressure(data: Dictionary, target: int, amount: int) -> bool:
	return _can_target(data, target) and int(data.units[target].stress) <= 199 - amount


static func _any_pressure_target(data: Dictionary, amount: int) -> bool:
	for i in data.departure.size():
		if _can_pressure(data, i, amount): return true
	return false


static func _can_heal(data: Dictionary, target: int) -> bool:
	return _can_target(data, target) and (int(data.units[target].hp) < Inventory.heal_cap(data, target) or data.units[target].statuses.has("bleeding"))


static func _has_heal_target(data: Dictionary) -> bool:
	for i in data.departure.size():
		if _can_heal(data, i): return true
	return false


static func _any_heal_pressure_target(data: Dictionary, amount: int) -> bool:
	for i in data.departure.size():
		if _can_heal(data, i) and _can_pressure(data, i, amount): return true
	return false


static func _has_calm_target(data: Dictionary) -> bool:
	for i in data.departure.size():
		if _can_target(data, i) and int(data.units[i].stress) > 0: return true
	return false


static func _heal(data: Dictionary, target: int, amount: int) -> String:
	return "" if Inventory.heal(data, target, amount) else "请选择需要治疗的存活队员。"


static func _calm(data: Dictionary, target: int, amount: int) -> String:
	return "" if Inventory.calm(data, target, amount) else "请选择有压力的存活队员。"


static func _hurt_reward(data: Dictionary, node: Dictionary, target: int, damage: int, reward: int) -> String:
	if not _can_target(data, target) or int(data.units[target].hp) <= damage: return "请选择能够承担生命代价的队员。"
	data.units[target].hp -= damage
	return _echo(data, node, reward)


static func _give(data: Dictionary, items: Dictionary, allow_replace: bool, args: Dictionary) -> String:
	var pack: Array = data.backpack.duplicate(true)
	var replacements := [int(args.get("replace", -1)), int(args.get("replace2", -1))]
	var replacement_index := 0
	for item: String in items:
		for n in int(items[item]):
			var replace := -1
			if Loot.available_slot(pack, item) < 0:
				if not allow_replace or not args.get("confirmed", false) or replacement_index >= replacements.size():
					return "背包已满，请确认替换格。"
				replace = replacements[replacement_index]
				replacement_index += 1
			var error := Inventory.give(pack, item, replace)
			if not error.is_empty(): return error
	data.backpack = pack
	return ""


static func _trade(data: Dictionary, node: Dictionary, cost: int, taken: Dictionary, given: Dictionary, args: Dictionary) -> String:
	if int(data.run.echoes) < cost: return "残响不足。"
	var pack: Array = data.backpack.duplicate(true)
	for item: String in taken:
		if not Inventory.pay(pack, item, int(taken[item])): return "兑换所需物品不足。"
	var working := {"backpack": pack}
	var error := _give(working, given, cost > 0, args)
	if not error.is_empty(): return error
	if cost != 0:
		error = _echo(data, node, -cost)
		if not error.is_empty(): return error
	data.backpack = working.backpack
	return ""


static func _item_base(data: Dictionary, node: Dictionary, receipt: Dictionary, items: Dictionary, args: Dictionary) -> String:
	var error := _give(data, items, false, args)
	return _fallback(data, node, receipt) if not error.is_empty() else ""


static func _hurt_pressure_items(data: Dictionary, target: int, damage: int, pressure: int, items: Dictionary, args: Dictionary) -> String:
	if not _can_pressure(data, target, pressure) or int(data.units[target].hp) <= damage: return "目标无法承担完整代价。"
	var error := _give(data, items, true, args)
	if error.is_empty():
		data.units[target].hp -= damage
		Inventory.raise_pressure(data, target, "event", pressure)
	return error


static func _relic(data: Dictionary, node: Dictionary, id: String, cost: int, target: int) -> String:
	if data.run.demo.relics.size() >= 13: return "遗物已达上限。"
	var error := Relics.eligible(data, id, target)
	if not error.is_empty() or int(data.run.echoes) < cost: return error if not error.is_empty() else "残响不足。"
	error = Relics.grant(data, id, node.id, target)
	return _echo(data, node, -cost) if error.is_empty() else error


static func _upgrade(data: Dictionary, node: Dictionary, kind: String, cost: int, target: int, slot: int) -> String:
	var error := Progression.upgrade_reason(data, kind, target, slot)
	if not error.is_empty() or int(data.run.echoes) < cost: return error if not error.is_empty() else "残响不足。"
	error = Progression.upgrade(data, kind, target, slot)
	return _echo(data, node, -cost) if error.is_empty() else error


static func _has_relic_target(data: Dictionary, id: String) -> bool:
	if data.run.demo.relics.size() >= 13: return false
	for i in data.departure.size():
		if Relics.eligible(data, id, i).is_empty(): return true
	return false


static func _has_upgrade_target(data: Dictionary, kind: String) -> bool:
	for i in data.departure.size():
		for slot in [0, 1, 2]:
			if Progression.upgrade_reason(data, kind, i, slot).is_empty(): return true
	return false


static func _two_heal(data: Dictionary, first: int, second: int, minimum: int, amount: int, allow_bleed: bool = false) -> String:
	var candidates: Array = []
	for i in data.departure.size():
		if _can_target(data, i) and (Inventory.heal_cap(data, i) - int(data.units[i].hp) >= minimum
				or (allow_bleed and data.units[i].statuses.has("bleeding"))): candidates.append(i)
	if candidates.size() < 2: return "no_targets"
	if first == second or first not in candidates or second not in candidates: return "请选择两名符合条件的队员。"
	Inventory.heal(data, first, amount)
	Inventory.heal(data, second, amount)
	return ""


static func _two_calm(data: Dictionary, first: int, second: int, minimum: int, amount: int) -> String:
	var candidates: Array = []
	for i in data.departure.size():
		if _can_target(data, i) and int(data.units[i].stress) >= minimum: candidates.append(i)
	if candidates.size() < 2: return "no_targets"
	if first == second or first not in candidates or second not in candidates: return "请选择两名符合条件的队员。"
	Inventory.calm(data, first, amount)
	Inventory.calm(data, second, amount)
	return ""


static func _pending(data: Dictionary, target: int, kind: String) -> bool:
	var id: String = data.departure[target].id if _can_target(data, target) else ""
	return data.run.demo.get("pending_effects", {}).get(id, {}).has(kind)


static func _set_pending(data: Dictionary, target: int, kind: String, amount: int, source: String) -> void:
	var effects: Dictionary = data.run.demo.get("pending_effects", {})
	var id: String = data.departure[target].id
	var row: Dictionary = effects.get(id, {})
	row[kind] = {"amount": amount, "source": source}
	effects[id] = row
	data.run.demo.pending_effects = effects


static func _any_pending_target(data: Dictionary, kind: String, pressure: int) -> bool:
	for i in data.departure.size():
		if _can_pressure(data, i, pressure) and not _pending(data, i, kind): return true
	return false


static func prepare_guard(data: Dictionary, node: Dictionary, target: int, pressure: int) -> String:
	var has_recipient := false
	for index in data.departure.size():
		if _can_guard(data, index, pressure):
			has_recipient = true
			break
	if not has_recipient:
		return "no_targets"
	if not _can_guard(data, target, pressure):
		return "请选择能承担压力并获得护盾的队员。"
	Inventory.raise_pressure(data, target, node.id, pressure)
	_set_pending(data, target, "guard", 3, node.id)
	return ""


static func _can_guard(data: Dictionary, target: int, pressure: int) -> bool:
	return _can_pressure(data, target, pressure) and Inventory.special(data, target) != "MAGNET" and not _pending(data, target, "guard")


static func _recruit_decoy(data: Dictionary, node: Dictionary, args: Dictionary) -> String:
	var slot := int(args.get("member", -1))
	var demo: Dictionary = data.run.demo
	if not Recruitment.valid_slot(data, slot) or "DECOY" in demo.special.values():
		return "替身本趟已加入，或席位无效。"
	if Inventory.living(data, slot) and not args.get("confirmed", false):
		return "请确认现有队员离队失踪。"
	if int(data.run.echoes) < 12: return "残响不足。"
	var error := _echo(data, node, -12)
	if not error.is_empty(): return error
	var spec: Dictionary = Catalog.content().recruits.DECOY
	var stats := {}
	for index in Roster.STAT_KEYS.size(): stats[Roster.STAT_KEYS[index]] = int(spec.stats[index])
	var member_id := "DECOY-%s" % data.run.id
	Recruitment.install(data, slot, "DECOY", {"id": member_id, "breed": spec.breed, "name": spec.name, "stats": stats,
		"reveal_mask": 3, "move_range": int(spec.motion[0]), "attack_range": int(spec.motion[1]), "skills": spec.skills.duplicate()})
	return ""


static func encounter_key(id: String) -> String:
	var encounter := Catalog.encounter(id)
	if encounter.is_empty(): return ""
	var enemies: Array = encounter.enemies.duplicate()
	enemies.sort()
	return str(encounter.map) + "|" + ",".join(enemies)


static func _g09_candidate(data: Dictionary, node: Dictionary) -> String:
	var demo: Dictionary = data.run.demo
	var graph: Dictionary = Route.current(demo)
	var blocked: Array = demo.get("encounter_used", {}).get(str(demo.chapter), []).duplicate()
	var pending: Array = node.next.duplicate()
	var seen := {}
	for id: String in demo.visited + demo.completed.keys() + [demo.active]:
		var row: Dictionary = graph.nodes.get(id, {})
		_block_node(blocked, row)
	while not pending.is_empty():
		var id: String = pending.pop_back()
		if seen.has(id): continue
		seen[id] = true
		var row: Dictionary = graph.nodes.get(id, {})
		if row.is_empty(): continue
		_block_node(blocked, row)
		pending.append_array(row.next)
	var spec: Dictionary = Catalog.arenas().chapters[int(demo.chapter) - 1]
	var bases: Array = spec.first.duplicate()
	for lane: Array in spec.paths:
		for value: String in lane:
			if value not in bases: bases.append(value)
	var candidates: Array = []
	for base: String in bases:
		var source := Catalog.encounter(base)
		if source.is_empty() or source.kind != "normal": continue
		if encounter_key(base) not in blocked: candidates.append(base)
	candidates.sort()
	if not demo.has("p4"):
		return "" if candidates.is_empty() else Catalog.shuffle(candidates, int(node.seed), "g09-base", node.id)[0]
	var ecology: Dictionary = Catalog.Ecology.data()
	var budgets: Array = ecology.budgets.get(str(demo.chapter), [])
	var half := 0 if 2 * int(node.layer) < int(graph.floors) else 1
	if budgets.size() <= half: return ""
	var budget: int = int(budgets[half])
	var maps: Array = []
	for base: String in bases:
		var source := Catalog.encounter(base)
		if not source.is_empty() and source.kind == "normal" and source.map not in maps: maps.append(source.map)
	maps.sort()
	for map: String in Catalog.shuffle(maps, int(node.seed), "g09-map", node.id):
		var map_row: Dictionary = ecology.maps.get(map, {})
		if map_row.is_empty(): continue
		var rows: Array = []
		for candidate: String in map_row.pools.normal:
			var formation: Dictionary = ecology.encounters.get(candidate, {})
			if formation.is_empty() or int(formation.chapter) != int(demo.chapter) or int(formation.half) != half or int(formation.level) > budget:
				continue
			if encounter_key(candidate) not in blocked: rows.append(candidate)
		if rows.is_empty(): continue
		rows.sort()
		var total := 0
		for candidate: String in rows: total += maxi(1, int(ecology.encounters[candidate].weight))
		var roll := Catalog.seed_for(int(node.seed), "g09-formation", node.id + "/" + map) % total
		for candidate: String in rows:
			roll -= maxi(1, int(ecology.encounters[candidate].weight))
			if roll < 0: return candidate
	return ""


static func _block_node(blocked: Array, row: Dictionary) -> void:
	if row.is_empty(): return
	if row.get("kind", "") == "battle" or row.get("sub", "") == "battle":
		blocked.append(encounter_key(Route.encounter_id(row)))
		if row.has("p4_base"): blocked.append(encounter_key(str(row.p4_base)))
	if row.has("event_encounter"): blocked.append(encounter_key(str(row.event_encounter)))

extends RefCounted

const Catalog = preload("res://run/core_demo_catalog.gd")
const Result = preload("res://run/core_battle_result.gd")
const Route = preload("res://run/core_route.gd")
const Inventory = preload("res://run/core_inventory.gd")
const Economy = preload("res://run/core_economy.gd")
const Relics = preload("res://run/core_relics.gd")
const Profile = preload("res://run/core_profile.gd")
const Shop = preload("res://run/core_shop.gd")
const Events = preload("res://run/core_events.gd")
const Progression = preload("res://run/core_progression.gd")
const Special = preload("res://run/core_special_adventure.gd")
const Specials = preload("res://run/core_special_catalog.gd")
const EXPLORE := ["route", "shop", "event", "camp", "chest", "boundary"]


static func create(seed_value: int, members: Array, fallen: Dictionary, previous: Dictionary, p3: bool = false, p4: bool = false,
		p5: bool = false) -> Dictionary:
	var profile := Profile.for_departure(previous)
	var id := Result.run_id()
	var run := {"id": id, "seed": seed_value, "index": 1, "echoes": 0, "status": "starting",
		"fallen": fallen.duplicate(), "encounter": Result.begin(id, 1, seed_value),
		"last_settlement": {}, "profile": profile}
	var demo := {"version": 1, "chapter": 1, "routes": {}, "current": "", "active": "",
		"visited": [], "completed": {}, "battles": [], "bosses": [], "shops": {}, "event_receipts": {},
		"camp_receipts": {}, "chapter_relief": {}, "ledger": {}, "special": {}, "relics": [],
		"lessons": {}, "upgrades": {}, "debt": 0, "debt_default": false, "scout": false,
		"pending_ap": -1, "participants": [], "resting_at_start": [], "final": {}, "notice": ""}
	members = members.duplicate(true)
	run.demo = demo
	if p3:
		Special.apply_departure(run, members)
	demo.starting = Catalog.shuffle(["R06", "R08"], seed_value, "starting-relics", "run")
	for chapter in range(1, Catalog.arenas().chapters.size() + 1):
		var route := Route.generate(seed_value, chapter, Catalog.content().events)
		if route.is_empty():
			return {}
		demo.routes[str(chapter)] = route
		for node: Dictionary in route.nodes.values():
			match node.kind:
				"shop": demo.shops[node.id] = Shop.generate(seed_value, node.id, profile)
				"event":
					node.roll = Catalog.seed_for(seed_value, "event-outcome", node.id) % 100
					if node.get("sub", "") == "shop":
						demo.shops[node.id] = Shop.generate(seed_value, node.id, profile)
					if p3 and Specials.roster().encounters.has(node.content):
						var candidates: Array = Specials.roster().encounters[node.content]
						node.recruit = Catalog.shuffle(candidates, seed_value, "p3-recruit", node.id)[0]
				"boss": node.lesson = Progression.ordered_pool(profile, seed_value, node.id)
	if p4 and p3:
		Catalog.Ecology.populate(demo, seed_value, Catalog.arenas())
		if p5:
			demo.p5 = {"version": 1}
			for graph: Dictionary in demo.routes.values():
				Route.assign_normal_battlefields(graph, seed_value)
	for id_value: String in profile.dogs:
		if int(profile.dogs[id_value].rest) > 0:
			demo.resting_at_start.append(id_value)
	run.demo = demo
	var units: Array[Dictionary] = []
	for member: Dictionary in members:
		demo.participants.append(member.id)
		units.append({"id": "P%d" % units.size(), "hex": [0, 0], "hp": member.stats.max_hp, "ap": 0,
			"stress": 0, "turns": 0, "statuses": {}, "panic_slot": -1, "cooldowns": {},
			"resolve": {"state": "", "id": "", "triggered": false},
			"memory": {"moved": 0, "skill": false, "family": -1}})
	return {"team": members.map(func(member: Dictionary) -> String: return member.breed), "departure": members.duplicate(true),
		"seed": seed_value, "outcome": "", "run": run, "units": units, "backpack": Inventory.opening()}


static func node(data: Dictionary) -> Dictionary:
	var demo: Dictionary = data.run.demo
	return Route.current(demo).nodes.get(demo.active, {})


static func battle_config(data: Dictionary) -> Dictionary:
	var demo: Dictionary = data.run.demo
	var room := node(data)
	var encounter := Route.battle_encounter(room)
	encounter["chapter"] = int(demo.chapter)
	encounter["relics"] = demo.relics
	encounter["special"] = demo.special
	encounter["upgrades"] = demo.upgrades
	encounter["debt"] = int(demo.debt)
	if demo.has("p3"):
		encounter["p3"] = demo.p3
	if demo.has("p4"):
		encounter["p4"] = demo.p4
	if demo.has("p5") and not Catalog.is_fixed_map(encounter.map):
		encounter["p5"] = Catalog.Maps.profile(encounter.map, int(room.seed))
	return encounter


static func apply(data: Dictionary, action: String, args: Dictionary = {}) -> Dictionary:
	var candidate := data.duplicate(true)
	var run: Dictionary = candidate.run
	var demo: Dictionary = run.demo
	var status: String = run.status
	var target := int(args.get("target", -1))
	var slot := int(args.get("slot", -1))
	var error := "这个步骤暂时无法执行该操作。"
	match action:
		"starting":
			var id: String = args.get("id", "")
			if status == "starting" and id in demo.starting:
				error = Relics.grant(candidate, id, "起始选择")
				if error.is_empty():
					run.status = "route"
		"enter":
			if status == "route":
				error = _enter(candidate, args.get("id", ""))
		"reopen_shop":
			var current: Dictionary = Route.current(demo).nodes.get(demo.current, {})
			if status == "route" and Route.entry_kind(current) == "shop":
				demo.active = demo.current
				run.status = "shop"
				error = ""
		"buy":
			if status == "shop":
				error = Shop.buy(candidate, args)
		"sell":
			if status == "shop":
				error = Shop.sell(candidate, slot)
		"event":
			if status == "event" and not demo.event_receipts.has(demo.active):
				var decision := Events.resolve(candidate, node(candidate), args)
				error = decision.error
				if error.is_empty():
					if decision.get("battle", false):
						demo.event_receipts[demo.active] = decision.receipt
						run.index = demo.battles.size() + 1
						run.encounter = Result.begin(run.id, int(run.index), int(run.seed), int(demo.pending_ap))
						candidate.seed = int(node(candidate).seed) & 0x7fffffff
						run.status = "battle_pending"
					else:
						demo.event_receipts[demo.active] = decision.receipt
						demo.notice = decision.receipt.text
						_close_node(candidate)
		"chest":
			if status == "chest":
				var reward := int(node(candidate).reward)
				error = Economy.change(candidate, "echoes", "chest/" + demo.active, "宝箱", "开启宝箱", reward)
				if error.is_empty():
					demo.notice = "打开宝箱，获得 %d 残响。" % reward
					_close_node(candidate)
		"camp":
			if status == "camp":
				error = _camp(candidate, args)
		"specialize":
			if status == "camp" and demo.has("p3"):
				error = Special.specialize(candidate, target, int(args.get("option", 0)))
		"restore_partner":
			if status == "camp" and demo.has("p3"):
				error = Special.restore_partner(candidate, target)
		"reroll":
			if status == "route" and demo.has("p3"):
				error = Special.reroll(candidate, args.get("id", ""))
		"leave":
			if status in ["camp", "shop"]:
				_close_node(candidate)
				error = ""
		"move_item":
			if status in EXPLORE:
				error = Inventory.move(candidate.backpack, slot, target)
		"use_item":
			if status in EXPLORE:
				error = Inventory.use(candidate, slot, target, args.get("cleanse", ""))
		"discard_item":
			if status in EXPLORE and slot in range(9) and not candidate.backpack[slot].is_empty() and args.get("confirmed", false):
				Inventory.take(candidate.backpack, slot)
				error = ""
		"chapter_relief":
			if status == "boundary":
				error = _chapter_relief(candidate, args.get("choice", ""))
		"continue":
			if status == "boundary" and not Route.final_chapter(demo):
				_close_node(candidate)
				demo.chapter = int(demo.chapter) + 1
				demo.current = ""
				demo.debt_default = false
				error = ""
		"extract":
			if status == "boundary":
				_close_node(candidate)
				error = Profile.finish(candidate, "victory" if Route.final_chapter(demo) else "retreated")
		"unlock":
			if status == "ended":
				error = Profile.unlock(candidate, args.get("id", ""))
	if not error.is_empty():
		return {"error": error, "payload": {}}
	return {"error": "", "payload": candidate}


static func _enter(data: Dictionary, id: String) -> String:
	var demo: Dictionary = data.run.demo
	if id not in Route.reachable(demo):
		return "此节点与当前位置不相连，或已经完成。"
	demo.active = id
	demo.visited.append(id)
	demo.notice = ""
	var room := node(data)
	var entry := Route.entry_kind(room)
	if entry in ["battle", "elite", "boss"]:
		data.run.index = demo.battles.size() + 1
		data.run.encounter = Result.begin(data.run.id, int(data.run.index), int(data.run.seed), int(demo.pending_ap))
		data.seed = int(room.seed) & 0x7fffffff
		data.run.status = "battle_pending"
	else:
		data.run.status = entry
		if entry == "boundary":
			_settle_debt(data)
	return ""


static func _close_node(data: Dictionary) -> void:
	var demo: Dictionary = data.run.demo
	demo.completed[demo.active] = true
	demo.current = demo.active
	demo.active = ""
	data.run.status = "route"


static func _camp(data: Dictionary, args: Dictionary) -> String:
	var demo: Dictionary = data.run.demo
	if demo.camp_receipts.has(demo.active):
		return "本营地已经完成一次休整。"
	var target := int(args.get("target", -1))
	if not Inventory.living(data, target):
		return "请选择存活队员。"
	var choice: String = args.get("choice", "")
	match choice:
		"bandage":
			var cap: int = int(data.departure[target].stats.max_hp)
			if not Inventory.heal(data, target, ceili(cap * 0.35)):
				return "目标生命已满。"
			Inventory.raise_pressure(data, target, "camp")
		"soothe":
			if demo.pending_ap != -1:
				return "下一战已有安抚代价待执行。"
			if not Inventory.calm(data, target, 15):
				return "目标没有压力。"
			demo.pending_ap = target
		"treat":
			if not data.units[target].statuses.has("bleeding") or not Inventory.pay(data.backpack, "bandage"):
				return "需要一名流血队员和一份绷带。"
			data.units[target].statuses.erase("bleeding")
			Inventory.heal(data, target, int(Specials.balance().healing_floor) if demo.has("p3") else 2)
		_: return "请选择一项休整。"
	demo.camp_receipts[demo.active] = {"choice": choice, "target": target}
	return ""


static func _chapter_relief(data: Dictionary, choice: String) -> String:
	var demo: Dictionary = data.run.demo
	if demo.debt_default or demo.chapter_relief.has(str(demo.chapter)):
		return "本章恢复机会已经关闭。"
	var changed := false
	for target in data.departure.size():
		if not Inventory.living(data, target):
			continue
		if choice == "calm":
			changed = Inventory.calm(data, target, 15) or changed
		elif choice == "heal":
			var cap: int = int(data.departure[target].stats.max_hp)
			if Inventory.heal(data, target, ceili(cap * 0.3)):
				Inventory.raise_pressure(data, target, "chapter")
				changed = true
	if not changed:
		return "队伍没有可获得该效果的成员。"
	demo.chapter_relief[str(demo.chapter)] = choice
	return ""


static func _settle_debt(data: Dictionary) -> void:
	var demo: Dictionary = data.run.demo
	var debt := int(demo.debt)
	if debt <= 0:
		return
	var payment := mini(debt, int(data.run.echoes))
	if payment > 0:
		Economy.change(data, "echoes", "debt/" + str(demo.chapter), "债主", "偿还借据", -payment)
	if payment < debt:
		demo.debt_default = true
		for i in data.departure.size():
			if Inventory.living(data, i):
				Inventory.raise_pressure(data, i, "debt")
		demo.notice = "债务未还清，章末恢复机会取消，存活成员压力 +5。"
	else:
		demo.notice = "已偿还 %d 残响。" % payment
	demo.debt = 0


static func close_battle(data: Dictionary) -> String:
	var run: Dictionary = data.run
	var demo: Dictionary = run.demo
	var settlement: Dictionary = data.settlement
	if demo.has("p3"):
		demo.p3.partners.merge(data.get("arena", {}).get("p3", {}).get("partners", {}), true)
	demo.battles.append(settlement.duplicate(true))
	run.last_settlement = settlement.duplicate(true)
	if data.outcome == "defeat":
		return Profile.finish(data, "defeat")
	var room := node(data)
	var encounter: String = str(room.get("p4_base", Route.encounter_id(room)))
	if room.kind == "boss":
		var boss_key: String = Catalog.encounter(encounter).get("boss_key", encounter)
		if boss_key not in demo.bosses:
			demo.bosses.append(boss_key)
	demo.pending_ap = int(settlement.recovery.get("ap_target", -1))
	_close_node(data)
	data.erase("settlement")
	data.outcome = ""
	return ""

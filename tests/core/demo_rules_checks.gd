extends "res://tests/core/core_fixture.gd"

const Catalog = preload("res://run/core_demo_catalog.gd")
const Adventure = preload("res://run/core_adventure.gd")
const Economy = preload("res://run/core_economy.gd")
const Inventory = preload("res://run/core_inventory.gd")
const Loot = preload("res://run/core_loot.gd")
const Relics = preload("res://run/core_relics.gd")
const Profile = preload("res://run/core_profile.gd")
const Shop = preload("res://run/core_shop.gd")
const Route = preload("res://run/core_route.gd")
const Progress = preload("res://run/core_progression.gd")
const Events = preload("res://run/core_events.gd")
const Questions = preload("res://run/core_question_events.gd")
const DemoSave = preload("res://run/core_demo_save.gd")
const Flow = preload("res://run/core_settlement.gd")
const Resolver = preload("res://combat/combat_effect_resolver.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const View = preload("res://run/core_battle_view.gd")
const AdventureView = preload("res://run/core_adventure_view.gd")
const KITS := [["heavy_blow", "bodyguard", "cleave"], ["arcane_bolt", "mend", "brace"]]

var base: Dictionary


func run() -> void:
	open_app(true)
	var departure := Controller.Setup.Departure.new()
	check(departure.open().is_empty(), "使用真实开局个体构建规则夹具")
	base = Adventure.create(2235, departure.build_members(departure.eligible_ids().slice(0, 2), KITS).members, {}, {})
	_inventory()
	_economy()
	_events()
	_question_events()
	_question_choices()
	_g02_four()
	_persistence()
	await _arenas()
	await _relics()
	_new_relics()
	finish()


func _inventory() -> void:
	var data := base.duplicate(true)
	var pack: Array = data.backpack
	pack[0].count = 4
	pack[2] = {"id": "ration", "count": 3}
	check(Inventory.move(pack, 2, 0).is_empty() and pack[0].count == 5 and pack[2].count == 2,
		"同物品转移最多补到堆叠上限")
	check(Inventory.move(pack, 1, 8).is_empty() and pack[1].is_empty() and pack[8].id == "bandage", "任意合法背包格之间转移")
	var max_hp: int = data.departure[0].stats.max_hp
	data.units[0].hp = max_hp - 4
	var expected_hp := mini(max_hp, max_hp - 4 + maxi(2, ceili(max_hp * 0.05)))
	check(Inventory.use(data, 0, 0, "").is_empty() and data.units[0].hp == expected_hp and pack[0].count == 4,
		"战斗外口粮恢复实际生命，已用数量减少")
	data.units[0].statuses.bleeding = {"expires_after": 3, "source_id": "spikes", "timed": true}
	pack[3] = {"id": "cleanser", "count": 1}
	check(not Inventory.use(data, 3, 0, "bleeding").is_empty() and pack[3].count == 1, "净化药的状态词表与绷带分离")
	check(Inventory.use(data, 8, 0, "").is_empty() and pack[8].is_empty() and not data.units[0].statuses.has("bleeding"),
		"绷带移除既有流血")
	pack[5] = {"id": "reverse_eye", "count": 1}
	check(not Inventory.use(data, 5, 0, "").is_empty() and pack[5].count == 1 and data.run.echoes == 0,
		"稀有收藏品占一格，携带期间不改变货币")
	data.run.status = "route"
	var moved := Adventure.apply(data, "discard_item", {"slot": 5, "confirmed": true})
	check(String(moved.error).is_empty() and moved.payload.backpack[5].is_empty(), "明确确认后丢弃一件")
	data.run.status = "battle"
	check(not String(Adventure.apply(data, "discard_item", {"slot": 5, "confirmed": true}).error).is_empty(),
		"战斗中拒绝丢弃")


func _economy() -> void:
	var shelf := ""
	for id: String in base.run.demo.shops:
		shelf = id
		break
	check(not shelf.is_empty(), "新地图生成了可进入的商店节点")
	if shelf.is_empty():
		return
	for sku: String in Catalog.content().shop:
		var data := base.duplicate(true)
		var spec: Array = Catalog.content().shop[sku]
		var room: Dictionary = data.run.demo.shops[shelf]
		for seed_value in 50:
			room = Shop.generate(seed_value, shelf, data.run.profile)
			if room.stock.has(sku):
				break
		check(room.stock.has(sku), "可通过正式商店生成 " + sku)
		if not room.stock.has(sku):
			continue
		data.run.demo.active = shelf
		data.run.status = "shop"
		data.run.demo.shops[shelf] = room
		var args := {"id": sku, "target": 0, "slot": 0, "confirmed": true}
		var failed_purchase := Adventure.apply(data, "buy", args)
		check(not String(failed_purchase.error).is_empty() and data.run.echoes == 0 and room.stock[sku] == 1,
			"余额不足保持库存 " + sku)
		Economy.change(data, "echoes", "fixture", "规则测试", "测试余额", 600)
		if sku == "S02":
			data.units[0].hp -= 4
		if sku == "S03":
			data.units[0].stress = 50
		if spec[2] == "upgrade":
			var found := false
			for a in 2:
				for b in 3:
					if Progress.upgrade_reason(data, spec[3], a, b).is_empty():
						args.target = a
						args.slot = b
						found = true
						break
				if found:
					break
		if spec[2] == "lesson":
			var found := false
			for a in 2:
				for b in [1, 2]:
					var options := Progress.offers(data, room.lesson, spec[3], a, b)
					if options.size() == 3:
						args.target = a
						args.slot = b
						args.skill = options[0]
						found = true
						break
				if found:
					break
		var result := Adventure.apply(data, "buy", args)
		check(String(result.error).is_empty(), "十二件 SKU 的有效交易 " + sku + (" · " + result.error if not result.error.is_empty() else ""))
		if not String(result.error).is_empty():
			continue
		var bought: Dictionary = result.payload
		var cost := Shop.price(data, sku, args.target)
		check(bought.run.echoes == 600 - cost and bought.run.demo.shops[shelf].stock[sku] == 0
			and bought.run.demo.ledger.size() == 2, "扣款、库存与收据同批变更 " + sku)
		check(not String(Adventure.apply(bought, "buy", args).error).is_empty(), "重复购买被拒绝 " + sku)
		match spec[2]:
			"heal": check(bought.units[0].hp == bought.departure[0].stats.max_hp, "治疗服务改变生命")
			"calm": check(bought.units[0].stress == 35, "减压服务改变压力")
			"lesson": check(bought.departure[args.target].skills[args.slot] == args.skill, "课程只修改合法技能槽")
			"upgrade": check(Progress.upgrades_for(bought, args.target).has(spec[3]), "强化记录只生效一维")
			"relic": check(bought.run.demo.relics.size() == 1, "交易交付真实持有的遗物")
			"item": check(Inventory.count(bought.backpack, "ration") == 2, "商品真实进入九格背包")
	var rescue := base.duplicate(true)
	rescue.run.status = "ended"
	check(not String(Profile.unlock(rescue, "calm_rally")).is_empty() and rescue.run.profile.memory == 0,
		"记忆不足拒绝永久解锁")
	check(Economy.change(rescue, "memory", "award", "fixture", "测试记忆", 60).is_empty()
		and Profile.unlock(rescue, "calm_rally").is_empty() and rescue.run.profile.memory == 0 and rescue.run.echoes == 0,
		"永久解锁只使用记忆，与残响分离")
	check(not Profile.unlock(rescue, "calm_rally").is_empty(), "重复解锁不二次扣款")
	var full := base.duplicate(true)
	full.run.status = "shop"
	full.run.demo.active = shelf
	for i in 9:
		full.backpack[i] = {"id": "ration", "count": 5}
	Economy.change(full, "echoes", "ready", "fixture", "测试余额", 10)
	check(not String(Adventure.apply(full, "buy", {"id": "S01"}).error).is_empty() and full.run.echoes == 10, "满背包拒绝商品并保留余额")
	var sparse := base.duplicate(true)
	sparse.departure[0].skills = ["", "", ""]
	var offers := Progress.offers(sparse, Progress.ordered_pool(sparse.run.profile, 2235, shelf), "offense", 0, 1)
	check(offers.size() == 3 and Progress.learn(sparse, Progress.ordered_pool(sparse.run.profile, 2235, shelf),
		"offense", 0, 1, offers[0]).is_empty() and sparse.departure[0].skills == ["", offers[0], ""],
		"教习可给空的 W 槽装入技能")
	check(Progress.upgrade_reason(sparse, "cooldown", 0, 0) == "该槽未装备技能。",
		"铁匠明确拒绝强化空槽")


func _events() -> void:
	for event: String in Catalog.content().events:
		if not event.begins_with("E"):
			continue
		var source := base.duplicate(true)
		Economy.change(source, "echoes", "fixture", "规则测试", "测试余额", 80)
		Inventory.give(source.backpack, "sedative")
		source.run.profile.unlocks.append("MINDREADER")
		var node := {"id": "event-" + event, "content": event, "roll": 0}
		for branch in [0, 1]:
			var data := source.duplicate(true)
			var original: String = data.departure[1].id
			var reaction := Events.resolve(data, node, {"choice": branch, "member": 1, "target": 0, "confirmed": true})
			check(String(reaction.error).is_empty(), "%s 的 %s 选项真实执行" % [event, "招募" if branch == 0 else "资源"])
			if branch == 0:
				check(data.run.profile.dogs.get(original, {}).get("life") == "MISSING"
					and data.run.demo.special.has(data.departure[1].id), "招募保留被换下的永久身份和离队结果")
		if event in ["E04", "E05"]:
			node.roll = 99
			var alternate := Events.resolve(source, node, {"choice": 1, "member": 1, "target": 0, "confirmed": true})
			check(String(alternate.error).is_empty() and alternate.receipt.roll == 99, "概率的另一结果使用已持久化掷值 " + event)
	var saved := base.duplicate(true)
	saved.run.status = "event"
	var event_graph: Dictionary = saved.run.demo.routes["1"]
	var event_id := Route.first_kind(event_graph, "event")
	saved.run.demo.active = event_id
	event_graph.nodes[event_id].content = "E03"
	check(DemoSave.valid(saved), "旧 E01–E06 节点仍可恢复")
	var first := Adventure.apply(saved, "event", {"choice": 1, "target": 0})
	check(String(first.error).is_empty() and first.payload.units[0].hp == saved.units[0].hp - 2
		and not String(Adventure.apply(first.payload, "event", {"choice": 1, "target": 0}).error).is_empty(),
		"事件选择保存代价后回到路线，只完成一次")


func _question_events() -> void:
	var definitions: Dictionary = Catalog.content().events
	var count := 0
	for id: String in definitions:
		if not id.begins_with("G") and not id.begins_with("CH"):
			continue
		count += 1
		check(definitions[id].choices.size() == 2, id + " 保留两个选项")
		var state := base.duplicate(true)
		state.backpack = Inventory.empty()
		var node := {"id": "question-" + id, "content": id, "roll": 0, "next": [], "layer": 3}
		var choice := 0 if id in ["CH1_03", "CH3_03"] else 1
		var result := Events.resolve(state, node, {"choice": choice, "target": 0, "target2": 1,
			"skill_slot": 1, "member": 1, "confirmed": true})
		check(String(result.error).is_empty(), id + " 零资源基础项可结算")
	check(count == 25, "新事件目录恰有 25 种")
	var entered := Adventure.apply(base, "starting", {"id": "R06"})
	var leaving: Dictionary = entered.payload
	var leave_id := Route.first_kind(Route.current(leaving.run.demo), "event")
	leaving.run.demo.active = leave_id
	leaving.run.status = "event"
	Route.current(leaving.run.demo).nodes[leave_id].content = "G07"
	var departed := Adventure.apply(leaving, "event", {"choice": -1})
	check(String(departed.error).is_empty() and departed.payload.run.status == "route"
		and departed.payload.run.demo.completed.has(leave_id)
		and departed.payload.run.demo.event_receipts[leave_id].choice == -1,
		"新事件离开按钮可结算并关闭节点")
	var used_common := {}
	for chapter: String in base.run.demo.routes:
		var route: Dictionary = base.run.demo.routes[chapter]
		var selected := {}
		for node: Dictionary in route.nodes.values():
			if node.kind == "event": selected[node.content] = true
		var common := 0
		var exclusive := 0
		for id: String in selected:
			if id.begins_with("G"):
				common += 1
				check(not used_common.has(id), id + " 跨章不重复")
				used_common[id] = true
			elif id.begins_with("CH" + chapter + "_"):
				exclusive += 1
		check(common == 2 and exclusive == 3, "第 " + chapter + " 章事件池为 2 通用加 3 专属")
	var fight := base.duplicate(true)
	var graph: Dictionary = fight.run.demo.routes["1"]
	var event_id := Route.first_kind(graph, "event")
	graph.nodes[event_id].content = "G09"
	fight.run.demo.active = event_id
	fight.run.demo.visited.append(event_id)
	fight.run.status = "event"
	var offer := Questions._g09_candidate(fight, graph.nodes[event_id])
	check(not offer.is_empty(), "G09 从当前章找到不重复候选")
	if not offer.is_empty():
		var started := Adventure.apply(fight, "event", {"choice": 0, "confirmed": true})
		check(String(started.error).is_empty() and started.payload.run.status == "battle_pending"
			and Route.encounter_id(started.payload.run.demo.routes["1"].nodes[event_id]) == offer,
			"G09 确认后进入待战并锁定遭遇")
		if String(started.error).is_empty():
			check(DemoSave.valid(started.payload), "G09 待战状态可保存")
			check(Save.commit(started.payload) == OK, "G09 待战存档可提交")
			var reloaded: Dictionary = Save.read().payload
			check(DemoSave.valid(reloaded) and Route.encounter_id(reloaded.run.demo.routes["1"].nodes[event_id]) == offer,
				"G09 读档保留同一遭遇")
			var victory := reloaded.duplicate(true)
			var result := {"id": victory.run.encounter.id, "outcome": "victory", "legacy_terminal": false,
				"sources": [{"id": "event_g09", "label": "事件奖金", "condition": "赢得事件战斗",
					"item": "", "kind": "echoes", "amount": 14}]}
			Flow.begin(victory, result)
			var opened := Flow.apply(victory, "rewards")
			var reward_id := "%s/event_g09" % result.id
			var claimed := Flow.apply(opened.payload, "claim", {"id": reward_id})
			check(String(claimed.error).is_empty() and claimed.payload.run.echoes == 14
				and not String(Flow.apply(claimed.payload, "claim", {"id": reward_id}).error).is_empty(),
				"G09 奖金 14 残响只能领取一次")
			var live: Dictionary = started.payload.duplicate(true)
			var member_id: String = live.departure[0].id
			live.run.demo.pending_effects = {member_id: {"guard": {"amount": 3, "source": "fixture"}}}
			var view := View.new()
			root.add_child(view)
			view.demo_config = Adventure.battle_config(live)
			var battle_error := view.start(app.roster, live.team, int(live.seed), {}, live.departure,
				live.run.encounter, live)
			check(battle_error.is_empty() and view.battle.player_units[0].statuses.has("guard")
				and view.battle.player_units[0].statuses.guard_power == 3,
				"G09 真正开战时施加待用护盾 3")
			if battle_error.is_empty():
				live.run.status = "battle"
				var persisted := Flow.battle_payload(view.battle.snapshot(), live.run, view.battle.context)
				check(persisted.run.demo.pending_effects.is_empty(), "首份战斗快照核销待用效果")
				var resumed := View.new()
				root.add_child(resumed)
				resumed.demo_config = Adventure.battle_config(persisted)
				var tactical: Dictionary = persisted.duplicate(true)
				tactical.erase("run")
				var resume_error := resumed.start(app.roster, persisted.team, int(persisted.seed), tactical,
					[], persisted.run.encounter)
				check(resume_error.is_empty() and resumed.battle.enemy_units.size() == view.battle.enemy_units.size()
					and resumed.battle.player_units[0].statuses.guard_power == 3,
					"G09 战中读档沿用同一阵容与护盾状态")
				view.battle.outcome = "victory"
				var real_result: Dictionary = view.battle.result_record()
				real_result.sources.append({"id": "event_g09", "label": "事件奖金", "condition": "赢得事件战斗",
					"item": "", "kind": "echoes", "amount": 14})
				var actual_settlement := Flow.battle_payload(view.battle.snapshot(), live.run, view.battle.context)
				Flow.begin(actual_settlement, real_result)
				check(Save._valid_run(actual_settlement), "G09 实际结果加奖金后符合存档结构")
				resumed.queue_free()
			view.queue_free()
	var p4: Dictionary = Adventure.create(2235, base.departure, {}, {}, true, true)
	check(not p4.is_empty() and DemoSave.valid(p4), "P4 新事件路线可创建并存档")
	if not p4.is_empty():
		var p4_route: Dictionary = p4.run.demo.routes["1"]
		var p4_event := Route.first_kind(p4_route, "event")
		p4_route.nodes[p4_event].content = "G09"
		p4.run.demo.active = p4_event
		p4.run.demo.visited.append(p4_event)
		p4.run.status = "event"
		check(not Questions._g09_candidate(p4, p4_route.nodes[p4_event]).is_empty(), "P4 G09 有严格候选")
		var p4_started := Adventure.apply(p4, "event", {"choice": 0, "confirmed": true})
		check(String(p4_started.error).is_empty() and DemoSave.valid(p4_started.payload),
			"P4 G09 锁定后待战存档有效")
		if String(p4_started.error).is_empty():
			var p4_view := View.new()
			root.add_child(p4_view)
			p4_view.demo_config = Adventure.battle_config(p4_started.payload)
			var p4_error := p4_view.start(app.roster, p4_started.payload.team, int(p4_started.payload.seed), {},
				p4_started.payload.departure, p4_started.payload.run.encounter, p4_started.payload)
			check(p4_error.is_empty() and p4_view.battle.enemy_units.size() > 0, "P4 G09 真实开战")
			p4_view.queue_free()
		for chapter in [2, 3]:
			var later: Dictionary = p4.duplicate(true)
			later.run.demo.chapter = chapter
			var later_route: Dictionary = later.run.demo.routes[str(chapter)]
			var later_id := Route.first_kind(later_route, "event")
			later_route.nodes[later_id].content = "G09"
			later.run.demo.active = later_id
			later.run.demo.visited = [later_id]
			later.run.status = "event"
			var later_offer := Questions._g09_candidate(later, later_route.nodes[later_id])
			check(not later_offer.is_empty(), "P4 第 %d 章 G09 有严格候选" % chapter)
	var healing := base.duplicate(true)
	healing.units[0].hp = 12
	var healed := Events.resolve(healing, {"id": "heat", "content": "CH2_02", "roll": 0}, {"choice": 0, "target": 0})
	check(String(healed.error).is_empty() and healing.units[0].hp == 12 + ceili(int(healing.departure[0].stats.max_hp) * 0.35)
		and healing.run.demo.pending_ap == 0, "CH2_02 回复 35% 并登记次战 AP")
	for sighting: Array in [["E01", 1, 5], ["G04", 1, 8], ["CH1_02", 0, 5]]:
		var prepared := base.duplicate(true)
		var record := Events.resolve(prepared, {"id": "guard-" + sighting[0], "content": sighting[0], "roll": 0},
			{"choice": sighting[1], "target": 0})
		var effects: Dictionary = prepared.run.demo.get("pending_effects", {}).get(prepared.departure[0].id, {})
		check(record.error.is_empty() and int(prepared.units[0].stress) == sighting[2] and effects.get("guard", {}).get("amount") == 3
			and not prepared.run.demo.scout, "%s 保留压力交换并登记 3 点开场护盾" % sighting[0])
	var masked := base.duplicate(true)
	var mask := Events.resolve(masked, {"id": "mask", "content": "CH3_02", "roll": 0}, {"choice": 0, "confirmed": true})
	check(String(mask.error).is_empty() and Relics.owns(masked, "R01") and masked.run.echoes == 14,
		"CH3_02 遗物及 14 残响一并结算")
	var trade := base.duplicate(true)
	trade.backpack = Inventory.empty()
	Inventory.give(trade.backpack, "ration")
	Inventory.give(trade.backpack, "ration")
	Economy.change(trade, "echoes", "trade-ready", "fixture", "余额", 6)
	var forward := Events.resolve(trade, {"id": "trade-a", "content": "G10", "roll": 0}, {"choice": 0})
	check(String(forward.error).is_empty() and Inventory.count(trade.backpack, "bandage") == 1
		and Inventory.count(trade.backpack, "cleanser") == 1 and trade.run.echoes == 0,
		"G10 A 消耗口粮及 6 残响兑换两件急救品")
	var reverse := Events.resolve(trade, {"id": "trade-b", "content": "G10", "roll": 0}, {"choice": 1})
	check(String(reverse.error).is_empty() and Inventory.count(trade.backpack, "ration") == 2 and trade.run.echoes == 6,
		"G10 B 返还行军品和 6 残响")


func _question_choices() -> void:
	var common := 0
	var chapter_counts := {1: 0, 2: 0, 3: 0}
	for id: String in Catalog.content().events:
		if not id.begins_with("G") and not id.begins_with("CH"): continue
		if id.begins_with("G"): common += 1
		else: chapter_counts[int(id[2])] += 1
		for choice in [0, 1]:
			var state := base.duplicate(true)
			Economy.change(state, "echoes", "choice-ready", "fixture", "余额", 100)
			for i in state.departure.size():
				state.units[i].hp = maxi(1, int(state.units[i].hp) - 20)
				state.units[i].stress = 30
			Inventory.give(state.backpack, "ration")
			Inventory.give(state.backpack, "bandage")
			Inventory.give(state.backpack, "cleanser")
			Inventory.give(state.backpack, "sedative")
			var graph: Dictionary = state.run.demo.routes["1"]
			var next_battle := Route.first_kind(graph, "battle")
			var fixture := {"id": "choice-" + id, "content": id, "roll": 0, "seed": 2235,
				"layer": 3, "next": [next_battle]}
			if id == "G09": fixture.next = []
			var args := {"choice": choice, "target": 0, "target2": 1, "skill_slot": 1,
				"member": 1, "confirmed": true, "category": "response"}
			if id == "G03" and choice == 0:
				var ordered := Progress.ordered_pool(state.run.profile, int(state.run.seed), fixture.id)
				for target in state.departure.size():
					for slot in [1, 2]:
						for category in ["offense", "response", "synergy"]:
							if Progress.offers(state, ordered, category, target, slot).size() == 3:
								args.target = target
								args.skill_slot = slot
								args.category = category
			if id == "G08" and choice == 0 or id == "CH2_04":
				var kind := "cooldown" if id == "G08" else ("range" if choice == 0 else "shield")
				for target in state.departure.size():
					for slot in [0, 1, 2]:
						if Progress.upgrade_reason(state, kind, target, slot).is_empty():
							args.target = target
							args.skill_slot = slot
			var result := Events.resolve(state, fixture, args)
			check(String(result.error).is_empty(), id + " 选项 " + ("A" if choice == 0 else "B") + " 可结算")
	check(common == 10 and chapter_counts[1] == 5 and chapter_counts[2] == 5 and chapter_counts[3] == 5,
		"新事件维持 10 通用与每章 5 专属")
	var ui_state := base.duplicate(true)
	var ui_graph: Dictionary = ui_state.run.demo.routes["1"]
	var ui_id := Route.first_kind(ui_graph, "event")
	ui_state.run.demo.active = ui_id
	ui_state.run.status = "event"
	var panel := AdventureView.new()
	root.add_child(panel)
	for event_id in ["G03", "G09", "CH2_05"]:
		ui_graph.nodes[ui_id].content = event_id
		panel.render(ui_state)
		check(panel.find_children("*", "Button", true, false).size() >= 3,
			event_id + " 事件界面可绘制选项与返回")
	panel.queue_free()
	var capped := base.duplicate(true)
	for i in 13:
		capped.run.demo.relics.append({"id": "limit-%d" % i, "owner": "", "disabled": false})
	Economy.change(capped, "echoes", "limit-ready", "fixture", "余额", 100)
	var repair := Events.resolve(capped, {"id": "capped-repair", "content": "G06", "roll": 0},
		{"choice": 1, "target": 0})
	check(String(repair.error).is_empty() and capped.run.echoes == 102 and capped.run.demo.relics.size() == 13,
		"13 件遗物时 G06 B 仅领取 2 残响保底")
	var full_relic := Events.resolve(capped, {"id": "capped-r08", "content": "CH1_04", "roll": 0},
		{"choice": 0})
	check(not String(full_relic.error).is_empty() and capped.run.echoes == 102,
		"13 件遗物时不能通过事件折现 50 残响")
	var pressured := base.duplicate(true)
	for i in pressured.departure.size():
		pressured.units[i].hp -= 20
		pressured.units[i].stress = 190
	var healed := Events.resolve(pressured, {"id": "pressure-limit", "content": "CH3_03", "roll": 0},
		{"choice": 0, "target": 0})
	check(String(healed.error).is_empty() and pressured.run.echoes == 2 and pressured.units[0].stress == 190,
		"CH3_03 超过 189 压力时走免费保底，不截断压力")
	var shield_unit := Unit.new()
	root.add_child(shield_unit)
	shield_unit.relic_guard = true
	shield_unit.statuses.apply("guard", "G02/fixture", 1, true)
	shield_unit.statuses.guard_power = 3
	shield_unit.core_consume_guard()
	check(not shield_unit.statuses.has("guard"), "G02 一次性护盾不受 R10 分段延长")
	shield_unit.queue_free()


func _g02_four() -> void:
	var departure := Controller.Setup.Departure.new()
	check(departure.open().is_empty(), "G02 四犬夹具使用真实开局个体")
	var ids := departure.eligible_ids().slice(0, 4)
	var four := Adventure.create(2235, departure.build_members(ids, [KITS[0], KITS[1], KITS[0], KITS[1]]).members, {}, {})
	for i in 4:
		four.units[i].stress = 30
	var both := Events.resolve(four, {"id": "g02-four", "content": "G02", "roll": 0, "next": []},
		{"choice": 1, "target": 0, "target2": 1})
	check(String(both.error).is_empty() and four.units[0].stress == 25 and four.units[1].stress == 25
		and four.units[2].stress == 30 and four.units[3].stress == 30,
		"G02 B 四犬只减两人各 5，合计不超过 10")
	var lone := four.duplicate(true)
	for i in 4:
		lone.units[i].stress = 0
	lone.units[2].stress = 30
	var single := Events.resolve(lone, {"id": "g02-single", "content": "G02", "roll": 0, "next": []},
		{"choice": 1, "target": 2, "target2": 3})
	check(String(single.error).is_empty() and lone.units[2].stress == 25 and lone.units[3].stress == 0,
		"G02 B 仅一人有压力时只减该队员 5")
	var zero := four.duplicate(true)
	for i in 4:
		zero.units[i].stress = 0
	zero.run.echoes = 0
	var fallback := Events.resolve(zero, {"id": "g02-zero", "content": "G02", "roll": 0, "next": []},
		{"choice": 1, "target": 0, "target2": 1})
	check(String(fallback.error).is_empty() and zero.run.echoes == 2,
		"G02 B 全员零压走 2 残响保底")
	var pair := base.duplicate(true)
	pair.units[0].stress = 30
	pair.units[1].stress = 30
	var pair_result := Events.resolve(pair, {"id": "g02-pair", "content": "G02", "roll": 0, "next": []},
		{"choice": 1, "target": 0, "target2": 1})
	check(String(pair_result.error).is_empty() and pair.units[0].stress == 25 and pair.units[1].stress == 25,
		"G02 B 双犬旧行为保持两人各 5")


func _persistence() -> void:
	var data := base.duplicate(true)
	check(Save.commit(data) == OK, "建立独立核心事务对照")
	var fingerprint: String = Save.read().revision
	var lease := ProjectSettings.globalize_path(Save.PATH) + ".lease"
	var owner := lease.path_join("owner-%d" % OS.get_process_id())
	DirAccess.make_dir_absolute(lease)
	var marker := FileAccess.open(owner, FileAccess.WRITE)
	marker.close()
	var committed: Dictionary = Adventure.apply(data, "starting", {"id": "R06"}).payload
	check(Save.commit(committed, fingerprint) == ERR_BUSY and Save.read().revision == fingerprint, "活跃提交租约保护已有档案")
	DirAccess.remove_absolute(owner)
	var stopped := 2147483646
	while OS.is_process_running(stopped):
		stopped -= 1
	var abandoned := lease.path_join("owner-%d" % stopped)
	marker = FileAccess.open(abandoned, FileAccess.WRITE)
	marker.close()
	var partial_path := Save.PATH + ".interrupted.tmp"
	var partial := FileAccess.open(partial_path, FileAccess.WRITE)
	partial.store_string("{partial")
	partial.close()
	check(Save.read().revision == fingerprint, "进程中断留下的部分临时文件不会被当成存档")
	check(Save.commit(committed, fingerprint) == OK and Save.read().payload.run.status == "route", "失活租约释放后可以提交")
	check(Save.commit(data, fingerprint) == ERR_BUSY and Save.read().payload.run.status == "route", "陈旧版本无法覆盖已生效事务")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(partial_path))

	var bank := base.duplicate(true)
	bank.run.demo.bosses.append("clock_boss")
	bank.run.demo.battles.append({"id": "fixture"})
	bank.backpack[2] = {"id": "reverse_eye", "count": 1}
	var resting_id := "other-dog"
	bank.run.profile.dogs[resting_id] = {"rest": 1, "life": "ALIVE"}
	bank.run.demo.resting_at_start.append(resting_id)
	check(Profile.finish(bank, "retreated").is_empty() and bank.run.profile.memory == 60
		and bank.run.profile.banked.reverse_eye == 1 and "MINDREADER" in bank.run.profile.unlocks,
		"撤离、首杀和稀有品各有一次自己的入账凭证")
	check(bank.run.profile.dogs[resting_id].rest == 0, "未参加本次有效冒险的休整个体恢复")
	check(not Profile.finish(bank, "retreated").is_empty() and bank.run.profile.memory == 60, "终局凭证阻止重复发放记忆")
	var failed := base.duplicate(true)
	failed.backpack[2] = {"id": "reverse_eye", "count": 1}
	failed.run.demo.bosses.append("clock_boss")
	check(Profile.finish(failed, "defeat").is_empty() and failed.run.profile.banked.is_empty()
		and failed.run.profile.memory == 0 and failed.run.demo.final.progress == 0, "失败不存收藏、不产生首领或通关记忆")


func _arenas() -> void:
	for id: String in Catalog.arenas().maps:
		var grid := Board.Grid.new()
		grid.battlefield_data = Catalog.field(id)
		root.add_child(grid)
		var map: Dictionary = Catalog.arenas().maps[id]
		var start_hex := Catalog.axial(map.players[0])
		var route := grid.navigation_costs(start_hex)
		check(grid.cells.size() == int(map.size[0] * map.size[1]) and Catalog.axial(map.enemies[0]) in route,
			"%s 尺寸与步行连通性" % id)
		check(grid.objects.size() == map.crates.size(), "%s 按设计加载固定木箱" % id)
		grid.queue_free()
	await process_frame
	for id: String in Catalog.arenas().enemies:
		if not id.begins_with("EN"):
			continue
		var encounter := _encounter_for(id)
		var view := _mount(encounter)
		var battle := view.battle
		var enemy: Unit = battle.enemy_units.filter(func(unit: Unit) -> bool: return unit.template_id == id)[0]
		var plan := _prepare_enemy(battle, enemy)
		check(not plan.is_empty(), "%s 用真实棋盘生成 %s 预警" % [id, Catalog.arenas().enemies[id][6]])
		if not plan.is_empty():
			battle.arena.state.plans[String(enemy.name)] = plan
			battle.arena.state.turns_done = plan.ready
			check(battle.arena.execute(enemy) and not battle.arena.state.plans.has(String(enemy.name)), "%s 执行并消费预警" % id)
		view.queue_free()
		await process_frame
	for id: String in ["clock_boss", "furnace_boss"]:
		var view := _mount(id)
		var battle := view.battle
		battle.outcome = "victory"
		check(int(battle._demo_sources()[0].amount) == 40, "%s 首领胜利基础残响为 40" % id)
		battle.outcome = ""
		var enemy := battle.enemy_units[0]
		check(not battle.arena.warning_cells().is_empty() and battle.arena.state.phase == 1, "%s 公开第一阶段危险格" % id)
		enemy.take_damage(ceili(enemy.max_hp / 2.0))
		check(battle.arena.state.phase == 2 and battle.arena.warning_cells().is_empty(), "过半生命后首领只进入一次转换缓冲")
		battle.round_number = int(battle.arena.state.transition_until) + 1
		var plan: Dictionary = battle.arena._prepare(enemy)
		check(plan.segments.size() == 2 and not plan.cells.is_empty(), "%s 第二阶段准备两段实格攻击" % id)
		check(plan.segments.all(func(part: Dictionary) -> bool: return int(part.damage) >= 14),
			"%s 第二阶段段落伤害读取首领攻击力" % id)
		battle.arena.state.plans[String(enemy.name)] = plan
		var map: Dictionary = battle.arena.map
		var plate := Catalog.axial(map.switches[0].at)
		var target := battle.player_units[0]
		battle._move_actor(target, plate)
		battle._landing(target)
		check(battle.arena.switch_off(map.switches[0].id), "%s 真实踏板关闭对应半侧" % id)
		view.queue_free()
		await process_frame
	for entry: Array in [["salt", 10], ["chain_elite", 22]]:
		var reward_view := _mount(entry[0])
		var reward_battle := reward_view.battle
		reward_battle.outcome = "victory"
		check(int(reward_battle._demo_sources()[0].amount) == int(entry[1]), "%s 胜利基础残响" % entry[0])
		reward_view.queue_free()
		await process_frame
	var ecology_view := _mount("ecology_08", [], -1, {}, true)
	var ecology_battle := ecology_view.battle
	ecology_battle.outcome = "victory"
	check(int(ecology_battle._demo_sources()[0].amount) == 25, "生态精英使用 25 残响奖励")
	ecology_view.queue_free()
	await process_frame
	var rescue_view := _mount("relay")
	var battle := rescue_view.battle
	var dog := battle.player_units[0]
	battle._move_actor(dog, Catalog.axial(battle.arena.map.rescue))
	battle._landing(dog)
	check(battle.arena.state.rescue_round == battle.round_number, "病灯驿站踏上接应格启动计时")
	battle.round_number += 1
	battle._move_actor(dog, Catalog.axial(battle.arena.map.exit))
	battle._landing(dog)
	check(battle.arena.state.rescued and battle.enemy_units[0].is_alive(), "下一轮回到出口形成独立胜利条件")
	rescue_view.queue_free()
	await process_frame


func _encounter_for(id: String) -> String:
	for encounter: String in Catalog.arenas().encounters:
		if id in Catalog.encounter(encounter).enemies:
			return encounter
	return ""


func _prepare_enemy(battle: Battle, enemy: Unit) -> Dictionary:
	var key: String = Catalog.arenas().enemies[enemy.template_id][6]
	if key == "tide":
		battle.round_number = 2
	if key == "reflect":
		var pivot := Catalog.axial(battle.arena.map.reflector)
		_place_near(battle, enemy, pivot)
		_place_near(battle, battle.player_units[0], pivot)
	elif key in ["heal", "buff"]:
		for ally: Unit in battle.enemy_units:
			if ally != enemy and ally.is_alive():
				_place_near(battle, ally, enemy.hex_coordinate)
				ally.take_damage(1)
				break
	else:
		_place_near(battle, battle.player_units[0], enemy.hex_coordinate)
	if key == "bite_guard":
		battle.arena.moved(enemy)
	return battle.arena._prepare(enemy)


func _place_near(battle: Battle, unit: Unit, center: Vector2i) -> void:
	for at: Vector2i in battle.grid.get_hex_neighbors(center):
		if not battle.grid.is_blocked(at) and not battle.grid.is_hazard(at):
			battle._move_actor(unit, at)
			return


func _mount(encounter_name: String, relics: Array[String] = [], bound: int = -1, saved: Dictionary = {},
		ecology: bool = false) -> View:
	var data := base.duplicate(true)
	for id: String in relics:
		var index := bound if Relics.definition(id)[1] == "赋能" else -1
		check(Relics.grant(data, id, "规则核查", index).is_empty(), "有效获取 " + id)
	var configuration := Catalog.encounter(encounter_name)
	configuration.merge({"relics": data.run.demo.relics, "special": {}, "upgrades": {}, "debt": 0})
	if ecology:
		configuration.p4 = {}
	var view := View.new()
	view.demo_config = configuration
	root.add_child(view)
	check(view.start(app.roster, data.team, 2235, saved, data.departure, data.run.encounter, data).is_empty(), "实际战斗加载 " + encounter_name)
	return view


func _relics() -> void:
	var view := _mount("salt", ["R01", "R02", "R03", "R04", "R05", "R06", "R07", "R08"])
	var battle := view.battle
	var first := battle.player_units[0]
	var other := battle.player_units[1]
	check(first.statuses.has("braced") and other.statuses.has("braced"), "R08 开场统一事件为两犬锚定")
	check(battle.visible_intents().values().any(func(label: String) -> bool: return label.contains("区域")),
		"R01 公布普通意图区域")
	battle._move_actor(first, Catalog.axial([1, 0]))
	battle._move_actor(other, Catalog.axial([2, 0]))
	var costs := battle.grid.get_reachable_costs(first.hex_coordinate, 2)
	check(costs.has(Catalog.axial([3, 0])) and not costs.has(Catalog.axial([2, 0])), "R03 穿越友军但不能占友军格")
	first.stress = 10
	other.stress = 70
	check(battle.arena._mental_target([first, other]) == other, "精神攻击优先高压目标")
	first.stress = 0
	other.stress = 0
	first.statuses.remove("guard")
	first.resolve_override = "affliction"
	first.resolve_override_id = "selfish"
	first.add_stress(100, "fixture")
	check(first.statuses.has("affliction") and first.statuses.has("guard") and battle.arena.state.first_panic,
		"R05 首次崩溃真实给盾")
	var old_pressure := other.stress
	first.take_damage(first.hp)
	check(other.stress == old_pressure + 5 and battle.arena.state.first_death, "R07 死亡加压后减一")
	other.max_hp = 20
	other.hp = 5
	var before := other.stress
	other.begin_core_turn()
	check(other.stress == before, "R04 在 25% 生命时不加低生命压力")
	other.hp = 3
	other.begin_core_turn()
	check(other.stress == before + 5, "R04 在 15% 生命时增加低生命压力")
	battle.arena.acted(other, "move")
	other.ap = 1
	battle.arena.end_player(other)
	other.ap = 3
	battle.arena.begin_player(other)
	check(other.ap == 4 and not battle.arena.state.banked_ap.has(String(other.name)), "R02 按真实回合边界一次性返还 AP")
	var enemy := battle.enemy_units[0]
	_place_near(battle, other, enemy.hex_coordinate)
	enemy.hp = 1
	other.ap = 1
	battle.resolver.resolve(other, enemy, [Effect.make(Effect.Type.DAMAGE, 4)], enemy.hex_coordinate, "ATTACK")
	check(other.ap == 2 and battle.arena.state.kill_round == battle.round_number, "R06 直接击杀事件返还 AP")
	view.queue_free()
	await process_frame
	var binding := base.duplicate(true)
	Relics.grant(binding, "R09", "fixture", 0)
	Relics.grant(binding, "R10", "fixture", 0)
	check(not Relics.grant(binding, "R11", "fixture", 0).is_empty() and binding.run.demo.relics.size() == 2,
		"同一队员最多绑定两件赋能")
	Relics.disable_owner(binding.run.demo.relics, binding.departure[0].id)
	check(not Relics.enabled(binding.run.demo.relics, "R09", binding.departure[0].id), "绑定者死亡后的失效标记可保存")
	await _bound_effects()


func _new_relics() -> void:
	check(Relics.definition("R13")[0] == "反牵铆钉" and Relics.definition("R18")[0] == "退房押金牌",
		"R13–R18 六件新遗物已登记")
	var relics: Array[String] = ["R13", "R14", "R15", "R16", "R17", "R18"]
	var view := _mount("terrace", relics, 0)
	var battle := view.battle
	var owner := battle.player_units[0]
	var other := battle.player_units[1]
	var enemy := battle.enemy_units[0]
	check(owner.relic_anchor and not other.relic_anchor, "R13 仅绑定队员启用")
	var before := owner.hex_coordinate
	for origin: Vector2i in battle.grid.cells:
		if battle.grid.hex_distance(origin, before) != 1:
			continue
		var goal: Vector2i = before + (before - origin)
		if not battle.grid.cells.has(goal) or battle.grid.is_hazard(goal) or battle.grid.is_blocked(goal):
			continue
		if battle.grid.elevation(goal) != battle.grid.elevation(before):
			continue
		if battle.apply_forced_move(enemy, owner, 1, false, origin) and owner.hex_coordinate != before:
			break
	check(owner.hex_coordinate != before and owner.statuses.has("braced"), "R13 实际被推后立即锚定")
	check(int(owner.statuses.entries.get("braced", {}).get("expires_after", -1)) == owner.statuses.own_turns_started + 1,
		"R13 锚定在下个自身回合结束时过期")
	other.ap = 1
	other.stress = 50
	battle.arena.end_player(other)
	var snapshot := battle.snapshot()
	view.queue_free()
	view = _mount("terrace", relics, 0, snapshot)
	battle = view.battle
	owner = battle.player_units[0]
	other = battle.player_units[1]
	enemy = battle.enemy_units[0]
	check(owner.relic_anchor_used and owner.statuses.remove("braced"), "R13 续档保留锚定和触发次数")
	battle.arena.anchor_after_displacement(owner)
	check(not owner.statuses.has("braced"), "R13 每场只能触发一次")
	battle.arena.begin_player(other)
	check(other.stress == 40, "R17 高压留 AP 结束回合后下回合减压")
	other.stress = 30
	battle.arena.mechanism_used(other)
	check(other.stress == 20, "R15 首次关闭机关减压")
	battle.arena.mechanism_used(other)
	check(other.stress == 20, "R15 每场只触发一次")
	other.stress = 40
	other.max_hp = 100
	other.hp = 45
	battle.arena.heal_item_used(other, other, 5)
	check(other.stress == 40, "R16 治疗自身不消耗限次")
	battle.arena.heal_item_used(owner, other, 5)
	check(other.stress == 35, "R16 半血以下治疗道具减压")
	battle.arena.heal_item_used(owner, other, 5)
	check(other.stress == 35, "R16 每场只能触发一次")
	battle.grid.heights[owner.hex_coordinate] = 2
	battle.grid.heights[enemy.hex_coordinate] = 0
	battle.arena.combat_event("EFFECT", {"effect": Effect.Type.DAMAGE, "actual": 2,
		"source_type": "ATTACK", "unit": battle._unit_data(owner), "target": String(enemy.name)})
	check(enemy.statuses.has("vulnerable") and battle.arena.state.relic_flags.get("high_attack_used", false),
		"R14 高地普攻低地后施加易伤")
	view.queue_free()
	var leave := base.duplicate(true)
	Relics.grant(leave, "R18", "规则核查")
	var before_echo: int = leave.run.echoes
	var first := Questions.resolve(leave, {"id": "Q1", "content": "G01"}, {"choice": -1})
	var second := Questions.resolve(leave, {"id": "Q2", "content": "G01"}, {"choice": -1})
	check(first.error.is_empty() and leave.run.echoes == before_echo + 6 and second.error.is_empty(),
		"R18 每章首次离开问号房返还 6 残响且不重复")


func _bound_effects() -> void:
	var view := _mount("salt", ["R09", "R10"], 0)
	var battle := view.battle
	var owner := battle.player_units[0]
	var enemy := battle.enemy_units[0]
	_place_near(battle, owner, enemy.hex_coordinate)
	enemy.statuses.apply("vulnerable")
	var first := battle.resolver.resolve(owner, enemy, [Effect.make(Effect.Type.DAMAGE, 2)], enemy.hex_coordinate, "ATTACK")
	var next := battle.resolver.resolve(owner, enemy, [Effect.make(Effect.Type.DAMAGE, 2)], enemy.hex_coordinate, "ATTACK")
	check(first.damage == next.damage + 1 and owner.relic_damage_used, "R09 易伤首击有额外伤害，同回合第二击无加成")
	owner.statuses.apply("guard")
	var hit := Effect.make(Effect.Type.DAMAGE, 4)
	var blocked := battle.resolver.resolve(enemy, owner, [hit], owner.hex_coordinate, "ATTACK")
	var second := battle.resolver.resolve(enemy, owner, [hit], owner.hex_coordinate, "ATTACK")
	check(blocked.damage == 2 and second.damage == 3 and not owner.statuses.has("guard"), "R10 两段护盾分别减 2 和 1 后消失")
	view.queue_free()
	await process_frame
	view = _mount("terrace", ["R11", "R12"], 0)
	battle = view.battle
	owner = battle.player_units[0]
	battle._move_actor(owner, Catalog.axial([3, 2]))
	owner.quick_climb = true
	var up := Catalog.axial([4, 2])
	check(battle.grid.uses_climb_perk(owner.hex_coordinate, up, 1), "R11 从地图实际坡口折减首次上坡")
	owner.quick_climb = false
	check(not battle.grid.get_reachable_costs(owner.hex_coordinate, 1).has(up), "坡口折减耗用后仍需两步")
	owner.stress = 2
	var partner := battle.player_units[1]
	partner.stress = 40
	var calm := Progress.skill("calm_rally")
	var expected := 2 + floori(owner.composure * 0.25)
	var result := battle.resolver.resolve(owner, partner, calm.effects, partner.hex_coordinate, "SKILL", Resolver.action_context(owner, "SKILL", calm))
	check(result.stress_removed == expected and partner.stress == 40 - expected, "R12 低压持有者为同伴减压额外加一")
	view.queue_free()
	await process_frame

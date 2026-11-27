extends RefCounted

const Catalog = preload("res://run/core_demo_catalog.gd")
const Economy = preload("res://run/core_economy.gd")
const Inventory = preload("res://run/core_inventory.gd")
const Loot = preload("res://run/core_loot.gd")
const Progression = preload("res://run/core_progression.gd")
const Relics = preload("res://run/core_relics.gd")
const RELIC_STOCK := {"ordinary": ["R09", "R12"], "advanced": ["R07", "R10", "R11"], "cursed": ["R01"]}


static func generate(seed_value: int, node: String, profile: Dictionary) -> Dictionary:
	var growth := Catalog.shuffle(["tutor", "smith"], seed_value, "shop-growth", node)
	var optional := Catalog.shuffle([growth[1], "scavenger"], seed_value, "shop-third", node)
	var merchants := [growth[0], "provision"]
	if Catalog.seed_for(seed_value, "shop-count", node) % 2 == 0:
		merchants.append(optional[0])
	var stock := {}
	var relics := {}
	for id: String in merchants:
		for sku: String in Catalog.content().merchants[id].stock:
			stock[sku] = 1
			var spec: Array = Catalog.content().shop[sku]
			if spec[2] == "relic":
				var options := Catalog.shuffle(RELIC_STOCK[spec[3]], seed_value, "shop-relic-" + sku, node)
				relics[sku] = options[0]
	return {"merchants": merchants, "stock": stock, "purchases": {}, "relics": relics,
		"lesson": Progression.ordered_pool(profile, seed_value, node), "sales": 0}


static func price(data: Dictionary, sku: String, target: int = -1) -> int:
	var spec: Array = Catalog.content().shop[sku]
	var base := int(spec[1])
	if spec[2] == "upgrade" and Progression.upgrades_for(data, target).size() == 1:
		base = 60
	return ceili(base * (1.2 if int(data.run.demo.chapter) >= 2 else 1.0))


static func buy(data: Dictionary, args: Dictionary) -> String:
	var demo: Dictionary = data.run.demo
	var id: String = args.get("id", "")
	var shop: Dictionary = demo.shops[demo.active]
	if int(shop.stock.get(id, 0)) <= 0:
		return "该商品不在当期库存，或已经售完。"
	var target := int(args.get("target", -1))
	var slot := int(args.get("slot", -1))
	var spec: Array = Catalog.content().shop[id]
	var cost := price(data, id, target)
	if data.run.echoes < cost:
		return "残响不足，还差 %d。" % (cost - int(data.run.echoes))
	var error := ""
	match spec[2]:
		"item":
			if Loot.available_slot(data.backpack, spec[3]) < 0:
				return "背包没有空位。请先整理背包。"
			error = Inventory.give(data.backpack, spec[3])
		"heal":
			if not Inventory.living(data, target):
				return "请选择存活队员。"
			if not Inventory.heal(data, target, ceili(int(data.departure[target].stats.max_hp) * 0.5)):
				return "目标已达到可治疗上限。"
		"calm":
			if not Inventory.calm(data, target, 15):
				return "请选择有压力的存活队员。"
		"lesson":
			error = Progression.learn(data, shop.lesson, spec[3], target, slot, args.get("skill", ""))
		"upgrade":
			error = Progression.upgrade(data, spec[3], target, slot)
		"relic":
			var relic: String = shop.relics[id]
			if Relics.definition(relic)[2] == "诅咒" and not args.get("confirmed", false):
				return "确认诅咒代价后才能购买。"
			error = Relics.grant(data, relic, demo.active + "/" + id, target)
	if not error.is_empty():
		return error
	error = Economy.change(data, "echoes", demo.active + "/" + id, demo.active, "购买 " + id, -cost)
	if not error.is_empty():
		return error
	shop.stock[id] = 0
	shop.purchases[id] = {"price": cost, "target": target, "slot": slot, "skill": args.get("skill", "")}
	return ""


static func sell(data: Dictionary, slot: int) -> String:
	if slot not in range(9):
		return "请选择背包中的普通收藏品。"
	var item: Dictionary = data.backpack[slot]
	var id: String = item.get("id", "")
	if not Loot.COLLECTIBLE_SALE.has(id):
		return "这格没有可售的普通收藏品。"
	var node: String = data.run.demo.active
	var shop: Dictionary = data.run.demo.shops[node]
	var error := Economy.change(data, "echoes", "%s/sale/%d" % [node, shop.sales], node,
		"出售 " + Loot.item_name(id), Loot.COLLECTIBLE_SALE[id])
	if not error.is_empty():
		return error
	shop.sales = int(shop.sales) + 1
	Inventory.take(data.backpack, slot)
	return ""

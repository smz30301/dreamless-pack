extends RefCounted

const Catalog = preload("res://run/core_demo_catalog.gd")
const Inventory = preload("res://run/core_inventory.gd")
const Economy = preload("res://run/core_economy.gd")


static func definition(id: String) -> Array:
	return Catalog.content().relics.get(id, [])


static func owns(data: Dictionary, id: String) -> bool:
	return data.run.demo.relics.any(func(row: Dictionary) -> bool: return row.id == id)


static func eligible(data: Dictionary, id: String, target: int = -1) -> String:
	var item := definition(id)
	if item.is_empty() or owns(data, id):
		return "此遗物已持有或不可获得。"
	var rows: Array = data.run.demo.relics
	if item[1] == "规则" and rows.any(func(row: Dictionary) -> bool:
		var existing := definition(row.id)
		return existing[1] == "规则" and existing[3] == item[3]):
		return "此规则已有遗物改写。"
	if item[1] != "赋能":
		return ""
	if not Inventory.living(data, target):
		return "请选择存活队员永久绑定。"
	var member_id: String = data.departure[target].id
	if rows.filter(func(row: Dictionary) -> bool: return row.owner == member_id).size() >= 2:
		return "队员的两件赋能位已经占用。"
	if Inventory.special(data, target) == "MAGNET" and id == "R10":
		return "磁石拒绝护盾。"
	return ""


static func binding_targets(data: Dictionary, id: String) -> Array[int]:
	var targets: Array[int] = []
	for index in data.departure.size():
		if eligible(data, id, index).is_empty():
			targets.append(index)
	return targets


static func reward_options(data: Dictionary, preferred: String, source: String) -> Array[String]:
	var options: Array[String] = []
	if data.run.demo.relics.size() >= 13:
		return options
	var pool := Catalog.shuffle(Catalog.content().relics.keys(), int(data.run.seed), "reward-relics", source)
	pool.erase(preferred)
	pool.push_front(preferred)
	for id: String in pool:
		var item := definition(id)
		if id != preferred and item[2] == "诅咒":
			continue
		if item[1] == "赋能":
			if binding_targets(data, id).is_empty():
				continue
		elif not eligible(data, id).is_empty():
			continue
		options.append(id)
		if options.size() == 2:
			break
	return options


static func grant(data: Dictionary, id: String, source: String, target: int = -1) -> String:
	var error := eligible(data, id, target)
	if not error.is_empty():
		return error
	if data.run.demo.relics.size() >= 13:
		return Economy.change(data, "echoes", "over-cap/" + source + "/" + id, source, "遗物超出上限", 50)
	var item := definition(id)
	var owner: String = data.departure[target].id if item[1] == "赋能" else ""
	data.run.demo.relics.append({"id": id, "source": source, "owner": owner,
		"type": item[1], "rarity": item[2], "time": int(Time.get_unix_time_from_system()),
		"stacks": 1, "disabled": false})
	return ""


static func disable_owner(relics: Array, id: String) -> void:
	for row: Dictionary in relics:
		if row.owner == id:
			row.disabled = true


static func enabled(relics: Array, id: String, owner: String = "") -> bool:
	return relics.any(func(row: Dictionary) -> bool: return row.id == id and row.owner == owner and not row.disabled)

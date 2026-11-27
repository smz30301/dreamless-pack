extends RefCounted

const Loot = preload("res://run/core_loot.gd")
const Specials = preload("res://run/core_special_catalog.gd")
const CLEANSE := ["vulnerable", "weak", "rooted", "disrupted"]


static func empty() -> Array:
	return [{}, {}, {}, {}, {}, {}, {}, {}, {}]


static func opening() -> Array:
	var pack := empty()
	pack[0] = {"id": "ration", "count": 1}
	pack[1] = {"id": "bandage", "count": 1}
	return pack


static func count(pack: Array, id: String) -> int:
	var amount := 0
	for row: Dictionary in pack:
		if row.get("id") == id:
			amount += int(row.count)
	return amount


static func pay(pack: Array, id: String, amount: int = 1) -> bool:
	if count(pack, id) < amount:
		return false
	for i in pack.size():
		if amount == 0:
			return true
		var row: Dictionary = pack[i]
		if row.get("id") == id:
			var taken := mini(amount, int(row.count))
			take(pack, i, taken)
			amount -= taken
	return true


static func take(pack: Array, slot: int, amount: int = 1) -> void:
	pack[slot].count = int(pack[slot].count) - amount
	if pack[slot].count == 0:
		pack[slot] = {}


static func move(pack: Array, source: int, target: int) -> String:
	if source not in range(9) or target not in range(9) or source == target or pack[source].is_empty():
		return "请选择一格物品和另一目标格。"
	var first: Dictionary = pack[source]
	var second: Dictionary = pack[target]
	var id: String = first.id
	if second.get("id") == id and Loot.CONSUMABLE_LIMITS.has(id):
		var amount := mini(int(first.count), Loot.stack_limit(id) - int(second.count))
		if amount <= 0:
			return "目标格已达堆叠上限。"
		second.count = int(second.count) + amount
		take(pack, source, amount)
	else:
		pack[source] = second
		pack[target] = first
	return ""


static func give(pack: Array, id: String, replacement: int = -1) -> String:
	var slot := Loot.available_slot(pack, id)
	if slot < 0:
		slot = replacement
	if slot not in range(9) or Loot.stack_limit(id) == 0:
		return "背包已满，请选择替换格或返回。"
	Loot.put_one(pack, id, slot)
	return ""


static func living(data: Dictionary, target: int) -> bool:
	return target in range(data.departure.size()) and data.units[target].hp > 0


static func special(data: Dictionary, target: int) -> String:
	return data.run.demo.special.get(data.departure[target].id, "")


static func heal_cap(data: Dictionary, target: int) -> int:
	return int(data.departure[target].stats.max_hp) - int(special(data, target) == "DECOY")


static func heal(data: Dictionary, target: int, amount: int) -> bool:
	if not living(data, target):
		return false
	var row: Dictionary = data.units[target]
	var increased := mini(heal_cap(data, target), int(row.hp) + amount)
	if increased <= int(row.hp):
		return false
	row.hp = increased
	return true


static func calm(data: Dictionary, target: int, amount: int) -> bool:
	if not living(data, target) or data.units[target].stress == 0:
		return false
	var row: Dictionary = data.units[target]
	row.stress = maxi(0, int(row.stress) - amount)
	return true


static func raise_pressure(data: Dictionary, target: int, source: String, amount: int = 5) -> void:
	# 战后恢复不会触发战斗内的美德/崩溃判定，也不会跨过 200 死亡线。
	var row: Dictionary = data.units[target]
	row.stress = mini(199, maxi(0, int(row.stress) + maxi(0, amount)))


static func use(data: Dictionary, slot: int, target: int, cleanse: String) -> String:
	if slot not in range(9) or data.backpack[slot].is_empty() or not living(data, target):
		return "请选择一件可用道具和一名存活队员。"
	var id: String = data.backpack[slot].id
	var row: Dictionary = data.units[target]
	var healing := int(Specials.balance().healing_floor) if data.run.get("demo", {}).has("p3") else 2
	match id:
		"ration":
			if not heal(data, target, maxi(healing, ceili(int(data.departure[target].stats.max_hp) * 0.05))):
				return "目标生命已满。"
		"bandage":
			var treated: bool = row.statuses.erase("bleeding")
			if not heal(data, target, healing) and not treated:
				return "目标没有伤势或生命缺口。"
		"cleanser":
			if cleanse not in CLEANSE or not row.statuses.erase(cleanse):
				return "请选择可净化的状态。"
		"sedative":
			if not calm(data, target, 15):
				return "目标没有压力。"
		_: return "收藏品可以携带或入库。"
	take(data.backpack, slot)
	return ""

extends RefCounted

const Catalog = preload("res://cards/card_catalog.gd")
const SIZE: int = 12
const MAX_COPIES: int = 3


static func validate(values: Variant, allowed: Array) -> String:
	if not values is Array or values.size() != SIZE: return "初始共享牌库必须恰好有 12 张牌。"
	var counts: Dictionary = {}
	for id: Variant in values:
		if not id is String or not Catalog.is_playable(Catalog.get_card(id)) or not allowed.has(id): return "牌库含未研究、测试或无效卡牌：" + str(id)
		counts[id] = counts.get(id, 0) + 1
		if counts[id] > MAX_COPIES: return "同一种卡最多 3 张：" + id
	return ""

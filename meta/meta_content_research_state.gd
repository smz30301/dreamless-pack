extends RefCounted

const Catalog = preload("res://meta/meta_content_catalog.gd")
const VERSION: int = 1


static func defaults(origin: String = "NEW") -> Dictionary:
	return {"version": VERSION, "initialized": false, "origin": origin, "purchases": {"traits": {}, "cards": {}}}


static func validate(data: Variant, unlocked: Dictionary) -> String:
	if not data is Dictionary or data.get("version") != VERSION: return "内容研究存档版本不受支持；禁止覆盖。"
	if not data.get("initialized") is bool or data.get("origin") not in ["NEW", "LEGACY"] or not data.get("purchases") is Dictionary: return "内容研究数据格式无效。"
	for kind: String in ["traits", "cards"]:
		if data.initialized and not Catalog.valid_ids(kind, unlocked.get(kind)): return "内容权限包含无效或重复 ID：" + kind
		if not data.purchases.get(kind) is Dictionary: return "内容研究凭证格式无效。"
		for id: Variant in data.purchases[kind]:
			if not id is String or not Catalog.ids(kind).has(id) or not data.purchases[kind][id] is Dictionary: return "研究凭证内容无效。"
			if not unlocked.get(kind, []).has(id): return "研究凭证与永久权限不一致。"
			for key: String in ["cost", "balance_after", "revision"]:
				var amount: Variant = data.purchases[kind][id].get(key)
				if not amount is int or amount < 0 or amount > 9007199254740991: return "研究凭证数值无效。"
	return ""

extends RefCounted

const Access = preload("res://skills/skill_pool_access.gd")
const VERSION: int = 1


static func defaults(origin: String = "NEW") -> Dictionary:
	return {"version": VERSION, "initialized": false, "origin": origin, "purchases": {}}


static func validate(data: Variant, unlocked: Variant) -> String:
	if not data is Dictionary or data.get("version") != VERSION: return "技能研究存档版本不受支持；原文件已保留，禁止覆盖。"
	if not data.get("initialized") is bool or data.get("origin") not in ["NEW", "LEGACY"] or not data.get("purchases") is Dictionary: return "技能研究数据格式无效。"
	if data.initialized and not Access.valid_ids(unlocked): return "技能解锁集合包含非法或重复 ID。"
	for id: Variant in data.purchases:
		var receipt: Variant = data.purchases[id]
		if not id is String or not unlocked.has(id) or not receipt is Dictionary: return "技能研究凭证无效。"
		for key: String in ["cost", "balance_after", "revision"]:
			var amount: Variant = receipt.get(key)
			if not (amount is int or amount is float) or not is_finite(float(amount)) or amount < 0 or amount > 9007199254740991 or float(amount) != floor(float(amount)): return "技能研究凭证数值无效。"
	return ""

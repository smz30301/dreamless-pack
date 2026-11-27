extends RefCounted

const VERSION: int = 1
const MAX_PRESETS: int = 8


static func defaults() -> Dictionary:
	return {"version": VERSION, "initialized": false, "next_id": 1, "selected_build_id": "", "presets": {}}


static func validate(data: Variant) -> String:
	if not data is Dictionary or data.get("version") != VERSION: return "构筑存档版本不受支持；禁止覆盖。"
	if not data.get("initialized") is bool or not data.get("presets") is Dictionary or not data.get("selected_build_id") is String: return "构筑存档格式无效。"
	if not data.get("next_id") is int or data.next_id < 1 or data.next_id > 9007199254740990: return "构筑编号无效。"
	if data.presets.size() > MAX_PRESETS: return "构筑预设超过数量上限。"
	for id: Variant in data.presets:
		if not id is String or id.is_empty() or not data.presets[id] is Dictionary: return "构筑记录格式无效。"
	return ""

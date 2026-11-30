extends RefCounted

const Field = preload("res://battlefields/battlefield_data.gd")

const CONSUMABLE_LIMITS := {"ration": 5, "cleanser": 2, "bandage": 3, "sedative": 2}
const CONSUMABLE_NAMES := {"ration": "口粮", "cleanser": "净化药", "bandage": "绷带", "sedative": "镇定剂"}
const COLLECTIBLES := {
	"needle_score": {"name": "针谱", "description": "雨针渡口木箱中的普通收藏品。占用一格背包，随背包携带。"},
	"well_imprint": {"name": "井盖纹", "description": "普通收藏品。成功带出后进入图鉴，也可在店内卖出。"},
	"reverse_eye": {"name": "倒印眼", "description": "稀有收藏品。成功带出后永久解锁「读心」招募资格。", "unlock": "MINDREADER"},
}
const COLLECTIBLE_SALE := {"needle_score": 15, "well_imprint": 15}
const CRATE_DROPS := {
	"M01": {"name": "盐灯院", "offset": Vector2i(2, 4), "item": "ration"},
	"M07": {"name": "雨针渡口", "offset": Vector2i(5, 6), "item": "needle_score"},
}
const ORDINARY_VICTORY_ECHOES := 10


static func crate_hex(map_id: String) -> Vector2i:
	var offset: Vector2i = CRATE_DROPS.get(map_id, {}).get("offset", Vector2i(-1, -1))
	return Field.offset_to_axial(offset.x, offset.y)


static func crate_source(map_id: String) -> Dictionary:
	if not CRATE_DROPS.has(map_id):
		return {}
	var drop: Dictionary = CRATE_DROPS[map_id]
	var offset: Vector2i = drop.offset
	return {"id": "crate_%s_%d_%d" % [map_id, offset.x, offset.y], "label": "%s木箱" % drop.name,
		"condition": "击破木箱（%d, %d）" % [offset.x, offset.y], "item": drop.item}


static func item_name(id: String) -> String:
	if COLLECTIBLES.has(id):
		return COLLECTIBLES[id].name
	return CONSUMABLE_NAMES.get(id, id)


static func item_description(id: String, minimum_heal: int = 2) -> String:
	if COLLECTIBLES.has(id):
		return COLLECTIBLES[id].description
	match id:
		"ration": return "恢复最大生命的 5%%，最低 %d 点。" % minimum_heal
		"cleanser": return "移除易伤、虚弱、定身、扰乱中的一个。"
		"bandage": return "移除流血并恢复 %d 点生命。" % minimum_heal
		"sedative": return "压力 −15。"
	return ""


static func stack_limit(id: String) -> int:
	return 1 if COLLECTIBLES.has(id) else int(CONSUMABLE_LIMITS.get(id, 0))


static func available_slot(pack: Array, id: String) -> int:
	var limit := stack_limit(id)
	if limit == 0:
		return -1
	var empty := -1
	for i in pack.size():
		var slot: Dictionary = pack[i]
		if slot.is_empty() and empty < 0:
			empty = i
		elif slot.get("id") == id and int(slot.count) < limit:
			return i
	return empty


static func put_one(pack: Array, id: String, slot: int) -> void:
	var previous: Dictionary = pack[slot]
	var amount := int(previous.get("count", 0)) if previous.get("id") == id else 0
	pack[slot] = {"id": id, "count": amount + 1 if amount < stack_limit(id) else 1}

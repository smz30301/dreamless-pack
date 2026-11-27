extends RefCounted

const Existing = preload("res://run/run_event_catalog.gd")
const BY_CHAPTER := {
	1: ["ABANDONED_FOOD_CART", "UNDERGROUND_WATER", "BENT_TOLL_GATE"],
	2: ["WET_MEDICAL_BOX", "UNKNOWN_PAWPRINTS", "LANTERN_KEEPER"],
	3: ["BROKEN_SUPPLY_PACK", "ECHO_GALLERY", "PACK_ON_THE_LEDGE", "LAST_WATCH"],
	4: ["ECHO_GALLERY", "PACK_ON_THE_LEDGE", "LAST_WATCH", "SEALED_DEPOT", "QUIET_PLATFORM"],
}

const NEW_EVENTS: Array[Dictionary] = [
	{"id": "BENT_TOLL_GATE", "title": "弯轨收费门", "description": "积尘的给养匣夹在铁轨中。可以买下钥匙，也可以拔开楔栓。", "choices": [
		{"id": "BUY_KEY", "title": "买下钥匙", "description": "支付2货币，换取4食物。", "currency_cost": 2, "food": 4},
		{"id": "PULL_PIN", "title": "拔出楔栓", "description": "全队压力+1，取得2货币。", "stress": 1, "stress_chance": 1.0, "currency": 2}]},
	{"id": "LANTERN_KEEPER", "title": "借宿守灯人", "description": "守灯人愿意借出长凳和绷带，换一批过夜用的口粮。", "choices": [
		{"id": "SHARE_RATIONS", "title": "共用一餐", "description": "支付2食物，全队压力降低2点。", "food_cost": 2, "calm": 2},
		{"id": "TREAT_LEG", "title": "用绷带处理腿伤", "description": "选择一名有持续腿伤的队员，支付1食物治疗。", "food_cost": 1, "treat_injury": true},
		{"id": "TAKE_SHIFT", "title": "替守灯人值班", "description": "取得3货币，全队压力+1。", "currency": 3, "stress": 1, "stress_chance": 1.0}]},
	{"id": "ECHO_GALLERY", "title": "回音试炼", "description": "石壁会把吠声传遍长廊。胸牌上的旧符号似乎标示了安静的走法。", "choices": [
		{"id": "READ_SIGNS", "title": "让有特质的伙伴领路", "description": "选择一名有特质的队员，全队压力降低2点并取得1食物。", "requires_trait": true, "calm": 2, "food": 1},
		{"id": "CARRY_SUPPLIES", "title": "快速搬走口粮", "description": "获得3食物，全队压力+2。", "food": 3, "stress": 2, "stress_chance": 1.0},
		{"id": "BRACE", "title": "就地平复", "description": "支付1食物，全队压力降低1点。", "food_cost": 1, "calm": 1}]},
	{"id": "PACK_ON_THE_LEDGE", "title": "崖边战术匣", "description": "吊绳一端连着战术图，另一端拴着补给。先割哪一段会决定能留下什么。", "choices": [
		{"id": "KEEP_PLAN", "title": "保留战术图", "description": "支付2食物，将一张本局允许的卡牌加入共享牌库。", "food_cost": 2, "offer_card": true},
		{"id": "SALVAGE_CRATE", "title": "保住补给匣", "description": "获得2食物和2货币。", "food": 2, "currency": 2},
		{"id": "CLIMB", "title": "攀过去两头兼顾", "description": "60%获得4货币，失败使全队压力+2。", "chance": 0.6, "currency": 4, "failure_stress": 2}]},
	{"id": "LAST_WATCH", "title": "最后一班岗", "description": "守门犬只接受实物或一班夜岗。队伍可以走近路，或在岗亭门口留下一份代价。", "choices": [
		{"id": "PAY_TOLL", "title": "捐出口粮", "description": "支付2食物，全队压力降低3点。", "food_cost": 2, "calm": 3},
		{"id": "STAY_WATCH", "title": "留守一班", "description": "取得4食物，全队压力+2。", "food": 4, "stress": 2, "stress_chance": 1.0}]},
	{"id": "SEALED_DEPOT", "title": "密封补给库", "description": "门后传来滴水声。只剩一个提袋，可装口粮或回收柜台上的钱币。", "choices": [
		{"id": "TAKE_RATIONS", "title": "装入口粮", "description": "取得5食物，全队压力+1。", "food": 5, "stress": 1, "stress_chance": 1.0},
		{"id": "TAKE_COIN", "title": "装入钱币", "description": "取得4货币。", "currency": 4}]},
	{"id": "QUIET_PLATFORM", "title": "安静的站台", "description": "站台末端有块可以坐下休息的空地，边上压着旧药袋。", "choices": [
		{"id": "BREATHE", "title": "在空地休整", "description": "全队压力降低2点。", "calm": 2},
		{"id": "USE_MEDICINE", "title": "分配旧药袋", "description": "指定一名受伤队员，恢复25%最大生命。", "heal_fraction": 0.25}]},
]


static func for_id(id: String) -> Dictionary:
	for row: Dictionary in Existing.EVENTS + NEW_EVENTS:
		if row.id == id: return row.duplicate(true)
	return {}

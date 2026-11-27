extends RefCounted

const EVENTS: Array[Dictionary] = [
	{"id": "ABANDONED_FOOD_CART", "title": "废弃餐车", "description": "翻倒的餐车下还压着几只罐头，潮湿的黑暗中传来细响。", "choices": [
		{"id": "SEARCH", "title": "搜索罐头", "description": "75% 获得3食物；30% 风险使全体活动存活队员压力+1。", "food": 3, "chance": 0.75, "stress": 1, "stress_chance": 0.3},
		{"id": "LEAVE", "title": "谨慎离开", "description": "安全离开，没有额外资源变化。"}]},
	{"id": "WET_MEDICAL_BOX", "title": "潮湿的医药箱", "description": "密封的药品仍然完好，但只够处理一名队员的伤势。", "choices": [
		{"id": "TREAT", "title": "使用药品", "description": "选择一名活动存活队员，恢复25%最大生命，向上取整且不超过上限。", "heal_fraction": 0.25},
		{"id": "LEAVE", "title": "直接离开", "description": "不使用药品，没有额外资源变化。"}]},
	{"id": "UNKNOWN_PAWPRINTS", "title": "陌生的狗爪印", "description": "爪印消失在一条窄缝前，角落中隐约有金属反光。", "choices": [
		{"id": "INVESTIGATE", "title": "调查痕迹", "description": "60% 获得3货币；没有发现货币时，全体活动存活队员压力+2。", "currency": 3, "chance": 0.6, "failure_stress": 2},
		{"id": "LEAVE", "title": "绕路离开", "description": "安全结束事件，没有额外资源变化。"}]},
	{"id": "UNDERGROUND_WATER", "title": "地下水源", "description": "清澈的水从石缝流出，可以补充补给或清理伤口。", "choices": [
		{"id": "REFILL", "title": "补充补给", "description": "获得2食物。", "food": 2},
		{"id": "CLEAN_WOUND", "title": "清理伤口", "description": "选择一名活动存活队员，恢复15%最大生命，向上取整且不超过上限。", "heal_fraction": 0.15}]},
	{"id": "BROKEN_SUPPLY_PACK", "title": "破损补给包", "description": "磨破的行囊中，还能整理出一些可用物资。", "choices": [
		{"id": "SORT_RATIONS", "title": "整理口粮", "description": "获得3食物。", "food": 3},
		{"id": "SALVAGE_PARTS", "title": "寻找零件", "description": "获得2货币。", "currency": 2}]},
]

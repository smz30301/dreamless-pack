extends RefCounted

# setup/payoff 只表示实际提供或利用的状态；范围和流派标签不能冒充效果。
enum Tag {
	GUARD, VULNERABLE, WEAK, ROOTED, MOVE, FORCED_MOVE, LOW_HP, STRESS,
	HEAL, POSITION, AOE, RANGED, MELEE, ARCANE, TEMP_OBJECT, INSPIRED,
	CARD, HAZARD, DISRUPTED, BRACED,
}
const LABELS: Dictionary = {
	Tag.GUARD: "护盾", Tag.VULNERABLE: "易伤", Tag.WEAK: "虚弱",
	Tag.ROOTED: "定身", Tag.MOVE: "主动移动", Tag.FORCED_MOVE: "强制移动",
	Tag.LOW_HP: "敌方低生命", Tag.STRESS: "压力", Tag.HEAL: "治疗",
	Tag.POSITION: "位置", Tag.AOE: "范围", Tag.RANGED: "远程",
	Tag.MELEE: "近战", Tag.ARCANE: "奥术", Tag.TEMP_OBJECT: "临时物体",
	Tag.INSPIRED: "鼓舞", Tag.CARD: "卡牌", Tag.HAZARD: "危险格",
	Tag.DISRUPTED: "扰乱", Tag.BRACED: "稳固",
}
const MEANINGS: Dictionary = {
	Tag.GUARD: "提供己方护盾，或明确利用己方护盾状态。",
	Tag.VULNERABLE: "施加敌方易伤，或利用易伤的通用直接伤害增益及条件效果。",
	Tag.WEAK: "提供或利用虚弱状态。",
	Tag.ROOTED: "提供或利用定身状态；仅限制移动不等于制造主动移动。",
	Tag.MOVE: "MOVE_SELF 等真实主动移动累计的距离；MOVE_TARGET 救援和交换位置不属于此供给。",
	Tag.FORCED_MOVE: "真实 PUSH/PULL 事件，或依赖本轮强制移动记忆的效果。",
	Tag.LOW_HP: "直接伤害可能制造敌方低生命，或技能明确利用敌方低生命阈值。",
	Tag.STRESS: "增加压力，或需要压力才有效的降低压力效果。",
	Tag.HEAL: "恢复生命的效果；没有读取治疗结果的技能不凭此获得利用标签。",
	Tag.POSITION: "改变邻接、射程、集群或站位，或利用范围形状、链式邻接及无邻敌条件。",
	Tag.AOE: "范围形状的描述；不会仅凭同属范围技能产生联动。",
	Tag.RANGED: "远程上下文；不会仅凭同属远程技能产生联动。",
	Tag.MELEE: "近战上下文；不会仅凭同属近战技能产生联动。",
	Tag.ARCANE: "奥术上下文；不会仅凭同属奥术技能产生联动。",
	Tag.TEMP_OBJECT: "创建或明确利用临时战场物体。",
	Tag.INSPIRED: "施加鼓舞，或主动技能的伤害、治疗、降压数字效果接受鼓舞。",
	Tag.CARD: "成功使用卡牌的记忆，或明确读取该记忆的特质/效果。",
	Tag.HAZARD: "制造危险格，或通过强制移动利用既有危险地形。",
	Tag.DISRUPTED: "提供或读取敌人扰乱状态。",
	Tag.BRACED: "提供或读取稳固状态。",
}


static func is_valid(value: int) -> bool:
	return LABELS.has(value)


static func tag_name(value: int) -> String:
	return Tag.keys()[value] if is_valid(value) else "UNKNOWN"


static func display_name(value: int) -> String:
	return LABELS.get(value, "未知标签")


static func describe(value: int) -> String:
	return MEANINGS.get(value, "")


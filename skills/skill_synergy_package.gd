extends RefCounted

# Package 用于内容组织，不限制普通角色装备或改变技能执行。
enum Package { FORTRESS, HUNT, SKIRMISH, DISPLACEMENT, CONTROL, MINDCARE, ARCANE_ENGINE, TEMPO }
const LABELS: Dictionary = {
	Package.FORTRESS: "阵地防护", Package.HUNT: "猎杀",
	Package.SKIRMISH: "机动", Package.DISPLACEMENT: "位移控制",
	Package.CONTROL: "状态控制", Package.MINDCARE: "身心照护",
	Package.ARCANE_ENGINE: "奥术协作", Package.TEMPO: "行动衔接",
}
const DESCRIPTIONS: Dictionary = {
	Package.FORTRESS: "护盾、稳固与防护站位。",
	Package.HUNT: "易伤、直接伤害与低生命目标。",
	Package.SKIRMISH: "主动移动、重新站位与位置条件。",
	Package.DISPLACEMENT: "推拉、强制移动记忆与危险地形。",
	Package.CONTROL: "虚弱、定身与扰乱。",
	Package.MINDCARE: "治疗、压力管理，以及阻断敌方精神类特殊能力。",
	Package.ARCANE_ENGINE: "法术强度效果、奥术技能、鼓舞协作与临时物体。",
	Package.TEMPO: "卡牌、鼓舞与后续主动技能的数字效果。",
}


static func is_valid(value: int) -> bool:
	return LABELS.has(value)


static func package_name(value: int) -> String:
	return Package.keys()[value] if is_valid(value) else "UNKNOWN"


static func display_name(value: int) -> String:
	return LABELS.get(value, "未知包")


static func describe(value: int) -> String:
	return DESCRIPTIONS.get(value, "")


extends RefCounted

const SHAKEN: int = 3
const PANICKED: int = 5
const BREAKDOWN: int = 6


static func state(stress: int) -> String:
	if stress >= BREAKDOWN: return "BREAKDOWN"
	if stress >= PANICKED: return "PANICKED"
	if stress >= SHAKEN: return "SHAKEN"
	return "STABLE"


static func movement(base: int, stress: int) -> int:
	return maxi(1, base - 1) if stress >= SHAKEN else base


static func description(stress: int) -> String:
	match state(stress):
		"SHAKEN": return "动摇：普通移动 -1（最低1格）"
		"PANICKED": return "恐慌：移动-1 · AP恢复-1"
		"BREAKDOWN": return "崩溃：离开当前战斗与本次冒险"
	return "稳定"

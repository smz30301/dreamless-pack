extends "res://combat/status_state.gd"

const CORE_DEFINITIONS := {
	"vulnerable": "易伤", "weak": "虚弱", "guard": "护盾", "braced": "锚定",
	"rooted": "定身", "bleeding": "流血", "enraged": "狂怒", "panicked": "恐慌",
	"inspired": "鼓舞", "disrupted": "扰乱", "virtue": "美德", "affliction": "崩溃",
}
const GROUPS := {
	"进攻": ["vulnerable", "weak", "enraged", "inspired"],
	"防御": ["guard", "braced"],
	"控制": ["rooted", "disrupted"],
	"损耗": ["bleeding", "panicked"],
	"精神": ["virtue", "affliction"],
}

var guard_power := 2
var reject_guard := false
var bleeding_damage := 2


func apply(id: String, source_id: String = "", duration: int = 1, timed_guard: bool = false) -> String:
	if id == "guard":
		if reject_guard:
			return "blocked"
		guard_power = 2
	if id == "bleeding":
		var result := "refreshed" if has(id) else "applied"
		entries[id] = {"expires_after": own_turns_started + 3, "source_id": source_id, "timed": true}
		return result
	if id in ["virtue", "affliction"]:
		var mental := "refreshed" if has(id) else "applied"
		entries[id] = {"expires_after": own_turns_started + 9999, "source_id": source_id, "timed": true}
		return mental
	return super(id, source_id, duration, timed_guard)


func summary() -> String:
	var active := PackedStringArray()
	for group: String in GROUPS:
		var names := PackedStringArray()
		for id: String in GROUPS[group]:
			if has(id):
				names.append(CORE_DEFINITIONS[id])
		if not names.is_empty():
			active.append(group + " " + "/".join(names))
	return "  ·  ".join(active) if not active.is_empty() else "无状态"


func description() -> String:
	var lines := PackedStringArray()
	for id: String in entries:
		var rule := ""
		match id:
			"bleeding": rule = "自身回合开始失去 %d 点生命，绷带可移除。" % bleeding_damage
			"braced": rule = "下一次合法推拉减 1 格，并免除这次落地的尖刺和坠落伤害。"
			"panicked": rule = "持续两个自身回合。少恢复 1 AP，受到的直伤 +1，封锁一个技能。"
			"rooted": rule = "不能移动或被推拉。等待到期或用净化药移除。"
			"virtue": rule = "本场战斗持续。攻击 +2、精神抗性 +30%，触发时全队压力 −5。"
			"affliction": rule = "本场战斗持续。攻击 −2、精神抗性 −25%，触发时全队压力 +5；压力达到 200 立即死亡。"
			_: rule = DEFINITIONS[id][1]
		if entries[id].get("timed", false) and id not in ["virtue", "affliction"]:
			rule += " 剩余 %d 个自身回合结束。" % maxi(1, int(entries[id].expires_after) - own_turns_started)
		lines.append(CORE_DEFINITIONS[id] + "  " + rule)
	return "\n".join(lines) if not lines.is_empty() else "无状态"

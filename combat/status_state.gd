extends RefCounted
## 每个单位独享；到期编号是该单位自己的回合开始次数。

const DEFINITIONS := {
	"enraged": ["狂怒", "造成直接伤害 +1；按自身回合计时，不影响环境伤害。"],
	"vulnerable": ["易伤", "受到直接伤害 +1；下次自身回合结束后消失。"],
	"weak": ["虚弱", "造成直接伤害 -1，最低 0；下次自身回合结束后消失。"],
	"guard": ["护盾", "下一次直接伤害减少 2；即使伤害变为 0 也消耗。"],
	"rooted": ["定身", "不能主动移动或被推、拉、救援移动；下次自身回合结束后消失。"],
	"panicked": ["恐慌", "下一次自身回合少恢复 1 AP；实际影响后，在该回合结束时消失。"],
	"braced": ["稳固", "下一次合法推拉距离 -1；实际减距后消耗，未消耗则下次自身回合结束移除。"],
	"inspired": ["鼓舞", "下一次成功主动技能的伤害、治疗与减压 +1；整次行动只消耗一次，未消耗则下次自身回合结束移除。"],
	"disrupted": ["扰乱", "下次自身回合不能使用特殊能力，仍可移动与普通攻击；自身回合结束移除。"],
}
var entries: Dictionary = {}
var own_turns_started: int = 0


func has(id: String) -> bool:
	return entries.has(id)


func apply(id: String, source_id: String = "", duration: int = 1, timed_guard: bool = false) -> String:
	if not DEFINITIONS.has(id) or (id in ["guard", "panicked", "braced", "inspired", "disrupted"] and has(id)):
		return "blocked"
	var result := "refreshed" if has(id) else "applied"
	entries[id] = {"expires_after": own_turns_started + maxi(1,duration), "source_id": source_id, "timed": id != "guard" or timed_guard}
	if id == "panicked":
		entries[id]["consumed"] = false
	return result


func begin_turn() -> void:
	own_turns_started += 1


func consume_panicked() -> bool:
	if not has("panicked") or entries["panicked"].get("consumed", false):
		return false
	entries["panicked"]["consumed"] = true
	return true


func end_turn() -> Array[String]:
	var expired: Array[String] = []
	for id: String in entries.keys():
		if id == "panicked":
			if entries[id].get("consumed", false):
				expired.append(id)
				entries.erase(id)
			continue
		if entries[id].get("timed",id != "guard") and own_turns_started >= int(entries[id].expires_after):
			expired.append(id)
			entries.erase(id)
	return expired


func remove(id: String) -> bool:
	return entries.erase(id)


func summary() -> String:
	var names := PackedStringArray()
	for id: String in entries:
		names.append(DEFINITIONS[id][0])
	return "、".join(names) if not names.is_empty() else "无"


func description() -> String:
	var lines := PackedStringArray()
	for id: String in entries:
		var rule: String = DEFINITIONS[id][1]
		if id == "panicked":
			rule = "本次自身回合已少恢复 1 AP；回合结束时消失。" if entries[id].get("consumed", false) else rule
			lines.append("%s：%s" % [DEFINITIONS[id][0], rule])
			continue
		if id in ["weak", "vulnerable", "rooted"]: rule = rule.get_slice("；",0) + "。"
		if entries[id].get("timed",id != "guard"):
			rule += " 剩余 %d 次自身回合结束。" % maxi(1,int(entries[id].expires_after)-own_turns_started)
		lines.append("%s：%s" % [DEFINITIONS[id][0], rule])
	return "\n".join(lines) if not lines.is_empty() else "无状态"

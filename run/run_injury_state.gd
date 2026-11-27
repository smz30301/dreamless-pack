extends RefCounted

const MAX_SEVERITY: int = 2
const LOW_HP_PERCENT: int = 25
const SEVERE_HP_PERCENT: int = 10
const MIN_MOVE: int = 1
const SHOP_TREATMENT: Dictionary = {"id": "INJURY_CARE", "title": "腿伤治疗", "price": 3, "stock": 1, "treat_injury": true}


static func active(member: RefCounted) -> Dictionary:
	for injury: Dictionary in member.injuries:
		if injury.recovery_progress < injury.severity: return injury.duplicate(true)
	return {}


static func effects(severity: int, recovery: int) -> Dictionary:
	return {"move_penalty": clampi(severity - recovery, 0, MAX_SEVERITY)}


static func effective_move(base: int, injuries: Array) -> int:
	var penalty: int = 0
	for injury: Dictionary in injuries:
		penalty = maxi(penalty, int(injury.active_effects.move_penalty))
	return maxi(MIN_MOVE, base - penalty) if penalty > 0 else base


static func settle(member: RefCounted, battle_id: String, chapter: int) -> Dictionary:
	if battle_id.is_empty() or member.injury_battle_ids.has(battle_id): return {}
	member.injury_battle_ids.append(battle_id)
	if not member.is_alive or not member.is_active or member.current_hp * 100 > int(member.stats_snapshot.max_hp) * LOW_HP_PERCENT: return {}
	var severity: int = 2 if member.current_hp * 100 <= int(member.stats_snapshot.max_hp) * SEVERE_HP_PERCENT else 1
	var previous := active(member)
	if not previous.is_empty() and previous.severity >= severity: return {}
	var injury: Dictionary
	if previous.is_empty():
		injury = {"injury_id": battle_id + ":" + member.run_member_id + ":LEG", "injury_type": "LEG",
			"severity": severity, "source_battle_id": battle_id, "acquired_chapter": chapter,
			"recovery_progress": 0, "active_effects": effects(severity, 0)}
		member.injuries.append(injury)
	else:
		for row: Dictionary in member.injuries:
			if row.injury_id == previous.injury_id:
				row.severity = severity
				row.active_effects = effects(severity, 0)
				injury = row
	var change := {"type": "ACQUIRED" if previous.is_empty() else "WORSENED", "battle_id": battle_id,
		"run_member_id": member.run_member_id, "before": previous, "after": injury.duplicate(true)}
	member.injury_history.append(change.duplicate(true))
	return change


static func treat(member: RefCounted, receipt: String) -> Dictionary:
	if member == null or not member.is_alive or not member.is_active or receipt.is_empty(): return {}
	for row: Dictionary in member.injury_history:
		if row.get("receipt_id", "") == receipt: return {}
	for injury: Dictionary in member.injuries:
		if injury.recovery_progress >= injury.severity: continue
		var before: Dictionary = injury.duplicate(true)
		injury.recovery_progress = injury.severity
		injury.active_effects = effects(injury.severity, injury.recovery_progress)
		var change := {"type": "TREATED", "receipt_id": receipt, "run_member_id": member.run_member_id,
			"before": before, "after": injury.duplicate(true)}
		member.injury_history.append(change.duplicate(true))
		return change
	return {}


static func description(member: RefCounted) -> String:
	var injury := active(member)
	if injury.is_empty(): return "无持续伤势"
	return "%s腿伤 · 移动 -%d（最低1格）" % ["重度" if injury.severity == 2 else "轻度", injury.active_effects.move_penalty]


static func validate(rows: Variant) -> String:
	if not rows is Array or rows.size() > 256: return "伤势列表无效。"
	var ids: Dictionary = {}
	var active_count: int = 0
	for injury: Variant in rows:
		var error := preload("res://run/run_save_fields.gd").shape(injury, {"injury_id": TYPE_STRING, "injury_type": TYPE_STRING,
			"severity": TYPE_INT, "source_battle_id": TYPE_STRING, "acquired_chapter": TYPE_INT, "recovery_progress": TYPE_INT, "active_effects": TYPE_DICTIONARY}, "injury")
		if not error.is_empty(): return error
		if injury.injury_id.is_empty() or ids.has(injury.injury_id) or injury.injury_type != "LEG" or injury.source_battle_id.is_empty(): return "伤势身份或来源无效。"
		if injury.severity < 1 or injury.severity > MAX_SEVERITY or injury.recovery_progress not in [0, injury.severity] or injury.acquired_chapter < 1 or injury.acquired_chapter > 4: return "伤势等级或恢复进度无效。"
		if injury.active_effects != effects(injury.severity, injury.recovery_progress): return "伤势效果与等级不一致。"
		active_count += 1 if injury.recovery_progress < injury.severity else 0
		ids[injury.injury_id] = true
	return "" if active_count <= 1 else "活动腿伤不能重复叠加。"

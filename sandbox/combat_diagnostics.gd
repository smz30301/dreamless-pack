extends RefCounted
## 只接收数值/字符串事件，不持有单位或牌实例。无网络、无自动平衡。

const CARD_NAMES := {"leash_test": "牵引", "strike": "打击", "dash": "冲刺", "tactical_step": "战术步", "shove": "推击", "first_aid": "急救", "heavy_bite": "重咬", "stand_firm": "站稳", "quick_shot": "速射", "distracting_bark": "干扰吠叫"}
const Effect = preload("res://combat/combat_effect_data.gd")
const StatusState = preload("res://combat/status_state.gd")
const SkillCatalog = preload("res://skills/skill_catalog.gd")
const TraitCatalog = preload("res://traits/trait_catalog.gd")
const SKILL_NAMES := {"bodyguard": "护卫", "battering_ram": "猛撞", "mark_prey": "标记猎物", "rescue_step": "救援步", "ground_slam_test": "地面猛击", "line_attack_test": "直线试攻"}
var skills_by_type := {"bodyguard": 0, "battering_ram": 0, "mark_prey": 0, "rescue_step": 0}
var enemy_abilities: Dictionary = {}
var trait_triggers: Dictionary = {}
var special_metrics: Dictionary = {}
var synergy_metrics := {"synergy_setup_events": 0, "synergy_payoff_events": 0, "forced_move_payoff_count": 0, "guard_conversion_count": 0, "move_payoff_count": 0, "inspired_consumed_count": 0, "disrupted_enemy_turns": 0, "temporary_barrier_created": 0, "temporary_barrier_expired": 0, "offer_complement_count": 0, "offer_bridge_count": 0, "offer_wildcard_count": 0}
var stress_removed: int = 0
var mental_metrics := {"stress_dealt": 0, "stress_received": 0, "panic_trigger_count": 0, "panic_ap_lost": 0, "mental_attacks_used": 0, "mental_intent_changes": 0}
var ecology_metrics := {"hook_used": 0, "hook_hazard": 0, "hook_other_intent_changes": 0, "shackles_used": 0, "plague_spit_used": 0, "plague_multi_hit_count": 0, "aim_used": 0, "snipe_hit": 0, "snipe_blocked": 0, "snipe_out_of_range": 0, "snipe_target_lost": 0, "rooted_target_aimed": 0}
var new_enemy_intent_changes: Dictionary = {}
var status_applied := {"panicked": 0, "enraged": 0, "vulnerable": 0, "weak": 0, "guard": 0, "rooted": 0, "braced": 0, "inspired": 0, "disrupted": 0}
var status_refreshed := {"panicked": 0, "enraged": 0, "vulnerable": 0, "weak": 0, "guard": 0, "rooted": 0, "braced": 0, "inspired": 0, "disrupted": 0}
var status_triggers := {"panicked": 0, "enraged": 0, "vulnerable": 0, "weak": 0, "guard": 0, "rooted": 0, "braced": 0, "inspired": 0, "disrupted": 0}
var forced_movements := {"push": 0, "pull": 0, "rescue": 0}
var combos := {"heavy_bite_vulnerable": 0, "quick_shot_free": 0}
var relative_order := {"a_before_b": 0, "b_before_a": 0}
var rescue_intent_changes: int = 0
var cover_reductions: int = 0
var aoe_hits: int = 0
var damage_skills: int = 0
var deployment: Dictionary = {}
var battlefield_id: String = ""
var battlefield_switch_count: int = 0
var terrain_metrics := {"hazard_triggers": 0, "environment_damage_dealt": 0, "environment_damage_taken": 0, "push_landing_hazard": 0, "pull_landing_hazard": 0, "hazard_deaths": 0, "crates_destroyed": 0, "terrain_intent_changes": 0}
var result: String = "进行中"
var debug_clear_used: bool = false
var debug_enemies_cleared: int = 0
var rounds: int = 0
var player_turns: int = 0
var enemy_turns: int = 0
var normal_moves: int = 0
var normal_attacks: int = 0
var cards_played: int = 0
var ap_spent := {"movement": 0, "basic_attack": 0, "cards": 0, "skills": 0}
var damage_basic: int = 0
var damage_cards: int = 0
var healing_cards: int = 0
var intent_changes: int = 0
var target_changes: int = 0
var cards_by_type := {"leash_test": 0, "strike": 0, "dash": 0, "tactical_step": 0, "shove": 0, "first_aid": 0, "heavy_bite": 0, "stand_firm": 0, "quick_shot": 0, "distracting_bark": 0}
var units: Dictionary = {}
var turn_order_history: Array[Dictionary] = []
var round_end_hands: Array[Dictionary] = []
var turn_history: Array[Dictionary] = []
var events: Array[Dictionary] = []
var battle_end_hand: Array = []
var _open_turns: Dictionary = {}


func record(event: Dictionary) -> void:
	if result != "进行中":
		return
	battlefield_id = event.get("battlefield", battlefield_id)
	var kind: String = event.kind
	if kind == "SYNERGY" and synergy_metrics.has(event.get("metric", "")):
		synergy_metrics[event.metric] += 1
	if kind == "DEPLOYMENT":
		for key in ["battlefield_layout_mode", "formation_id", "enemy_spawn_zone_count", "enemy_spawn_role_count", "spawn_fallback_count", "hazard_spawn_avoided", "neutral_zone_enemy_spawns", "duplicate_spawn_attempts"]:
			deployment[key] = event.get(key)
		return
	# 重建同内容对象不算变化；第一次建立预览也不是变化。
	if kind == "INTENT" and (event.old.is_empty() or event.old == event.new):
		return
	if kind == "INTENT" and event.get("terrain_change", false):
		terrain_metrics.terrain_intent_changes += 1
	if event.get("rooted_target_aimed", false): ecology_metrics.rooted_target_aimed += 1
	events.append(event.duplicate(true))
	var id := ""
	if event.has("unit"):
		id = event.unit.id
		if not units.has(id):
			units[id] = {"name": event.unit.name, "team": event.unit.team, "cards": 0, "skills": {}, "unused_ap": 0, "damage_taken": 0, "intent_changes": 0, "target_changes": 0}
	var special_id: String = event.get("unit", {}).get("special_id", "")
	if not special_id.is_empty():
		if not special_metrics.has(special_id):
			special_metrics[special_id] = {"special_character_turns": 0, "special_rule_trigger_count": 0, "forced_move_immunity_count": 0, "predatory_risk_count": 0, "predatory_armed_count": 0, "predatory_strike_count": 0, "predatory_friendly_damage": 0, "predatory_friendly_kill": 0, "frenzy_cancelled_by_stress_recovery": 0}
		if kind == "SPECIAL_TURN": special_metrics[special_id].special_character_turns += 1
		if kind == "SPECIAL_RULE" and special_metrics[special_id].has(event.get("metric", "")):
			special_metrics[special_id][event.metric] += int(event.get("amount", 1))
	match kind:
		"DEBUG_CLEAR":
			debug_clear_used = true
			debug_enemies_cleared += int(event.get("enemies_cleared", 0))
		"TRAIT":
			var trait_id: String = event.get("trait", "")
			trait_triggers[trait_id] = int(trait_triggers.get(trait_id, 0)) + 1
		"HAZARD":
			terrain_metrics.hazard_triggers += 1
			terrain_metrics["environment_damage_taken" if event.unit.team == "player" else "environment_damage_dealt"] += event.damage
			if event.movement_type == Effect.Type.PUSH: terrain_metrics.push_landing_hazard += 1
			if event.movement_type == Effect.Type.PULL: terrain_metrics.pull_landing_hazard += 1
			if event.lethal: terrain_metrics.hazard_deaths += 1
		"CRATE_DESTROYED":
			terrain_metrics.crates_destroyed += 1
		"ROUND_START":
			rounds = event.round
			var ids: Array = event.order.map(func(unit): return unit.id)
			if ids.has("DogA") and ids.has("DogB"):
				relative_order["a_before_b" if ids.find("DogA") < ids.find("DogB") else "b_before_a"] += 1
			for unit in event.order:
				if not units.has(unit.id):
					units[unit.id] = {"name": unit.name, "team": unit.team, "cards": 0, "skills": {}, "unused_ap": 0, "damage_taken": 0, "intent_changes": 0, "target_changes": 0}
			turn_order_history.append({"round": event.round, "order": event.order.duplicate(true)})
		"ROUND_END":
			round_end_hands.append({"round": event.round, "completed": event.completed, "count": event.hand.size(), "hand": event.hand.duplicate()})
		"TURN_START":
			if event.unit.team == "player":
				player_turns += 1
			else:
				enemy_turns += 1
			_open_turns[event.turn] = {"round": event.round, "unit": event.unit.duplicate(), "started_ap": event.ap, "spent": 0}
		"TURN_END":
			if not _open_turns.has(event.turn):
				return
			var turn: Dictionary = _open_turns[event.turn]
			turn["unused_ap"] = event.ap
			turn["reason"] = event.reason
			turn_history.append(turn)
			_open_turns.erase(event.turn)
			if event.unit.team == "player":
				units[id].unused_ap += event.ap
		"MOVE":
			normal_moves += 1
			ap_spent.movement += event.ap
		"BASIC_ATTACK":
			normal_attacks += 1
			ap_spent.basic_attack += event.ap
			damage_basic += event.damage
		"CARD":
			cards_played += 1
			cards_by_type[event.card] = cards_by_type.get(event.card, 0) + 1
			units[id].cards += 1
			ap_spent.cards += event.ap
			damage_cards += event.damage
			healing_cards += event.healing
			if event.get("free_cost", false):
				combos.quick_shot_free += 1
		"SKILL":
			skills_by_type[event.skill] = skills_by_type.get(event.skill,0) + 1
			units[id].skills[event.skill] = units[id].skills.get(event.skill, 0) + 1
			ap_spent.skills += event.ap
			damage_skills += event.damage
			aoe_hits += int(event.get("target_count",0))
		"ENEMY_ABILITY":
			enemy_abilities[event.ability_name] = enemy_abilities.get(event.ability_name,0)+1
		"RESCUE_INTENT":
			rescue_intent_changes += event.changes
		"ROOTED_BLOCK":
			status_triggers.rooted += 1
		"PANIC_AP_LOST":
			mental_metrics.panic_ap_lost += event.amount
			status_triggers.panicked += 1
		"ENEMY_ABILITY_ATTEMPT":
			var success: bool = event.outcome in ["hit", "aimed"]
			match event.ability:
				"whisper", "nightmare": mental_metrics.mental_attacks_used += 1 if success else 0
				"hook":
					ecology_metrics.hook_used += 1 if success else 0
					ecology_metrics.hook_hazard += 1 if success and bool(event.get("hazard", false)) else 0
				"shackles": ecology_metrics.shackles_used += 1 if success else 0
				"plague_spit":
					ecology_metrics.plague_spit_used += 1 if success else 0
					ecology_metrics.plague_multi_hit_count += 1 if success and event.get("target_count", 0) >= 2 else 0
				"aim": ecology_metrics.aim_used += 1 if success else 0
				"snipe":
					var key: String = "snipe_" + event.outcome
					if ecology_metrics.has(key): ecology_metrics[key] += 1
		"EFFECT":
			if event.effect == Effect.Type.REMOVE_STRESS:
				stress_removed += int(event.get("actual", 0))
			elif event.effect == Effect.Type.ADD_STRESS:
				mental_metrics.stress_dealt += int(event.get("stress_applied", 0))
				mental_metrics.stress_received += int(event.get("stress_applied", 0))
				if event.get("panic_triggered", false):
					mental_metrics.panic_trigger_count += 1
					status_applied.panicked += 1
			elif event.effect == Effect.Type.DAMAGE:
				status_triggers.enraged += 1 if event.get("enraged",0)>0 else 0
				cover_reductions += int(event.get("cover",0))
				status_triggers.vulnerable += 1 if event.vulnerable > 0 else 0
				status_triggers.weak += 1 if event.weak > 0 else 0
				status_triggers.guard += 1 if event.guard_consumed else 0
				if event.source_type == "CARD" and event.conditional_bonus > 0:
					combos.heavy_bite_vulnerable += 1
			elif event.effect == Effect.Type.APPLY_STATUS and event.get("reason", "") != "starting_stress_below_threshold":
				if event.change == "applied": status_applied[event.status] = int(status_applied.get(event.status, 0)) + 1
				elif event.change == "refreshed": status_refreshed[event.status] = int(status_refreshed.get(event.status, 0)) + 1
			elif event.effect in [Effect.Type.PUSH, Effect.Type.PULL, Effect.Type.MOVE_TARGET]:
				if event.success and not event.get("reduced_distance", false):
					forced_movements[{Effect.Type.PUSH: "push", Effect.Type.PULL: "pull", Effect.Type.MOVE_TARGET: "rescue"}[event.effect]] += 1
				elif event.get("reason", "") == "rooted":
					status_triggers.rooted += 1
			elif event.get("reason", "") == "rooted":
				status_triggers.rooted += 1
		"DAMAGE_TAKEN":
			units[id].damage_taken += event.amount
		"INTENT":
			var type_id: String = event.unit.get("enemy_type", "")
			if type_id in ["dread_whisperer", "chain_warden", "plague_spitter", "marksman"]:
				new_enemy_intent_changes[type_id] = int(new_enemy_intent_changes.get(type_id, 0)) + 1
			if type_id == "dread_whisperer": mental_metrics.mental_intent_changes += 1
			if event.get("cause", "") == "hook" and type_id != "chain_warden": ecology_metrics.hook_other_intent_changes += 1
			intent_changes += 1
			units[id].intent_changes += 1
			if event.old.target != event.new.target:
				target_changes += 1
				units[id].target_changes += 1
		"BATTLE_END":
			result = event.result
			battle_end_hand = event.hand.duplicate()
	if kind in ["MOVE", "BASIC_ATTACK", "CARD", "SKILL"] and _open_turns.has(event.turn):
		_open_turns[event.turn].spent += event.ap


func export_data() -> Dictionary:
	return {"debug_clear_used": debug_clear_used, "debug_enemies_cleared": debug_enemies_cleared, "synergy_metrics": synergy_metrics.duplicate(), "special_metrics": special_metrics.duplicate(true), "trait_triggers": trait_triggers.duplicate(), "stress_removed": stress_removed, "deployment": deployment.duplicate(true), "mental_metrics": mental_metrics.duplicate(), "ecology_metrics": ecology_metrics.duplicate(), "new_enemy_intent_changes": new_enemy_intent_changes.duplicate(), "enemy_abilities": enemy_abilities.duplicate(), "cover_reductions": cover_reductions, "aoe_hits": aoe_hits, "battlefield_id": battlefield_id, "battlefield_switch_count": battlefield_switch_count, "terrain_metrics": terrain_metrics.duplicate(), "skills_by_type": skills_by_type.duplicate(), "status_applied": status_applied.duplicate(), "status_refreshed": status_refreshed.duplicate(), "status_triggers": status_triggers.duplicate(), "forced_movements": forced_movements.duplicate(), "combos": combos.duplicate(), "relative_order": relative_order.duplicate(), "rescue_intent_changes": rescue_intent_changes, "damage_skills": damage_skills, "result": result, "rounds": rounds, "player_turns": player_turns, "enemy_turns": enemy_turns, "normal_moves": normal_moves, "normal_attacks": normal_attacks, "cards_played": cards_played, "ap_spent": ap_spent.duplicate(), "damage_basic": damage_basic, "damage_cards": damage_cards, "healing_cards": healing_cards, "intent_changes": intent_changes, "target_changes": target_changes, "cards_by_type": cards_by_type.duplicate(), "units": units.duplicate(true), "turn_order_history": turn_order_history.duplicate(true), "round_end_hands": round_end_hands.duplicate(true), "turn_history": turn_history.duplicate(true), "battle_end_hand": battle_end_hand.duplicate(), "events": events.duplicate(true)}


func summary_text() -> String:
	var lines := PackedStringArray([
		"战斗统计 · " + result,
		"调试清场：%s · 清除敌人 %d" % ["是" if debug_clear_used else "否", debug_enemies_cleared],
		"轮次：%d   小狗回合：%d   敌人回合：%d" % [rounds, player_turns, enemy_turns],
		"行动：普通移动 %d / 普通攻击 %d / 出牌 %d" % [normal_moves, normal_attacks, cards_played],
		"行动点支出：移动 %d / 普攻 %d / 卡牌 %d / 技能 %d / 合计 %d" % [ap_spent.movement, ap_spent.basic_attack, ap_spent.cards, ap_spent.skills, ap_spent.movement + ap_spent.basic_attack + ap_spent.cards + ap_spent.skills],
		"实际效果：普攻伤害 %d / 卡牌伤害 %d / 卡牌治疗 %d" % [damage_basic, damage_cards, healing_cards],
		"意图变化：%d   其中目标变化：%d" % [intent_changes, target_changes]])
	lines.append("精神：施加压力 %d / 承受压力 %d / 恐慌 %d / 少恢复行动点 %d" % [mental_metrics.stress_dealt, mental_metrics.stress_received, mental_metrics.panic_trigger_count, mental_metrics.panic_ap_lost])
	lines.append("精神行动 %d / 精神意图变化 %d" % [mental_metrics.mental_attacks_used, mental_metrics.mental_intent_changes])
	lines.append("铁钩 %d / 落点尖刺 %d / 引起其他意图变化 %d / 锁链束缚 %d" % [ecology_metrics.hook_used, ecology_metrics.hook_hazard, ecology_metrics.hook_other_intent_changes, ecology_metrics.shackles_used])
	lines.append("腐疫喷吐 %d / 多目标命中 %d / 瞄准 %d" % [ecology_metrics.plague_spit_used, ecology_metrics.plague_multi_hit_count, ecology_metrics.aim_used])
	lines.append("定身目标与瞄准重叠事件：%d" % ecology_metrics.rooted_target_aimed)
	lines.append("狙击：命中 %d / 视线阻挡 %d / 超出范围 %d / 目标丢失 %d" % [ecology_metrics.snipe_hit, ecology_metrics.snipe_blocked, ecology_metrics.snipe_out_of_range, ecology_metrics.snipe_target_lost])
	lines.append("战场：%s · 累计切换：%d" % [battlefield_id, battlefield_switch_count])
	lines.append("尖刺触发 %d · 环境伤害敌方 %d / 我方 %d · 环境死亡 %d" % [terrain_metrics.hazard_triggers, terrain_metrics.environment_damage_dealt, terrain_metrics.environment_damage_taken, terrain_metrics.hazard_deaths])
	lines.append("推入尖刺 %d / 拉入尖刺 %d · 木箱摧毁 %d · 地形相关意图变化 %d" % [terrain_metrics.push_landing_hazard, terrain_metrics.pull_landing_hazard, terrain_metrics.crates_destroyed, terrain_metrics.terrain_intent_changes])
	lines.append("技能实际伤害：%d" % damage_skills)
	lines.append("实际减压：%d" % stress_removed)
	for trait_id: String in trait_triggers:
		var definition: Resource = TraitCatalog.get_trait(trait_id)
		lines.append("特质 %s：%d 次" % [definition.display_name if definition != null else trait_id, trait_triggers[trait_id]])
	lines.append("掩体减伤：%d · 范围技能命中：%d" % [cover_reductions, aoe_hits])
	for ability_name in enemy_abilities:
		lines.append("敌人技能 %s：%d 次" % [ability_name,enemy_abilities[ability_name]])
	for id in skills_by_type:
		lines.append("技能 %s：%d 次" % [_skill_name(id), skills_by_type[id]])
	for id in status_applied:
		lines.append("%s：施加 %d / 刷新 %d / 触发或阻挡 %d" % [StatusState.DEFINITIONS[id][0], status_applied[id], status_refreshed[id], status_triggers[id]])
	lines.append("强制位移：推 %d / 拉 %d / 救援 %d" % [forced_movements.push, forced_movements.pull, forced_movements.rescue])
	lines.append("联动：准备 %d / 收益 %d · 强制位移收益 %d / 防护转化 %d / 主动移动收益 %d" % [synergy_metrics.synergy_setup_events, synergy_metrics.synergy_payoff_events, synergy_metrics.forced_move_payoff_count, synergy_metrics.guard_conversion_count, synergy_metrics.move_payoff_count])
	lines.append("鼓舞消耗 %d / 扰乱敌方回合 %d · 临时壁垒创建 %d / 到期清除 %d" % [synergy_metrics.inspired_consumed_count, synergy_metrics.disrupted_enemy_turns, synergy_metrics.temporary_barrier_created, synergy_metrics.temporary_barrier_expired])
	lines.append("候选模拟：互补 %d / 桥接 %d / 探索 %d" % [synergy_metrics.offer_complement_count, synergy_metrics.offer_bridge_count, synergy_metrics.offer_wildcard_count])
	lines.append("配合：重咬易伤加成 %d / 速射零费 %d / 救援导致意图变化 %d" % [combos.heavy_bite_vulnerable, combos.quick_shot_free, rescue_intent_changes])
	lines.append("双角色同时在队列：A 先 %d 轮 / B 先 %d 轮" % [relative_order.a_before_b, relative_order.b_before_a])
	for id in cards_by_type:
		lines.append("%s：%d 次" % [CARD_NAMES.get(id, id), cards_by_type[id]])
	for id in units:
		var data: Dictionary = units[id]
		if data.team == "player":
			lines.append("%s：出牌 %d / 未用行动点 %d / 承受伤害 %d" % [data.name, data.cards, data.unused_ap, data.damage_taken])
			for skill_id in data.skills:
				lines.append("  %s：%d 次" % [_skill_name(skill_id), data.skills[skill_id]])
	if result != "进行中":
		lines.append("结束时未用手牌：%d 张（%s）" % [battle_end_hand.size(), _card_names(battle_end_hand)])
	lines.append("\n轮末手牌（终局未完成轮单独标记）")
	for row in round_end_hands:
		lines.append("第 %d 轮%s：%d 张" % [row.round, "" if row.completed else "（终局截断）", row.count])
	lines.append("\n每轮行动顺序")
	for row in turn_order_history:
		var names := PackedStringArray()
		for unit in row.order:
			names.append(unit.name)
		lines.append("第 %d 轮：%s" % [row.round, " → ".join(names)])
	lines.append("\n单位回合结算")
	for row in turn_history:
		if row.unit.team == "player":
			lines.append("第 %d 轮 %s：初始 %d / 花费 %d / 剩余 %d（%s）" % [row.round, row.unit.name, row.started_ap, row.spent, row.unused_ap, {"manual": "主动结束", "death": "阵亡", "battle_end": "战斗结束"}.get(row.reason, "行动结束")])
	for special_id: String in special_metrics:
		lines.append("\n特殊角色 %s：%s" % [special_id, special_metrics[special_id]])
	return "\n".join(lines)


func event_log_text() -> String:
	var lines := PackedStringArray()
	for event in events:
		var name: String = event.unit.name if event.has("unit") else ""
		var prefix := "第 %d 轮 %s " % [event.round, name]
		match event.kind:
			"SPECIAL_RULE":
				lines.append(prefix + "特殊规则 %s：%s +%d" % [event.get("rule", ""), event.get("metric", ""), int(event.get("amount", 1))])
			"PREDATORY_STRIKE":
				lines.append(prefix + event.get("message", "捕食本性结算"))
			"TRAIT": lines.append(prefix + "特质「%s」触发，累计 %d 次" % [event.trait_name, event.trigger_count])
			"MOVE": lines.append(prefix + "移动 %s → %s，行动点 -%d" % [event.from, event.to, event.ap])
			"BASIC_ATTACK": lines.append(prefix + "普通攻击 %s，实际伤害 %d，行动点 -%d" % [units.get(event.target, {}).get("name", event.target), event.damage, event.ap])
			"CARD":
				lines.append(prefix + "使用「%s」，目标 %s，行动点 -%d，伤害 %d，治疗 %d" % [event.card_name, event.target_hex, event.ap, event.damage, event.healing])
				if not event.movement.is_empty():
					lines.append("  %s：%s → %s" % [units[event.movement.unit].name, event.movement.from, event.movement.to])
			"SKILL": lines.append(prefix + "使用技能「%s」，行动点 -%d，实际伤害 %d" % [event.skill_name, event.ap, event.damage])
			"EFFECT":
				if event.get("reason", "") == "starting_stress_below_threshold":
					lines.append(prefix + "行动前压力未达条件，跳过附加效果。")
				elif event.get("reason", "") == "target_has_no_stress":
					lines.append(prefix + "目标没有压力资源，压力效果无效。")
				elif event.effect == Effect.Type.REMOVE_STRESS:
					lines.append(prefix + "压力 %d - %d → %d" % [event.stress_before, event.actual, event.stress_after])
				elif event.effect == Effect.Type.ADD_STRESS:
					lines.append(prefix + "压力 %d + %d → %d%s" % [event.stress_before, event.stress_amount, event.stress_after, " · 触发恐慌" if event.panic_triggered else ""])
				elif event.effect == Effect.Type.APPLY_STATUS:
					lines.append(prefix + "%s %s：%s" % [units.get(event.target, {}).get("name", event.target), StatusState.DEFINITIONS[event.status][0], {"applied": "施加", "refreshed": "刷新", "blocked": "未重复施加"}[event.change]])
				elif event.has("movement"):
					lines.append(prefix + "位移 %s → %s" % [event.movement.from, event.movement.to])
				elif event.effect == Effect.Type.DAMAGE:
					lines.append(prefix + "基础伤害 %d → 状态结算 %d → 实际扣血 %d" % [event.base, event.final, event.actual])
			"PANIC_AP_LOST": lines.append(prefix + "恐慌：本次少恢复%d行动点" % event.amount)
			"ENEMY_ABILITY_ATTEMPT": lines.append(prefix + "%s：%s" % [event.ability_name, {"hit":"命中", "aimed":"瞄准完成", "blocked":"视线阻挡", "out_of_range":"超出范围", "target_lost":"目标丢失", "invalid":"行动非法"}.get(event.outcome,event.outcome)])
			"STATUS_EXPIRED": lines.append(prefix + StatusState.DEFINITIONS[event.status][0] + " 到期")
			"ROOTED_BLOCK": lines.append(prefix + "定身阻止移动")
			"INTENT": lines.append(prefix + "意图：%s → %s" % [_intent_text(event.old), _intent_text(event.new)])
			"TURN_START": lines.append(prefix + "开始回合")
			"TURN_END": lines.append(prefix + "结束回合，剩余行动点 %d" % event.ap)
			"DEATH": lines.append(prefix + "阵亡" + ("（调试清场）" if event.get("reason", "") == "DEBUG_CLEAR" else ""))
			"DEBUG_CLEAR": lines.append(prefix + "调试清场 %d 个敌人（非伤害）" % int(event.get("enemies_cleared", 0)))
			"ENEMY_ACTION": lines.append(prefix + event.message)
	return "\n".join(lines)


func _card_names(ids: Array) -> String:
	var names := PackedStringArray()
	for id in ids:
		names.append(CARD_NAMES.get(id, id))
	return "、".join(names)


func _skill_name(id: String) -> String:
	var definition: Resource = SkillCatalog.get_skill(id)
	return definition.display_name if definition != null else SKILL_NAMES.get(id, id)


func _intent_text(data: Dictionary) -> String:
	var target_name: String = units.get(data.target, {}).get("name", data.target)
	if not data.get("ability_name", "").is_empty():
		return "%s → %s%s" % [data.ability_name,target_name," → %s" % data.hex if data.type==5 else ""]
	return "移动至 %s，目标 %s" % [data.hex, target_name] if data.type == 0 else "攻击 %s，%d 伤害" % [target_name, data.damage]

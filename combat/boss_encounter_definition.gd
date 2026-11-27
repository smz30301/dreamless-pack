extends RefCounted

const Balance = preload("res://data/balance/balance_data_service.gd")

const Room = preload("res://run/run_route_node_data.gd")
static var ABILITIES: Dictionary = Balance.apply_catalog("enemies", {
	"guard_ally": preload("res://enemy/abilities/guard_ally.tres"),
	"shield_bash": preload("res://enemy/abilities/shield_bash.tres"),
	"rage_chant": preload("res://enemy/abilities/rage_chant.tres"),
	"hook": preload("res://enemy/abilities/hook.tres"),
	"shackles": preload("res://enemy/abilities/shackles.tres"),
	"basic_strike": preload("res://enemy/abilities/basic_strike.tres"),
	"nightmare": preload("res://enemy/abilities/nightmare.tres"),
	"whisper": preload("res://enemy/abilities/whisper.tres"),
	"plague_spit": preload("res://enemy/abilities/plague_spit.tres"),
	"root_curse": preload("res://enemy/abilities/root_curse.tres"),
	"spitter_attack": preload("res://enemy/abilities/spitter_attack.tres"),
})


static func for_room(chapter: int, room_type: int, seed_value: int, node_id: String) -> Dictionary:
	if room_type not in [Room.NodeType.ELITE_BATTLE, Room.NodeType.BOSS_BATTLE]: return {}
	var boss := room_type == Room.NodeType.BOSS_BATTLE
	var carrier: String = {1: "guardian", 2: "chain_warden", 3: "dread_whisperer", 4: "guardian"}[chapter] if boss else {1: "guardian", 2: "war_caller", 3: "plague_spitter", 4: "guardian"}[chapter]
	var phases: Array
	if boss:
		phases = {
			1: [["guard_ally", "shield_bash"], ["shield_bash", "rage_chant"]],
			2: [["hook", "basic_strike"], ["shackles", "hook", "shield_bash"]],
			3: [["nightmare", "whisper"], ["plague_spit", "root_curse", "nightmare"]],
			4: [["hook", "guard_ally", "shield_bash"], ["plague_spit", "nightmare", "root_curse"]],
		}[chapter]
	else:
		phases = {1: [["rage_chant", "guard_ally", "shield_bash"]], 2: [["root_curse", "rage_chant", "basic_strike"]],
			3: [["plague_spit", "shackles", "spitter_attack"]], 4: [["hook", "guard_ally", "shield_bash"]]}[chapter]
	var descriptions: Dictionary = {1: "护卫同伴；半血后以盾击破防与战歌施压。", 2: "铁钩改变站位；半血后交替束缚与拉拽，注意危险地形。",
		3: "精神压力；半血后交替范围腐疫、束缚和梦魇。", 4: "保护、拉拽与破防；半血后交替范围伤害和精神控制。"}
	var definition_id: String = ("chapter_%d_boss_placeholder" % chapter if chapter < 4 else "secret_boss_placeholder") if boss else "chapter_%d_elite_prototype" % chapter
	var numbers: Dictionary = Balance.encounter(definition_id)
	return {"kind": "BOSS" if boss else "ELITE", "boss_id": definition_id,
		"chapter_index": chapter, "node_id": node_id, "seed": seed_value, "carrier_id": carrier,
		"phase_abilities": phases.duplicate(true), "max_phase": phases.size(), "phase_hp_ratio": numbers.phase_hp_ratio,
		"require_adds_defeated": true, "description": descriptions[chapter] if boss else "精英原型：在既有敌人组合上加入轮换的控制或团队增益。",
		"reward_food": numbers.reward_food, "reward_currency": numbers.reward_currency}


static func validate(config: Dictionary) -> String:
	if config.is_empty(): return ""
	if config.get("kind") not in ["BOSS", "ELITE"] or str(config.get("boss_id", "")).is_empty(): return "机制配置标识无效。"
	if config.get("chapter_index", 0) not in [1, 2, 3, 4] or config.get("max_phase", 0) != config.get("phase_abilities", []).size(): return "机制阶段配置无效。"
	if config.kind == "BOSS" and config.max_phase < 2: return "Boss 必须至少两个阶段。"
	for phase: Array in config.phase_abilities:
		if phase.is_empty(): return "机制阶段缺少合法行动。"
		for id: String in phase:
			if not ABILITIES.has(id) or ABILITIES[id].ability_id != id or ABILITIES[id].cost != 1: return "机制引用未知能力或非法行动成本。"
	return ""

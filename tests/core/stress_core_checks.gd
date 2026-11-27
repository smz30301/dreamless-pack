extends "res://tests/core/core_fixture.gd"

const Effect = preload("res://combat/combat_effect_data.gd")
const Resolve = preload("res://run/core_resolve.gd")
const Flow = preload("res://run/core_settlement.gd")


func run() -> void:
	open_app()
	var battle := await start()
	if battle == null:
		finish()
		return
	var virtue_count := 0
	var seen := {}
	for seed_value in range(1, 1001):
		var rolled := Resolve.roll(seed_value, 0, 0)
		if rolled.state == "virtue":
			virtue_count += 1
		seen[rolled.id] = true
	check(virtue_count >= 220 and virtue_count <= 280, "1–1000 个种子中约 25% 触发美德")
	check(seen.size() == 6, "3 个美德与 3 个崩溃都能被抽到")
	var unit := battle.player_units[0]
	var other := battle.player_units[1]
	unit.hp = unit.max_hp
	other.hp = other.max_hp
	check(unit.max_stress == 200 and battle.enemy_units[0].max_stress == 200, "玩家与敌人的压力硬上限都是 200")
	var enemy := battle.enemy_units[0]
	unit.stress = 0
	battle.resolver.resolve(enemy, unit, [Effect.make(Effect.Type.ADD_STRESS, 22)], unit.hex_coordinate, "ENEMY")
	check(unit.stress == 22, "精神攻击单次造成 22 压力")
	unit.stress = 40
	unit.add_stress(10, "test")
	var hidden := 0
	for label: String in battle.visible_intents().values():
		if label.contains("高压"):
			hidden += 1
	check(hidden == 1, "压力 50 时恰好一个普通意图遮蔽")

	# 美德：首次到达 100 时 25% 分支，压力回落到 50 上下并持续整场。
	unit.stress = 90
	other.stress = 70
	unit.resolve_override = "virtue"
	unit.resolve_override_id = "stalwart"
	var virtue := unit.add_stress(20, "test")
	check(virtue.resolve and virtue.resolve_state == "virtue" and unit.stress == 50,
		"首次到达 100 触发美德并把压力回落到 50")
	check(unit.statuses.has("virtue") and unit.resolve_id == "stalwart" and not unit.statuses.has("panicked"),
		"美德状态持续整场，且不再套用旧恐慌")
	check(other.stress == 65, "美德触发时全队压力 −5")
	check(unit.resolve_attack_bonus() == 2 and unit.core_guard_value() == int(unit.statuses.guard_power) + 2,
		"坚毅提供攻击 +2 与戒备护盾 +2")
	unit.stress = 50
	unit.add_stress(10, "test")
	check(unit.stress == 57, "美德提供 30% 精神抗性：+10 压力实际 +7")
	unit.stress = 90
	var again := unit.add_stress(20, "test")
	check(not again.resolve and unit.stress == 104, "同一场战斗不会二次触发美德/崩溃判定")

	# 崩溃：75% 分支继续累积压力，达到 200 立刻死亡。
	other.stress = 90
	other.resolve_override = "affliction"
	other.resolve_override_id = "fearful"
	var break_down := other.add_stress(10, "test")
	check(break_down.resolve and break_down.resolve_state == "affliction" and other.stress == 100,
		"首次到达 100 触发崩溃，压力停在 100 并继续累积")
	check(other.statuses.has("affliction") and other.resolve_id == "fearful" and not other.statuses.has("panicked"),
		"崩溃状态持续整场并标记具体崩溃类型")
	other.begin_core_turn()
	check(other.stress == 104, "恐惧每回合 +3 压力，受崩溃易伤放大后实际 +4，突破 100")
	other.add_stress(200, "test")
	check(not other.is_alive() and other.mental_death and other.stress == 200,
		"压力达到 200 时立刻精神崩溃而死")

	# 六个独特效果各验证一次。
	unit.resolve_state = "virtue"
	unit.resolve_id = "tenacious"
	unit.hp = unit.max_hp - 5
	unit.begin_core_turn()
	check(unit.hp == unit.max_hp - 3, "顽强每个自身回合恢复 2 生命")
	unit.resolve_id = "inspiring"
	check(battle.resolve_damage_bonus(unit) == 1 and battle._attack_amount(unit, battle.enemy_units[0]) == unit.attack_power + 3,
		"鼓舞让全队普攻额外 +1")
	unit.resolve_state = "affliction"
	unit.resolve_id = "selfish"
	check(not unit.core_accepts_support(other) and unit.core_accepts_support(unit), "自私拒绝队友治疗与增益")
	unit.resolve_id = "hysterical"
	unit.ap = 3
	unit.begin_core_turn()
	check(unit.ap == 2, "慌乱每个自身回合少恢复 1 AP")
	unit.resolve_state = "virtue"
	unit.resolve_id = "stalwart"

	var fixture := {"run": {"demo": {}, "echoes": 0, "status": "battle"}, "backpack": [{}, {}, {}, {}, {}, {}, {}, {}, {}],
		"units": [{"statuses": {"virtue": {"expires_after": 10, "source_id": "x", "timed": true}},
			"resolve": {"state": "virtue", "id": "stalwart", "triggered": true}}, {"statuses": {}}]}
	Flow.begin(fixture, {"outcome": "victory", "legacy_terminal": false, "sources": [], "id": "x", "encounter_id": "x"})
	check(not fixture.units[0].statuses.has("virtue") and not fixture.units[0].has("resolve"),
		"美德/崩溃只持续本场战斗，战后恢复前被清除")

	unit.statuses.apply("guard")
	unit.statuses.apply("bleeding")
	var hp := unit.hp
	for i in 3:
		unit.begin_core_turn()
		unit.end_core_turn()
	check(unit.hp == hp - 6 and unit.statuses.has("guard") and not unit.statuses.has("bleeding"), "流血三次各掉 2 HP，绕过护盾")
	var a := battle.enemy_units[0]
	var from := Vector2i(0, 0)
	var origin := Vector2i(1, 0)
	var to := Vector2i(2, 0)
	battle._move_actor(a, from)
	battle._move_actor(unit, origin)
	battle.grid.set_terrain(to, "spikes")
	unit.statuses.apply("braced")
	hp = unit.hp
	check(battle.apply_forced_move(a, unit, 2) and unit.hex_coordinate == to and unit.hp == hp and not unit.statuses.has("braced"), "锚定将合法推拉减一格并免尖刺落地")
	battle._move_actor(unit, origin)
	unit.statuses.apply("rooted")
	check(not battle.apply_forced_move(a, unit, 2) and unit.hex_coordinate == origin, "定身禁止强制位移")
	unit.statuses.remove("rooted")
	var save_error := Save.validate_battle(battle.snapshot(), battle)
	check(save_error.is_empty(), "美德/崩溃与 200 压力快照可通过存档校验")
	for id: String in Unit.CoreStatus.CORE_DEFINITIONS:
		unit.statuses.apply(id, "exercise")
	check(unit.statuses.entries.size() == 12 and not unit.statuses.description().is_empty(), "12 个定义均可施加并生成状态说明")
	finish()

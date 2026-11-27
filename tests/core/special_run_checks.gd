extends "res://tests/core/demo_campaign_checks.gd"

const Specials = preload("res://run/core_special_catalog.gd")
const Player = preload("res://tests/core/special_battle_driver.gd")
const PAIRS := {
	"grip": ["IRON_JAW", "MIND_GAP"], "formation": ["HALBERD", "SHADOW"],
	"companions": ["ROCK_TAMER", "BONE_PRIEST"], "storm": ["ASH_FIRE", "THUNDER"],
	"timing": ["DEMOLITION", "PENDULUM"], "aid": ["ASH_MEDIC", "ROCK_TAMER"],
	"scout": ["CARTER", "SHADOW"],
}

var scenario := "normal"
var encounters: Array[Dictionary] = []
var genuine_recruit := ""


func run() -> void:
	open_app(true, true)
	var args := OS.get_cmdline_user_args()
	scenario = args[0] if not args.is_empty() else "normal"
	if args.size() > 1:
		run_seed = int(args[1])
	alternate = run_seed % 2 == 0
	if scenario == "normal":
		await _opening()
	else:
		var pair: Array = PAIRS[scenario]
		var members: Array = pair.map(func(key: String) -> Dictionary: return Specials.member(key))
		var initial := Adventure.create(run_seed, members, {}, {}, true)
		check(Save.commit(initial) == OK, "为实战样本创建受控初始队伍")
		app._resume()
		_press("选择 逐猎铜环")
	for step in 200:
		var data := _data()
		if data.is_empty() or data.run.status == "ended":
			break
		match data.run.status:
			"battle":
				await _fight(data)
			"settlement":
				_settle(data)
			"failed":
				_settlement("complete")
			_:
				if not _play_room(data):
					check(false, "尚有未处理的正常流程步骤 " + str(data.run.status))
					break
		await process_frame
	var end := _data()
	var final: Dictionary = end.get("run", {}).get("demo", {}).get("final", {})
	check(final.get("outcome", "") in ["victory", "defeat"] and not encounters.is_empty(), "实际样本以正式通关或失败结算结束")
	if scenario == "normal":
		check(not genuine_recruit.is_empty(), "普通犬开局经真实事件招募一名 P3 特殊队员")
		var profile: Dictionary = end.run.profile
		if final.get("outcome") == "victory":
			check(genuine_recruit in profile.get("specials", []), "成功归返的特殊角色进入局外名单")
			app.show_team()
			check(genuine_recruit in app.setup_ui.departure.ids()
				and not app.setup_ui.departure.eligibility(genuine_recruit).is_empty(), "局外选队展示归返角色并执行休整")
	if final.get("outcome") == "defeat":
		check(end.run.profile.failures == 1 and end.run.echoes == 0 and end.run.profile.memory == 0,
			"真实败局仅一次终局结算并结清局内资源")
		for member: Dictionary in end.departure:
			if end.run.fallen.has(member.id):
				check(end.run.profile.dogs[member.id].life == "DEAD", member.name + " 永久阵亡写入档案")
	print("P3_SAMPLE ", JSON.stringify({"seed": run_seed, "scenario": scenario, "outcome": final.get("outcome", "incomplete"),
		"recruited": genuine_recruit, "battles": encounters, "memory": final.get("memory", 0)}))
	finish()


func _play_room(data: Dictionary) -> bool:
	if data.run.status == "route" and scenario == "scout" and not data.run.demo.p3.rerolls.has(str(data.run.demo.chapter)):
		for id: String in Route.reachable(data.run.demo):
			var args := {"id": id}
			if Adventure.apply(data, "reroll", args).error == "":
				_adventure("reroll", args)
				check(_data().run.demo.p3.rerolls.has(str(data.run.demo.chapter)), "完整冒险实际消耗卡特重选")
				return true
	if data.run.status == "event" and scenario == "normal" and genuine_recruit.is_empty():
		var node := Adventure.node(data)
		var attempt := Adventure.apply(data, "event", {"choice": 0, "member": 1, "confirmed": true})
		if attempt.error == "":
			_adventure("event", {"choice": 0, "member": 1, "confirmed": true})
			genuine_recruit = Specials.member_id(node.recruit)
			check(_data().departure[1].id == genuine_recruit, "招募通过核心控制器原子提交")
			return true
	if data.run.status == "camp":
		var options: Array = []
		for i in data.departure.size():
			if not Specials.role(data.departure[i].id).is_empty():
				options.append(i)
		for target: int in options:
			var args := {"target": target, "option": 1 if run_seed % 2 else 2}
			if Adventure.apply(_data(), "specialize", args).error == "":
				_adventure("specialize", args)
				check(_data().run.demo.p3.growth.has(data.departure[target].id), "实际营地专精存档")
	return _room(_data())


func _fight(data: Dictionary) -> void:
	var battle := app.battle_view.battle
	var room := Adventure.node(data)
	var turns := 0
	var start := Time.get_ticks_msec()
	var participants: Array = data.departure.map(func(member: Dictionary) -> String: return member.id)
	while battle.outcome.is_empty() and turns < 130:
		Player.turn(battle)
		turns += 1
	var measured: Dictionary = battle.special.snapshot()
	var battle_outcome := battle.outcome
	var summary := {"encounter": room.content, "map": battle.arena.config.map, "boss": room.kind == "boss",
		"rounds": battle.round_number, "turns": turns, "phase": battle.arena.state.phase, "outcome": battle_outcome,
		"elapsed_ms": Time.get_ticks_msec() - start, "measures": measured.metrics, "links": measured.links,
		"participants": participants, "health": battle.player_units.map(func(unit: Node) -> int: return unit.hp)}
	encounters.append(summary)
	check(not battle_outcome.is_empty(), "真实行动完成 " + String(room.content))
	if room.kind == "boss":
		check(battle.enemy_units[0].max_hp >= 120 and (battle_outcome == "defeat" or int(summary.phase) == 2),
			"首领实际生命达标并核对第二阶段")
	await process_frame

extends RefCounted

const Definition = preload("res://combat/boss_encounter_definition.gd")
const Phase = preload("res://combat/boss_phase_controller.gd")
const Telegraph = preload("res://combat/boss_telegraph_data.gd")
const View = preload("res://combat/boss_telegraph_view.gd")
const Ability = preload("res://enemy/enemy_ability_data.gd")
const Plain = preload("res://run/battle_result_data.gd")
const EnemyUnit = preload("res://scripts/enemy_unit.gd")
var config: Dictionary = {}
var phase: Phase
var error_message: String = ""
var generation: int = 1
var pending_mechanic: Dictionary = {}
var telegraph: Dictionary = {}
var actions: Array[Dictionary] = []
var phase_history: Array[Dictionary] = []
var effect_history: Array[Dictionary] = []
var attempts: Dictionary = {}
var _phase_step: int = 0
var _battle_ref: WeakRef
var _actor_ref: WeakRef
var _view_ref: WeakRef
var _stopped: bool = false


func _init(battle: Node, definition: Dictionary, restored: Dictionary = {}) -> void:
	_battle_ref = weakref(battle)
	config = definition.duplicate(true)
	phase = Phase.new(config)
	error_message = Definition.validate(config)
	if not error_message.is_empty(): return
	var candidates: Array = battle.enemy_units if restored.is_empty() else battle.grid.get_children()
	for enemy: Node in candidates:
		if not enemy is EnemyUnit: continue
		if not restored.is_empty() and String(enemy.name) != restored.carrier_id: continue
		if enemy.enemy_data.enemy_id == config.carrier_id:
			_actor_ref = weakref(enemy)
			break
	var actor := carrier()
	if actor == null:
		error_message = "Boss/精英配置缺少对应的既有敌人。"
		return
	# Only this battle's actor receives a private ability configuration; formal resources remain immutable.
	actor.enemy_data = actor.enemy_data.duplicate(true)
	var ids: Array[String] = []
	for ability: Resource in actor.enemy_data.abilities: ids.append(ability.ability_id)
	for abilities: Array in config.phase_abilities:
		for id: String in abilities:
			if not ids.has(id): actor.enemy_data.abilities.append(Definition.ABILITIES[id].duplicate(true)); ids.append(id)
	actor.enemy_data.intent_priority.assign(ids)
	if restored.is_empty(): actor.display_name = ("Boss原型 · " if config.kind == "BOSS" else "精英原型 · ") + actor.display_name
	var view := View.new()
	view.name = "BossTelegraph"
	battle.grid.add_child(view)
	view.configure(battle.grid)
	_view_ref = weakref(view)
	battle.combat_event.connect(observe_event)
	if not restored.is_empty():
		preload("res://run/run_save_fields.gd").apply(self, restored.state)
		preload("res://run/run_save_fields.gd").apply(phase, restored.phase)
		_present()
		return
	phase_history.append({"phase": 1, "hp": actor.hp, "max_hp": actor.max_hp})
	battle._emit_combat_event("BOSS_SETUP", {"boss_id": config.boss_id, "kind": config.kind, "phase": 1, "carrier": String(actor.name)})


func carrier() -> Node2D:
	return _actor_ref.get_ref() if _actor_ref != null else null


func owns(actor: Node2D) -> bool:
	return actor != null and actor == carrier()


func refresh_phase() -> void:
	var actor := carrier()
	var battle := _battle()
	if _stopped or actor == null or battle == null or not actor.is_alive(): return
	if not phase.update(actor.hp, actor.max_hp): return
	generation += 1
	_phase_step = 0
	pending_mechanic.clear()
	phase_history.append({"phase": phase.current_phase, "hp": actor.hp, "max_hp": actor.max_hp})
	battle._emit_combat_event("BOSS_PHASE", {"boss_id": config.boss_id, "phase": phase.current_phase, "hp": actor.hp, "max_hp": actor.max_hp})
	battle.presentation.enqueue({"kind": "BOSS_PHASE", "duration": 0.2, "boss_id": config.boss_id, "phase": phase.current_phase})


func plan_action(actor: Node2D, resolver: RefCounted) -> RefCounted:
	if _stopped or not owns(actor) or not actor.is_alive(): return null
	refresh_phase()
	var priorities: Array = config.phase_abilities[phase.current_phase - 1]
	var plan: RefCounted
	for offset: int in priorities.size():
		var id: String = priorities[(_phase_step + offset) % priorities.size()]
		var ability: Resource = resolver.find_ability(actor, id)
		var targets: Array = resolver.allies(actor) if ability.target_type == Ability.TargetType.ALLY else resolver.players()
		if ability.include_self: targets.append(actor)
		plan = resolver.choose_ability(actor, targets, [id], "ally" if ability.target_type == Ability.TargetType.ALLY else "player")
		if plan != null: break
	if plan == null:
		var range_value: int = Definition.ABILITIES[priorities[_phase_step % priorities.size()]].range
		plan = resolver.approach_target(actor, resolver.players(), "player", range_value)
	set_telegraph(actor, plan, false)
	return plan


func set_telegraph(actor: Node2D, plan: RefCounted, locked: bool) -> void:
	var battle := _battle()
	if _stopped or not owns(actor) or battle == null: return
	telegraph = Telegraph.from_intent(actor, plan, battle, phase.current_phase, generation, locked)
	_present()


func begin_action(actor: Node2D, plan: RefCounted) -> bool:
	var battle := _battle()
	if _stopped or not owns(actor) or battle == null or not actor.is_alive(): return false
	var id: String = "%s:TURN:%d" % [config.node_id, battle.turn_serial]
	if attempts.has(id): return false
	attempts[id] = true
	set_telegraph(actor, plan, true)
	pending_mechanic = {"action_id": id, "generation": generation, "phase": phase.current_phase}
	actions.append({"action_id": id, "phase": phase.current_phase, "ability_id": plan.ability.ability_id if plan.ability != null else "MOVE",
		"telegraph": telegraph.duplicate(true), "effect_start": effect_history.size(), "outcome": "PENDING"})
	_phase_step += 1
	battle._emit_combat_event("BOSS_ACTION_STARTED", actions.back())
	return true


func finish_action(actor: Node2D, message: String) -> void:
	if not owns(actor) or actions.is_empty() or actions.back().outcome != "PENDING": return
	actions.back().outcome = message
	actions.back()["effect_count"] = effect_history.size() - int(actions.back().effect_start)
	pending_mechanic.clear()
	var battle := _battle()
	if battle != null: battle._emit_combat_event("BOSS_ACTION_FINISHED", actions.back())


func observe_event(event: Dictionary) -> void:
	var actor := carrier()
	if _stopped or actor == null: return
	if event.get("kind") == "EFFECT" and event.get("unit", {}).get("id") == String(actor.name):
		effect_history.append(Plain.copy_plain(event))


func on_death(actor: Node2D) -> void:
	if not owns(actor) or phase.defeated: return
	phase.defeated = true
	generation += 1
	pending_mechanic.clear()
	telegraph.clear()
	_present()


func victory_ready() -> bool:
	var battle := _battle()
	var actor := carrier()
	if battle == null or actor == null or actor.is_alive() or not phase.defeated: return false
	return battle.enemy_units.is_empty() if config.require_adds_defeated else true


func finish_battle() -> void:
	_stopped = true
	generation += 1
	pending_mechanic.clear()
	telegraph.clear()
	_present()


func shutdown() -> void:
	finish_battle()
	var battle := _battle()
	if battle != null and battle.combat_event.is_connected(observe_event): battle.combat_event.disconnect(observe_event)
	_battle_ref = null
	_actor_ref = null
	_view_ref = null


func export_data() -> Dictionary:
	return Plain.copy_plain({"boss_id": config.boss_id, "kind": config.kind, "chapter_index": config.chapter_index, "node_id": config.node_id,
		"current_phase": phase.current_phase, "max_phase": phase.max_phase, "trigger_state": phase.trigger_state,
		"pending_mechanic": pending_mechanic, "generation": generation, "defeated": phase.defeated,
		"phase_history": phase_history, "actions": actions, "effects": effect_history, "require_adds_defeated": config.require_adds_defeated})


func label_text() -> String:
	var actor := carrier()
	var hp: int = actor.hp if actor != null else 0
	var maximum: int = actor.max_hp if actor != null else 0
	var title := "%s · 生命 %d/%d · 阶段 %d/%d" % ["Boss原型" if config.kind == "BOSS" else "精英原型", hp, maximum, phase.current_phase, phase.max_phase]
	if phase.defeated: return title + "\n原型已击败；按遭遇规则清除其余敌人。"
	var timing: String = telegraph.get("timing", "等待下一次行动")
	return title + "\n" + str(config.description) + "\n预警：" + "/".join(telegraph.get("categories", [])) + " · " + timing + "\n橙色格：作用区域；蓝色格：移动或强制位移落点。每次消耗1次敌方行动。"


func _present() -> void:
	var view: Node2D = _view_ref.get_ref() if _view_ref != null else null
	if view != null: view.present(telegraph)


func _battle() -> Node:
	return _battle_ref.get_ref() if _battle_ref != null else null

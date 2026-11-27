extends RefCounted

const State = preload("res://run/run_state.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Character = preload("res://characters/character_data.gd")
const NormalCatalog = preload("res://characters/normal_character_catalog.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const ResultData = preload("res://run/battle_result_data.gd")
const HEAL_SINGLE: String = "HEAL_SINGLE"
const STRESS_SINGLE: String = "STRESS_SINGLE"
const GROUP: String = "GROUP"
const FORAGE: String = "FORAGE"
const Injuries = preload("res://run/run_injury_state.gd")
const INJURY_CARE: String = "INJURY_CARE"
const OBSERVE: String = "OBSERVE_COMPANION"
const DogService = preload("res://meta/persistent_dog_service.gd")
const Config = preload("res://run/run_survival_config.gd")
const AdventureEconomy = preload("res://content_integration/adventure_economy.gd")
const Seeds = preload("res://run/run_seed.gd")
const DISMISS := "DISMISS_MEMBER"
const TRAIN := "TRAIN_CARD"

var state: State
var node_id: String = ""
var recipient_id: String = ""
var resolved: bool = false
var last_change: Dictionary = {}


func _init(run_state: State) -> void:
	state = run_state


func begin_node() -> bool:
	var node := _current_rest_node()
	var living := _living_normal_members()
	if node == null or living.is_empty() or not _valid_members(living): return false
	if node_id != node.node_id:
		node_id = node.node_id
		recipient_id = ""
		resolved = false
		last_change.clear()
	for change: Dictionary in state.rest_history:
		if change.get("node_id", "") == node_id and ResultData.is_plain(change):
			resolved = true
			recipient_id = String(change.get("run_member_id", ""))
			last_change = change.duplicate(true)
			return true
	if not resolved:
		if living.size() == 1: recipient_id = living[0].run_member_id
		elif _member(recipient_id) == null: recipient_id = ""
	return true


func select_member(member_id: String) -> bool:
	if not _eligible() or _member(member_id) == null: return false
	recipient_id = member_id
	return true


func get_recipient() -> Member:
	return _member(recipient_id)


func get_options() -> Array[Dictionary]:
	var enabled := _eligible()
	var member := get_recipient()
	var can_heal := enabled and member != null and member.current_hp < _max_hp(member)
	var can_calm := enabled and member != null and member.current_stress > 0
	var can_group := enabled and _living_normal_members().any(func(value: Member) -> bool: return value.current_hp < _max_hp(value) or value.current_stress > 0)
	var options: Array[Dictionary] = [
		{"id": HEAL_SINGLE, "title": "处理伤势", "description": "选择一名存活成员，恢复最大生命的 35%（向上取整），不超过生命上限。免费，每个节点只能选一项。", "disabled": not can_heal},
		{"id": STRESS_SINGLE, "title": "安抚情绪", "description": "选择一名存活成员，降低 3 点压力，最低为 0。免费，每个节点只能选一项。", "disabled": not can_calm},
		{"id": GROUP, "title": "集体休整", "description": "所有存活成员各恢复最大生命的 15%（向上取整），并降低 1 点压力；不复活死亡成员。免费，每个节点只能选一项。", "disabled": not can_group},
	]
	if _is_camp():
		var forage := AdventureEconomy.CAMP_FORAGE if state.uses_integration_adventure() else Config.CAMP_FOOD
		options[2] = {"id": FORAGE, "title": "搜集口粮", "description": "获得 %d 份共享食物；不同时治疗或减压。每个营地只能执行一次主要行动。" % forage, "disabled": not enabled or not state.supply.valid()}
	if state.survival_rules_version >= 1:
		options[0].title = "恢复生命"
		options.append({"id": INJURY_CARE, "title": "治疗腿伤", "description": "治疗一名活动成员的一项持续腿伤；不恢复生命、不减压、不获得食物。占用本营地一次行动。", "disabled": not enabled or member == null or Injuries.active(member).is_empty()})
	if state.uses_individuals() and _is_camp():
		options.append({"id": OBSERVE, "title": "观察伙伴", "description": "了解一名伙伴的一项未知潜力；占用本营地的主要行动，不恢复生命、不减压、不治伤、不获得资源。", "disabled": not enabled or member == null or member.persistent_dog_snapshot.get("reveal_mask", 3) == 3})
	if state.uses_integration_adventure():
		options[0].description = "恢复一名存活成员 %d%% 的最大生命。消耗本营地的主要行动。" % roundi(100.0 * AdventureEconomy.CAMP_HEAL)
		options[1].description = "降低一名存活成员 %d 点压力。消耗本营地的主要行动。" % AdventureEconomy.CAMP_CALM
		var card_id := _training_card() if enabled else ""
		var label := AdventureEconomy.Cards.get_card(card_id).display_name if not card_id.is_empty() else "暂无可加入的卡牌"
		options.append({"id": TRAIN, "title": "演练战术", "description": "%s · %d 食物 · 占用主要行动" % [label, AdventureEconomy.CAMP_TRAINING_FOOD],
			"disabled": card_id.is_empty() or not state.supply.can_spend("CAMP_TRAIN:" + node_id, AdventureEconomy.CAMP_TRAINING_FOOD, 0)})
		options.append({"id": DISMISS, "title": "安排离队", "description": "占用本营地的行动。确认后所选小狗记为失踪，须至少留一名成员。",
			"disabled": not enabled or member == null or state.living_members().size() < 2})
	return options


func _is_camp() -> bool:
	return state != null and State.RouteProfile.uses_dungeon(state.route_profile)


func choose_option(option_id: String) -> bool:
	if not _eligible(): return false
	var option: Dictionary = {}
	for value: Dictionary in get_options():
		if value.id == option_id: option = value
	if option.is_empty() or option.disabled: return false
	var members: Array[Member] = []
	if option_id == GROUP: members = _living_normal_members()
	elif option_id not in [FORAGE, TRAIN]: members.append(get_recipient())
	return _record_change("REST", option_id, members)


func skip() -> bool:
	if not _eligible(): return false
	var members: Array[Member] = []
	return _record_change("SKIP", "", members)


func _current_rest_node() -> RouteNode:
	if state == null or state.run_phase != State.RunPhase.REST_NODE or state.route_graph == null: return null
	var node := state.route_graph.get_node(state.current_node_id)
	return node if node != null and node.node_type == RouteNode.NodeType.REST else null


func _living_normal_members() -> Array[Member]:
	var living: Array[Member] = []
	if state != null:
		for member: Member in state.living_members():
			if member.character_kind == Character.CharacterKind.NORMAL and _max_hp(member) > 0: living.append(member)
	return living


func _max_hp(member: Member) -> int:
	return int(member.stats_snapshot.get("max_hp", 0))


func _member(member_id: String) -> Member:
	for member: Member in _living_normal_members():
		if member.run_member_id == member_id: return member
	return null


func _valid_members(members: Array[Member]) -> bool:
	var ids: Dictionary = {}
	for member: Member in members:
		if member.run_member_id.is_empty() or ids.has(member.run_member_id) or member.current_hp > _max_hp(member) or member.current_stress < 0 or member.current_stress > 6: return false
		ids[member.run_member_id] = true
	return true


func _eligible() -> bool:
	var node := _current_rest_node()
	var living := _living_normal_members()
	if node == null or node.node_id != node_id or resolved or living.is_empty() or not _valid_members(living): return false
	for change: Dictionary in state.rest_history:
		if change.get("node_id", "") == node_id: return false
	return true


func _training_card() -> String:
	var seed := Seeds.campaign_domain_seed("CAMP_CARD", state.run_seed, state.campaign.current_chapter, node_id)
	return AdventureEconomy.card_for(state.run_deck_state, seed)


func _record_change(kind: String, option_id: String, members: Array[Member]) -> bool:
	var changes: Array[Dictionary] = []
	var hp_restored: int = 0
	var stress_removed: int = 0
	var integrated := state.uses_integration_adventure()
	var heal_ratio := AdventureEconomy.CAMP_HEAL if integrated else Config.HEAL_FRACTION
	var calm_amount := AdventureEconomy.CAMP_CALM if integrated else Config.CALM_STRESS
	for member: Member in members:
		var hp_before := member.current_hp
		var stress_before := member.current_stress
		var heal := ceili(float(_max_hp(member)) * (0.15 if option_id == GROUP else heal_ratio)) if option_id in [HEAL_SINGLE, GROUP] else 0
		var calm := 1 if option_id == GROUP else (calm_amount if option_id == STRESS_SINGLE else 0)
		var hp_after := mini(_max_hp(member), hp_before + heal)
		var stress_after := maxi(0, stress_before - calm)
		changes.append({"run_member_id": member.run_member_id, "display_name": member.display_name,
			"hp_before": hp_before, "hp_after": hp_after, "stress_before": stress_before, "stress_after": stress_after,
			"hp_restored": hp_after - hp_before, "stress_removed": stress_before - stress_after})
		hp_restored += hp_after - hp_before
		stress_removed += stress_before - stress_after
	if kind == "REST" and hp_restored == 0 and stress_removed == 0 and option_id not in [FORAGE, INJURY_CARE, OBSERVE, TRAIN, DISMISS]: return false
	var food_before: int = state.supply.food
	var forage := AdventureEconomy.CAMP_FORAGE if integrated else Config.CAMP_FOOD
	if option_id == FORAGE and not state.supply.grant("CAMP:" + node_id, "CAMP_FORAGE", forage, 0): return false
	var trained_card := ""
	if option_id == TRAIN:
		trained_card = _training_card()
		if trained_card.is_empty() or not state.supply.spend("CAMP_TRAIN:" + node_id, "CAMP_TRAIN", AdventureEconomy.CAMP_TRAINING_FOOD, 0): return false
		state.run_deck_state.add_card(trained_card)
	# 先确定整项恢复的实际值，再一次回写成员和历史；不会经过战斗特质或状态结算。
	for index: int in members.size():
		members[index].current_hp = changes[index].hp_after
		members[index].current_stress = changes[index].stress_after
	var node := _current_rest_node()
	var target := get_recipient()
	last_change = {"type": kind, "node_id": node_id, "layer_index": node.layer_index, "room_index": state.current_room_index,
		"option_id": option_id, "run_member_id": "" if option_id in [GROUP, FORAGE, TRAIN] else recipient_id,
		"display_name": "队伍补给" if option_id == FORAGE else ("全体存活成员" if option_id in [GROUP, TRAIN] else (target.display_name if target != null else "未指定成员")),
		"member_changes": changes, "hp_restored": hp_restored, "stress_removed": stress_removed}
	if _is_camp():
		last_change["room_type"] = "CAMP"
		last_change["food_before"] = food_before
		last_change["food_after"] = state.supply.food
		last_change["food_gained"] = state.supply.food - food_before
	if option_id == INJURY_CARE:
		last_change["injury_change"] = Injuries.treat(get_recipient(), "CAMP:" + node_id)
	if option_id == OBSERVE:
		var dog: Dictionary = get_recipient().persistent_dog_snapshot
		var receipt: String = "CAMP:" + state.individual_run_token + ":" + node_id + ":" + recipient_id
		if not DogService.reveal_one(dog, receipt): return false
		last_change["attribute_observation"] = {"persistent_dog_id": dog.persistent_dog_id, "receipt_id": receipt, "reveal_mask": dog.reveal_mask}
	if not trained_card.is_empty(): last_change["card_id"] = trained_card
	if option_id == DISMISS:
		if not state.dismiss_member(target, node.layer_index): return false
		last_change["dismissed_member_id"] = target.run_member_id
	state.rest_history.append(last_change.duplicate(true))
	resolved = true
	return true

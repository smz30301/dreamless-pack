extends RefCounted

const Member = preload("res://run/run_party_member_state.gd")
const Definition = preload("res://run/run_definition_data.gd")
const Catalog = preload("res://run/run_catalog.gd")
const Character = preload("res://characters/character_data.gd")
const NormalCatalog = preload("res://characters/normal_character_catalog.gd")
const RouteGraph = preload("res://run/run_route_graph_data.gd")
const RouteGenerator = preload("res://run/run_route_graph_generator.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const ResultData = preload("res://run/battle_result_data.gd")
const RunDeck = preload("res://run/run_deck_state.gd")
const OfferMode = preload("res://run/reward_offer_mode.gd")
const MAX_LIVING_MEMBERS: int = 4
const RouteProfile = preload("res://run/run_route_profile.gd")
const Supply = preload("res://run/run_supply_state.gd")
const Survival = preload("res://run/run_survival_config.gd")
const SkillAccess = preload("res://skills/skill_pool_access.gd")
const ContentAccess = preload("res://meta/meta_content_catalog.gd")
const BuildValidation = preload("res://meta/build_validation_service.gd")
const Campaign = preload("res://run/campaign_state.gd")
const ChapterConfig = preload("res://run/chapter_config.gd")
var _content_snapshot: Dictionary = {}
const LEGACY_PROGRESSION_FIXTURE: String = "LEGACY_PROGRESSION_FIXTURE"
var skill_pool_source: String = LEGACY_PROGRESSION_FIXTURE
var _skill_pool_snapshot: Array[String] = []


func set_skill_pool_snapshot(ids: Array[String]) -> bool:
	if skill_pool_source != LEGACY_PROGRESSION_FIXTURE or not SkillAccess.valid_ids(ids): return false
	_skill_pool_snapshot = ids.duplicate()
	_skill_pool_snapshot.sort()
	skill_pool_source = "META_RESEARCH"
	return true


func skill_pool_snapshot() -> Variant:
	return _skill_pool_snapshot.duplicate() if skill_pool_source == "META_RESEARCH" else null


func set_content_snapshot(access: Dictionary) -> bool:
	if run_phase != RunPhase.SETUP or not _content_snapshot.is_empty(): return false
	for kind: String in ["skills", "traits", "cards"]:
		if not ContentAccess.valid_ids(kind, access.get(kind)): return false
	if not access.get("characters") is Array: return false
	var seen: Dictionary = {}
	for id: Variant in access.characters:
		if not id is String or not NormalCatalog.CHARACTERS.has(id) or seen.has(id): return false
		seen[id] = true
	if not BuildValidation.errors(access.get("build"), access).is_empty(): return false
	if skill_pool_source == "META_RESEARCH" and skill_pool_snapshot() != access.skills: return false
	var cards: Array[String] = []
	var allowed: Array[String] = []
	cards.assign(access.build.starting_deck_config)
	allowed.assign(access.cards)
	if not run_deck_state.configure_initial(cards, allowed): return false
	if skill_pool_source == LEGACY_PROGRESSION_FIXTURE:
		var skills: Array[String] = []
		skills.assign(access.skills)
		if not set_skill_pool_snapshot(skills): return false
	_content_snapshot = access.duplicate(true)
	return true


func uses_individuals() -> bool:
	return _content_snapshot.has("individual_dogs") or party_members.any(func(member: Member) -> bool: return member != null and not member.persistent_dog_id.is_empty())


func content_snapshot() -> Dictionary:
	return _content_snapshot.duplicate(true)


func trait_pool_snapshot() -> Variant:
	return _content_snapshot.traits.duplicate() if not _content_snapshot.is_empty() else null


func card_pool_snapshot() -> Variant:
	return _content_snapshot.cards.duplicate() if not _content_snapshot.is_empty() else null

enum RunPhase { SETUP, READY, ENTERING_BATTLE, IN_BATTLE, BATTLE_RESULT, SKILL_REWARD, ADVANCING, RUN_VICTORY, RUN_DEFEAT, ABANDONED, ROUTE_SELECTION, REST_NODE, CARD_REWARD, TRAIT_REWARD, RECRUITMENT }
# Keep the legacy enum shape stable for explicit V1/V2/V3 fixtures.
enum CampaignPhase { CHAPTER_CLEAR = 15, CHAPTER_TRANSITION = 16, SECRET_CHOICE = 17 }
const TRANSITIONS: Dictionary = {
	RunPhase.SETUP: [RunPhase.READY, RunPhase.ABANDONED],
	RunPhase.READY: [RunPhase.ENTERING_BATTLE, RunPhase.ROUTE_SELECTION, RunPhase.ABANDONED],
	RunPhase.ENTERING_BATTLE: [RunPhase.IN_BATTLE, RunPhase.ABANDONED],
	RunPhase.IN_BATTLE: [RunPhase.BATTLE_RESULT, RunPhase.ABANDONED],
	RunPhase.BATTLE_RESULT: [RunPhase.SKILL_REWARD, RunPhase.RUN_VICTORY, RunPhase.RUN_DEFEAT, RunPhase.ABANDONED, CampaignPhase.CHAPTER_CLEAR],
	RunPhase.SKILL_REWARD: [RunPhase.ADVANCING, RunPhase.ROUTE_SELECTION, RunPhase.ABANDONED],
	RunPhase.ADVANCING: [RunPhase.ENTERING_BATTLE, RunPhase.ABANDONED],
	RunPhase.RUN_VICTORY: [],
	RunPhase.RUN_DEFEAT: [],
	RunPhase.ABANDONED: [],
	RunPhase.ROUTE_SELECTION: [RunPhase.ENTERING_BATTLE, RunPhase.REST_NODE, RunPhase.CARD_REWARD, RunPhase.TRAIT_REWARD, RunPhase.RECRUITMENT, RunPhase.ABANDONED],
	RunPhase.REST_NODE: [RunPhase.ROUTE_SELECTION, RunPhase.ABANDONED],
	RunPhase.CARD_REWARD: [RunPhase.ROUTE_SELECTION, RunPhase.ABANDONED],
	RunPhase.TRAIT_REWARD: [RunPhase.ROUTE_SELECTION, RunPhase.ABANDONED],
	RunPhase.RECRUITMENT: [RunPhase.ROUTE_SELECTION, RunPhase.ABANDONED],
	CampaignPhase.CHAPTER_CLEAR: [CampaignPhase.CHAPTER_TRANSITION, CampaignPhase.SECRET_CHOICE, RunPhase.RUN_VICTORY, RunPhase.ABANDONED],
	CampaignPhase.CHAPTER_TRANSITION: [RunPhase.ROUTE_SELECTION, RunPhase.ABANDONED],
	CampaignPhase.SECRET_CHOICE: [CampaignPhase.CHAPTER_TRANSITION, RunPhase.RUN_VICTORY, RunPhase.ABANDONED],
}

var damage_profile: Dictionary = {}
var survival_rules_version: int = 0
var run_seed: int = 0
var run_id: String = ""
var individual_run_token: String = ""
var route_profile: int = RouteProfile.ROUTE_PROFILE_DUNGEON_V3
var _reward_offer_mode: OfferMode.Mode = OfferMode.Mode.RANDOM_THREE
var reward_offer_mode: OfferMode.Mode:
	get:
		return _reward_offer_mode
var current_room_index: int = 0
var run_phase: int = RunPhase.SETUP
var run_outcome: String = "IN_PROGRESS"
var party_members: Array[Member] = []
var route_definition: Definition
var completed_battles: Array[Dictionary] = []
var selected_rewards: Array[Dictionary] = []
var run_diagnostics: Dictionary = {}
var debug_assisted: bool = false
var debug_clear_count: int = 0
var debug_enemies_cleared_total: int = 0
var route_graph: RouteGraph
var campaign: Campaign
var node_history: Array[Dictionary] = []
var run_deck_state: RunDeck
var card_reward_history: Array[Dictionary] = []
var card_offer_history: Array[Dictionary] = []
var trait_reward_history: Array[Dictionary] = []
var trait_offer_history: Array[Dictionary] = []
var rest_history: Array[Dictionary] = []
var recruitment_history: Array[Dictionary] = []
var recruit_offer_history: Array[Dictionary] = []
var death_history: Array[Dictionary] = []
var flee_history: Array[Dictionary] = []
var recruit_opportunities: Dictionary = {}
var active_recruitment_source: String = ""
var supply := Supply.new()
var event_offer_history: Array[Dictionary] = []
var event_history: Array[Dictionary] = []
var shop_inventories: Dictionary = {}
var shop_purchase_history: Array[Dictionary] = []
var shop_visit_history: Array[Dictionary] = []
var _ration_pending_target: String = ""
var _next_member_number: int = 3
var active_party_member_ids: Array[String]:
	get:
		var ids: Array[String] = []
		for member: Member in living_members(): ids.append(member.run_member_id)
		return ids
var party_member_history: Array[Dictionary]:
	get:
		var history: Array[Dictionary] = []
		for member: Member in party_members: history.append(member.export_data())
		return history
var current_node_id: String:
	get:
		return route_graph.current_node_id if route_graph != null else ""
var visited_node_ids: Array[String]:
	get:
		var ids: Array[String] = []
		if route_graph != null: ids.assign(route_graph.visited_node_ids)
		return ids
var completed_node_ids: Array[String]:
	get:
		var ids: Array[String] = []
		if route_graph != null: ids.assign(route_graph.completed_node_ids)
		return ids


func _init(seed_value: int = 0, id: String = "", mode: OfferMode.Mode = OfferMode.Mode.RANDOM_THREE, profile: int = RouteProfile.ROUTE_PROFILE_DUNGEON_V3) -> void:
	damage_profile = preload("res://data/balance/balance_data_service.gd").initial_damage_profile()
	run_seed = seed_value
	run_id = id if not id.is_empty() else "RUN_%d" % seed_value
	_reward_offer_mode = mode
	route_profile = profile
	route_definition = Catalog.select_route(run_seed)
	run_deck_state = RunDeck.new()


func validate_setup() -> String:
	if not RouteProfile.is_valid(route_profile): return "Run 路线配置版本无效。"
	if not OfferMode.is_valid(reward_offer_mode):
		return "Run 奖励模式无效。"
	if party_members.size() != 2:
		return "Stage 12A 初始队伍必须恰好有两个成员。"
	if not _content_snapshot.is_empty():
		var build: Dictionary = _content_snapshot.build
		if not BuildValidation.errors(build, _content_snapshot).is_empty(): return "本局构筑权限快照无效。"
		if run_deck_state == null or run_deck_state.initial_card_ids != build.starting_deck_config: return "初始牌库与已确认构筑不一致。"
		for slot: int in 2:
			var configured: Member = party_members[slot]
			if configured == null or configured.template_id != build.selected_character_template_ids[slot] or configured.active_skill_ids != build.starting_skill_loadouts[slot] or configured.trait_id != build.starting_trait_config[slot]: return "初始角色装备与已确认构筑不一致。"
			if configured.current_hp != int(configured.stats_snapshot.max_hp) or configured.current_stress != 0: return "新 Run 不能携带旧生命或压力。"
	if current_room_index != 0:
		return "新 Run 必须从第一场战斗开始。"
	if run_deck_state == null:
		return "Run 缺少共享牌库。"
	var deck_error := run_deck_state.validate()
	if not deck_error.is_empty():
		return deck_error
	if not run_deck_state.cards_acquired.is_empty() or run_deck_state.card_definition_ids != run_deck_state.initial_card_ids:
		return "新 Run 必须使用初始牌库，不能携带上次的加卡记录。"
	if route_definition == null:
		return "Run 缺少路线定义。"
	var route_error := route_definition.validate()
	if not route_error.is_empty():
		return route_error
	if route_graph != null:
		var graph_error := route_graph.validate()
		if not graph_error.is_empty():
			return graph_error
		if not route_graph.visited_node_ids.is_empty() or not node_history.is_empty():
			return "新 Run 路线不能包含已访问节点。"
	var seen: Dictionary = {}
	var seen_dogs: Dictionary = {}
	for member: Member in party_members:
		if member == null:
			return "Run 初始队伍包含空成员。"
		var error := Member.validate_setup(member.run_member_id, member.template_id, member.active_skill_ids, member.trait_id)
		if not error.is_empty():
			return error
		if member.active_skill_ids.size() != 3 or member.active_skill_ids[0].is_empty() or member.active_skill_ids[1].is_empty() or not member.active_skill_ids[2].is_empty():
			return "初始配置必须是前两个技能槽已装备，第三槽为空。"
		if member.current_hp > int(member.stats_snapshot.max_hp) or member.current_stress < 0 or member.current_stress > 6:
			return "初始成员的生命或压力超出范围。"
		if member.character_kind != Character.CharacterKind.NORMAL:
			return "Stage 12A 初始队伍只允许 NORMAL 类型。"
		if seen.has(member.run_member_id):
			return "Run 成员 ID 不能重复。"
		seen[member.run_member_id] = true
		var identity_error := member.validate_individual()
		if not identity_error.is_empty(): return identity_error
		if uses_individuals():
			if not _content_snapshot.has("individual_dogs"): return "正式个体开局缺少犬舍权限快照。"
			var dog: Dictionary = _content_snapshot.individual_dogs.get(member.persistent_dog_id, {})
			if dog.is_empty() or dog != member.persistent_dog_snapshot or seen_dogs.has(member.persistent_dog_id): return "开局成员必须来自犬舍，且同一个体不能重复出战。"
			if dog.life_status != "ALIVE" or int(dog.rest_adventures_remaining) != 0: return "该犬舍个体当前不可出战。"
			seen_dogs[member.persistent_dog_id] = true
		elif not member.persistent_dog_id.is_empty():
			return "旧模板测试配置不能混用永久个体。"
		if not member.is_alive or member.current_hp <= 0:
			return "Run 初始队伍必须全部存活。"
	return ""


func can_transition_to(next_phase: int) -> bool:
	if run_outcome != "IN_PROGRESS": return false
	if next_phase >= CampaignPhase.CHAPTER_CLEAR and campaign == null: return false
	if campaign != null:
		if next_phase == CampaignPhase.CHAPTER_CLEAR:
			if living_members().is_empty() or campaign.current() == null or campaign.current().boss_result.get("result_type") != "VICTORY" or not campaign.current().boss_result.get("defeated", false) or not current_node_id.is_empty() or completed_node_ids.size() != ChapterConfig.floors(campaign.current_chapter).size(): return false
		if next_phase == CampaignPhase.SECRET_CHOICE and not campaign.secret_eligible(): return false
		if next_phase == RunPhase.RUN_VICTORY and (run_phase not in [CampaignPhase.CHAPTER_CLEAR, CampaignPhase.SECRET_CHOICE] or campaign.current_chapter not in [3, 4] or not campaign.completed_chapters.has(campaign.current_chapter)): return false
	if route_graph != null and ((run_phase == RunPhase.READY and next_phase == RunPhase.ENTERING_BATTLE) or (run_phase == RunPhase.SKILL_REWARD and next_phase == RunPhase.ADVANCING)):
		return false
	if survival_rules_version >= 3 and route_graph != null:
		var node := route_graph.get_node(current_node_id)
		if node != null and not active_recruitment_source.is_empty():
			if next_phase == RunPhase.RECRUITMENT and run_phase in [RunPhase.REST_NODE, RunPhase.BATTLE_RESULT]: return true
			if run_phase == RunPhase.RECRUITMENT and next_phase == RunPhase.REST_NODE and node.node_type in [RouteNode.NodeType.EVENT, RouteNode.NodeType.SHOP]: return true
	return TRANSITIONS.get(run_phase, []).has(next_phase)


func transition_to(next_phase: int) -> bool:
	if not can_transition_to(next_phase):
		return false
	if next_phase == RunPhase.READY and not validate_setup().is_empty():
		return false
	run_phase = next_phase
	match next_phase:
		RunPhase.RUN_VICTORY: run_outcome = "VICTORY"
		RunPhase.RUN_DEFEAT: run_outcome = "DEFEAT"
		RunPhase.ABANDONED: run_outcome = "ABANDONED"
	if campaign != null and next_phase in [RunPhase.RUN_DEFEAT, RunPhase.ABANDONED]:
		campaign.final_ending = ("SECRET_" if campaign.secret_entered else "") + run_outcome
	return true


func can_retreat() -> bool:
	return RouteProfile.uses_dungeon(route_profile) and run_outcome == "IN_PROGRESS" and run_phase == RunPhase.ROUTE_SELECTION and route_graph != null and current_node_id.is_empty() and _ration_pending_target.is_empty() and not living_members().is_empty()


func retreat() -> bool:
	if not can_retreat(): return false
	# Outcome is orthogonal to the existing workflow phases to preserve V1/V2 ordinals.
	run_outcome = "RETREATED"
	if campaign != null: campaign.final_ending = "SECRET_RETREATED" if campaign.secret_entered else "RETREATED"
	return true


func reached_floor_index() -> int:
	if route_graph == null or visited_node_ids.is_empty(): return -1
	var node := route_graph.get_node(visited_node_ids.back())
	return node.layer_index if node != null else -1


func initialize_route_graph(integrated: bool = false) -> String:
	if run_phase not in [RunPhase.SETUP, RunPhase.READY]:
		return "只能在组队或准备阶段生成路线图。"
	if route_graph != null:
		return route_graph.validate() if route_graph.run_seed == run_seed and route_graph.route_profile == route_profile else "路线种子或版本与本次 Run 不一致。"
	if route_profile == RouteProfile.ROUTE_PROFILE_CAMPAIGN_V4:
		campaign = Campaign.new(run_seed, integrated)
		if integrated:
			var economy: Script = preload("res://content_integration/adventure_economy.gd")
			supply.food = economy.INITIAL_FOOD
			supply.currency = economy.INITIAL_CURRENCY
			supply.food_gained_total = supply.food
		var chapter := campaign.generate_chapter(1)
		if chapter == null: return "第一章生成失败。"
		route_graph = chapter.graph
		chapter.entry_snapshot = {"party_members": party_member_history, "supply_state": supply.export_data(), "run_deck_state": run_deck_state.export_data()}
	else:
		route_graph = RouteGenerator.generate(run_seed, preload("res://encounters/encounter_manager.gd").ENCOUNTERS, route_profile)
	return route_graph.validate()


func uses_integration_adventure() -> bool:
	return campaign != null and campaign.integration_adventure


func food_per_member() -> int:
	return maxi(1, preload("res://content_integration/adventure_economy.gd").FOOD_PER_MEMBER) if uses_integration_adventure() else Survival.FOOD_PER_MEMBER


func route_food_cost() -> int:
	return 0 if completed_node_ids.is_empty() else living_members().size() * food_per_member()


func dismiss_member(member: Member, floor_index: int) -> bool:
	if member == null or not party_members.has(member) or not member.is_active or not member.is_alive or living_members().size() < 2: return false
	member.is_active = false
	member.departure_reason = "DISMISSED"
	member.dismissed_floor = floor_index
	return true


func current_encounter_id() -> String:
	if route_graph != null:
		var node := route_graph.get_node(current_node_id)
		return node.payload_id if node != null and (ChapterConfig.is_battle(node.node_type) or is_rescue_node(node)) else ""
	return route_definition.encounter_id_at(current_room_index) if route_definition != null else ""


func is_rescue_node(node: RefCounted) -> bool:
	return survival_rules_version >= 3 and node != null and node.node_type == RouteNode.NodeType.RECRUIT and node.preview_data.get("rescue", false)


func has_skill_reward() -> bool:
	if campaign != null: return not completed_battles.is_empty() and completed_battles.back().get("room_type", -1) != RouteNode.NodeType.BOSS_BATTLE
	return current_room_index >= 0 and current_room_index < 3


func select_route_node(node_id: String) -> bool:
	return _select_route_node(node_id, null)


func select_route_node_with_rations(node_id: String, fed_ids: Array[String]) -> bool:
	return _select_route_node(node_id, fed_ids)


func start_ration_transaction(node_id: String) -> bool:
	if not _ration_pending_target.is_empty() or not can_select_route_node(node_id) or supply.food >= route_food_cost() or supply.food < 0: return false
	_ration_pending_target = node_id
	return true


func cancel_ration_transaction(node_id: String) -> void:
	if _ration_pending_target == node_id: _ration_pending_target = ""


func can_select_route_node(node_id: String) -> bool:
	return run_outcome == "IN_PROGRESS" and run_phase == RunPhase.ROUTE_SELECTION and route_graph != null and not living_members().is_empty() and route_graph.validate().is_empty() and available_route_ids().has(node_id) and not visited_node_ids.has(node_id)


func available_route_ids() -> Array[String]:
	var ids := route_graph.get_available_node_ids()
	if not uses_integration_adventure(): return ids
	var living := living_members().size()
	return ids.filter(func(id: String) -> bool: return living >= int(route_graph.get_node(id).preview_data.get("minimum_party", 1)))


func _select_route_node(node_id: String, fed_ids: Variant) -> bool:
	if not can_select_route_node(node_id): return false
	if not _ration_pending_target.is_empty() and (node_id != _ration_pending_target or fed_ids == null): return false
	var node := route_graph.get_node(node_id)
	if node == null:
		return false
	var next_phase: RunPhase
	match node.node_type:
		RouteNode.NodeType.BATTLE, RouteNode.NodeType.ELITE_BATTLE, RouteNode.NodeType.BOSS_BATTLE:
			next_phase = RunPhase.ENTERING_BATTLE
		RouteNode.NodeType.REST:
			next_phase = RunPhase.REST_NODE
		RouteNode.NodeType.CARD_REWARD:
			next_phase = RunPhase.CARD_REWARD
		RouteNode.NodeType.TRAIT_REWARD:
			next_phase = RunPhase.TRAIT_REWARD
		RouteNode.NodeType.RECRUIT:
			next_phase = RunPhase.ENTERING_BATTLE if is_rescue_node(node) else RunPhase.RECRUITMENT
		RouteNode.NodeType.EVENT, RouteNode.NodeType.SHOP:
			next_phase = RunPhase.REST_NODE
		_:
			return false
	if not can_transition_to(next_phase): return false
	var payment: Dictionary = {}
	if RouteProfile.uses_dungeon(route_profile):
		payment = _ration_payment(node_id, fed_ids)
		if payment.is_empty() or not supply.commit_move(payment): return false
	if not route_graph.select_node(node_id):
		if not payment.is_empty(): supply.rollback_move(payment)
		return false
	for change: Dictionary in payment.get("member_changes", []):
		for member: Member in living_members():
			if member.run_member_id == change.run_member_id:
				member.hunger = change.hunger_after
				member.current_stress = change.stress_after
	if ChapterConfig.is_battle(node.node_type) or is_rescue_node(node):
		current_room_index = completed_battles.size() if campaign != null else ([0, 2, 4, 7].find(node.layer_index) if route_profile == RouteProfile.ROUTE_PROFILE_DUNGEON_V3 else node.layer_index >> 1)
	if campaign != null: campaign.current().status = "BOSS" if node.node_type == RouteNode.NodeType.BOSS_BATTLE else "ROOM"
	_ration_pending_target = ""
	return transition_to(next_phase)


func _ration_payment(node_id: String, assigned: Variant) -> Dictionary:
	if not supply.valid(): return {}
	var initial := completed_node_ids.is_empty()
	var members := living_members()
	var serving := food_per_member()
	var needed := route_food_cost()
	var fed_count := mini(members.size(), floori(float(supply.food) / serving)) if not initial else 0
	var fed: Array[String] = []
	if initial:
		if assigned != null and not assigned.is_empty(): return {}
	elif assigned == null:
		if supply.food < needed: return {}
		fed = active_party_member_ids
	else: fed.assign(assigned)
	var known: Dictionary = {}
	for id: String in fed:
		if known.has(id) or not active_party_member_ids.has(id): return {}
		known[id] = true
	if fed.size() != fed_count: return {}
	var changes: Array[Dictionary] = []
	for member: Member in members:
		if member.hunger < 0 or member.current_stress < 0 or member.current_stress > Survival.MAX_STRESS: return {}
		var receives := fed.has(member.run_member_id)
		changes.append({"run_member_id": member.run_member_id, "fed": receives,
			"hunger_before": member.hunger, "hunger_after": member.hunger if initial else (maxi(0, member.hunger - Survival.FED_HUNGER_RECOVERY) if receives else member.hunger + Survival.HUNGER_GAIN),
			"stress_before": member.current_stress, "stress_after": member.current_stress if initial or receives else mini(Survival.MAX_STRESS, member.current_stress + Survival.HUNGER_STRESS)})
	var origin: String = "START" if initial else completed_node_ids.back()
	return {"receipt_id": "MOVE:%s:%s" % [origin, node_id], "from_node_id": origin, "to_node_id": node_id,
		"food_before": supply.food, "food_after": supply.food - fed_count * serving, "required": needed,
		"shortage": supply.food < needed, "fed_member_ids": fed, "member_changes": changes}


func complete_route_node(details: Dictionary = {}) -> bool:
	if route_graph == null or not ResultData.is_plain(details):
		return false
	var node := route_graph.get_node(current_node_id)
	if node == null:
		return false
	var expected_phase: int = {
		RouteNode.NodeType.BATTLE: RunPhase.BATTLE_RESULT,
		RouteNode.NodeType.ELITE_BATTLE: RunPhase.BATTLE_RESULT,
		RouteNode.NodeType.BOSS_BATTLE: RunPhase.BATTLE_RESULT,
		RouteNode.NodeType.REST: RunPhase.REST_NODE,
		RouteNode.NodeType.CARD_REWARD: RunPhase.CARD_REWARD,
		RouteNode.NodeType.TRAIT_REWARD: RunPhase.TRAIT_REWARD,
		RouteNode.NodeType.RECRUIT: RunPhase.RECRUITMENT,
		RouteNode.NodeType.EVENT: RunPhase.REST_NODE,
		RouteNode.NodeType.SHOP: RunPhase.REST_NODE,
	}.get(node.node_type, -1)
	if run_phase != expected_phase:
		return false
	if RouteProfile.uses_dungeon(route_profile) and not _room_result_committed(node): return false
	if not route_graph.complete_current_node():
		return false
	node_history.append({
		"node_id": node.node_id, "node_type": node.node_type,
		"layer_index": node.layer_index, "lane_index": node.lane_index,
		"payload_id": node.payload_id, "display_name": node.display_name,
		"details": details.duplicate(true),
	})
	if campaign != null: campaign.current().status = "MAP"
	return true


func _room_result_committed(node: RouteNode) -> bool:
	if is_rescue_node(node):
		return completed_battles.size() == current_room_index + 1 and completed_battles.back().get("node_id", "") == node.node_id and recruitment_history.any(func(row: Dictionary) -> bool: return row.get("node_id") == node.node_id)
	if ChapterConfig.is_battle(node.node_type):
		return completed_battles.size() == current_room_index + 1 and completed_battles.back().get("node_id", "") == node.node_id
	var history: Array = []
	match node.node_type:
		RouteNode.NodeType.REST: history = rest_history
		RouteNode.NodeType.RECRUIT: history = recruitment_history
		RouteNode.NodeType.CARD_REWARD: history = card_reward_history
		RouteNode.NodeType.TRAIT_REWARD: history = trait_reward_history
		RouteNode.NodeType.EVENT: history = event_history
		RouteNode.NodeType.SHOP: history = shop_visit_history
	return history.any(func(row: Dictionary) -> bool: return row.get("node_id", "") == node.node_id)


func record_flee(member_id: String, hp: int, stress: int) -> bool:
	if survival_rules_version < 2 or stress != 6 or hp < 1: return false
	for member: Member in party_members:
		if member.run_member_id != member_id: continue
		if not member.is_alive or not member.is_active or hp > int(member.stats_snapshot.max_hp): return false
		member.current_hp = hp
		member.current_stress = stress
		member.is_active = false
		member.departure_reason = "FLED"
		flee_history.append({"run_member_id": member_id, "template_id": member.template_id, "node_id": current_node_id, "chapter": campaign.current_chapter if campaign != null else 1, "hp": hp, "stress": stress})
		return true
	return false


func battle_members() -> Array[Member]:
	var result: Array[Member] = living_members()
	for member: Member in party_members:
		if member.departure_reason == "FLED" and flee_history.any(func(row: Dictionary) -> bool: return row.run_member_id == member.run_member_id and row.node_id == current_node_id): result.append(member)
	return result


func living_members() -> Array[Member]:
	var living: Array[Member] = []
	for member: Member in party_members:
		if member != null and member.is_active and member.is_alive and member.current_hp > 0:
			living.append(member)
	return living


func has_recruit_capacity() -> bool:
	return living_members().size() < MAX_LIVING_MEMBERS


func allocate_member_id() -> String:
	var known: Dictionary = {}
	for member: Member in party_members: known[member.run_member_id] = true
	while known.has("RUN_DOG_%d" % _next_member_number): _next_member_number += 1
	var id := "RUN_DOG_%d" % _next_member_number
	_next_member_number += 1
	return id


func export_data() -> Dictionary:
	var members: Array[Dictionary] = []
	for member: Member in party_members:
		members.append(member.export_data())
	var snapshot: Dictionary = {
		"run_seed": run_seed,
		"run_id": run_id, "individual_run_token": individual_run_token,
		"route_profile": route_profile,
		"reward_offer_mode": reward_offer_mode,
		"current_room_index": current_room_index,
		"run_phase": run_phase,
		"run_outcome": run_outcome, "current_floor_index": reached_floor_index(),
		"recruit_opportunities": recruit_opportunities.duplicate(true), "active_recruitment_source": active_recruitment_source,
		"flee_history": flee_history.duplicate(true), "survival_rules_version": survival_rules_version,
		"supply_state": supply.export_data(),
		"event_offer_history": event_offer_history.duplicate(true), "event_history": event_history.duplicate(true),
		"shop_inventories": shop_inventories.duplicate(true), "shop_purchase_history": shop_purchase_history.duplicate(true), "shop_visit_history": shop_visit_history.duplicate(true),
		"party_members": members,
		"route_definition": route_definition.export_data() if route_definition != null else {},
		"completed_battles": completed_battles.duplicate(true),
		"selected_rewards": selected_rewards.duplicate(true),
		"run_diagnostics": run_diagnostics.duplicate(true),
		"debug_assisted": debug_assisted, "debug_clear_count": debug_clear_count,
		"debug_enemies_cleared_total": debug_enemies_cleared_total,
		"route_graph": route_graph.export_data() if route_graph != null else {},
		"current_node_id": current_node_id,
		"visited_node_ids": visited_node_ids,
		"completed_node_ids": completed_node_ids,
		"node_history": node_history.duplicate(true),
		"run_deck_state": run_deck_state.export_data() if run_deck_state != null else {},
		"card_reward_history": card_reward_history.duplicate(true),
		"card_offer_history": card_offer_history.duplicate(true),
		"trait_reward_history": trait_reward_history.duplicate(true),
		"trait_offer_history": trait_offer_history.duplicate(true),
		"rest_history": rest_history.duplicate(true),
		"active_party_member_ids": active_party_member_ids,
		"recruitment_history": recruitment_history.duplicate(true),
		"recruit_offer_history": recruit_offer_history.duplicate(true),
		"death_history": death_history.duplicate(true),
	}
	if campaign != null:
		snapshot["campaign"] = campaign.export_data()
		snapshot["campaign_rooms"] = campaign.all_rooms()
		snapshot["all_visited_node_ids"] = campaign.visited_ids()
		snapshot["all_completed_node_ids"] = campaign.visited_ids(true)
	if not _content_snapshot.is_empty(): snapshot["content_snapshot"] = content_snapshot()
	return snapshot


func record_campaign_clue() -> bool:
	if campaign == null or campaign.clues.has(current_node_id): return false
	var node := route_graph.get_node(current_node_id)
	if node == null or node.node_type != RouteNode.NodeType.EVENT: return false
	for row: Dictionary in event_history:
		if row.node_id == current_node_id and row.get("type") == "EVENT" and row.get("choice_id") == "CAMPAIGN_CLUE":
			campaign.clues[current_node_id] = {"chapter_index": campaign.current_chapter, "node_id": current_node_id, "event_seed": row.event_seed, "choice_id": row.choice_id}
			return true
	return false

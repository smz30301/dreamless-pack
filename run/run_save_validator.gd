extends RefCounted

const Snapshot = preload("res://run/campaign_save_snapshot.gd")
const Fields = preload("res://run/run_save_fields.gd")
const Codec = preload("res://run/run_save_value_codec.gd")
const State = preload("res://run/run_state.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Loadout = preload("res://characters/character_loadout.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const AdventureRoutes = preload("res://content_integration/adventure_routes.gd")
const ROOT_FIELDS: Dictionary = {"run_save_version": TYPE_INT, "campaign_schema_version": TYPE_INT,
	"campaign_id": TYPE_STRING, "run": TYPE_DICTIONARY, "controller": TYPE_DICTIONARY,
	"models": TYPE_DICTIONARY, "battle": TYPE_DICTIONARY}


static func validate(data: Variant, integrated: bool = false) -> String:
	var root_fields := ROOT_FIELDS
	if integrated and data is Dictionary and data.has("map_runtime"):
		root_fields = ROOT_FIELDS.duplicate()
		root_fields["map_runtime"] = TYPE_DICTIONARY
	var error := Fields.shape(data, root_fields, "snapshot")
	if not error.is_empty(): return error
	if data.run_save_version != Snapshot.RUN_SAVE_VERSION or data.campaign_schema_version != Snapshot.CAMPAIGN_SCHEMA_VERSION:
		return "未知存档版本；禁止覆盖或自动回退。"
	if data.campaign_id.is_empty() or data.campaign_id.length() > 128: return "Campaign 身份无效。"
	var codec := Codec.new()
	codec.validate(data)
	if not codec.error_message.is_empty(): return codec.error_message
	var checked_state: Array = []
	error = _validate_run(data.run, checked_state, integrated)
	if not error.is_empty(): return error
	if not data.run.state.individual_run_token.is_empty() and data.run.state.individual_run_token != data.campaign_id: return "个体 Run 与 Campaign 的全局身份不一致。"
	error = Fields.shape(data.controller, Fields.CONTROLLER, "controller")
	if not error.is_empty(): return error
	if data.controller.meta_run_token != data.campaign_id: return "Campaign 与 Meta 领取凭证身份不一致。"
	for key: String in ["starting_party", "started_entries"]:
		if not _array_of(data.controller[key], TYPE_DICTIONARY): return "controller." + key + " 元素类型无效。"
	if data.controller.sample_kind not in ["PLAYER_SESSION", "CONTROLLED_COMBAT_FIXTURE", "CONTROLLED_CAMPAIGN_FIXTURE", "DEBUG_ASSISTED"]:
		return "样本类型无效。"
	var state: RefCounted = checked_state[0]
	error = _models(data.models)
	if not error.is_empty(): return error
	error = preload("res://run/room_save_validator.gd").validate(data.models, state)
	if not error.is_empty(): return error
	error = preload("res://run/recruitment_save_validator.gd").validate(data, state)
	if not error.is_empty(): return error
	var selection := AdventureRoutes.current_battle(state) if integrated else {}
	if state.run_phase == State.RunPhase.IN_BATTLE and not selection.is_empty():
		return load("res://content_integration/battle_content.gd").checkpoint_error(state, selection, data.battle, data.get("map_runtime", {}))
	if data.has("map_runtime"): return "地图机关快照只属于当前重做战斗。"
	if state.run_phase == State.RunPhase.IN_BATTLE or not data.battle.is_empty():
		return preload("res://run/battle_save_validator.gd").validate(data.battle, state)
	return ""


static func validate_run(data: Variant) -> String:
	return _validate_run(data, [])


static func _validate_run(data: Variant, checked_state: Array, integrated: bool = false) -> String:
	var error := Fields.shape(data, {"state": TYPE_DICTIONARY, "members": TYPE_ARRAY,
		"supply": TYPE_DICTIONARY, "deck": TYPE_DICTIONARY, "campaign": TYPE_DICTIONARY}, "run")
	if not error.is_empty(): return error
	for pair: Array in [["state", Fields.RUN], ["supply", Fields.SUPPLY], ["deck", Fields.DECK]]:
		error = Fields.shape(data[pair[0]], pair[1], "run." + pair[0])
		if not error.is_empty(): return error
	var values: Dictionary = data.state
	error = preload("res://data/balance/balance_data_service.gd").validate_damage_profile(values.damage_profile)
	if not error.is_empty(): return error
	if values.survival_rules_version not in [0, 1, 2, 3]: return "未知生存规则版本。"
	if values.route_profile != State.RouteProfile.ROUTE_PROFILE_CAMPAIGN_V4: return "活动存档只支持正式 V4 Campaign。"
	if values.run_id.is_empty() or values._reward_offer_mode not in State.OfferMode.Mode.values(): return "Run 身份或奖励模式无效。"
	if values.run_phase not in [3, 5, 7, 8, 9, 10, 11, 12, 13, 14, 15, 17]: return "RunPhase 不属于可恢复检查点。"
	if values.run_outcome not in ["IN_PROGRESS", "VICTORY", "DEFEAT", "RETREATED", "ABANDONED"]: return "Run 结果无效。"
	var terminal_phases := {"VICTORY": 7, "DEFEAT": 8, "ABANDONED": 9, "RETREATED": 10}
	if values.run_outcome == "IN_PROGRESS" and values.run_phase in [7, 8, 9]: return "终局阶段不能标记为进行中。"
	if values.run_outcome != "IN_PROGRESS" and values.run_phase != terminal_phases[values.run_outcome]: return "Run 结果与阶段不一致。"
	if values.current_room_index < 0 or values._next_member_number < 3: return "Run 战斗序号或成员编号无效。"
	if not _array_of(values._skill_pool_snapshot, TYPE_STRING): return "技能权限元素类型无效。"
	for key: String in Fields.RUN:
		if Fields.RUN[key] == TYPE_ARRAY and key != "_skill_pool_snapshot" and not _array_of(values[key], TYPE_DICTIONARY):
			return "run.state." + key + " 必须只包含历史字典。"
	for key: String in ["event_offer_history", "card_offer_history", "trait_offer_history", "recruit_offer_history"]:
		for row: Dictionary in values[key]:
			if not row.get("node_id") is String or not row.get("plan") is Dictionary: return key + " 缺少房间或候选计划。"
			var model_name: String = {"event_offer_history": "event_model", "card_offer_history": "card_reward_model", "trait_offer_history": "trait_reward_model", "recruit_offer_history": "recruitment_model"}[key]
			error = preload("res://run/room_save_validator.gd")._plan(row.plan, model_name)
			if not error.is_empty(): return key + ": " + error
	for key: String in Fields.SUPPLY:
		if Fields.SUPPLY[key] == TYPE_INT and data.supply[key] < 0: return "补给字段不能为负：" + key
		if Fields.SUPPLY[key] == TYPE_ARRAY and not _array_of(data.supply[key], TYPE_DICTIONARY): return "补给历史元素无效。"
	for key: Variant in data.supply.receipts:
		if not key is String or key.is_empty() or data.supply.receipts[key] != true: return "补给事务凭证无效。"
	for key: String in Fields.DECK:
		if Fields.DECK[key] == TYPE_ARRAY and not _array_of(data.deck[key], TYPE_STRING): return "牌库定义元素无效。"
	if data.deck.max_copy_per_card != 3: return "牌库数量约束无效。"
	if data.members.size() < 2 or data.members.size() > 256: return "成员档案数量无效。"
	var member_ids: Dictionary = {}
	var persistent_ids: Dictionary = {}
	var active := 0
	for member: Variant in data.members:
		error = Fields.shape(member, Fields.MEMBER, "member")
		if not error.is_empty(): return error
		if member.run_member_id.is_empty() or member_ids.has(member.run_member_id): return "成员 ID 为空或重复。"
		member_ids[member.run_member_id] = true
		error = preload("res://run/run_injury_state.gd").validate(member.injuries)
		if not error.is_empty(): return error
		if not _array_of(member.injury_battle_ids, TYPE_STRING) or not _array_of(member.injury_history, TYPE_DICTIONARY): return "伤势历史类型无效。"
		if values.survival_rules_version == 0 and (not member.injuries.is_empty() or not member.injury_battle_ids.is_empty()): return "旧规则存档不能携带伤势。"
		var template := Normal.get_character(member.template_id)
		if template == null or member.character_kind != 0: return "成员不属于正式 NORMAL 模板。"
		if not member.stats_snapshot.get("max_hp") is int or member.current_hp < 0 or member.current_hp > int(member.stats_snapshot.max_hp) or member.is_alive != (member.current_hp > 0): return "成员 HP 与存活标记不一致。"
		if member.current_stress < 0 or member.current_stress > 6 or member.hunger < 0: return "成员压力或饥饿超出范围。"
		if member.departure_reason not in ["", "DISMISSED", "FLED"] or (not member.departure_reason.is_empty() and member.is_active): return "成员离队状态无效。"
		if not member.persistent_dog_id.is_empty():
			var dog_error := preload("res://meta/persistent_dog_record.gd").validate(member.persistent_dog_snapshot)
			if not dog_error.is_empty(): return dog_error
			var dog: Dictionary = member.persistent_dog_snapshot
			if dog.persistent_dog_id != member.persistent_dog_id or dog.breed_template_id != member.template_id or dog.base_stats != member.stats_snapshot or dog.display_name != member.display_name: return "成员与永久个体快照不一致。"
			if persistent_ids.has(member.persistent_dog_id): return "同一个永久个体在本 Run 出现多次。"
			persistent_ids[member.persistent_dog_id] = true
		elif not member.persistent_dog_snapshot.is_empty(): return "旧模板成员不能携带个体快照。"
		if not _array_of(member.active_skill_ids, TYPE_STRING) or member.active_skill_ids.size() != 3: return "成员技能槽无效。"
		var ids: Array[String] = []; ids.assign(member.active_skill_ids)
		var traits: Array[String] = []
		if not member.trait_id.is_empty(): traits.append(member.trait_id)
		error = Loadout.validate_loadout(template.character_kind, ids, traits)
		if not error.is_empty(): return error
		if member.persistent_dog_id.is_empty() and member.stats_snapshot != {"max_hp": template.stats.max_hp, "attack_power": template.stats.attack_power,
			"agility": template.stats.agility, "spell_power": template.stats.spell_power, "composure": template.stats.composure}: return "成员基础模板快照不一致。"
		active += 1 if member.is_active and member.is_alive else 0
	if not persistent_ids.is_empty() and (values.individual_run_token.is_empty() or persistent_ids.size() != data.members.size()): return "正式个体 Run 缺少全局身份或混入旧模板成员。"
	if active > State.MAX_LIVING_MEMBERS: return "活动队伍超过四人。"
	if active == 0 and values.run_outcome == "IN_PROGRESS": return "进行中的冒险缺少活动成员。"
	var fled: Dictionary = {}
	for row: Dictionary in values.flee_history:
		error = Fields.shape(row, {"run_member_id": TYPE_STRING, "template_id": TYPE_STRING, "node_id": TYPE_STRING, "chapter": TYPE_INT, "hp": TYPE_INT, "stress": TYPE_INT}, "flee_history")
		if not error.is_empty(): return error
		if not member_ids.has(row.run_member_id) or fled.has(row.run_member_id) or row.node_id.is_empty() or row.chapter < 1 or row.chapter > 4 or row.stress != 6 or row.hp < 1: return "逃跑历史无效或重复。"
		fled[row.run_member_id] = row
	for member: Dictionary in data.members:
		if member.departure_reason == "FLED":
			if values.survival_rules_version < 2 or not member.is_alive or member.current_stress != 6 or not fled.has(member.run_member_id): return "逃跑成员缺少合法崩溃历史。"
		elif fled.has(member.run_member_id): return "逃跑记录与成员状态不一致。"
	error = _campaign(data.campaign, values.run_seed, integrated)
	if not error.is_empty(): return error
	var state := Snapshot.restore_run_unchecked(data)
	error = state.run_deck_state.validate()
	if not error.is_empty(): return error
	for chapter: RefCounted in state.campaign.chapters.values():
		error = chapter.graph.validate()
		if not error.is_empty(): return "章节地图：" + error
	var access: Dictionary = state.content_snapshot()
	if not access.is_empty():
		for kind: String in ["skills", "traits", "cards"]:
			if not State.ContentAccess.valid_ids(kind, access.get(kind)): return "内容权限快照无效：" + kind
		if not State.BuildValidation.errors(access.get("build"), access).is_empty(): return "开局 Build 快照无效。"
		if state.skill_pool_source != "META_RESEARCH" or state.skill_pool_snapshot() != access.skills: return "技能权限来源不一致。"
		if not data.deck._uses_build or data.deck._allowed_cards != access.cards or data.deck.initial_card_ids != access.build.starting_deck_config: return "牌库与构筑权限不一致。"
		for member: RefCounted in state.party_members:
			for id: String in member.active_skill_ids:
				if not id.is_empty() and not access.skills.has(id): return "成员包含未授权技能。"
			if not member.trait_id.is_empty() and not access.traits.has(member.trait_id): return "成员包含未授权 Trait。"
	elif state.skill_pool_source != State.LEGACY_PROGRESSION_FIXTURE: return "缺少正式内容权限快照。"
	for node_id: Variant in values.shop_inventories:
		if not node_id is String or not state.campaign.all_rooms().has(node_id) or not values.shop_inventories[node_id] is Dictionary: return "商店库存房间无效。"
		var inventory: Dictionary = values.shop_inventories[node_id]
		var products: Array = preload("res://run/run_shop_model.gd").new(state).definitions()
		if inventory.size() != products.size(): return "商店库存项目无效。"
		for product: Dictionary in products:
			if not inventory.get(product.id) is int or inventory[product.id] < 0 or inventory[product.id] > product.stock: return "商店库存数量无效。"
	checked_state.append(state)
	return ""


static func _campaign(data: Dictionary, seed_value: int, integrated: bool) -> String:
	var error := Fields.shape(data, {"state": TYPE_DICTIONARY, "chapters": TYPE_DICTIONARY}, "campaign")
	if not error.is_empty(): return error
	error = Fields.shape(data.state, Fields.CAMPAIGN, "campaign.state")
	if not error.is_empty(): return error
	var index: int = data.state.current_chapter
	if index < 1 or index > 4 or data.state.run_seed != seed_value or not data.chapters.has(str(index)): return "当前章节或种子无效。"
	if not _array_of(data.state.completed_chapters, TYPE_INT): return "完成章节类型无效。"
	var previous := 0
	for completed: int in data.state.completed_chapters:
		if completed != previous + 1 or completed > index: return "完成章节顺序无效。"
		previous = completed
	if data.chapters.size() != index or data.state.secret_entered != (index == 4): return "章节缓存或隐藏章节状态无效。"
	var event_ids := {}
	for key: Variant in data.chapters:
		if not key is String or not key.is_valid_int() or str(int(key)) != key or int(key) < 1 or int(key) > index: return "章节缓存键无效。"
		var row: Variant = data.chapters[key]
		error = Fields.shape(row, {"state": TYPE_DICTIONARY, "graph": TYPE_DICTIONARY}, "chapter." + key)
		if not error.is_empty(): return error
		error = Fields.shape(row.state, Fields.CHAPTER, "chapter.state")
		if not error.is_empty(): return error
		if row.state.chapter_index != int(key): return "章节身份不一致。"
		error = Fields.shape(row.graph, {"state": TYPE_DICTIONARY, "nodes": TYPE_DICTIONARY}, "graph")
		if not error.is_empty(): return error
		error = Fields.shape(row.graph.state, Fields.GRAPH, "graph.state")
		if not error.is_empty(): return error
		var graph: Dictionary = row.graph.state
		if graph.run_seed != seed_value or graph.route_profile != 3 or graph.diagnostics.get("chapter_index") != int(key): return "章节图版本或身份无效。"
		var profile: Variant = graph.diagnostics.get("adventure_profile", "")
		if profile != (AdventureRoutes.PROFILE if integrated else ""): return "整合冒险和正式战役存档目录不匹配。"
		for ids: Variant in [graph.visited_node_ids, graph.completed_node_ids]:
			if not _array_of(ids, TYPE_STRING): return "章节访问列表元素无效。"
		for layer: Variant in graph.layers:
			if not _array_of(layer, TYPE_STRING): return "章节层节点元素无效。"
		for id: Variant in row.graph.nodes:
			if not id is String: return "节点键类型无效。"
			var node: Variant = row.graph.nodes[id]
			error = Fields.shape(node, Fields.NODE, "node." + id)
			if not error.is_empty(): return error
			if node.node_type < 0 or node.node_type > 8: return "房间类型无效。"
			if not _array_of(node.next_node_ids, TYPE_STRING) or not _array_of(node.incoming_node_ids, TYPE_STRING): return "房间连线元素无效。"
			if integrated and node.node_type == State.RouteNode.NodeType.EVENT:
				var event_id: Variant = node.preview_data.get("adventure_event_id")
				if not event_id is String or event_ids.has(event_id): return "独立冒险事件已重复或缺少身份。"
				event_ids[event_id] = true
	return ""


static func _models(data: Dictionary) -> String:
	if data.size() != Fields.MODELS.size(): return "房间模型集合不完整。"
	var shapes: Dictionary = _model_shapes()
	for name: String in Fields.MODELS:
		var fields: Dictionary = shapes[name]
		var error := Fields.shape(data.get(name), fields, "models." + name)
		if not error.is_empty(): return error
		for key: String in fields:
			if fields[key] == TYPE_ARRAY and not _array_of(data[name][key], TYPE_STRING if key in ["selected_ids", "_origin"] else TYPE_DICTIONARY): return "房间模型数组元素无效。"
	return ""


static func _array_of(value: Variant, kind: int) -> bool:
	if not value is Array: return false
	for item: Variant in value:
		if typeof(item) != kind: return false
	return true


static var _model_shape_key: String = ""
static var _model_shape_cache: Dictionary = {}


static func _model_shapes() -> Dictionary:
	# Keep only immutable field types; changes to allowlists or loaded scripts invalidate them.
	var signatures: Array = [hash(Fields.MODELS)]
	for script: Script in [
		preload("res://run/run_reward_model.gd"),
		preload("res://run/run_card_reward_model.gd"),
		preload("res://run/run_trait_reward_model.gd"),
		preload("res://run/run_recruitment_model.gd"),
		preload("res://run/run_rest_model.gd"),
		preload("res://run/run_event_model.gd"),
		preload("res://run/run_shop_model.gd"),
		preload("res://run/run_ration_model.gd"),
		preload("res://run/run_state.gd"),
	]:
		signatures.append(script.get_source_code().sha256_text())
	var key: String = JSON.stringify(signatures)
	if key == _model_shape_key: return _model_shape_cache
	var state := State.new()
	var models: Dictionary = {
		"reward_model": preload("res://run/run_reward_model.gd").new(state, Skills.SKILLS.values()),
		"card_reward_model": preload("res://run/run_card_reward_model.gd").new(state),
		"trait_reward_model": preload("res://run/run_trait_reward_model.gd").new(state),
		"recruitment_model": preload("res://run/run_recruitment_model.gd").new(state),
		"rest_model": preload("res://run/run_rest_model.gd").new(state),
		"event_model": preload("res://run/run_event_model.gd").new(state),
		"shop_model": preload("res://run/run_shop_model.gd").new(state),
		"ration_model": preload("res://run/run_ration_model.gd").new(state),
	}
	var shapes: Dictionary = {}
	for name: String in Fields.MODELS:
		var fields: Dictionary = {}
		for field: String in Fields.MODELS[name]: fields[field] = typeof(models[name].get(field))
		fields.make_read_only()
		shapes[name] = fields
	shapes.make_read_only()
	_model_shape_key = key
	_model_shape_cache = shapes
	return shapes

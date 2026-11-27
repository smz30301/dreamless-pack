extends RefCounted

const State = preload("res://run/run_state.gd")
const Seeds = preload("res://run/run_seed.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const DogRecord = preload("res://meta/persistent_dog_record.gd")
const Loadout = preload("res://characters/character_loadout.gd")
const Encounters = preload("res://encounters/encounter_manager.gd")
const Cards = preload("res://cards/card_catalog.gd")
const CampaignEncounters = preload("res://run/campaign_encounter_catalog.gd")
const MechanicDefinition = preload("res://combat/boss_encounter_definition.gd")

var battlefield_id: String = ""
var encounter_id: String = ""
var seed: int = 0
var player_party_entries: Array[Dictionary] = []
var debug_tools_enabled: bool = false
var deck_definition_ids: Array[String] = []
var require_run_deck: bool = false
var content_access: Dictionary = {}
var encounter_override: Resource
var mechanic_config: Dictionary = {}
var rescue_context: Dictionary = {}
var damage_profile: Dictionary = {}
var layout_snapshot: Dictionary = {}


static func from_state(state: State) -> RefCounted:
	var setup := new()
	setup.damage_profile = state.damage_profile.duplicate(true)
	setup.seed = Seeds.battle_seed(state.run_seed, state.current_room_index)
	setup.encounter_id = state.current_encounter_id()
	setup.require_run_deck = true
	setup.content_access = state.content_snapshot()
	if state.campaign != null:
		var node := state.route_graph.get_node(state.current_node_id)
		setup.seed = Seeds.campaign_domain_seed("BATTLE", state.run_seed, state.campaign.current_chapter, state.current_node_id)
		if not node.preview_data.has("reworked_selection"):
			setup.mechanic_config = MechanicDefinition.for_room(state.campaign.current_chapter, node.node_type, int(node.preview_data.boss_seed), node.node_id)
			setup.encounter_override = CampaignEncounters.prepare(setup.encounter_id, str(node.preview_data.battlefield_id), setup.mechanic_config)
	if state.route_graph != null and state.is_rescue_node(state.route_graph.get_node(state.current_node_id)):
		var opportunities := preload("res://run/recruitment_opportunity_model.gd")
		var opportunity: Dictionary = opportunities.current(state)
		var plan: Dictionary = opportunities.ensure_candidates(state, opportunity)
		opportunity.started = true
		var template_id: String = plan.candidates[0].template_id if not plan.get("candidates", []).is_empty() else "DOG_A"
		setup.rescue_context = {"source_id": opportunity.source_id, "template_id": template_id, "objective": "DEFEAT_GUARDS", "target_hex": Vector2i.ZERO, "guard_ids": [], "completed": false, "succeeded": false}
	if state.run_deck_state != null:
		setup.deck_definition_ids.assign(state.run_deck_state.card_definition_ids)
	var encounter := setup.get_encounter()
	setup.battlefield_id = encounter.battlefield_id if encounter != null else ""
	if state.campaign != null and state.route_graph.get_node(state.current_node_id).preview_data.has("battlefield_generator_version"):
		var map: Resource = preload("res://battlefields/battlefield_manager.gd").get_map(setup.battlefield_id)
		map.generator_version = state.route_graph.get_node(state.current_node_id).preview_data.battlefield_generator_version
		map.map_seed = state.route_graph.get_node(state.current_node_id).preview_data.battlefield_seed
		setup.layout_snapshot = preload("res://battlefields/battlefield_layout_snapshot.gd").capture(map)
	for member: State.Member in state.living_members():
		setup.player_party_entries.append({
			"run_member_id": member.run_member_id, "template_id": member.template_id,
			"current_hp": member.current_hp, "current_stress": member.current_stress,
			"active_skill_ids": member.active_skill_ids.duplicate(), "trait_id": member.trait_id,
		})
		if not member.persistent_dog_id.is_empty():
			setup.player_party_entries.back()["persistent_dog_id"] = member.persistent_dog_id
			setup.player_party_entries.back()["persistent_dog_snapshot"] = member.persistent_dog_snapshot.duplicate(true)
		if state.survival_rules_version >= 1:
			setup.player_party_entries.back()["injuries"] = member.injuries.duplicate(true)
			setup.player_party_entries.back()["mental_rules_enabled"] = state.survival_rules_version >= 2
	return setup


func get_encounter() -> Resource:
	if encounter_override != null: return encounter_override if encounter_override.encounter_id == encounter_id else null
	for definition: Resource in Encounters.ENCOUNTERS:
		if definition.encounter_id == encounter_id: return definition
	return null


func validate() -> String:
	if not layout_snapshot.is_empty():
		var map_error := preload("res://battlefields/battlefield_layout_snapshot.gd").validate(layout_snapshot)
		if not map_error.is_empty(): return map_error
		if layout_snapshot.layout_id != battlefield_id: return "布局快照与战场身份不一致。"
	if not damage_profile.is_empty():
		var error := preload("res://data/balance/balance_data_service.gd").validate_damage_profile(damage_profile)
		if not error.is_empty(): return error
	var mechanic_error := MechanicDefinition.validate(mechanic_config)
	if not mechanic_error.is_empty(): return mechanic_error
	var encounter := get_encounter()
	if encounter == null or encounter.battlefield_id != battlefield_id:
		return "战斗配置中的遭遇或战场 ID 无效。"
	if require_run_deck and deck_definition_ids.is_empty():
		return "Run 战斗配置缺少共享牌库定义。"
	var card_counts: Dictionary = {}
	for id: String in deck_definition_ids:
		if not content_access.is_empty() and not content_access.cards.has(id): return "战斗牌库包含本局未解锁卡牌。"
		if not Cards.is_playable(Cards.get_card(id)):
			return "战斗牌库包含未知或测试卡牌：" + id
		card_counts[id] = int(card_counts.get(id, 0)) + 1
		if card_counts[id] > 3:
			return "战斗牌库中单张卡牌不能超过三份：" + id
	if player_party_entries.is_empty() or player_party_entries.size() > State.MAX_LIVING_MEMBERS:
		return "每场战斗必须有一至四个存活成员。"
	var seen: Dictionary = {}
	for entry: Dictionary in player_party_entries:
		for key: String in ["run_member_id", "template_id", "current_hp", "current_stress", "active_skill_ids", "trait_id"]:
			if not entry.has(key): return "战斗成员缺少字段：" + key
		if not entry.run_member_id is String or entry.run_member_id.is_empty() or seen.has(entry.run_member_id):
			return "战斗成员 ID 为空或重复。"
		seen[entry.run_member_id] = true
		if entry.has("injuries"):
			var injury_error := preload("res://run/run_injury_state.gd").validate(entry.injuries)
			if not injury_error.is_empty(): return injury_error
		if not entry.template_id is String or not entry.trait_id is String:
			return "战斗成员模板或特质类型无效。"
		var definition: Resource = Normal.get_character(entry.template_id)
		if entry.has("persistent_dog_snapshot"):
			if not entry.persistent_dog_snapshot is Dictionary: return "战斗个体快照无效。"
			var dog_error := DogRecord.validate(entry.persistent_dog_snapshot)
			if not dog_error.is_empty(): return dog_error
			if entry.persistent_dog_snapshot.life_status != "ALIVE": return "死亡或失踪个体不能进入新战斗。"
			if entry.get("persistent_dog_id") != entry.persistent_dog_snapshot.persistent_dog_id or entry.template_id != entry.persistent_dog_snapshot.breed_template_id: return "战斗个体身份与模板不一致。"
			definition = DogRecord.character(entry.persistent_dog_snapshot)
		elif content_access.has("individual_dogs"): return "正式个体战斗缺少永久身份。"
		if definition == null or not entry.current_hp is int or entry.current_hp < 1 or entry.current_hp > definition.max_hp:
			return "战斗成员模板或当前生命无效。"
		if not entry.current_stress is int or entry.current_stress < 0 or entry.current_stress > 6:
			return "战斗成员压力超出范围。"
		if not entry.active_skill_ids is Array or entry.active_skill_ids.size() != 3:
			return "战斗成员必须使用三个技能槽。"
		var ids: Array[String] = []
		for value: Variant in entry.active_skill_ids:
			if not value is String: return "技能 ID 必须是字符串。"
			if not content_access.is_empty() and not value.is_empty() and not content_access.skills.has(value): return "战斗包含本局未解锁技能。"
			ids.append(value)
		if not content_access.is_empty() and not entry.trait_id.is_empty() and not content_access.traits.has(entry.trait_id): return "战斗包含本局未解锁特质。"
		var traits: Array[String] = []
		if not entry.trait_id.is_empty(): traits.append(entry.trait_id)
		var error := Loadout.validate_loadout(definition.character_kind, ids, traits)
		if not error.is_empty(): return error
	return ""


func export_data() -> Dictionary:
	return {
		"battlefield_id": battlefield_id, "encounter_id": encounter_id, "seed": seed,
		"player_party_entries": player_party_entries.duplicate(true), "debug_tools_enabled": debug_tools_enabled,
		"deck_definition_ids": deck_definition_ids.duplicate(), "require_run_deck": require_run_deck,
	}

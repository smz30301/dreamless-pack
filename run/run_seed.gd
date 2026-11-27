extends RefCounted

const MODULUS: int = 2147483647


static func route_seed(run_seed: int) -> int:
	return _derive("ROUTE", run_seed, -1, "", 0)


static func battle_seed(run_seed: int, room_index: int) -> int:
	return _derive("BATTLE", run_seed, room_index, "", 0)


static func reward_seed(run_seed: int, room_index: int, run_member_id: String, generation_count: int) -> int:
	return _derive("REWARD", run_seed, room_index, run_member_id, generation_count)


static func skill_reward_seed(run_seed: int, room_index: int, run_member_id: String, generation_count: int) -> int:
	return reward_seed(run_seed, room_index, run_member_id, generation_count)


static func route_graph_seed(run_seed: int) -> int:
	return _derive("ROUTE_GRAPH", run_seed, -1, "", 0)


static func card_reward_seed(run_seed: int, node_id: String, generation_count: int) -> int:
	return _derive("CARD_REWARD", run_seed, -1, node_id, generation_count)


static func trait_reward_seed(run_seed: int, node_id: String, run_member_id: String, generation_count: int) -> int:
	return _derive("TRAIT_REWARD", run_seed, -1, node_id + "|" + run_member_id, generation_count)


static func recruit_offer_seed(run_seed: int, node_id: String, generation_count: int) -> int:
	return _derive("RECRUIT_OFFER", run_seed, -1, node_id, generation_count)


static func dungeon_room_seed(run_seed: int, node_id: String) -> int:
	return _derive("DUNGEON_ROOM", run_seed, -1, node_id, 0)


static func event_seed(run_seed: int, node_id: String) -> int:
	return _derive("RUN_EVENT", run_seed, -1, node_id, 0)


static func chapter_seed(run_seed: int, chapter: int) -> int:
	return _derive("CAMPAIGN_CHAPTER", run_seed, chapter, "", 0)


static func campaign_map_seed(run_seed: int, chapter: int) -> int:
	return _derive("CAMPAIGN_MAP", chapter_seed(run_seed, chapter), -1, "", 0)


static func campaign_room_seed(run_seed: int, chapter: int, node_id: String) -> int:
	return _derive("CAMPAIGN_ROOM", chapter_seed(run_seed, chapter), -1, node_id, 0)


static func campaign_domain_seed(domain: String, run_seed: int, chapter: int, node_id: String) -> int:
	return _derive("CAMPAIGN_" + domain, chapter_seed(run_seed, chapter), -1, node_id, 0)


static func _derive(domain: String, run_seed: int, room_index: int, run_member_id: String, generation_count: int) -> int:
	# 明确字节编码和取模规则，避免共享 RNG 或依赖对象实例 ID。
	var member_bytes := run_member_id.to_utf8_buffer()
	var material := "%s|%d|%d|%d:%s|%d" % [domain, run_seed, room_index, member_bytes.size(), run_member_id, generation_count]
	var value: int = 7
	for byte: int in material.to_utf8_buffer():
		value = (value * 131 + byte + 1) % MODULUS
	return value

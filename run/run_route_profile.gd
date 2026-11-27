extends RefCounted

const ROUTE_PROFILE_V1: int = 0
const ROUTE_PROFILE_RECRUITMENT_V2: int = 1
const ROUTE_PROFILE_DUNGEON_V3: int = 2
const ROUTE_PROFILE_CAMPAIGN_V4: int = 3
const RouteNode = preload("res://run/run_route_node_data.gd")


static func is_valid(profile: int) -> bool:
	return profile in [ROUTE_PROFILE_V1, ROUTE_PROFILE_RECRUITMENT_V2, ROUTE_PROFILE_DUNGEON_V3, ROUTE_PROFILE_CAMPAIGN_V4]


static func uses_dungeon(profile: int) -> bool:
	return profile in [ROUTE_PROFILE_DUNGEON_V3, ROUTE_PROFILE_CAMPAIGN_V4]


static func dungeon_floors() -> Array:
	var room = RouteNode.NodeType
	return [
		[room.BATTLE, room.BATTLE, room.BATTLE],
		[room.REST, room.RECRUIT, room.EVENT],
		[room.BATTLE, room.BATTLE, room.BATTLE],
		[room.SHOP, room.RECRUIT, room.CARD_REWARD],
		[room.BATTLE, room.BATTLE, room.BATTLE],
		[room.REST, room.RECRUIT, room.TRAIT_REWARD],
		[room.EVENT, room.SHOP, room.CARD_REWARD],
		[room.BATTLE, room.BATTLE, room.BATTLE],
	]


static func utility_pairs(profile: int) -> Array:
	if profile == ROUTE_PROFILE_V1:
		return [[RouteNode.NodeType.REST, RouteNode.NodeType.CARD_REWARD], [RouteNode.NodeType.TRAIT_REWARD, RouteNode.NodeType.REST], [RouteNode.NodeType.CARD_REWARD, RouteNode.NodeType.TRAIT_REWARD]]
	return [[RouteNode.NodeType.RECRUIT, RouteNode.NodeType.REST], [RouteNode.NodeType.RECRUIT, RouteNode.NodeType.CARD_REWARD], [RouteNode.NodeType.CARD_REWARD, RouteNode.NodeType.TRAIT_REWARD]]

extends RefCounted

const Room = preload("res://run/run_route_node_data.gd")
const STANDARD_CHAPTERS: int = 3
const SECRET_CHAPTER: int = 4
const SECRET_CLUES_REQUIRED: int = 3
const ELITE_FOOD: int = 2
const ELITE_CURRENCY: int = 3
const ENCOUNTER_POOLS: Dictionary = {
	1: ["first_contact", "iron_wall", "cursed_ground"],
	2: ["assassin_hunt", "cursed_ground", "hook_and_fang", "kill_zone"],
	3: ["nightmare_hunt", "plague_line", "cursed_shot", "mental_collapse", "dark_squad"],
	4: ["dark_company", "execution_team", "dragged_to_hell"],
}
const BOSS_ENCOUNTERS: Dictionary = {1: "iron_wall", 2: "dragged_to_hell", 3: "mental_collapse", 4: "dark_company"}
const ELITE_ENCOUNTERS: Dictionary = {1: "elite_patrol", 2: "support_battery", 3: "plague_line", 4: "execution_team"}


static func floors(chapter: int) -> Array:
	if chapter == SECRET_CHAPTER:
		return [[Room.NodeType.BATTLE, Room.NodeType.BATTLE],
			[Room.NodeType.REST, Room.NodeType.EVENT, Room.NodeType.SHOP],
			[Room.NodeType.ELITE_BATTLE, Room.NodeType.EVENT], [Room.NodeType.BOSS_BATTLE]]
	return [[Room.NodeType.BATTLE, Room.NodeType.BATTLE, Room.NodeType.BATTLE],
		[Room.NodeType.REST, Room.NodeType.RECRUIT, Room.NodeType.EVENT], [Room.NodeType.BATTLE],
		[Room.NodeType.SHOP, Room.NodeType.CARD_REWARD, Room.NodeType.TRAIT_REWARD, Room.NodeType.RECRUIT],
		[Room.NodeType.ELITE_BATTLE, Room.NodeType.EVENT, Room.NodeType.REST], [Room.NodeType.BOSS_BATTLE]]


static func valid_chapter(chapter: int) -> bool:
	return chapter >= 1 and chapter <= SECRET_CHAPTER


static func is_battle(room_type: int) -> bool:
	return room_type in [Room.NodeType.BATTLE, Room.NodeType.ELITE_BATTLE, Room.NodeType.BOSS_BATTLE]


static func room_name(room_type: int) -> String:
	return ["战斗", "营地", "卡牌奖励", "特质奖励", "招募", "事件", "商店", "精英战斗", "Boss原型"][room_type]

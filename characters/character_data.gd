extends Resource

const CharacterStatsData = preload("res://characters/character_stats_data.gd")
const CharacterLoadout = preload("res://characters/character_loadout.gd")

enum CharacterKind { NORMAL, SPECIAL }

@export var character_id: String = ""
@export var display_name: String = ""
@export var marker: String = ""
@export var character_kind: CharacterKind = CharacterKind.NORMAL
@export var stats: CharacterStatsData = CharacterStatsData.new()
@export var default_loadout: CharacterLoadout = CharacterLoadout.new()
@export var special_profile: Resource
@export var max_ap: int = 3
@export var move_range: int = 2
@export var attack_range: int = 1
@export var attack_ap_cost: int = 1

# 旧读取接口映射至同一份属性数据，不再序列化独立旧字段。
var max_hp: int:
	get: return stats.max_hp
var speed: int:
	get: return stats.agility
var attack_damage: int:
	get: return stats.attack_power


func get_speed() -> int:
	return stats.agility

extends Resource

enum EnemyRole { GRUNT, TANK, ASSASSIN, DEBUFFER, BUFFER, MENTAL_CONTROLLER, POSITION_CONTROLLER, AOE_DEBUFFER, MARKSMAN }
const ROLE_NAMES := ["步兵", "坦克", "刺客", "减益法师", "增益法师", "精神控制", "位置控制", "范围削弱", "远程威胁"]
@export var ecology_id: String = ""
@export var enemy_id: String = "grunt"
@export var display_name: String = "步兵"
@export var role: EnemyRole = EnemyRole.GRUNT
@export var marker: String = "G"
@export var max_hp: int = 8
@export var speed: int = 5
@export var move_range: int = 2
@export var attack_range: int = 1
@export var attack_damage: int = 2
@export var abilities: Array[Resource] = []
@export var intent_priority: Array[String] = []
@export var player_target_rules: Array[Resource] = []
@export var ally_target_rules: Array[Resource] = []
@export var healing_target_rules: Array[Resource] = []

@export_range(0, 4) var preferred_spawn_role: int = 0

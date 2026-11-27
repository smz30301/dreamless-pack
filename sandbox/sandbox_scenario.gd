extends Resource
## 参数完全在资源内；控制器不包含任何具体测试战局。

@export var scenario_name: String = ""
@export_multiline var description: String = ""
@export var columns: int = 9
@export var rows: int = 7
@export var hex_size: float = 32.0
@export var obstacles: Array[Vector2i] = []
@export var player_setup: Array[Dictionary] = []
@export var enemy_setup: Array[Dictionary] = []
@export var starting_deck: Array[String] = ["strike", "strike", "strike", "dash", "dash", "tactical_step", "tactical_step", "shove", "shove", "first_aid"]
@export var starting_hand: Array[String] = []
@export var draw_order: Array[String] = []
@export var use_fixed_seed: bool = true
@export var rng_seed: int = 12345

# 地形测试的出生点与紧凑图覆盖，不修改地图资源默认值。
@export var battlefield_setups: Dictionary = {}

@export var default_battlefield_id: String = "compact_test_arena"
@export var supported_battlefields: Array[String] = ["compact_test_arena", "expanded_tactical_arena"]
@export var debug_skills: Array[Resource] = []

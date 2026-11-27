extends Resource
enum LayoutMode { LEGACY_AXIAL, OFFSET_RECT_ODD_R }
enum DeploymentZone { PLAYER_ZONE, NEUTRAL_ZONE, ENEMY_ZONE }
@export var layout_mode: LayoutMode = LayoutMode.LEGACY_AXIAL
@export var player_zone_end: int = 2
@export var enemy_zone_start: int = 9
@export var spawn_slots: Dictionary = {}
@export var cell_coordinates: Array[Vector2i] = []
@export var layout_version: int = 0
@export var generator_version: int = 0
@export var map_seed: int = 0
@export var map_archetype: String = "legacy"
@export var objective_cells: Array[Vector2i] = []
@export var mechanisms: Array = []

static func offset_to_axial(col: int, row: int) -> Vector2i:
	return Vector2i(col - ((row - (row & 1)) >> 1), row)

static func axial_to_offset(q: int, r: int) -> Vector2i:
	return Vector2i(q + ((r - (r & 1)) >> 1), r)

func valid_cells() -> Dictionary:
	var result := {}
	if not cell_coordinates.is_empty():
		for coordinate: Vector2i in cell_coordinates: result[coordinate] = true
		return result
	for row in height:
		for col in width:
			result[offset_to_axial(col, row) if layout_mode == LayoutMode.OFFSET_RECT_ODD_R else Vector2i(col, row)] = true
	return result

func deployment_zone(hex: Vector2i) -> DeploymentZone:
	var col := axial_to_offset(hex.x, hex.y).x
	if col <= player_zone_end: return DeploymentZone.PLAYER_ZONE
	if col >= enemy_zone_start: return DeploymentZone.ENEMY_ZONE
	return DeploymentZone.NEUTRAL_ZONE
## 只存地图定义；生命、占用和意图由每场战斗独立创建。
@export var battlefield_id: String = ""
@export var display_name: String = ""
@export var width: int = 9
@export var height: int = 7
@export var terrain_placements: Dictionary = {}
@export var object_placements: Array[Vector2i] = []
@export var default_spawns: Dictionary = {}
@export var enemy_type: Dictionary = {} # 单位节点名 -> EnemyData ID；空值保留旧步兵配置。

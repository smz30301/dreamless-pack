extends Resource

@export var enemy_type: String = "grunt"
@export var spawn_coordinate: Vector2i = Vector2i.ZERO
@export_range(1, 100, 1) var optional_level: int = 1

# spawn_coordinate 仅用于 Legacy 地图回归。矩形地图只解析职责。
@export_range(-1, 4) var spawn_role: int = -1
@export var slot_priority: int = -1
@export var allow_hazard_spawn: bool = false

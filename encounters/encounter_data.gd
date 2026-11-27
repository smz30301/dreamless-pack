extends Resource

const Spawn = preload("res://encounters/enemy_spawn_data.gd")
@export var encounter_id: String = ""
@export var display_name: String = ""
@export var battlefield_id: String = "expanded_tactical_arena"
@export var enemy_spawns: Array[Spawn] = []
@export_range(1, 10, 1) var difficulty: int = 1
@export_multiline var debug_description: String = ""

@export_enum("LINE", "WEDGE", "FORTRESS", "PINCER", "BACKLINE_SUPPORT", "SPREAD") var formation_id: String = "LINE"
@export var allow_center_fallback: bool = false

extends RefCounted
## 共享地图目录与重启生命周期，不持有运行中的战斗。
const Layouts = preload("res://battlefields/battlefield_layout_catalog.gd")
const LayoutSnapshot = preload("res://battlefields/battlefield_layout_snapshot.gd")
const LayoutValidator = preload("res://battlefields/battlefield_layout_validator.gd")
const LEGACY = {
	"compact_test_arena":preload("res://battlefields/history/compact_test_arena.tres"),
	"expanded_tactical_arena":preload("res://battlefields/history/expanded_tactical_arena.tres"),
	"rect_compact_arena":preload("res://battlefields/history/rect_compact_arena.tres"),
	"rect_expanded_arena":preload("res://battlefields/history/rect_expanded_arena.tres"),
}
const MAPS = [preload("res://battlefields/data/compact_test_arena.tres"), preload("res://battlefields/data/expanded_tactical_arena.tres"), preload("res://battlefields/data/rect_compact_arena.tres"), preload("res://battlefields/data/rect_expanded_arena.tres")]

static func load_map(index: int, overrides: Dictionary = {}) -> Resource:
	if index < 0 or index >= MAPS.size()+Layouts.LAYOUTS.size(): return null
	var map: Resource = MAPS[index].duplicate(true) if index < MAPS.size() else Layouts.get_layout(Layouts.ids()[index-MAPS.size()])
	map.terrain_placements.merge(overrides.get("terrain", {}), true)
	if overrides.has("objects"):
		map.object_placements.assign(overrides.objects)
	return map

static func validate_map(map: Resource, spawns: Array) -> String:
	if map == null: return "未知战场。"
	if map.layout_version>0:
		var error := LayoutValidator.validate(map)
		if not error.is_empty(): return error
	var used := {}
	var valid: Dictionary = map.valid_cells()
	for hex: Vector2i in map.terrain_placements:
		if not valid.has(hex):
			return "地形坐标超出地图。"
	for hex: Vector2i in map.object_placements:
		if not valid.has(hex) or map.terrain_placements.get(hex, "floor") == "wall" or used.has(hex):
			return "木箱坐标无效或重复。"
		used[hex] = true
	for hex: Vector2i in spawns:
		if not valid.has(hex) or map.terrain_placements.get(hex, "floor") == "wall" or used.has(hex):
			return "出生点超出地图、重复或被阻挡。"
		used[hex] = true
	return ""

static func restart(parent: Node, previous: Node, fresh: Node, defer_disposal: bool = false) -> Node:
	var tree := parent.get_tree()
	var is_main := is_instance_valid(previous) and tree.current_scene == previous
	if is_instance_valid(previous):
		previous.shutdown()
		parent.remove_child(previous)
		if defer_disposal: previous.queue_free()
		else: previous.free()
	parent.add_child(fresh)
	if is_main: tree.current_scene = fresh
	return fresh

static func index_of(id: String) -> int:
	for i in MAPS.size():
		if MAPS[i].battlefield_id == id: return i
	var ids: Array = Layouts.ids()
	return MAPS.size()+ids.find(id) if ids.has(id) else -1


static func get_map(id: String) -> Resource:
	return load_map(index_of(id))


static func legacy_map(id: String) -> Resource:
	return LEGACY[id].duplicate(true) if LEGACY.has(id) else null

extends RefCounted

const Data = preload("res://battlefields/battlefield_data.gd")
const Validator = preload("res://battlefields/battlefield_layout_validator.gd")
const Fields = preload("res://run/run_save_fields.gd")


static func capture(map: Resource) -> Dictionary:
	var result: Dictionary = {"snapshot_version":1,"layout_id":map.battlefield_id,"display_name":map.display_name,
		"layout_version":map.layout_version,"generator_version":map.generator_version,"map_seed":map.map_seed,
		"map_archetype":map.map_archetype,"width":map.width,"height":map.height,"layout_mode":map.layout_mode,
		"player_zone_end":map.player_zone_end,"enemy_zone_start":map.enemy_zone_start,"cells":map.cell_coordinates.duplicate(),
		"terrain":map.terrain_placements.duplicate(true),"objects":map.object_placements.duplicate(),
		"player_anchors":map.default_spawns.duplicate(true),"enemy_slots":map.spawn_slots.duplicate(true),"objectives":map.objective_cells.duplicate()}
	if map.layout_version == 2:
		result.snapshot_version = 2
		result["mechanisms"] = map.mechanisms.duplicate(true)
	return result


static func validate(value: Variant) -> String:
	var shape := {"snapshot_version":TYPE_INT,"layout_id":TYPE_STRING,"display_name":TYPE_STRING,
		"layout_version":TYPE_INT,"generator_version":TYPE_INT,"map_seed":TYPE_INT,"map_archetype":TYPE_STRING,
		"width":TYPE_INT,"height":TYPE_INT,"layout_mode":TYPE_INT,"player_zone_end":TYPE_INT,"enemy_zone_start":TYPE_INT,
		"cells":TYPE_ARRAY,"terrain":TYPE_DICTIONARY,"objects":TYPE_ARRAY,"player_anchors":TYPE_DICTIONARY,
		"enemy_slots":TYPE_DICTIONARY,"objectives":TYPE_ARRAY}
	if value is Dictionary and value.get("snapshot_version") == 2: shape["mechanisms"] = TYPE_ARRAY
	var error := Fields.shape(value, shape, "map_layout")
	if not error.is_empty(): return error
	if value.snapshot_version not in [1, 2] or value.snapshot_version != value.layout_version or value.display_name.is_empty() or value.layout_id.validate_filename() != value.layout_id: return "地图快照格式或名称无效。"
	for field: String in ["cells","objects","objectives"]:
		for coordinate: Variant in value[field]:
			if not coordinate is Vector2i: return "地图快照坐标类型无效。"
	return Validator.validate(restore_unchecked(value))


static func restore_unchecked(value: Dictionary) -> Resource:
	var map := Data.new()
	map.battlefield_id=value.layout_id;map.display_name=value.display_name
	map.layout_version=value.layout_version;map.generator_version=value.generator_version;map.map_seed=value.map_seed
	map.map_archetype=value.map_archetype;map.width=value.width;map.height=value.height;map.layout_mode=value.layout_mode
	map.player_zone_end=value.player_zone_end;map.enemy_zone_start=value.enemy_zone_start
	map.cell_coordinates.assign(value.cells);map.terrain_placements=value.terrain.duplicate(true);map.object_placements.assign(value.objects)
	map.default_spawns=value.player_anchors.duplicate(true);map.spawn_slots=value.enemy_slots.duplicate(true);map.objective_cells.assign(value.objectives)
	map.mechanisms = value.get("mechanisms", []).duplicate(true)
	return map

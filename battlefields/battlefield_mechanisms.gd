extends RefCounted

const Fields = preload("res://run/run_save_fields.gd")


static func links(definitions: Array) -> Dictionary:
	var result: Dictionary = {}
	for item: Dictionary in definitions:
		if item.kind == "portal":
			result[item.a] = item.b
			result[item.b] = item.a
	return result


static func validate(map: Resource, walkable: Dictionary) -> String:
	if map.mechanisms.size() > 16: return "场地机关过多。"
	var ids: Dictionary = {}
	var claimed: Dictionary = {}
	for value: Variant in map.mechanisms:
		if not value is Dictionary or value.get("kind") not in ["portal", "gate", "cycle"]: return "机关类型无效。"
		var shape := {"id": TYPE_STRING, "kind": TYPE_STRING}
		match value.kind:
			"portal": shape.merge({"a": TYPE_VECTOR2I, "b": TYPE_VECTOR2I})
			"gate": shape.merge({"plate": TYPE_VECTOR2I, "targets": TYPE_ARRAY})
			"cycle": shape.merge({"cells": TYPE_ARRAY, "phase": TYPE_INT})
		var error := Fields.shape(value, shape, "map.mechanisms")
		if not error.is_empty(): return error
		if value.id.is_empty() or ids.has(value.id): return "机关ID为空或重复。"
		ids[value.id] = true
		var points: Array = []
		match value.kind:
			"portal":
				if value.a == value.b or not walkable.has(value.a) or not walkable.has(value.b): return "传送端点无效。"
				points = [value.a, value.b]
			"gate":
				if not walkable.has(value.plate) or value.targets.is_empty(): return "开关或桥面无效。"
				points = [value.plate] + value.targets
				for target: Variant in value.targets:
					if not target is Vector2i or map.terrain_placements.get(target) != "wall": return "未开启桥面必须为阻挡格。"
			"cycle":
				if value.phase not in [0, 1] or value.cells.is_empty(): return "尖刺周期无效。"
				points = value.cells
				for target: Variant in points:
					if not target is Vector2i or not walkable.has(target): return "周期尖刺位置无效。"
		for point: Variant in points:
			if not point is Vector2i or not map.valid_cells().has(point) or claimed.has(point) or map.object_placements.has(point): return "机关坐标越界、重复或物件冲突。"
			claimed[point] = true
	return ""


static func initialize(grid: Node) -> void:
	grid.mechanism_links = links(grid.battlefield_data.mechanisms)
	grid.mechanism_state = {"round": 0, "opened": []}
	refresh_markers(grid)


static func enter(grid: Node, hex: Vector2i) -> void:
	if grid.battlefield_data == null or grid.battlefield_data.mechanisms.is_empty(): return
	var changed: bool = false
	for item: Dictionary in grid.battlefield_data.mechanisms:
		if item.kind != "gate" or item.plate != hex or grid.mechanism_state.opened.has(item.id): continue
		changed = true
		grid.mechanism_state.opened.append(item.id)
		grid.mechanism_state.opened.sort()
		for target: Vector2i in item.targets: grid.set_terrain(target, "floor")
	if changed: refresh_markers(grid)


static func begin_round(grid: Node, round_number: int) -> void:
	if grid.battlefield_data == null or grid.battlefield_data.layout_version < 2: return
	grid.mechanism_state["round"] = round_number
	for item: Dictionary in grid.battlefield_data.mechanisms:
		if item.kind != "cycle": continue
		var active: bool = (round_number - 1 + item.phase) % 2 == 0
		for hex: Vector2i in item.cells: grid.set_terrain(hex, "spikes" if active else "floor")
	refresh_markers(grid)


static func refresh_markers(grid: Node) -> void:
	if grid.battlefield_data == null: return
	for cell: Node in grid.cells.values():
		cell.mechanism_marker = ""
		cell.mechanism_hint = ""
	var portal_index: int = 0
	for item: Dictionary in grid.battlefield_data.mechanisms:
		match item.kind:
			"portal":
				portal_index += 1
				for hex: Vector2i in [item.a, item.b]:
					grid.cells[hex].mechanism_marker = "P" + str(portal_index)
					grid.cells[hex].mechanism_hint = "传送%s：连接同号端点，消耗1格移动距离；出口被占用时不可抵达。" % portal_index
			"gate":
				var opened: bool = grid.mechanism_state.opened.has(item.id)
				grid.cells[item.plate].mechanism_marker = "O" if opened else "S"
				grid.cells[item.plate].mechanism_hint = "踏板：捷径已开启。" if opened else "踏板：在此结束移动，永久开启本场对应桥面；敌我均可触发。"
				for hex: Vector2i in item.targets:
					grid.cells[hex].mechanism_marker = "+" if opened else "#"
					grid.cells[hex].mechanism_hint = "桥面已开启。" if opened else "关闭的桥面：对应踏板开启后通行。"
			"cycle":
				var next_active: bool = (maxi(1, int(grid.mechanism_state.round)) + item.phase) % 2 == 0
				for hex: Vector2i in item.cells:
					grid.cells[hex].mechanism_marker = "!" if next_active else "~"
					grid.cells[hex].mechanism_hint = "周期地形：下一轮尖刺%s；切换不额外造成伤害，沿用现有地形结算。" % ("升起" if next_active else "收起")
	for cell: Node in grid.cells.values(): cell.queue_redraw()


static func validate_state(value: Variant, map: Resource, round_number: int, cells: Array) -> String:
	var error := Fields.shape(value, {"round": TYPE_INT, "opened": TYPE_ARRAY}, "battle.mechanisms")
	if not error.is_empty(): return error
	if value.round != round_number: return "机关轮数与战斗不一致。"
	var gates: Dictionary = {}
	for item: Dictionary in map.mechanisms:
		if item.kind == "gate": gates[item.id] = true
	var seen: Dictionary = {}
	for id: Variant in value.opened:
		if not id is String or not gates.has(id) or seen.has(id): return "机关开启记录无效。"
		seen[id] = true
	var current: Dictionary = {}
	for cell: Dictionary in cells: current[cell.hex] = cell.terrain_id
	for item: Dictionary in map.mechanisms:
		if item.kind == "gate":
			for hex: Vector2i in item.targets:
				if current.get(hex) != ("floor" if seen.has(item.id) else "wall"): return "桥面与机关状态不一致。"
		if item.kind == "cycle":
			var expected: String = "spikes" if (round_number - 1 + item.phase) % 2 == 0 else "floor"
			for hex: Vector2i in item.cells:
				if current.get(hex) != expected: return "尖刺与机关周期不一致。"
	return ""

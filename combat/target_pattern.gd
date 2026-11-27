extends Resource

const Effect = preload("res://combat/combat_effect_data.gd")
enum Kind { SINGLE, RADIUS, LINE, CHAIN }
@export var kind: Kind = Kind.SINGLE
@export var radius: int = 1
@export var length: int = 3
@export var max_secondary_targets: int = 1
@export var secondary_radius: int = 1
@export var secondary_effects: Array[Effect] = []

func get_cells(grid: Node2D, source: Vector2i, center: Vector2i) -> Array[Vector2i]:
	if grid.has_meta("prototype_layered"):return grid.prototype_pattern(int(kind),source,center,radius,length,secondary_radius)
	var result: Array[Vector2i] = []
	match kind:
		Kind.CHAIN:
			for hex: Vector2i in grid.cells:
				if grid.hex_distance(center, hex) <= secondary_radius: result.append(hex)
		Kind.SINGLE:
			if grid.cells.has(center): result.append(center)
		Kind.RADIUS:
			for hex: Vector2i in grid.cells:
				if grid.hex_distance(center,hex) <= radius: result.append(hex)
		Kind.LINE:
			var distance: int = grid.hex_distance(source,center)
			if distance == 0: return result
			for direction: Vector2i in grid.DIRECTIONS:
				if direction * distance != center - source: continue
				for step in range(1,length + 1):
					var hex: Vector2i = source + direction * step
					if not grid.cells.has(hex) or grid.blocks_los(hex): break
					result.append(hex)
				break
	return result

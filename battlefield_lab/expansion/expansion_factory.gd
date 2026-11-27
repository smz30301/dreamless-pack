extends RefCounted

const Common = preload("res://battlefield_lab/battle_factory.gd")
const Grid = preload("res://battlefield_lab/expansion/expansion_grid.gd")
const Controller = preload("res://battlefield_lab/expansion/expansion_runtime.gd")
const Renderer = preload("res://battlefield_lab/expansion/expansion_renderer.gd")

static func preview_components(definition: Resource) -> Dictionary:
	var board := Grid.new(); board.blueprint = definition
	return {"board":board,"controller":Controller.new(),"renderer":Renderer.new()}

static func prepare(definition: Resource, placements: Array, seed_value: int = 42) -> Dictionary:
	var error: String = Common.validate_placement(definition, placements)
	if not error.is_empty(): return {"battle":null,"error":error}
	for row: Dictionary in placements:
		for target: Dictionary in definition.interactions:
			if int(target.get("hp",0)) > 0 and target.hex == row.hex: return {"battle":null,"error":"敌人与机关目标占位冲突。"}
	var board := Grid.new(); board.blueprint = definition
	var controller := Controller.new()
	var prepared: Dictionary = Common.prepare(definition, placements, seed_value,
		{"grid":board,"controller":controller,"renderer_factory":func() -> Node: return Renderer.new(),"all_events":true})
	if prepared.battle == null: return prepared
	for i: int in placements.size():
		var actor: Node = board.get_node("LAB_ENEMY_" + str(i + 1))
		actor.set_meta("map_role", str(placements[i].get("role", "fighter")))
	return prepared

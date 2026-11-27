extends RefCounted
const Common=preload("res://battlefield_lab/battle_factory.gd")
const Grid=preload("res://battlefield_lab/prototypes/prototype_grid.gd")
const Controller=preload("res://battlefield_lab/prototypes/prototype_controller.gd")
const Renderer=preload("res://battlefield_lab/prototypes/prototype_renderer.gd")
static func prepare(definition:Resource,placements:Array,seed_value:int=42)->Dictionary:
	var error:String=Common.validate_placement(definition,placements)
	if not error.is_empty():return {"battle":null,"error":error}
	var initial:Dictionary=definition.networks[0]
	for row:Dictionary in placements:
		var zone:String=str(definition.cells_info[row.hex].get("zone",""))
		if zone in ["lift_low","lift_high","shallow"] and not initial.get(zone,true):return {"battle":null,"error":"该敌人位于开战初态关闭的平台；请移到稳定楼板。"}
	var grid:=Grid.new();grid.blueprint=definition
	return Common.prepare(definition,placements,seed_value,{"grid":grid,"controller":Controller.new(),"renderer":Renderer.new(),"all_events":true})

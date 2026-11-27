extends "res://battlefield_lab/prototypes/prototype_resolver.gd"

func forced_move_plan(source: Node2D, target: Node2D, distance: int, pull: bool = false, context: Dictionary = {}) -> Dictionary:
	var origin: Vector2i = state_of(target, context).hex
	var rules: Dictionary = battle.grid.blueprint.map_rules
	if battle.grid.blueprint.mechanic_kind == "spines":
		if rules.get("anchors", []).has(origin):
			return {"valid":false,"will_move":false,"destination":origin,"distance":0,"reason":"脊刺根部抵挡位移","immune":true,"braced_consumed":false,"trait_reduction":0}
		var delta: Vector2i = battle.grid.local_hex(origin) - battle.grid.local_hex(state_of(source, context).hex)
		var length: int = battle.grid.planar_distance(origin, state_of(source, context).hex)
		var direction: Vector2i = rules.get("spines", {}).get(origin, Vector2i.ZERO)
		if not pull and direction != Vector2i.ZERO and delta == direction * length:
			var base: Dictionary = super.forced_move_plan(source,target,distance,pull,context)
			if not base.valid: return base
			var extended: Dictionary = super.forced_move_plan(source,target,distance+1,pull,context)
			if extended.valid: return extended
			return base
	return super.forced_move_plan(source, target, distance, pull, context)

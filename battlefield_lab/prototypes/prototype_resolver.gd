extends "res://combat/combat_effect_resolver.gd"

func forced_move_plan(source:Node2D,target:Node2D,distance:int,pull:bool=false,context:Dictionary={}) -> Dictionary:
	var state:Dictionary=state_of(target,context);var origin:Vector2i=state.hex
	var plan:Dictionary={"valid":false,"will_move":false,"destination":origin,"distance":0,"immune":false,"braced_consumed":false,"trait_reduction":0,"reason":"blocked"}
	if SpecialRules.forced_move_immune(target,Effect.Type.PULL if pull else Effect.Type.PUSH):plan.immune=true;return plan
	if state.statuses.has("rooted") or distance<1:return plan
	var source_hex:Vector2i=state_of(source,context).hex
	var delta:Vector2i=battle.grid.local_hex(origin)-battle.grid.local_hex(source_hex)
	var length:int=battle.grid.planar_distance(source_hex,origin)
	if length==0:return plan
	var direction:=Vector2i.ZERO
	for candidate:Vector2i in battle.grid.DIRECTIONS:
		if candidate*length==delta:direction=candidate*(-1 if pull else 1)
	if direction==Vector2i.ZERO:return plan
	var route:Array[Vector2i]=[];var key:Vector2i=origin
	for i:int in distance:
		var next:Vector2i=key+direction
		for edge:Dictionary in battle.grid.blueprint.fall_edges:
			if edge.from==key and edge.direction==direction:next=edge.to;break
		if blocked_preview(next,context):return plan
		if battle.grid.height_of(next)>battle.grid.height_of(key):return plan
		route.append(next);key=next
	var remaining:int=distance
	if state.statuses.has("braced"):remaining-=1;plan.braced_consumed=true
	var trait_context:Dictionary=context.duplicate();trait_context["target"]=source
	plan.trait_reduction=mini(remaining,Traits.modifier(target,"forced_distance_reduction",trait_context));remaining-=int(plan.trait_reduction)
	plan.valid=true;plan.will_move=remaining>0;plan.distance=remaining
	plan.destination=route[remaining-1] if remaining>0 else origin
	plan["path"]=route.slice(0,remaining)
	if not context.has("prototype_falls"):context["prototype_falls"]={}
	context.prototype_falls[target.get_instance_id()]=maxi(0,battle.grid.height_of(origin)-battle.grid.height_of(plan.destination))
	return plan
func resolve_landing(actor:Node2D,movement_type:int)->void:
	super.resolve_landing(actor,movement_type)
	var moved:Dictionary=battle.grid.last_moves.get(actor.get_instance_id(),{})
	if movement_type not in [Effect.Type.PUSH,Effect.Type.PULL] or int(moved.get("fall",0))==0 or not actor.is_alive():return
	battle.grid.last_moves.erase(actor.get_instance_id())
	var amount:int=int(moved.fall)*2
	actor.take_damage(amount)
	battle._emit_combat_event("PROTOTYPE_FALL",{"unit":battle._unit_data(actor),"damage":amount,"levels":moved.fall})
func preview_landing(unit:Node2D,state:Dictionary,context:Dictionary,result:Dictionary)->void:
	super.preview_landing(unit,state,context,result)
	var levels:int=int(context.get("prototype_falls",{}).get(unit.get_instance_id(),0))
	if levels<=0 or not state.alive:return
	context.prototype_falls.erase(unit.get_instance_id())
	var damage:int=mini(int(state.hp),levels*2);state.hp-=damage;state.alive=state.hp>0
	result.events.append({"unit":String(unit.name),"prototype_fall":damage,"levels":levels})
	if not state.alive:clear_dead_preview_state(state,context)

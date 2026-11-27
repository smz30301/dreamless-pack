extends RefCounted

func evaluate_intent(actor: Node2D, resolver: RefCounted) -> RefCounted:
	var targets: Array = resolver.players()
	var plan: RefCounted = resolver.choose_ability(actor, targets, ["backstab", "basic_strike"])
	if plan != null: return plan
	var step: Resource = resolver.find_ability(actor, "shadow_step")
	if resolver.is_ready(actor, step):
		plan = resolver.approach_target(actor, targets, "player", 1, step)
		if plan.target_hex != actor.hex_coordinate: return plan
	return resolver.approach_target(actor, targets, "player", 1)

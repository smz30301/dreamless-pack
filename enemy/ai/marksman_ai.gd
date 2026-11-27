extends RefCounted

func evaluate_intent(actor: Node2D, resolver: RefCounted) -> RefCounted:
	if actor.statuses.has("disrupted"): return resolver.disrupted_intent(actor)
	if actor.aim_active: return resolver.snipe_intent(actor)
	var targets: Array = resolver.players()
	var plan: RefCounted = resolver.choose_ability(actor, targets, ["aim", "marksman_attack"])
	return plan if plan != null else resolver.approach_target(actor, targets, "player", 6)

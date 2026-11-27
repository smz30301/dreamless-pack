extends RefCounted

func evaluate_intent(actor: Node2D, resolver: RefCounted) -> RefCounted:
	var targets: Array = resolver.players()
	var plan: RefCounted = resolver.choose_ability(actor, targets, ["plague_spit", "spitter_attack"])
	return plan if plan != null else resolver.approach_target(actor, targets, "player", 4)

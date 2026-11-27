extends RefCounted

func evaluate_intent(actor: Node2D, resolver: RefCounted) -> RefCounted:
	var plan: RefCounted = resolver.choose_ability(actor, resolver.allies(actor), ["guard_ally"], "ally")
	if plan != null: return plan
	var players: Array = resolver.players()
	plan = resolver.choose_ability(actor, players, ["shield_bash"])
	return plan if plan != null else resolver.approach_target(actor, players, "player", 1)

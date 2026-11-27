extends RefCounted

func evaluate_intent(actor: Node2D, resolver: RefCounted) -> RefCounted:
	var targets: Array = resolver.allies(actor)
	var plan: RefCounted = resolver.choose_ability(actor, targets, ["rage_chant"], "ally")
	if plan != null: return plan
	targets.append(actor)
	plan = resolver.choose_ability(actor, targets, ["reinforce"], "healing")
	if plan != null: return plan
	var allies: Array = resolver.allies(actor)
	return resolver.approach_target(actor, allies, "ally", 2) if not allies.is_empty() else resolver.approach_target(actor, resolver.players(), "player", 4)

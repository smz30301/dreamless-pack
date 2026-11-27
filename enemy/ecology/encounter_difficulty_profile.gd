extends RefCounted

const Threat=preload("res://enemy/ecology/encounter_threat_evaluator.gd")

static func candidates(chapter: int,tier: String) -> Array:
	var profile: Dictionary=Threat.profile(chapter)
	if profile.is_empty():return []
	var field: String={"普通":"normal_budget","高难":"high_budget","精英":"elite_budget","Boss配套":"boss_budget"}.get(tier,"")
	if field.is_empty():return []
	var result: Array=[]
	for row: Dictionary in Threat.encounters():
		var score: Dictionary=Threat.evaluate(row.composition)
		if row.chapter<=chapter and row.tier==tier and score.valid and score.score>=profile[field][0] and score.score<=profile[field][1]:result.append(row)
	return result

static func select(chapter: int,tier: String,seed_value: int) -> Dictionary:
	var options: Array=candidates(chapter,tier)
	if options.is_empty():return {}
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value
	return options[rng.randi_range(0,options.size()-1)].duplicate(true)

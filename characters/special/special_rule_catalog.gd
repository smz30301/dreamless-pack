extends RefCounted

const Balance = preload("res://data/balance/balance_data_service.gd")

const RuleData = preload("res://characters/special/special_rule_data.gd")
static var RULES: Dictionary = Balance.apply_catalog("characters", {
	"massive_frame": preload("res://characters/special/rules/massive_frame.tres"),
	"sluggish_frame": preload("res://characters/special/rules/sluggish_frame.tres"),
	"heavy_appetite": preload("res://characters/special/rules/heavy_appetite.tres"),
	"run_bound_only": preload("res://characters/special/rules/run_bound_only.tres"),
	"blood_scent": preload("res://characters/special/rules/blood_scent.tres"),
	"predatory_instinct": preload("res://characters/special/rules/predatory_instinct.tres"),
	"low_food_predatory_trigger": preload("res://characters/special/rules/low_food_predatory_trigger.tres"),
})


static func get_rule(id: String) -> RuleData:
	return RULES.get(id) as RuleData

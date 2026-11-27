extends Resource

const Metrics = preload("res://tests/stage12a_metrics_checks.gd")
const Observation = preload("res://tests/stage12a_observation_checks.gd")


func run(suite: Variant) -> void:
	await Metrics.new().run(suite)
	await Observation.new().run(suite)

extends SceneTree

const Codec = preload("res://run/run_save_value_codec.gd")
const Snapshot = preload("res://run/campaign_save_snapshot.gd")
const Validator = preload("res://run/run_save_validator.gd")
const Fields = preload("res://run/run_save_fields.gd")
const Fixture = preload("res://tests/stage14a_campaign_data_checks.gd")
const Skills = preload("res://skills/skill_catalog.gd")
var checks: int = 0
var failures: Array[String] = []
var report_path: String = ""


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="): report_path = argument.trim_prefix("--report=")
	_run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition: failures.append(message); print("FAILED: " + message)


func _run() -> void:
	var codec := Codec.new()
	var value: Dictionary = {"minimum": -9223372036854775807 - 1, "maximum": 9223372036854775807,
		"rng_state": -7324918237943791245, "fraction": 0.25, "null": null, "flags": [true, false],
		"grid": {Vector2i(-4, 3): "floor", 17: "integer key", "17": "string key"}}
	var encoded: Variant = codec.encode(value)
	check(codec.error_message.is_empty(), "Supported pure values encode")
	var decoded: Variant = codec.decode(JSON.parse_string(JSON.stringify(encoded)))
	check(codec.error_message.is_empty() and decoded == value, "JSON roundtrip preserves int64 extrema, RNG, dictionary keys and vectors")
	for malformed: Variant in [{"i": "9223372036854775808"}, {"i": "-9223372036854775809"}, {"i": "01"}, {"i": "1.0"}, {"x": 3}, {"d": [["same", true], ["same", false]]}, {"v": ["2147483648", "0"]}]:
		codec.decode(malformed)
		check(not codec.error_message.is_empty(), "Invalid tagged value rejected: " + str(malformed))
	for number: float in [1.0 / 3.0, 121.0 + 1.0 / 3.0, PI, -0.0, 1.7976931348623157e308, 2.2250738585072014e-308]:
		var restored_number: Variant = codec.decode(JSON.parse_string(JSON.stringify(codec.encode(number))))
		check(codec.error_message.is_empty() and restored_number == number and codec.encode(restored_number) == codec.encode(number), "Float JSON roundtrip preserves exact binary representation")
	check(codec.decode({"f": 0.3}) == 0.3 and codec.error_message.is_empty(), "Legacy numeric float format remains readable")
	for malformed_float: Variant in [{"f64": ""}, {"f64": "zzzzzzzzzzzzzzzz"}, {"f64": 12}, {"f64": "000000000000f07f"}, {"f64": "000000000000f87f"}]:
		codec.decode(malformed_float)
		check(not codec.error_message.is_empty(), "Malformed or nonfinite float bits rejected")
	var object := RefCounted.new()
	codec.encode({"object": object})
	check(not codec.error_message.is_empty(), "Runtime objects cannot enter a snapshot")
	codec.encode(INF)
	check(not codec.error_message.is_empty(), "Nonfinite values rejected")
	var state: RefCounted = Fixture.make_state(4242)
	var run_data := Snapshot.capture_run(state)
	var error := Validator.validate_run(run_data)
	check(error.is_empty(), "Real V4 Run validates: " + error)
	if error.is_empty():
		var restored := Snapshot.restore_run_unchecked(run_data)
		check(Snapshot.capture_run(restored) == run_data, "Run mutable fields roundtrip without loss")
		check(restored.route_graph == restored.campaign.current().graph, "Restored Run and Campaign share current graph identity")
		restored.party_members[0].current_hp -= 1
		check(state.party_members[0].current_hp != restored.party_members[0].current_hp, "Restored members do not alias original runtime")
	var root_data := make_snapshot(state)
	error = Validator.validate(root_data)
	check(error.is_empty(), "Complete non-battle snapshot validates: " + error)
	for iteration: int in 1000:
		var wire: Variant = codec.encode(root_data)
		var roundtrip: Variant = codec.decode(JSON.parse_string(JSON.stringify(wire)))
		check(codec.error_message.is_empty() and roundtrip == root_data and Validator.validate(roundtrip).is_empty(), "Serialization and validation iteration %d" % iteration)
	var bad: Dictionary = root_data.duplicate(true)
	bad.run.members[1].run_member_id = bad.run.members[0].run_member_id
	check(not Validator.validate(bad).is_empty(), "Duplicate member identity rejected")
	bad = root_data.duplicate(true); bad.run.supply.food = -1
	check(not Validator.validate(bad).is_empty(), "Negative food rejected")
	bad = root_data.duplicate(true); bad.run_save_version = 99
	check(not Validator.validate(bad).is_empty(), "Unknown future version rejected")
	bad = root_data.duplicate(true); bad.run.state["unexpected"] = 1
	check(not Validator.validate(bad).is_empty(), "Unknown Run fields are not silently dropped")
	bad = root_data.duplicate(true); bad.controller.meta_run_token = "DIFFERENT"
	check(not Validator.validate(bad).is_empty(), "Reward identity mismatch rejected")
	bad = root_data.duplicate(true); bad.run.deck.card_definition_ids.append("not_a_card")
	check(not Validator.validate(bad).is_empty(), "Unknown card rejected")
	bad = root_data.duplicate(true); bad.run.members[0].active_skill_ids[0] = "not_a_skill"
	check(not Validator.validate(bad).is_empty(), "Unknown skill rejected")
	bad = root_data.duplicate(true); bad.run.campaign.chapters["1"].graph.state.layers[0][0] = "MISSING"
	check(not Validator.validate(bad).is_empty(), "Invalid map topology rejected")
	bad = root_data.duplicate(true); bad.run.state.run_phase = 3
	check(not Validator.validate(bad).is_empty(), "Missing Battle snapshot cannot masquerade as map recovery")
	bad = root_data.duplicate(true); bad.run.state.event_offer_history.append({})
	check(not Validator.validate(bad).is_empty(), "Malformed event history rejected before model construction")
	bad = root_data.duplicate(true); bad.models.recruitment_model.offers_cache["C1_L1_N1"] = {"seed": 1, "candidates": [7], "error": ""}
	check(not Validator.validate(bad).is_empty(), "Malformed nested candidate rejected before UI restore")
	bad = root_data.duplicate(true); bad.models.rest_model.recipient_id = "MISSING"
	check(not Validator.validate(bad).is_empty(), "Missing room recipient rejected")
	bad = root_data.duplicate(true); bad.run.state.run_phase = 5
	check(not Validator.validate(bad).is_empty(), "Missing skill reward cache rejected instead of regenerated")
	bad = root_data.duplicate(true); bad.run.state._ration_pending_target = "C1_L1_N1"
	check(not Validator.validate(bad).is_empty(), "Unpaired ration transaction rejected")
	bad = root_data.duplicate(true); bad.run.state.run_outcome = "VICTORY"
	check(not Validator.validate(bad).is_empty(), "Map checkpoint cannot impersonate a victory")
	bad = root_data.duplicate(true); bad.run.state.run_phase = 7
	check(not Validator.validate(bad).is_empty(), "Terminal phase cannot retain active outcome")
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures,
		"serialization_iterations": 1000, "scope": "PURE_VALUE_AND_NON_BATTLE_CONTRACT"}
	if not report_path.is_empty():
		var file := FileAccess.open(report_path, FileAccess.WRITE)
		if file == null: check(false, "Cannot write test report")
		else: file.store_string(JSON.stringify(result, "\t")); file.close()
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)


static func make_snapshot(state: RefCounted) -> Dictionary:
	var objects: Dictionary = {
		"reward_model": preload("res://run/run_reward_model.gd").new(state, Skills.SKILLS.values()),
		"card_reward_model": preload("res://run/run_card_reward_model.gd").new(state),
		"trait_reward_model": preload("res://run/run_trait_reward_model.gd").new(state),
		"recruitment_model": preload("res://run/run_recruitment_model.gd").new(state),
		"rest_model": preload("res://run/run_rest_model.gd").new(state),
		"event_model": preload("res://run/run_event_model.gd").new(state),
		"shop_model": preload("res://run/run_shop_model.gd").new(state),
		"ration_model": preload("res://run/run_ration_model.gd").new(state),
	}
	var models: Dictionary = {}
	for name: String in objects: models[name] = Fields.capture(objects[name], Fields.MODELS[name])
	return {"run_save_version": Snapshot.RUN_SAVE_VERSION, "campaign_schema_version": 1, "campaign_id": "TEST-CAMPAIGN",
		"run": Snapshot.capture_run(state), "models": models, "battle": {},
		"controller": {"meta_run_token": "TEST-CAMPAIGN", "starting_party": state.party_member_history,
			"started_entries": [], "last_battle_result": {}, "abandoned_battle_snapshot": {}, "sample_kind": "CONTROLLED_CAMPAIGN_FIXTURE"}}

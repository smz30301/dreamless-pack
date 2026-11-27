extends SceneTree

const Player = preload("res://scripts/test_unit.gd")
const Status = preload("res://combat/status_state.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Resolver = preload("res://combat/combat_effect_resolver.gd")
var failed: int = 0
var passed: int = 0

class Controller extends Node:
	var events: Array = []
	func _unit_data(actor: Node) -> Dictionary:
		return {"id": String(actor.name)}
	func _emit_combat_event(kind: String, payload: Dictionary) -> void:
		events.append({"kind": kind, "payload": payload.duplicate(true)})


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, message: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
	print("%s: %s" % ["PASS" if condition else "FAIL", message])


func _run() -> void:
	var controller := Controller.new()
	root.add_child(controller)
	var board := Node2D.new()
	controller.add_child(board)
	var first := Player.new()
	var second := Player.new()
	board.add_child(first)
	board.add_child(second)
	var resolver := Resolver.new(controller)
	check(first.stress == 0 and first.max_stress == 6, "Stress begins at 0 / 6")
	first.stress = 2
	var hp_before: int = first.hp
	var preview := first.preview_stress(2)
	check(preview.before == 2 and preview.after == 4 and preview.applied == 2 and not preview.panic, "Pure stress preview predicts 2 to 4")
	check(first.stress == 2 and first.statuses.entries.is_empty(), "Stress preview changes no runtime state")
	first.add_stress(2)
	check(first.stress == 4 and first.hp == hp_before, "Mental attack changes stress but not HP")
	check(second.stress == 0, "Each player has independent stress state")
	first.stress = 5
	preview = first.preview_stress(2)
	check(preview.after == 3 and preview.panic and first.stress == 5 and not first.statuses.has("panicked"), "Panic preview is pure and predicts reset to 3")
	first.add_stress(2)
	check(first.stress == 3 and first.statuses.has("panicked"), "Threshold applies one panic and resets stress")
	var original_panic: Dictionary = first.statuses.entries["panicked"].duplicate(true)
	first.add_stress(20)
	check(first.stress == 5 and first.statuses.entries["panicked"] == original_panic, "Pending panic caps stress at 5 without refreshing or stacking")
	check(first.statuses.apply("panicked") == "blocked", "Direct panic reapplication cannot stack")
	check(first.statuses.end_turn().is_empty() and first.statuses.has("panicked"), "Panic cannot expire before affecting its owner turn")
	second.statuses.begin_turn()
	check(second.refresh_ap() == 0 and second.ap == 3 and first.statuses.has("panicked"), "Another unit turn does not consume panic")
	first.statuses.begin_turn()
	check(first.refresh_ap() == 1 and first.ap == 2 and first.max_ap == 3, "Owner turn loses 1 restored AP without changing max AP")
	check(not first.statuses.consume_panicked(), "Consumed panic cannot apply a second penalty")
	check(first.statuses.has("panicked") and first.statuses.entries["panicked"].consumed, "Consumed panic stays visible until owner turn end")
	check(first.statuses.end_turn().has("panicked") and not first.statuses.has("panicked"), "Consumed panic expires at affected owner turn end")
	first.statuses.begin_turn()
	check(first.refresh_ap() == 0 and first.ap == 3, "Following owner turn restores full AP")
	first.stress = 5
	first.add_stress(2)
	check(not first.statuses.end_turn().has("panicked"), "Panic acquired during owner turn waits for the next owner turn")
	first.statuses.begin_turn()
	check(first.refresh_ap() == 1 and first.ap == 2, "Panic acquired mid-turn penalizes the next turn")
	first.statuses.end_turn()
	first.max_ap = 0
	first.stress = 5
	first.add_stress(2)
	first.statuses.begin_turn()
	check(first.refresh_ap() == 0 and first.ap == 0 and first.statuses.entries["panicked"].consumed, "AP restoration is clamped to zero and panic is consumed")
	first.statuses.end_turn()
	first.max_ap = 3
	first.stress = 2
	first.hp = 5
	first.heal(4)
	check(first.hp == 9 and first.stress == 2, "Healing does not reduce stress")
	first.statuses.apply("guard")
	first.statuses.apply("vulnerable")
	second.statuses.apply("weak")
	var stress_effect := Effect.make(Effect.Type.ADD_STRESS, 2)
	var resolved := resolver.resolve(second, first, [stress_effect])
	check(first.stress == 4 and first.hp == 9 and first.statuses.has("guard"), "Stress ignores guard, weak and vulnerable without consuming guard")
	check(resolved.damage == 0 and resolved.stress == 2 and resolved.stress_events.size() == 1, "Stress result remains separate from damage")
	var event: Dictionary = controller.events.back().payload
	check(event.stress_before == 2 and event.stress_after == 4 and event.stress_applied == 2 and not event.panic_triggered, "Stress event reports actual before, after and panic outcome")
	first.statuses.entries.clear()
	var weak_effect := Effect.make(Effect.Type.APPLY_STATUS)
	weak_effect.status_id = "weak"
	weak_effect.min_starting_stress = 3
	first.stress = 2
	resolved = resolver.resolve(second, first, [stress_effect, weak_effect])
	check(first.stress == 4 and not first.statuses.has("weak"), "Nightmare at starting stress 2 cannot apply weak after adding stress")
	check(not resolved.effects[1].success and resolved.effects[1].starting_stress == 2, "Conditional failure records the pre-action stress snapshot")
	first.stress = 3
	resolver.resolve(second, first, [stress_effect, weak_effect])
	check(first.stress == 5 and first.statuses.has("weak"), "Nightmare at starting stress 3 applies weak")
	first.statuses.entries.clear()
	first.stress = 5
	resolved = resolver.resolve(second, first, [stress_effect, weak_effect])
	check(first.stress == 3 and first.statuses.has("panicked") and first.statuses.has("weak"), "Nightmare threshold retains its original starting-stress condition after panic reset")
	check(resolved.panic_trigger_count == 1 and resolved.damage == 0, "Panic event is counted independently from HP damage")
	first.statuses.entries.clear()
	first.stress = 4
	first.add_stress(-2)
	check(first.stress == 4, "Negative stress amount does not restore stress")
	first.stress = 999
	check(first.stress == 6, "Direct initial stress override is clamped to max stress")
	first.add_stress(0)
	check(first.stress == 6 and not first.statuses.has("panicked"), "Zero amount does not mutate an initial stress override")
	first.add_stress(1)
	check(first.stress == 3 and first.statuses.has("panicked"), "A positive mental effect also handles an initial threshold override")
	first.statuses.entries.clear()
	first.stress = -1
	check(first.stress == 0, "Stress cannot be negative")
	var independent := Status.new()
	independent.apply("weak")
	independent.begin_turn()
	check(independent.end_turn().has("weak"), "Existing status owner-turn expiry remains unchanged")
	check(Effect.Type.APPLY_STATUS == 6 and Effect.Type.ADD_STRESS == 7, "Existing serialized effect enum values remain stable")
	controller.free()
	print("MENTAL_CORE passed=%d failed=%d" % [passed, failed])
	quit(1 if failed > 0 else 0)

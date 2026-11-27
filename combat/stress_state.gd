extends RefCounted
## 战斗内精神资源；预览不写入任何单位、状态或共享 Resource。

var deep_survival: bool = false
const Mental = preload("res://combat/mental_state_model.gd")
var max_stress: int = 6
var stress: int = 0


func preview_add(amount: int, panicked: bool) -> Dictionary:
	var before := clampi(stress, 0, max_stress)
	if amount <= 0:
		return {"before": before, "after": before, "amount": 0, "applied": 0, "panic": false}
	if deep_survival:
		var after := mini(max_stress, before + amount)
		return {"before": before, "after": after, "amount": amount, "applied": after - before, "panic": not panicked and after >= Mental.PANICKED, "breakdown": after >= Mental.BREAKDOWN}
	var cap := maxi(0, max_stress - 1) if panicked else max_stress
	var accumulated := mini(cap, before + maxi(0, amount))
	var applied := maxi(0, accumulated - before)
	var panic := not panicked and accumulated >= max_stress
	return {"before": before, "after": int(max_stress / 2) if panic else accumulated,
		"amount": maxi(0, amount), "applied": applied, "panic": panic}


func add(amount: int, statuses: RefCounted, source_id: String = "") -> Dictionary:
	var result := preview_add(amount, statuses.has("panicked"))
	stress = result.after
	if result.panic:
		statuses.apply("panicked", source_id)
	return result


func preview_remove(amount: int) -> Dictionary:
	var before := clampi(stress, 0, max_stress)
	var after := maxi(0, before - maxi(0, amount))
	return {"before": before, "after": after, "amount": maxi(0, amount), "applied": before - after, "panic": false}


func remove(amount: int) -> Dictionary:
	var result := preview_remove(amount)
	stress = result.after
	return result

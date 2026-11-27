extends RefCounted

const Store = preload("res://meta/meta_store.gd")
const Catalog = preload("res://meta/skill_research_catalog.gd")
const Access = preload("res://skills/skill_pool_access.gd")
const Purchase = preload("res://meta/research_purchase.gd")
var store: Store
var error_message: String = ""


func _init(meta_store: Store) -> void:
	store = meta_store


func open() -> bool:
	error_message = Catalog.validate()
	if not error_message.is_empty(): return false
	if not store.load_state():
		error_message = store.error_message
		return false
	if store.state.data.skill_research.initialized: return true
	var candidate: Dictionary = store.state.export_data()
	candidate.unlocked_content.skills = Catalog.ids() if candidate.skill_research.origin == "LEGACY" else Catalog.initial_ids()
	candidate.skill_research.initialized = true
	candidate.revision += 1
	return _save(candidate)


func unlocked_ids() -> Array[String]:
	var result: Array[String] = []
	if store.state.data.skill_research.initialized: result.assign(store.state.data.unlocked_content.skills)
	result.sort()
	return result


func points() -> int:
	return int(store.state.data.currency.research_points)


func preview(id: String) -> Dictionary:
	var result: Dictionary = Catalog.entry(id, unlocked_ids())
	if result.is_empty(): return {"can_research": false, "reason": "只能研究正式 NORMAL 技能。"}
	result["balance"] = points()
	result["can_research"] = not result.unlocked and points() >= result.research_cost and not store.read_only and store.state.data.skill_research.initialized
	result["reason"] = "已拥有，无需重复研究。" if result.unlocked else ("还需 %d 研究点。" % maxi(0, result.research_cost - points()) if points() < result.research_cost else ("存档尚未就绪或处于只读保护。" if not result.can_research else "确认后永久解锁，下一次 Run 生效。"))
	return result


func research(id: String) -> bool:
	if not open(): return false
	var info: Dictionary = preview(id)
	if not info.can_research:
		error_message = info.reason
		return false
	var success: bool = Purchase.commit(store, "skills", id)
	error_message = "" if success else store.error_message
	return success


func _save(candidate: Dictionary) -> bool:
	var success: bool = store.save_data(candidate)
	error_message = "" if success else store.error_message
	return success

extends RefCounted

const Store = preload("res://meta/meta_store.gd")
const Skills = preload("res://meta/skill_research_service.gd")
const Catalog = preload("res://meta/meta_content_catalog.gd")
const Purchase = preload("res://meta/research_purchase.gd")
var store: Store
var error_message: String = ""


func _init(meta_store: Store) -> void:
	store = meta_store


func open() -> bool:
	var service := Skills.new(store)
	if not service.open(): error_message = service.error_message; return false
	error_message = ""
	if store.state.data.content_research.initialized: return true
	var candidate: Dictionary = store.state.export_data()
	var legacy: bool = candidate.content_research.origin == "LEGACY"
	candidate.unlocked_content.traits = Catalog.Traits.ids() if legacy else Catalog.Traits.initial_ids()
	candidate.unlocked_content["cards"] = Catalog.Cards.ids() if legacy else Catalog.Cards.initial_ids()
	candidate.content_research.initialized = true
	candidate.revision += 1
	var success: bool = store.save_data(candidate)
	error_message = "" if success else store.error_message
	return success


func points() -> int:
	return int(store.state.data.currency.research_points)


func unlocked_ids(kind: String) -> Array[String]:
	var result: Array[String] = []
	result.assign(store.state.data.unlocked_content.get(kind, []))
	result.sort()
	return result


func preview(kind: String, id: String) -> Dictionary:
	var info: Dictionary = Catalog.entry(kind, id, unlocked_ids(kind))
	if info.is_empty(): return {"can_research": false, "reason": "只能研究正式合法内容。"}
	info["balance"] = points()
	info["can_research"] = not info.unlocked and points() >= int(info.research_cost) and not store.read_only and store.state.data.content_research.initialized
	info["reason"] = "基础内容已开放，无需研究。" if kind == "cards" and Catalog.Cards.initial_ids().has(id) else ("已拥有，无需重复研究。" if info.unlocked else ("还需 %d 研究点。" % maxi(0, int(info.research_cost) - points()) if points() < int(info.research_cost) else ("存档尚未就绪或处于只读保护。" if not info.can_research else "确认后永久解锁，下一局生效。")))
	return info


func research(kind: String, id: String) -> bool:
	if not open(): return false
	var info: Dictionary = preview(kind, id)
	if not info.can_research: error_message = info.reason; return false
	var success: bool = Purchase.commit(store, kind, id)
	error_message = "" if success else store.error_message
	return success

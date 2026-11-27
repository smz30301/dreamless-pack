extends RefCounted

const Catalog = preload("res://meta/meta_content_catalog.gd")


static func commit(store: RefCounted, kind: String, id: String) -> bool:
	if not Catalog.COSTS.has(kind) or not Catalog.ids(kind).has(id):
		store.error_message = "只能研究正式目录中的内容。"
		return false
	var candidate: Dictionary = store.state.export_data()
	var cost: int = Catalog.COSTS[kind]
	if store.read_only or candidate.unlocked_content.get(kind, []).has(id) or candidate.currency.research_points < cost:
		store.error_message = "内容已拥有、余额不足或存档只读；未扣费。"
		return false
	if not candidate.get("skill_research" if kind == "skills" else "content_research", {}).get("initialized", false):
		store.error_message = "研究存档尚未初始化。"
		return false
	candidate.currency.research_points -= cost
	candidate.unlocked_content[kind].append(id)
	candidate.unlocked_content[kind].sort()
	candidate.revision += 1
	var receipt: Dictionary = {"cost": cost, "balance_after": candidate.currency.research_points, "revision": candidate.revision}
	if kind == "skills": candidate.skill_research.purchases[id] = receipt
	else: candidate.content_research.purchases[kind][id] = receipt
	return store.save_data(candidate)

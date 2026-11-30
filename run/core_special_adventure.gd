extends RefCounted

const Specials = preload("res://run/core_special_catalog.gd")
const Catalog = preload("res://run/core_demo_catalog.gd")
const Route = preload("res://run/core_route.gd")
const Recruitment = preload("res://run/core_recruitment.gd")
const Inventory = preload("res://run/core_inventory.gd")
const Economy = preload("res://run/core_economy.gd")
const Questions = preload("res://run/core_question_events.gd")


static func apply_departure(run: Dictionary, members: Array) -> void:
	run.demo.p3 = {"version": 1, "growth": {}, "rerolls": {}, "partners": {}}
	for row: Dictionary in members:
		var key := Specials.role(row.id)
		if not key.is_empty():
			run.demo.special[row.id] = key


static func event_definition(data: Dictionary, node: Dictionary) -> Dictionary:
	var event: Dictionary = Catalog.content().events[node.content]
	if not data.run.demo.has("p3") or not node.has("recruit"):
		return event
	var key: String = node.recruit
	var role: Dictionary = Specials.roster().roles[key]
	var resource: Array = event.choices[1]
	var offer := ["招募 " + String(role.name), "付出 · %d 残响\n得到 · %s 入队" % [role.cost, role.name],
		"p3_recruit", key]
	return {"name": role.name + " · " + String(event.name), "story": role.intro, "choices": [offer, resource]}


static func recruit(data: Dictionary, node: Dictionary, key: String, args: Dictionary) -> String:
	var demo: Dictionary = data.run.demo
	var slot := int(args.get("member", -1))
	var id := Specials.member_id(key)
	if not Recruitment.valid_slot(data, slot):
		return "请选择招募席位。"
	var profile: Dictionary = data.run.profile
	if data.run.fallen.has(id) or profile.dogs.get(id, {}).get("life") in ["DEAD", "MISSING"]:
		return "该特殊队员已经阵亡或失踪。"
	if int(profile.dogs.get(id, {}).get("rest", 0)) > 0:
		return "该特殊队员仍需休整。"
	if id in demo.participants:
		return "这名角色本局已经加入过队伍。"
	if Inventory.living(data, slot) and not args.get("confirmed", false):
		return "请确认现有队员离队失踪的后果。"
	var role: Dictionary = Specials.roster().roles[key]
	var error := Economy.change(data, "echoes", "recruit/" + node.id, key, "招募", -int(role.cost))
	if not error.is_empty():
		return error
	Recruitment.install(data, slot, key, Specials.member(key), true)
	return ""


static func specialize(data: Dictionary, target: int, option: int) -> String:
	var id := _eligible(data, target)
	if id.is_empty() or option not in [1, 2]:
		return "请选择存活特殊角色及强化方向。"
	var p3: Dictionary = data.run.demo.p3
	if p3.growth.has(id):
		return "该角色已选定本局强化方向。"
	var error := Economy.change(data, "echoes", "specialize/" + id, id, "专精", -int(Specials.balance().specialize_cost))
	if error.is_empty():
		var planned: Dictionary = p3.partners.get(id, {})
		if not planned.is_empty() and int(planned.hp) > 0:
			planned.hp = mini(int(Specials.balance().pet_hp[option]), int(planned.hp) + 4)
		p3.growth[id] = option
	return error


static func restore_partner(data: Dictionary, target: int) -> String:
	var id := _eligible(data, target)
	var p3: Dictionary = data.run.demo.p3
	var partner: Dictionary = p3.partners.get(id, {})
	if Specials.role(id) != "ROCK_TAMER" or partner.is_empty() or partner.hp > 0 or partner.revived:
		return "岩伴必须已倒下，且每趟冒险仅能恢复一次。"
	var error := Economy.change(data, "echoes", "partner/" + id, id, "修复岩伴", -int(Specials.balance().pet_recover_cost))
	if error.is_empty():
		var tier: int = int(p3.growth.get(id, 0))
		p3.partners[id] = {"hp": ceili(float(Specials.balance().pet_hp[tier]) * 0.5), "revived": true, "condition": {}}
	return error


static func _eligible(data: Dictionary, target: int) -> String:
	if not Inventory.living(data, target):
		return ""
	var id: String = data.departure[target].id
	return id if not Specials.role(id).is_empty() else ""


static func carter(data: Dictionary) -> String:
	for i in data.departure.size():
		var id := _eligible(data, i)
		if Specials.role(id) == "CARTER":
			return id
	return ""


static func rerolls_left(data: Dictionary) -> int:
	var id := carter(data)
	if id.is_empty():
		return 0
	var p3: Dictionary = data.run.demo.p3
	return 1 + int(p3.growth.get(id) == 2) - int(p3.rerolls.get(str(data.run.demo.chapter), 0))


static func reroll(data: Dictionary, id: String) -> String:
	var demo: Dictionary = data.run.demo
	if rerolls_left(data) <= 0 or id not in Route.reachable(demo) or id in demo.visited:
		return "卡特只能重选尚未进入、与当前位置相连的普通遭遇。"
	var route := Route.current(demo)
	var node: Dictionary = route.nodes[id]
	if node.kind != "battle":
		return "只能重选普通遭遇。"
	var spec: Dictionary = Catalog.arenas().chapters[int(demo.chapter) - 1]
	var pool: Array = spec.first.duplicate()
	for lane: Array in spec.paths:
		pool.append_array(lane)
	var excluded: Array = demo.visited.map(func(seen: String) -> String: return route.nodes.get(seen, {}).get("content", ""))
	for reachable: String in Route.reachable(demo):
		var row: Dictionary = route.nodes[reachable]
		excluded.append(row.get("p4_base", row.content))
	for visited: String in demo.visited:
		var seen: Dictionary = route.nodes.get(visited, {})
		if seen.has("p4_base"):
			excluded.append(seen.p4_base)
	var locked: Array = demo.get("encounter_used", {}).get(str(demo.chapter), [])
	var candidates := pool.filter(func(candidate: String) -> bool:
		return candidate not in excluded and Questions.encounter_key(candidate) not in locked)
	if candidates.is_empty():
		return "没有未探索的新遭遇可替换。"
	var chapter := str(demo.chapter)
	var used: int = int(demo.p3.rerolls.get(chapter, 0)) + 1
	var replacement: String = Catalog.shuffle(candidates, int(data.run.seed), "p3-carter", "%s/%d" % [id, used])[0]
	if demo.has("p4"):
		var scheduled := excluded.duplicate()
		for candidate: String in Catalog.Ecology.data().encounters:
			if Questions.encounter_key(candidate) in locked:
				scheduled.append(candidate)
		for node_id: String in demo.visited + Route.reachable(demo):
			var armed: Dictionary = route.nodes.get(node_id, {})
			if armed.has("p4_base"):
				scheduled.append(armed.content)
		node.p4_base = replacement
		node.content = Catalog.Ecology.choose(int(data.run.seed), node, replacement, Catalog.arenas(), scheduled)
		if Questions.encounter_key(node.content) in locked:
			return "没有不重复的新遭遇可替换。"
	else:
		node.content = replacement
	demo.p3.rerolls[chapter] = used
	var carter_id := carter(data)
	if int(demo.p3.growth.get(carter_id, 0)) == 1:
		var target: int = data.departure.find_custom(func(member: Dictionary) -> bool: return member.id == carter_id)
		Questions._set_pending(data, target, "guard", 3, "CARTER/" + id)
	demo.notice = "卡特在图卷上找到另一处普通遭遇。"
	return ""

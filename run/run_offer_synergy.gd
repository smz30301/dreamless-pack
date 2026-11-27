extends RefCounted
## 奖励规划只读取定义与成员 ID，不创建或修改战斗 Runtime。

const Cards = preload("res://cards/card_catalog.gd")
const Traits = preload("res://traits/trait_catalog.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const CardData = preload("res://cards/card_data.gd")
const SkillData = preload("res://skills/skill_data.gd")
const TraitData = preload("res://traits/trait_data.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const Tags = preload("res://skills/skill_synergy_tag.gd")


static func build_context(state: Variant, recipient_id: String = "") -> Array[Dictionary]:
	var build: Array[Dictionary] = []
	if state == null: return build
	for member: Variant in state.party_members:
		if not member.is_active or not member.is_alive or member.current_hp <= 0 or (not recipient_id.is_empty() and member.run_member_id != recipient_id): continue
		for id: String in member.active_skill_ids:
			var definition: SkillData = Skills.get_skill(id)
			if Skills.is_equippable(definition):
				build.append(_describe_action(definition, "SKILL", member.run_member_id))
		var trait_descriptor := describe_trait(member.trait_id, member.run_member_id)
		if not trait_descriptor.is_empty(): build.append(trait_descriptor)
	if state.run_deck_state != null:
		for id: String in state.run_deck_state.card_definition_ids:
			var descriptor := describe_card(id)
			if not descriptor.is_empty() and not build.any(func(item: Dictionary) -> bool: return item.kind == "CARD" and item.id == id):
				build.append(descriptor)
	build.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return "%s|%s|%s" % [a.kind, a.member_id, a.id] < "%s|%s|%s" % [b.kind, b.member_id, b.id])
	return build


static func describe_skill(id: String, member_id: String = "") -> Dictionary:
	var definition: SkillData = Skills.get_skill(id)
	return _describe_action(definition, "SKILL", member_id) if Skills.is_equippable(definition) else {}


static func describe_card(id: String) -> Dictionary:
	var definition: CardData = Cards.get_card(id)
	return _describe_action(definition, "CARD", "*") if Cards.is_playable(definition) else {}


static func describe_trait(id: String, member_id: String = "") -> Dictionary:
	var definition: TraitData = Traits.get_trait(id)
	if not Traits.is_equippable(definition): return {}
	var descriptor := _base("TRAIT", id, definition.display_name, member_id, definition)
	descriptor["trigger_type"] = int(definition.trigger_type)
	descriptor["source_types"] = definition.source_types.duplicate()
	if id == "guardian_instinct": descriptor.setup_scopes[Tags.Tag.GUARD] = "OTHER_FRIENDLY"
	elif id == "tenacious": descriptor.setup_scopes[Tags.Tag.GUARD] = "SELF"
	elif id == "second_wind": descriptor.setup_scopes[Tags.Tag.HEAL] = "SELF"
	return descriptor


static func compare(candidate: Dictionary, build: Array) -> Dictionary:
	var result := {"matching_pairs": [], "matching_tags": [], "shared_packages": [], "introduced_tags": [], "is_complement": false, "is_bridge": false}
	if candidate.is_empty(): return result
	var current_tags: Array[int] = []
	var all_descriptors: Array = build.duplicate()
	all_descriptors.append(candidate)
	for configured: Dictionary in build:
		for tag: int in _mechanisms(configured):
			if not current_tags.has(tag): current_tags.append(tag)
		for package: int in candidate.get("package_tags", []):
			if configured.get("package_tags", []).has(package) and not result.shared_packages.has(package): result.shared_packages.append(package)
		if configured.get("kind", "") == candidate.get("kind", "") and configured.get("id", "") == candidate.get("id", ""): continue
		for pair: Array in [[configured, candidate], [candidate, configured]]:
			var matched := _matching_tags(pair[0], pair[1], all_descriptors)
			if matched.is_empty(): continue
			result.matching_pairs.append({
				"setup_kind": pair[0].kind, "setup_id": pair[0].id, "setup_member_id": pair[0].get("member_id", ""),
				"payoff_kind": pair[1].kind, "payoff_id": pair[1].id, "payoff_member_id": pair[1].get("member_id", ""), "tags": matched,
			})
			for tag: int in matched:
				if not result.matching_tags.has(tag): result.matching_tags.append(tag)
	for tag: int in _mechanisms(candidate):
		if not current_tags.has(tag): result.introduced_tags.append(tag)
	for field: String in ["matching_tags", "shared_packages", "introduced_tags"]: result[field].sort()
	result.is_complement = not result.matching_pairs.is_empty()
	result.is_bridge = not result.introduced_tags.is_empty() and not result.shared_packages.is_empty()
	return result


static func _base(kind: String, id: String, label: String, member_id: String, definition: Resource) -> Dictionary:
	return {"kind": kind, "id": id, "display_name": label, "member_id": member_id,
		"setup_tags": definition.setup_tags.duplicate(), "payoff_tags": definition.payoff_tags.duplicate(),
		"package_tags": definition.package_tags.duplicate(), "setup_scopes": {}, "capabilities": {}}


static func _describe_action(definition: Resource, kind: String, member_id: String) -> Dictionary:
	var descriptor := _base(kind, definition.id, definition.display_name, member_id, definition)
	var capabilities: Dictionary = descriptor.capabilities
	capabilities.merge({"damage": false, "heal": false, "numeric": false, "active_move": false, "position_change": false, "self_relocation": false, "position_scopes": [],
		"remove_stress_other": false, "remove_stress_scope": "", "add_stress_self": false, "ranged_damage": false, "arcane_numeric": false})
	var statuses := {"guard": Tags.Tag.GUARD, "vulnerable": Tags.Tag.VULNERABLE, "weak": Tags.Tag.WEAK, "rooted": Tags.Tag.ROOTED,
		"inspired": Tags.Tag.INSPIRED, "braced": Tags.Tag.BRACED, "disrupted": Tags.Tag.DISRUPTED}
	for effect: Effect in definition.effects:
		var scope := _effect_scope(definition, effect)
		if effect.effect_type == Effect.Type.DAMAGE:
			capabilities.damage = true
			descriptor.setup_scopes[Tags.Tag.LOW_HP] = scope
		if effect.effect_type == Effect.Type.HEAL:
			capabilities.heal = true
			descriptor.setup_scopes[Tags.Tag.HEAL] = scope
		if effect.effect_type in [Effect.Type.DAMAGE, Effect.Type.HEAL, Effect.Type.REMOVE_STRESS]: capabilities.numeric = true
		if effect.effect_type in [Effect.Type.MOVE_SELF, Effect.Type.MOVE_INTO_DEFEATED_TARGET] and kind == "SKILL": capabilities.active_move = true
		if effect.effect_type in [Effect.Type.MOVE_SELF, Effect.Type.MOVE_TARGET, Effect.Type.MOVE_INTO_DEFEATED_TARGET, Effect.Type.PUSH, Effect.Type.PULL, Effect.Type.SWAP]:
			capabilities.position_change = true
			if not capabilities.position_scopes.has(scope): capabilities.position_scopes.append(scope)
		if effect.effect_type in [Effect.Type.MOVE_SELF, Effect.Type.MOVE_INTO_DEFEATED_TARGET, Effect.Type.SWAP]:
			capabilities.self_relocation = true
			if not capabilities.position_scopes.has("SELF"): capabilities.position_scopes.append("SELF")
		if effect.effect_type in [Effect.Type.PUSH, Effect.Type.PULL]: descriptor.setup_scopes[Tags.Tag.FORCED_MOVE] = scope
		if effect.effect_type == Effect.Type.APPLY_STATUS and statuses.has(effect.status_id): descriptor.setup_scopes[statuses[effect.status_id]] = scope
		if effect.effect_type == Effect.Type.ADD_STRESS:
			descriptor.setup_scopes[Tags.Tag.STRESS] = scope
			capabilities.add_stress_self = scope == "SELF"
		if effect.effect_type == Effect.Type.REMOVE_STRESS:
			capabilities.remove_stress_scope = scope
			capabilities.remove_stress_other = scope in ["FRIENDLY", "OTHER_FRIENDLY"]
	capabilities.ranged_damage = capabilities.damage and definition.range >= 2 and not capabilities.active_move
	capabilities.arcane_numeric = kind == "SKILL" and definition.skill_family == SkillData.SkillFamily.ARCANE and (capabilities.damage or capabilities.heal)
	if kind == "CARD": descriptor.setup_scopes[Tags.Tag.CARD] = "SELF"
	return descriptor


static func _effect_scope(definition: Resource, effect: Effect) -> String:
	if effect.recipient == Effect.Recipient.SOURCE or effect.effect_type in [Effect.Type.MOVE_SELF, Effect.Type.MOVE_INTO_DEFEATED_TARGET]: return "SELF"
	if definition is CardData:
		if definition.target_type == CardData.TargetType.SELF: return "SELF"
		return "FRIENDLY" if definition.target_type == CardData.TargetType.FRIENDLY else "ENEMY"
	if definition.target_type in [SkillData.TargetType.FRIENDLY, SkillData.TargetType.FRIENDLY_MOVE, SkillData.TargetType.FRIENDLY_APPROACH]:
		return "FRIENDLY" if definition.allow_self else "OTHER_FRIENDLY"
	if definition.target_type == SkillData.TargetType.SELF and definition.target_group == SkillData.TargetGroup.FRIENDLIES:
		return "FRIENDLY" if definition.target_pattern != null and definition.target_pattern.radius > 0 else "SELF"
	return "ENEMY"


static func _mechanisms(descriptor: Dictionary) -> Array[int]:
	var tags: Array[int] = []
	for field: String in ["setup_tags", "payoff_tags"]:
		for tag: int in descriptor.get(field, []):
			if tag in [Tags.Tag.AOE, Tags.Tag.MELEE]: continue
			if tag == Tags.Tag.RANGED and descriptor.get("id", "") != "steady_aim": continue
			if tag == Tags.Tag.ARCANE and descriptor.get("id", "") != "arcane_conduit": continue
			if Tags.is_valid(tag) and not tags.has(tag): tags.append(tag)
	tags.sort()
	return tags


static func _matching_tags(setup: Dictionary, payoff: Dictionary, build: Array) -> Array[int]:
	var tags: Array[int] = []
	for tag: int in setup.get("setup_tags", []):
		if payoff.get("payoff_tags", []).has(tag) and _tag_matches(tag, setup, payoff, build): tags.append(tag)
	# 这些特质读取行动本身，不是读取同名的描述性标签。
	if payoff.get("kind", "") == "TRAIT" and _same_owner(setup, payoff):
		var capabilities: Dictionary = setup.get("capabilities", {})
		if payoff.id == "empathic_heart" and setup.kind in ["SKILL", "CARD"] and capabilities.get("remove_stress_other", false): tags.append(Tags.Tag.STRESS)
		if payoff.id == "arcane_conduit" and setup.kind == "SKILL" and capabilities.get("arcane_numeric", false): tags.append(Tags.Tag.ARCANE)
		if payoff.id == "steady_aim" and setup.kind in ["SKILL", "CARD"] and capabilities.get("ranged_damage", false): tags.append(Tags.Tag.RANGED)
	tags.sort()
	return tags


static func _tag_matches(tag: int, setup: Dictionary, payoff: Dictionary, build: Array) -> bool:
	if tag in [Tags.Tag.AOE, Tags.Tag.RANGED, Tags.Tag.MELEE, Tags.Tag.ARCANE]: return false
	var capabilities: Dictionary = setup.get("capabilities", {})
	var scope: String = setup.get("setup_scopes", {}).get(tag, "")
	var trait_id: String = payoff.id if payoff.kind == "TRAIT" else ""
	match tag:
		Tags.Tag.MOVE:
			if not capabilities.get("active_move", false) or not _same_owner(setup, payoff): return false
			return trait_id != "momentum" or _has_owned_skill(payoff.member_id, "damage", build)
		Tags.Tag.CARD:
			return setup.kind == "CARD" and _same_owner(setup, payoff) and (trait_id != "tactical_relay" or _has_owned_skill(payoff.member_id, "numeric", build))
		Tags.Tag.GUARD, Tags.Tag.INSPIRED:
			return _affects_owner(scope, setup.get("member_id", ""), payoff.get("member_id", ""))
		Tags.Tag.VULNERABLE, Tags.Tag.WEAK, Tags.Tag.ROOTED, Tags.Tag.LOW_HP:
			return scope == "ENEMY"
		Tags.Tag.FORCED_MOVE:
			return trait_id != "anchor_stance" and scope == "ENEMY"
		Tags.Tag.HEAL:
			return trait_id == "field_medic" and setup.kind in ["SKILL", "CARD"] and capabilities.get("heal", false) and _same_owner(setup, payoff)
		Tags.Tag.STRESS:
			if trait_id == "empathic_heart": return false
			if trait_id == "steady_nerves": return capabilities.get("add_stress_self", false) and _same_owner(setup, payoff)
			return _affects_owner(payoff.get("capabilities", {}).get("remove_stress_scope", ""), payoff.get("member_id", ""), setup.get("member_id", ""))
		Tags.Tag.POSITION:
			if not capabilities.get("position_change", false): return false
			if trait_id == "pack_hunter":
				if not capabilities.get("self_relocation", false): return false
				if setup.member_id == "*":
					return build.any(func(item: Dictionary) -> bool: return item.get("member_id", "") not in ["", "*", payoff.get("member_id", "")])
				return not String(setup.get("member_id", "")).is_empty() and not String(payoff.get("member_id", "")).is_empty() and setup.member_id != payoff.member_id
			for position_scope: String in capabilities.get("position_scopes", []):
				if position_scope == "ENEMY" or _affects_owner(position_scope, setup.get("member_id", ""), payoff.get("member_id", "")): return true
			return false
	return true


static func _same_owner(a: Dictionary, b: Dictionary) -> bool:
	var first: String = a.get("member_id", "")
	var second: String = b.get("member_id", "")
	return not first.is_empty() and not second.is_empty() and (first == "*" or second == "*" or first == second)


static func _affects_owner(scope: String, source_id: String, recipient_id: String) -> bool:
	if source_id.is_empty() or recipient_id.is_empty(): return false
	if scope == "FRIENDLY": return true
	if scope == "SELF": return source_id == "*" or recipient_id == "*" or source_id == recipient_id
	if scope == "OTHER_FRIENDLY": return source_id != "*" and recipient_id != "*" and source_id != recipient_id
	return false


static func _has_owned_skill(member_id: String, capability: String, build: Array) -> bool:
	return not member_id.is_empty() and build.any(func(descriptor: Dictionary) -> bool:
		return descriptor.get("kind", "") == "SKILL" and descriptor.get("member_id", "") == member_id and descriptor.get("capabilities", {}).get(capability, false))

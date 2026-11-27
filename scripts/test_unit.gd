extends Node2D

const CharacterData = preload("res://characters/character_data.gd")
const CharacterLoadout = preload("res://characters/character_loadout.gd")
const SkillData = preload("res://skills/skill_data.gd")
const SkillCatalog = preload("res://skills/skill_catalog.gd")
const StatusState = preload("res://combat/status_state.gd")
const ActionMemory = preload("res://combat/combat_action_memory.gd")
const StressState = preload("res://combat/stress_state.gd")
const TraitCatalog = preload("res://traits/trait_catalog.gd")
const TraitRuntime = preload("res://traits/trait_runtime.gd")
const TraitResolver = preload("res://traits/trait_resolver.gd")
const SpecialProfile = preload("res://characters/special/special_character_profile_data.gd")
const SpecialRuleRuntime = preload("res://characters/special/special_rule_runtime.gd")
const SpecialRules = preload("res://characters/special/special_rule_resolver.gd")
const UnitVisual = preload("res://presentation/unit_visual.gd")
var visual_root: Node2D
var trait_runtime := TraitRuntime.new()
var special_rule_runtime := SpecialRuleRuntime.new()
var action_memory := ActionMemory.new()
var build_slot_id: String = ""
var _loadout: CharacterLoadout = CharacterLoadout.new()
@export var character_data: CharacterData:
	set(value):
		character_data = value
		action_memory = ActionMemory.new()
		trait_runtime = TraitRuntime.new()
		special_rule_runtime = SpecialRuleRuntime.new()
		if value != null:
			if build_slot_id.is_empty(): build_slot_id = value.character_id
			display_name = value.display_name
			marker = value.marker
			if value.stats != null:
				max_hp = value.stats.max_hp
				attack_power = value.stats.attack_power
				agility = value.stats.agility
				spell_power = value.stats.spell_power
				composure = value.stats.composure
			max_ap = value.max_ap
			move_range_per_ap = value.move_range
			attack_range = value.attack_range
			attack_ap_cost = value.attack_ap_cost
			loadout = value.default_loadout

@export var loadout: CharacterLoadout = CharacterLoadout.new():
	get:
		return _fixed_loadout() if is_special_character() else _loadout
	set(value):
		try_set_loadout(value)

var character_id: String:
	get: return character_data.character_id if character_data != null else ""
var statuses := StatusState.new()
var combat_stress := StressState.new()
var skill_cooldowns: Dictionary = {}

signal mental_changed(before: String, after: String)
var fled: bool = false
var mental_rules_enabled: bool = false:
	set(value):
		mental_rules_enabled = value
		combat_stress.deep_survival = value
const Mental = preload("res://combat/mental_state_model.gd")

signal died
signal damaged(amount: int)
signal healed(amount: int)

@export var display_name: String = "小狗 A"
@export var marker: String = "A":
	set(value):
		marker = value
		_refresh_visual()
@export_range(0, 100, 1) var agility: int = 6
@export_range(0, 100, 1) var attack_power: int = 3
@export_range(0, 100, 1) var spell_power: int = 0
@export_range(0, 100, 1) var composure: int = 0
var speed: int:
	get: return agility
	set(value): agility = value
var attack_damage: int:
	get: return attack_power
	set(value): attack_power = value
@export_range(1, 100, 1) var max_hp: int = 10
@export_range(1, 20, 1) var max_ap: int = 3
@export_range(1, 100, 1) var max_stress: int = 6:
	set(value):
		max_stress = maxi(1, value)
		combat_stress.max_stress = max_stress
		combat_stress.stress = mini(combat_stress.stress, max_stress)
		_sync_special_stress()
@export_range(0, 20, 1) var move_range_per_ap: int = 2
@export_range(1, 20, 1) var attack_range: int = 1
@export_range(1, 20, 1) var attack_ap_cost: int = 1
@export var attack_requires_los: bool = true
@export var hex_coordinate: Vector2i = Vector2i(4, 3)

var hp: int = 10
var ap: int = 3
var stress: int:
	get: return combat_stress.stress
	set(value):
		if combat_stress != null:
			combat_stress.stress = clampi(value, 0, max_stress)
			_sync_special_stress()
var selected: bool = false
var stable_order: int = -1
var acting: bool = false


func _ready() -> void:
	hp = max_hp
	ap = max_ap
	stress = 0
	visual_root = UnitVisual.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)
	_refresh_visual()


func get_speed() -> int:
	return agility


func is_special_character() -> bool:
	return character_data != null and character_data.character_kind == CharacterData.CharacterKind.SPECIAL


func try_set_loadout(value: CharacterLoadout) -> bool:
	if is_special_character() and (value == null or not value.validate(character_data.character_kind, character_data.special_profile).is_empty()):
		return false
	_loadout = value.duplicate(true) if value != null else CharacterLoadout.new()
	if not is_special_character():
		trait_runtime = TraitRuntime.new()
	return true


func _fixed_loadout() -> CharacterLoadout:
	var configuration := CharacterLoadout.new()
	var profile := character_data.special_profile as SpecialProfile if character_data != null else null
	if profile != null:
		configuration.active_skill_ids = profile.fixed_skill_ids.duplicate()
		configuration.trait_id = profile.fixed_trait_id
	return configuration


func get_skill_slots() -> Array[SkillData]:
	var slots: Array[SkillData] = []
	var ids: Array[String] = _loadout.active_skill_ids
	if is_special_character():
		var profile := character_data.special_profile as SpecialProfile
		ids = profile.fixed_skill_ids if profile != null else []
	for index in CharacterLoadout.ACTIVE_SKILL_CAPACITY:
		var id: String = ids[index] if index < ids.size() else ""
		slots.append(SkillCatalog.get_skill(id))
	return slots


func get_active_skills() -> Array[SkillData]:
	var skills: Array[SkillData] = []
	for skill: SkillData in get_skill_slots():
		if skill != null:
			skills.append(skill)
	return skills


func get_trait() -> Resource:
	if is_special_character():
		var profile := character_data.special_profile as SpecialProfile
		return TraitCatalog.get_trait(profile.fixed_trait_id) if profile != null else null
	return TraitCatalog.get_trait(_loadout.trait_id)


func set_selected(value: bool) -> void:
	selected = value
	_refresh_visual()


func set_acting(value: bool) -> void:
	acting = value
	_refresh_visual()


func refresh_ap() -> int:
	var penalty := 1 if statuses.consume_panicked() else 0
	ap = maxi(0, max_ap - penalty)
	for id: String in skill_cooldowns:
		skill_cooldowns[id] = maxi(0, int(skill_cooldowns[id]) - 1)
	return max_ap - ap


func preview_stress(amount: int, context: Dictionary = {}) -> Dictionary:
	var raw_amount: int = maxi(0, amount) if is_alive() else 0
	var composure_reduction: int = mini(raw_amount, int(floor(float(maxi(0, composure)) / 5.0)))
	var after_composure: int = raw_amount - composure_reduction
	var before_trait: Dictionary = combat_stress.preview_add(after_composure, statuses.has("panicked"))
	var trait_reduction: int = mini(after_composure, TraitResolver.modifier(self, "stress_reduction", context)) if int(before_trait.applied) > 0 else 0
	var result: Dictionary = combat_stress.preview_add(after_composure - trait_reduction, statuses.has("panicked"))
	result["raw_amount"] = raw_amount
	result["composure_reduction"] = composure_reduction
	result["trait_reduction"] = trait_reduction
	result["trait_triggered"] = trait_reduction > 0
	return result


func add_stress(amount: int, source_id: String = "", context: Dictionary = {}) -> Dictionary:
	var before_mental := Mental.state(stress)
	var preview: Dictionary = preview_stress(amount, context)
	var result: Dictionary = combat_stress.add(int(preview.amount), statuses, source_id)
	result["raw_amount"] = preview.raw_amount
	result["composure_reduction"] = preview.composure_reduction
	result["trait_reduction"] = preview.trait_reduction
	result["trait_triggered"] = preview.trait_triggered
	if preview.trait_triggered:
		var controller: Node = get_parent().get_parent() if get_parent() != null else null
		TraitResolver.consume(self, controller if controller != null and controller.has_method("_emit_combat_event") else null)
	_sync_special_stress()
	if mental_rules_enabled and before_mental != Mental.state(stress): mental_changed.emit(before_mental, Mental.state(stress))
	return result


func effective_move_range() -> int:
	return Mental.movement(move_range_per_ap, stress) if mental_rules_enabled else move_range_per_ap


func is_alive() -> bool:
	return hp > 0 and not fled


func preview_remove_stress(amount: int) -> Dictionary:
	return combat_stress.preview_remove(amount if is_alive() else 0)


func remove_stress(amount: int) -> Dictionary:
	var before_mental := Mental.state(stress)
	var result: Dictionary = combat_stress.remove(amount if is_alive() else 0)
	if mental_rules_enabled:
		if before_mental != Mental.state(stress): mental_changed.emit(before_mental, Mental.state(stress))
	_sync_special_stress()
	return result


func _sync_special_stress() -> void:
	if combat_stress != null and special_rule_runtime != null:
		SpecialRules.sync_predatory_state(self)


func take_damage(amount: int) -> void:
	if not is_alive() or amount <= 0:
		return
	var previous_hp := hp
	hp = maxi(0, hp - amount)
	damaged.emit(previous_hp - hp)
	if hp == 0:
		action_memory.reset_all()
		statuses.entries.clear()
		skill_cooldowns.clear()
		special_rule_runtime.reset()
		set_selected(false)
		hide()
		died.emit()


func visual_snapshot() -> Dictionary:
	return {"shape": "DOG", "marker": marker, "selected": selected, "acting": acting}


func _refresh_visual() -> void:
	if is_instance_valid(visual_root):
		visual_root.apply_snapshot(visual_snapshot())


func heal(amount: int) -> int:
	if not is_alive() or amount <= 0:
		return 0
	var previous_hp := hp
	hp = mini(max_hp, hp + amount)
	if hp > previous_hp: healed.emit(hp - previous_hp)
	return hp - previous_hp

extends RefCounted

const Store = preload("res://meta/meta_store.gd")
const State = preload("res://meta/meta_build_state.gd")
const Preset = preload("res://meta/build_preset_data.gd")
const Validation = preload("res://meta/build_validation_service.gd")
const Ownership = preload("res://meta/character_ownership_manager.gd")
const Research = preload("res://meta/skill_research_service.gd")
var store: Store
var error_message: String = ""


func _init(meta_store: Store) -> void:
	store = meta_store


func open() -> bool:
	var ownership := Ownership.new(store)
	var research := Research.new(store)
	if not ownership.open():
		error_message = ownership.error_message
		return false
	if not research.open():
		error_message = research.error_message
		return false
	error_message = ""
	if store.state.data.build_data.initialized: return _migrate_individual_presets()
	var candidate: Dictionary = store.state.export_data()
	var preset: Dictionary = default_preset()
	preset.build_id = "BUILD_1"
	preset.created_at = int(Time.get_unix_time_from_system())
	preset.updated_at = preset.created_at
	candidate.build_data = {"version": State.VERSION, "initialized": true, "next_id": 2, "selected_build_id": preset.build_id, "presets": {preset.build_id: preset}}
	return _save(candidate)


func default_preset() -> Dictionary:
	var access: Dictionary = Validation.permissions(store.state.data)
	return Preset.defaults(access.characters, access.skills, access.get("individual_dogs", {}), access.has("individual_dogs"))


func list_presets() -> Array:
	var rows: Array = []
	for id: String in store.state.data.build_data.presets:
		rows.append({"id": id, "data": get_preset(id), "errors": validate(id)})
	return rows


func get_preset(id: String) -> Dictionary:
	return store.state.data.build_data.presets.get(id, {}).duplicate(true)


func selected_id() -> String:
	return store.state.data.build_data.selected_build_id


func validate(id: String) -> Array[String]:
	var preset: Dictionary = get_preset(id)
	if preset.is_empty(): return ["未选择预设或预设不存在。"]
	if preset.get("build_id") != id: return ["预设编号不匹配；请复制到新预设或恢复默认。"]
	return Validation.errors_for_meta(preset, store.state.data)


func save_preset(preset: Dictionary, create: bool = false) -> String:
	if not open(): return ""
	var errors: Array[String] = Validation.errors_for_meta(preset, store.state.data)
	if not errors.is_empty():
		error_message = "\n".join(errors)
		return ""
	var candidate: Dictionary = store.state.export_data()
	var record: Dictionary = preset.duplicate(true)
	if create:
		if candidate.build_data.presets.size() >= State.MAX_PRESETS:
			error_message = "最多保存 %d 个预设，请先删除不需要的预设。" % State.MAX_PRESETS
			return ""
		while candidate.build_data.presets.has("BUILD_%d" % candidate.build_data.next_id): candidate.build_data.next_id += 1
		record.build_id = "BUILD_%d" % candidate.build_data.next_id
		candidate.build_data.next_id += 1
		record.created_at = int(Time.get_unix_time_from_system())
	elif not candidate.build_data.presets.has(record.build_id):
		error_message = "预设不存在，请使用创建或复制。"
		return ""
	else:
		record.created_at = candidate.build_data.presets[record.build_id].get("created_at", record.created_at)
	record.updated_at = int(Time.get_unix_time_from_system())
	candidate.build_data.presets[record.build_id] = record
	return record.build_id if _save(candidate) else ""


func copy_preset(id: String, display_name: String) -> String:
	if not open(): return ""
	var preset: Dictionary = get_preset(id)
	if preset.is_empty():
		error_message = "原预设不存在。"
		return ""
	preset.display_name = display_name
	return save_preset(preset, true)


func rename_preset(id: String, display_name: String) -> bool:
	if not open(): return false
	var preset: Dictionary = get_preset(id)
	if preset.is_empty(): return false
	preset.display_name = display_name
	return not save_preset(preset).is_empty()


func delete_preset(id: String, confirmed: bool = false) -> bool:
	if not confirmed:
		error_message = "删除预设需要再次确认。"
		return false
	if not open(): return false
	var candidate: Dictionary = store.state.export_data()
	if not candidate.build_data.presets.has(id):
		error_message = "预设不存在。"
		return false
	candidate.build_data.presets.erase(id)
	if candidate.build_data.selected_build_id == id: candidate.build_data.selected_build_id = ""
	return _save(candidate)


func select_preset(id: String) -> bool:
	if not open(): return false
	var errors: Array[String] = validate(id)
	if not errors.is_empty():
		error_message = "\n".join(errors)
		return false
	if selected_id() == id: return true
	var candidate: Dictionary = store.state.export_data()
	candidate.build_data.selected_build_id = id
	return _save(candidate)


func _save(candidate: Dictionary) -> bool:
	candidate.revision += 1
	var success: bool = store.save_data(candidate)
	error_message = "" if success else store.error_message
	return success


func _migrate_individual_presets() -> bool:
	if store.state.data.get("meta_version", 1) < 2: return true
	var candidate: Dictionary = store.state.export_data()
	var dogs: Dictionary = candidate.kennel_data.persistent_dogs
	var changed: bool = false
	for id: String in candidate.build_data.presets:
		var preset: Dictionary = candidate.build_data.presets[id]
		if preset.get("schema_version") != Preset.VERSION: continue
		if not preset.get("selected_character_template_ids") is Array or preset.selected_character_template_ids.size() != 2: continue
		preset.schema_version = Preset.INDIVIDUAL_VERSION
		preset["selected_persistent_dog_ids"] = []
		var used: Dictionary = {}
		for breed: Variant in preset.selected_character_template_ids:
			var mapped: String = ""
			for dog_id: String in dogs:
				if dogs[dog_id].breed_template_id == breed and not used.has(dog_id): mapped = dog_id; break
			preset.selected_persistent_dog_ids.append(mapped)
			used[mapped] = true
		changed = true
	return _save(candidate) if changed else true

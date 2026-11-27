extends RefCounted
## JSON owns current numeric values; existing Resources retain identity and behavior.

const DamageFormula = preload("res://combat/damage_formula.gd")
const Schema = preload("res://data/balance/balance_schema.gd")
const GROUPS: Array[String] = ["characters", "enemies", "cards", "skills"]
const STAT_KEYS: Array[String] = ["max_hp", "attack_power", "agility", "spell_power", "composure"]
const GENERATION_KEYS: Array[String] = ["version", "minimum", "maximum", "minimum_budget", "maximum_budget", "weight_scale", "budget_weights", "movement_weight", "range_weight", "base_movement", "base_range", "calm_thresholds"]
static var error_message: String = ""
static var fingerprint: String = ""
static var epoch: int = 0
static var _attempted: bool = false
static var _valid: bool = false
static var _locked: bool = false
static var _records: Dictionary = {}
static var _documents: Dictionary = {}
static var _history: Dictionary = {}
static var _histories: Dictionary = {}
static var _applied: Dictionary = {}
static var _loads: int = 0
static var _parse_usec: int = 0
static var _cache_bytes: int = 0
static var _prepared_epoch: int = -1
static var reload_error: String = ""
static var _current_damage: Dictionary = {}
static var _legacy_damage: Dictionary = {}
static var _damage_history_bytes: int = 0


static func ensure_loaded() -> bool:
	if _attempted: return _valid
	_attempted = true
	var started: int = Time.get_ticks_usec()
	var documents: Dictionary = {}
	var records: Dictionary = {}
	var texts: String = ""
	for group: String in GROUPS:
		var path: String = "res://data/balance/" + group + ".json"
		var text: String = _read(path)
		if text.is_empty(): return false
		texts += text
		var parsed: Variant = _parse(text, path)
		if not parsed is Dictionary: return false
		var fields: Array[String] = ["schema_version", "group", "roots", "resources"]
		if group == "characters": fields.append_array(["generation", "generation_archives"])
		if group == "enemies": fields.append("encounters")
		if group in ["cards", "skills"]: fields.append_array(["damage_formulas", "damage_descriptions"])
		if not _shape(parsed, fields) or parsed.schema_version != (2 if group in ["cards", "skills"] else 1) or parsed.group != group:
			return _fail(path + "：配置版本或顶层字段无效。")
		if parsed.roots != Schema.ROOTS[group]: return _fail(path + "：稳定ID、顺序或资源引用与目录不一致。")
		if not parsed.resources is Array: return _fail(path + "：resources 必须是数组。")
		for row: Variant in parsed.resources:
			if not row is Dictionary or not _shape(row, ["path", "script", "values"]) or not row.path is String:
				return _fail(path + "：资源记录字段无效。")
			if records.has(row.path): return _fail(path + "：重复资源ID：" + row.path)
			if not Schema.STRUCTURE.has(row.path): return _fail(path + "：未知资源引用：" + row.path)
			var rule: Dictionary = Schema.STRUCTURE[row.path]
			if rule.group != group or row.script != rule.script or not ResourceLoader.exists(row.path.split("::")[0]):
				return _fail(path + "：资源类型、分组或路径不合法：" + row.path)
			if not row["values"] is Dictionary or not _same_keys(row["values"], rule.fields): return _fail(path + "：数值字段缺失或超出白名单：" + row.path)
			for key: String in rule.fields:
				var limits: Array = rule.fields[key]
				var value: Variant = row["values"][key]
				if not _number(value, limits[1], limits[2], limits[0] == "int"): return _fail(path + "：数值类型或范围无效：" + row.path + "/" + key)
				if key == "bonus_hp_ratio_max" and value < 0 and value != -1: return _fail(path + "：生命比例只能为 -1 或 0 至 1。")
				row["values"][key] = int(value) if limits[0] == "int" else float(value)
			records[row.path] = row
		documents[group] = parsed
	if records.size() != Schema.STRUCTURE.size(): return _fail("中央配置缺少正式数值资源。")
	var history_path: String = "res://data/balance/history/generation_v1.json"
	var history_text: String = _read(history_path)
	if history_text.sha256_text() != Schema.HISTORY_SHA256: return _fail("历史 v1 生成配置被改动；禁止重算旧个体。")
	var history: Variant = _parse(history_text, history_path)
	if not history is Dictionary or not _shape(history, ["schema_version", "generation", "breeds"]) or history.schema_version != 1:
		return _fail("历史生成配置无效。")
	if not _validate_generation(history.generation): return false
	history.schema_version = int(history.schema_version)
	for breed: String in history.breeds:
		for key: String in ["max_ap", "move_range", "attack_range", "attack_ap_cost"]: history.breeds[breed][key] = int(history.breeds[breed][key])
		for key: String in STAT_KEYS: history.breeds[breed].stats[key] = int(history.breeds[breed].stats[key])
	var generation: Variant = documents.characters.generation
	if not generation is Dictionary or not _validate_generation(generation): return false
	var histories: Dictionary = {1: history}
	if not documents.characters.generation_archives is Array: return _fail("历史生成版本索引必须是数组。")
	for archive: Variant in documents.characters.generation_archives:
		if not archive is Dictionary or not _shape(archive, ["version", "path", "sha256"]): return _fail("历史生成版本索引字段无效。")
		if not _number(archive.version, 2, int(generation.version) - 1, true): return _fail("历史生成版本必须低于当前版本。")
		var version: int = int(archive.version)
		if histories.has(version) or archive.path != "res://data/balance/history/generation_v%d.json" % version or not archive.sha256 is String: return _fail("历史生成版本重复或路径不合法。")
		var archived_text: String = _read(archive.path)
		if archived_text.sha256_text() != archive.sha256: return _fail("历史生成配置SHA256不一致：" + str(version))
		var archived: Variant = _parse(archived_text, archive.path)
		if not archived is Dictionary or not _shape(archived, ["schema_version", "generation", "breeds"]) or archived.schema_version != 1 or not archived.generation is Dictionary or not _validate_generation(archived.generation): return _fail("历史生成配置结构无效。")
		if archived.generation.version != version or not archived.breeds is Dictionary or not _same_keys(archived.breeds, history.breeds): return _fail("历史生成版本或犬种引用无效。")
		archived.schema_version = 1
		for breed: String in archived.breeds:
			var row: Variant = archived.breeds[breed]
			if not row is Dictionary or not _shape(row, ["stats", "max_ap", "move_range", "attack_range", "attack_ap_cost"]) or not row.stats is Dictionary or not _shape(row.stats, STAT_KEYS): return _fail("历史犬种基础属性结构无效。")
			for key: String in STAT_KEYS:
				if not _number(row.stats[key], 0, 1000000, true): return _fail("历史犬种基础属性类型无效。")
				row.stats[key] = int(row.stats[key])
			for key: String in ["max_ap", "move_range", "attack_range", "attack_ap_cost"]:
				if not _number(row[key], 0 if key == "move_range" else 1, 128, true): return _fail("历史犬种行动参数类型无效。")
				row[key] = int(row[key])
		histories[version] = archived
		texts += archived_text
	for version: int in range(1, int(generation.version)):
		if not histories.has(version): return _fail("缺少历史生成版本；升级前必须冻结旧配置：" + str(version))
	for row: Variant in documents.enemies.encounters if documents.enemies.encounters is Array else []:
		if not row is Dictionary or not _shape(row, ["id", "phase_hp_ratio", "reward_food", "reward_currency"]): return _fail("Boss/精英参数字段无效。")
		if not row.id is String or not _number(row.phase_hp_ratio, 0, 1) or not _number(row.reward_food, 0, 1000000, true) or not _number(row.reward_currency, 0, 1000000, true): return _fail("Boss/精英数值无效。")
		row.reward_food = int(row.reward_food)
		row.reward_currency = int(row.reward_currency)
	if not documents.enemies.encounters is Array or documents.enemies.encounters.map(func(row: Dictionary) -> String: return row.id) != Schema.ENCOUNTERS:
		return _fail("Boss/精英ID缺失、重复或顺序不一致。")
	if not _load_damage_profiles(documents): return false
	_records = records
	_documents = documents
	_history = history
	_histories = histories
	if int(generation.version) == 1 and generation_profile(1) != _current_profile():
		_records = {}; _documents = {}; _history = {}
		return _fail("普通模板或生成参数发生变化时，必须增加 generation.version 并保留历史版本。")
	fingerprint = texts.sha256_text() + ":" + Schema.HISTORY_SHA256 + ":" + Schema.DAMAGE_HISTORY_SHA256
	_cache_bytes = texts.to_utf8_buffer().size() + history_text.to_utf8_buffer().size() + _damage_history_bytes
	_parse_usec += Time.get_ticks_usec() - started
	epoch += 1
	_valid = true
	return true


static func apply_catalog(group: String, definitions: Dictionary) -> Dictionary:
	if not ensure_loaded(): return {}
	for id: String in definitions:
		var matched: bool = false
		for root: Dictionary in Schema.ROOTS[group]:
			if root.id == id and definitions[id].resource_path == root.path: matched = true; break
		if not matched or not apply_tree(definitions[id]): return {}
	return definitions


static func apply_tree(resource: Resource) -> bool:
	if not ensure_loaded(): return false
	if resource == null or resource is Script: return true
	var instance: int = resource.get_instance_id()
	if _applied.get(instance) == epoch: return true
	_applied[instance] = epoch
	var path: String = resource.resource_path
	if resource.get_script() != null and resource.get_script().resource_path == "res://combat/combat_effect_data.gd" and (path.begins_with("res://cards/") or path.begins_with("res://skills/")):
		if (int(resource.get("effect_type")) == 0) != Schema.DAMAGE_PATHS.has(path): return _fail("正式伤害效果与公式表不一致：" + path)
	if _records.has(path):
		var row: Dictionary = _records[path]
		if resource.get_script() == null or resource.get_script().resource_path != row.script: return _fail("Resource 类型不匹配：" + path)
		for key: String in row["values"]:
			var parts: PackedStringArray = key.split(".")
			if parts.size() == 1: resource.set(key, row["values"][key])
			else:
				var dictionary: Dictionary = resource.get(parts[0]).duplicate(true)
				dictionary[parts[1]] = row["values"][key]
				resource.set(parts[0], dictionary)
	for property: Dictionary in resource.get_property_list():
		if property.name == "script" or not (int(property.usage) & PROPERTY_USAGE_STORAGE): continue
		var value: Variant = resource.get(property.name)
		if value is Resource and not apply_tree(value): return false
		if value is Array:
			for item: Variant in value:
				if item is Resource and not apply_tree(item): return false
	return true


static func prepare_runtime() -> bool:
	if not ensure_loaded(): return false
	if _prepared_epoch == epoch: return true
	var ecology_config: GDScript=load("res://enemy/ecology/ecology_config.gd")
	if not ecology_config.prepare(): return _fail(ecology_config.error_message)
	var ecology_encounters: GDScript=load("res://enemy/ecology/encounter_threat_evaluator.gd")
	var ecology_error: String=ecology_encounters.validate(ecology_encounters.config())
	if not ecology_error.is_empty():return _fail(ecology_error)
	for group: String in GROUPS:
		for row: Dictionary in Schema.ROOTS[group]:
			var resource: Resource = load(row.path)
			if resource == null or not apply_tree(resource): return _fail("无法装配中央配置资源：" + row.path)
			var identity_field: String = {"characters/character_data.gd": "character_id", "characters/special/special_rule_data.gd": "rule_id", "enemy/enemy_data.gd": "enemy_id", "enemy/enemy_ability_data.gd": "ability_id", "cards/card_data.gd": "id", "skills/skill_data.gd": "id"}.get(resource.get_script().resource_path.trim_prefix("res://"), "")
			if identity_field.is_empty() or resource.get(identity_field) != row.id: return _fail("中央配置根资源ID不匹配：" + row.path)
	for path: String in ["res://characters/normal_character_catalog.gd", "res://characters/special/special_character_catalog.gd"]:
		var catalog: GDScript = load(path)
		var validation: String = catalog.validate_all()
		if not validation.is_empty(): return _fail(validation)
	var generator: GDScript = load("res://characters/normal_stat_generator.gd")
	for breed: String in _history.breeds:
		if generator.generate(breed, 0).is_empty(): return _fail("当前生成配置没有合法出生属性：" + breed)
	var boss_definitions: GDScript = load("res://combat/boss_encounter_definition.gd")
	var room: GDScript = load("res://run/run_route_node_data.gd")
	for chapter: int in range(1, 5):
		for kind: int in [room.NodeType.ELITE_BATTLE, room.NodeType.BOSS_BATTLE]:
			var validation: String = boss_definitions.validate(boss_definitions.for_room(chapter, kind, 0, "CONFIG_VALIDATION"))
			if not validation.is_empty(): return _fail(validation)
	_prepared_epoch = epoch
	return true


static func lock_runtime() -> void:
	_locked = true


static func reload_for_development() -> bool:
	if _locked or not OS.is_debug_build():
		reload_error = "活动游戏禁止热改共享Resource；停止运行并重新启动后加载配置。"
		return false
	_attempted = false
	_valid = false
	error_message = ""
	reload_error = ""
	_applied.clear()
	return prepare_runtime()


static func generation_version() -> int:
	return int(_documents.characters.generation.version) if ensure_loaded() else -1


static func generation_versions() -> Array:
	if not ensure_loaded(): return []
	var versions: Array = _histories.keys()
	var current: int = int(_documents.characters.generation.version)
	if not versions.has(current): versions.append(current)
	return versions


static func generation_profile(version: int = -1) -> Dictionary:
	# During initial validation _documents is already complete; avoid recursive ensure.
	if _documents.is_empty() and not ensure_loaded(): return {}
	if version == -1: version = int(_documents.characters.generation.version)
	if _histories.has(version): return _histories[version].duplicate(true)
	if version == int(_documents.characters.generation.version): return _current_profile()
	return {}


static func encounter(id: String) -> Dictionary:
	if not ensure_loaded(): return {}
	for row: Dictionary in _documents.enemies.encounters:
		if row.id == id: return row.duplicate()
	return {}


static func metrics() -> Dictionary:
	return {"file_reads": _loads, "initial_parse_validate_usec": _parse_usec, "cached_source_bytes": _cache_bytes,
		"resource_records": _records.size(), "applied_resource_instances": _applied.size(), "epoch": epoch, "runtime_locked": _locked}


static func _current_profile() -> Dictionary:
	var breeds: Dictionary = {}
	for root: Dictionary in Schema.ROOTS.characters:
		if not _history.breeds.has(root.id): continue
		var row: Dictionary = _records[root.path]["values"]
		var old_stats_path: String = Schema.BREED_STATS[root.id]
		var stats: Dictionary = _records[old_stats_path]["values"].duplicate()
		breeds[root.id] = {"stats": stats, "max_ap": row.max_ap, "move_range": row.move_range, "attack_range": row.attack_range, "attack_ap_cost": row.attack_ap_cost}
	return {"schema_version": 1, "generation": _documents.characters.generation.duplicate(true), "breeds": breeds}


static func _validate_generation(config: Dictionary) -> bool:
	if not _shape(config, GENERATION_KEYS): return _fail("生成配置字段缺失或超出白名单。")
	for key: String in ["version", "minimum_budget", "maximum_budget", "weight_scale", "movement_weight", "range_weight", "base_movement", "base_range"]:
		if not _number(config[key], 1 if key in ["version", "weight_scale"] else 0, 1000000, true): return _fail("生成配置整数无效：" + key)
		config[key] = int(config[key])
	if config.minimum_budget > config.maximum_budget or config.weight_scale > 64: return _fail("生成预算或采样权重溢出风险。")
	var combinations: int = 1
	for key: String in ["minimum", "maximum", "budget_weights"]:
		if not config[key] is Array or config[key].size() != 5: return _fail("生成属性数组必须为五项。")
		for i: int in 5:
			if not _number(config[key][i], 0, 100, true): return _fail("生成属性数组数值无效。")
			config[key][i] = int(config[key][i])
	for i: int in 5:
		if config.minimum[i] >= config.maximum[i]: return _fail("生成属性上下限必须严格递增。")
		combinations *= config.maximum[i] - config.minimum[i] + 1
	if combinations > 100000: return _fail("生成枚举规模超出安全预算。")
	if not config.calm_thresholds is Array or config.calm_thresholds.size() > 16: return _fail("沉着预算阈值无效。")
	var previous: int = -1
	for pair: Variant in config.calm_thresholds:
		if not pair is Array or pair.size() != 2 or not _number(pair[0], 0, 100, true) or not _number(pair[1], 0, 1000, true) or int(pair[0]) <= previous: return _fail("沉着预算阈值必须递增且为有效整数。")
		pair[0] = int(pair[0]); pair[1] = int(pair[1]); previous = pair[0]
	return true


static func _read(path: String) -> String:
	_loads += 1
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: _fail("无法读取数值配置：" + path); return ""
	if file.get_length() > 2097152: file.close(); _fail("数值配置超过2MiB限制：" + path); return ""
	var text: String = file.get_as_text()
	file.close()
	return text


static func _parse(text: String, path: String) -> Variant:
	var parser := JSON.new()
	if parser.parse(text) != OK: _fail("数值配置JSON错误：" + path + " / " + str(parser.get_error_line())); return null
	if not _unique_json_keys(text): _fail("数值配置包含重复JSON字段：" + path); return null
	return parser.data


static func _number(value: Variant, minimum: float, maximum: float, integral: bool = false) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= minimum and value <= maximum and (not integral or value == floor(value))


static func _shape(value: Dictionary, keys: Array) -> bool:
	if value.size() != keys.size(): return false
	for key: String in keys:
		if not value.has(key): return false
	return true


static func _same_keys(value: Dictionary, reference: Dictionary) -> bool:
	return _shape(value, reference.keys())


static func _fail(message: String, invalidate: bool = true) -> bool:
	error_message = message
	if invalidate: _valid = false
	return false


static func _load_damage_profiles(documents: Dictionary) -> bool:
	var formulas: Dictionary = {}
	for group: String in ["cards", "skills"]:
		if not documents[group].damage_formulas is Dictionary: return _fail("伤害公式表必须为字典。")
		for path: Variant in documents[group].damage_formulas:
			if not path is String or not Schema.DAMAGE_PATHS.has(path) or Schema.STRUCTURE[path].group != group or formulas.has(path): return _fail("未知、重复或分组错误的伤害效果ID。")
			var formula: Variant = documents[group].damage_formulas[path]
			var error := DamageFormula.validate(formula)
			if not error.is_empty(): return _fail(path + "：" + error)
			formulas[path] = formula
	if formulas.size() != Schema.DAMAGE_PATHS.size(): return _fail("正式伤害效果缺少显式公式。")
	for group: String in ["cards", "skills"]:
		if not documents[group].damage_descriptions is Dictionary: return _fail("伤害说明模板必须为字典。")
		var expected: Dictionary = {}
		for root: Dictionary in Schema.ROOTS[group]:
			var paths: Array[String] = []
			for path: String in formulas:
				if path.begins_with(root.path + "::"): paths.append(path)
			if paths.is_empty(): continue
			expected[root.id] = true
			var template: Variant = documents[group].damage_descriptions.get(root.id)
			if not template is String or template.length() > 4096: return _fail("伤害说明缺失或超长：" + root.id)
			for path: String in paths:
				var token := "{" + path + "}"
				if template.count(token) != 1: return _fail("伤害说明必须准确引用本效果一次：" + path)
			var remaining: String = template
			for path: String in paths: remaining = remaining.replace("{" + path + "}", "")
			if remaining.contains("{") or remaining.contains("}"): return _fail("伤害说明含未知公式ID。")
		if not _same_keys(documents[group].damage_descriptions, expected): return _fail("伤害说明ID缺失或未知。")
	_current_damage = DamageFormula.profile(formulas, 2)
	var history_path := "res://data/balance/history/damage_v1.json"
	var text := _read(history_path)
	_damage_history_bytes = text.to_utf8_buffer().size()
	if text.sha256_text() != Schema.DAMAGE_HISTORY_SHA256: return _fail("历史伤害公式被改动；禁止重算旧Run。")
	var history: Variant = _parse(text, history_path)
	if not history is Dictionary or not _shape(history, ["damage_rules_version", "formulas"]) or history.damage_rules_version != 1 or not history.formulas is Dictionary: return _fail("历史伤害公式格式无效。")
	_legacy_damage = DamageFormula.profile(history.formulas, 1)
	var error := DamageFormula.validate_profile(_legacy_damage, Schema.DAMAGE_PATHS)
	return _fail(error) if not error.is_empty() else true


static func damage_profile(legacy: bool = false) -> Dictionary:
	if not ensure_loaded(): return {}
	return _legacy_damage if legacy else _current_damage


static func initial_damage_profile() -> Dictionary:
	return damage_profile(OS.get_environment("DOGDUNGEON_LEGACY_DAMAGE_FIXTURE") == "1").duplicate(true)


static func validate_damage_profile(profile: Variant) -> String:
	if not ensure_loaded(): return error_message
	var error := DamageFormula.validate_profile(profile, Schema.DAMAGE_PATHS)
	if not error.is_empty(): return error
	if profile.damage_rules_version == 1 and profile != _legacy_damage: return "历史伤害规则必须使用冻结公式。"
	return ""


static func damage_description(group: String, id: String) -> String:
	return str(_documents[group].damage_descriptions.get(id, "")) if ensure_loaded() and group in ["cards", "skills"] else ""


static func _unique_json_keys(text: String) -> bool:
	# JSON.parse accepts duplicate object keys; scan validated syntax before trusting IDs.
	var stack: Array[Dictionary] = []
	var index: int = 0
	while index < text.length():
		var character := text[index]
		if character == "\"":
			var start: int = index
			index += 1
			while index < text.length():
				if text[index] == "\\": index += 2; continue
				if text[index] == "\"": break
				index += 1
			if not stack.is_empty() and stack.back().object and stack.back().key:
				var key: String = JSON.parse_string(text.substr(start, index - start + 1))
				if stack.back().keys.has(key): return false
				stack.back().keys[key] = true
				stack.back().key = false
		elif character == "{" or character == "[":
			stack.append({"object": character == "{", "key": character == "{", "keys": {}})
		elif character == "}" or character == "]": stack.pop_back()
		elif character == "," and not stack.is_empty() and stack.back().object: stack.back().key = true
		index += 1
	return true

extends RefCounted

const Balance = preload("res://data/balance/balance_data_service.gd")

const State = preload("res://meta/meta_state.gd")
const DEFAULT_PATH: String = "user://meta_state.json"
var save_path: String
var error_message: String = ""
var recovery_message: String = ""
var read_only: bool = false
var state := State.new()
var individual_mode: bool = false
var migration_backup_path: String = ""
var migration_identity_path: String = ""
var _migration_namespace: String = ""
var _loaded_legacy: bool = false
var _validated_cache_hash: String = ""
var _validated_cache_context: String = ""
var _validated_cache_data: Dictionary = {}


func _init(path: String = DEFAULT_PATH, use_individuals: bool = false) -> void:
	save_path = ProjectSettings.globalize_path(path)
	migration_identity_path = save_path + ".individual-migration.json"
	individual_mode = use_individuals
	if not Balance.prepare_runtime():
		error_message = Balance.error_message
		read_only = true
		return
	state = State.new(individual_mode)


func load_state() -> bool:
	if not Balance.prepare_runtime():
		error_message = Balance.error_message
		read_only = true
		return false
	error_message = ""
	recovery_message = ""
	read_only = false
	if FileAccess.file_exists(save_path):
		var loaded := _read(save_path)
		if loaded != null:
			state = loaded
			if _loaded_legacy:
				if not _preserve_legacy(save_path): return false
				if not save_data(state.export_data()): return false
			individual_mode = state.data.meta_version == State.VERSION
			return true
		if read_only: return false
		var corrupt := save_path + ".corrupt-" + Crypto.new().generate_random_bytes(8).hex_encode()
		if DirAccess.rename_absolute(save_path, corrupt) != OK:
			error_message = "损坏存档无法保留；未覆盖原文件，请检查目录权限后重试。"
			read_only = true
			return false
		recovery_message = "损坏存档已保留。"
	var recovered := _read(save_path + ".bak")
	if read_only: return false
	if recovered != null:
		state = recovered
		if _loaded_legacy and not _preserve_legacy(save_path + ".bak"): return false
		recovery_message += "已恢复上一次有效备份。"
	else:
		state = State.new(individual_mode)
		recovery_message += "已创建默认永久数据。"
	return save_data(state.export_data())


func save_data(candidate: Dictionary) -> bool:
	if not Balance.prepare_runtime():
		error_message = Balance.error_message
		read_only = true
		return false
	error_message = ""
	_clear_validated_cache()
	if read_only:
		error_message = "存档处于只读保护状态。"
		return false
	if individual_mode and candidate.get("meta_version") == State.LEGACY_VERSION and not _ensure_migration_identity(): return false
	var validated := State.new(individual_mode)
	validated.migration_context = _migration_namespace
	if not validated.import_data(candidate):
		error_message = validated.validation_error
		return false
	if DirAccess.make_dir_recursive_absolute(save_path.get_base_dir()) != OK:
		error_message = "无法创建存档目录，请检查目录权限。"
		return false
	var temporary := save_path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		error_message = "无法写入临时存档，请检查可用空间和目录权限后重试。"
		return false
	var serialized: String = JSON.stringify(validated.export_data(), "\t")
	file.store_string(serialized)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK or _read(temporary) == null:
		error_message = "临时存档写入或验证失败；永久奖励尚未提交，请重试。"
		return false
	if FileAccess.file_exists(save_path) and DirAccess.copy_absolute(save_path, save_path + ".bak") != OK:
		error_message = "无法保存恢复备份；永久奖励尚未提交，请重试。"
		return false
	# A complete snapshot contains both the balance and its claim receipt.
	if DirAccess.rename_absolute(temporary, save_path) != OK:
		error_message = "无法替换正式存档；永久奖励尚未提交，请关闭占用文件的程序后重试。"
		return false
	state = validated
	individual_mode = state.data.meta_version == State.VERSION
	_remember_validated_cache(serialized.sha256_text(), validated)
	return true


func _read(path: String) -> RefCounted:
	_loaded_legacy = false
	if path != save_path: _clear_validated_cache()
	if not FileAccess.file_exists(path):
		_clear_validated_cache()
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_clear_validated_cache()
		error_message = "无法读取存档；原文件已保留，请检查读取权限。"
		read_only = true
		return null
	var expected_size: int = file.get_length()
	var source: PackedByteArray = file.get_buffer(expected_size)
	var read_error: Error = file.get_error()
	var complete_size: int = file.get_length()
	file.close()
	if source.size() != expected_size or complete_size != expected_size or read_error != OK:
		_clear_validated_cache()
		error_message = "无法完整读取存档；原文件已保留，请检查读取权限后重试。"
		read_only = true
		return null
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(source)
	var fingerprint: String = hashing.finish().hex_encode()
	var context: String = _cache_context()
	# Only exact bytes previously imported under the same context can reuse validation.
	if path == save_path and fingerprint == _validated_cache_hash and context == _validated_cache_context and not _validated_cache_data.is_empty():
		var cached := State.new(true)
		cached.migration_context = _migration_namespace
		cached.data = _validated_cache_data.duplicate(true)
		return cached
	_clear_validated_cache()
	var parser := JSON.new()
	var result := parser.parse(source.get_string_from_utf8())
	if result != OK: return null
	if individual_mode and parser.data is Dictionary and parser.data.get("meta_version") == State.LEGACY_VERSION:
		var legacy := State.new(false)
		if legacy.import_data(parser.data) and not _ensure_migration_identity(): return null
	var candidate := State.new(individual_mode)
	candidate.migration_context = _migration_namespace
	if candidate.import_data(parser.data):
		_loaded_legacy = individual_mode and parser.data is Dictionary and parser.data.get("meta_version") == State.LEGACY_VERSION
		if path == save_path and not _loaded_legacy: _remember_validated_cache(fingerprint, candidate)
		return candidate
	if parser.data is Dictionary and parser.data.get("meta_version", State.LEGACY_VERSION) != State.LEGACY_VERSION and parser.data.get("meta_version", State.LEGACY_VERSION) != State.VERSION:
		read_only = true
		error_message = candidate.validation_error
	elif parser.data is Dictionary and parser.data.get("kennel_data") is Dictionary and parser.data.kennel_data.kennel_version != State.Kennel.LEGACY_VERSION and parser.data.kennel_data.kennel_version != State.Kennel.VERSION:
		read_only = true
		error_message = candidate.validation_error
	elif parser.data is Dictionary and parser.data.get("skill_research") is Dictionary and parser.data.skill_research.get("version", State.Research.VERSION) != State.Research.VERSION:
		read_only = true
		error_message = candidate.validation_error
	elif parser.data is Dictionary and parser.data.get("build_data") is Dictionary and parser.data.build_data.get("version", State.Builds.VERSION) != State.Builds.VERSION:
		read_only = true
		error_message = candidate.validation_error
	elif parser.data is Dictionary and parser.data.get("content_research") is Dictionary and parser.data.content_research.get("version", State.Content.VERSION) != State.Content.VERSION:
		read_only = true
		error_message = candidate.validation_error
	return null


func _cache_context() -> String:
	return JSON.stringify([save_path, individual_mode, _migration_namespace, migration_identity_path,
		State.VERSION, State.LEGACY_VERSION, State.Kennel.VERSION, State.Kennel.LEGACY_VERSION,
		State.Research.VERSION, State.Builds.VERSION, State.Content.VERSION, Balance.fingerprint])


func _clear_validated_cache() -> void:
	_validated_cache_hash = ""
	_validated_cache_context = ""
	_validated_cache_data = {}


func _remember_validated_cache(fingerprint: String, validated: RefCounted) -> void:
	if validated.data.meta_version != State.VERSION: return
	_validated_cache_hash = fingerprint
	_validated_cache_context = _cache_context()
	_validated_cache_data = validated.export_data()


func preserve_current_recovery_backup() -> bool:
	error_message = ""
	if read_only:
		error_message = "存档处于只读保护状态；冒险尚未关闭。"
		return false
	var current := _read(save_path)
	if current == null or current.export_data() != state.export_data():
		error_message = "永久归档与正式存档不一致；冒险尚未关闭，请重试。"
		return false
	var fingerprint: String = FileAccess.get_sha256(save_path)
	var backup: String = save_path + ".bak"
	if FileAccess.file_exists(backup) and FileAccess.get_sha256(backup) == fingerprint: return true
	var temporary: String = backup + ".tmp"
	if DirAccess.dir_exists_absolute(temporary) or DirAccess.dir_exists_absolute(backup):
		error_message = "永久归档恢复副本路径被目录占用；冒险尚未关闭，请重试。"
		return false
	if DirAccess.copy_absolute(save_path, temporary) != OK or FileAccess.get_sha256(temporary) != fingerprint or _read(temporary) == null:
		error_message = "无法保存并校验永久归档恢复副本；冒险尚未关闭，请重试。"
		return false
	if DirAccess.rename_absolute(temporary, backup) != OK:
		error_message = "无法提交永久归档恢复副本；冒险尚未关闭，请重试。"
		return false
	return true


func _preserve_legacy(path: String) -> bool:
	var fingerprint: String = FileAccess.get_sha256(path)
	if fingerprint.is_empty():
		error_message = "无法校验旧永久存档；迁移尚未提交。"
		return false
	migration_backup_path = save_path + ".before-normal-individual-v1-" + fingerprint.substr(0, 16) + ".json"
	if FileAccess.file_exists(migration_backup_path):
		if FileAccess.get_sha256(migration_backup_path) == fingerprint: return true
		error_message = "旧档备份身份冲突；禁止覆盖。"
		return false
	if DirAccess.copy_absolute(path, migration_backup_path) != OK or FileAccess.get_sha256(migration_backup_path) != fingerprint:
		error_message = "无法保留并验证旧永久存档；迁移尚未提交。"
		return false
	return true


func _ensure_migration_identity() -> bool:
	if FileAccess.file_exists(migration_identity_path):
		_migration_namespace = _read_migration_identity(migration_identity_path)
		return not _migration_namespace.is_empty()
	if DirAccess.make_dir_recursive_absolute(save_path.get_base_dir()) != OK:
		error_message = "无法创建个体迁移凭证目录；旧存档未覆盖。"
		read_only = true
		return false
	var temporary: String = migration_identity_path + ".tmp"
	if not FileAccess.file_exists(temporary):
		var profile_id: String = Crypto.new().generate_random_bytes(16).hex_encode()
		var file := FileAccess.open(temporary, FileAccess.WRITE)
		if file == null:
			error_message = "无法写入个体迁移身份凭证；旧存档未覆盖。"
			read_only = true
			return false
		file.store_string(JSON.stringify({"version": 1, "profile_namespace": profile_id}, "\t"))
		file.flush()
		var error: int = file.get_error()
		file.close()
		if error != OK:
			error_message = "个体迁移身份凭证写入失败；旧存档未覆盖。"
			read_only = true
			return false
	_migration_namespace = _read_migration_identity(temporary)
	if _migration_namespace.is_empty(): return false
	if DirAccess.rename_absolute(temporary, migration_identity_path) != OK:
		error_message = "无法提交个体迁移身份凭证；旧存档未覆盖。"
		read_only = true
		return false
	return _read_migration_identity(migration_identity_path) == _migration_namespace


func _read_migration_identity(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		error_message = "无法读取个体迁移身份凭证；旧存档保持只读。"
		read_only = true
		return ""
	var parser := JSON.new()
	var error: int = parser.parse(file.get_as_text())
	file.close()
	var value: Variant = parser.data
	if error != OK or not value is Dictionary or value.size() != 2 or typeof(value.get("version")) not in [TYPE_INT, TYPE_FLOAT] or value.get("version") != 1 or not value.get("profile_namespace") is String:
		error_message = "个体迁移身份凭证损坏或版本不受支持；禁止覆盖原凭证和旧存档。"
		read_only = true
		return ""
	var identity: String = value.profile_namespace
	if identity.length() != 32:
		error_message = "个体迁移身份凭证格式无效；旧存档保持只读。"
		read_only = true
		return ""
	for index: int in identity.length():
		if not "0123456789abcdef".contains(identity[index]):
			error_message = "个体迁移身份凭证格式无效；旧存档保持只读。"
			read_only = true
			return ""
	return identity

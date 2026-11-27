extends RefCounted

const Balance = preload("res://data/balance/balance_data_service.gd")
## One logical slot, immutable committed generations; the preceding valid file survives failures.

const Validator = preload("res://run/run_save_validator.gd")
const Codec = preload("res://run/run_save_value_codec.gd")
const DEFAULT_PATH: String = "user://campaign_save_v1"
const MAX_FILE_BYTES: int = 67108864
var directory: String
var error_message: String = ""
var recovery_message: String = ""
var read_only: bool = false
var fault_at: String = ""
var _record_cache_hash: String = ""
var _record_cache_context: String = ""
var _record_cache_data: Dictionary = {}
var _record_identity_only: bool = false
var _integrated: bool = false


func _init(path: String = DEFAULT_PATH, integrated: bool = false) -> void:
	directory = ProjectSettings.globalize_path(path)
	_integrated = integrated


func inspect(allow_recovery: bool = false) -> Dictionary:
	if not Balance.prepare_runtime():
		error_message = Balance.error_message
		read_only = true
		return {}
	error_message = ""
	recovery_message = ""
	read_only = false
	var files := _committed_files()
	if read_only:
		_clear_record_cache()
		return {}
	if files.is_empty():
		_clear_record_cache()
		return {"status": "EMPTY", "sequence": 0}
	var damaged: Array[String] = []
	for filename: String in files:
		var record := _read_record(directory.path_join(filename))
		if read_only: return {}
		if record.is_empty(): damaged.append(filename); continue
		if not damaged.is_empty():
			recovery_message = "最新存档损坏；原件已保留，可明确选择恢复上一份有效存档。"
			if not allow_recovery:
				error_message = recovery_message
				return {}
			record["recovered_from"] = filename
			record["damaged_files"] = damaged
		else: error_message = ""
		return record
	error_message = "没有有效的活动存档；损坏原件已保留。"
	return {}


func save_snapshot(candidate: Dictionary, confirmed_replace: bool = false, confirmed_recovery: bool = false) -> bool:
	if not Balance.prepare_runtime():
		error_message = Balance.error_message
		read_only = true
		return false
	error_message = Validator.validate(candidate, _integrated)
	if not error_message.is_empty(): return false
	var current := inspect_status(confirmed_recovery)
	if current.is_empty() or read_only: return false
	if current.status == "ACTIVE" and current.campaign_id != candidate.campaign_id and not confirmed_replace:
		error_message = "已有未结束冒险；开始新冒险需要明确确认。"
		return false
	if current.status in ["CLOSED", "DELETED"] and current.campaign_id == candidate.campaign_id:
		error_message = "该冒险已结束或已删除，不能重新激活。"
		return false
	return _commit({"status": "ACTIVE", "campaign_id": candidate.campaign_id, "snapshot": candidate.duplicate(true)})


func delete_active(campaign_id: String, confirmed: bool) -> bool:
	if not confirmed:
		error_message = "删除活动存档需要明确确认。"
		return false
	return _close(campaign_id, "DELETED")


func close_campaign(campaign_id: String) -> bool:
	return _close(campaign_id, "CLOSED")


func delete_corrupt(confirmed: bool) -> bool:
	if not confirmed: error_message = "清除损坏存档入口需要明确确认。"; return false
	var current := inspect(true)
	if read_only: return false
	if not current.is_empty() and not current.has("damaged_files"): error_message = "没有损坏入口需要清除。"; return false
	var id: String = current.get("campaign_id", "CORRUPT-" + Crypto.new().generate_random_bytes(16).hex_encode())
	return _commit({"status": "DELETED", "campaign_id": id, "snapshot": {}})


func _close(campaign_id: String, status: String) -> bool:
	var current := inspect_status()
	if current.is_empty(): return false
	if current.status == status and current.get("campaign_id") == campaign_id: return true
	if current.status != "ACTIVE" or current.campaign_id != campaign_id:
		error_message = "活动冒险身份不一致，未修改存档。"
		return false
	return _commit({"status": status, "campaign_id": campaign_id, "snapshot": {}})


func _commit(record: Dictionary) -> bool:
	var committed: bool = _commit_generation(record)
	if not committed: _clear_record_cache()
	return committed


func _commit_generation(record: Dictionary) -> bool:
	if read_only: error_message = "存档处于只读保护状态。"; return false
	var ancestor := directory
	while not DirAccess.dir_exists_absolute(ancestor):
		if FileAccess.file_exists(ancestor):
			error_message = "存档路径被文件占用；未修改原文件。"; return false
		var parent := ancestor.get_base_dir()
		if parent == ancestor or parent.is_empty(): break
		ancestor = parent
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		error_message = "无法创建活动存档目录。"; return false
	var files := _committed_files()
	if read_only: return false
	var sequence: int = 1 if files.is_empty() else int(files[0].get_basename()) + 1
	if sequence <= 0 or sequence >= 9007199254740991: error_message = "存档序号溢出。"; return false
	record["sequence"] = sequence
	record["saved_at_unix"] = int(Time.get_unix_time_from_system())
	var codec := Codec.new()
	var payload := JSON.stringify(codec.encode(record))
	if not codec.error_message.is_empty(): error_message = codec.error_message; return false
	var envelope := {"storage_version": 1, "payload": payload, "sha256": payload.sha256_text()}
	var serialized := JSON.stringify(envelope)
	if serialized.to_utf8_buffer().size() > MAX_FILE_BYTES: error_message = "存档超出容量限制。"; return false
	var destination := directory.path_join("%020d.json" % sequence)
	var temporary := destination + ".tmp-" + Crypto.new().generate_random_bytes(8).hex_encode()
	if fault_at == "before_write": error_message = "测试注入：写入前失败。"; return false
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null: error_message = "无法写入临时存档；上一有效存档保留。"; return false
	file.store_string(serialized)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK or fault_at == "after_write": error_message = "临时存档写入失败；未提交。"; return false
	var checked := _read_record(temporary, false)
	if checked != record: error_message = "临时存档回读不一致；未提交。"; return false
	var checked_hash: String = _record_cache_hash
	if fault_at == "before_commit": error_message = "测试注入：提交前失败。"; return false
	if FileAccess.file_exists(destination) or DirAccess.rename_absolute(temporary, destination) != OK:
		error_message = "快照提交失败；旧存档和临时文件均保留。"; return false
	if fault_at == "after_commit": error_message = "测试注入：提交后中断。"; return false
	var committed := _read_record_identity(destination)
	if committed.is_empty(): error_message = "提交后的存档校验失败；旧版本保留。"; return false
	# Exact validated bytes prove equality. Changed bytes require the original full comparison.
	if checked_hash.is_empty() or checked_hash != _record_cache_hash:
		if _read_record(destination) != record: error_message = "提交后的存档校验失败；旧版本保留。"; return false
	error_message = ""
	return true


func _read_record(path: String, check_name: bool = true) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_clear_record_cache()
		read_only = true
		error_message = "存档无法读取；禁止覆盖，请检查文件权限。"
		return {}
	var expected: int = file.get_length()
	if expected > MAX_FILE_BYTES:
		file.close(); _clear_record_cache(); error_message = "存档超出容量限制。"; return {}
	var raw: PackedByteArray = file.get_buffer(expected)
	var read_error: Error = file.get_error()
	var final_size: int = file.get_length()
	file.close()
	if raw.size() != expected or final_size != expected or read_error != OK:
		_clear_record_cache()
		read_only = true
		error_message = "存档无法完整读取；禁止覆盖，请检查文件权限。"
		return {}
	var cacheable_path: bool = path.get_base_dir().replace("\\", "/").simplify_path() == directory.replace("\\", "/").simplify_path()
	var context: String = _record_validation_context()
	var fingerprint: String = ""
	var verified_bytes: bool = false
	if cacheable_path:
		var hashing := HashingContext.new()
		hashing.start(HashingContext.HASH_SHA256)
		hashing.update(raw)
		fingerprint = hashing.finish().hex_encode()
		if fingerprint == _record_cache_hash and context == _record_cache_context and not _record_cache_data.is_empty():
			if check_name and path.get_file() != "%020d.json" % _record_cache_data.sequence:
				_clear_record_cache()
				error_message = "存档序号与文件名不一致。"; return {}
			error_message = ""
			if _record_identity_only: return _record_cache_data.duplicate()
			verified_bytes = true
	if not verified_bytes: _clear_record_cache()
	var parser := JSON.new()
	var parse_error := parser.parse(raw.get_string_from_utf8())
	if parse_error != OK or not parser.data is Dictionary: error_message = "存档 JSON 损坏。"; return {}
	var envelope: Dictionary = parser.data
	if envelope.get("storage_version") != 1:
		read_only = true; error_message = "未知存储版本；禁止覆盖或自动回退。"; return {}
	if envelope.size() != 3 or not envelope.get("payload") is String or not envelope.get("sha256") is String or envelope.payload.sha256_text() != envelope.sha256:
		error_message = "存档校验和不一致。"; return {}
	if parser.parse(envelope.payload) != OK: error_message = "存档内容损坏。"; return {}
	var codec := Codec.new()
	var record: Variant = codec.decode(parser.data)
	if not codec.error_message.is_empty(): error_message = codec.error_message; return {}
	var shape := {"status": TYPE_STRING, "campaign_id": TYPE_STRING, "snapshot": TYPE_DICTIONARY, "sequence": TYPE_INT, "saved_at_unix": TYPE_INT}
	error_message = preload("res://run/run_save_fields.gd").shape(record, shape, "record")
	if not error_message.is_empty(): return {}
	if record.status not in ["ACTIVE", "CLOSED", "DELETED"] or record.campaign_id.is_empty() or record.sequence < 1 or record.saved_at_unix < 0:
		error_message = "存档提交记录无效。"; return {}
	if check_name and path.get_file() != "%020d.json" % record.sequence: error_message = "存档序号与文件名不一致。"; return {}
	var cacheable_version: bool = true
	if record.status == "ACTIVE":
		cacheable_version = record.snapshot.get("run_save_version") == 6 and record.snapshot.get("campaign_schema_version") == 1
		if record.snapshot.get("run_save_version") not in [1, 2, 3, 4, 5, 6] or record.snapshot.get("campaign_schema_version") != 1:
			read_only = true; error_message = "未知冒险版本；禁止覆盖或自动回退。"; return {}
		if not verified_bytes:
			record.snapshot = preload("res://run/run_save_migration.gd").upgrade(record.snapshot)
			error_message = Validator.validate(record.snapshot, _integrated)
			if not error_message.is_empty(): return {}
		if record.campaign_id != record.snapshot.campaign_id: error_message = "存档身份不一致。"; return {}
	elif not record.snapshot.is_empty(): error_message = "结束记录不应携带活动快照。"; return {}
	if cacheable_path and cacheable_version:
		_record_cache_hash = fingerprint
		_record_cache_context = context
		_record_cache_data = _record_identity(record)
	return _record_identity(record) if _record_identity_only else record



func _committed_files() -> Array[String]:
	var files: Array[String] = []
	if not DirAccess.dir_exists_absolute(directory): return files
	var access := DirAccess.open(directory)
	if access == null:
		read_only = true
		error_message = "存档目录无法读取；禁止覆盖，请检查访问权限。"
		return files
	for filename: String in access.get_files():
		if filename.length() == 25 and filename.ends_with(".json") and filename.get_basename().is_valid_int(): files.append(filename)
	files.sort()
	files.reverse()
	return files


func _clear_record_cache() -> void:
	_record_cache_hash = ""
	_record_cache_context = ""
	_record_cache_data = {}


func _record_validation_context() -> String:
	return JSON.stringify([directory.replace("\\", "/").simplify_path(), MAX_FILE_BYTES, Codec.MAX_DEPTH, Codec.MAX_ITEMS,
		preload("res://run/campaign_save_snapshot.gd").RUN_SAVE_VERSION,
		preload("res://run/campaign_save_snapshot.gd").CAMPAIGN_SCHEMA_VERSION,
		preload("res://characters/normal_stat_generator.gd").ALGORITHM_VERSION,
		preload("res://characters/normal_stat_generator.gd").CONFIG_VERSION, Balance.fingerprint])


func inspect_status(allow_recovery: bool = false) -> Dictionary:
	_record_identity_only = true
	var record := inspect(allow_recovery)
	_record_identity_only = false
	return record


func _read_record_identity(path: String) -> Dictionary:
	_record_identity_only = true
	var record := _read_record(path)
	_record_identity_only = false
	return record


func _record_identity(record: Dictionary) -> Dictionary:
	return {"status": record.status, "campaign_id": record.campaign_id,
		"sequence": record.sequence, "saved_at_unix": record.saved_at_unix}
